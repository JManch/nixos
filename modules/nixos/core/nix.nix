{
  lib,
  cfg,
  pkgs,
  self,
  args,
  config,
  inputs,
  pins,
  hostname,
  username,
  adminUsername,
}:
let
  inherit (lib)
    ns
    mkIf
    types
    optional
    assertMsg
    optionals
    sort
    optionalString
    concatMap
    attrNames
    boolToString
    attrValues
    mkForce
    concatStringsSep
    mkEnableOption
    mkOption
    ;
  inherit (lib.${ns})
    addPatches
    flakePkgs
    hostIps
    hostVPNIp
    ;
  inherit (inputs.nix-resources.secrets) keys;
  inherit (config.${ns}.system) impermanence;
  inherit (config.${ns}.core) home-manager device;
  configDir = "/home/${adminUsername}/.config/nixos";

  rebuildCmds = [
    "switch"
    "test"
    "boot"
    "build"
    "diff"
  ];

  rebuildScripts = map (
    cmd:
    pkgs.writeShellApplication {
      name = "rebuild-${cmd}";
      runtimeInputs = [ pkgs.nh ];
      text = ''
        flake="${configDir}"
        if [[ ! -d $flake ]]; then
          echo "Flake does not exist locally so using remote from github"
          flake="github:JManch/nixos"
        fi

        nh os ${
          if (cmd == "diff") then "build" else cmd
        } "$flake" --keep-going --hostname ${hostname} --out-link ~/result-${hostname} --diff always "$@"
      '';
    }
  ) rebuildCmds;

  droidRebuildScripts =
    map
      (
        cmd:
        pkgs.writeShellApplication {
          name = "droid-rebuild-${cmd}";
          runtimeInputs = [
            pkgs.nix
            pkgs.openssh
            (flakePkgs args "nix-on-droid").nix-on-droid
          ];
          text = ''
            if [ "$#" = 0 ]; then
              echo "Usage: droid-rebuild-${cmd} <hostname>"
              exit 1
            fi
            hostname=$1

            droid_hosts=(${concatStringsSep " " (attrNames self.nixOnDroidConfigurations)})
            for host in "''${droid_hosts[@]}"; do
              if [[ $host = "$hostname" ]]; then
                match=1
                break
              fi
            done

            if [[ $match = 0 ]]; then
              echo "Error: Droid host '$hostname' does not exist" >&2
              exit 1
            fi

            flake="${configDir}"
            if [ ! -d $flake ]; then
              echo "Flake does not exist locally so using remote from github"
              flake="github:JManch/nixos"
            fi

            remote_builds="/home/${adminUsername}/.remote-builds"
            mkdir -p "$remote_builds"
            trap "popd >/dev/null 2>&1 || true" EXIT
            tmp=$(mktemp -d)
            pushd "$tmp" >/dev/null 2>&1
            nix-on-droid build --flake "$flake#$hostname"
            mv "$tmp/result" "$remote_builds/result-$hostname"
            store_path="$(readlink "$remote_builds/result-$hostname")"
            ${
              if (cmd == "switch") then
                ''
                  NIX_SSHOPTS="-o Port=8022" nix copy --to "ssh://nix-on-droid@$hostname.lan" "$store_path"
                  ssh -p 8022 "nix-on-droid@$hostname.lan" "$store_path/activate"
                ''
              else
                "echo \"$store_path\""
            }
          '';
        }
      )
      [
        "build"
        "switch"
      ];

  remoteRebuildScripts = map (
    cmd:
    let
      validation = # bash
        ''
          if [ "$#" = 0 ]; then
            echo "Usage: host-rebuild-${cmd} <hostname>"
            exit 1
          fi

          hostname=$1
          if [[ "$hostname" == "${hostname}" ]]; then
            echo "Error: Cannot ${cmd} remotely on local host"
            exit 1
          fi

          hosts=(${concatStringsSep " " (attrNames self.nixosConfigurations)})
          match=0
          for host in "''${hosts[@]}"; do
            if [[ $host = "$hostname" ]]; then
              match=1
              break
            fi
          done
          if [[ $match = 0 ]]; then
            echo "Error: Host '$hostname' does not exist" >&2
            exit 1
          fi

          flake="${configDir}"
          if [ ! -d "$flake" ]; then
            echo "Flake does not exist locally so using remote from github"
            flake="github:JManch/nixos"
          fi

          # Always build and store result to prevent GC deleting builds for remote hosts
          remote_builds="/home/${adminUsername}/.remote-builds"
          mkdir -p "$remote_builds"

          # Prepare base arguments for nh
          nh_args=(
            "--keep-going"
            "--elevation-program=none"
            "--hostname" "$hostname"
            "--out-link" "$remote_builds/result-$hostname"
          )

          # Check if host is on VPN
          if ping -c 1 -W 1 "$hostname.lan" >/dev/null; then
            host_address="$hostname.lan"
          elif ping -c 1 -W 1 "$hostname-vpn.lan" >/dev/null; then
            host_address="$hostname-vpn.lan"
          else
            host_address=""
          fi

          if [ -n "$host_address" ]; then
            nh_args+=("--target-host" "root@$host_address" "--diff" "${
              if cmd == "diff" || cmd == "boot" then "always" else "never"
            }")
          else
            ${
              if cmd == "build" then
                ''
                  echo "Host is not up, building locally"
                  nh_args+=("--diff" "never")
                ''
              else
                ''
                  echo "Error: Host is not up so cannot perform '${cmd}'" >&2
                  exit 1
                ''
            }
          fi
        '';
    in
    pkgs.writeShellApplication {
      name = "host-rebuild-${cmd}";
      runtimeInputs = [ pkgs.nh ];
      text = validation + ''
        nh os ${if cmd == "diff" then "build" else cmd} "$flake" "''${nh_args[@]}" "''${@:2}"
      '';
    }
  ) rebuildCmds;
in
{
  enableOpt = false;

  opts = {
    autoUpgrade = mkEnableOption "auto upgrade";

    builder = {
      enable = mkOption {
        type = types.bool;
        default = false;
        description = "Whether this host is a high-performance nix builder";
      };

      shareStore = mkOption {
        type = types.bool;
        default = false;
        description = ''
          Whether to share this host's Nix store over SSH. All others hosts will have this host added as a substituter.
        '';
      };

      emulatedSystems = mkOption {
        type = with types; listOf str;
        default = [ ];
        description = ''
          List of systems to support for emulated compilation. Requires a
          reboot to take effect.
        '';
      };
    };
  };

  programs.tack = {
    enable = true;
    nixConfTokens = true;
  };

  ns.adminPackages = [
    pkgs.nh
    (pkgs.writeShellScriptBin "nixpkgs-rev" ''
      ${lib.getExe pkgs.jaq} -r .nixpkgs.rev "${configDir}/.tack/pins.lock.json"
    '')
  ]
  ++ rebuildScripts
  ++ remoteRebuildScripts
  ++ droidRebuildScripts;

  environment.systemPackages = [
    pkgs.dix # root needs this for nh remote activation to work
  ];

  ns.persistenceAdminHome.directories = [
    ".remote-builds"
    # nh uses nix-output-monitor which stores data here for build time estimates
    ".local/state/nix-output-monitor"
  ];
  boot.binfmt.emulatedSystems = cfg.builder.emulatedSystems;
  services.getty.helpLine = mkForce "";

  # Include flake git rev in system label
  system.nixos.label = concatStringsSep "-" (
    (sort (x: y: x < y) config.system.nixos.tags)
    ++ [ "${config.system.nixos.version}-${self.sourceInfo.shortRev or "dirty"}" ]
  );

  # Useful for finding the exact config that built a generation
  environment.etc = {
    current-flake.source = self;
    current-rev.text = "${self.sourceInfo.rev or "dirty"}";
  };

  # Nice explanation of overlays: https://archive.is/f8goR
  # How to override python packages:
  # https://nixos.org/manual/nixpkgs/unstable/#how-to-override-a-python-package-using-overlays
  # How to override rust cargo deps:
  # overrideAttrs rec {
  #   ...
  #   cargoDeps = final.rustPlatform.fetchCargoVendor {
  #     inherit src;
  #     hash = "";
  #   };
  # }
  nixpkgs = {
    config.allowUnfree = true;

    overlays = [
      (final: prev: {
        inherit (final.${ns}) brightnessctl;

        xdg-terminal-exec = prev.xdg-terminal-exec.overrideAttrs {
          inherit (pins._meta.xdg-terminal-exec) version;
          src = pins.xdg-terminal-exec;
        };

        rnnoise-plugin = addPatches prev.rnnoise-plugin (
          optional (
            !final.stdenv.buildPlatform.canExecute final.stdenv.hostPlatform
          ) "rnnoise-plugin-cross.patch"
        );

        discord = prev.discord.override {
          # Causes a coredump every launch due to speechd not being available
          withTTS = false;
          enableAutoscroll = true;
        };

        ergochat = prev.ergochat.overrideAttrs {
          version = "2.18.0";
          src = final.fetchFromGitHub {
            owner = "ergochat";
            repo = "ergo";
            rev = "v2.18.0";
            sha256 = "sha256-6aibQ4dq3zkRoeLLrAc3OXXQWRZIQ7mPMSnWhz8LJsM=";
          };
        };

        # Fixes for the flit-core 4, python-dateutil 4, pycryptodome 4 and
        # importlib-metadata 10 updates. The flask-principal, flask-dance,
        # hid-parser, comicapi and platformio-core fixes are on nixpkgs master.
        pythonPackagesExtensions = prev.pythonPackagesExtensions ++ [
          (
            _: pyPrev:
            let
              relaxDep =
                name: dep:
                pyPrev.${name}.overridePythonAttrs (old: {
                  pythonRelaxDeps =
                    assert assertMsg (!(lib.elem dep (old.pythonRelaxDeps or [ ]))) "${name} overlay can be removed";
                    (old.pythonRelaxDeps or [ ]) ++ [ dep ];
                });
            in
            {
              aioautomower = relaxDep "aioautomower" "python-dateutil";
              comicapi = relaxDep "comicapi" "importlib-metadata";
              python-roborock = relaxDep "python-roborock" "pycryptodome";

              hid-parser = pyPrev.hid-parser.overridePythonAttrs (old: {
                postPatch =
                  assert assertMsg (!(old ? postPatch)) "hid-parser overlay can be removed";
                  ''
                    substituteInPlace pyproject.toml \
                      --replace-fail 'flit_core >=3.2,<4' 'flit_core'
                  '';
              });

              flask-dance = pyPrev.flask-dance.overridePythonAttrs (old: {
                postPatch =
                  assert assertMsg (!(old ? postPatch)) "flask-dance overlay can be removed";
                  ''
                    substituteInPlace pyproject.toml \
                      --replace-fail 'flit_core >=3.2,<4' 'flit_core'
                  '';
              });

              flask-principal = pyPrev.flask-principal.overridePythonAttrs (old: {
                postPatch =
                  assert assertMsg (!(old ? postPatch)) "flask-principal overlay can be removed";
                  ''
                    substituteInPlace pyproject.toml \
                      --replace-fail 'author = [' 'authors = [' \
                      --replace-fail 'flit_core<4' 'flit_core'
                  '';
              });
            }
          )
        ];

        # Upstream dropped the marshmallow 3 pin, which fails to build with
        # flit-core 4. The pin is applied with python3.override so make that a
        # no-op. Has to stay overridable as esphome overrides python3.
        platformio-core =
          assert assertMsg (
            prev.platformio-core.python.pkgs.marshmallow.version == "3.26.1"
          ) "platformio-core overlay can be removed";
          lib.makeOverridable (
            { python3 }:
            prev.platformio-core.override {
              python3 = python3 // {
                override = _: python3;
              };
            }
          ) { inherit (final) python3; };

        # orjson is now a shim around meteorjson so uv needs its wheel as well.
        # Fixed on nixpkgs master.
        anki =
          assert assertMsg (prev.anki.version == "26.11") "anki overlay might not be needed";
          prev.anki.overrideAttrs (old: {
            env = old.env // {
              UV_FIND_LINKS = "${old.env.UV_FIND_LINKS},${final.python3.pkgs.meteorjson.dist}";
            };
          });

        # cxxbridge-cmd is installed using its own lockfile which wants a newer
        # clap than the one vendored from taskwarrior's lockfile
        taskwarrior3 =
          assert assertMsg (prev.taskwarrior3.version == "3.6.0") "taskwarrior3 overlay might not be needed";
          prev.taskwarrior3.overrideAttrs (old: {
            postPatch = (old.postPatch or "") + ''
              rm "$cargoDepsCopy"/source-registry-0/cxxbridge-cmd-*/Cargo.lock
            '';
          });

        # The yargs version used by the tests doesn't work with nodejs 26. Yarn
        # runs scripts with its own nodejs so that needs overriding as well.
        mqtt-explorer =
          assert assertMsg (
            prev.mqtt-explorer.version == "0.4.0-beta.6"
          ) "mqtt-explorer overlay might not be needed";
          prev.mqtt-explorer.override {
            nodejs = final.nodejs_24;
            yarn = final.yarn.override { nodejs = final.nodejs_24; };
          };

        # Mistral 5 (NemoChonk) and Muse Glimmer 1.5 vision need a newer build
        # than v1.2.0.
        #
        # Also, ggml-vulkan downloads shaderc sources during the build. Fixed on
        # nixpkgs master.
        llama-cpp-vulkan =
          assert assertMsg (
            prev.llama-cpp-vulkan.version == "1.2.0"
          ) "llama-cpp-vulkan overlay might not be needed";
          prev.llama-cpp-vulkan.overrideAttrs (
            old:
            let
              shadercSources = final.runCommand "llama-cpp-shaderc-sources" { } ''
                cp -r --no-preserve=mode ${final.shaderc.src} $out
                ln -s ${final.glslang.src} $out/third_party/glslang
                ln -s ${final.spirv-tools.src} $out/third_party/spirv-tools
                ln -s ${final.spirv-headers.src} $out/third_party/spirv-headers
              '';
              buildNumber = "13797";
            in
            {
              version = "1.2.0-b${buildNumber}";
              # npmDepsHash is unchanged from v1.2.0
              src = final.fetchFromGitHub {
                owner = "ggml-org";
                repo = "llama.cpp";
                tag = "b${buildNumber}";
                hash = "sha256-OogO3JlhQ8Q79b+bVYKnVa5VZjMzYl67rrzd5RMYIJI=";
              };
              nativeBuildInputs = old.nativeBuildInputs ++ [ final.python3 ];
              cmakeFlags = old.cmakeFlags ++ [
                (lib.cmakeFeature "GGML_VULKAN_SHADERC_SOURCE_DIR" shadercSources.outPath)
                (lib.cmakeFeature "LLAMA_BUILD_NUMBER" buildNumber)
                (lib.cmakeFeature "LLAMA_BUILD_COMMIT" "52df7c2")
              ];
            }
          );

        # Latest upstream with go-fuse v3 (fuse3) support
        go-mtpfs =
          assert assertMsg (prev.go-mtpfs.version == "1.0.1") "go-mtpfs overlay can be removed";
          prev.go-mtpfs.overrideAttrs {
            version = "1.0.1-unstable-2026-11-27";
            src = final.fetchFromGitHub {
              owner = "hanwen";
              repo = "go-mtpfs";
              rev = "90e1693f5118b494fa1fd51836fdcc91c87d3667";
              hash = "sha256-r/DtH7jCXTBR9fPIL89Sa+Q49J73u3v2ekYujeUgifs=";
            };
            vendorHash = "sha256-Zx26EnaNHJ+ITAoVvZ/DgJ0qJHU8QtG+4uly4yjoMlc=";
          };

        ircv3-filehost-server =
          assert assertMsg (!(prev ? ircv3-filehost-server)) "ircv3-filehost-server is now in nixpkgs";
          (flakePkgs args "ircv3-filehost-server").default.overrideAttrs {
            src =
              assert assertMsg (
                inputs.ircv3-filehost-server.rev == "5a799862fed85eb02e8527365d0586a0eff50e01"
              ) "ircv3-filehost-server build might be fixed";
              inputs.ircv3-filehost-server;
          };

        lan-mouse =
          assert assertMsg (prev.lan-mouse.version == "0.11.0") "lan-mouse overlay and flake can be removed";
          (flakePkgs args "lan-mouse").lan-mouse.overrideAttrs (o: {
            buildInputs = o.buildInputs ++ [ final.libgit2 ];
          });

        # inherit
        #   (
        #     assert lib.assertMsg (prev.navidrome.version == "0.60.0") "Remove navidrome overlay";
        #     import (fetchTree "github:tebriel/nixpkgs/1a13ff7aaa65cee4271854cfb41f01f006b20864") {
        #       inherit (pkgs.stdenv.hostPlatform) system;
        #     }
        #   )
        #   navidrome
        #   ;
      })
    ];
  };

  nix = {
    channel.enable = false;
    daemonIOSchedClass = mkIf (!cfg.builder.enable) "idle";
    daemonCPUSchedPolicy = mkIf (!cfg.builder.enable) "idle";

    # Enables e.g. 'nix shell n#dnsutils' with our pinned nixpkgs
    registry = {
      self.flake = self;
      nixpkgs.flake = inputs.nixpkgs;
      n.flake = inputs.nixpkgs;
    };

    # https://nix.dev/manual/nix/2.26/package-management/ssh-substituter
    sshServe = mkIf cfg.builder.shareStore {
      enable = true;
      trusted = false;
      protocol = "ssh-ng";
      # The nix-ssh user is only capable of running `nix serve` and ssh substituters
      # do not support passphrase encrypted keys so just use host keys
      keys = [
        keys.ssh-host.framework
        keys.ssh-host.msi
      ]; # should really be attrValues keys.ssh-host; but don't need that right now
    };

    settings = {
      experimental-features = [
        "flakes"
        "nix-command"
        "auto-allocate-uids"
      ];
      nix-path = [ "nixpkgs=flake:nixpkgs" ];
      trace-import-from-derivation = true;
      # Causes excessive writes and potential slow downs when writing
      # content to the nix store. Optimising once a week with
      # `nix.optimise.automatic` is probably better?
      auto-optimise-store = false;
      # Do not create a bunch of nixbld users
      auto-allocate-uids = true;
      # Do not load the default global registry
      # https://channels.nixos.org/flake-registry.json
      flake-registry = "";
      # WARN: Do not use this, it's insecure
      # https://github.com/NixOS/nix/issues/9649#issuecomment-1868001568
      # trusted-users = [ adminUsername ];
      allowed-users = [
        adminUsername
      ]
      ++
        optional (username != adminUsername && home-manager.enable)
          # Home manager user needs access to the nix daemon for some reason
          # https://github.com/nix-community/home-manager/issues/5704
          # https://github.com/nix-community/home-manager/issues/4014
          username
      ++ optional (cfg.builder.enable && cfg.builder.shareStore) "nix-ssh";

      min-free = 128000000; # 128MB
      max-free = 1000000000; # 1GB

      # Default is 300 seconds is not ideal for our ssh-ng substituters which may be offline
      # Also nix crashes... https://github.com/NixOS/nix/issues/3768
      # Per-substituter timeout would be nice https://github.com/NixOS/nix/issues/3768
      connect-timeout = 5;

      # Try to build from source instead of failing when a substituter is
      # down. Basically a necessity for our host binary caches which may be
      # offline. Should also improve offline build experience.
      # (I assume substituter paths are cached so even when offline, nix
      # knows if a substituter has a path?)
      fallback = true;

      substituters = [
        "https://nix-community.cachix.org"
        # "https://nix-on-droid.cachix.org"
      ]
      ++ (concatMap (
        host:
        let
          builderConfig = self.nixosConfigurations.${host}.config.${ns}.core.nix.builder;
        in
        optionals (host != hostname && builderConfig.enable && builderConfig.shareStore) (
          # Give this substituter low priority and compress on VPN connections because upload speed will likely be slow
          map (
            ip:
            "ssh-ng://nix-ssh@${ip}?compress=${
              boolToString (ip == hostVPNIp host)
            }&priority=100&ssh-key=/etc/ssh/ssh_host_ed25519_key&base64-ssh-public-host-key=${keys.base64-ssh-host.${host}}"
          ) (hostIps host)
        )
      ) (attrNames self.nixosConfigurations));

      # We need to sign our store contents for reliable `nix copy` usage
      # https://github.com/NixOS/nix/issues/2127
      secret-key-files = mkIf cfg.builder.enable [ "/etc/nix/nix_store_ed25519_key" ];

      trusted-public-keys = [
        "nix-community.cachix.org-1:mB9FSh9qf2dCimDSUo8Zy7bkq5CX+/rkCWyvRCYg3Fs="
        "nix-on-droid.cachix.org-1:56snoMJTXmDRC1Ei24CmKoUqvHJ9XCp+nidK7qkMQrU="
      ]
      ++ attrValues keys.nix-store;

      build-dir = mkIf impermanence.enable "/var/nix-tmp";
    };

    # https://github.com/NixOS/nix/issues/6536#issuecomment-1254858889
    extraOptions = ''
      !include ${config.age.secrets.nixAccessTokens.path}
    '';

    gc = {
      automatic = true;
      dates = "Mon *-*-* 00:00:00";
      options = "--delete-older-than 21d";
    };

    optimise = {
      automatic = true;
      dates = "Mon *-*-* 1:00:00";
    };
  };

  # Fix for ssh-ng substitutors hanging as connect-timeout is ignored
  # https://github.com/NixOS/nix/issues/7459
  programs.ssh.extraConfig = ''
    Match user nix-ssh
      ConnectTimeout ${toString config.nix.settings.connect-timeout}
  '';

  system.autoUpgrade = mkIf cfg.autoUpgrade {
    enable = true;
    flake = "github:JManch/nixos";
    operation = "boot";
    dates = "Mon *-*-* 02:00:00";
    randomizedDelaySec = "2hours";
  };

  # User apps run with an OOM score of 200 whilst builds inherit the daemon's
  # default of 0, so the OOM killer picks apps and terminals over the compilers
  # actually using the memory. Rank builds just above normal apps instead.
  systemd.services."nix-daemon".serviceConfig.OOMScoreAdjust = 250;

  systemd.services."nix-gc".unitConfig.ConditionACPower = mkIf (device.type == "laptop") true;

  systemd.services."nix-optimise" = {
    after = [ "nix-gc.service" ];
    unitConfig.ConditionACPower = mkIf (device.type == "laptop") true;
  };

  systemd.services."nixos-upgrade" = mkIf cfg.autoUpgrade {
    after = [
      "nix-optimise.service"
      "nix-gc.service"
    ];
    unitConfig.ConditionACPower = mkIf (device.type == "laptop") true;
  };

  ns.services = mkIf cfg.autoUpgrade {
    successNotifyServices.nixos-upgrade = {
      discord.enable = true;
      discord.var = "UPGRADE";
      email.enable = false;
    };

    failureNotifyServices.nixos-upgrade = {
      discord.enable = true;
      discord.var = "UPGRADE";
    };
  };

  # Sometimes nixos-rebuild compiles large pieces software that require more
  # space in /tmp than my tmpfs can provide. The obvious solution is to mount
  # /tmp to some actual storage. However, the majority of my rebuilds do not
  # need the extra space and I'd like to avoid the extra disk wear. By using a
  # custom tmp directory for nix builds, I can bind mount the build dir to
  # persistent storage when I know the build will be large. This wouldn't be
  # possible with the standard /tmp dir because bind mounting /tmp on a running
  # system would break things.
  # Relevant github issue: https://github.com/NixOS/nixpkgs/issues/54707

  # List of programs that require the bind mount to compile:
  # - mongodb
  systemd.tmpfiles.rules = mkIf impermanence.enable [
    "d /var/nix-tmp 0755 root root - -"
    "d /persist/var/nix-tmp 0755 root root - -"
  ];

  programs.command-not-found.enable = false;
  programs.nix-index = {
    # Nix-index doesn't work with cross compilation
    enable = with pkgs.stdenv; hostPlatform == buildPlatform;
    package = (flakePkgs args "nix-index-database").nix-index-with-db;
  };

  programs.zsh = {
    interactiveShellInit = # bash
      ''
        inspect-host() {
          if [ -z "$1" ]; then
            echo "Usage: inspect-host <hostname>"
            return 1
          fi
          nixos-rebuild repl --flake "${configDir}#$1"
        }

        build-package() {
          NIXPKGS_ALLOW_UNFREE=1 nix build --impure --expr "with import <nixpkgs> {}; pkgs.callPackage $1 {}"
        }
      '';

    shellAliases = {
      mount-nix-tmp = mkIf impermanence.enable "sudo mount --bind /persist/var/nix-tmp /var/nix-tmp";
      system-size = "nix path-info --closure-size --human-readable /run/current-system";
    };
  };

  ns.persistence.files = mkIf cfg.builder.enable [
    "/etc/nix/nix_store_ed25519_key"
    "/etc/nix/nix_store_ed25519_key.pub"
  ];
}
