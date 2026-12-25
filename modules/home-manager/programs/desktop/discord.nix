{ pkgs }:
{
  home.packages = [
    pkgs.discord
    # Waiting for https://github.com/Vencord/Vesktop/pull/1198
    # (vesktop.override { withMiddleClickScroll = true; })
  ];

  ns.desktop = {
    hyprland.extraConf = # lua
      ''
        hl.window_rule({ match = { class = "vesktop|discord" }, workspace = "special:scratch3 silent" })
      '';
  };

  ns.persistence.directories = [
    ".config/discord"
    ".config/vesktop"
  ];
}
