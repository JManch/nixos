# This module just provides a package to use in a host's hardware-configuration.nix
{
  lib,
  pkgs,
  inputs,
  config,
}:
{
  enableOpt = false;

  opts.package = lib.mkOption {
    readOnly = true;
    default =
      {
        arch,
        flake ? inputs.nix-cachyos-kernel,
        kernelPackage ? "linux-cachyos-latest",
        overrides ? { },
      }:
      let
        flakePackages = flake.packages.${pkgs.stdenv.hostPlatform.system};
        flakePkgs = flake.inputs.nixpkgs.legacyPackages.${pkgs.stdenv.hostPlatform.system};
        kernel = flakePackages.${kernelPackage}.override (
          {
            lto = "thin"; # basically same performance as full with better build time
            processorOpt = arch;
            cpusched = "bore";
            # no reason to make this lower on laptops according to:
            # https://discourse.ubuntu.com/t/enable-low-latency-features-in-the-generic-ubuntu-kernel-for-24-04/42255
            # https://www.phoronix.com/news/Linux-250Hz-1000Hz-Kernel-2025
            # https://www.phoronix.com/news/Linux-2025-Proposal-1000Hz
            hzTicks = "1000";
            tickrate = "full";
            performanceGovernor = false; # we handle performance scaling with tlp or gamemode
            preemptType = "full";
            ccHarder = true; # extra compiler optimisations
            bbr3 = true; # better tcp congestion control
            hugepage = "always";
          }
          // overrides
        );
      in
      ((flakePkgs.callPackage "${flake.outPath}/helpers.nix" { }).kernelModuleLLVMOverride (
        flakePkgs.linuxKernel.packagesFor kernel
      )).extend
        (
          final: _: {
            zfs_cachyos = flakePackages.zfs-cachyos.override {
              inherit kernel;
              # Without this the module is built with the make flags (compiler and
              # build dir) of the default kernel instead of our overridden one
              inherit (final) callPackage;
            };
          }
        );
  };

  # otherwise gc deletes this file and we have to regenerate it
  system.extraDependencies =
    let
      inherit (config.boot.kernelPackages) kernel;
    in
    lib.optional (lib.hasPrefix "linux-cachyos" kernel.pname) kernel.configfile;
}
