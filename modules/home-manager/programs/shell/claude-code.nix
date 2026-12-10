{
  lib,
  pkgs,
  config,
  osConfig,
  inputs,
}:
let
  configDir = "${config.xdg.configHome}/claude";
  jail = inputs.jailed-agents.lib.${pkgs.stdenv.hostPlatform.system};
  inherit (jail.internals.jail) combinators;

  # Bind directories passed with --add-dir read-write. Mounts are fixed at
  # startup so /add-dir can't work. To add a dir to a running session, exit and
  # resume with `claude --continue --add-dir <dir>`.
  mountAddDirs = combinators.add-runtime ''
    _add_dir=0
    for _arg in "$@"; do
      case $_arg in
        --add-dir) _add_dir=1; continue ;;
        --add-dir=*) _dir=''${_arg#--add-dir=} ;;
        -*) _add_dir=0; continue ;;
        *) [[ $_add_dir == 1 ]] || continue; _dir=$_arg ;;
      esac
      if _dir=$(${pkgs.coreutils}/bin/realpath -e -- "$_dir" 2>/dev/null) && [[ -d $_dir ]]; then
        RUNTIME_ARGS+=(--bind "$_dir" "$_dir")
      fi
    done
  '';

  # Created on the host before the jail starts so it's always mounted, even if
  # claude-paste hasn't been run yet
  mountResources = combinators.add-runtime ''
    _resources="''${XDG_RUNTIME_DIR:-/run/user/$(${pkgs.coreutils}/bin/id -u)}/claude-resources"
    ${pkgs.coreutils}/bin/mkdir -p "$_resources"
    RUNTIME_ARGS+=(--ro-bind "$_resources" "$_resources")
  '';

  claudePaste = pkgs.writeShellApplication {
    name = "claude-paste";
    runtimeInputs = with pkgs; [
      wl-clipboard
      coreutils
    ];
    text = ''
      dir="''${XDG_RUNTIME_DIR:-/run/user/$(id -u)}/claude-resources"
      mkdir -p "$dir"
      file="$dir/$(date +%Y%m%d-%H%M%S).png"
      if ! wl-paste --type image/png > "$file" 2>/dev/null || [[ ! -s $file ]]; then
        rm -f "$file"
        echo "No image in clipboard" >&2
        exit 1
      fi
      wl-copy "$file"
      echo "$file"
    '';
  };

  jailedClaudeCode =
    jail.makeJailedAgent {
      name = "claude";
      pkg = pkgs.claude-code;
      configPaths = [ configDir ];
      env.CLAUDE_CONFIG_DIR = configDir;
      # Hostname defaults to "jail" which breaks nh's default host. Must be set
      # before the network combinator.
      baseJailOptions = [
        (combinators.set-hostname osConfig.networking.hostName)
      ]
      ++ jail.commonJailOptions;

      # Also required because home-manager symlinks skills and settings into
      # the store
      enableNix = true;
      # System registry so nixpkgs# etc. resolve to our pinned flake inputs
      extraReadonlyDirs = [ "/etc/nix/registry.json" ];

      extraJailOptions = with combinators; [
        # For nh diffs against the running system
        (try-readonly "/run/current-system")
        (try-readwrite (noescape "~/.remote-builds"))
        (try-readwrite (noescape "~/.cache/nix"))
        mountAddDirs
        mountResources
      ];
    }
    # home-manager uses the version to pick a plugin loading mechanism
    // {
      inherit (pkgs.claude-code) version meta;
    };

  inherit (inputs.nix-colors.lib.conversions) hexToRGB hexToRGBString;
  colorScheme = config.${lib.ns}.core.color-scheme;
  darkman = config.${lib.ns}.desktop.services.darkman;
  themeFile = "${configDir}/themes/base16.json";

  # Blend base16 colour a into b by weight t, for tinted diff backgrounds
  mix =
    a: b: t:
    "rgb(${
      lib.concatMapStringsSep "," toString (
        lib.zipListsWith (x: y: builtins.floor (x * t + y * (1 - t) + 0.5)) (hexToRGB a) (hexToRGB b)
      )
    })";

  claudeTheme =
    mode:
    let
      p = colorScheme.${mode}.palette;
      c = name: "#${p.${name}}";
    in
    pkgs.writeText "claude-theme-${mode}.json" (
      builtins.toJSON {
        name = "Base16";
        base = mode;
        overrides = {
          claude = c "base09";
          claudeShimmer = c "base0A";
          clawd_body = c "base09";
          clawd_background = c "base00";
          briefLabelClaude = c "base09";
          briefLabelYou = c "base0D";
          text = c "base05";
          inverseText = c "base00";
          inactive = c "base04";
          inactiveShimmer = c "base05";
          subtle = c "base03";
          promptBorder = c "base03";
          promptBorderShimmer = c "base04";
          permission = c "base0D";
          permissionShimmer = c "base0C";
          suggestion = c "base0D";
          remember = c "base0D";
          ide = c "base0D";
          professionalBlue = c "base0D";
          planMode = c "base0C";
          background = c "base0C";
          autoAccept = c "base0E";
          autoAcceptShimmer = c "base0E";
          skill = c "base0E";
          merged = c "base0E";
          effortUltra = c "base0E";
          bashBorder = c "base0E";
          success = c "base0B";
          error = c "base08";
          warning = c "base0E";
          warningShimmer = c "base0E";
          chromeYellow = c "base0A";
          fastMode = c "base09";
          fastModeShimmer = c "base0A";
          rate_limit_fill = c "base0D";
          rate_limit_empty = c "base02";
          diffAdded = mix p.base0B p.base00 0.25;
          diffRemoved = mix p.base08 p.base00 0.25;
          diffAddedDimmed = mix p.base0B p.base00 0.12;
          diffRemovedDimmed = mix p.base08 p.base00 0.12;
          diffAddedWord = mix p.base0B p.base00 0.5;
          diffRemovedWord = mix p.base08 p.base00 0.5;
          userMessageBackground = c "base01";
          userMessageBackgroundHover = c "base02";
          composerSidebarBackground = c "base01";
          bashMessageBackgroundColor = c "base01";
          memoryBackgroundColor = c "base01";
          selectionBg = c "base02";
          red_FOR_SUBAGENTS_ONLY = c "base08";
          orange_FOR_SUBAGENTS_ONLY = c "base09";
          yellow_FOR_SUBAGENTS_ONLY = c "base0A";
          green_FOR_SUBAGENTS_ONLY = c "base0B";
          cyan_FOR_SUBAGENTS_ONLY = c "base0C";
          blue_FOR_SUBAGENTS_ONLY = c "base0D";
          purple_FOR_SUBAGENTS_ONLY = c "base0E";
          pink_FOR_SUBAGENTS_ONLY = c "base0F";
        };
      }
    );

  statusLinePalette =
    mode:
    let
      rgb = name: hexToRGBString ";" colorScheme.${mode}.palette.${name};
    in
    lib.concatStringsSep " " [
      "bg='${rgb "base00"}'"
      "dim='${rgb "base04"}'"
      "text='${rgb "base05"}'"
      "accent='${rgb "base0D"}'"
      "green='${rgb "base0B"}'"
      "red='${rgb "base08"}'"
      "icons='${deviconsTable mode}'"
    ];

  # Extension -> icon -> colour table from the same devicons pin nvf uses for
  # Neovim
  devicons =
    let
      pin = (lib.importJSON "${inputs.nvf}/npins/sources.json").pins.nvim-web-devicons;
    in
    pkgs.fetchzip { inherit (pin) url hash; };

  deviconsTable =
    mode:
    pkgs.runCommand "claude-devicons-${mode}.tsv" { nativeBuildInputs = [ pkgs.lua ]; } ''
      lua -e '
        local t = dofile("${devicons}/lua/nvim-web-devicons/${
          if mode == "dark" then "default" else "light"
        }/icons_by_file_extension.lua")
        for ext, v in pairs(t) do
          local r, g, b = v.color:match("#(%x%x)(%x%x)(%x%x)")
          print(string.format("%s\t%s\t%d;%d;%d", ext, v.icon, tonumber(r, 16), tonumber(g, 16), tonumber(b, 16)))
        end
      ' > $out
    '';

  statusLine = pkgs.writeShellApplication {
    name = "claude-statusline";
    runtimeInputs = with pkgs; [
      jq
      git
      gnused
      gawk
      coreutils
    ];
    text = ''
      export LC_ALL=C.UTF-8
      # The theme file is swapped by darkman so it tracks light/dark mode
      if [[ $(jq -r '.base' ${themeFile} 2>/dev/null) == light ]]; then
        ${statusLinePalette "light"}
      else
        ${statusLinePalette "dark"}
      fi

      input=$(cat)
      # Unit separator since read collapses consecutive empty tab fields
      IFS=$'\x1f' read -r model effort dir ctx five_h five_h_reset seven_d added removed vim_mode \
        session_name tokens duration_ms cache_warm cache_expires < <(
        jq -r '[
          .model.display_name,
          (.effort.level // ""),
          .workspace.current_dir,
          (.context_window.used_percentage // "" | tostring),
          (.rate_limits.five_hour.used_percentage // "" | tostring),
          (.rate_limits.five_hour.resets_at // "" | tostring),
          (.rate_limits.seven_day.used_percentage // "" | tostring),
          (.cost.total_lines_added // 0 | tostring),
          (.cost.total_lines_removed // 0 | tostring),
          (.vim.mode // ""),
          (.session_name // ""),
          (.context_window.total_input_tokens // 0 | tostring),
          (.cost.total_duration_ms // 0 | tostring),
          (if .prompt_cache then (.prompt_cache.warm | tostring) else "" end),
          (.prompt_cache.expires_at // "" | tostring)
        ] | join("\u001f")' <<<"$input"
      )

      fg() { printf '\e[38;2;%sm' "$1"; }
      reset=$'\e[0m'

      pct() { printf '%s%s%%%s' "$(fg "$text")" "''${1%.*}" "$reset"; }

      # Claude doesn't pass the terminal width, so read it from the nearest
      # ancestor whose stdin is the terminal (claude itself)
      columns() {
        local p=$PPID size
        while ((p > 1)); do
          if size=$(stty size <"/proc/$p/fd/0" 2>/dev/null); then
            echo "''${size#* }"
            return
          fi
          read -r _ _ _ p _ <"/proc/$p/stat" 2>/dev/null || return
        done
      }

      visible_length() {
        local s
        # shellcheck disable=SC2001
        s=$(sed 's/\x1b\[[0-9;]*m//g' <<<"$1")
        echo "''${#s}"
      }

      fmt_tokens() {
        local n=$1
        if ((n >= 1000000)); then
          printf '%d.%dM' $((n / 1000000)) $((n % 1000000 / 100000))
        elif ((n >= 1000)); then
          printf '%dk' $((n / 1000))
        else
          printf '%d' "$n"
        fi
      }

      fmt_duration() {
        local s=$(($1 / 1000))
        if ((s >= 3600)); then
          printf '%dh%dm' $((s / 3600)) $((s % 3600 / 60))
        elif ((s >= 60)); then
          printf '%dm' $((s / 60))
        else
          printf '%ds' "$s"
        fi
      }

      label() { printf '%s%s%s' "$(fg "$dim")" "$1" "$reset"; }
      value() { printf '%s%s%s' "$(fg "$text")" "$1" "$reset"; }
      block() { printf '\e[1m%s\e[48;2;%sm %s %s' "$(fg "$bg")" "$accent" "$1" "$reset"; }

      declare -A item
      [[ -n $vim_mode ]] && item[mode]=$(block "''${vim_mode^^}")
      if branch=$(git -C "$dir" --no-optional-locks branch --show-current 2>/dev/null) && [[ -n $branch ]]; then
        item[branch]="$(fg "$accent") $branch$reset"
      fi
      item[diff]="$(fg "$green")+$added $(fg "$red")-$removed$reset"
      if [[ -n $ctx ]]; then
        item[ctx]="$(label ctx) $(pct "$ctx")"
        item[tokens]=$(value "$(fmt_tokens "$tokens")")
      fi
      item[duration]="$(label time) $(value "$(fmt_duration "$duration_ms")")"

      # Icon for the repo's most common file type, cached since ls-files is
      # slow in large repos and this runs every few seconds
      project_icon() {
        local root cache ext glyph colour
        root=$(git -C "$dir" rev-parse --show-toplevel 2>/dev/null) || return 0
        cache="/tmp/claude-statusline-ext-$(md5sum <<<"$root" | cut -c1-16)"
        if [[ -f $cache ]] && (($(date +%s) - $(stat -c %Y "$cache") < 300)); then
          ext=$(<"$cache")
        else
          ext=$(git -C "$root" ls-files |
            sed -n 's|.*[^/]\.\([^./]*\)$|\1|p' |
            sort | uniq -c | sort -rn |
            awk -v t="$icons" 'BEGIN { FS = "\t"; while ((getline l < t) > 0) { split(l, a, "\t"); k[a[1]] = 1 }; FS = " " } k[$2] { print $2; exit }')
          printf '%s' "$ext" >"$cache"
        fi
        [[ -n $ext ]] || return 0
        IFS=$'\t' read -r _ glyph colour < <(awk -F '\t' -v e="$ext" '$1 == e { print; exit }' "$icons")
        printf '\e[38;2;%sm%s%s ' "$colour" "$glyph" "$reset"
      }

      item[name]="$(project_icon)$(value "''${session_name:-''${dir/#$HOME/\~}}")"

      if [[ -n $cache_warm ]]; then
        remaining=$((''${cache_expires:-0} - $(date +%s)))
        if [[ $cache_warm == true ]] && ((remaining > 0)); then
          if ((remaining >= 60)); then
            item[cache]="$(label cache) $(value "$((remaining / 60))m")"
          else
            item[cache]="$(label cache) $(value "''${remaining}s")"
          fi
        else
          item[cache]="$(label cache) $(label cold)"
        fi
      fi
      if [[ -n $five_h ]]; then
        item[five]="$(label 5h) $(pct "$five_h")"
        [[ -n $five_h_reset ]] && item[reset]="$(label ↻) $(value "$(date -d "@$five_h_reset" +%H:%M)")"
      fi
      [[ -n $seven_d ]] && item[seven]="$(label 7d) $(pct "$seven_d")"
      model_label="$model"
      [[ -n $effort ]] && model_label+=" ($effort)"
      item[model]=$(block "$model_label")

      join() {
        local out="" prev="" k
        for k in "$@"; do
          [[ -n ''${item[$k]:-} ]] || continue
          if [[ -n $out ]]; then
            case "$prev $k" in
              "branch diff" | "ctx tokens" | "five reset") out+=" " ;;
              *) out+="  " ;;
            esac
          fi
          out+=''${item[$k]}
          prev=$k
        done
        printf '%s' "$out"
      }

      left_keys=(mode branch diff ctx tokens duration)
      right_keys=(cache five reset seven model)
      # Least important first. The mode and model blocks are never dropped.
      drop_order=(duration reset seven cache tokens branch name five ctx diff)

      render() {
        left=$(join "''${left_keys[@]}")
        right=$(join "''${right_keys[@]}")
        middle=''${item[name]:-}
        l=$(visible_length "$left") m=$(visible_length "$middle") r=$(visible_length "$right")
      }

      render
      # Claude truncates the status line 4 columns short of the terminal width
      if cols=$(columns) && [[ -n $cols ]]; then
        width=$((cols - 4))
        for k in "''${drop_order[@]}"; do
          need=$((l + r + 2))
          ((m > 0)) && need=$((need + m + 2))
          ((need <= width)) && break
          unset "item[$k]"
          render
        done
      else
        width=$((l + m + r + 4))
      fi

      if ((m == 0)); then
        gap=$((width - l - r))
        ((gap < 2)) && gap=2
        printf '%s%*s%s' "$left" "$gap" "" "$right"
        exit 0
      fi

      # Centre the middle on the whole bar, but keep two columns from either side
      start=$(((width - m) / 2))
      ((start > width - r - m - 2)) && start=$((width - r - m - 2))
      ((start < l + 2)) && start=$((l + 2))
      gap1=$((start - l))
      gap2=$((width - start - m - r))
      ((gap2 < 2)) && gap2=2
      printf '%s%*s%s%*s%s' "$left" "$gap1" "" "$middle" "$gap2" "" "$right"
    '';
  };

  nixFmtHook = pkgs.writeShellApplication {
    name = "claude-nix-fmt-hook";
    runtimeInputs = with pkgs; [
      jq
      git
      coreutils
    ];
    text = ''
      file=$(jq -r '.tool_input.file_path // empty')
      [[ $file == *.nix && -f $file ]] || exit 0
      root=$(git -C "$(dirname "$file")" rev-parse --show-toplevel 2>/dev/null) || exit 0
      [[ -f $root/flake.nix ]] || exit 0
      # Fails without output if the flake has no formatter
      cd "$root" && nix fmt -- "$file" &>/dev/null || true
    '';
  };
in
{
  programs.claude-code = {
    enable = true;
    package = jailedClaudeCode;
    inherit configDir;

    settings = {
      agentPushNotifEnabled = false;
      switchModelsOnFlag = false;
      env.CLAUDE_CODE_DISABLE_NONESSENTIAL_TRAFFIC = "1";
      attribution = {
        commit = "";
        pr = "";
      };
      cleanupPeriodDays = 36500;
      editorMode = "vim";
      tui = "fullscreen";
      vimInsertModeRemaps.jk = "<Esc>";
      spinnerTipsEnabled = false;
      theme = "custom:base16";
      autoCompactEnabled = false;
      hooks.PostToolUse = [
        {
          matcher = "Edit|Write|MultiEdit";
          hooks = [
            {
              type = "command";
              command = lib.getExe nixFmtHook;
            }
          ];
        }
      ];
      statusLine = {
        type = "command";
        command = lib.getExe statusLine;
        padding = 0;
        hideVimModeIndicator = true;
        # Keeps the cache timer and session time ticking between events
        refreshInterval = 10;
      };
      permissions.deny = [
        "Bash(git push)"
        "Bash(git push *)"
        "Bash(git * push)"
        "Bash(git * push *)"
      ];
    };

    rules.nixos = ''
      # NixOS environment

      This system runs NixOS. Claude Code runs in a bubblewrap sandbox with
      access to the Nix daemon. Only a few tools are on `PATH`.

      - Get missing tools with Nix (e.g. `nix shell nixpkgs#<pkg>`). Don't
        install anything globally.
      - System configuration is a NixOS flake at `~/.config/nixos`. Never edit
        `/etc` or files managed by Home Manager directly.
      - Images the user shares are saved to `/run/user/<uid>/claude-resources`
        (read-only). If they mention a screenshot or image without a path, look
        at the newest file there.
    '';

    rules.nix-comments = ''
      ---
      paths:
        - "**/*.nix"
      ---

      # Comments in Nix files

      Keep comments to a minimum.

      - Only add a comment to explain something complex that isn't obvious
        from the code itself, e.g. a workaround or a non-obvious constraint.
      - Keep comments short and to the point. Usually one line.
      - Don't add comments that restate what the code does, describe an
        option's obvious purpose, or label sections.
      - Don't explain your change in a comment. That belongs in your reply,
        not the file.
    '';

    # Attrset form links each skill dir individually so mutable skills in
    # skills/ are kept
    skills = inputs.nix-resources.claudeSkills;
  };

  # Claude hot-reloads custom themes so darkman can swap the file at runtime.
  # Darkman doesn't run switch scripts at startup so set the initial theme on
  # activation.
  ns.desktop.darkman.switchScripts.claude-code = theme: ''
    ${lib.getExe' pkgs.coreutils "install"} -Dm644 ${claudeTheme theme} ${themeFile}
  '';

  home.activation.claudeCodeTheme = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
    theme=dark
    ${lib.optionalString darkman.enable ''
      if [[ $(${lib.getExe config.services.darkman.package} get 2>/dev/null) == light ]]; then
        theme=light
      fi
    ''}
    if [[ $theme == light ]]; then
      run install -Dm644 ${claudeTheme "light"} ${themeFile}
    else
      run install -Dm644 ${claudeTheme "dark"} ${themeFile}
    fi
  '';

  home.file."${configDir}/keybindings.json".text = builtins.toJSON {
    "$schema" = "https://www.schemastore.org/claude-code-keybindings.json";
    bindings = [
      {
        context = "Global";
        bindings."ctrl+d" = null;
      }
      {
        context = "Scroll";
        bindings = {
          "ctrl+u" = "scroll:halfPageUp";
          "ctrl+d" = "scroll:halfPageDown";
        };
      }
    ];
  };

  home.packages = [
    claudePaste
    (pkgs.writeShellScriptBin "claude-unjailed" ''
      exec ${lib.getExe pkgs.claude-code} "$@"
    '')
  ];

  ns.persistence.directories = [ ".config/claude" ];
}
