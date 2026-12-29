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
  ];

  ${lib.ns} = {
    core = {
      home-manager.enable = true;
      nix.builder.enable = true;

      device = {
        type = "laptop";
        address = "10.20.20.27";
        vpnAddress = "192.168.100.11";
        memory = 1024 * 48; # lost 16 to VRAM
        backlight = "amdgpu_bl1";
        battery = "BAT1";
        ac = "ACAD";

        cpu = {
          name = "AI 9 HX 370";
          type = "amd";
          threads = 24;
        };

        gpu = {
          name = "Radeon 890M";
          type = "amd";
          hwmonId = 1;
        };

        monitors = [
          {
            name = "eDP-1";
            number = 1;
            refreshRate = 120.0;
            iccProfile = pkgs.${lib.ns}.framework-icc;
            width = 2880;
            height = 1920;
            scale = 1.5;
            position.x = 0;
            position.y = 0;
            workspaces = builtins.genList (i: i + 1) 50;
          }
        ];
      };
    };

    hardware = {
      secure-boot.enable = true;
      bluetooth.enable = true;
      fpv.enable = true;
      "8bitdo-ultimate-2".enable = true;

      printing.client = {
        enable = true;
        serverAddress = "homelab.lan";
      };

      file-system = {
        type = "ext4";
        ext4.trim = true;
        swap.compression = "zswap";
        tmpfsTmp = true;
      };

      keyd = {
        excludedDevices = [
          "04fe:0021:532594f8"
          "04fe:0021:38fc4e01"
          "04fe:0021:f26878c3"
        ]; # HHKB-Hybrid_2
        hhkbArrowLayer = false;
        rebinds = {
          capslock = "layer(control)";
          leftcontrol = "capslock";
          leftmeta = "layer(alt)";
          leftalt = "layer(meta)";
          rightcontrol = "layer(altgr)";
          rightalt = "rightmeta";
        };
      };
    };

    programs = {
      waydroid.enable = false;
      winbox.enable = true;

      gaming = {
        enable = true;
        steam.enable = true;
        steam.protonWayland = true;
        gamescope.enable = true;
        gamemode.enable = true;
      };

      wireshark = {
        enable = true;
        graphical = true;
      };
    };

    services = {
      udisks.enable = true;
      air-vpn = {
        enable = true;
        confinement.enable = true;
      };
      mosquitto.explorer.enable = true;

      llama-cpp.worker = {
        enable = true;
        autoStart = false;
        localOnly = true;
        models = {
          "mistral-5-nano" = {
            # Uses ~49GiB of our 62GiB so close other programs first. No mmproj
            # or MTP as they need over 3GiB each.
            model = "/persist/models/NemoChonk-Nano-95B-A7B-Preview-UD-Q3_K_XL.gguf";
            ctx-size = 131072;
            cache-ram = 1024;
            ctx-checkpoints = 4;
            sleep-idle-seconds = 60 * 15;
            reasoning-preserve = true;
            reasoning-format = "deepseek";
            # https://unsloth.ai/docs/models/mistral-5-nemochonk
            reasoning-effort = "high";
            temp = "1.0";
            top-p = "1.0";
            top-k = 0;
            min-p = "0.005";
          };

          "qwen4-35b-a3b" = {
            model = "/persist/models/Qwen4-35B-A3B-UD-Q4_K_XL-00001-of-00002.gguf";
            mmproj = "/persist/models/mmproj-F16.gguf";
            # The iGPU shares system memory so there's no VRAM to save by keeping
            # mmproj on the CPU
            no-mmproj-offload = false;
            # Fix the context size otherwise fit grows it to fill all the memory
            # available to the iGPU
            ctx-size = 131072;
            cache-ram = 8192;
            sleep-idle-seconds = 60 * 15;
            # Generation is limited by memory bandwidth so MTP helps a lot
            spec-type = "draft-mtp";
            spec-draft-n-max = 2;
            reasoning-preserve = true;
            reasoning-format = "deepseek";
            # https://unsloth.ai/docs/models/qwen4
            temp = "1.0";
            top-p = "0.95";
            top-k = 20;
            min-p = "0.0";
          };
        };
      };

      wireguard = {
        home = {
          enable = true;
          address = [ "192.168.100.11/24" ];
          fullTunnel = {
            enable = true;
            trustedSSIDs = [ inputs.nix-resources.secrets.ssids.home ];
          };
        };

        friends = {
          enable = true;
          autoStart = false;
          address = [ "10.0.0.11/24" ];
        };
      };
    };

    system = {
      impermanence.enable = true;

      virtualisation = {
        libvirt.enable = true;
        containerisation.enable = true;
      };

      backups = {
        ssidBlacklist = [ inputs.nix-resources.secrets.ssids.hotspot ];
        restic = {
          enable = true;
          timerConfig = {
            OnCalendar = "*-*-* 17:00:00";
            Persistent = true;
          };
        };
      };

      ssh.server = {
        enable = true;
        extraInterfaces = [ "wlan0" ];
      };

      audio = {
        enable = true;
        alsaDeviceAliases = {
          "alsa_output.pci-0000_c1_00.6.HiFi__Speaker__sink" = "Laptop Audio";
          "alsa_input.pci-0000_c1_00.6.analog-stereo" = "Laptop Microphone";
        };
      };

      desktop = {
        enable = true;
        desktopEnvironment = null;
        displayManager.name = "uwsm";
        displayManager.autoLogin = true;
        displayManager.keyringUnlockKey = "tpm2-pin";
        uwsm.defaultDesktop = "${pkgs.hyprland}/share/wayland-sessions/hyprland.desktop";
      };

      networking = {
        tcpOptimisations = true;
        resolved.enable = true;

        firewall = {
          enable = true;
          defaultInterfaces = [ "wg-home" ];
        };

        wireless = {
          enable = true;
          eduroam = true;
          interface = "wlan0";
        };
      };
    };
  };

  # The iGPU can only use half of system memory by default. Raise the limit to
  # 52GiB (in 4KiB pages) for large LLMs. This does not reserve any memory.
  boot.kernelParams = [ "ttm.pages_limit=${toString (52 * 262144)}" ];

  # Disable internal mic boosting so we don't always have to set the level to 30%
  systemd.user.services.wireplumber.environment.ACP_PATHS_DIR =
    pkgs.runCommand "alsa-card-profile-paths" { }
      ''
        cp -r ${config.services.pipewire.package}/share/alsa-card-profile/mixer/paths $out
        chmod -R u+w $out
        substituteInPlace $out/analog-input-internal-mic.conf --replace-fail \
          $'[Element Internal Mic Boost]\nrequired-any = any\nswitch = select\nvolume = merge' \
          $'[Element Internal Mic Boost]\nrequired-any = any\nswitch = select\nvolume = zero'
      '';
}
