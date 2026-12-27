{
  lib,
  cfg,
  pkgs,
  config,
}:
let
  inherit (lib)
    ns
    mkIf
    types
    mkDefault
    genAttrs
    mkOption
    optional
    mkEnableOption
    ;
  inherit (config.${ns}.core) home-manager device;
  inherit (config.${ns}.hmNs.desktop.programs) locker;
  homeDesktop = config.${ns}.hmNs.desktop;
in
{
  enableOpt = true;

  opts = {
    desktopEnvironment = mkOption {
      type =
        with types;
        nullOr (enum [
          "xfce"
          "gnome"
          "plasma"
        ]);
      default = null;
      description = ''
        The desktop environment to use. The window manager is configured in
        home manager. Some windows managers don't require a desktop
        environment and some desktop environments include a window manager.
      '';
    };

    displayManager = {
      name = mkOption {
        type =
          with types;
          nullOr (enum [
            "greetd"
            "uwsm"
          ]);
        default = null;
        description = ''
          The display manager to use. If null, will be nothing or whatever the
          desktop environment uses.
        '';
      };

      autoLogin = mkEnableOption ''
        auto graphical session login. Should only be used in combination with
        full disk encryption requiring a passphrase or TPM pin. The graphical
        session will still lock after sleep or suspend.
      '';

      keyringUnlockKey = mkOption {
        type =
          with types;
          nullOr (enum [
            "cryptsetup"
            "tpm2-pin"
            "fido2-pin"
            "luks2-pin"
          ]);
        default = null;
        example = "tpm2-pin";
        description = ''
          Kernel keyring key that systemd-cryptsetup caches the disk unlock
          secret in. If set, the secret unlocks the GNOME login keyring on
          auto login so the keyring password must match it.
        '';
      };
    };

    suspend.enable = mkOption {
      type = types.bool;
      default = true;
      description = ''
        Whether to enable suspend to RAM. Disable on hosts where the hardware
        does not support it.
      '';
    };
  };

  i18n.defaultLocale = "en_GB.UTF-8";
  services.xserver.excludePackages = [ pkgs.xterm ];
  hardware.graphics.enable = true;
  boot.kernelParams = [ "consoleblank=180" ]; # turn off displays when idle in console

  # We do not need these accessibility services
  # https://github.com/NixOS/nixpkgs/pull/329658
  services.speechd.enable = false;
  services.orca.enable = false;

  # Some apps may use this to optimise for power savings
  services.upower = {
    enable = mkDefault (device.type == "laptop");
    percentageLow = 15;
    percentageCritical = 5;
    percentageAction = 3;
  };

  # Service doesn't autostart otherwise https://github.com/NixOS/nixpkgs/issues/81138
  systemd.services.upower.wantedBy = mkIf config.services.upower.enable [ "graphical.target" ];

  # Enables wayland for all apps that support it
  environment.sessionVariables.NIXOS_OZONE_WL = 1;

  # Some apps like vscode need the keyring for saving credentials.
  # WARN: May need to manually create a "login" keyring for this to work
  # correctly. Seahorse is an easy way to do this. To enable automatic
  # keyring unlock on login use the same password as our user.
  services.gnome.gnome-keyring.enable = true;
  ns.persistenceHome.directories = [
    {
      directory = ".local/share/keyrings";
      mode = "0700";
    }
  ]
  # Persist xdg-permission-store permission decision for apps e.g. camera access.
  # For some reason even non-flatpak apps store the decision in this path??
  # https://github.com/flatpak/xdg-desktop-portal/issues/648#issuecomment-942373200
  # Do not need this if flatpak is enabled since in that case we persist the parent dir.
  ++ optional (!config.${ns}.programs.flatpak.enable) ".local/share/flatpak/db";

  # xdg-document-portal depends on fuse
  # https://github.com/NixOS/nixpkgs/pull/528369
  programs.fuse.enable = true;

  # Necessary for xdg-portal home-manager module to work with useUserPackages enabled
  # https://github.com/nix-community/home-manager/pull/5184
  # NOTE: When https://github.com/nix-community/home-manager/pull/2548 gets
  # merged this may no longer be needed
  environment.pathsToLink = mkIf home-manager.enable [
    "/share/xdg-desktop-portal"
    "/share/applications"
  ];

  systemd.targets = mkIf (!cfg.suspend.enable) (
    genAttrs
      [
        "sleep"
        "suspend"
        "hibernate"
        "hybrid-sleep"
      ]
      (_: {
        enable = false;
        unitConfig.DefaultDependencies = false;
      })
  );

  environment.etc."systemd/system-sleep/post-hibernate-unlock-graphical-session" =
    mkIf
      (
        cfg.displayManager.autoLogin
        && home-manager.enable
        && homeDesktop.enable
        && locker.package != null
        && locker.unlockCmd != null
      )
      {
        source = pkgs.writeShellScript "post-hibernate-unlock-graphical-session" ''
          if [ "$1-$SYSTEMD_SLEEP_ACTION" = "post-hibernate" ]; then
            ${locker.unlockCmd}
          fi
        '';
      };

  # Fix the session slice for home-manager services. I don't think it's
  # possible to do drop-in overrides like this with home-manager.

  # You'd expect service overrides with `systemd.user.services` to only set
  # what you've defined but confusingly Nixpkgs sets the service's PATH by
  # default in an undocumented way. This overrides the PATH set in the
  # systemd user environment and breaks our portal services.
  # https://github.com/NixOS/nixpkgs/blame/18bcb1ef6e5397826e4bfae8ae95f1f88bf59f4f/nixos/lib/systemd-lib.nix#L512

  # For system services this isn't an issue since `systemctl
  # show-environment` is basically empty anyway. For user services
  # however, this is a nasty pitfall. Note: this only affects overrides
  # of units provided in packages; not those declared with Nix.

  # We workaround this by instead defining plain unit files containing just
  # the set text. Setting `systemd.user.services.<name>.path = mkForce []`
  # also works (it still adds extra Environment= vars however).

  # Update: nixpkgs got an `enableDefaultPath` option to workaround this but
  # I'm going to keep doing `text` overrides to avoid Environment pollution.
  # The other portal units already set this upstream
  systemd.user.units."xdg-desktop-portal-gtk.service" = {
    overrideStrategy = "asDropin";
    text = ''
      [Service]
      Slice=session.slice
    '';
  };
}
