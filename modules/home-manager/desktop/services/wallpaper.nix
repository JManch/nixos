{
  lib,
  cfg,
  pkgs,
  config,
}:
let
  inherit (lib)
    ns
    types
    mkOption
    attrValues
    genAttrs
    mkEnableOption
    ;
  inherit (config.${ns}.desktop.services) darkman;
  inherit (pkgs.${ns}) wallpapers;
in
{
  # The wallpaper itself is drawn by quickshell
  requirements = [ "desktop.services.quickshell" ];

  opts = {
    randomise.enable = mkEnableOption ''
      a random wallpaper each day. All hosts that have the same wallpapers
      select the same one
    '';

    defaults = {
      default = mkOption {
        type = types.package;
        default = wallpapers.rx7;
        description = ''
          The default wallpaper to use if randomise is disabled.
        '';
      };

      dark = mkOption {
        type = types.package;
        default = cfg.defaults.default;
        description = ''
          The dark theme wallpaper to use if randomise is disabled and
          darkman is enabled.
        '';
      };

      light = mkOption {
        type = types.package;
        default = cfg.defaults.default;
        description = ''
          The light theme wallpaper to use if randomise is disabled and
          darkman is enabled.
        '';
      };
    };
  };

  categoryConfig.quickshell.wallpapers = genAttrs [ "dark" "light" ] (
    theme:
    if cfg.randomise.enable then
      # Sorted by file name so the order is the same on all hosts
      map toString (attrValues wallpapers."${if darkman.enable then theme else "all"}-wallpapers".entries)
    else
      [ (toString cfg.defaults.${if darkman.enable then theme else "default"}) ]
  );
}
