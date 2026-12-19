{
  lib,
  pkgs,
  sources,
}:
let
  pin = sources.fluxer-desktop;
  # npins records GitHub's expiring signed asset URL so only use it to get the
  # version and download from the stable versioned URL instead
  version = lib.head (builtins.match ".*Fluxer-([0-9.]+)-linux.*" pin.url);
  src = pkgs.fetchurl {
    name = "fluxer-bin-${version}.AppImage";
    url = "https://pkgs.fluxer.com/desktop/stable/linux/x64/${version}/appimage";
    inherit (pin) hash;
  };
in
{
  home.packages = [
    ((pkgs.fluxer-bin.override { fetchurl = _: src; }).overrideAttrs {
      name = "fluxer-bin-${version}";
    })
  ];

  ns.desktop.hyprland.extraConf = # lua
    ''
      hl.window_rule({ match = { class = "app\\.fluxer\\.FluxerDesktop|fluxer" }, workspace = "special:scratch3 silent" })
    '';

  ns.persistence.directories = [ ".config/fluxer" ];
}
