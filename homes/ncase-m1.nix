{
  lib,
  pkgs,
  config,
  ...
}:
let
  inherit (lib) ns getExe;
  osd = lib.${ns}.osdCommand pkgs config.${ns}.desktop.services.quickshell;
in
{
  ${ns} = {
    core = {
      configManager = true;
      backupFiles = true;
    };

    desktop = {
      enable = true;
      terminal = "Alacritty";
      windowManager = "hyprland";
      locker = "hyprlock";
      launcher = "quickshell";
      xdg.lowercaseUserDirs = true;
      programs.wl-kbptr.enable = true;

      hyprland = {
        tearing = true;
        directScanout = false;
        logging = false;
        hyprcursor.package = null;
        binds =
          let
            modifyBrightness = pkgs.writeShellScript "hypr-modify-brightness" ''
              read -r _ _ _ current max < <(${getExe pkgs.ddcutil} --skip-ddc-checks --bus 6 --terse getvcp 10) || exit 1
              new=$(( current $1 ))
              (( new > max )) && new=$max
              (( new < 0 )) && new=0
              if (( new != current )); then
                ${getExe pkgs.ddcutil} --noverify --skip-ddc-checks --bus 6 setvcp 10 "$new"
              fi
              brightness=$(( new * 100 / max ))
              ${osd} brightness "$brightness"
            '';
          in
          [
            (lib.${ns}.mkHyprExec "mod" "F6" "${modifyBrightness} +10")
            (lib.${ns}.mkHyprExec "mod" "F5" "${modifyBrightness} -10")
          ];
      };

      services = {
        quickshell = {
          enable = true;
          homeAssistant = {
            room = "joshua";
            airConditioning = "joshua_faikin_mqtt_hvac";
            underfloorHeating = "joshua_room_underfloor_heating";
            temperature = "joshua_sensor_temperature";
            blinds = [
              {
                id = "joshua_blind_garden";
                name = "Garden";
              }
              {
                id = "joshua_blind_driveway";
                name = "Driveway";
              }
            ];
            spotlights = [
              [
                "joshua_spot_ceiling_4"
                "joshua_spot_ceiling_5"
                "joshua_spot_ceiling_6"
              ]
              [
                "joshua_spot_ceiling_1"
                "joshua_spot_ceiling_2"
                "joshua_spot_ceiling_3"
              ]
            ];
            lights = [
              {
                id = "joshua_lamp_floor";
                name = "Floor";
                icon = "󰣝";
              }
              {
                id = "joshua_lamp_bed";
                name = "Bed";
                icon = "󰋣";
              }
              {
                id = "joshua_play_desk_1";
                name = "Desk 1";
                icon = "󰥟";
              }
              {
                id = "joshua_play_desk_2";
                name = "Desk 2";
                icon = "󰥟";
              }
            ];
          };
        };
        hypridle.enable = true;
        wayvnc.enable = true;
        hyprsunset.enable = true;
        dictation.enable = true;

        lan-mouse = {
          enable = true;
          defaultHosts = [ "framework" ];
          defaultPositions."framework" = "bottom";
        };

        wallpaper = {
          enable = true;
          randomise.enable = true;
        };

        darkman = {
          enable = true;
          switchMethod = "hass";
          hassEntity = "joshua_dark_mode_brightness_threshold";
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
        opencode.enable = true;
        git.enable = true;
        fastfetch.enable = true;
        neovim.enable = true;

        taskwarrior = {
          enable = true;
          primaryClient = true;
        };
      };

      desktop = {
        alacritty.enable = true;
        ghostty.enable = true;
        tor-browser.enable = true;
        spotify.enable = true;
        feishin.enable = true;
        supersonic.enable = false;
        discord.enable = true;
        obs.enable = true;
        vscode.enable = true;
        mpv.enable = true;
        mpv.jellyfinShim.enable = true;
        images.enable = true;
        yazi.enable = true;
        anki.enable = true;
        zathura.enable = true;
        qbittorrent.enable = true;
        filen-desktop.enable = false;
        multiviewer.enable = true;
        chromium.enable = true;
        foliate.enable = true;
        rnote.enable = true;
        jellyfin-media-player.enable = true;
        davinci-resolve.enable = false;
        signal.enable = true;
        fluxer.enable = true;
        halloy.enable = true;
        silverbullet.enable = true;

        chatterino = {
          enable = true;
          chatSide = "left";
        };

        firefox = {
          enable = true;
          backup = true;
          hideToolbar = true;
          runInRam = true;
          uiScale = 0.9;
        };

        gaming = {
          mangohud = {
            enable = true;
            fontSize = 18;
          };

          r2modman.enable = true;
          bottles.enable = false;
          prism-launcher.enable = true;
          mint.enable = false;
          osu.enable = true;
          beamng.enable = true;
          noita.enable = true;
        };
      };
    };

    services = {
      syncthing.enable = false;
      easyeffects.enable = true;
    };
  };

  home.stateVersion = "24.05";
}
