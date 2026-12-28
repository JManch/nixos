{
  lib,
  pkgs,
  config,
  inputs,
  osConfig,
}:
let
  inherit (inputs.nix-resources.secrets) fqDomain;
  inherit (inputs.nix-colors.lib.conversions) hexToRGB;
  codingAgent = import ../../../../lib/coding-agent.nix { inherit lib pkgs inputs; };
  inherit (osConfig.${lib.ns}.core.device) hassIntegration;
  configDir = "${config.xdg.configHome}/pi";
  colorScheme = config.${lib.ns}.core.color-scheme;
  darkman = config.${lib.ns}.desktop.services.darkman;
  themeFile = "${configDir}/themes/base16.json";
  modelId = "qwen4-35b-a3b";

  package = pkgs.symlinkJoin {
    name = "pi-coding-agent";
    nativeBuildInputs = [ pkgs.makeWrapper ];
    paths = [ pkgs.pi-coding-agent ];
    inherit (pkgs.pi-coding-agent) meta;
    postBuild = ''
      wrapProgram $out/bin/pi \
        --set NPM_CONFIG_PREFIX ${configDir}/npm/ \
        --set PI_CODING_AGENT_DIR ${configDir} \
        --set-default PI_OFFLINE 1 \
        --prefix PATH : ${
          lib.makeBinPath [
            pkgs.nodejs_latest
            pkgs.wl-clipboard
          ]
        }
    '';
  };

  hooksExtension = pkgs.writeText "pi-hooks.ts" ''
    import { dirname, resolve } from "node:path";
    import { existsSync } from "node:fs";
    import { isToolCallEventType, type ExtensionAPI, type ExtensionContext } from "@earendil-works/pi-coding-agent";

    // Allows for options before the subcommand, e.g. git -C dir push
    const gitPush = /\bgit(\s+-\S+(\s+[^-\s]\S*)?)*\s+push\b/;

    export default function (pi: ExtensionAPI) {
      pi.on("tool_call", (event) => {
        if (isToolCallEventType("bash", event) && gitPush.test(event.input.command)) {
          return { block: true, reason: "git push is not allowed. Leave pushing to the user." };
        }
      });

      // Shown in the footer and the tab name
      const generateTitle = async (prompt: string, ctx: ExtensionContext) => {
        const response = await ctx.modelRegistry.complete(
          ctx.model!,
          {
            systemPrompt:
              "Write a title of 2 to 5 words for a chat that starts with the user's message. " +
              "Don't answer the message. Reply with only the title in sentence case, without quotes or punctuation.",
            messages: [{ role: "user", content: [{ type: "text", text: prompt.slice(0, 4000) }], timestamp: Date.now() }],
          },
          // The server only handles one request at a time so this might have to wait
          { maxTokens: 30, signal: AbortSignal.timeout(300_000), cacheRetention: "none" },
        );
        return response.content.map((part) => (part.type === "text" ? part.text : "")).join("");
      };

      let named = false;
      pi.on("session_start", () => {
        named = false;
      });
      pi.on("before_agent_start", (event, ctx) => {
        if (named || !ctx.hasUI || event.messageType !== "user" || pi.getSessionName()) return;
        named = true;
        const { prompt } = event;
        // Not awaited so it doesn't delay the reply
        void generateTitle(prompt, ctx)
          .catch(() => "")
          .then((title) => {
            const name = (title.trim() || prompt.trim()).replace(/\s+/g, " ").slice(0, 50).trim();
            if (name && !pi.getSessionName()) pi.setSessionName(name);
          })
          // The chat was closed before it finished
          .catch(() => undefined);
      });

      pi.on("tool_result", async (event, ctx) => {
        if (event.isError || (event.toolName !== "edit" && event.toolName !== "write")) return;
        const file = resolve(ctx.cwd, String(event.input.path));
        if (!file.endsWith(".nix")) return;
        const git = await pi.exec("git", ["-C", dirname(file), "rev-parse", "--show-toplevel"]);
        const root = git.stdout.trim();
        if (git.code !== 0 || !existsSync(root + "/flake.nix")) return;
        await pi.exec("nix", ["fmt", "--", file], { cwd: root }).catch(() => undefined);
      });
    }
  '';

  footerExtension = pkgs.writeText "pi-footer.ts" ''
    import { readFileSync } from "node:fs";
    import { homedir } from "node:os";
    import type { ExtensionAPI, ExtensionContext } from "@earendil-works/pi-coding-agent";
    import { truncateToWidth, visibleWidth } from "@earendil-works/pi-tui";

    type Icon = { glyph: string; rgb: string };

    const loadIcons = (path: string) =>
      new Map<string, Icon>(
        readFileSync(path, "utf8")
          .trim()
          .split("\n")
          .map((line) => line.split("\t"))
          .map(([ext, glyph, rgb]) => [ext!, { glyph: glyph!, rgb: rgb! }]),
      );

    const icons = {
      dark: loadIcons("${codingAgent.deviconsTable "dark"}"),
      light: loadIcons("${codingAgent.deviconsTable "light"}"),
    };

    const formatTokens = (n: number) =>
      n >= 1e6 ? (n / 1e6).toFixed(1) + "M" : n >= 1e3 ? Math.floor(n / 1e3) + "k" : String(n);

    function countChanges(ctx: ExtensionContext) {
      let added = 0;
      let removed = 0;
      for (const entry of ctx.sessionManager.getBranch()) {
        if (entry.type !== "message") continue;
        const message = entry.message as any;
        if (message.role === "toolResult" && message.toolName === "edit" && !message.isError) {
          for (const line of String(message.details?.diff ?? "").split("\n")) {
            if (line.startsWith("+")) added++;
            else if (line.startsWith("-")) removed++;
          }
        } else if (message.role === "assistant") {
          for (const part of message.content) {
            if (part.type === "toolCall" && part.name === "write") {
              added += String(part.arguments?.content ?? "").trimEnd().split("\n").length;
            }
          }
        }
      }
      return { added, removed };
    }

    export default function (pi: ExtensionAPI) {
      let changes = { added: 0, removed: 0 };
      let projectExt: string | undefined;
      let requestRender = () => {};

      const refresh = (ctx: ExtensionContext) => {
        changes = countChanges(ctx);
        requestRender();
      };
      pi.on("turn_end", (_event, ctx) => refresh(ctx));
      pi.on("session_tree", (_event, ctx) => refresh(ctx));

      pi.on("session_start", (_event, ctx) => {
        if (ctx.mode !== "tui") return;
        refresh(ctx);

        void pi
          .exec("git", ["ls-files", ":/"], { cwd: ctx.cwd })
          .then(({ stdout }) => {
            const counts = new Map<string, number>();
            for (const file of stdout.split("\n")) {
              const ext = file.match(/[^/]\.([^./]+)$/)?.[1];
              if (ext && icons.dark.has(ext)) counts.set(ext, (counts.get(ext) ?? 0) + 1);
            }
            projectExt = [...counts].sort((a, b) => b[1] - a[1])[0]?.[0];
            requestRender();
          })
          .catch(() => undefined);

        ctx.ui.setFooter((tui, _theme, footerData) => {
          requestRender = () => tui.requestRender();
          const unsubscribe = footerData.onBranchChange(requestRender);

          return {
            dispose() {
              unsubscribe();
              requestRender = () => {};
            },
            invalidate() {},
            render(width: number): string[] {
              const theme = ctx.ui.theme;
              const items: Record<string, string> = {};

              const branch = footerData.getGitBranch();
              if (branch) items.branch = theme.fg("accent", " " + branch);
              items.diff = theme.fg("success", "+" + changes.added) + " " + theme.fg("error", "-" + changes.removed);

              const icon = projectExt && icons[theme.appearance].get(projectExt);
              const name = pi.getSessionName() ?? ctx.cwd.replace(homedir(), "~");
              items.name = (icon ? "\x1b[38;2;" + icon.rgb + "m" + icon.glyph + "\x1b[39m " : "") + theme.fg("text", name);

              const usage = ctx.getContextUsage();
              if (usage?.percent != null && usage.tokens != null) {
                items.ctx = theme.fg("muted", "ctx ") + theme.fg("text", Math.round(usage.percent) + "%");
                items.tokens = theme.fg("text", formatTokens(usage.tokens));
              }

              const model = (ctx.model?.name ?? "no model") + " (" + pi.getThinkingLevel() + ")";
              items.model = theme.inverse(theme.bold(theme.fg("accent", " " + model + " ")));

              const join = (keys: string[], separator: string) =>
                keys.flatMap((key) => items[key] ?? []).join(separator);
              const layout = () => ({
                left: join(["branch", "diff"], " "),
                middle: items.name ?? "",
                right: [join(["ctx", "tokens"], " "), items.model].filter(Boolean).join("  "),
              });

              let bar = layout();
              const needed = () =>
                [bar.left, bar.middle, bar.right].filter(Boolean).reduce((sum, s) => sum + visibleWidth(s) + 2, -2);
              for (const key of ["tokens", "branch", "name", "ctx", "diff"]) {
                if (needed() <= width) break;
                delete items[key];
                bar = layout();
              }

              const left = visibleWidth(bar.left);
              const middle = visibleWidth(bar.middle);
              const right = visibleWidth(bar.right);
              const start = Math.max(left + 2, Math.min(Math.floor((width - middle) / 2), width - right - middle - 2));
              const line =
                bar.left +
                " ".repeat(start - left) +
                bar.middle +
                " ".repeat(Math.max(0, width - start - middle - right)) +
                bar.right;
              return [truncateToWidth(line, width, "")];
            },
          };
        });
      });
    }
  '';

  mix =
    a: b: t:
    "#"
    + lib.concatMapStrings (x: lib.fixedWidthString 2 "0" (lib.toLower (lib.toHexString x))) (
      lib.zipListsWith (x: y: builtins.floor (x * t + y * (1 - t) + 0.5)) (hexToRGB a) (hexToRGB b)
    );

  piTheme =
    mode:
    let
      p = colorScheme.${mode}.palette;
      c = name: "#${p.${name}}";
    in
    pkgs.writeText "pi-theme-${mode}.json" (
      builtins.toJSON {
        name = "base16";
        appearance = mode;
        colors = {
          accent = c "base0D";
          border = c "base03";
          borderAccent = c "base0D";
          borderMuted = c "base02";
          success = c "base0B";
          error = c "base08";
          warning = c "base0E";
          muted = c "base04";
          dim = c "base04";
          text = c "base05";
          thinkingText = c "base04";
          selectedBg = c "base02";
          userMessageBg = c "base01";
          userMessageText = c "base05";
          customMessageBg = c "base01";
          customMessageText = c "base05";
          customMessageLabel = c "base0E";
          toolPendingBg = c "base01";
          toolSuccessBg = mix p.base0B p.base00 0.12;
          toolErrorBg = mix p.base08 p.base00 0.12;
          toolTitle = c "base05";
          toolOutput = c "base04";
          mdHeading = c "base0D";
          mdLink = c "base0D";
          mdLinkUrl = c "base04";
          mdCode = c "base0E";
          mdCodeBlock = c "base05";
          mdCodeBlockBorder = c "base03";
          mdQuote = c "base04";
          mdQuoteBorder = c "base03";
          mdHr = c "base03";
          mdListBullet = c "base0D";
          toolDiffAdded = c "base0B";
          toolDiffRemoved = c "base08";
          toolDiffContext = c "base04";
          syntaxComment = c "base03";
          syntaxKeyword = c "base0E";
          syntaxFunction = c "base0D";
          syntaxVariable = c "base08";
          syntaxString = c "base0B";
          syntaxNumber = c "base09";
          syntaxType = c "base0A";
          syntaxOperator = c "base05";
          syntaxPunctuation = c "base05";
          thinkingOff = c "base03";
          thinkingMinimal = c "base03";
          thinkingLow = c "base0C";
          thinkingMedium = c "base0D";
          thinkingHigh = c "base0D";
          thinkingXhigh = c "base0E";
          bashMode = c "base0E";
        };
      }
    );

  piSync = pkgs.writeShellApplication {
    name = "pi-sync";
    runtimeInputs = with pkgs; [
      rsync
      openssh
      fzf
      procps
      coreutils
      gnugrep
      gnused
      gawk
    ];
    text = ''
      usage="Usage: pi-sync [--select] <ssh-host>

      Sync Pi chats with a host in both directions, keeping the newest copy of each

        --select  pick which chats to sync"

      select=false
      case ''${1:-} in
        --select) select=true; shift ;;
        --help) echo "$usage"; exit ;;
        -*) set -- ;;
      esac
      host=''${1:?"$usage"}

      # Brackets stop pgrep matching the remote shell running it
      running='pi-monorepo/dist/[b]undle|bin/[.]pi-wrapped'
      # shellcheck disable=SC2029
      if pgrep -f "$running" >/dev/null || ssh "$host" "pgrep -f '$running'" >/dev/null; then
        echo "Close all Pi sessions on both hosts before syncing" >&2
        exit 1
      fi

      local=${configDir}/sessions
      remote=$host:.config/pi/sessions

      files=.
      if $select; then
        # Prints "<mtime> <file> <title>", falling back to the first message
        # shellcheck disable=SC2016
        list='cd ~/.config/pi/sessions && for f in ./*/*.jsonl; do
          title=$(grep "^.\"type\":\"session_info\"" "$f" | tail -n1 | grep -o "\"name\":\"[^\"]*" | cut -c9-)
          [ -n "$title" ] || title=$(grep -m1 "\"role\":\"user\"" "$f" | grep -o "\"text\":\"[^\"]*" | head -n1 | cut -c9-108)
          echo "$(stat -c %Y "$f") $f $title"
        done'
        # shellcheck disable=SC2029
        files=$({ bash -c "$list" && ssh "$host" "$list"; } |
          sort -rn | awk '!seen[$2]++' |
          sed -E 's|^[0-9]+ \./||' |
          fzf --multi --no-sort --header "Tab to select multiple" |
          cut -d ' ' -f 1)
      fi

      # If a chat was continued on both hosts, only the newest copy is kept
      sync_files() {
        rsync -a -r --update --ignore-missing-args --files-from=- "$1/" "$2/" <<<"$files"
      }
      sync_files "$remote" "$local"
      sync_files "$local" "$remote"

      echo "Synced with $host"
    '';
  };
  haMcp = pkgs.ha-mcp.overridePythonAttrs {
    # Tests of the Home Assistant component fail
    doCheck =
      assert lib.assertMsg (pkgs.ha-mcp.version == "9.1.0") "ha-mcp tests might pass now";
      false;
  };

  haMcpServer = pkgs.writeShellScript "ha-mcp" ''
    export HOMEASSISTANT_URL=${hassIntegration.endpoint}
    export HA_MCP_CONFIG_DIR=${config.xdg.stateHome}/ha-mcp
    export HA_MCP_DISABLE_SETTINGS_UI=true
    export REDACT_SECRETS=true
    exec ${lib.getExe' haMcp "ha-mcp"}
  '';

  # Logs in for a temporary token so that one with admin access isn't stored
  haMcpExtension = pkgs.writeText "pi-ha-mcp.ts" ''
    import { randomBytes } from "node:crypto";
    import { createServer } from "node:http";
    import type { AddressInfo } from "node:net";
    import type { ExtensionAPI } from "@earendil-works/pi-coding-agent";

    const endpoint = "${hassIntegration.endpoint}";

    const post = (path: string, data: Record<string, string>) =>
      fetch(endpoint + path, {
        method: "POST",
        body: new URLSearchParams(data),
        signal: AbortSignal.timeout(10_000),
      });

    async function logIn(openUrl: (url: string) => void, signal: AbortSignal) {
      const state = randomBytes(16).toString("hex");
      const server = createServer();
      await new Promise<void>((resolve) => server.listen(0, "127.0.0.1", resolve));
      const clientId = "http://127.0.0.1:" + (server.address() as AddressInfo).port + "/";
      try {
        const code = await new Promise<string>((resolve, reject) => {
          signal.addEventListener("abort", () => reject(new Error("Home Assistant login timed out")));
          server.on("request", (request, response) => {
            const params = new URL(request.url ?? "/", clientId).searchParams;
            const code = params.get("code");
            if (!code || params.get("state") !== state) {
              response.writeHead(400).end();
              return;
            }
            response.setHeader("Connection", "close");
            response.end("Logged in. You can close this tab.");
            resolve(code);
          });
          openUrl(
            endpoint +
              "/auth/authorize?" +
              new URLSearchParams({ response_type: "code", client_id: clientId, redirect_uri: clientId, state }),
          );
        });
        const response = await post("/auth/token", { grant_type: "authorization_code", client_id: clientId, code });
        if (!response.ok) throw new Error("Home Assistant refused the login: " + response.status);
        return (await response.json()) as { access_token: string; refresh_token: string; expires_in: number };
      } finally {
        server.close();
      }
    }

    export default function (pi: ExtensionAPI) {
      let login: AbortController | undefined;
      let refreshToken: string | undefined;
      let expiry: ReturnType<typeof setTimeout> | undefined;

      const stop = async () => {
        login?.abort();
        clearTimeout(expiry);
        if (!refreshToken) return;
        const token = refreshToken;
        refreshToken = undefined;
        pi.unregisterMcpServer("homeassistant");
        // Also invalidates the access token
        await post("/auth/revoke", { token });
      };

      pi.registerCommand("hass", {
        description: "Start or stop Home Assistant access in this chat",
        handler: async (_args, ctx) => {
          if (login || refreshToken) {
            try {
              await stop();
              ctx.ui.notify("Home Assistant access stopped", "info");
            } catch {
              ctx.ui.notify("Couldn't revoke Home Assistant access. It expires within 30 minutes.", "warning");
            }
            return;
          }

          const attempt = (login = new AbortController());
          const openUrl = (url: string) => {
            ctx.ui.notify("Log in to Home Assistant in your browser: " + url, "info");
            void pi.exec("xdg-open", [url]).catch(() => undefined);
          };
          // Not awaited so that the command can be used again to cancel
          void logIn(openUrl, AbortSignal.any([attempt.signal, AbortSignal.timeout(300_000)]))
            .then(async (tokens) => {
              refreshToken = tokens.refresh_token;
              if (attempt.signal.aborted) return stop();
              pi.registerMcpServer("homeassistant", {
                command: "${haMcpServer}",
                env: { HOMEASSISTANT_TOKEN: tokens.access_token },
                description: "Look up and change things in Home Assistant",
              });
              expiry = setTimeout(() => {
                void stop().catch(() => undefined);
                ctx.ui.notify("Home Assistant access expired. Use /hass to log in again.", "info");
              }, tokens.expires_in * 1000);
              ctx.ui.notify("Home Assistant access started for " + tokens.expires_in / 60 + " minutes", "info");
            })
            .catch((error) => {
              if (!attempt.signal.aborted) ctx.ui.notify(String(error.message ?? error), "error");
            })
            .finally(() => {
              if (login === attempt) login = undefined;
            });
        },
      });

      pi.on("session_shutdown", () => stop().catch(() => undefined));

      // Ask before using any tool that isn't marked as read-only
      pi.on("tool_call", async (event, ctx) => {
        if (!event.toolName.startsWith("mcp__homeassistant__")) return;
        const tool = pi.getAllTools().find((tool) => tool.name === event.toolName);
        if (tool?.annotations?.readOnlyHint) return;
        const title = "Allow " + event.toolName.replace("mcp__homeassistant__", "") + "?";
        const allowed = ctx.hasUI && (await ctx.ui.confirm(title, JSON.stringify(event.input, null, 2)));
        if (!allowed) return { block: true, reason: "The user didn't allow this." };
      });
    }
  '';
in
{
  programs.pi-coding-agent = {
    enable = true;
    inherit package configDir;

    # Pi stores state in settings.json
    mutableSettings = true;
    settings = {
      defaultProvider = "llama-cpp";
      defaultModel = modelId;
      defaultThinkingLevel = "high";
      theme = "base16";
      tuiMode = "fullscreen";
      compaction = {
        enabled = true;
        reserveTokens = 65536;
        keepRecentTokens = 40000;
      };
      httpIdleTimeoutMs = 30 * 60 * 1000;
      # Only supports llama-server in router mode
      extensions = [ "-builtin:llama.cpp" ];
    };

    models.providers.llama-cpp = {
      name = "llama.cpp";
      baseUrl = "https://llm.${fqDomain}/v1";
      api = "openai-completions";
      apiKey = "none"; # unused but Pi hides models without one
      compat = {
        thinkingFormat = "chat-template";
        chatTemplateKwargs = {
          enable_thinking."$var" = "thinking.enabled";
          reasoning_effort."$var" = "thinking.effort";
        };
      };
      models = [
        {
          id = modelId;
          name = "Qwen4 35B";
          input = [
            "text"
            "image"
          ];
          reasoning = true;
          thinkingLevelMap = {
            off = "off";
            minimal = null;
            low = "low";
            medium = null;
            high = "high";
            xhigh = "xhigh";
          };
          contextWindow = 262144; # matches fit-ctx on ncase-m1
          maxTokens = 65536;
          samplingParamsByThinkingLevel.off = {
            temperature = 0.7;
            top_p = 0.8;
            presence_penalty = 1.5;
          };
        }
      ];
    };

    context = ''
      # NixOS environment

      This system runs NixOS.

      - Get missing tools with Nix (e.g. `nix shell nixpkgs#<pkg>`). Don't
        install anything globally.
      - System configuration is a NixOS flake at `~/.config/nixos`. Never edit
        `/etc` or files managed by Home Manager directly.

      The sections below only apply when working on `.nix` files.

      ${codingAgent.rules.nixComments}
      ${codingAgent.rules.nixVerification}''
    + lib.optionalString hassIntegration.enable ''

      # Home Assistant

      The `homeassistant` MCP server gives access to Home Assistant. It only runs
      after the user enters `/hass` and logs in, so ask them to if it's needed.

      - Automations, scripts and dashboards are defined with Nix in
        `modules/nixos/services/home-assistant`. Add or change them there. Look
        up the real entity IDs instead of guessing.
      - The Nix config refers to entity IDs. When changing one also update every
        use of it in the config, then tell the user to rebuild homelab.
    '';

  };

  home.file = {
    "${configDir}/extensions/hooks.ts".source = hooksExtension;
    "${configDir}/extensions/footer.ts".source = footerExtension;
  }
  // lib.optionalAttrs hassIntegration.enable {
    "${configDir}/extensions/ha-mcp.ts".source = haMcpExtension;
  }
  // lib.mapAttrs' (
    name: source: lib.nameValuePair "${configDir}/skills/${name}" { inherit source; }
  ) inputs.nix-resources.claudeSkills;

  # Pi hot-reloads the active theme file
  ns.desktop.darkman.switchScripts.pi-coding-agent = theme: ''
    ${lib.getExe' pkgs.coreutils "install"} -Dm644 ${piTheme theme} ${themeFile}
  '';

  # Darkman doesn't run switch scripts at startup
  home.activation.piCodingAgentTheme = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
    theme=dark
    ${lib.optionalString darkman.enable ''
      if [[ $(${lib.getExe config.services.darkman.package} get 2>/dev/null) == light ]]; then
        theme=light
      fi
    ''}
    if [[ $theme == light ]]; then
      run install -Dm644 ${piTheme "light"} ${themeFile}
    else
      run install -Dm644 ${piTheme "dark"} ${themeFile}
    fi
  '';

  home.packages = [ piSync ];

  ns.persistence.directories = [
    ".config/pi"
  ]
  # Has backups of things ha-mcp changed
  ++ lib.optional hassIntegration.enable ".local/state/ha-mcp";
}
