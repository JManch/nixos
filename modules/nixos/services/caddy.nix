{
  lib,
  cfg,
  pkgs,
  config,
  inputs,
  hostname,
}:
let
  inherit (lib)
    ns
    all
    any
    elem
    attrNames
    attrValues
    filterAttrs
    escapeRegex
    concatMapStringsSep
    optional
    mapAttrs
    mapAttrs'
    mkVMOverride
    toUpper
    concatStringsSep
    optionalString
    concatMapStrings
    nameValuePair
    genAttrs
    singleton
    mkOption
    types
    optionals
    mkEnableOption
    ;
  inherit (lib.${ns}) hardeningBaseline;
  inherit (inputs.nix-resources.secrets) fqDomain;
  inherit (config.age.secrets) caddyPorkbunVars;

  publicEnabled = cfg.publicPort != null && any (v: v.public) (attrValues cfg.virtualHosts);

  generateCerts =
    let
      certDomains = [ "home-wan" ];

      genDomain =
        domain: # bash
        ''
          openssl genrsa -out "$temp/${domain}.key" 4096
          openssl req -new -sha256 -key "$temp/${domain}.key" -out "$temp/${domain}.csr" \
            -subj "/C=GB/O=${toUpper hostname}/CN=${domain}.${fqDomain}"
          openssl x509 -req -in "$temp/${domain}.csr" -CA "$temp/rootCA.crt" -CAkey "$temp/rootCA.key" -CAcreateserial -out "$temp/${domain}.crt" -days 365 -sha256
          cat "$temp/${domain}.crt" "$temp/${domain}.key" > "$temp/${domain}.pem"
          openssl pkcs12 -export -out "$dir/${domain}.p12" -inkey "$temp/${domain}.key" -in "$temp/${domain}.pem" 
          mv "$temp/${domain}.crt" "$dir"
        '';
    in
    pkgs.writeShellApplication {
      name = "generate-caddy-certs";
      runtimeInputs = [ pkgs.openssl ];
      text = ''
        umask 077
        dir="generated-certs"
        if [ ! -d "$dir" ]; then
            mkdir "$dir"
        else
            echo "Output directory '$dir' already exists"
            exit 1
        fi

        temp=$(mktemp -d)
        cleanup() {
          rm -rf "$temp"
        }
        trap cleanup EXIT

        # Generate new root certificate authority
        openssl genrsa -out "$temp/rootCA.key" 4096
        openssl req -x509 -new -nodes -key "$temp/rootCA.key" -sha256 -days 365 -out "$temp/rootCA.crt" \
          -subj "/C=GB/O=${toUpper hostname}/CN=Joshua's Root Certificate"

        # Generate leaf certificate for each domain
        ${concatMapStrings (d: genDomain d) certDomains}

        mv "$temp/rootCA.crt" "$dir"
        echo "Update the encrypted certificates in agenix with the new *.crt files in $dir"
        echo "Import the *.p12 files into browsers and devices you want to grant access to"
        echo "Unfortunately custom certs do not work on firefox mobile https://bugzilla.mozilla.org/show_bug.cgi?id=1813930, have to use chrome for that now"
        echo "Remember to backup the *.p12 files somewhere safe"
      '';
    };
in
{
  opts = {
    interfaces = mkOption {
      type = with types; listOf str;
      default = [ ];
      description = ''
        List of additional interfaces for Caddy to be exposed on.
      '';
    };

    publicPort = mkOption {
      type = with types; nullOr port;
      default = null;
      example = 8443;
      description = ''
        Port of the public listener that serves virtual hosts with `public`
        enabled. WAN traffic should be port forwarded to this port so that
        private virtual hosts are unreachable from the internet. Null disables
        the public listener.
      '';
    };

    trustedAddresses = mkOption {
      type = with types; listOf str;
      default = [ ];
      example = [
        "192.168.89.2/32"
        "192.168.88.0/24"
      ];
      description = ''
        List of address ranges representing the trusted local network. Use in
        combination with allowedAddresses to restrict access to virtual hosts.
      '';
    };

    extraFail2banTrustedAddresses = mkOption {
      type = with types; listOf str;
      default = [ ];
      description = ''
        Caddy fail2ban filter addresses to trust in addition to trusted
        addresses. Does not affect virtual host access.
      '';
    };

    virtualHosts = mkOption {
      type = types.attrsOf (
        types.submodule (
          { config, ... }:
          {
            options = {
              public = mkEnableOption ''
                serving this virtual host on the public listener without
                remote IP filtering
              '';

              forceHttp = mkEnableOption ''
                forcing the virtual host to use HTTP instead of HTTPS
              '';

              fail2ban =
                mkEnableOption ''
                  the fail2ban jail for this virtual host. Disable for apps that
                  return frequent 4xx responses during normal use.
                ''
                // {
                  default = true;
                };

              allowTrustedAddresses =
                mkEnableOption ''
                  access to this virtual host from all trusted address as
                  configured with `caddy.trustedAddresses`
                ''
                // {
                  default = !config.public;
                };

              extraAllowedAddresses = mkOption {
                type = with types; listOf str;
                default = [ ];
                description = ''
                  Extra addresses in addition to the trusted address (assuming
                  `allowTrustedAddresses` is enabled) to give access to this
                  virtual host.
                '';
              };

              allowedAddresses = mkOption {
                type = with types; listOf str;
                readOnly = true;
                default =
                  (optionals config.allowTrustedAddresses cfg.trustedAddresses) ++ config.extraAllowedAddresses;
              };

              extraConfig = mkOption {
                type = types.lines;
                default = null;
                description = ''
                  Extra config to append to the virtual host, like the upstream
                  option
                '';
              };
            };
          }
        )
      );
      default = { };
      description = ''
        Wrapper for Caddy virtual host config that configures DNS ACME and
        remote IP address blocking.
      '';
    };
  };

  asserts = [
    (cfg.trustedAddresses != [ ])
    "Caddy requires trusted addresses to be set"
    (all (v: v.allowedAddresses != [ ]) (attrValues (filterAttrs (_: v: !v.public) cfg.virtualHosts)))
    ''
      Caddy virtual host has no allowed addresses. This is probably bad as it
      may allow access from all addresses.
    ''
    (all (v: v.public -> cfg.publicPort != null) (attrValues cfg.virtualHosts))
    "Caddy public virtual hosts require `publicPort` to be set"
    (all (v: !(v.public && v.forceHttp)) (attrValues cfg.virtualHosts))
    "Caddy public virtual hosts cannot use `forceHttp`"
    (all (v: v.public -> !v.allowTrustedAddresses) (attrValues cfg.virtualHosts))
    "Caddy public virtual hosts cannot enable `allowTrustedAddresses`"
    (all (v: v.public -> v.extraAllowedAddresses == [ ]) (attrValues cfg.virtualHosts))
    "Caddy public virtual hosts cannot set `extraAllowedAddresses`"
    (
      cfg.publicPort != null
      -> !(elem cfg.publicPort [
        80
        443
      ])
    )
    "Caddy `publicPort` must differ from the private listener ports 80 and 443"
  ];

  ns.adminPackages = [ generateCerts ];

  services.caddy = {
    enable = true;
    enableReload = false;

    package = pkgs.caddy.withPlugins {
      plugins = [ "github.com/caddy-dns/porkbun@v0.3.1" ];
      hash = "sha256-YwOZ6e/k4kHk1b88MOejEr0Oa610ogeGPZc0QJxfek8=";
    };

    globalConfig = ''
      admin off
    ''
    # WAN clients connect via a port forward so an Alt-Svc advertising h3 on
    # the internal public port would point them at an unreachable UDP port
    + optionalString publicEnabled ''
      servers :${toString cfg.publicPort} {
        protocols h1 h2
      }
    '';

    virtualHosts = mapAttrs' (
      subdomain: cfg':
      nameValuePair "${optionalString cfg'.forceHttp "http://"}${subdomain}.${fqDomain}" {
        serverAliases = optional cfg'.public "${subdomain}.${fqDomain}:${toString cfg.publicPort}";

        # Instead of using the global acme_dns option we have to configure
        # ACME DNS on every host. This is because it's not possible to use a
        # custom resolver in the global option. We need a custom resolver
        # because our local DNS server redirects requests to our domain which
        # breaks the DNS challenge somehow.
        # I think this describes the issue I was facing:
        # https://github.com/go-acme/lego/issues/1754#issuecomment-1441038533
        extraConfig = ''
          tls {
            dns porkbun {
              api_key {env.PORKBUN_API_KEY}
              api_secret_key {env.PORKBUN_SECRET_API_KEY}
            }
            resolvers 1.1.1.1
          }

          ${optionalString (!cfg'.public) ''
            @block {
              not remote_ip ${concatStringsSep " " cfg'.allowedAddresses}
            }
            respond @block "Access denied" 403 {
              close
            }
          ''}

          ${cfg'.extraConfig}
        '';
      }
    ) config.${ns}.services.caddy.virtualHosts;
  };

  networking.firewall.allowedUDPPorts = [ 443 ];
  networking.firewall.allowedTCPPorts = [
    443
    80
  ]
  ++ optional publicEnabled cfg.publicPort;

  networking.firewall.interfaces = genAttrs cfg.interfaces (_: {
    allowedTCPPorts = [
      443
      80
    ];
    allowedUDPPorts = [ 443 ];
  });

  # Extra hardening
  systemd.services.caddy.serviceConfig = hardeningBaseline config {
    EnvironmentFile = caddyPorkbunVars.path;
    DynamicUser = false;
    PrivateUsers = false;
    SystemCallFilter = [
      "@system-service"
      "~@resources"
    ];
    CapabilityBoundingSet = [ "CAP_NET_BIND_SERVICE" ];
    AmbientCapabilities = [ "CAP_NET_BIND_SERVICE" ];
    SocketBindDeny = "any";
    SocketBindAllow = [
      443
      80
    ]
    ++ optional publicEnabled cfg.publicPort;
  };

  services.fail2ban.jails.caddy-status = {
    enabled = true;

    settings = {
      ignoreip = concatStringsSep " " (cfg.trustedAddresses ++ cfg.extraFail2banTrustedAddresses);
      logpath = "/var/log/caddy/access-*.log";
      port = "http,https";
      backend = "auto";
      maxretry = 10;
      findtime = "10m";
    };

    filter.Definition = {
      failregex = ''^.*"remote_ip":"<HOST>",.*?"status":(?:401|403|404|500),.*$'';
      ignoreregex = concatMapStringsSep "\n" (
        subdomain: ''"host":"${escapeRegex "${subdomain}.${fqDomain}"}(:\d+)?"''
      ) (attrNames (filterAttrs (_: v: !v.fail2ban) cfg.virtualHosts));
      datepattern = ''"ts":{Epoch}\.'';
    };
  };

  ns.persistence.directories =
    let
      inherit (config.services) caddy;
    in
    singleton {
      directory = "/var/lib/caddy";
      user = caddy.user;
      group = caddy.group;
      mode = "0755";
    };

  virtualisation.vmVariant = {
    ${ns}.services.caddy.trustedAddresses = [ "10.0.2.2/32" ];

    services.caddy = {
      # Confusingly auto_https off doesn't actually server all hosts of http
      # Each virtualhost needs to explicity specify http://
      # https://caddy.community/t/making-sense-of-auto-https-and-why-disabling-it-still-serves-https-instead-of-http/9761
      globalConfig = ''
        debug
        auto_https off
      '';

      # Prefix every hostname with http://
      virtualHosts = mkVMOverride (
        mapAttrs (
          _: value:
          value
          // {
            hostName = ("http://" + value.hostName);
            serverAliases = [ ];
          }
        ) config.services.caddy.virtualHosts
      );
    };
  };
}
