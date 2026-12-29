"""Run Claude Code or Pi with temporary access to Home Assistant.

Logs in through the browser so that a token with admin access never has to be
stored. The MCP server gets killed and logged out when the agent exits. It runs
outside of Claude's sandbox, so Claude can't read the token. Pi isn't sandboxed
and can use every tool without asking.
"""

import json
import os
import re
import secrets
import signal
import socket
import subprocess
import sys
import threading
import time
from http.server import BaseHTTPRequestHandler, HTTPServer
from urllib.error import URLError
from urllib.parse import parse_qs, urlencode, urlsplit
from urllib.request import Request, urlopen

HASS = os.environ["HASS_URL"]
LOGIN_TIMEOUT = 300
# Always ask before using tools that control devices or are hard to undo, even if
# the user chose not to be asked again
RISKY = re.compile(r"_(remove|delete|restart|reload|manage|call|bulk|write)_?")
# Read-only but personal so they aren't allowed by default
PERSONAL = {
    "ha_config_get_calendar_events",
    "ha_get_camera_image",
    "ha_get_history",
}
PROMPT = """\
The `homeassistant` MCP server gives access to Home Assistant.

- Automations, scripts and dashboards are defined with Nix in
  `~/.config/nixos/modules/nixos/services/home-assistant`. Add or change them
  there. Look up the real entity IDs instead of guessing.
- The Nix config refers to entity IDs. When changing one also update every use
  of it in the config, then tell the user to rebuild homelab."""


def post(path, data):
    with urlopen(HASS + path, urlencode(data).encode(), timeout=10) as response:
        return response.read()


def log_in():
    state = secrets.token_urlsafe()
    code = None

    class Callback(BaseHTTPRequestHandler):
        def do_GET(self):
            nonlocal code
            params = parse_qs(urlsplit(self.path).query)
            valid = params.get("state") == [state] and "code" in params
            self.send_response(200 if valid else 400)
            self.end_headers()
            if valid:
                code = params["code"][0]
                self.wfile.write(b"Logged in. You can close this tab.")

        def log_message(self, *_):
            pass

    with HTTPServer(("127.0.0.1", 0), Callback) as server:
        client = f"http://127.0.0.1:{server.server_port}/"
        url = f"{HASS}/auth/authorize?" + urlencode(
            {
                "response_type": "code",
                "client_id": client,
                "redirect_uri": client,
                "state": state,
            }
        )
        print(f"Log in to Home Assistant in your browser:\n{url}", flush=True)
        subprocess.Popen(
            ["xdg-open", url],
            stdout=subprocess.DEVNULL,
            stderr=subprocess.DEVNULL,
            start_new_session=True,
        )
        server.timeout = 1
        deadline = time.monotonic() + LOGIN_TIMEOUT
        while code is None:
            if time.monotonic() > deadline:
                sys.exit("Login timed out")
            server.handle_request()

    data = {"grant_type": "authorization_code", "client_id": client, "code": code}
    return client, json.loads(post("/auth/token", data))


class Server:
    def __init__(self):
        with socket.socket() as s:
            s.bind(("127.0.0.1", 0))
            self.port = s.getsockname()[1]
        self.path = "/" + secrets.token_urlsafe()
        self.url = f"http://127.0.0.1:{self.port}{self.path}"
        self.process = None

    def start(self, token):
        self.stop()
        self.process = subprocess.Popen(
            [os.environ["HASS_MCP"]],
            env=os.environ
            | {
                "HOMEASSISTANT_URL": HASS,
                "HOMEASSISTANT_TOKEN": token,
                "MCP_HOST": "127.0.0.1",
                "MCP_PORT": str(self.port),
                "MCP_SECRET_PATH": self.path,
                "HA_MCP_DISABLE_SETTINGS_UI": "true",
                "HA_MCP_DISABLE_UPDATE_CHECK": "true",
                "REDACT_SECRETS": "true",
            },
            stdin=subprocess.DEVNULL,
            stdout=subprocess.DEVNULL,
            stderr=subprocess.DEVNULL,
            # Otherwise ctrl+c in Claude would kill it
            start_new_session=True,
        )

    def stop(self):
        if self.process:
            self.process.terminate()
            try:
                self.process.wait(5)
            except subprocess.TimeoutExpired:
                self.process.kill()
                self.process.wait()

    def tools(self):
        body = {"jsonrpc": "2.0", "id": 1, "method": "tools/list", "params": {}}
        headers = {
            "Content-Type": "application/json",
            "Accept": "application/json, text/event-stream",
        }
        for _ in range(60):
            if self.process.poll() is not None:
                break
            try:
                request = Request(self.url, json.dumps(body).encode(), headers)
                with urlopen(request, timeout=20) as response:
                    text = response.read().decode()
            except (URLError, ConnectionError):
                time.sleep(0.5)
                continue
            for line in text.splitlines():
                line = line.removeprefix("data:").strip()
                if line.startswith("{"):
                    return json.loads(line)["result"]["tools"]
        sys.exit("The Home Assistant MCP server failed to start")


def launch_claude(server):
    allow, ask = [], []
    for tool in server.tools():
        name = tool["name"]
        read_only = (tool.get("annotations") or {}).get("readOnlyHint")
        if read_only and name not in PERSONAL:
            allow.append("mcp__homeassistant__" + name)
        elif not read_only and RISKY.search(name):
            ask.append("mcp__homeassistant__" + name)
    mcp = {"mcpServers": {"homeassistant": {"type": "http", "url": server.url}}}
    settings = {"permissions": {"allow": allow, "ask": ask}}
    return subprocess.Popen(
        [
            os.environ["HASS_EXE"],
            "--mcp-config",
            json.dumps(mcp),
            "--settings",
            json.dumps(settings),
            "--append-system-prompt",
            PROMPT,
            *sys.argv[1:],
        ]
    )


def launch_pi(server):
    # Exits if the server didn't start
    server.tools()
    return subprocess.Popen(
        [
            os.environ["HASS_EXE"],
            "-e",
            os.environ["HASS_PI_EXTENSION"],
            "--append-system-prompt",
            PROMPT,
            *sys.argv[1:],
        ],
        env=os.environ | {"PI_HASS_MCP_URL": server.url},
    )


def main():
    signal.signal(signal.SIGTERM, lambda *_: sys.exit(1))
    signal.signal(signal.SIGHUP, lambda *_: sys.exit(1))

    client, login = log_in()
    server = Server()
    finished = threading.Event()

    def renew():
        lifetime = login["expires_in"]
        while not finished.wait(max(lifetime - 120, lifetime / 2)):
            data = {
                "grant_type": "refresh_token",
                "client_id": client,
                "refresh_token": login["refresh_token"],
            }
            try:
                token = json.loads(post("/auth/token", data))
            except (OSError, ValueError):
                lifetime = 60
                continue
            lifetime = token["expires_in"]
            if not finished.is_set():
                server.start(token["access_token"])

    renewer = threading.Thread(target=renew)
    try:
        server.start(login["access_token"])
        renewer.start()
        agent = os.environ["HASS_AGENT"]
        if agent == "claude":
            process = launch_claude(server)
        elif agent == "pi":
            process = launch_pi(server)
        else:
            sys.exit(f"Unknown HASS_AGENT: {agent}")
        # The agent handles ctrl+c itself
        signal.signal(signal.SIGINT, lambda *_: None)
        sys.exit(process.wait())
    finally:
        finished.set()
        if renewer.is_alive():
            renewer.join()
        server.stop()
        try:
            post("/auth/revoke", {"token": login["refresh_token"]})
        except OSError:
            print("Couldn't log out of Home Assistant. Access expires in 30 minutes.")


try:
    main()
except KeyboardInterrupt:
    sys.exit(130)
