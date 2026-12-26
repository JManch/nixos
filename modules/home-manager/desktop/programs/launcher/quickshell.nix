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
        hl.bind(mod .. " + " .. mod .. "_L", hl.dsp.exec_cmd("${quickshell.ipc} launcher apps"), { release = true })
      '';
  };
}
