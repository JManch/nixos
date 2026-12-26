self: lib: ns:
let
  inherit (lib)
    attrNames
    filterAttrs
    imap0
    pathExists
    optional
    hasAttr
    elem
    getExe
    getExe'
    genAttrs
    head
    findFirst
    optionalString
    mod
    elemAt
    concatMap
    singleton
    optionalAttrs
    nixosSystem
    optionals
    hasPrefix
    hasSuffix
    mkBefore
    removeSuffix
    assertMsg
    isAttrs
    isDerivation
    mapAttrsToList
    ;
  pins = import ../.tack;
  installFlags = import ./install-flags.nix;

  nsPackages =
    final: prev:
    let
      inherit (final.lib) callPackageWith makeScope packagesFromDirectoryRecursive;
      newScope =
        # Because both `prev.callPackage` and `final.callPackage` always pass `final`
        # packages as arguments we need to manually pass in the `prev` package set so
        # that we can avoid infinite recursion for packages like `brightnessctl` where
        # we want to overlay our custom package back into primary package set scope
        # https://discourse.nixos.org/t/why-does-prev-callpackage-use-packages-from-final/25263

        # The arg here is the packages defined in the scope.
        scopePkgs:
        callPackageWith (
          final
          // {
            inherit
              lib # use our extended lib
              self
              pins
              prev
              scopePkgs
              ;
          }
        );
    in
    makeScope newScope (
      scopeFinal:
      packagesFromDirectoryRecursive {
        inherit newScope;
        inherit (scopeFinal) callPackage; # use the `callPackage` we defined for the scope
        directory = ../packages;
      }
    );
in
{
  inherit ns;
  ${ns} = (import ./module-wrapper.nix lib ns) // {
    mkHost = hostname: username: system: extraModules: {
      name = hostname;
      value = nixosSystem {
        specialArgs = {
          inherit (self) inputs;
          inherit
            self
            hostname
            username
            pins
            installFlags
            ;
        };
        modules = [
          {
            nixpkgs.hostPlatform = system;
            nixpkgs.buildPlatform = "x86_64-linux";
            nixpkgs.overlays = mkBefore [
              (final: prev: {
                ${ns} = nsPackages final prev;
              })

              # Merge our packages from nix-resources flake
              (
                final: prev:
                let
                  inherit (self.inputs.nix-resources.overlays) nsPackages minecraftPlugins;
                in
                {
                  ${ns} = prev.${ns}.overrideScope (
                    scopeFinal: scopePrev:
                    (nsPackages final scopeFinal)
                    // {
                      # Have to manually merge the sub-scopes. Wish there was a
                      # nicer way to do all of this...
                      minecraft-plugins = scopePrev.minecraft-plugins.overrideScope (
                        scopeFinal': _: minecraftPlugins final scopeFinal'
                      );
                    }
                  );
                }
              )
            ];
          }
          ../modules/nixos
        ]
        ++ optional (pathExists ../hosts/${hostname}) ../hosts/${hostname}
        # Raspberry-pi-nix does not have an enable option so we have to
        # conditionally import like this
        ++ optionals (hasPrefix "pi" hostname) [
          ../modules/nixos/hardware/raspberry-pi.nix
        ]
        ++ extraModules;
      };
    };

    mkDroidHost = hostname: {
      name = hostname;
      value =
        let
          inherit (self.inputs) nixpkgs nix-on-droid;
          system = "aarch64-linux";
        in
        nix-on-droid.lib.nixOnDroidConfiguration {
          pkgs = import nixpkgs {
            inherit system;
            config = {
              allowUnfree = true;
              overlays = mkBefore [
                (final: prev: {
                  ${ns} = nsPackages final prev;
                })
                nix-on-droid.overlays.default
              ];
            };
          };
          modules = [
            ../hosts/${hostname}
            ../modules/nixos/hardware/nix-on-droid.nix
          ];
          extraSpecialArgs = {
            inherit (self) inputs;
            inherit
              lib
              self
              hostname
              pins
              ;
          };
        };
    };

    forEachSystem =
      f:
      genAttrs [ "x86_64-linux" "aarch64-linux" ] (
        system:
        f (
          import self.inputs.nixpkgs {
            inherit system;
            config.allowUnfree = true;
            overlays = [
              (final: prev: {
                ${ns} = nsPackages final prev;
              })
            ];
          }
        )
      );

    # We use an unorthodox pkgs reference here because pkgs will not be in the
    # first layer of arguments if it is not explicitly added to the module
    # parameters.
    flakePkgs =
      args: flake:
      args.inputs.${flake}.packages.${args.options._module.args.value.pkgs.stdenv.hostPlatform.system};

    # Packages our flake exposes
    # Attrs are not compatible with `nix flake show` so this should be exposed through `legacyPackages`
    flakePackages = pkgs: filterAttrs (_: v: isDerivation v || isAttrs v) pkgs.${ns};

    addPatches =
      pkg: patches:
      pkg.overrideAttrs (oldAttrs: {
        patches =
          (oldAttrs.patches or [ ]) ++ (map (p: if hasPrefix "/" p then p else ../patches + "/${p}") patches);
      });

    hostIp = hostname: self.nixosConfigurations.${hostname}.config.${ns}.core.device.address;
    hostVPNIp = hostname: self.nixosConfigurations.${hostname}.config.${ns}.core.device.vpnAddress;
    hostIps =
      hostname:
      let
        inherit (self.nixosConfigurations.${hostname}.config.${ns}.core.device)
          address
          altAddresses
          vpnAddress
          ;
      in
      optional (address != null) address ++ optional (vpnAddress != null) vpnAddress ++ altAddresses;

    # Adding multiple EXIT traps in a bash script is a pain because they
    # overwrite each other. This makes that easier.
    exitTrapBuilder = # bash
      ''
        exit_trap_command=""
        function call_exit_traps {
          eval "$exit_trap_command"
        }
        trap call_exit_traps EXIT

        function add_exit_trap {
          local to_add=$1
          if [ -z "$exit_trap_command" ]; then
            exit_trap_command="$to_add"
          else
            exit_trap_command="$exit_trap_command; $to_add"
          fi
        }
      '';

    # Command that briefly displays the result of an action. Uses the quickshell
    # OSD if it is enabled, otherwise sends a notification.
    #
    # When to use the OSD rather than a notification:
    # - OSD: immediate feedback for something the user just did that can be read at
    #   a glance and doesn't matter seconds later. This includes simple failures
    #   such as "No player running".
    # - Notification: anything that happens by itself, needs attention, can be
    #   clicked or takes time to read, such as a failed service, a saved
    #   screenshot or an error message.
    #
    # Usage:
    #   status <icon> <title> <status> <on|off|alert>
    #   level <icon> <title> <status> <percent>
    #   brightness <percent>
    #   volume
    osdCommand =
      pkgs: quickshell:
      if quickshell.enable or false then
        "${quickshell.ipc} osd"
      else
        pkgs.writeShellScript "osd-notify" ''
          notify() {
            title=$1 body=$2
            shift 2
            # The hint replaces the previous notification with the same title
            exec ${getExe pkgs.libnotify} --transient -t 2000 \
              -h "string:x-canonical-private-synchronous:$title" "$@" -- "$title" "$body"
          }

          case "$1" in
            status) notify "$3" "$4" ;;
            level) notify "$3" "$4" -h "int:value:$5" ;;
            brightness) notify "Brightness" "$2%" -h "int:value:$2" ;;
            volume)
              read -r _ volume muted < <(${getExe' pkgs.wireplumber "wpctl"} get-volume @DEFAULT_AUDIO_SINK@)
              percent=$((10#''${volume/./}))
              notify "Volume" "$percent%''${muted:+ $muted}" -h "int:value:$percent"
              ;;
          esac
        '';

    # Script that sends a notification which shows a file in the file manager when
    # clicked. Takes the file followed by arguments for notify-send.
    notifyFile =
      pkgs:
      pkgs.writeShellScript "notify-file" ''
        file=$1
        shift
        action=$(${getExe pkgs.libnotify} --action default=Show "$@")
        if [[ $action == "default" ]]; then
          ${getExe' pkgs.systemd "busctl"} --user call org.freedesktop.FileManager1 /org/freedesktop/FileManager1 \
            org.freedesktop.FileManager1 ShowItems ass 1 "file://$file" "" ||
            ${getExe' pkgs.xdg-utils "xdg-open"} "$(dirname "$file")"
        fi
      '';

    getMonitorByNumber =
      osConfig: number:
      let
        inherit (osConfig.${ns}.core.device) monitors;
      in
      findFirst (m: m.number == number) (head monitors) monitors;

    getMonitorByName =
      osConfig: name:
      let
        inherit (osConfig.${ns}.core.device) monitors;
      in
      findFirst (m: m.name == name) (head monitors) monitors;

    getHyprlandMonitorConfig =
      m:
      {
        inherit (m) scale transform;
        disabled = !m.enabled;
        output = m.name;
        mode = "${toString m.width}x${toString m.height}@${toString m.refreshRate}";
        position = "${toString m.position.x}x${toString m.position.y}";
      }
      // optionalAttrs (m.iccProfile != null) {
        icc = m.iccProfile;
      }
      // optionalAttrs (m.mirror != null) {
        mirror = m.mirror;
      };

    asserts =
      asserts:
      concatMap (a: a) (
        imap0 (
          i: elem:
          if (mod i 2) == 0 then
            singleton {
              assertion = elem;
              message = (elemAt asserts (i + 1));
            }
          else
            [ ]
        ) asserts
      );

    hardeningBaseline =
      config: overrides:
      {
        DynamicUser = true;
        LockPersonality = true;
        NoNewPrivileges = true;
        PrivateUsers = true; # has to be false for CAP_NET_BIND_SERVICE
        PrivateDevices = true;
        PrivateMounts = true;
        PrivateTmp = true;
        ProtectSystem = "strict"; # does not apply to service directories like StateDirectory
        ProtectHome = true;
        ProtectControlGroups = true;
        ProtectClock = true;
        ProtectProc = "invisible";
        ProcSubset = "pid";
        ProtectHostname = true;
        ProtectKernelLogs = true;
        ProtectKernelModules = true;
        ProtectKernelTunables = true;
        RemoveIPC = true;
        RestrictAddressFamilies = [
          "AF_UNIX"
          "AF_INET"
          "AF_INET6"
        ];
        RestrictNamespaces = true;
        RestrictRealtime = true;
        RestrictSUIDSGID = true;
        SystemCallArchitectures = "native";
        SystemCallFilter = [
          "@system-service"
          "~@privileged"
          "~@resources"
        ];
        CapabilityBoundingSet = "";
        AmbientCapabilities = "";
        DeviceAllow = "";
        MemoryDenyWriteExecute = true;
        UMask = "0077";
      }
      // overrides;

    # Get list of all nix files and directories in path for easy importing
    scanPaths =
      path:
      map (f: (path + "/${f}")) (
        attrNames (
          filterAttrs (
            path: _type: (_type == "directory") || ((path != "default.nix") && (hasSuffix ".nix" path))
          ) (builtins.readDir path)
        )
      );

    scanPathsExcept =
      path: except:
      map (f: (path + "/${f}")) (
        attrNames (
          filterAttrs (
            path: _type:
            (_type == "directory")
            || ((!elem path except) && (path != "default.nix") && (hasSuffix ".nix" path))
          ) (builtins.readDir path)
        )
      );

    isHyprland =
      config:
      let
        modules =
          config.home-manager.users.${config.${ns}.core.users.username or ""}.${ns} or config.${ns} or null;
      in
      (modules.desktop.enable or false) && modules.desktop.windowManager == "hyprland";

    # For applications that only allow a single instance to be open
    # FIX: Doesn't work with applications launched with xdg-terminal-exec as
    # the terminal with the target class exists before the application is
    # started. Currently using workarounds for bluetui and impala but need to find a nicer solution.
    wrapHyprlandMoveToActive =
      args: package: class: extra:
      let
        inherit (args.options._module.args.value) pkgs;
        isHyprland = lib.${ns}.isHyprland args.config;
      in
      if !isHyprland && extra == "" then
        package
      else
        pkgs.symlinkJoin {
          name = "${package.name}-hyprland-move-to-active";
          paths = [ package ];
          nativeBuildInputs = [ pkgs.makeWrapper ];
          postBuild = ''
            wrapProgram $out/bin/${package.meta.mainProgram} --run '
              ${optionalString isHyprland ''
                address=$(${getExe' pkgs.hyprland "hyprctl"} repl "(hl.get_window(\"class:${class}\") or {}).address")
                if [[ $address != "nil" ]]; then
                  ${getExe' pkgs.hyprland "hyprctl"} dispatch "hl.dsp.window.move({ workspace = \"e+0\", window = \"address:$address\", follow = false})"
                  exit 0
                fi
              ''}
            ' ${extra}
          '';
        };

    wrapAlacrittyOpaque =
      args: package:
      let
        inherit (args.options._module.args.value) pkgs;
      in
      if
        args.config.programs.alacritty.enable or args.config.${args.lib.ns}.hm.programs.alacritty.enable
      then
        (pkgs.symlinkJoin {
          name = "${package.name}-alacritty-opaque";
          paths = [ package ];
          postBuild = ''
            ln -fs ${pkgs.writeShellScript "${package.name}-alacritty-opaque-wrapped" ''
              if [[ (-z $DISPLAY && -z $WAYLAND_DISPLAY) || -n $ZELLIJ || $TERM != "alacritty" ]]; then
                exec ${getExe package} "$@"
              fi

              reset() {
                ${getExe pkgs.alacritty} msg config --reset
              }
              trap reset EXIT

              ${getExe pkgs.alacritty} msg config window.opacity=1
              # Important not to use exec so that the EXIT trap gets called
              ${getExe package} "$@"
            ''} $out/bin/${package.meta.mainProgram}
          '';
        })
      else
        package;

    revDisableCondition =
      name: rev:
      assert assertMsg (self.inputs.nixpkgs.rev == rev) "Module ${name} can be re-enabled";
      false;

    mkHyprlandCenterFloatRule = class: widthPercentage: heightPercentage: {
      match.class = class;
      float = true;
      size = "(monitor_w*${toString widthPercentage}/100) (monitor_h*${toString heightPercentage}/100)";
      center = true;
    };

    mkHyprBind =
      mods: key: rest:
      "hl.bind(${if mods == "" then ''"${key}"'' else ''${mods} .. " + ${key}"''}, ${rest})";

    mkHyprExec =
      mods: key: cmd:
      "hl.bind(${
        if mods == "" then ''"${key}"'' else ''${mods} .. " + ${key}"''
      }, hl.dsp.exec_cmd(\"${cmd}\"))";

    throttleHyprlandRepeatBind =
      name: targetRepeatRate:
      # bash
      ''
        # Use /dev/shm to ensure that it'll use tmpfs
        throttle_timestamp="/dev/shm/hypr-throttle-${name}"
        throttle_current_time=$(date +%s%N)
        throttle_last_time=$(<"$throttle_timestamp") 2>/dev/null || throttle_last_time=0
        throttle_diff=$((throttle_current_time - throttle_last_time))
        [[ $throttle_diff -lt ${toString (1000000000 / targetRepeatRate)} ]] && exit 0
        echo "$throttle_current_time" > "$throttle_timestamp"
      '';

    impermanencePrefix =
      config: path:
      assert assertMsg (
        !hasPrefix "/persist" path
      ) "Path '${path}' was manually prefixed with /persist, this is not allowed";
      (optionalString config.${ns}.system.impermanence.enable "/persist") + path;

    modulesInDir =
      path:
      mapAttrsToList (path: _: removeSuffix ".nix" path) (
        filterAttrs (path: type: type == "regular" && hasSuffix ".nix" path && path != "root.nix") (
          builtins.readDir path
        )
      );
  };
}
