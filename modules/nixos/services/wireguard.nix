# Full tunnels use the wg-quick policy routing technique with a kill switch.
# `wg-<name>-exit.service` makes a full tunnel the exit and stops any other
# exit, so the last full tunnel brought up wins. Its rules block traffic
# whenever the tunnel's table is empty, and tunnels that start at boot add
# them before networking starts so nothing leaks. WireGuard's own packets carry
# a fwmark that skips the rules.
#
# `wg-split.service` and trusted wifi networks add a rule that looks up the
# main table directly.
#
# Tunnels with a `configFile` read their keys, addresses, DNS and peers from a
# wg-quick config at runtime so they stay encrypted.
#
# networkd doesn't apply MTU changes to existing links. Delete the link after
# changing it.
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
    mkIf
    all
    any
    getExe
    getExe'
    mapAttrsToList
    optional
    optionals
    optionalString
    hasAttr
    mapAttrs
    mapAttrs'
    attrNames
    attrValues
    concatMap
    concatMapStrings
    concatStringsSep
    escapeShellArgs
    filter
    filterAttrs
    head
    imap0
    length
    unique
    elem
    remove
    substring
    splitString
    match
    toList
    mkMerge
    mkEnableOption
    mkOption
    types
    nameValuePair
    ;
  inherit (config.${ns}.system) networking;
  inherit (config.${ns}.core) device;
  inherit (lib.${ns}) asserts;
  inherit (inputs.nix-resources.secrets)
    tomFqDomain
    mikrotikDDNS
    homeWgRouterPort
    friendsWgRouterPort
    wireguardHosts
    ;

  # Shared definitions of each VPN. Hosts that enable a tunnel with the same
  # name inherit these as defaults.
  sharedTunnels = {
    home = {
      routes = [ "192.168.0.0/16" ];
      dns.servers = [ "192.168.100.1" ];
      peers.router = {
        publicKey = "4kLZt3aTWUbqSZhz5Q64izTwA4qrDfnkso0z8gRfJ1Q=";
        presharedKeyFile = config.age.secrets.wg-home-router-psk.path;
        endpoint = "${mikrotikDDNS}:${toString homeWgRouterPort}";
        allowedIPs = [ "0.0.0.0/0" ];
      };
    };

    # Friends public keys:
    # NCASE-M1 PFt9p3zx8nAYjU9pbNVRGS4QIvU/Tb18DdVowbcLuFc=
    # HOMELAB 6dVabb2p5miQ5NR0SQJ9oxhgjLMsNnuGhbHJGvanYS4=
    friends = {
      dns = {
        servers = [ "10.0.0.7" ];
        domains = [
          "friends"
          tomFqDomain
        ];
      };
      peers.router = {
        publicKey = "PbFraM0QgSnR1h+mGwqeAl6e7zrwGuNBdAmxbnSxtms=";
        presharedKeyFile = config.age.secrets.wg-friends-router-psk.path;
        endpoint = "${mikrotikDDNS}:${toString friendsWgRouterPort}";
        allowedIPs = [ "10.0.0.0/24" ];
      };
    };
  };

  tunnels = filterAttrs (_: t: t.enable) cfg;
  staticTunnels = filterAttrs (_: t: t.configFile == null) tunnels;
  configFileTunnels = filterAttrs (_: t: t.configFile != null) tunnels;
  fullTunnels = filterAttrs (_: t: t.fullTunnel.enable) tunnels;
  fullTunnelNames = attrNames fullTunnels;
  anyFullTunnel = fullTunnels != { };
  fwMark = toString (head (attrValues fullTunnels)).fullTunnel.fwMark;
  trustedTunnelNames = attrNames (filterAttrs (_: t: t.fullTunnel.trustedSSIDs != [ ]) fullTunnels);

  ip = getExe' pkgs.iproute2 "ip";
  networkctl = getExe' pkgs.systemd "networkctl";
  systemctl = getExe' pkgs.systemd "systemctl";

  networkUnit = t: "40-${t.interfaceName}";
  wirelessUplink = "10-wireless";
  splitPriority = 30960;
  trustedPriority = 30980;

  isDefaultRoute =
    r:
    elem r [
      "0.0.0.0/0"
      "::/0"
    ];
  endpointHost = endpoint: head (splitString ":" endpoint);
  isIPv4 = s: match "[0-9.]+" s != null;

  ddnsHosts = unique (
    filter (h: !isIPv4 h) (
      concatMap (
        t: map (p: endpointHost p.endpoint) (filter (p: p.endpoint != null) (attrValues t.peers))
      ) (attrValues tunnels)
    )
  );

  uplinks = unique (concatMap (t: t.fullTunnel.uplinks) (attrValues fullTunnels));
  uplinkInterfaces = concatMap (
    u: toList config.systemd.network.networks.${u}.matchConfig.Name
  ) uplinks;

  # Rules are deleted by priority so they're only used by this module
  uplinkRules =
    imap0 (i: interface: {
      priority = 30900 + i;
      selector = "oif ${interface} lookup main";
    }) uplinkInterfaces
    ++ [
      {
        priority = 30950;
        selector = "lookup main suppress_prefixlength 0";
      }
    ];

  # The unreachable rule is added first so traffic is blocked while the lookup
  # rule is swapped to another exit
  mkExitScript =
    name: t: up:
    let
      lookup = "priority 32000 not fwmark ${fwMark} lookup ${toString t.fullTunnel.table}";
      unreachable = "priority 32001 not fwmark ${fwMark} unreachable";
    in
    pkgs.writeShellScript "wg-${name}-exit-${if up then "up" else "down"}" (
      concatMapStrings
        (family: ''
          ${
            if up then
              ''
                ${ip} ${family} rule | grep -q '^32001:' || ${ip} ${family} rule add ${unreachable}
                while ${ip} ${family} rule del priority 32000 2>/dev/null; do :; done
                ${ip} ${family} rule add ${lookup}
              ''
            else
              ''
                ${ip} ${family} rule del ${lookup} 2>/dev/null || true
                ${ip} ${family} rule | grep -q '^32000:' || ${ip} ${family} rule del ${unreachable} 2>/dev/null || true
              ''
          }
        '')
        [
          "-4"
          "-6"
        ]
      + ''
        if ${isNetworkdActive}; then ${networkctl} ${if up then "up" else "down"} ${t.interfaceName} || true; fi
      ''
    );

  mkRulesScript =
    name: rules: add:
    pkgs.writeShellScript name (
      concatMapStrings
        (
          family:
          concatMapStrings (rule: ''
            while ${ip} ${family} rule del priority ${toString rule.priority} 2>/dev/null; do :; done
            ${optionalString add "${ip} ${family} rule add priority ${toString rule.priority} ${rule.selector}"}
          '') rules
        )
        [
          "-4"
          "-6"
        ]
    );

  isNetworkdActive = "${systemctl} is-active --quiet systemd-networkd.service";

  mkConfigParser =
    name: t:
    pkgs.writeShellApplication {
      name = "wg-${name}-config";
      runtimeInputs = with pkgs; [
        gawk
        coreutils
        gnused
        systemd
      ];
      text = ''
        tmp=$(mktemp -d /run/wg-${name}-config.XXXXXX)
        trap 'rm -rf "$tmp"' EXIT
        touch "$tmp/netdev" "$tmp/network" "$tmp/hosts"

        awk -v netdev="$tmp/netdev" -v network="$tmp/network" -v hosts="$tmp/hosts" '
          function trim(s) { gsub(/^[ \t]+|[ \t\r]+$/, "", s); return s }
          /^[ \t]*([#;]|$)/ { next }
          /^[ \t]*\[Interface\]/ { section = "interface"; next }
          /^[ \t]*\[Peer\]/ { section = "peer"; print "[WireGuardPeer]" > netdev; next }
          {
            i = index($0, "=")
            if (i == 0) next
            key = trim(substr($0, 1, i - 1))
            value = trim(substr($0, i + 1))
            n = split(value, items, /[ \t]*,[ \t]*/)
            if (section == "interface") {
              if (key == "PrivateKey") printf "[WireGuard]\nPrivateKey=%s\n", value > netdev
              else if (key == "MTU") printf "[NetDev]\nMTUBytes=%s\n", value > netdev
              else if (key == "Address") for (j = 1; j <= n; j++) printf "[Network]\nAddress=%s\n", items[j] > network
              else if (key == "DNS") {
                for (j = 1; j <= n; j++) if (items[j] ~ /^[0-9a-fA-F:.]+$/) printf "[Network]\nDNS=%s\n", items[j] > network
              }
            } else if (section == "peer") {
              if (key == "PublicKey" || key == "PresharedKey" || key == "PersistentKeepalive") print key "=" value > netdev
              else if (key == "AllowedIPs") { gsub(/[ \t]/, "", value); print key "=" value > netdev }
              else if (key == "Endpoint") {
                print key "=" value > netdev
                host = value
                sub(/:[0-9]+$/, "", host)
                if (host !~ /^[0-9.]+$/ && host !~ /^\[/) print host > hosts
              }
            }
          }
        ' "${t.configFile}"

        for unit in netdev network; do
          dir=/run/systemd/network/${networkUnit t}.$unit.d
          install -d -m 0755 "$dir"
          install -m 0640 -g systemd-network "$tmp/$unit" "$dir/50-config.conf"
        done

        # Resolve hostname endpoints over the uplinks so they work while the
        # tunnel is dead
        uplinks=(${concatStringsSep " " t.fullTunnel.uplinks})
        for uplink in "''${uplinks[@]}"; do
          file=/run/systemd/network/$uplink.network.d/50-wg-${name}-endpoint.conf
          if [[ -s $tmp/hosts ]]; then
            install -d -m 0755 "$(dirname "$file")"
            { echo "[Network]"; sed 's/^/Domains=~/' "$tmp/hosts"; } > "$file"
          else
            rm -f "$file"
          fi
        done

        if systemctl is-active --quiet systemd-networkd.service; then
          networkctl reload
        fi
      '';
    };

  peerSubmodule =
    tunnel:
    types.submodule {
      options = {
        publicKey = mkOption {
          type = types.str;
        };

        presharedKeyFile = mkOption {
          type = with types; nullOr str;
          default = null;
        };

        endpoint = mkOption {
          type = with types; nullOr str;
          default = null;
          example = "vpn.example.com:51820";
        };

        allowedIPs = mkOption {
          type = with types; listOf str;
          default = [ ];
        };

        persistentKeepalive = mkOption {
          type = with types; nullOr ints.positive;
          # Endpoint refresh relies on regular handshakes to detect stale endpoints
          default = if tunnel.listenPort == null && tunnel.endpointRefresh.enable then 25 else null;
          defaultText = "25 if listenPort is null and endpoint refresh is enabled";
        };
      };
    };

  tunnelSubmodule = types.submodule (
    { name, config, ... }:
    let
      shared = sharedTunnels.${name} or { };
    in
    {
      options = {
        enable = mkEnableOption "the WireGuard tunnel";

        autoStart =
          mkEnableOption ''
            bringing the interface up at boot. Full tunnels become the exit at
            boot
          ''
          // {
            default = true;
          };

        interfaceName = mkOption {
          type = types.str;
          default = "wg-${name}";
        };

        configFile = mkOption {
          type = with types; nullOr str;
          default = null;
          description = ''
            Runtime path to a wg-quick config to read the private key,
            addresses, DNS servers, MTU and peers from. Other options for
            those are ignored.
          '';
        };

        address = mkOption {
          type = with types; listOf str;
          default = [ ];
          example = [ "10.0.0.2/24" ];
          description = "Addresses with prefix length for this host on the VPN";
        };

        listenPort = mkOption {
          type = with types; nullOr port;
          default = null;
          description = ''
            Port to listen on. Useful for static peers that other peers
            connect to directly. Opens the port in the firewall and disables
            persistent keepalive by default.
          '';
        };

        mtu = mkOption {
          type = with types; nullOr ints.positive;
          default = null;
        };

        peers = mkOption {
          type = types.attrsOf (peerSubmodule config);
          default = shared.peers or { };
        };

        routes = mkOption {
          type = with types; listOf str;
          default = shared.routes or [ ];
          description = ''
            Extra subnets routed through the tunnel in the main table. Peers'
            allowedIPs are routed automatically, into main unless it's a full
            tunnel.
          '';
        };

        dns = {
          enable = mkEnableOption "using the VPN's DNS servers on this link" // {
            default = true;
          };

          servers = mkOption {
            type = with types; listOf str;
            default = shared.dns.servers or [ ];
          };

          domains = mkOption {
            type = with types; listOf str;
            default = shared.dns.domains or [ ];
            description = ''
              Routing domains sent to the VPN's DNS servers. If empty, all DNS
              queries go through the VPN.
            '';
          };
        };

        fullTunnel = {
          enable = mkEnableOption ''
            routing all traffic through this tunnel with a kill switch while it
            is up
          '';

          table = mkOption {
            type = types.ints.positive;
            default = 51820;
          };

          fwMark = mkOption {
            type = types.ints.positive;
            default = 51820;
            description = "Firewall mark applied to the encrypted packets of all tunnels on this host";
          };

          uplinks = mkOption {
            type = with types; listOf str;
            default =
              optional (networking.wiredInterface != null) "10-wired"
              ++ optional networking.wireless.enable wirelessUplink;
            defaultText = "The host's wired and wireless networks";
            description = "Names of the systemd-networkd networks for the physical uplinks";
          };

          trustedSSIDs = mkOption {
            type = with types; listOf str;
            default = [ ];
            description = ''
              Wifi networks where traffic bypasses full tunnels. Matched by
              systemd-networkd so it relies on the wifi password to
              authenticate the network.
            '';
          };

          conflicts = mkOption {
            type = with types; listOf str;
            default = [ ];
            description = "Units that can't run while this tunnel is the exit";
          };
        };

        endpointRefresh = {
          enable = mkEnableOption "re-resolving peer endpoints when handshakes go stale" // {
            default = device.type != "laptop";
            defaultText = "true unless the device is a laptop";
          };

          interval = mkOption {
            type = types.str;
            default = "5min";
          };

          staleAfter = mkOption {
            type = types.ints.positive;
            default = 135;
            description = "Seconds since the latest handshake after which the endpoint is re-resolved";
          };
        };
      };
    }
  );
in
{
  enableOpt = false;

  opts = mkOption {
    default = { };
    type = types.attrsOf tunnelSubmodule;
    description = "WireGuard tunnels managed by systemd-networkd";
  };

  assertions = mkMerge (
    [
      (asserts [
        (all (
          interface:
          substring 0 3 interface != "wg-" || any (t: t.interfaceName == interface) (attrValues tunnels)
        ) (attrNames config.networking.firewall.interfaces))
        ''
          At least one of the interfaces starting with 'wg-' in
          `networking.firewall.interfaces` is not an enabled WireGuard tunnel
        ''
        (tunnels != { } -> networking.useNetworkd)
        "WireGuard tunnels require systemd-networkd"
        (length (filter (t: t.autoStart) (attrValues fullTunnels)) <= 1)
        "At most one WireGuard full tunnel can have `autoStart` set"
        (length trustedTunnelNames <= 1)
        "At most one WireGuard full tunnel can have trusted SSIDs"
        (
          let
            names = map (t: t.interfaceName) (attrValues tunnels);
          in
          length names == length (unique names)
        )
        "WireGuard interface names must be unique"
        (
          let
            ports = filter (p: p != null) (map (t: t.listenPort) (attrValues tunnels));
          in
          length ports == length (unique ports)
        )
        "WireGuard listen ports must be unique"
        (
          let
            tables = map (t: t.fullTunnel.table) (attrValues fullTunnels);
          in
          length tables == length (unique tables)
        )
        "WireGuard full tunnels must use different tables"
        (length (unique (map (t: t.fullTunnel.fwMark) (attrValues fullTunnels))) <= 1)
        "WireGuard full tunnels must share the same fwMark"
      ])
    ]
    ++ mapAttrsToList (
      name: t:
      asserts (
        [
          (t.dns.enable && t.configFile == null -> t.dns.servers != [ ])
          "WireGuard tunnel '${name}' uses VPN DNS but has no DNS servers"
          (t.dns.enable && t.dns.domains == [ ] && ddnsHosts != [ ] -> anyFullTunnel)
          ''
            WireGuard tunnel '${name}' sends all DNS through the tunnel, which
            requires a full tunnel on the host so DDNS endpoints resolve over
            its uplinks
          ''
          (t.configFile == null -> t.address != [ ])
          "WireGuard tunnel '${name}' needs an address"
        ]
        ++ optionals t.fullTunnel.enable [
          (t.fullTunnel.uplinks != [ ])
          "WireGuard full tunnel '${name}' requires at least one uplink"
          (all (u: hasAttr u config.systemd.network.networks) t.fullTunnel.uplinks)
          "WireGuard full tunnel '${name}' has an uplink that is not a systemd-networkd network"
          (t.configFile == null -> any (p: any isDefaultRoute p.allowedIPs) (attrValues t.peers))
          "WireGuard full tunnel '${name}' needs a peer with a default route in its allowedIPs"
          (t.dns.enable -> t.dns.domains == [ ])
          "WireGuard full tunnel '${name}' must send all DNS through the tunnel"
          (t.fullTunnel.trustedSSIDs != [ ] -> elem wirelessUplink t.fullTunnel.uplinks)
          "WireGuard full tunnel '${name}' has trusted SSIDs but the wireless network is not an uplink"
        ]
      )
    ) tunnels
  );

  systemd.network = mkIf (tunnels != { }) {
    # The kill switch rules aren't created by networkd
    config.networkConfig.ManageForeignRoutingPolicyRules = mkIf anyFullTunnel false;

    # Keys and peers are added by drop-ins generated from the config file
    netdevs = mapAttrs' (
      _: t:
      nameValuePair (networkUnit t) {
        netdevConfig = {
          Name = t.interfaceName;
          Kind = "wireguard";
        };
        wireguardConfig = {
          RouteTable = if t.fullTunnel.enable then toString t.fullTunnel.table else "main";
        }
        // lib.optionalAttrs anyFullTunnel {
          FirewallMark = (head (attrValues fullTunnels)).fullTunnel.fwMark;
        };
      }
    ) configFileTunnels;

    networks = mkMerge (
      mapAttrsToList (_: t: {
        ${networkUnit t} = {
          routes = map (r: { Destination = r; }) t.routes;

          linkConfig = {
            RequiredForOnline = "no";
            ActivationPolicy = if t.autoStart then "up" else "manual";
          };

          networkConfig = {
            LinkLocalAddressing = "no";
            IPv6AcceptRA = false;
          }
          // lib.optionalAttrs t.dns.enable {
            DNS = t.dns.servers;
            Domains = if t.dns.domains == [ ] then [ "~." ] else map (d: "~${d}") t.dns.domains;
            DNSDefaultRoute = t.dns.domains == [ ];
          };
        }
        // lib.optionalAttrs (t.configFile != null) { matchConfig.Name = t.interfaceName; };
      }) tunnels
      # Replies to DDNS lookups over the uplinks fail strict reverse path
      # filtering because the kill switch routes their source elsewhere
      ++ map (u: {
        ${u}.networkConfig = {
          # Set explicitly because routing domains disable the automatic
          # default. Full tunnels' ~. takes priority while they're up.
          DNSDefaultRoute = true;
          IPv4ReversePathFilter = "loose";
        }
        // lib.optionalAttrs (ddnsHosts != [ ]) { Domains = map (h: "~${h}") ddnsHosts; };
      }) uplinks
      ++ optional (trustedTunnelNames != [ ]) {
        "09-wireless-trusted" =
          let
            wireless = config.systemd.network.networks.${wirelessUplink};
          in
          {
            inherit (wireless)
              linkConfig
              networkConfig
              dhcpV4Config
              dhcpV6Config
              ;
            matchConfig = wireless.matchConfig // {
              SSID = map (ssid: ''"${ssid}"'') tunnels.${head trustedTunnelNames}.fullTunnel.trustedSSIDs;
            };
            routingPolicyRules = [
              {
                Table = "main";
                Priority = trustedPriority;
                Family = "both";
              }
            ];
          };
      }
    );
  };

  networking = mkMerge (
    [
      (mkIf (staticTunnels != { }) {
        wireguard = {
          enable = true;
          useNetworkd = true;
          interfaces = mapAttrs' (
            name: t:
            nameValuePair t.interfaceName {
              ips = t.address;
              privateKeyFile = config.age.secrets."wg-${name}-key".path;
              inherit (t) listenPort mtu;
              fwMark = if anyFullTunnel then fwMark else null;
              table = if t.fullTunnel.enable then toString t.fullTunnel.table else "main";
              peers = mapAttrsToList (peerName: p: {
                name = peerName;
                inherit (p)
                  publicKey
                  presharedKeyFile
                  endpoint
                  allowedIPs
                  persistentKeepalive
                  ;
              }) t.peers;
            }
          ) staticTunnels;
        };
      })
      { firewall.checkReversePath = mkIf anyFullTunnel "loose"; }
    ]
    ++ mapAttrsToList (name: t: {
      hosts = mkIf (!t.dns.enable && hasAttr name wireguardHosts) (
        mapAttrs (_: v: [ "${v}.${name}" ]) wireguardHosts.${name}
      );

      firewall.allowedUDPPorts = optional (t.listenPort != null) t.listenPort;
    }) tunnels
  );

  systemd.services = mkMerge (
    [
      (mkIf anyFullTunnel {
        wg-uplink-rules = {
          description = "Policy rules letting uplink traffic bypass WireGuard full tunnels";
          unitConfig.DefaultDependencies = false;
          before = [ "network-pre.target" ];
          wants = [ "network-pre.target" ];
          wantedBy = [ "sysinit.target" ];
          reloadIfChanged = true;
          serviceConfig = {
            Type = "oneshot";
            RemainAfterExit = true;
            ExecStart = mkRulesScript "wg-uplink-rules-start" uplinkRules true;
            ExecReload = mkRulesScript "wg-uplink-rules-start" uplinkRules true;
            ExecStop = mkRulesScript "wg-uplink-rules-stop" uplinkRules false;
          };
        };

        wg-split =
          let
            rules = [
              {
                priority = splitPriority;
                selector = "lookup main";
              }
            ];
          in
          {
            description = "Bypass the WireGuard full tunnel";
            serviceConfig = {
              Type = "oneshot";
              RemainAfterExit = true;
              ExecStart = mkRulesScript "wg-split-start" rules true;
              ExecStop = mkRulesScript "wg-split-stop" rules false;
            };
          };
      })
    ]
    ++ mapAttrsToList (
      name: t:
      mkMerge [
        (mkIf t.fullTunnel.enable {
          "wg-${name}-exit" = {
            description = "Route all traffic through WireGuard ${t.interfaceName}";
            unitConfig.DefaultDependencies = false;
            # Rules must exist before networking starts at boot
            before = [ "network-pre.target" ];
            wants = [ "network-pre.target" ];
            wantedBy = mkIf t.autoStart [ "sysinit.target" ];
            inherit (t.fullTunnel) conflicts;
            reloadIfChanged = true;
            serviceConfig = {
              Type = "oneshot";
              RemainAfterExit = true;
              ExecStart = mkExitScript name t true;
              ExecReload = mkExitScript name t true;
              # Stopping the previous exit only removes its own lookup rule
              ExecStartPost = map (n: "${systemctl} stop --no-block wg-${n}-exit.service") (
                remove name fullTunnelNames
              );
              # Also cleans up after a failed start
              ExecStopPost = mkExitScript name t false;
            };
          };
        })

        (mkIf (t.configFile != null) {
          "wg-${name}-config" = {
            description = "Generate WireGuard ${t.interfaceName} config from ${t.configFile}";
            unitConfig.DefaultDependencies = false;
            before = [ "systemd-networkd.service" ];
            wantedBy = [ "systemd-networkd.service" ];
            serviceConfig = {
              Type = "oneshot";
              RemainAfterExit = true;
              ExecStart = getExe (mkConfigParser name t);
            };
          };
        })

        (mkIf (t.endpointRefresh.enable && any (p: p.endpoint != null) (attrValues t.peers)) {
          "wg-${name}-endpoint-refresh" = {
            description = "Re-resolve stale WireGuard ${t.interfaceName} endpoints";
            after = [ "systemd-networkd.service" ];
            serviceConfig = {
              Type = "oneshot";
              LogLevelMax = "notice";
              SyslogLevel = "notice";
              ExecStart =
                let
                  checkPeer = pkgs.writeShellApplication {
                    name = "wg-check-peer";
                    runtimeInputs = [ pkgs.wireguard-tools ];
                    text = ''
                      # Simplified version of wireguard-tools' reresolve-dns.sh script
                      # SPDX-License-Identifier: GPL-2.0
                      #
                      # Copyright (C) 2015-2020 Jason A. Donenfeld <Jason@zx2c4.com>. All Rights Reserved.
                      INTERFACE="$1"
                      PUBLIC_KEY="$2"
                      ENDPOINT="$3"
                      STALE_AFTER="$4"

                      HANDSHAKES=$(wg show "$INTERFACE" latest-handshakes 2>/dev/null) || exit 0
                      [[ $HANDSHAKES =~ ''${PUBLIC_KEY//+/\\+}\	([0-9]+) ]] || exit 0
                      (( (EPOCHSECONDS - BASH_REMATCH[1]) > STALE_AFTER )) || exit 0
                      wg set "$INTERFACE" peer "$PUBLIC_KEY" endpoint "$ENDPOINT"
                      echo "interface=$INTERFACE peer=$PUBLIC_KEY: stale handshake, re-applied endpoint $ENDPOINT"
                    '';
                  };
                in
                map (
                  p:
                  ''-${getExe checkPeer} "${t.interfaceName}" "${p.publicKey}" "${p.endpoint}" ${toString t.endpointRefresh.staleAfter}''
                ) (filter (p: p.endpoint != null) (attrValues t.peers));
            };
          };
        })
      ]
    ) tunnels
  );

  systemd.timers = mkMerge (
    mapAttrsToList (
      name: t:
      mkIf (t.endpointRefresh.enable && any (p: p.endpoint != null) (attrValues t.peers)) {
        "wg-${name}-endpoint-refresh" = {
          wantedBy = [ "timers.target" ];
          timerConfig = {
            OnBootSec = t.endpointRefresh.interval;
            OnUnitActiveSec = t.endpointRefresh.interval;
          };
        };
      }
    ) tunnels
  );

  ns.userPackages = optional anyFullTunnel (
    pkgs.writeShellApplication {
      name = "wg-captive-portal";
      runtimeInputs = [ pkgs.xdg-utils ];
      text = ''
        names=(${escapeShellArgs fullTunnelNames})
        active=()
        for name in "''${names[@]}"; do
          if ${systemctl} is-active --quiet "wg-$name-exit.service"; then
            active+=("$name")
          fi
        done

        restore() {
          echo "Restoring WireGuard"
          for name in "''${active[@]}"; do
            sudo ${systemctl} start "wg-$name-exit.service"
          done
        }

        for name in "''${active[@]}"; do
          sudo ${systemctl} stop "wg-$name-exit.service"
        done
        trap restore EXIT

        echo "Opening http://captive.apple.com to trigger the captive portal redirect..."
        xdg-open http://captive.apple.com >/dev/null 2>&1 || true
        read -rp "Press enter once logged in to the captive portal "
      '';
    }
  );

  programs.zsh.shellAliases = mkMerge (
    [
      (mkIf anyFullTunnel {
        wg-split = "sudo systemctl start wg-split";
        wg-full = "sudo systemctl stop wg-split";
        wg-mode =
          "if ${systemctl} is-active --quiet wg-split; then echo split; "
          + "elif ${ip} rule | grep -q '^${toString trustedPriority}:'; then echo 'split (trusted network)'; "
          + concatMapStrings (
            n: "elif ${systemctl} is-active --quiet wg-${n}-exit; then echo 'full (${n})'; "
          ) fullTunnelNames
          + "else echo off; fi";
      })
    ]
    ++ mapAttrsToList (
      name: t:
      if t.fullTunnel.enable then
        {
          "wg-${name}-up" = "sudo systemctl start wg-${name}-exit";
          "wg-${name}-down" = "sudo systemctl stop wg-${name}-exit";
        }
      else
        {
          "wg-${name}-up" = "sudo ${networkctl} up ${t.interfaceName}";
          "wg-${name}-down" = "sudo ${networkctl} down ${t.interfaceName}";
        }
    ) tunnels
  );
}
