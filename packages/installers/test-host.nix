# Replaces hosts/<hostname>/default.nix in installer tests. Values that affect
# the install are taken from the real host.
{
  diskoConfig,
  secretsDir,
  realHost,
}:
{
  lib,
  pkgs,
  modulesPath,
  ...
}:
let
  inherit (lib)
    ns
    mkOption
    types
    mkForce
    mkVMOverride
    hasSuffix
    ;
in
{
  imports = [
    diskoConfig
    "${modulesPath}/testing/test-instrumentation.nix"
  ];

  # The real secrets can only be decrypted with real host keys so replace the
  # file of every secret with one encrypted for the dummy bootstrap kit
  options.age.secrets = mkOption {
    type = types.attrsOf (
      types.submodule (
        { name, ... }:
        {
          file = mkForce (secretsDir + (if hasSuffix "Passwd" name then "/passwd.age" else "/tokens.age"));
        }
      )
    );
  };

  config = {
    ${ns} = {
      core = {
        home-manager.enable = false;
        users = { inherit (realHost) priviledgedUser; };

        device = {
          type = "vm";
          memory = 1024 * 4;
          cpu.type = "amd";
          cpu.threads = 4;
        };
      };

      hardware = {
        secure-boot.enable = realHost.secureBoot;

        file-system = {
          type = realHost.fileSystem;
          ext4.trim = false;
          zfs.trim = false;
          swap.compression = "zram";
        };
      };

      system = {
        impermanence.enable = realHost.impermanence;
        networking.wiredInterface = "eth0";
      };
    };

    boot.zfs.forceImportRoot = mkForce realHost.forceImportRoot;
    # vmInstall clears kernel params, including the test driver's serial console
    boot.kernelParams = mkVMOverride [ "console=ttyS0" ];

    environment.systemPackages = [ pkgs.sbctl ];
    networking.hostId = realHost.hostId;
    system.stateVersion = realHost.stateVersion;
  };
}
