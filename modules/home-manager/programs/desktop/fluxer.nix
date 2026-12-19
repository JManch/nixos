{
  lib,
  pkgs,
  config,
}:
{
  # Use Fluxer on Electron 45 rather than upstream's Electron 44 as it fixes idle
  # detection on Hyprland (ext-idle-notify-v1 support)
  home.packages = [
    (pkgs.${lib.ns}.fluxer-electron45.override {
      launcherPath = "${config.home.profileDirectory}/bin/fluxer";
    })
  ];

  ns.desktop.hyprland.extraConf = # lua
    ''
      hl.window_rule({ match = { class = "app\\.fluxer\\.FluxerDesktop|fluxer" }, workspace = "special:scratch3 silent" })
    '';

  ns.persistence.directories = [ ".config/fluxer" ];
}
