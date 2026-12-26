{ lib, config }:
let
  inherit (lib) ns;
  inherit (config.${ns}) desktop;
  inherit (desktop.services) quickshell;
in
{
  enableOpt = false;
  conditions = [ (desktop.launcher == "quickshell") ];

  asserts = [
    quickshell.enable
    "The quickshell launcher requires the quickshell service to be enabled"
  ];

  ns.desktop.hyprland = {
    binds = [ (lib.${ns}.mkHyprExec "mod" "Space" "${quickshell.ipc} launcher overview") ];
    extraConf = # lua
      ''
        -- Tapping opens the launcher and holding shows the bar. The shell gets notified of the
        -- release as well.
        local mod_key = mod .. " + " .. mod .. "_L"
        local mod_held = false
        hl.bind(mod_key, hl.dsp.global("shell:show-bar"), { long_press = true })
        hl.bind(mod_key, function() mod_held = true end, { long_press = true })
        hl.bind(mod_key, function()
          if not mod_held then hl.exec_cmd("${quickshell.ipc} launcher apps") end
        end, { release = true })
        -- Unlike the bind above, it also triggers if other keys were pressed
        hl.bind(mod_key, function() mod_held = false end, { release = true, transparent = true, submap_universal = true, locked = true })
      '';
  };
}
