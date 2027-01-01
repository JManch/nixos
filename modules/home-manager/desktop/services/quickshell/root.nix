{
  lib,
  cfg,
  pkgs,
  config,
  hostname,
  osConfig,
}:
let
  inherit (lib)
    ns
    types
    mkOption
    mkEnableOption
    mapAttrs
    mapAttrs'
    filterAttrs
    genAttrs
    nameValuePair
    getExe
    getExe'
    optional
    optionalAttrs
    ;
  inherit (lib.${ns})
    addPatches
    isHyprland
    mkHyprBind
    mkHyprExec
    ;
  inherit (config.${ns}) desktop;
  inherit (config.${ns}.core) color-scheme;
  inherit (osConfig.${ns}.core) device;
  inherit (osConfig.${ns}.system) audio networking;
  inherit (osConfig.${ns}.hardware) bluetooth;
  inherit (desktop.services) darkman;

  laptop = device.type == "laptop";
  homeAssistant = device.hassIntegration.enable && cfg.homeAssistant != null;
  systemctl = getExe' pkgs.systemd "systemctl";
  darkmanExe = getExe config.services.darkman.package;
  launchApp = app: "${getExe pkgs.app2unit} -t service ${app}.desktop";
  nullOrStr =
    description:
    mkOption {
      type = with types; nullOr str;
      default = null;
      inherit description;
    };

  shellConfig = {
    inherit hostname;
    inherit (cfg)
      dictation
      indicators
      wallpapers
      ;
    homeAssistant =
      if homeAssistant then
        cfg.homeAssistant
        // {
          url = device.hassIntegration.endpoint;
          # Contains environment variables
          tokenFile = config.age.secrets.hassToken.path;
        }
      else
        null;
    zellij = config.${ns}.programs.shell.enable;
    shell = pkgs.runtimeShell;
    # Has to be undone to know the actual distance
    touchpadScrollFactor = builtins.fromJSON (
      toString desktop.hyprland.options.input.touchpad.scroll_factor
    );
    touchpadNaturalScroll = desktop.hyprland.options.input.touchpad.natural_scroll;

    palettes = mapAttrs (_: scheme: mapAttrs (_: color: "#${color}") scheme.palette) {
      inherit (color-scheme) dark light;
    };

    style = {
      inherit (desktop.style) cornerRadius borderWidth gapSize;
      roundingPower = desktop.hyprland.options.decoration.rounding_power;
      font = desktop.style.font.family;
    };

    bar = {
      inherit (cfg)
        bottom
        float
        autoHideWorkspaces
        workspaceIcons
        ;
      # Redrawing frequently isn't free. The stats are in the control center instead.
      clockSeconds = !laptop;
      systemStats = !laptop;
      height = 42; # ideally should be divisible by scaling factor to avoid an ugly line of pixels
    };

    # Follow the focused monitor on laptops for external monitor usage
    notificationMonitor = if laptop then null else device.primaryMonitor.name;

    devices = {
      battery = device.battery != null;
      bluetooth = bluetooth.enable;
      wifi = if networking.wireless.enable then networking.wireless.interface else null;
      # Rarely used so it's not worth showing that it's off
      hideDisabledWifi = networking.wireless.disableOnBoot;
      gpuBusyPath =
        if device.gpu.type == "amd" && device.gpu.hwmonId != null then
          "/sys/class/drm/renderD128/device/gpu_busy_percent"
        else
          null;
      powerProfiles = osConfig.services.tlp.pd.enable || osConfig.services.power-profiles-daemon.enable;
      networkInterfaces =
        optional (networking.wiredInterface != null) networking.wiredInterface
        ++ optional networking.wireless.enable networking.wireless.interface;
    };

    commands = {
      launch = [
        (getExe pkgs.app2unit)
        "-t"
        "service"
        "--"
      ];
      getTheme = if darkman.enable then "${darkmanExe} get" else null;
      toggleTheme = if darkman.enable then "${darkmanExe} toggle" else null;
      suspend = "${systemctl} suspend";
      hibernate = if osConfig.boot.resumeDevice != "" then "${systemctl} hibernate" else null;
      powerOff = "${systemctl} poweroff";
      reboot = "${systemctl} reboot";
      systemMonitor = if config.${ns}.programs.shell.btop.enable then launchApp "btop" else null;
      audioMixer = if audio.enable then launchApp "com.saivert.pwvucontrol" else null;
      bluetoothManager = launchApp "bluetui";
      wifiManager = launchApp (
        if networking.wireless.backend == "wpa_supplicant" then "wpa_gui" else "impala"
      );
      recorder = getExe pkgs.wl-screenrec;
      # Slurp reads predefined regions from stdin and waits for it to be closed
      selectRegion = pkgs.writeShellScript "select-region" ''
        exec ${getExe pkgs.slurp} -d -b "#00000080" -c "#${color-scheme.dark.palette.base0D}" \
          -w ${toString desktop.style.borderWidth} < /dev/null
      '';
      recordingsDir = config.xdg.userDirs.extraConfig.RECORDINGS;
      iw = getExe pkgs.iw;
      ip = getExe' pkgs.iproute2 "ip";
      iwctl = getExe' pkgs.iwd "iwctl";
      notifySend = getExe pkgs.libnotify;
      visualiser = [
        (getExe pkgs.cava)
        "-p"
        (pkgs.writeText "cava-config" ''
          [general]
          bars = 72
          framerate = 60
          # Stop after a few seconds of silence
          sleep_timer = 3

          [input]
          method = pipewire
          source = auto

          [output]
          method = raw
          channels = mono
          data_format = ascii
          ascii_max_range = 1000
        '')
      ];
      notifyFile = lib.${ns}.notifyFile pkgs;
      pomodoroSound = "${getExe' pkgs.pipewire "pw-play"} --volume 0.4 ${pkgs.sound-theme-freedesktop}/share/sounds/freedesktop/stereo/complete.oga";
    }
    // optionalAttrs config.${ns}.programs.shell.enable {
      # Requests to zellij can get stuck
      zellijGoToTab = pkgs.writeShellScript "zellij-go-to-tab" ''
        timeout -k 1 2 ${getExe pkgs.zellij} --session "$1" action go-to-tab-by-id "$2"
      '';
      # Prints an object for each pane in all sessions that has a status. Finished and
      # failed ones no longer count once they have been looked at.
      zellijPanes = pkgs.writeShellScript "zellij-panes" ''
        zellij="timeout -k 1 2 ${getExe pkgs.zellij}"
        for session in $($zellij list-sessions --short); do
          $zellij --session "$session" action list-panes --json | ${getExe pkgs.jq} -c --arg session "$session" '.[]
            | select(.attention | (.status | IN("Working", "NeedsYou")) or ((.status | IN("Done", "Failed")) and (.seen | not)))
            | . as $pane
            | { $session, tab: .tab_id } + (.attention | {
              status: ({ Working: "working", NeedsYou: "needsYou", Failed: "failed", Done: "done" }[.status]),
              seen,
              time: .since_ms,
              name: (.detail.command.text // .detail.app // .detail.title // "Zellij"),
              # Agents usually put their current task in the title
              description: (if .detail.command then null else .detail.title // $pane.title end)
            })'
        done
      '';
    };
  };

  shell = pkgs.runCommand "quickshell-config" { } ''
    cp -r ${./shell} $out
    chmod u+w $out
    cp ${(pkgs.formats.json { }).generate "config.json" shellConfig} $out/config.json
  '';
in
{
  enableOpt = true;
  noChildren = true;
  exclude = [ "shell" ];

  asserts = [
    (isHyprland config)
    "Quickshell requires Hyprland"
    osConfig.programs.uwsm.enable
    "Quickshell requires UWSM to be enabled"
    (networking.wireless.enable -> networking.wireless.backend == "iwd")
    "The quickshell wifi toggle requires iwd"
  ];

  opts = {
    bottom = mkEnableOption "positioning the bar at the bottom";

    float = mkOption {
      type = types.bool;
      default = !laptop;
      description = "Whether to add gaps and curved borders around the bar";
    };

    autoHideWorkspaces = mkOption {
      type = types.listOf types.str;
      default = [ ];
      description = ''
        List of workspace names that, when activated, cause the bar on that
        monitor to automatically hide.
      '';
    };

    workspaceIcons = mkOption {
      type = with types; attrsOf str;
      default = { };
      example = {
        GAME = "󱎓";
      };
      description = "Icons to display instead of the name for named workspaces";
    };

    wallpapers = genAttrs [ "dark" "light" ] (
      theme:
      mkOption {
        type = types.listOf types.str;
        default = [ ];
        description = ''
          Paths of wallpapers for the ${theme} theme. If there is more than one, a
          different one is selected each day based on the date.
        '';
      }
    );

    dictation = mkOption {
      type = with types; nullOr (attrsOf (listOf (either str package)));
      default = null;
      description = ''
        Commands used for dictation, null to disable it:
        - record: writes raw audio to a file until it's terminated
        - transcribeGpu, transcribeCpu: loads the model, waits for its input to be closed
          and then prints what was said in the file
        - paste: pastes text into the focused window
        - copy: copies text
      '';
    };

    indicators = mkOption {
      type = types.attrsOf (
        types.submodule (
          { config, ... }:
          {
            options = {
              icon = mkOption {
                type = types.str;
                description = "Icon to display when active";
              };

              text = mkOption {
                type = types.str;
                default = "";
                description = "Text to display when active";
              };

              title = mkOption {
                type = types.str;
                default = config.text;
                defaultText = "The value of text";
                description = "Name to display when the status changes";
              };

              osd = mkOption {
                type = types.bool;
                default = true;
                description = "Whether to briefly show when the status changes";
              };

              unit = nullOrStr ''
                Home Manager user service, without the suffix, that the indicator
                represents. The indicator is refreshed as the service starts and stops.
              '';

              check = mkOption {
                type = types.str;
                default = "[[ $(${systemctl} show --user -P ActiveState ${config.unit}.service) =~ ^(active|activating)$ ]]";
                defaultText = "Whether the unit is active";
                description = ''
                  Bash command that exits successfully if the indicator is active. Runs
                  once on startup and whenever `''${ipc} shell refresh <name>` is called.
                '';
              };

              onClick = nullOrStr "Command to run on left click";
              onRightClick = nullOrStr "Command to run on right click";
              onMiddleClick = nullOrStr "Command to run on middle click";
            };
          }
        )
      );
      default = { };
      description = "Service statuses to display in the bar whilst they are active";
    };

    homeAssistant = mkOption {
      type = types.nullOr (
        types.submodule {
          options = {
            room = mkOption {
              type = types.str;
              example = "joshua";
              description = "Home Assistant room ID";
            };

            lights = mkOption {
              type = types.listOf (
                types.submodule {
                  options = {
                    id = mkOption {
                      type = types.str;
                      example = "joshua_lamp_bed";
                      description = "Light entity ID";
                    };

                    name = mkOption {
                      type = types.str;
                      description = "Name to display";
                    };

                    icon = mkOption {
                      type = types.str;
                      default = "󰌵";
                      description = "Icon to display";
                    };
                  };
                }
              );
              default = [ ];
              description = "Lights that can be individually toggled";
            };

            spotlights = mkOption {
              type = with types; listOf (listOf str);
              default = [ ];
              description = "Entity IDs of ceiling spotlights in each row, as seen from above";
            };

            blinds = mkOption {
              type = types.listOf (
                types.submodule {
                  options = {
                    id = mkOption {
                      type = types.str;
                      example = "joshua_blind_garden";
                      description = "Cover entity ID";
                    };

                    name = mkOption {
                      type = types.str;
                      description = "Name to display";
                    };
                  };
                }
              );
              default = [ ];
              description = "Blinds that can be individually controlled";
            };

            airConditioning = nullOrStr "Climate entity ID of the air conditioning";
            underfloorHeating = nullOrStr "Climate entity ID of the underfloor heating";
            temperature = nullOrStr "Entity ID of the temperature sensor";
          };
        }
      );
      default = null;
      description = ''
        Room to control from the control center. Requires the device to have
        hass integration enabled.
      '';
    };

    ipc = mkOption {
      type = types.str;
      readOnly = true;
      # Profile path because this gets embedded in units that shouldn't be
      # restarted on quickshell updates
      default = "${config.home.profileDirectory}/bin/qs -c shell ipc call";
      description = ''
        Command prefix for controlling the shell. List targets and functions with
        `qs -c shell ipc show`.
      '';
    };
  };

  programs.quickshell = {
    enable = true;
    package =
      (addPatches pkgs.quickshell [
        # Requests would replace the active one, which then never finishes
        "quickshell-polkit-queue.patch"
        # Otherwise it loses track of named workspaces that have an ID
        "quickshell-find-workspace-by-id.patch"
      ]).overrideAttrs
        (old: {
          buildInputs = old.buildInputs ++ optional homeAssistant pkgs.qt6.qtwebsockets;
        });
    configs.shell = shell;
    activeConfig = "shell";
    systemd.enable = true;
  };

  systemd.user.services = {
    quickshell = {
      Unit = {
        Requisite = [ "graphical-session.target" ];
        PartOf = [ "graphical-session.target" ];
        X-Restart-Triggers = [ "${shell}" ];
      };

      Service = {
        Environment = [ "QS_ICON_THEME=${config.gtk.iconTheme.name}" ];
      };
    };
  }
  // mapAttrs' (
    name: indicator:
    nameValuePair indicator.unit {
      Service = {
        ExecStartPost = [ "-${cfg.ipc} shell refresh ${name}" ];
        ExecStopPost = [ "-${cfg.ipc} shell refresh ${name}" ];
      };
    }
  ) (filterAttrs (_: i: i.unit != null) cfg.indicators);

  ns.persistence.directories = [ ".local/state/quickshell" ];

  ns.desktop = {
    services.quickshell.workspaceIcons.GAME = "󱎓";

    darkman.switchScripts.quickshell = theme: "${cfg.ipc} theme set ${theme} || true";

    programs.locker = {
      preLockScript = "${cfg.ipc} notifs pause";
      postUnlockScript = "${cfg.ipc} notifs resume";
    };

    hyprland = {
      binds = [
        (mkHyprExec "mod" "B" "${cfg.ipc} bar toggle")
        (mkHyprBind "mod_shift" "N" ''hl.dsp.global("shell:dismiss-announcement")'')
        (mkHyprExec "mod_shift_ctrl" "B" "systemctl restart --user quickshell")
      ];

      # The shell does its own animations
      extraConf = # lua
        ''
          hl.layer_rule({ match = { namespace = "^shell-.*" }, no_anim = true })
        '';
    };
  };
}
