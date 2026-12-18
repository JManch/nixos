{
  lib,
  pkgs,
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

      device = {
        type = "laptop";
        address = "192.168.100.10";
        memory = 1024 * 8;
        backlight = "intel_backlight";
        battery = "BAT1";

        cpu = {
          name = "i5 7300U";
          type = "intel";
          threads = 4;
        };

        monitors = [
          {
            name = "eDP-1";
            number = 1;
            refreshRate = 60.0;
            width = 2736;
            height = 1824;
            scale = 1.5;
            position.x = 0;
            position.y = 0;
            workspaces = builtins.genList (i: i + 1) 50;
          }
        ];
      };
    };

    hardware = {
      bluetooth.enable = true;

      file-system = {
        type = "ext4";
        ext4.trim = true;
      };

      keyd.rebinds = {
        capslock = "layer(control)";
        leftcontrol = "capslock";
        leftmeta = "layer(alt)";
        leftalt = "layer(meta)";
      };
    };

    programs = {
      winbox.enable = true;
    };

    services = {
      wireguard = {
        home = {
          enable = true;
          address = [ "192.168.100.10/24" ];
          fullTunnel.enable = true;
        };

        friends = {
          enable = true;
          autoStart = false;
          address = [ "10.0.0.12/24" ];
        };
      };
    };

    system = {
      impermanence.enable = true;
      ssh.server.enable = true;
      audio.enable = true;

      desktop = {
        enable = true;
        desktopEnvironment = null;
        displayManager.name = "uwsm";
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
          fallbackToWPA2 = true;
          interface = "wlp1s0";
        };
      };
    };
  };
}
