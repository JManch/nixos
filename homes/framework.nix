{ lib, ... }:
{
  ${lib.ns} = {
    core = {
      configManager = true;
      backupFiles = true;
    };

    desktop = {
      enable = true;
      terminal = "Alacritty";
      windowManager = "hyprland";
      locker = "hyprlock";
      launcher = "fuzzel";
      xdg.lowercaseUserDirs = true;

      style = {
        cornerRadius = 16;
        gapSize = 6;
      };

      hyprland = {
        vrr = true;
        tearing = true;
        animations = false;
        directScanout = true;
        secondaryModKey = "SUPER"; # for some reason VMs ignore keyd remaps
        # Fixes washed out colours when the ICC profile is applied
        options.render.cm_sdr_eotf = "gamma22force";
        extraConf = # lua
          ''
            hl.device({ name = "pixa3854:00-093a:0274-touchpad", accel_profile = "adaptive" })
          '';
      };

      services = {
        dunst.enable = true;
        hyprsunset.enable = true;
        wluma.enable = false;
        hypridle.enable = true;
        hyprpaper.enable = true;
        darkman.enable = true;
        poweralertd.chargeThreshold = 80;

        lan-mouse = {
          enable = true;
          defaultHosts = [ "ncase-m1" ];
          defaultPositions."ncase-m1" = "top";
        };

        waybar = {
          enable = true;
          bottom = true;
          powerOffMethod = "hibernate";
        };

        wallpaper = {
          randomise.enable = true;
          randomise.frequency = "*-*-* 05:00:00";
        };
      };
    };

    programs = {
      shell = {
        enable = true;
        atuin.enable = true;
        btop.enable = true;
        cava.enable = true;
        claude-code.enable = true;
        pi-coding-agent.enable = true;
        git.enable = true;
        neovim.enable = true;
        fastfetch.enable = true;
        taskwarrior.enable = true;
      };

      desktop = {
        alacritty.enable = true;
        discord.enable = true;
        spotify.enable = true;
        chatterino.enable = true;
        supersonic.enable = false;
        feishin.enable = true;
        chromium.enable = true;
        multiviewer.enable = true;
        obs.enable = true;
        images.enable = true;
        mpv.enable = true;
        mpv.jellyfinShim.enable = true;
        tor-browser.enable = true;
        qbittorrent.enable = true;
        jellyfin-media-player.enable = true;
        zathura.enable = true;
        rnote.enable = true;
        vscode.enable = true;
        anki.enable = true;
        signal.enable = true;
        fluxer.enable = true;

        firefox = {
          enable = true;
          backup = true;
          # don't think it makes much sense on laptops as it causes excessive
          # reads/writes during suspend and boot
          runInRam = false;
          hideToolbar = true;
        };

        gaming = {
          mangohud = {
            enable = true;
            cpuName = "HX 370";
            gpuName = "890M";
          };

          prism-launcher.enable = true;
          beamng.enable = true;
        };
      };
    };
  };

  home.stateVersion = "26.11";
}
