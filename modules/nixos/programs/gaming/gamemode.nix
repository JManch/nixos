# GameMode is bloated and not necessary with good kernel schedulers. The only
# feature I was really using was the start/stop script. Gamemode also switches
# the power governer by default which I already do myself in lact and would
# rather control manually on laptops with TLP.

# This is my own "gamemode" implementation that:
# - Gives game scopes resource priority over other applications in the
#   graphical desktop slice by setting the scope's CPUWeight property. Steam
#   already runs games in their own app-steam-app<appid>-<pid>.scope. Other
#   games can be launched in a scope with gamemoderun.
# - Pulls in a gamemode@<scope>.service instance for every game scope that
#   runs profile start/stop scripts. Only the first game to activate gamemode
#   applies its profiles.
# - Profiles are taken from a GAMEMODE_PROFILES env var on any process in the
#   game's scope (e.g. Steam launch options), then scopeProfiles, then default.
{
  lib,
  cfg,
  pkgs,
  config,
}:
let
  inherit (lib)
    ns
    mkOption
    mkIf
    mkEnableOption
    types
    all
    hasAttr
    attrNames
    attrValues
    flatten
    sort
    stringLength
    concatStringsSep
    concatMapStrings
    getExe
    getExe'
    mapAttrsToList
    optionalString
    concatLines
    genAttrs
    ;
  inherit (config.${ns}.core) home-manager;
  quickshell = config.${ns}.hmNs.desktop.services.quickshell or { };
  profiles = (config.${ns}.hmNs.programs.gaming.gamemode.profiles or { }) // cfg.profiles;

  gamemoderun = pkgs.writeShellApplication {
    name = "gamemoderun";
    runtimeInputs = [ pkgs.app2unit ];
    text = ''
      exec app2unit -t scope -u "app-gamemode-$$.scope" -- "$@"
    '';
  };

  gamemodeSwitch = pkgs.writeShellApplication {
    name = "gamemode-switch";
    runtimeInputs = with pkgs; [
      coreutils
      findutils
      util-linux
      gnused
      systemd
    ];
    text = ''
      mode=$1
      inst=$2

      dir="$XDG_RUNTIME_DIR/gamemode"
      applied_file="$dir/applied"
      mkdir -p "$dir"
      exec 9>"$dir/lock"
      flock 9

      env_profiles() {
        local cgroup pid value
        cgroup=$(systemctl --user show -P ControlGroup "$1.scope" 2>/dev/null) || return 0
        [[ -n $cgroup && -d /sys/fs/cgroup$cgroup ]] || return 0
        while read -r pid; do
          value=$(tr '\0' '\n' 2>/dev/null < "/proc/$pid/environ" | sed -n 's/^GAMEMODE_PROFILES=//p' | head -n 1) || true
          if [[ -n $value ]]; then
            echo "''${value// /}"
            return
          fi
        done < <(find "/sys/fs/cgroup$cgroup" -name cgroup.procs -exec cat {} + 2>/dev/null)
      }

      resolve_profiles() {
        local value
        value=$(env_profiles "$1")
        if [[ -n $value ]]; then
          echo "$value"
          return
        fi

        case "$1" in
          ${concatMapStrings (key: ''
            app-${key}-*)
              echo "${concatStringsSep "," cfg.scopeProfiles.${key}}"
              return
              ;;
          '') (sort (a: b: stringLength a > stringLength b) (attrNames cfg.scopeProfiles))}
        esac

        echo default
      }

      run_profile() {
        case "$1:$2" in
          ${concatLines (
            mapAttrsToList (
              profile: profileCfg:
              concatMapStrings
                (mode: ''
                  ${mode}:${profile})
                    (
                      set +e
                      ${optionalString profileCfg.includeDefaultProfile profiles.default.${mode}}
                      ${profileCfg.${mode}}
                    ) || true
                    ;;
                '')
                [
                  "start"
                  "stop"
                ]
            ) profiles
          )}
          *) echo "Unknown gamemode profile '$2'" >&2 ;;
        esac
      }

      apply_profiles() {
        local profile_list
        IFS=',' read -r -a profile_list <<< "$2"
        for profile in "''${profile_list[@]}"; do
          run_profile "$1" "$profile"
        done
      }

      refresh_indicator() {
        ${if quickshell.enable or false then "${quickshell.ipc} shell refresh gamemode || true" else ":"}
      }

      applied_inst=""
      applied_profiles=""
      if [[ -s $applied_file ]]; then
        read -r applied_inst applied_profiles < "$applied_file"
      fi

      if [[ $mode == start ]]; then
        if [[ -n $applied_inst ]] &&
          [[ $(systemctl --user show -P ActiveState "gamemode@$applied_inst.service") =~ ^(active|activating)$ ]]; then
          exit 0
        fi
        profiles=$(resolve_profiles "$inst")
        apply_profiles start "$profiles"
        echo "$inst $profiles" > "$applied_file"
        refresh_indicator
      elif [[ $applied_inst == "$inst" ]]; then
        apply_profiles stop "$applied_profiles"
        rm -f "$applied_file"
        refresh_indicator
      fi
    '';
  };
in
{
  opts = {
    profiles = mkOption {
      type = types.attrsOf (
        types.submodule (
          { name, ... }:
          {
            options = {
              includeDefaultProfile = mkEnableOption "the default profile scripts in this profile";

              start = mkOption {
                type = with types; attrsOf lines;
                default = { };
                apply =
                  v:
                  concatLines (
                    mapAttrsToList (name': script: pkgs.writeShellScript "gamemode-${name}-start-${name'}" script) v
                  );
              };

              stop = mkOption {
                type = with types; attrsOf lines;
                default = { };
                apply =
                  v:
                  concatLines (
                    mapAttrsToList (name': script: pkgs.writeShellScript "gamemode-${name}-stop-${name'}" script) v
                  );
              };
            };
          }
        )
      );
      default = {
        default = {
          start = { };
          stop = { };
        };
      };
      description = ''
        Attribute set of Gamemode profiles with start/stop bash scripts.
      '';
    };

    scopePrefixes = mkOption {
      type = with types; listOf str;
      default = [
        "steam-"
        "gamemode-"
      ];
      description = ''
        Prefixes of game scope names, excluding the "app-" prefix, that
        activate gamemode. Must not match the launcher's own unit.
      '';
    };

    scopeProfiles = mkOption {
      type = with types; attrsOf (listOf str);
      default = { };
      example = {
        "steam-app1174180" = [ "monitor-60" ];
      };
      description = ''
        Gamemode profiles to apply for game scopes. Attribute names are scope
        name prefixes excluding the "app-" prefix and the trailing "-<id>".
        Overridden by GAMEMODE_PROFILES set in the game's environment. Scopes
        without a match use the default profile.
      '';
    };
  };

  asserts = [
    (all (v: v == false) (
      mapAttrsToList (
        profile: _: hasAttr profile (config.${ns}.hmNs.programs.gaming.gamemode.profiles or { })
      ) cfg.profiles
    ))
    "Home manager and NixOS must not define the same gamemode profiles"
    (all (p: builtins.match "[a-zA-Z0-9_-]+" p != null) (attrNames profiles))
    "Gamemode profile names must only contain alphanumeric characters, dashes and underscores"
    (all (p: hasAttr p profiles) (flatten (attrValues cfg.scopeProfiles)))
    "Gamemode scopeProfiles must only reference defined profiles"
  ];

  ns.userPackages = [ gamemoderun ];

  ns.system.desktop.uwsm.appUnitOverrides = genAttrs (map (p: "${p}.scope") cfg.scopePrefixes) (_: ''
    [Unit]
    Wants=gamemode@%N.service

    [Scope]
    # Systemd 263 defaults to per-app slices, where CPUWeight would not compete
    # with other apps
    Slice=app.slice
    CPUWeight=200
  '');

  systemd.user.services."gamemode@" = {
    path = lib.mkForce [ ];

    unitConfig.StopWhenUnneeded = true;

    serviceConfig = {
      Type = "oneshot";
      RemainAfterExit = true;
      # Delay profile start because sometimes a game fails to launch and
      # immediately stops (such as when a proton prefix is not selected). In
      # these cases we don't want to do an unnecessary monitor mode switch or
      # GPU profile change. ExecStop is NOT ran if the service is stopped
      # within 10 seconds.
      ExecStartPre = "${getExe' pkgs.coreutils "sleep"} 10";
      ExecStart = "${getExe gamemodeSwitch} start %i";
      ExecStop = "${getExe gamemodeSwitch} stop %i";
    };
  };

  ns.hm = mkIf home-manager.enable {
    ${ns}.desktop.services.quickshell.indicators.gamemode = {
      icon = "󰊴";
      text = "GameMode";
      check = "test -s \"$XDG_RUNTIME_DIR/gamemode/applied\"";
      onRightClick = "systemctl stop --user 'gamemode@*.service'";
    };
  };
}
