{
  lib,
  cfg,
  args,
  pkgs,
  config,
}:
let
  inherit (lib)
    ns
    mkIf
    optional
    getExe'
    getExe
    mkEnableOption
    ;
  inherit (config.${ns}.desktop.services) darkman;
  nvimPackage = pkgs.${ns}.nvim;
in
{
  opts.neovide.enable = mkEnableOption "neovide";

  programs.zsh.shellAliases = {
    vi = "nvim";
    vim = "nvim";
    vimdiff = "nvim -d";
  };

  home.packages = [
    (lib.${ns}.wrapAlacrittyOpaque args nvimPackage)
  ]
  ++ optional cfg.neovide.enable pkgs.neovide;

  home.sessionVariables = {
    EDITOR = "nvim";
    NIX_NEOVIM_DARKMAN = if darkman.enable then 1 else 0;
  };

  xdg.mimeApps = mkIf config.${ns}.desktop.enable {
    defaultApplications = {
      # Renamed in Neovim 0.13, which nvf does not use yet. Missing entries are skipped.
      "text/plain" = [
        "org.neovim.nvim.desktop"
        (
          assert lib.assertMsg (lib.versionOlder nvimPackage.mnwConfig.neovim.version "0.13")
            "Remove nvim.desktop from the text/plain default now that nvf uses Neovim 0.13";
          "nvim.desktop"
        )
      ];
    };
  };

  # Change theme of all active Neovim instances
  ns.desktop.darkman.switchScripts.neovim =
    theme: # bash
    ''
      ${getExe' pkgs.coreutils "ls"} "$XDG_RUNTIME_DIR"/nvf.*.0 | ${getExe' pkgs.findutils "xargs"} -I {} \
        ${getExe nvimPackage} --server {} --remote-expr "execute('Sunset${
          if theme == "dark" then "Night" else "Day"
        }')"
    '';

  ns.persistence.directories = [
    ".cache/nvf"
    ".local/share/nvf"
    ".local/state/nvf"
  ];
}
