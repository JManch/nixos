{
  lib,
  pkgs,
  config,
  osConfig,
  inputs,
}:
let
  inherit (inputs.nix-resources.secrets) fqDomain;
  inherit (inputs.nix-colors.lib.conversions) hexToRGB;
  codingAgent = import ../../../../lib/coding-agent.nix { inherit lib pkgs inputs; };
  configDir = "${config.xdg.configHome}/pi";
  colorScheme = config.${lib.ns}.core.color-scheme;
  darkman = config.${lib.ns}.desktop.services.darkman;
  themeFile = "${configDir}/themes/base16.json";
  # IDs must match the llama-cpp worker model names on ncase-m1
  defaultModel = "muse-glimmer-1.5-30b";

  # Pi caches compiled extensions here. Created on the host because the jail
  # can only mount directories that exist.
  mountCache = codingAgent.jailCombinators.add-runtime ''
    ${lib.getExe' pkgs.coreutils "mkdir"} -p ~/.cache/pi
    RUNTIME_ARGS+=(--bind ~/.cache/pi ~/.cache/pi)
  '';

  # Pi has no --add-dir flag so tell it about the directories in the prompt
  describeAddDirs = codingAgent.jailCombinators.add-runtime ''
    if ((''${#_add_dirs[@]})); then
      set -- --append-system-prompt "You also have read-write access to these directories outside the working directory:$(printf '\n- %s' "''${_add_dirs[@]}")" "$@"
    fi
  '';

  package = codingAgent.jail {
    name = "pi";
    pkg = pkgs.pi-coding-agent;
    inherit configDir;
    hostName = osConfig.networking.hostName;
    env = {
      NPM_CONFIG_PREFIX = "${configDir}/npm/";
      PI_CODING_AGENT_DIR = configDir;
      PI_OFFLINE = "1";
      LLAMA_BASE_URL = "https://llm.${fqDomain}";
      EDITOR = lib.getExe pkgs.${lib.ns}.nvim;
    };
    extraPkgs = [ pkgs.nodejs_latest ];
    # Only set by pi-hass, which passes the MCP server URL to the jail
    extraFwdEnv = [ "PI_HASS_MCP_URL" ];
    extraJailOptions = [
      mountCache
      describeAddDirs
    ];
  };

  inherit (osConfig.${lib.ns}.core.device) hassIntegration;

  # Only loaded by pi-hass. Tools are deferred because declaring all of them
  # uses about 65k tokens.
  hassExtension = pkgs.writeText "pi-hass.ts" ''
    import type { ExtensionAPI } from "@earendil-works/pi-coding-agent";

    export default function (pi: ExtensionAPI) {
      pi.registerMcpServer("homeassistant", {
        url: process.env.PI_HASS_MCP_URL!,
        exposure: "deferred",
        description: "Control and inspect Home Assistant devices, lights, automations and entities",
      });
    }
  '';

  piHass = codingAgent.hass {
    name = "pi-hass";
    agent = "pi";
    exe = lib.getExe package;
    inherit (hassIntegration) endpoint;
    inherit (config.xdg) stateHome;
    extraWrapperArgs = [ "--set HASS_PI_EXTENSION ${hassExtension}" ];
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
        // Models that cannot disable thinking (e.g. Glimmer) need the lowest
        // effort and room for the reasoning to finish before the title itself
        const budget =
          ctx.model!.reasoning && ctx.model!.thinkingLevelMap?.off === null
            ? { maxTokens: 512, reasoningEffort: "low" as const }
            : { maxTokens: 30 };
        const response = await ctx.modelRegistry.complete(
          ctx.model!,
          {
            systemPrompt:
              "Write a title of 2 to 5 words for a chat that starts with the user's message. " +
              "Don't answer the message. Reply with only the title in sentence case, without quotes or punctuation.",
            messages: [{ role: "user", content: [{ type: "text", text: prompt.slice(0, 4000) }], timestamp: Date.now() }],
          },
          // The server only handles one request at a time so this might have to wait
          { ...budget, signal: AbortSignal.timeout(300_000), cacheRetention: "none" },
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

  # Whilst the agent is working Pi steers on enter and queues on the follow-up
  # key. This swaps them. Not done by swapping the keybinds because the follow-up
  # key sends built-in commands and !bash to the model as plain text.
  queueExtension = pkgs.writeText "pi-queue.ts" ''
    import type { ExtensionAPI } from "@earendil-works/pi-coding-agent";

    export default function (pi: ExtensionAPI) {
      pi.on("input", ({ text, images, source, streamingBehavior }) => {
        // Messages sent below come back here with the "extension" source
        if (source !== "interactive" || !streamingBehavior) return;
        pi.sendUserMessage(images?.length ? [{ type: "text", text }, ...images] : text, {
          deliverAs: streamingBehavior === "steer" ? "followUp" : "steer",
          expandPromptTemplates: true,
        });
        return { action: "handled" };
      });
    }
  '';

  # The context size that llama-cpp loads a model with depends on how much VRAM
  # is free. Pi's llama.cpp provider reads the actual size but only refreshes at
  # startup, which PI_OFFLINE disables, or when running /llama. Until a model has
  # been loaded once the server only knows its trained context, which is far
  # larger than what fits, so fit-ctx is used instead.
  contextExtension = pkgs.writeText "pi-context.ts" ''
    import type { ExtensionAPI, ExtensionContext } from "@earendil-works/pi-coding-agent";

    const provider = "llama.cpp";

    // The minimum context of an unloaded model, if `contextWindow` is just its
    // trained context rather than a size it previously ran with
    const fitContext = async (id: string, contextWindow: number): Promise<number | undefined> => {
      const headers = process.env.LLAMA_API_KEY ? { Authorization: "Bearer " + process.env.LLAMA_API_KEY } : undefined;
      const url = process.env.LLAMA_BASE_URL!.replace(/\/+$/, "") + "/models";
      const response = await fetch(url, { headers, signal: AbortSignal.timeout(3000) });
      const { data } = (await response.json()) as { data: any[] };
      const entry = data.find((model) => model.id === id);
      if (!entry || entry.meta?.n_ctx || entry.context_length !== contextWindow) return;
      const args: string[] = entry.status?.args ?? [];
      const index = args.indexOf("--fit-ctx");
      const size = index === -1 ? 0 : Number(args[index + 1]);
      return size > 0 && size < contextWindow ? size : undefined;
    };

    export default function (pi: ExtensionAPI) {
      const sync = async (ctx: ExtensionContext) => {
        // Pi has no models until the first refresh and uses a placeholder
        const missing = !ctx.model || ctx.model.provider === "unknown";
        if (!missing && ctx.model!.provider !== provider) return;
        const id = missing ? "${defaultModel}" : ctx.model!.id;
        // Keeps the last known models if the server is unreachable
        await ctx.modelRegistry
          .refresh({ providers: [provider], allowNetwork: true, signal: AbortSignal.timeout(3000) })
          .catch(() => undefined);
        let model = ctx.modelRegistry.find(provider, id);
        if (!model) return;
        const size = await fitContext(id, model.contextWindow).catch(() => undefined);
        if (size) model = { ...model, contextWindow: size, maxTokens: size };
        const current = ctx.model;
        // Another model was selected while refreshing
        if (!missing && current?.id !== id) return;
        if (model.contextWindow === current?.contextWindow && model.reasoning === current.reasoning) return;
        const thinking = pi.getThinkingLevel();
        await pi.setModel(model);
        // Setting the model resets the level to the default. Keep the default if
        // the level was only off because thinking support wasn't known until the
        // model loaded.
        if (!missing && current!.reasoning) pi.setThinkingLevel(thinking);
      };

      pi.on("session_start", (_event, ctx) => sync(ctx));
      pi.on("model_select", (_event, ctx) => sync(ctx));
      // The first request loads the model. This is awaited so the size is
      // correct before Pi checks if it needs to compact.
      pi.on("message_end", async (event, ctx) => {
        if (event.message.role === "assistant") await sync(ctx);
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

    const formatDuration = (ms: number) => {
      const seconds = Math.round(ms / 1000);
      const minutes = Math.floor(seconds / 60);
      if (minutes === 0) return seconds + "s";
      if (minutes < 60) return minutes + "m " + (seconds % 60) + "s";
      return Math.floor(minutes / 60) + "h " + (minutes % 60) + "m";
    };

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

      // Generation speed, excluding prompt processing. Token counts are only
      // known once a message ends so until then estimate from the text length.
      let speed: string | undefined;
      let firstDelta: number | undefined;
      let chars = 0;
      let charsPerToken = 4;
      pi.on("message_start", (event) => {
        if (event.message.role !== "assistant") return;
        firstDelta = undefined;
        chars = 0;
      });
      pi.on("message_update", (event) => {
        const update = event.assistantMessageEvent;
        if (!("delta" in update)) return;
        firstDelta ??= performance.now();
        chars += update.delta.length;
        const seconds = (performance.now() - firstDelta) / 1000;
        if (seconds >= 1) speed = "~" + Math.round(chars / charsPerToken / seconds);
      });
      pi.on("message_end", (event) => {
        if (event.message.role !== "assistant" || firstDelta === undefined) return;
        const seconds = (performance.now() - firstDelta) / 1000;
        const tokens = event.message.usage.output;
        // Too short to measure, or aborted before usage was reported
        if (tokens < 20 || seconds <= 0) return;
        speed = (tokens / seconds).toFixed(1);
        if (chars > 0) charsPerToken = chars / tokens;
        requestRender();
      });

      // How long the last prompt took, including tools, retries and compaction
      let promptStart: number | undefined;
      let duration: string | undefined;
      pi.on("before_agent_start", () => {
        promptStart ??= performance.now();
        duration = undefined;
      });
      pi.on("agent_settled", () => {
        if (promptStart === undefined) return;
        duration = formatDuration(performance.now() - promptStart);
        promptStart = undefined;
        requestRender();
      });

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

              if (duration) items.duration = theme.fg("muted", "took ") + theme.fg("text", duration);
              if (speed) items.speed = theme.fg("text", speed) + theme.fg("muted", " tok/s");

              const model = (ctx.model?.name ?? "no model") + " (" + pi.getThinkingLevel() + ")";
              items.model = theme.inverse(theme.bold(theme.fg("accent", " " + model + " ")));

              const join = (keys: string[], separator: string) =>
                keys.flatMap((key) => items[key] ?? []).join(separator);
              const layout = () => ({
                left: join(["branch", "diff"], " "),
                middle: items.name ?? "",
                right: [items.duration, items.speed, join(["ctx", "tokens"], " "), items.model].filter(Boolean).join("  "),
              });

              let bar = layout();
              const needed = () =>
                [bar.left, bar.middle, bar.right].filter(Boolean).reduce((sum, s) => sum + visibleWidth(s) + 2, -2);
              for (const key of ["tokens", "branch", "name", "ctx", "diff", "speed", "duration"]) {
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

  # Shows llama.cpp's prompt processing progress. Based on the llama-cpp-stats
  # extension, which patches fetch for every request. Here that is only done for
  # compaction and branch summaries because Pi doesn't run the provider request
  # hooks for them. Chats use the hooks so that title requests aren't included.
  prefillExtension = pkgs.writeText "pi-prefill.ts" ''
    import type { ExtensionAPI, ExtensionContext } from "@earendil-works/pi-coding-agent";

    // `processed` and `total` include the `cache` tokens restored from the
    // prompt cache, but `time_ms` only covers the ones that weren't cached
    type Progress = { total: number; cache: number; processed: number; time_ms: number };

    const MAX_RATE_POINTS = 20;
    const WIDGET_KEY = "prefill";

    let active = false;
    let previous: Progress | undefined;
    const rateHistory: { processed: number; tps: number }[] = [];

    const formatDuration = (seconds: number) => {
      const total = Math.round(seconds);
      return total < 60 ? total + "s" : Math.floor(total / 60) + "m " + (total % 60) + "s";
    };

    // Linear regression: fit TPS = slope * processed + intercept
    const fitRateCurve = (): { slope: number; intercept: number } | null => {
      const n = rateHistory.length;
      if (n < 2) return null;
      let sumX = 0, sumY = 0, sumXY = 0, sumX2 = 0;
      for (const pt of rateHistory) {
        sumX += pt.processed;
        sumY += pt.tps;
        sumXY += pt.processed * pt.tps;
        sumX2 += pt.processed * pt.processed;
      }
      const denom = n * sumX2 - sumX * sumX;
      if (denom === 0) return null;
      const slope = (n * sumXY - sumX * sumY) / denom;
      const intercept = (sumY - slope * sumX) / n;
      return { slope, intercept };
    };

    // Integrate dt/dx = 1 / (slope * x + intercept) from processed to total.
    const estimateEtaSec = (processed: number, total: number): number => {
      const fit = fitRateCurve();
      if (!fit) return 0;
      const { slope, intercept } = fit;
      const avgTps = rateHistory.reduce((s, p) => s + p.tps, 0) / rateHistory.length;
      if (Math.abs(slope) < 0.001 || slope * total + intercept <= 0 || slope * processed + intercept <= 0) {
        return avgTps > 0 ? (total - processed) / avgTps : 0;
      }
      const ratio = (slope * total + intercept) / (slope * processed + intercept);
      return ratio > 0 ? Math.log(ratio) / slope : 0;
    };

    const progressMessage = (progress: Progress): string => {
      const work = progress.total - progress.cache;
      const done = Math.max(0, progress.processed - progress.cache);
      const ratio = Math.min(1, done / work);
      const filled = Math.round(ratio * 20);
      const text = "Prefilling... " + "█".repeat(filled) + "░".repeat(20 - filled) + " " + Math.round(ratio * 100) + "%";

      // The first report has nothing to measure a rate against
      const tokens = previous ? progress.processed - previous.processed : 0;
      const ms = previous ? progress.time_ms - previous.time_ms : 0;
      if (tokens > 0 && ms > 0) {
        rateHistory.push({ processed: done, tps: tokens / (ms / 1000) });
        if (rateHistory.length > MAX_RATE_POINTS) rateHistory.shift();
      }
      const latest = rateHistory.at(-1);
      if (!latest) return text;
      const eta = estimateEtaSec(done, work);
      return text + " · " + formatDuration(eta > 0 ? eta : (work - done) / latest.tps) + " · " + latest.tps.toFixed(1) + " tok/s";
    };

    const resetProgress = () => {
      previous = undefined;
      rateHistory.length = 0;
    };

    const readChunks = async (body: ReadableStream<Uint8Array>, onChunk: (chunk: any) => void) => {
      const decoder = new TextDecoder();
      let buffer = "";
      for await (const bytes of body) {
        buffer += decoder.decode(bytes, { stream: true });
        const lines = buffer.split("\n");
        buffer = lines.pop()!;
        for (const line of lines) {
          if (line.startsWith("data: {")) onChunk(JSON.parse(line.slice(6)));
        }
      }
    };

    let endSummary = () => {};

    // Pi's spinner ignores the working message while summarising so the progress
    // is shown in a widget above the editor instead
    const beginSummary = (ctx: ExtensionContext, signal: AbortSignal) => {
      endSummary();
      if (!ctx.hasUI || ctx.model?.provider !== "llama.cpp") return;
      const { ui } = ctx;
      const originalFetch = globalThis.fetch;
      let ended = false;
      let shown: string | undefined;
      const show = (line: string | undefined) => {
        if (ended || line === shown) return;
        shown = line;
        ui.setWidget(WIDGET_KEY, line === undefined ? undefined : [line]);
      };

      const summaryFetch: typeof fetch = async (input, init) => {
        const url = input instanceof Request ? input.url : String(input);
        if (ended || !url.endsWith("/chat/completions") || typeof init?.body !== "string") return originalFetch(input, init);
        const response = await originalFetch(input, {
          ...init,
          body: JSON.stringify({ ...JSON.parse(init.body), return_progress: true }),
        });
        if (!response.ok || !response.body) return response;

        resetProgress();
        // Usage is only reported at the end so until then estimate the tokens.
        // Speculative decoding can put several in one chunk.
        let chunks = 0;
        let chars = 0;
        void readChunks(response.clone().body!, (chunk) => {
          const progress: Progress | undefined = chunk.prompt_progress;
          if (progress) {
            show(progress.processed < progress.total ? progressMessage(progress) : undefined);
            previous = progress;
          }
          const delta = chunk.choices?.[0]?.delta;
          const text = (delta?.reasoning_content ?? "") + (delta?.content ?? "");
          if (!text) return;
          chunks++;
          chars += text.length;
          const tokens = Math.max(chunks, Math.round(chars / 6));
          show("Generating... " + (tokens < 1000 ? tokens : (tokens / 1000).toFixed(1) + "k") + " tok");
        })
          // Pi handles errors and aborts through its own copy of the response
          .catch(() => undefined)
          .finally(() => show(undefined));
        return response;
      };

      endSummary = () => {
        show(undefined);
        ended = true;
        signal.removeEventListener("abort", endSummary);
        if (globalThis.fetch === summaryFetch) globalThis.fetch = originalFetch;
        endSummary = () => {};
      };
      // No event is sent when a branch summary is cancelled
      signal.addEventListener("abort", endSummary);
      globalThis.fetch = summaryFetch;
    };

    export default function (pi: ExtensionAPI) {
      pi.on("session_before_compact", (event, ctx) => beginSummary(ctx, event.signal));
      pi.on("session_compact", () => endSummary());
      pi.on("session_compact_failed", () => endSummary());
      pi.on("session_before_tree", (event, ctx) => {
        if (event.preparation.userWantsSummary) beginSummary(ctx, event.signal);
      });
      pi.on("session_tree", () => endSummary());
      // Or when one fails
      pi.on("before_agent_start", () => endSummary());
      pi.on("session_shutdown", () => endSummary());

      pi.on("before_provider_request", (event, ctx) => {
        resetProgress();
        active = ctx.hasUI && ctx.model?.provider === "llama.cpp" && !!event.payload && typeof event.payload === "object";
        if (active) return { ...(event.payload as Record<string, unknown>), return_progress: true };
      });

      pi.on("provider_stream_event", (event, ctx) => {
        if (!active) return;
        const progress = (event.data as { prompt_progress?: Progress } | null)?.prompt_progress;
        if (!progress) return;
        ctx.ui.setWorkingMessage(progress.processed < progress.total ? progressMessage(progress) : undefined);
        previous = progress;
      });

      // Also runs when a request fails or is aborted while prefilling
      pi.on("message_end", (event, ctx) => {
        if (event.message.role !== "assistant" || !active) return;
        active = false;
        ctx.ui.setWorkingMessage();
      });
    }
  '';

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

      # Pi sets its process title to "pi"
      if pgrep -x pi >/dev/null || ssh "$host" pgrep -x pi >/dev/null; then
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
in
{
  programs.pi-coding-agent = {
    enable = true;
    inherit package configDir;

    # Pi stores state in settings.json
    mutableSettings = true;
    settings = {
      defaultProvider = "llama.cpp";
      inherit defaultModel;
      defaultThinkingLevel = "high";
      theme = "base16";
      tuiMode = "fullscreen";
      compaction = {
        enabled = true;
        reserveTokens = 32768;
        keepRecentTokens = 40000;
      };
      httpIdleTimeoutMs = 30 * 60 * 1000;
      # Set explicitly because removing it would not clear the old value that
      # disabled builtin:llama.cpp from the mutable settings
      extensions = [ ];
    };

    # Steers because queueExtension swaps steering and follow-ups
    keybindings."app.message.followUp" = "ctrl+enter";

    # Models are discovered from the llama.cpp server at runtime.
    context = ''
      ${codingAgent.rules.nixos}

      # Finding documentation

      You have internet access through `curl`, but no web search.

      - Check local sources first: the code, `--help`, man pages and the Nix
        store.
      - Only fetch URLs you were given or found in a local source. Don't guess
        them.
      - If you still don't have the answer after a few attempts, stop and ask
        the user for the documentation. Say exactly what you need to know and
        which page would likely have it. The user is happy to search for you.
      - Never present a guess as fact. Say what you couldn't confirm.

      ${codingAgent.rules.playwright}
      The sections below only apply when working on `.nix` files.

      ${codingAgent.rules.nixComments}
      ${codingAgent.rules.nixVerification}'';
  };

  home.file = {
    "${configDir}/extensions/hooks.ts".source = hooksExtension;
    "${configDir}/extensions/footer.ts".source = footerExtension;
    "${configDir}/extensions/context.ts".source = contextExtension;
    "${configDir}/extensions/prefill.ts".source = prefillExtension;
    "${configDir}/extensions/queue.ts".source = queueExtension;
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

  home.packages = [
    piSync
    codingAgent.inspect
    codingAgent.paste
  ]
  ++ lib.optional hassIntegration.enable piHass;

  ns.persistence.directories = [
    ".cache/pi"
    ".config/pi"
  ];
}
