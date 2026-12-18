{
  lib,
  username,
  ...
}:
let
  inherit (lib) ns mkForce;
in
{
  ${ns} = {
    core.device = {
      address = mkForce null;
      vpnAddress = "192.168.100.12";
      altAddresses = mkForce [ ];
      hassIntegration.enable = mkForce false;

      monitors = mkForce [
        {
          name = "DP-1";
          number = 1;
          refreshRate = 144.0;
          gamingRefreshRate = 165.0;
          gamma = 0.75;
          width = 2560;
          height = 1440;
          position.x = 0;
          position.y = 0;
          workspaces = builtins.genList (i: i + 1) 25;
        }
      ];
    };

    hardware = {
      scanner.enable = mkForce false;
      printing.client.enable = mkForce false;
      valve-index.enable = mkForce false;
      fanatec.enable = mkForce false;
    };

    programs = {
      gaming.steam.lanTransfer = mkForce false;
    };

    services.wireguard.home = {
      enable = true;
      address = [ "192.168.100.12/24" ];
      fullTunnel.enable = true;
    };

    system = {
      networking = {
        firewall.defaultInterfaces = mkForce [ "wg-home" ];

        wireless = {
          eduroam = true;
          disableOnBoot = mkForce false;
        };
      };
    };
  };

  home-manager.users.${username}.${ns}.desktop.services.darkman.switchMethod = mkForce "coordinates";
}
