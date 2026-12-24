{
  lib,
  args,
  pkgs,
  config,
  osConfig,
}:
let
  inherit (lib) ns getExe;
  inherit (lib.${ns}) mkHyprBind mkHyprExec;
  osd = lib.${ns}.osdCommand pkgs config.${ns}.desktop.services.quickshell;
in
{
  xdg.configFile."hypr/hyprsunset.conf".text = ''
    profile {
      time = 7:00
      temperature = 4000
    }

    profile {
      time = 8:00
      temperature = 5000
    }

    profile {
      time = 9:00
      temperature = 6000
    }

    profile {
      time = 10:00
      identity = true
    }

    profile {
      time = 20:00
      temperature = 6000
    }

    profile {
      time = 21:00
      temperature = 5000
    }

    profile {
      time = 22:00
      temperature = 4000
    }

    profile {
      time = 23:00
      temperature = 3000
    }
  '';

  systemd.user.services.hyprsunset = {
    Unit = {
      Description = "An application to enable a blue-light filter on Hyprland.";
      PartOf = [ "graphical-session.target" ];
      Requisite = [ "graphical-session.target" ];
      After = [ "graphical-session.target" ];
    };

    Service = {
      Slice = "background${lib.${ns}.sliceSuffix osConfig}.slice";
      ExecStart = getExe (lib.${ns}.flakePkgs args "hyprsunset").hyprsunset;
    };

    Install.WantedBy = [ "graphical-session.target" ];
  };

  ns.desktop.hyprland.binds =
    let
      # The level goes from 1000K to 6500K, which is neutral
      showTemperature = pkgs.writeShellScript "hypr-show-temperature" ''
        temperature=$(hyprctl hyprsunset temperature)
        ${osd} level 󰔄 "Temperature" "''${temperature}K" $(( (temperature - 1000) / 55 ))
      '';

      modifyGamma = pkgs.writeShellScript "hypr-modify-gamma" ''
        current=$(hyprctl hyprsunset gamma)
        new=$(${getExe pkgs.gawk} -v num="$current" -v mod="$1" 'BEGIN {
          rounded = (5 * sprintf("%.0f", num / 5)) + mod;
          if (rounded < 0) bounded = 0;
          else if (rounded > 100) bounded = 100;
          else bounded = rounded;
          print bounded;
        }')
        # Not using the hyprsunset increment/decrement functionality because it has rounding issues
        hyprctl hyprsunset gamma "$new"
        ${osd} level 󰃞 "Gamma" "$new%" "$new"
      '';

      resetGamma = pkgs.writeShellScript "hypr-reset-gamma" ''
        hyprctl hyprsunset reset gamma
        gamma=$(printf "%.0f" "$(hyprctl hyprsunset gamma)")
        ${osd} level 󰃞 "Gamma" "$gamma%" "$gamma"
      '';

      modifyTemperature = pkgs.writeShellScript "hypr-modify-temperature" ''
        hyprctl hyprsunset temperature "$1"
        ${showTemperature}
      '';

      resetTemperature = pkgs.writeShellScript "hypr-reset-temperature" ''
        hyprctl hyprsunset reset temperature
        ${showTemperature}
      '';

    in
    [
      (mkHyprExec "mod" "XF86MonBrightnessUp" "${modifyGamma} 5")
      (mkHyprExec "mod" "F8" "${modifyGamma} 5")
      (mkHyprExec "mod" "XF86MonBrightnessDown" "${modifyGamma} -5")
      (mkHyprExec "mod" "F7" "${modifyGamma} -5")
      (mkHyprExec "mod_shift" "XF86MonBrightnessUp" "${modifyTemperature} +200")
      (mkHyprExec "mod_shift" "F8" "${modifyTemperature} +200")
      (mkHyprExec "mod_shift" "XF86MonBrightnessDown" "${modifyTemperature} -200")
      (mkHyprExec "mod_shift" "F7" "${modifyTemperature} -200")

      # Reset with long press
      (mkHyprBind "mod" "XF86MonBrightnessUp" ''hl.dsp.exec_cmd("${resetGamma}"), { long_press = true }'')
      (mkHyprBind "mod" "F8" ''hl.dsp.exec_cmd("${resetGamma}"), { long_press = true }'')
      (mkHyprBind "mod" "XF86MonBrightnessDown"
        ''hl.dsp.exec_cmd("${resetGamma}"), { long_press = true }''
      )
      (mkHyprBind "mod" "F7" ''hl.dsp.exec_cmd("${resetGamma}"), { long_press = true }'')
      (mkHyprBind "mod_shift" "XF86MonBrightnessUp"
        ''hl.dsp.exec_cmd("${resetTemperature}"), { long_press = true }''
      )
      (mkHyprBind "mod_shift" "F8" ''hl.dsp.exec_cmd("${resetTemperature}"), { long_press = true }'')
      (mkHyprBind "mod_shift" "XF86MonBrightnessDown"
        ''hl.dsp.exec_cmd("${resetTemperature}"), { long_press = true }''
      )
      (mkHyprBind "mod_shift" "F7" ''hl.dsp.exec_cmd("${resetTemperature}"), { long_press = true }'')
    ];

  ns.desktop.programs.locker.postUnlockScript =
    "${lib.getExe' pkgs.hyprland "hyprctl"} hyprsunset reset gamma";
}
