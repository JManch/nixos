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
    mkOption
    types
    concatStrings
    concatStringsSep
    mapAttrsToList
    singleton
    ;
  inherit (inputs.nix-resources.secrets) fqDomain mikrotikDDNS;
  inherit (pkgs.${ns}) fluxer-server;
  # Must match the major version of the existing cluster
  postgresql = pkgs.postgresql_17;
  interface = "ve-fluxer";
  uid = 65532;

  ports = {
    http = 8080;
    voiceTcp = 7881;
    voiceUdp = 7882;
  };

  environment = {
    FLUXER_DATA_DIR = "/var/lib/fluxer";
    FLUXER_DOMAIN = "fluxer.${fqDomain}";
    FLUXER_EDGE_MODE = "proxy";
    FLUXER_EDGE_BIND = "0.0.0.0:${toString ports.http}";
    FLUXER_EDGE_TRUSTED_PROXIES = "${cfg.hostAddress}/32";
    FLUXER_LIVEKIT_TCP_PORT = toString ports.voiceTcp;
    FLUXER_LIVEKIT_UDP_PORT = toString ports.voiceUdp;
    FLUXER_POSTGRES_BIN_DIR = "${postgresql}/bin";
    FLUXER_UPDATE_CHECK = "false";
  };

  envFile = pkgs.writeText "fluxer.env" (
    concatStrings (mapAttrsToList (name: value: "${name}=${value}\n") environment)
  );

  # Runs fluxerd commands (setup-token, users, backup, ps, logs...) in the
  # service's environment
  fluxerctl = pkgs.writeShellScriptBin "fluxerctl" ''
    exec ${lib.getExe pkgs.nixos-container} run fluxer -- \
      systemd-run --quiet --pipe --wait --collect \
      -p User=fluxer -p Group=fluxer \
      -p WorkingDirectory=/var/lib/fluxer \
      -p EnvironmentFile=${envFile} \
      -p ProtectSystem=strict -p ProtectHome=yes \
      -p ReadWritePaths=/var/lib/fluxer -p ReadWritePaths=-/run/fluxer \
      -p PrivateTmp=yes -p NoNewPrivileges=yes \
      ${lib.getExe fluxer-server} "$@"
  '';
in
{
  opts = {
    hostAddress = mkOption {
      type = types.str;
      default = "10.233.10.1";
      description = "IPv4 address of the host end of the container's veth pair";
    };

    localAddress = mkOption {
      type = types.str;
      default = "10.233.10.2";
      description = ''
        IPv4 address of the container. The reverse proxy should forward to
        http://<localAddress>:8080.
      '';
    };

    externalInterface = mkOption {
      type = types.str;
      default = config.${ns}.system.networking.wiredInterface;
      description = "Host interface that container traffic is NATed through";
    };
  };

  requirements = [ "services.caddy" ];

  asserts = [
    (!config.networking.nftables.enable)
    "The Fluxer container isolation rules require the iptables firewall"
    config.networking.firewall.enable
    "The Fluxer container isolation rules require the firewall to be enabled"
  ];

  users.users.fluxer = {
    inherit uid;
    group = "fluxer";
    isSystemUser = true;
  };
  users.groups.fluxer.gid = uid;

  containers.fluxer = {
    autoStart = true;
    ephemeral = true;
    privateNetwork = true;
    inherit (cfg) hostAddress localAddress;

    bindMounts."/var/lib/fluxer" = {
      hostPath = "/var/lib/fluxer";
      isReadOnly = false;
    };

    config = {
      system.stateVersion = config.system.stateVersion;

      networking = {
        useHostResolvConf = false;
        # The host's DNS server is unreachable from the container
        nameservers = [
          "9.9.9.9"
          "149.112.112.112"
        ];
        firewall = {
          allowedTCPPorts = [
            ports.http
            ports.voiceTcp
          ];
          allowedUDPPorts = [ ports.voiceUdp ];
        };
      };

      users.users.fluxer = {
        inherit uid;
        group = "fluxer";
        isSystemUser = true;
      };
      users.groups.fluxer.gid = uid;

      # Based on upstream's packaging/systemd/fluxerd.service
      systemd.services.fluxerd = {
        description = "Fluxer";
        wantedBy = [ "multi-user.target" ];
        after = [ "network-online.target" ];
        wants = [ "network-online.target" ];

        # Confinement adds its own directory to this which fluxerd would use
        environment.RUNTIME_DIRECTORY = "/run/fluxer";

        confinement = {
          enable = true;
          packages = [ postgresql ];
        };

        serviceConfig = {
          User = "fluxer";
          Group = "fluxer";
          WorkingDirectory = "/var/lib/fluxer";
          EnvironmentFile = envFile;
          BindReadOnlyPaths = [
            "/etc/resolv.conf"
            "/etc/hosts"
            "/etc/nsswitch.conf"
            "/etc/passwd"
            "/etc/group"
            "/etc/ssl/certs/ca-certificates.crt"
          ];

          Type = "notify";
          NotifyAccess = "main";
          ExecStart = "${lib.getExe fluxer-server} run";
          Restart = "on-failure";
          RestartSec = 5;
          TimeoutStartSec = "15min";
          TimeoutStopSec = 130;
          KillMode = "mixed";
          LimitNOFILE = 65536;

          StateDirectory = "fluxer";
          StateDirectoryMode = "0750";
          RuntimeDirectory = [ "fluxer" ];
          RuntimeDirectoryMode = "0750";

          CapabilityBoundingSet = "";
          NoNewPrivileges = true;
          ProtectSystem = "strict";
          ProtectHome = true;
          PrivateDevices = true;
          ProtectHostname = true;
          ProtectClock = true;
          ProtectKernelTunables = true;
          ProtectKernelModules = true;
          ProtectKernelLogs = true;
          ProtectControlGroups = true;
          ProtectProc = "invisible";
          RestrictAddressFamilies = [
            "AF_UNIX"
            "AF_INET"
            "AF_INET6"
            "AF_NETLINK"
          ];
          RestrictNamespaces = true;
          RestrictRealtime = true;
          LockPersonality = true;
          SystemCallArchitectures = "native";
          SystemCallFilter = [ "@system-service" ];
        };
      };
    };
  };

  # Allow for fluxerd's 130 second graceful shutdown
  systemd.services."container@fluxer".serviceConfig.TimeoutStopSec = 180;

  networking.nat = {
    enable = true;
    internalInterfaces = [ interface ];
    inherit (cfg) externalInterface;
    forwardPorts = [
      {
        sourcePort = ports.voiceTcp;
        destination = "${cfg.localAddress}:${toString ports.voiceTcp}";
        proto = "tcp";
      }
      {
        sourcePort = ports.voiceUdp;
        destination = "${cfg.localAddress}:${toString ports.voiceUdp}";
        proto = "udp";
      }
    ];
  };

  # Stop the container from initiating connections to the host or LAN. The
  # container is IPv4 only so all IPv6 forwarding from it is dropped.
  networking.firewall.extraCommands = ''
    ip46tables -w -I nixos-fw 1 -i ${interface} -m conntrack --ctstate NEW -j nixos-fw-refuse
  '';

  networking.nat.extraCommands = ''
    iptables -w -I nixos-filter-forward 1 -i ${interface} \
      -d 10.0.0.0/8,172.16.0.0/12,192.168.0.0/16,100.64.0.0/10,169.254.0.0/16 \
      -m conntrack ! --ctstate ESTABLISHED,RELATED -j DROP
    ip6tables -w -I nixos-filter-forward 1 -i ${interface} -j DROP
  '';

  ns.services.caddy.virtualHosts.fluxer = {
    public = true;
    # Fluxer clients produce 4xx responses during normal use and Fluxer does
    # its own rate limiting
    fail2ban = false;
    extraConfig = ''
      @admin {
        path /admin /admin/*
        not remote_ip ${concatStringsSep " " config.${ns}.services.caddy.trustedAddresses}
      }
      respond @admin "Access denied" 403 {
        close
      }

      reverse_proxy http://${cfg.localAddress}:${toString ports.http}
    '';
  };

  systemd.tmpfiles.rules = [ "d /var/lib/fluxer 0750 fluxer fluxer - -" ];

  ns.adminPackages = singleton fluxerctl;

  # LiveKit only discovers the public IP with STUN on startup so it has to be
  # restarted when the dynamic IP changes, otherwise voice clients get sent to
  # the old address
  systemd.services.fluxer-voice-ip-watch = {
    description = "Restart Fluxer's voice server when the public IP changes";
    after = [ "container@fluxer.service" ];
    path = [
      pkgs.dig
      pkgs.curl
      pkgs.jq
      fluxerctl
    ];
    serviceConfig = {
      Type = "oneshot";
      RuntimeDirectory = "fluxer-voice-ip-watch";
      RuntimeDirectoryPreserve = true;
    };
    script = ''
      ip=$(dig +short +time=5 +tries=2 A ${mikrotikDDNS} @1.1.1.1 | grep -E '^[0-9.]+$' | tail -n1 || true)
      if [ -z "$ip" ]; then
        echo "Failed to resolve ${mikrotikDDNS}"
        exit 0
      fi

      state=/run/fluxer-voice-ip-watch/ip
      if [ ! -f "$state" ]; then
        echo "$ip" > "$state"
        exit 0
      fi

      old=$(cat "$state")
      if [ "$ip" != "$old" ]; then
        # LiveKit logs the IP it advertises when it starts
        advertised=$(journalctl -M fluxer -u fluxerd -o cat --grep 'starting LiveKit server' \
          | tail -n1 | grep -oE 'nodeIP[^0-9]*[0-9.]+' | grep -oE '[0-9.]+$' || true)
        msg="Public IP changed from $old to $ip (LiveKit was advertising ''${advertised:-unknown}), restarting Fluxer's voice server"
        echo "$msg"
        fluxerctl ctl restart livekit
        echo "$ip" > "$state"

        webhook=/persist/fluxer-ip-change-webhook
        if [ -s "$webhook" ]; then
          curl -fsS --max-time 15 -H 'Content-Type: application/json' \
            -d "$(jq -n --arg content "$msg" '{content: $content}')" \
            "$(head -n1 "$webhook")" || echo "Failed to send the webhook notification"
        fi
      fi
    '';
  };

  systemd.timers.fluxer-voice-ip-watch = {
    wantedBy = [ "timers.target" ];
    timerConfig = {
      OnBootSec = "5min";
      OnUnitActiveSec = "5min";
    };
  };

  # Just the database, secrets and settings
  ns.backups.fluxer = {
    backend = "restic";
    paths = [ "/var/lib/fluxer/backups/restic" ];
    preBackupScript = ''
      [ -d /var/lib/fluxer/backups ] || install -d -o fluxer -g fluxer -m 0700 /var/lib/fluxer/backups
      rm -rf /var/lib/fluxer/backups/restic
      install -d -o fluxer -g fluxer -m 0700 /var/lib/fluxer/backups/restic
      ${lib.getExe fluxerctl} backup --skip uploads,search --dir /var/lib/fluxer/backups/restic
    '';
    restore = {
      preRestoreScript = "sudo systemctl -M fluxer stop fluxerd";
      postRestoreScript = ''
        sudo ${lib.getExe fluxerctl} restore /var/lib/fluxer/backups/restic/*.tar.zst
        sudo systemctl -M fluxer start fluxerd
      '';
      pathOwnership."/var/lib/fluxer/backups/restic" = {
        user = "fluxer";
        group = "fluxer";
      };
    };
  };

  systemd.services.restic-backups-fluxer.serviceConfig.ReadWritePaths = [ "/var/lib/fluxer" ];

  # TODO: Add a media backup. Ideally we do not use fluxerctl backup as that
  # makes a archive that does not take advantage of restic incremental saving

  ns.persistence.directories = singleton {
    directory = "/var/lib/fluxer";
    user = "fluxer";
    group = "fluxer";
    mode = "0750";
  };
}
