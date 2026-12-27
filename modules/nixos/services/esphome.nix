{
  lib,
  cfg,
  pkgs,
}:
let
  # ESPHome downloads prebuilt toolchains (cmake, gcc etc...) which don't run on
  # NixOS so the CLI needs to run in an FHS environment.
  # TODO: Remove this once https://github.com/NixOS/nixpkgs/pull/587352 is merged
  esphomeFHS = pkgs.buildFHSEnv {
    inherit (pkgs.esphome) pname version;
    runScript = lib.getExe pkgs.esphome;
    targetPkgs =
      pkgs: with pkgs; [
        zlib
        zstd
        ncurses
        libusb1
        udev
      ];
  };
in
{
  opts = with lib; {
    port = mkOption {
      type = types.port;
      default = 6052;
      description = "Port for the ESPHome dashboard to listen on";
    };

    allowedAddresses = mkOption {
      type = types.listOf types.str;
      default = [ ];
      description = ''
        List of addresses to give access to the ESPHome dashboard. The dashboard
        has no authentication so this should only include trusted hosts.
      '';
    };
  };

  requirements = [ "services.caddy" ];

  asserts = [
    (!(pkgs.esphome ? unwrapped))
    "The ESPHome FHS workaround can be removed as https://github.com/NixOS/nixpkgs/pull/587352 has been merged"
  ];

  services.esphome = {
    enable = true;
    port = cfg.port;
    address = "127.0.0.1";
    package = pkgs.esphome-device-builder.overrideAttrs (old: {
      postPatch = old.postPatch + ''
        sed -i 's|"/nix/store/[^"]*/bin/esphome"|"${lib.getExe esphomeFHS}"|' \
          esphome_device_builder/helpers/sibling_cli.py
        grep -qF '"${lib.getExe esphomeFHS}"' esphome_device_builder/helpers/sibling_cli.py
      '';
    });
  };

  ns.services.caddy.virtualHosts.esphome = {
    allowTrustedAddresses = false;
    extraAllowedAddresses = cfg.allowedAddresses;
    extraConfig = ''
      reverse_proxy http://127.0.0.1:${toString cfg.port}
    '';
  };

  ns.backups."esphome" = {
    backend = "restic";
    paths = [ "/var/lib/esphome" ];
    # Toolchains and build artifacts are large and get regenerated
    backendOptions.exclude = [
      ".cache"
      ".platformio"
      ".esphome/build"
    ];
    restore.preRestoreScript = "sudo systemctl stop esphome";
    restore.pathOwnership."/var/lib/esphome" = {
      user = "esphome";
      group = "esphome";
    };
  };

  ns.persistence.directories = lib.singleton {
    directory = "/var/lib/esphome";
    user = "esphome";
    group = "esphome";
    mode = "0750";
  };
}
