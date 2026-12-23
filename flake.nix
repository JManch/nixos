{
  description = "Joshua's NixOS Flake";

  outputs =
    {
      self,
      firstBoot,
      vmInstall,
      ...
    }:
    let
      inherit (lib) ns;
      inherit (lib.${ns}) forEachSystem mkHost mkDroidHost;
      inputs = import ./.tack // {
        inherit firstBoot vmInstall;
      };
      # Inputs are pinned with tack so expose them where flake inputs would be
      self' = self // {
        inherit inputs;
      };
      lib = inputs.nixpkgs.lib.extend (final: _: import ./lib self' final "JManch");
    in
    {
      templates = import ./templates;
      # Use legacyPackages as our packages contain nested attrsets which are
      # not supported by `nix flake check`
      legacyPackages = forEachSystem lib.${ns}.flakePackages;
      formatter = forEachSystem (pkgs: pkgs.nixfmt-tree);

      nixosConfigurations = lib.listToAttrs [
        (mkHost "ncase-m1" "joshua" "x86_64-linux" [ ])
        (mkHost "framework" "joshua" "x86_64-linux" [ ])
        (mkHost "homelab" "joshua" "x86_64-linux" [ ])
        (mkHost "msi" (lib.elemAt inputs.nix-resources.secrets.usernames 0) "x86_64-linux" [ ])
        # (mkHost "pi-3" "joshua" "aarch64-linux" [ ])
        # (mkHost "surface-pro" "joshua" "x86_64-linux" [ ])
      ];

      nixOnDroidConfigurations = lib.listToAttrs [
        (mkDroidHost "pixel-9")
      ];
    };

  # To identify which inputs are causing evaluation warnings use NIX_ABORT_ON_WARN=1
  # with the --impure flag and inspect the stack trace

  # All other inputs are pinned with tack in .tack/pins.toml
  inputs = {
    # Installers flip these with --override-input so they must stay flake inputs
    firstBoot.url = "github:JManch/false";
    vmInstall.url = "github:JManch/false";
  };
}
