{
  lib,
  self,
  scopePkgs,
  callPackage,
}:
let
  inherit (lib)
    ns
    nixosSystem
    listToAttrs
    mkBefore
    mkForce
    ;

  mkInstaller = name: system: base: extraConfig: {
    inherit name;
    value =
      (nixosSystem {
        specialArgs = {
          hostname = "installer";
          inherit self;
        };
        modules = [
          {
            nixpkgs.hostPlatform = system;
            nixpkgs.buildPlatform = "x86_64-linux";
            nixpkgs.overlays = mkBefore [ (_: prev: { ${ns} = scopePkgs; }) ];
          }
          ./installer.nix
          (
            { modulesPath, ... }:
            {
              imports = [ "${modulesPath}/installer/${base}" ];
              isoImage.compressImage = false;
            }
          )
          extraConfig
        ];
      }).config.system.build.isoImage;
  };

in
listToAttrs [
  (mkInstaller "installer-x86_64" "x86_64-linux" "cd-dvd/installation-cd-minimal.nix" { })
  (mkInstaller "installer-x86_64-latest-kernel" "x86_64-linux"
    "cd-dvd/installation-cd-minimal-new-kernel.nix"
    {
      boot.supportedFilesystems.zfs = mkForce false;
    }
  )
]
// {
  tests = callPackage ./test.nix { inherit lib self; };
}
