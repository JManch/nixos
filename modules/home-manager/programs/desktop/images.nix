{
  lib,
  args,
  pkgs,
  config,
}:
{
  home.packages = with pkgs; [
    (lib.${lib.ns}.flakePkgs args "hypriv").default
    gthumb # image editor
  ];

  ns.desktop.xdg.removeMimeTypePackages = [ pkgs.gthumb ];

  ns.desktop.hyprland.windowRules."hypriv" = lib.${lib.ns}.mkHyprlandCenterFloatRule "hypriv" 75 75;

  programs.zsh.shellAliases = {
    img-edit = "gthumb";
    screenshot-edit = "gthumb ${config.xdg.userDirs.pictures}/screenshots/*(.om[1])";
  };

  xdg.mimeApps.defaultApplications = lib.listToAttrs (
    map
      (type: {
        name = "image/${type}";
        value = [ "hypriv.desktop" ];
      })
      [
        "gif"
        "png"
        "jpeg"
        "webp"
      ]
  );
}
