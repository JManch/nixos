{
  lib,
  cfg,
  pkgs,
  config,
  pins,
  username,
  categoryCfg,
}:
let
  inherit (lib)
    ns
    mkIf
    hasInfix
    mkMerge
    mkOrder
    mkForce
    getExe'
    getExe
    replaceStrings
    foldl'
    concatMapAttrs
    optionalString
    mkOption
    literalExpression
    types
    optionalAttrs
    versionOlder
    ;
  inherit (config.${ns}.core) device home-manager;
  homeUwsm = config.${ns}.hmNs.desktop.uwsm;
in
[
  {
    guardType = "first";
    enableOpt = false;
    conditions = [ config.programs.uwsm.enable ];

    opts = {
      enable = mkOption {
        type = types.bool;
        default = config.programs.uwsm.enable;
        readOnly = true;
      };

      defaultDesktop = mkOption {
        type = with types; nullOr str;
        default = null;
        example = literalExpression "${pkgs.hyprland}/share/wayland-sessions/hyprland.desktop";
        description = ''
          If set, UWSM will automatically launch the set desktop without
          prompting for selection.

          Needs to be a full path for now: https://github.com/NixOS/nixpkgs/pull/474174#pullrequestreview-3618212377
        '';
      };

      appUnitOverrides = mkOption {
        type = with types; attrsOf lines;
        default = { };
        apply = v: (optionalAttrs home-manager.enable homeUwsm.appUnitOverrides) // v;
        description = ''
          Attribute set of unit overrides. Attribute name should be the unit
          name without the app- prefix. Attribute value should be the multiline
          unit string.
        '';
        example = {
          "discord-.scope" = ''
            [Scope]
            KillMode=mixed
          '';

          "steam@.service" = ''
            [Service]
            ...
          '';
        };
      };

      fumon.enable = mkOption {
        type = types.bool;
        default = device.type != "laptop";
        description = ''
          Whether to enable Fumon service monitor. Warning: can cause CPU
          spikes when launching units so probably best to disable on low
          powered devices and laptops.
        '';
      };
    };

    asserts = [
      # Seems ok to nest UWSM start calls by using a UWSM desktop entry but we
      # should prefer to avoid it
      # https://github.com/NixOS/nixpkgs/pull/355416#issuecomment-2481432259
      (cfg.defaultDesktop != null -> !hasInfix "uwsm" cfg.defaultDesktop)
      ''
        The UWSM default desktop entry should not be a UWSM variant. Use the
        default non-UWSM desktop entry instead.
      ''
      (versionOlder config.systemd.package.version "263")
      ''
        Systemd 263 lowers the default stop timeout of app-* user units from 90
        to 10 seconds. Set TimeoutStopSec in the app unit overrides that need
        longer (Steam, the gamemode game scopes and the locker's postUnlock
        script). The Anki TimeoutStopSec=5s override can be dropped. Then remove
        this assert.
      ''
    ];

    environment = {
      systemPackages = [ pkgs.app2unit ];
      sessionVariables = {
        # Even though I use the -t service flag pretty much everywhere in my
        # config still keep the default behaviour as scope because this is
        # generally how apps should be launched if we interactively run `app2unit
        # app.desktop` in a terminal. Launching with a keybind, launcher or
        # script should run the the app in a service since there's no value in
        # process or input/output inheritance in these cases.
        APP2UNIT_TYPE = "scope";
      };
    };

    systemd.user.services.fumon = {
      enable = cfg.fumon.enable;
      wantedBy = [ "graphical-session.target" ];
      path = mkForce [ ]; # reason explained in desktop/default.nix
      serviceConfig.ExecStart = [
        "" # to replace original ExecStart
        (getExe' config.programs.uwsm.package "fumon")
      ];
    };

    services.getty = mkMerge [
      (mkIf (!categoryCfg.displayManager.autoLogin) {
        # Automatically populate with primary user whilst still prompting for
        # password
        loginOptions = username;
        extraArgs = [ "--skip-login" ];
      })

      (mkIf categoryCfg.displayManager.autoLogin {
        autologinUser = username;
        autologinOnce = true;
      })
    ];

    # Unlock the GNOME keyring on auto login with the disk unlock secret cached
    # by systemd-cryptsetup. Getty auto login (`login -f`) skips the PAM auth
    # stack so pam_systemd_loadkey can't be used.
    security.pam.services.login.rules.session.keyring-autologin-unlock =
      let
        key = categoryCfg.displayManager.keyringUnlockKey;
        script = pkgs.writeShellApplication {
          name = "keyring-autologin-unlock";
          runtimeInputs = with pkgs; [
            keyutils
            getent
            util-linux
            coreutils
          ];
          text = ''
            [[ $PAM_TYPE == open_session && $PAM_USER == "${username}" ]] || exit 0

            # Read the secret in a throwaway session keyring so that root's
            # user keyring never gets linked into the login session keyring.
            # The cached secret is a NUL-separated list of the secrets entered
            # during boot (the last is the correct one). Invalidate the key
            # once read as nothing else needs it.
            # shellcheck disable=SC2016
            if ! secret=$(keyctl session - sh -c '
              keyctl link @u @s >/dev/null
              id=$(keyctl search @s user "$1") || exit 1
              keyctl pipe "$id"
              keyctl invalidate "$id"
            ' _ ${key} 2>/dev/null | tr '\0' '\n' | tail -n 1) || [[ -z $secret ]]; then
              logger -t keyring-autologin-unlock "Cached '${key}' secret not found in kernel keyring"
              exit 0
            fi

            # Equivalent to how pam_gnome_keyring starts the daemon. Our stdout
            # is discarded by pam_exec so the printed env vars are dropped.
            printf '%s' "$secret" | setpriv --reuid="$PAM_USER" --regid="$(id -g "$PAM_USER")" \
              --init-groups env HOME="$(getent passwd "$PAM_USER" | cut -d: -f6)" \
              ${config.security.wrapperDir}/gnome-keyring-daemon --daemonize --login
            logger -t keyring-autologin-unlock "Started gnome-keyring-daemon with cached '${key}' secret"
          '';
        };
      in
      mkIf (categoryCfg.displayManager.autoLogin && key != null) {
        # After pam_systemd (creates XDG_RUNTIME_DIR) and before pam_gnome_keyring
        order = config.security.pam.services.login.rules.session.gnome_keyring.order - 100;
        control = "optional";
        modulePath = "${config.security.pam.package}/lib/security/pam_exec.so";
        args = [
          "quiet"
          (getExe script)
        ];
      };

    # Only disable TTY clearing with autologin because it sometimes causes the
    # issue message to be printed over the login prompt
    systemd.services."getty@".serviceConfig.TTYVTDisallocate =
      mkIf categoryCfg.displayManager.autoLogin "no";

    # Remove excess new lines and use normal green instead of bright
    environment.etc.issue.text = ''
      [0;32m${replaceStrings [ "<<< " " >>>" ] [ "" "" ] config.services.getty.greetingLine}[0m
    '';

    security.loginDefs.settings = {
      # Disable timeout as with --skip-login the default timeout of 60 seconds
      # causes it to repeatedly timeout indefinitely
      LOGIN_TIMEOUT = 0;
    };

    environment.loginShellInit =
      let
        select = cfg.defaultDesktop == null;
      in
      mkIf (categoryCfg.displayManager.name == "uwsm") (
        mkOrder 2000
          # bash
          ''
            if uwsm check may-start -q${optionalString select " && uwsm select"}; then
              UWSM_SILENT_START=1 exec uwsm start ${if select then "default" else "-- ${cfg.defaultDesktop}"}
            fi
          ''
      );

    systemd.user.units = concatMapAttrs (unitName: text: {
      "app-${unitName}" = {
        inherit text;
        overrideStrategy = "asDropin";
      };
    }) cfg.appUnitOverrides;
  }

  {
    asserts = [
      (categoryCfg.displayManager.name == "uwsm" -> config.programs.uwsm.enable)
      "Using UWSM as a display manager requires it to be enabled"
    ];

    nixpkgs.overlays = [
      (_: prev: {
        uwsm = prev.uwsm.overrideAttrs (old: {
          inherit (pins._meta.uwsm) version;
          src = pins.uwsm;
          # Drops the deprecated *-graphical.slice units
          mesonFlags =
            assert lib.assertMsg (versionOlder pins._meta.uwsm.version "0.29")
              "Simple slices are permanent since uwsm v0.29, remove the simple-slices flag";
            old.mesonFlags ++ [ (lib.mesonEnable "simple-slices" true) ];
        });

        app2unit = prev.app2unit.overrideAttrs {
          inherit (pins._meta.app2unit) version;
          src = pins.app2unit;
          # Bare filenames like "foo.pdf" are otherwise treated as URLs
          postPatch = ''
            substituteInPlace app2unit --replace-fail \
              $'is_url() {\n' \
              $'is_url() {\n\tcase "$1" in *:*) ;; *) return 1 ;; esac\n'
          '';
        };
      })
    ];
  }
]
