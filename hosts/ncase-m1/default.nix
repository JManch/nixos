{
  lib,
  pkgs,
  inputs,
  config,
  ...
}:
{
  imports = [
    ./hardware-configuration.nix
    ./disko.nix
    # ./uni.nix
  ];

  ${lib.ns} = {
    core = {
      home-manager.enable = true;

      device = {
        type = "desktop";
        address = "192.168.88.254";
        altAddresses = [
          "10.20.20.11" # wireless interface
        ];
        memory = 1024 * 64;
        hassIntegration.enable = true;

        cpu = {
          name = "R7 3700x";
          type = "amd";
          threads = 16;
        };

        gpu = {
          name = "RX 7900XT";
          type = "amd";
          hwmonId = 2;
        };

        monitors = [
          {
            # DP-1 is rightmost port, furthest from HDMI
            # Use DP-3 (port next to HDMI) for VR headset
            name = "DP-1";
            number = 1;
            refreshRate = 144.0;
            gamingRefreshRate = 165.0;
            gamma = 0.75;
            width = 2560;
            height = 1440;
            position.x = 0;
            position.y = 0;
            workspaces = builtins.genList (i: (i * 2) + 1) 25;
          }
          {
            name = "HDMI-A-1";
            number = 2;
            refreshRate = 59.951;
            width = 2560;
            height = 1440;
            position.x = 2560;
            position.y = 0;
            workspaces = builtins.genList (i: (i * 2) + 2) 25;
          }
          {
            # Enabled on-demand for sim racing
            enabled = false;
            name = "DP-2";
            mirror = "DP-1";
            number = 3;
            refreshRate = 59.951;
            width = 2560;
            height = 1440;
            position.x = -2560;
            position.y = 0;
            transform = 2;
          }
        ];
      };

      nix.builder = {
        enable = true;
        shareStore = true;
      };
    };

    hardware = {
      secure-boot.enable = true;
      bluetooth.enable = true;
      fanatec.enable = false;
      tablet.enable = true;
      scanner.enable = true;
      "8bitdo-ultimate-2".enable = true;
      fpv.enable = true;
      garmin.enable = true;
      supernote.enable = true;

      valve-index = {
        enable = false;
        audio = {
          card = "alsa_card.pci-0000_09_00.1";
          profile = "output:hdmi-stereo-extra1";
          source = "alsa_input.usb-Valve_Corporation_Valve_VR_Radio___HMD_Mic_8BABED88E1-LYM-01.mono-fallback";
          sink = "alsa_output.pci-0000_09_00.1.hdmi-stereo-extra1";
        };
      };

      file-system = {
        type = "zfs";
        tmpfsTmp = true;
        zfs.trim = true;
        zfs.encryption.passphraseCred = inputs.nix-resources.secrets.zfsPassphrases.ncase-m1;
        swap.compression = "zram";
      };

      printing.client = {
        enable = true;
        serverAddress = "homelab.lan";
      };
    };

    programs = {
      wine.enable = true;
      winbox.enable = true;
      matlab.enable = false;
      adb.enable = true;

      wireshark = {
        enable = true;
        graphical = true;
      };

      gaming = {
        enable = true;
        steam = {
          enable = true;
          lanTransfer = true;
          protonWayland = true;
        };
        gamescope.enable = true;
        gamemode.enable = true;
      };
    };

    services = {
      udisks.enable = true;
      scrutiny.collector.enable = true;
      mosquitto.explorer.enable = true;
      air-vpn = {
        enable = true;
        confinement.enable = true;
      };
      audiomuse.worker.enable = true;

      llama-cpp.worker = {
        enable = true;
        autoStart = false;
        sslKeyFile = config.age.secrets."ncase-m1Cert".path;
        sslCertFile = "${inputs.nix-resources}/secrets/ncase-m1/cert.crt";
        models =
          let
            glimmer = {
              model = "/persist/models/Muse-Glimmer-1.5-30B-UD-Q4_K_XL.gguf";
              mmproj = "/persist/models/mmproj-Muse-Glimmer-1.5-30B-Q8_0.gguf";
              device = "Vulkan0";
              # ubatch-size must be >= image-max-tokens or the server caps it
              image-max-tokens = 4096;
              ubatch-size = 4096;
              # This is a dense model so generation is very slow if any layers are
              # offloaded to RAM. Force them all into VRAM so that fit can only
              # shrink the context, down to the fit-ctx minimum. If that doesn't
              # fit, loading fails and fit-ctx needs to be lowered.
              n-gpu-layers = "all";
              fit-ctx = 131072;
              spec-draft-model = "/persist/models/dflash-Muse-Glimmer-1.5-30B-Q4_K_M.gguf";
              spec-type = "draft-dflash";
              spec-draft-n-max = 7;
              reasoning-preserve = true;
              reasoning-format = "deepseek";
              # These are just defaults. Can be changed per-client in the webui
              # https://unsloth.ai/docs/models/muse-glimmer
              temp = "1.0";
              top-p = "0.95";
              top-k = 64;
              min-p = "0.0";
            };
          in
          {
            # Default: mmproj runs on the local CPU
            "muse-glimmer-1.5-30b" = glimmer // {
              no-mmproj-offload = true;
            };

            # mmproj offloaded to laptop
            "muse-glimmer-1.5-30b-laptop-mmproj" = glimmer // {
              rpc = "${lib.${lib.ns}.hostVPNIp "framework"}:50052";
              mmproj-device = "RPC0";
              mmproj-offload = true;
            };

            "muse-glimmer-1.5-abliterated-30b" = glimmer // {
              no-mmproj-offload = true;
              model = "/persist/models/Huihui-Muse-Glimmer-1.5-30B-abliterated-UD-Q4_K_XL.gguf";
            };

            "muse-glimmer-1.5-abliterated-30b-laptop-mmproj" = glimmer // {
              no-mmproj-offload = true;
              model = "/persist/models/Huihui-Muse-Glimmer-1.5-30B-abliterated-UD-Q4_K_XL.gguf";
              rpc = "${lib.${lib.ns}.hostVPNIp "framework"}:50052";
              mmproj-device = "RPC0";
              mmproj-offload = true;
            };

            "qwen4-35b-a3b" = {
              model = "/persist/models/Qwen4-35B-A3B-GSQ-RCO-Q3_K-00001-of-00002.gguf";
              mmproj = "/persist/models/mmproj-Qwen4-35B-A3B-F16.gguf";
              # Without a minimum, fit shrinks context to as low as 4096 before it
              # offloads any experts to RAM. 256K context uses ~3GB of VRAM.
              fit-ctx = 262144;
              reasoning-preserve = true;
              reasoning-format = "deepseek";
              # These are just defaults. Can be changed per-client in the webui
              # https://unsloth.ai/docs/models/qwen4
              temp = "1.0";
              top-p = "0.95";
              top-k = 20;
              min-p = "0.0";
            };
          };
      };

      ollama = {
        enable = false;
        openWebUI = {
          enable = false;
          openFirewall = true;
        };
      };

      jellyfin = {
        enable = false;
        openFirewall = true;
        autoStart = false;
        backup = false;
      };

      wireguard.friends = {
        enable = true;
        address = [ "10.0.0.2/24" ];
      };

      nfs.client = {
        enable = false;
        supportedMachines = [ "homelab.lan" ];
      };

      satisfactory-server = {
        enable = false;
        autoStart = false;
        interfaces = [ "wg-friends" ];
      };

      file-server.uploadAlias = {
        enable = true;
        serverAddress = "homelab.lan";
      };
    };

    system = {
      impermanence.enable = true;
      ssh.server.enable = true;

      virtualisation = {
        libvirt.enable = true;
        containerisation.enable = true;
      };

      backups.restic = {
        enable = true;
        timerConfig = {
          OnCalendar = "*-*-* 15:00:00";
          Persistent = true;
        };
      };

      desktop = {
        enable = true;
        desktopEnvironment = null;
        displayManager.name = "uwsm";
        uwsm.defaultDesktop = "${pkgs.hyprland}/share/wayland-sessions/hyprland.desktop";
      };

      networking = {
        wiredInterface = "eno1";
        defaultGateway = "192.168.88.1";
        tcpOptimisations = true;
        resolved.enable = true;

        firewall = {
          enable = true;
          defaultInterfaces = [
            "eno1"
            "wlp6s0"
          ];
        };

        wireless = {
          enable = true;
          interface = "wlan0";
          disableOnBoot = true;
        };
      };

      audio = {
        enable = true;
        defaultSource = "alsa_input.usb-BLUE_MICROPHONE_Blue_Snowball_201306-00.mono-fallback";
        defaultSink = "alsa_output.pci-0000_0b_00.4.analog-stereo";

        alsaDeviceAliases = {
          "alsa_input.usb-BLUE_MICROPHONE_Blue_Snowball_201306-00.mono-fallback" = "Blue Snowball";
          "alsa_output.pci-0000_0b_00.4.analog-stereo" = "Headphones";
          "alsa_output.pci-0000_09_00.1.hdmi-stereo" = "Dell Monitor";
          "alsa_output.pci-0000_09_00.1.hdmi-stereo-extra3" = "Asus Monitor";
        };
      };
    };
  };
}
