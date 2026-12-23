# Runs the homelab's Fluxer container in a VM. Run before deploying updates:
# nix build .#fluxer-server.tests.vm -L
{
  lib,
  self,
  testers,
  imagemagick,
}:
let
  inherit (lib) ns findFirst getName;
  inherit (self.nixosConfigurations.homelab) config;
  container = config.containers.fluxer;
  fluxerctl = findFirst (
    p: getName p == "fluxerctl"
  ) (throw "fluxerctl not found") config.${ns}.adminPackages;
in
testers.runNixOSTest {
  name = "fluxer";
  globalTimeout = 600;

  nodes.machine = {
    virtualisation = {
      memorySize = 6144;
      cores = 4;
      diskSize = 4096;
    };

    containers.fluxer = {
      inherit (container)
        autoStart
        ephemeral
        privateNetwork
        hostAddress
        localAddress
        path
        ;
      bindMounts."/var/lib/fluxer" = {
        inherit (container.bindMounts."/var/lib/fluxer") hostPath isReadOnly;
      };
    };

    users.users.fluxer = {
      inherit (config.users.users.fluxer) uid group isSystemUser;
    };
    users.groups.fluxer.gid = config.users.groups.fluxer.gid;
    systemd.tmpfiles.rules = [ "d /var/lib/fluxer 0750 fluxer fluxer - -" ];

    # LiveKit isn't healthy until it finds its public IP with STUN, so answer
    # the container's DNS and STUN requests locally
    networking.interfaces.lo.ipv4.addresses = [
      {
        address = "9.9.9.9";
        prefixLength = 32;
      }
      {
        address = "203.0.113.1";
        prefixLength = 32;
      }
    ];
    networking.firewall.trustedInterfaces = [ "ve-+" ];
    services.dnsmasq = {
      enable = true;
      resolveLocalQueries = false;
      settings = {
        listen-address = "9.9.9.9";
        bind-interfaces = true;
        no-resolv = true;
        address = "/#/203.0.113.1";
        # Without this AAAA queries are refused and retried until they time out
        local = "/#/";
      };
    };
    services.coturn = {
      enable = true;
      listening-ips = [ "203.0.113.1" ];
      listening-port = 19302;
      extraConfig = "stun-only";
    };

    environment.systemPackages = [
      fluxerctl
      imagemagick
    ];
  };

  testScript = ''
    import json
    import re

    url = "http://${container.localAddress}:8080"
    password = "correct-horse-battery-91"


    def api(method: str, path: str, body: dict, token: str = "") -> dict:
        machine.succeed(f"cat > /tmp/body.json <<'EOF'\n{json.dumps(body)}\nEOF")
        return json.loads(
            machine.succeed(
                f"curl -sS --fail-with-body -X {method} -H 'Content-Type: application/json' "
                "-H 'X-Forwarded-Proto: https' -H 'X-Forwarded-For: 203.0.113.5' "
                f"-H 'Authorization: {token}' -d @/tmp/body.json {url}/api/v1{path}"
            )
        )


    def wait_healthy() -> None:
        # Fail early if the service is crash looping
        machine.wait_until_succeeds(
            "fluxerctl health || [ $(systemctl -M fluxer show -P NRestarts fluxerd) -gt 1 ]",
            timeout=300,
        )
        status, _ = machine.execute("fluxerctl health")
        if status != 0:
            print(machine.succeed("journalctl -M fluxer -u fluxerd --no-pager | tail -n 50"))
            raise Exception("fluxerd is not healthy")


    machine.wait_for_unit("container@fluxer.service")
    wait_healthy()
    machine.wait_until_succeeds("fluxerctl ps | grep -E '^livekit +running +healthy'", timeout=60)
    print(machine.succeed("fluxerctl ps"))

    with subtest("libraries are preloaded"):
        machine.fail("journalctl -M fluxer -u fluxerd | grep 'cannot be preloaded'")

    with subtest("the service only sees its own closure"):
        visible, total = [
            int(machine.succeed(f"nixos-container run fluxer -- sh -c 'ls {path} | wc -l'"))
            for path in (
                "/proc/$(systemctl show -P MainPID fluxerd)/root/nix/store",
                "/nix/store",
            )
        ]
        assert 0 < visible < total, f"{visible} of {total} store paths are visible"

    with subtest("web client and admin panel"):
        machine.succeed(f"curl -sSf {url}/ | grep -i '<html' >/dev/null")
        machine.succeed(f"curl -sSfL {url}/admin -o /dev/null")

    with subtest("account creation"):
        link = machine.succeed("fluxerctl users create alice --admin")
        match = re.search(r"token=([^\s&]+)", link)
        assert match, link
        # Logging in normally requires solving a CAPTCHA
        token = api("POST", "/auth/reset", {"token": match[1], "password": password})["token"]
        assert api("GET", "/users/@me", {}, token)["username"] == "alice"

    with subtest("image upload and thumbnail"):
        image = machine.succeed("magick -size 256x256 gradient:red-blue png:- | base64 -w0")
        user = api("PATCH", "/users/@me", {"avatar": f"data:image/png;base64,{image}"}, token)
        machine.succeed(
            f"curl -sSf '{url}/media/avatars/{user['id']}/{user['avatar']}.webp?size=64' -o /tmp/avatar",
            "magick identify /tmp/avatar | grep WEBP",
        )

    with subtest("backup and restore"):
        backups = "/var/lib/fluxer/backups/restic"
        machine.succeed(f"install -d -o fluxer -g fluxer -m 0700 /var/lib/fluxer/backups {backups}")
        machine.succeed(f"fluxerctl backup --skip uploads,search --dir {backups}")
        machine.succeed("systemctl -M fluxer stop fluxerd")
        machine.succeed(f"fluxerctl restore {backups}/*.tar.zst")
        machine.succeed("systemctl -M fluxer start fluxerd")
        wait_healthy()
        assert api("GET", "/users/@me", {}, token)["avatar"] == user["avatar"]
  '';
}
