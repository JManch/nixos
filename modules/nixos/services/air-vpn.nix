{
  lib,
  cfg,
  pkgs,
  config,
  inputs,
}:
let
  inherit (config.age.secrets) airVpnConfig;
in
[
  {
    guardType = "first";
    imports = [ inputs.vpn-confinement.nixosModules.default ];
    requirements = [ "system.networking.resolved" ];
    opts.confinement.enable = lib.mkEnableOption "Confinement Wireguard AirVPN";

    ns.services.wireguard.air-vpn = {
      enable = true;
      interfaceName = "air-vpn";
      autoStart = false;
      # Referencing the secret's path here causes infinite recursion because
      # nix-resources decides which WireGuard secrets exist from configFile
      configFile = "${config.age.secretsDir}/airVpnConfig";
      fullTunnel = {
        enable = true;
        table = 51821;
        # The confinement namespace uses the same key
        conflicts = [ "air-vpn.service" ];
      };
    };

    systemd.services.wg-air-vpn-config.restartTriggers = [ airVpnConfig.file ];
  }

  (lib.mkIf (cfg.enable || cfg.confinement.enable) {
    ns.userPackages = lib.singleton (
      pkgs.writeShellApplication {
        name = "air-vpn-switch-endpoint";
        runtimeInputs = with pkgs; [
          gnused
          systemd
        ];
        text = ''
          if [ "$(id -u)" != "0" ]; then
             echo "This script must be run as root" >&2
             exit 1
          fi

          if [[ $# -ne 1 ]]; then
            echo "Usage: air-vpn-switch-endpoint <endpoint>" >&2
            exit 1
          fi

          sed -i --follow-symlinks "s/^Endpoint = .*:/Endpoint = $1:/" ${airVpnConfig.path}
          ${lib.optionalString cfg.enable "systemctl restart wg-air-vpn-config.service"}
          echo "Config endpoint updated.${lib.optionalString cfg.confinement.enable " Restart air-vpn.service if the confinement namespace is running."}"
        '';
      }
    );
  })

  (lib.mkIf cfg.confinement.enable {
    vpnNamespaces."air-vpn" = {
      enable = true;
      wireguardConfigFile = airVpnConfig.path;
      allowedIngress = [ "127.0.0.1" ];
    };

    programs.vpntunnel.enable = true;

    programs.zsh.shellAliases = {
      air-vpn-ns-up = "sudo systemctl start air-vpn";
      air-vpn-ns-down = "sudo systemctl stop air-vpn";
    };

    # Attempt to fix VPN failing to start on boot due to temporary network
    # issues then never retrying. May need to add a WantedBy=air-vpn.service
    # rule to all services that depend on the VPN so they recover.

    # Turns out this is due to https://github.com/systemd/systemd/issues/1312#issuecomment-1711831769
    # as dependent services do not restart on dependency failure.
    systemd.services."air-vpn" = {
      # Confined services start it through BindsTo
      wantedBy = lib.mkForce [ ];
      startLimitIntervalSec = 0;
      serviceConfig = {
        Restart = "on-failure";
        RestartSec = 30;
        RestartMode = "direct";
      };
    };
  })
]
