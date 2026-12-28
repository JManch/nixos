{ lib, pkgs }:
let
  inherit (lib) ns getExe hiPrio;
in
{
  # Alacritty does not support the image protocol
  ns.programs.desktop.ghostty.enable = true;

  programs.yazi = {
    enable = true;
    shellWrapperName = "y";

    keymap.mgr.prepend_keymap = [
      {
        on = "<C-n>";
        run = "shell --orphan -- ${getExe pkgs.ripdrag} --all --and-exit --no-click %s";
        desc = "Drag and drop selected files";
      }
    ];
  };

  # Not using `xdg-terminal-exec` because it does not allow launching a non-default terminal
  home.packages = [
    (hiPrio (
      pkgs.runCommand "yazi-desktop-modify" { } ''
        mkdir -p $out/share/applications
        substitute ${pkgs.yazi}/share/applications/yazi.desktop $out/share/applications/yazi.desktop \
          --replace-fail "Exec=yazi %f" "Exec=ghostty --class=org.yazi.yazi --title=Yazi -e yazi %f" \
          --replace-fail "Terminal=true" "Terminal=false"
      ''
    ))
  ];

  xdg.mimeApps.defaultApplications."inode/directory" = [ "yazi.desktop" ];

  ns.desktop.hyprland.windowRules."yazi" =
    lib.${ns}.mkHyprlandCenterFloatRule "org\\.yazi\\.yazi" 60
      60;
}
