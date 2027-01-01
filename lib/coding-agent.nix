# Shared between the coding agent modules
{
  lib,
  pkgs,
  inputs,
}:
let
  devicons =
    let
      pin = (lib.importJSON "${inputs.nvf}/npins/sources.json").pins.nvim-web-devicons;
    in
    pkgs.fetchzip { inherit (pin) url hash; };

  jailLib = inputs.jailed-agents.lib.${pkgs.stdenv.hostPlatform.system};
  jailCombinators = jailLib.internals.jail.combinators;
in
{
  inherit jailCombinators;

  # Extension -> icon -> colour table from the same devicons pin nvf uses for
  # Neovim
  deviconsTable =
    mode:
    pkgs.runCommand "devicons-${mode}.tsv" { nativeBuildInputs = [ pkgs.lua ]; } ''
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

  # Saves a clipboard image to agent-resources, mounted read-only into the
  # jail, and puts its path on the clipboard for pasting into the agent
  paste = pkgs.writeShellApplication {
    name = "agent-paste";
    runtimeInputs = with pkgs; [
      wl-clipboard
      coreutils
    ];
    text = ''
      dir="''${XDG_RUNTIME_DIR:-/run/user/$(id -u)}/agent-resources"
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

  # Opens a shell in the root file system of a running agent jail
  inspect = pkgs.writeShellApplication {
    name = "agent-inspect";
    runtimeInputs = with pkgs; [
      coreutils
      fzf
      gawk
      gnused
      procps
    ];
    text = ''
      usage() {
        echo "Usage: agent-inspect [-p] [PATH]"
        echo "Open a shell at PATH (default /) in the file system of a running agent jail"
        echo "  -p  print the host path instead of opening a shell"
      }

      print=false
      while getopts "ph" opt; do
        case $opt in
          p) print=true ;;
          h) usage; exit ;;
          *) usage >&2; exit 1 ;;
        esac
      done
      shift $((OPTIND - 1))
      path="''${1:-/}"

      jails=()
      for pid in $(pgrep -x bwrap); do
        # The outer bwrap process stays in the host's mount namespace. Only the
        # inner one is PID 1 of its own namespace.
        [[ $(awk '/^NSpid:/ && NF > 2 { print $NF }' "/proc/$pid/status" 2>/dev/null) == 1 ]] || continue
        name=$(tr '\0' '\n' 2>/dev/null < "/proc/$pid/cmdline" | sed -n '/^AGENT_JAIL$/{n;p}') || continue
        [[ -n $name ]] || continue
        agent=$(pgrep -o -P "$pid") || continue
        cwd=$(readlink "/proc/$agent/cwd") || continue
        jails+=("$agent"$'\t'"$name"$'\t'"$cwd")
      done

      case ''${#jails[@]} in
        0) echo "No running agent jails" >&2; exit 1 ;;
        1) jail=''${jails[0]} ;;
        *) jail=$(printf '%s\n' "''${jails[@]}" | fzf --height=~50% --header="Select an agent jail") || exit ;;
      esac
      IFS=$'\t' read -r agent name cwd <<< "$jail"

      target="/proc/$agent/root/''${path#/}"
      if [[ $print == true ]]; then
        echo "$target"
        exit
      fi
      echo "Inspecting $name jail (PID $agent, $cwd)" >&2
      cd "$target"
      exec "''${SHELL:-bash}"
    '';
  };

  # Bubblewrap jail for a coding agent, as used for Claude Code. Mounts only
  # the config dir, the working dir and the paths below read-write
  jail =
    {
      name,
      pkg,
      configDir,
      hostName,
      env ? { },
      extraPkgs ? [ ],
      extraFwdEnv ? [ ],
      extraJailOptions ? [ ],
      # Whether the agent has its own --add-dir flag. If not it's stripped.
      nativeAddDir ? false,
    }:
    let
      commonJailOptions = with jailCombinators; [
        (try-readwrite (noescape "~/.cache/nix"))
        (try-readonly "/run/current-system") # for nh diffs against the running system
        (try-readwrite (noescape "~/.remote-builds"))
        (try-readwrite (noescape "~/.config/nixos"))
      ];
      # Bind directories passed with --add-dir read-write. Mounts are fixed at
      # startup so to add a dir to a running session, exit and resume with
      # `--continue --add-dir <dir>`.
      mountAddDirs = jailCombinators.add-runtime ''
        _args=("$@")
        _rest=()
        _add_dirs=()
        _mode=
        while (($#)); do
          _arg=$1
          case $_arg in
            --) break ;;
            --add-dir) _mode=first; shift; continue ;;
            --add-dir=*) _mode=single; _arg=''${_arg#--add-dir=} ;;
            -*) _mode= ;;
          esac
          if [[ -n $_mode ]] && _dir=$(${pkgs.coreutils}/bin/realpath -e -- "$_arg" 2>/dev/null) && [[ -d $_dir ]]; then
            _add_dirs+=("$_dir")
            RUNTIME_ARGS+=(--bind "$_dir" "$_dir")
            if [[ $_mode == single ]]; then _mode=""; else _mode="more"; fi
          elif [[ $_mode == first || $_mode == single ]]; then
            echo "${name}: --add-dir: not a directory: $_arg" >&2
            exit 1
          else
            _rest+=("$_arg")
          fi
          shift
        done
        set -- ${if nativeAddDir then ''"''${_args[@]}"'' else ''"''${_rest[@]}" "$@"''}
      '';
      # Created on the host before the jail starts so it's always mounted,
      # even if agent-paste hasn't been run yet
      mountResources = jailCombinators.add-runtime ''
        _resources="''${XDG_RUNTIME_DIR:-/run/user/$(${pkgs.coreutils}/bin/id -u)}/agent-resources"
        ${pkgs.coreutils}/bin/mkdir -p "$_resources"
        RUNTIME_ARGS+=(--ro-bind "$_resources" "$_resources")
      '';
    in
    (jailLib.makeJailedAgent {
      inherit
        name
        pkg
        extraPkgs
        ;
      # Identifies the jail for agent-inspect
      env = env // {
        AGENT_JAIL = name;
      };
      configPaths = [ configDir ];
      fwdEnv = [
        "ZELLIJ"
        "ZELLIJ_SESSION_NAME"
        "ZELLIJ_PANE_ID"
        "COLORTERM"
        "TERM_PROGRAM"
        "TERM_PROGRAM_VERSION"
        "ALACRITTY_WINDOW_ID"
      ]
      ++ extraFwdEnv;
      # Hostname defaults to "jail" which breaks nh's default host. Must be set
      # before the network combinator.
      baseJailOptions = [ (jailCombinators.set-hostname hostName) ] ++ jailLib.commonJailOptions;
      # Home Manager symlinks skills and settings into the store
      enableNix = true;
      enableGitWorktrees = true;
      # System registry so nixpkgs# etc. resolve to our pinned flake inputs
      extraReadonlyDirs = [ "/etc/nix/registry.json" ];
      extraJailOptions = commonJailOptions ++ [ mountAddDirs ] ++ extraJailOptions ++ [ mountResources ];
    })
    // lib.optionalAttrs (pkg ? version) { inherit (pkg) version; }
    // lib.optionalAttrs (pkg ? meta) { inherit (pkg) meta; };

  # Launches an agent with temporary access to Home Assistant
  hass =
    {
      name,
      agent,
      exe,
      endpoint,
      stateHome,
      extraWrapperArgs ? [ ],
    }:
    let
      haMcp = pkgs.ha-mcp.overridePythonAttrs {
        # Tests of the Home Assistant component fail
        doCheck =
          assert lib.assertMsg (pkgs.ha-mcp.version == "9.1.0") "ha-mcp tests might pass now";
          false;
      };
    in
    pkgs.writers.writePython3Bin name {
      flakeIgnore = [
        "E501"
        "W503"
      ];
      makeWrapperArgs = [
        "--set HASS_URL ${endpoint}"
        "--set HASS_MCP ${lib.getExe' haMcp "ha-mcp-web"}"
        "--set HASS_AGENT ${agent}"
        "--set HASS_EXE ${exe}"
        "--set HA_MCP_CONFIG_DIR ${stateHome}/ha-mcp"
        "--suffix PATH : ${lib.makeBinPath [ pkgs.xdg-utils ]}"
      ]
      ++ extraWrapperArgs;
    } (builtins.readFile ../modules/home-manager/programs/shell/hass.py);

  rules = {
    nixos = ''
      # NixOS environment

      This system runs NixOS. You run in a bubblewrap sandbox with access to
      the Nix daemon. Only a few tools are on `PATH`.

      - Get missing tools with Nix (e.g. `nix shell nixpkgs#<pkg>`). Don't
        install anything globally.
      - System configuration is a NixOS flake at `~/.config/nixos`. Never edit
        `/etc` or files managed by Home Manager directly.
      - Images the user shares are saved to `/run/user/<uid>/agent-resources`
        (read-only). If they mention a screenshot or image without a path, look
        at the newest file there.
    '';

    playwright = ''
      # Playwright

      Browsers downloaded by `playwright install` don't run on NixOS. Don't try
      to fix them with wrappers or `LD_LIBRARY_PATH`. Use the ones from nixpkgs:

      - Set `PLAYWRIGHT_BROWSERS_PATH` to the output of
        `nix build --no-link --print-out-paths nixpkgs#playwright-driver.browsers`
        and `PLAYWRIGHT_SKIP_VALIDATE_HOST_REQUIREMENTS=true`.
      - Each Playwright version only works with its own browser builds. The
        project's version must match the major and minor version of
        `nix eval --raw nixpkgs#playwright-driver.version`.
      - There is no display so always launch browsers headless. Don't set the
        executable path.
    '';

    nixComments = ''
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

    nixVerification = ''
      # Verifying Nix changes

      Don't evaluate, build or otherwise verify simple Nix changes. The user
      catches problems when they rebuild.

      - Simple changes, such as small edits that follow an existing pattern
        or change option values, need no verification. Make the change and
        report it.
      - Only run `nix eval`, `nix build`, `nix flake check` or similar when
        the change is complex or risky, e.g. new modules, non-trivial Nix
        logic, or refactors touching many files, or when the user asks.
      - If you do verify, run the single narrowest check that covers the
        change. Don't build whole system closures to check one option.
    '';
  };
}
