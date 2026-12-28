{
  lib,
  pkgs,
}:
let
  inherit (lib) ns mkBefore assertMsg;

  feishin =
    assert assertMsg (pkgs.feishin.version == "1.17.0") "feishin override can be removed";
    pkgs.feishin.overrideAttrs (
      final: _: {
        version = "1.17.0-unstable-2026-12-27";
        src = pkgs.fetchFromGitHub {
          owner = "jeffvli";
          repo = "feishin";
          rev = "8a9ea6667a2c741b75d3662926fa146f4dc9e04e";
          hash = "sha256-AePYgFaETbPz5lIagPo+6+AmrlTTgixSJMuekvGRVR0=";
        };
        pnpmDeps = pkgs.fetchPnpmDeps {
          inherit (final) pname version src;
          pnpm = pkgs.pnpm_11;
          fetcherVersion = 4;
          hash = "sha256-w7gm0yMir6s+Vzx1ZE1TKFQf2DwI/Y8HCJVSXQSBftQ=";
        };
      }
    );
in
{
  home.packages = [
    # we don't want feishin loading mpv scripts
    (pkgs.symlinkJoin {
      name = "feishin-mpv-unwrapped";
      paths = [ (lib.${ns}.addPatches feishin [ "feishin-notifications.patch" ]) ];
      nativeBuildInputs = [ pkgs.makeWrapper ];
      postBuild = ''
        wrapProgram $out/bin/feishin \
          --prefix PATH : ${pkgs.mpv-unwrapped}/bin:${pkgs.libnotify}/bin
      '';
    })
  ];

  ns.programs.desktop.music.enable = true;

  ns.desktop = {
    services.playerctl.musicPlayers = mkBefore [ "Feishin" ];

    hyprland.extraConf = # lua
      ''
        hl.window_rule({ match = { class = "feishin" }, workspace = "special:scratch2 silent" })
      '';
  };

  ns.persistence.directories = [ ".config/feishin" ];
}
