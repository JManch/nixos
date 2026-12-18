{
  lib,
  pkgs,
  config,
  inputs,
  ...
}:
let
  inherit (lib)
    ns
    head
    splitString
    getExe
    getExe'
    concatMapStrings
    mapAttrsToList
    flatten
    ;
  inherit (config.${ns}.services) dns-stack;
  inherit (config.${ns}.services.wireguard.friends) interfaceName address;
  inherit (inputs.nix-resources.secrets) fqDomain tomFqDomain wireguardHosts;
  port = 13233;
  iptables = getExe' pkgs.iptables "iptables";
  dnsmasq = getExe pkgs.dnsmasq;

  records = {
    ${fqDomain} = "10.0.0.7";
    ${tomFqDomain} = "10.0.0.9";
  };

  settings = dns-stack.dnsmasqConfig // {
    listen-address = map (a: head (splitString "/" a)) address;
    inherit port;

    address = flatten (
      mapAttrsToList (domain: address: [
        "/${domain}/${address}"
        "/${domain}/" # respond with NXDOMAIN for ipv6
      ]) records
    );

    host-record = mapAttrsToList (
      address: hostname: "${hostname}.friends,${address}"
    ) wireguardHosts.friends;
  };

  configFile = dns-stack.generateDnsmasqConfig "dnsmasq-${interfaceName}.conf" settings;
in
{
  systemd.services."dnsmasq-${interfaceName}" = {
    description = "${interfaceName} dnsmasq";
    after = [ "network.target" ];
    wantedBy = [ "multi-user.target" ];

    serviceConfig = config.systemd.services.dnsmasq.serviceConfig // {
      ExecStartPre = "${dnsmasq} -C ${configFile} --test";
      ExecStart = "${dnsmasq} -k --user=dnsmasq -C ${configFile}";
      SocketBindAllow = port;

      CapabilityBoundingSet = [
        "CAP_CHOWN"
        "CAP_SETUID"
        "CAP_SETGID"
      ];

      AmbientCapabilities = [
        "CAP_CHOWN"
        "CAP_SETUID"
        "CAP_SETGID"
      ];
    };
  };

  networking.firewall = {
    interfaces.${interfaceName} = {
      allowedTCPPorts = [ port ];
      allowedUDPPorts = [ port ];
    };

    # Port 53 is already taken by the DNS stack
    extraCommands =
      concatMapStrings
        (proto: ''
          ${iptables} -t nat -C PREROUTING -i ${interfaceName} -p ${proto} --dport 53 -j REDIRECT --to-port ${toString port} 2>/dev/null \
            || ${iptables} -t nat -A PREROUTING -i ${interfaceName} -p ${proto} --dport 53 -j REDIRECT --to-port ${toString port}
        '')
        [
          "udp"
          "tcp"
        ];

    extraStopCommands =
      concatMapStrings
        (proto: ''
          ${iptables} -t nat -D PREROUTING -i ${interfaceName} -p ${proto} --dport 53 -j REDIRECT --to-port ${toString port} 2>/dev/null || true
        '')
        [
          "udp"
          "tcp"
        ];
  };
}
