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
    singleton
    concatMapStringsSep
    head
    mkForce
    optional
    optionalAttrs
    ;
  inherit (config.${ns}.core) device;
  inherit (inputs.nix-resources.secrets) fqDomain;
in
[
  {
    enableOpt = false;
    opts = with lib; {
      worker = {
        enable = mkEnableOption "llama-cpp worker";
        autoStart = mkEnableOption "auto start";
        localOnly = mkEnableOption "only allowing access from this host";

        port = mkOption {
          type = types.port;
          default = 1337;
          description = "Port for the llama-server to listen on";
        };

        models = mkOption {
          type = types.attrsOf (types.attrsOf types.anything);
          default = { };
          description = ''
            Attribute set of models where the name is the model ID clients use
            to request it. Values are llama-server options for that model and
            take precedence over the shared defaults. Models are loaded on
            demand, one at a time.
          '';
        };

        sslKeyFile = mkOption {
          type = types.nullOr types.str;
          default = null;
        };

        sslCertFile = mkOption {
          type = types.nullOr types.str;
          default = null;
        };
      };

      proxy = {
        enable = mkEnableOption "llama-server proxy";

        addresses = mkOption {
          type = types.nonEmptyListOf types.str;
          description = ''
            Addresses of the proxied llama-server in order of preference. Later
            addresses are used when earlier ones are unreachable. The
            certificate is always verified against the first address so it does
            not need to include the others.
          '';
        };

        extraAllowedAddresses = mkOption {
          type = types.listOf types.str;
          default = [ ];
          description = ''
            List of extra address to give access to llama-cpp in addition to
            the Caddy trusted addreses.
          '';
        };

        port = mkOption {
          type = types.port;
          default = 1337;
          description = "Port of the proxied llama-server";
        };

        certFile = mkOption {
          type = types.str;
          description = ''
            Cert file of the host we are proxying to. MUST be signed with the first address in `addresses`.
          '';
        };
      };
    };
  }

  (mkIf cfg.worker.enable {
    services."llama-cpp" = {
      enable = true;
      package = pkgs.llama-cpp-vulkan;
      openFirewall = !cfg.worker.localOnly;
      settings = {
        host = if cfg.worker.localOnly then "127.0.0.1" else "0.0.0.0";
        port = cfg.worker.port;
        cors-origins = if cfg.worker.localOnly then "localhost" else "https://llm.${fqDomain}";
        models-max = 1; # unload the current model when switching
        # Command-line arguments override the preset so model options must only
        # be set here
        models-preset = (pkgs.formats.ini { }).generate "llama-cpp-models.ini" (
          {
            # Defaults shared by all models
            "*" = {
              fit = "on";
              no-mmproj-offload = true; # mmproj on CPU for additional VRAM
              fit-target = 1024; # default is 1024
              parallel = 1; # queue requests instead of reducing context
              cache-type-k = "q8_0";
              cache-type-v = "q8_0";
              cache-ram = device.memory / 2;
              sleep-idle-seconds = 60 * 120;
            };
          }
          // cfg.worker.models
        );
      }
      // optionalAttrs (cfg.worker.sslKeyFile != null) {
        ssl-key-file = "/run/credentials/llama-cpp.service/cert.key";
      }
      // optionalAttrs (cfg.worker.sslCertFile != null) {
        ssl-cert-file = cfg.worker.sslCertFile;
      };
    };

    systemd.services."llama-cpp" = {
      serviceConfig.LoadCredential = optional (
        cfg.worker.sslKeyFile != null
      ) "cert.key:${cfg.worker.sslKeyFile}";
      wantedBy = mkForce (optional cfg.worker.autoStart "multi-user.target");
    };

    ns.persistence.directories = singleton {
      directory = "/var/lib/private/llama-cpp";
      user = "nobody";
      group = "nogroup";
      mode = "0700";
    };
  })

  (mkIf cfg.proxy.enable {
    ns.services.caddy.virtualHosts."llm" =
      let
        upstreams = concatMapStringsSep " " (
          address: "${address}:${toString cfg.proxy.port}"
        ) cfg.proxy.addresses;
      in
      {
        inherit (cfg.proxy) extraAllowedAddresses;
        extraConfig = ''
          reverse_proxy ${upstreams} {
            # Prefer earlier addresses and fail over if they cannot be dialled
            lb_policy first
            lb_try_duration 5s
            fail_duration 30s

            transport http {
              dial_timeout 2s
              tls_trust_pool file ${cfg.proxy.certFile}
              tls_server_name ${head cfg.proxy.addresses}
            }

            flush_interval -1
          }
        '';
      };
  })
]
