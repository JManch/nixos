{
  lib,
  cfg,
  pkgs,
  config,
  inputs,
}:
let
  inherit (lib)
    ns
    getExe
    mkVMOverride
    versionOlder
    optional
    mkMerge
    ;
  inherit (config.${ns}.system) virtualisation;
  inherit (inputs.nix-resources.secrets) fqDomain;
  inherit (config.age.secrets)
    vaultwardenVars
    vaultwardenSMTPVars
    vaultwardenPublicBackupKey
    ;

  dataDir = "/var/lib/bitwarden_rs";
  backupDir = "/var/backup/vaultwarden";
  uploadDir = "/run/vaultwarden-cloud-upload";
  archiveDir = "/var/backup/vaultwarden-archive";

  # Fails if the vault database is corrupt or has no users
  checkVault = ''
    check_vault() {
      local db="file:$1/db.sqlite3?immutable=1"
      if [[ ! -f "$1/db.sqlite3" ]]; then
        echo "Error: vault has no database" >&2
        return 1
      fi
      if [[ $(sqlite3 "$db" "PRAGMA integrity_check") != "ok" ]]; then
        echo "Error: vault database failed the integrity check" >&2
        return 1
      fi
      if [[ $(sqlite3 "$db" "SELECT count(*) FROM users") -eq 0 ]]; then
        echo "Error: vault database has no users" >&2
        return 1
      fi
      sqlite3 -list -noheader "$db" "SELECT 'Vault has ' || count(*) || ' items, last updated ' || ifnull(max(updated_at), 'never') FROM ciphers"
    }
  '';

  # We don't use `services.vaultwarden.backupDir` from nixpkgs because its script
  # ignores database errors and never removes deleted files from the backup
  backupScript = pkgs.writeShellApplication {
    name = "vaultwarden-backup";
    runtimeInputs = with pkgs; [
      coreutils
      findutils
      gnutar
      bzip2
      sqlite
      age
    ];
    text = ''
      ${checkVault}
      umask 0077

      find "${backupDir}" -mindepth 1 -delete
      sqlite3 -cmd ".timeout 30000" "${dataDir}/db.sqlite3" ".backup '${backupDir}/db.sqlite3'"
      # Restores leave the previous vault in .pre-restore-*
      find "${dataDir}" -mindepth 1 -maxdepth 1 \
        ! -name 'db.*' ! -name icon_cache ! -name tmp ! -name '.restore-*' ! -name '.pre-restore-*' \
        -exec cp -r -t "${backupDir}" {} +
      check_vault "${backupDir}"

      time=$(date +%s)
      tmp=$(mktemp -d -p "${archiveDir}" .tmp-XXXXXX)
      trap 'rm -rf "$tmp"' EXIT
      cd "$tmp"
      # We can't decrypt this here as the private key is not stored on this host
      tar -cjf - -C "${backupDir}" . | age -R ${vaultwardenPublicBackupKey.path} -o "$time"
      sha256sum "$time" > "$time-sha256"

      # Prepare cloud upload folder
      find "${uploadDir}" -mindepth 1 -delete
      cp -p "$time" "$time-sha256" "${uploadDir}"

      # Archive locally
      for file in "${archiveDir}"/latest*; do
        if [[ -e $file ]]; then
          mv "$file" "''${file/latest/last}"
        fi
      done
      mv "$time" "${archiveDir}/latest"
      mv "$time-sha256" "${archiveDir}/latest-sha256"
    '';
  };

  restoreScript = pkgs.writeShellApplication {
    name = "vaultwarden-restore-backup";
    runtimeInputs = with pkgs; [
      coreutils
      findutils
      age
      bzip2
      gnutar
      sqlite
      systemd
    ];
    text = ''
      ${checkVault}
      test_only=false
      if [[ ''${1:-} == "--test" ]]; then
        test_only=true
        shift
      fi

      if [[ $# -ne 2 ]]; then
        echo "Usage: vaultwarden-restore-backup [--test] <backup> <encrypted_private_key>"
        echo "--test checks that the backup can be restored without touching the vault"
        exit 1
      fi

      if [[ $(id -u) != 0 ]]; then
         echo "This script must be run as root" >&2
         exit 1
      fi

      echo "Tip: if you've restored from the Restic backup you can use the backup at ${archiveDir}/latest"

      backup=$1
      key=$2
      vault="${dataDir}"
      umask 0077

      for file in "$backup" "$key"; do
        if [[ ! -e $file ]]; then
          echo "Error: $file file does not exist" >&2
          exit 1
        fi
      done

      if [[ $test_only = true ]]; then
        # Keep the decrypted vault in memory
        new=$(mktemp -d -p /dev/shm)
      else
        if [[ ! -d $vault ]]; then
          echo "Error: The vaultwarden state directory $vault does not exist" >&2
          exit 1
        fi
        # Must be inside the vault dir as it could be a mount point
        new=$(mktemp -d -p "$vault" .restore-XXXXXX)
      fi
      trap 'rm -rf "$new"' EXIT

      confirm() {
        read -p "$1 (y/N): " -n 1 -r
        echo
        if [[ ! $REPLY =~ ^[Yy]$ ]]; then
          echo "Aborting"
          exit 1
        fi
      }

      echo "Hash: $(sha256sum "$backup")"
      confirm "Does the hash match the expected value? (compare with both email and the hash file)"

      # Do not touch the current vault until we know that the backup is good
      age -d "$key" | age -d -i - "$backup" | tar -xjf - -C "$new"
      check_vault "$new"

      if [[ $test_only = true ]]; then
        echo "Backup is good. The current vault was not changed."
        exit 0
      fi

      confirm "Replace the current vault ($vault) with this backup?"

      systemctl stop vaultwarden
      old="$vault/.pre-restore-$(date +%s)"
      mkdir "$old"
      find "$vault" -mindepth 1 -maxdepth 1 ! -name '.restore-*' ! -name '.pre-restore-*' -exec mv -t "$old" {} +
      find "$new" -mindepth 1 -maxdepth 1 -exec mv -t "$vault" {} +
      chown -R vaultwarden:vaultwarden "$vault"

      echo "Vault successfully restored. The vaultwarden service must be manually started again."
      echo "The previous vault is in $old, delete it once everything works."
    '';
  };
in
{
  requirements = [
    "services.caddy"
    "services.fail2ban"
  ];

  asserts = [
    (versionOlder config.system.stateVersion "24.11")
    "Vaultwarden's data directory is /var/lib/vaultwarden from stateVersion 24.11. Move the existing data and update `dataDir`."
  ];

  opts = with lib; {
    adminInterface = mkEnableOption "admin interface. Keep disabled and enable when needed.";

    port = mkOption {
      type = types.port;
      default = 8222;
    };

    extraAllowedAddresses = mkOption {
      type = types.listOf types.str;
      default = [ ];
      description = ''
        List of address to give access to Vaultwarden in addition to the
        trusted list.
      '';
    };
  };

  services.vaultwarden = {
    enable = true;
    environmentFile = vaultwardenVars.path;

    config = {
      # Reference: https://github.com/dani-garcia/vaultwarden/blob/1.30.5/.env.template
      DOMAIN = "https://vaultwarden.${fqDomain}";
      SIGNUPS_ALLOWED = false;
      INVITATIONS_ALLOWED = false;
      SHOW_PASSWORD_HINT = false;
      ROCKET_PORT = cfg.port;
      # WARN: Vaultwarden exposes icons under /icons so login domains in the
      # vault are exposed to anyone who can access the server. Since we limit
      # vaultwarden exposure to LAN this is ok.

      # If an icon is not loading it may be due to a previously failed attempt
      # to fetch the icon. Vaultwarden creates a .miss file in the icon cache
      # which has to be manually deleted. Remember to also clear browser cache
      # when refreshing the page (CTRL+F5).
      ICON_BLACKLIST_NON_GLOBAL_IPS = false;
    };
  };

  # Upstream has good systemd hardening
  systemd.services."vaultwarden".serviceConfig.EnvironmentFile =
    (optional (!virtualisation.vmVariant) vaultwardenSMTPVars.path)
    ++ (optional (!cfg.adminInterface) (
      pkgs.writeText "vaultwarden-disable-admin" ''
        ADMIN_TOKEN=""
      ''
    ));

  # Run backup twice a day
  systemd.timers."backup-vaultwarden" = {
    wantedBy = [ "timers.target" ];
    timerConfig = {
      OnCalendar = "08,20:00";
      Persistent = true;
    };
    unitConfig.X-OnlyManualStart = true;
  };

  systemd.services."backup-vaultwarden" = {
    description = "Backup Vaultwarden";
    # Vaultwarden can fail with "database is locked" if they start together
    before = [ "vaultwarden.service" ];
    restartIfChanged = false;
    serviceConfig = {
      Type = "oneshot";
      ExecStart = getExe backupScript;
      User = "vaultwarden";
      Group = "vaultwarden";
      PrivateTmp = true;
      # The rclone backup reads this after the service has finished
      RuntimeDirectory = baseNameOf uploadDir;
      RuntimeDirectoryMode = "0700";
      RuntimeDirectoryPreserve = true;
    };
  };

  # The uploads don't start if this fails so they can't send a notification
  ns.services.failureNotifyServices."backup-vaultwarden" = {
    title = "Vaultwarden Backup Failure";
    discord.enable = true;
    discord.var = "VAULTWARDEN";
  };

  ns.adminPackages = [ restoreScript ];

  systemd.tmpfiles.rules = [
    "d ${backupDir} 0700 vaultwarden vaultwarden - -"
    "d ${archiveDir} 0700 vaultwarden vaultwarden - -"
  ];

  # Unfortunately the bitwarden app does not support TLS client authentication
  # https://github.com/bitwarden/mobile/issues/582
  # https://github.com/bitwarden/mobile/pull/2629
  ns.services.caddy.virtualHosts.vaultwarden = {
    inherit (cfg) extraAllowedAddresses;
    extraConfig = ''
      reverse_proxy http://127.0.0.1:${toString cfg.port} {
        # Send the true remote IP to Rocket, so that Vaultwarden can put this
        # in the log
        header_up X-Real-IP {remote_host}
      }
    '';
  };

  ns.backups = {
    vaultwarden-restic = {
      backend = "restic";
      paths = [ archiveDir ];
      timerConfig = null;
      notifications = {
        failure.config = {
          title = "Vaultwarden Restic Backup Failure";
          discord.enable = true;
          discord.var = "VAULTWARDEN";
        };
        healthCheck.enable = true;
      };

      restore.pathOwnership.${archiveDir} = {
        user = "vaultwarden";
        group = "vaultwarden";
      };
    };

    vaultwarden-rclone = {
      backend = "rclone";
      paths = [ uploadDir ];
      doNotModifyPaths = true;
      timerConfig = null;

      notifications = {
        failure.config = {
          title = "Vaultwarden Rclone Backup Failure";
          discord.enable = true;
          discord.var = "VAULTWARDEN";
        };

        success = {
          enable = true;
          config = {
            title = "Vaultwarden Rclone Backup Success";
            contentsScript =
              (pkgs.writeShellScript "vaultwarden-success-notification-contents" ''
                export PATH="${pkgs.coreutils}/bin:${pkgs.fd}/bin:$PATH"
                timestamp=$(fd --base-directory ${uploadDir} -E '*sha256')
                timestamp_file="${uploadDir}/$timestamp"
                echo -e "Timestamp: $timestamp ($(date -d @"$timestamp" +"%Y-%m-%d %H:%M:%S"))\nHash: $(cut -d ' ' -f 1 "$timestamp_file-sha256")\nSize: $(stat -c%s "$timestamp_file" | numfmt --to=iec-i --suffix=B --format="%.1f")\n"
              '').outPath;
            discord.enable = true;
            discord.var = "VAULTWARDEN";
          };
        };

        healthCheck.enable = true;
      };

      backendOptions = {
        # remote = "protondrive";
        # mode = "copy";
        # remotePaths.${uploadDir} = "vaultwarden";
        # flags = [
        #   "--protondrive-replace-existing-draft=true"
        #   "--no-traverse"
        # ];
        remote = "filen";
        mode = "copy";
        remotePaths.${uploadDir} = "vaultwarden";
        prune.maxAge = "90d";
      };

      restore.pathOwnership.${uploadDir} = {
        user = "vaultwarden";
        group = "vaultwarden";
      };
    };
  };

  systemd.services."rclone-backups-vaultwarden-rclone" = {
    after = [ "backup-vaultwarden.service" ];
    requires = [ "backup-vaultwarden.service" ];
    wantedBy = [ "backup-vaultwarden.service" ];
  };

  systemd.services."restic-backups-vaultwarden-restic" = {
    after = [ "backup-vaultwarden.service" ];
    requires = [ "backup-vaultwarden.service" ];
    wantedBy = [ "backup-vaultwarden.service" ];
  };

  services.fail2ban.jails =
    let
      mkJail = name: failregex: {
        ${name} = {
          enabled = true;

          settings = {
            port = "${toString cfg.port},http,https";
            backend = "systemd";
          };

          filter.Definition = {
            inherit failregex;
            ignoreregex = "";
            journalmatch = "_SYSTEMD_UNIT=vaultwarden.service";
          };
        };
      };
    in
    mkMerge [
      (mkJail "vaultwarden-login" ''^.*Username or password is incorrect\. Try again\. IP: <ADDR>\..*$'')
      (mkJail "vaultwarden-2fa" "^.*Invalid TOTP code.*IP: <ADDR>.*$")
      (mkJail "vaultwarden-admin" ''^.*Invalid admin token\. IP: <ADDR>.*$'')
    ];

  ns.persistence.directories = [
    {
      directory = dataDir;
      user = "vaultwarden";
      group = "vaultwarden";
      mode = "0700";
    }
    {
      # Just stores rclone config files
      directory = "/var/lib/vaultwarden-cloud-backup";
      user = "vaultwarden";
      group = "vaultwarden";
      mode = "0700";
    }
    {
      # Stores the latest vault backup
      directory = backupDir;
      user = "vaultwarden";
      group = "vaultwarden";
      mode = "0700";
    }
    {
      # Stores last two compressed backups
      directory = archiveDir;
      user = "vaultwarden";
      group = "vaultwarden";
      mode = "0700";
    }
  ];

  virtualisation.vmVariant = {
    systemd.timers.backup-vaultwarden.enable = mkVMOverride false;
    networking.firewall.allowedTCPPorts = [ cfg.port ];

    services.vaultwarden = {
      environmentFile = mkVMOverride null;
      config.DOMAIN = mkVMOverride "http://127.0.0.1";
      config.ROCKET_ADDRESS = "0.0.0.0";
    };
  };
}
