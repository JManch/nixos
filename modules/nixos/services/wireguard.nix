# Full tunnel uses the wg-quick policy routing technique with a kill switch.
# A oneshot adds the rules before networking starts so nothing leaks at boot,
# and an unreachable rule blocks traffic whenever the tunnel's table is empty.
# WireGuard's own packets carry a fwmark that skips the rules.
#
# Split mode and trusted wifi networks add a higher priority rule that looks up
# the main table directly. DDNS endpoint lookups are routed to the uplinks so
# endpoints still resolve while the tunnel is dead.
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
    filter
    filterAttrs
    head
    imap0
    length
    unique
    elem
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
  fullTunnelNames = attrNames (filterAttrs (_: t: t.fullTunnel.enable) tunnels);
  fullTunnelName = if fullTunnelNames == [ ] then null else head fullTunnelNames;
  fullTunnelCfg = tunnels.${fullTunnelName};

  ip = getExe' pkgs.iproute2 "ip";
  networkctl = getExe' pkgs.systemd "networkctl";
  resolvectl = getExe' pkgs.systemd "resolvectl";
  systemctl = getExe' pkgs.systemd "systemctl";

  networkUnit = t: "40-${t.interfaceName}";
  wirelessUplink = "10-wireless";
  trustedPriority = 30998;
  splitPriority = 30999;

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

  uplinkInterfaces =
    t: concatMap (u: toList config.systemd.network.networks.${u}.matchConfig.Name) t.fullTunnel.uplinks;

  # Rules are deleted by priority so they're only used by this module
  killSwitchRules =
    t:
    let
      ft = t.fullTunnel;
    in
    imap0 (i: interface: {
      priority = 31000 + i;
      selector = "oif ${interface} lookup main";
    }) (uplinkInterfaces t)
    ++ [
      {
        priority = 32000;
        selector = "lookup main suppress_prefixlength 0";
      }
      {
        priority = 32001;
        selector = "not fwmark ${toString ft.fwMark} lookup ${toString ft.table}";
      }
      {
        priority = 32002;
        selector = "not fwmark ${toString ft.fwMark} unreachable";
      }
    ];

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

        autoStart = mkEnableOption "bringing the interface up at boot" // {
          default = true;
        };

        interfaceName = mkOption {
          type = types.str;
          default = "wg-${name}";
        };

        address = mkOption {
          type = with types; listOf str;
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
            routing all traffic through this tunnel with a kill switch. Split
            mode is toggled at runtime with `wg-${name}-split.service`
          '';

          defaultActive = mkEnableOption "full tunnel mode at boot" // {
            default = true;
          };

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
              Wifi networks where traffic bypasses the full tunnel. Matched by
              systemd-networkd so it relies on the wifi password to
              authenticate the network.
            '';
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
        (length fullTunnelNames <= 1)
        "At most one WireGuard tunnel can have `fullTunnel.enable` set"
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
      ])
    ]
    ++ mapAttrsToList (
      name: t:
      asserts (
        [
          (t.dns.enable -> t.dns.servers != [ ])
          "WireGuard tunnel '${name}' uses VPN DNS but has no DNS servers"
          (t.dns.enable && t.dns.domains == [ ] && ddnsHosts != [ ] -> fullTunnelName != null)
          ''
            WireGuard tunnel '${name}' sends all DNS through the tunnel, which
            requires a full tunnel on the host so DDNS endpoints resolve over
            its uplinks
          ''
        ]
        ++ optionals t.fullTunnel.enable [
          (t.fullTunnel.uplinks != [ ])
          "WireGuard full tunnel '${name}' requires at least one uplink"
          (all (u: hasAttr u config.systemd.network.networks) t.fullTunnel.uplinks)
          "WireGuard full tunnel '${name}' has an uplink that is not a systemd-networkd network"
          (any (p: any isDefaultRoute p.allowedIPs) (attrValues t.peers))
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
    config.networkConfig.ManageForeignRoutingPolicyRules = mkIf (fullTunnelName != null) false;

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
        };
      }) tunnels
      ++ optionals (fullTunnelName != null) (
        let
          ft = fullTunnelCfg.fullTunnel;
        in
        # Replies to DDNS lookups over the uplinks fail strict reverse path
        # filtering because the kill switch routes their source elsewhere
        map (u: {
          ${u}.networkConfig = {
            DNSDefaultRoute = false;
            IPv4ReversePathFilter = "loose";
          }
          // lib.optionalAttrs (ddnsHosts != [ ]) { Domains = map (h: "~${h}") ddnsHosts; };
        }) ft.uplinks
        ++ optional (ft.trustedSSIDs != [ ]) {
          "09-wireless-trusted" =
            let
              wireless = config.systemd.network.networks.${wirelessUplink};
            in
            {
              inherit (wireless) linkConfig dhcpV4Config dhcpV6Config;
              matchConfig = wireless.matchConfig // {
                SSID = map (ssid: ''"${ssid}"'') ft.trustedSSIDs;
              };
              networkConfig = wireless.networkConfig // {
                DNSDefaultRoute = true;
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
      )
    );
  };

  networking = mkMerge (
    [
      (mkIf (tunnels != { }) {
        wireguard = {
          enable = true;
          useNetworkd = true;
          interfaces = mapAttrs' (
            name: t:
            nameValuePair t.interfaceName {
              ips = t.address;
              privateKeyFile = config.age.secrets."wg-${name}-key".path;
              inherit (t) listenPort mtu;
              fwMark = if fullTunnelName != null then toString fullTunnelCfg.fullTunnel.fwMark else null;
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
          ) tunnels;
        };
      })
    ]
    ++ mapAttrsToList (name: t: {
      hosts = mkIf (!t.dns.enable && hasAttr name wireguardHosts) (
        mapAttrs (_: v: [ "${v}.${name}" ]) wireguardHosts.${name}
      );

      firewall.allowedUDPPorts = optional (t.listenPort != null) t.listenPort;
      firewall.checkReversePath = mkIf t.fullTunnel.enable "loose";
    }) tunnels
  );

  systemd.services = mkMerge (
    mapAttrsToList (
      name: t:
      mkMerge [
        (mkIf t.fullTunnel.enable (
          let
            killSwitch = killSwitchRules t;
            split = [
              {
                priority = splitPriority;
                selector = "lookup main";
              }
            ];
          in
          {
            "wg-${name}-kill-switch" = {
              description = "Kill switch for WireGuard full tunnel ${t.interfaceName}";
              unitConfig.DefaultDependencies = false;
              before = [ "network-pre.target" ];
              wants = [ "network-pre.target" ];
              wantedBy = [ "sysinit.target" ];
              reloadIfChanged = true;
              serviceConfig = {
                Type = "oneshot";
                RemainAfterExit = true;
                ExecStart = mkRulesScript "wg-${name}-kill-switch-start" killSwitch true;
                ExecReload = mkRulesScript "wg-${name}-kill-switch-start" killSwitch true;
                ExecStop = mkRulesScript "wg-${name}-kill-switch-stop" killSwitch false;
              };
            };

            "wg-${name}-split" = {
              description = "Split tunnel routing for WireGuard ${t.interfaceName}";
              wantedBy = mkIf (!t.fullTunnel.defaultActive) [ "multi-user.target" ];
              serviceConfig = {
                Type = "oneshot";
                RemainAfterExit = true;
                ExecStart = mkRulesScript "wg-${name}-split-start" split true;
                ExecStop = mkRulesScript "wg-${name}-split-stop" split false;
              };
            };
          }
        ))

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

  ns.userPackages = optional (fullTunnelName != null) (
    let
      # Tunnels that take all DNS block the captive portal's DNS
      tunnelInterfaces = concatStringsSep " " (
        map (t: t.interfaceName) (filter (t: t.dns.enable && t.dns.domains == [ ]) (attrValues tunnels))
      );
      uplinks = uplinkInterfaces fullTunnelCfg;
    in
    pkgs.writeShellApplication {
      name = "wg-captive-portal";
      runtimeInputs = [ pkgs.xdg-utils ];
      text = ''
        was_split=false
        if ${systemctl} is-active --quiet wg-${fullTunnelName}-split; then
          was_split=true
        fi

        restore() {
          echo "Restoring WireGuard"
          ${concatMapStrings (u: ''
            sudo ${resolvectl} default-route ${u} no 2>/dev/null || true
          '') uplinks}
          sudo ${networkctl} up ${tunnelInterfaces}
          if [[ $was_split == false ]]; then
            sudo ${systemctl} stop wg-${fullTunnelName}-split
          fi
        }

        sudo ${systemctl} start wg-${fullTunnelName}-split
        sudo ${networkctl} down ${tunnelInterfaces}
        ${concatMapStrings (u: ''
          sudo ${resolvectl} default-route ${u} yes 2>/dev/null || true
        '') uplinks}
        trap restore EXIT

        echo "Opening http://captive.apple.com to trigger the captive portal redirect..."
        xdg-open http://captive.apple.com >/dev/null 2>&1 || true
        read -rp "Press enter once logged in to the captive portal "
      '';
    }
  );

  programs.zsh.shellAliases = mkMerge (
    mapAttrsToList (
      name: t:
      {
        "wg-${name}-up" = "sudo ${networkctl} up ${t.interfaceName}";
        "wg-${name}-down" = "sudo ${networkctl} down ${t.interfaceName}";
      }
      // lib.optionalAttrs t.fullTunnel.enable {
        "wg-${name}-full" = "sudo systemctl stop wg-${name}-split";
        "wg-${name}-split" = "sudo systemctl start wg-${name}-split";
        "wg-${name}-mode" =
          "${ip} rule | grep -q '^${toString trustedPriority}:' && echo 'split (trusted network)' "
          + "|| { ${ip} rule | grep -q '^${toString splitPriority}:' && echo split || echo full; }";
      }
    ) tunnels
  );
}
