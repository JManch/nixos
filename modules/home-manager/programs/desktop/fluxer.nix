{ pkgs }:
{
  home.packages = [ pkgs.fluxer-bin ];

  ns.desktop.hyprland.extraConf = # lua
    ''
      hl.window_rule({ match = { class = "app\\.fluxer\\.FluxerDesktop|fluxer" }, workspace = "special:scratch3 silent" })
    '';

  ns.persistence.directories = [ ".config/fluxer" ];
}
