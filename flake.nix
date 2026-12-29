{
  description = "Joshua's NixOS Flake";

  outputs =
    { self, ... }:
    let
      inherit (lib) ns;
      inherit (lib.${ns}) forEachSystem mkHost;
      inputs = import ./.tack;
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

      # Each installer test uses around 9GB of memory, limit how many run at once
      # with --max-jobs
      checks.x86_64-linux = lib.mapAttrs' (host: lib.nameValuePair "installer-${host}") (
        lib.filterAttrs (_: lib.isDerivation) self.legacyPackages.x86_64-linux.installers.tests
      );

      nixosConfigurations = lib.listToAttrs [
        (mkHost "ncase-m1" "joshua" "x86_64-linux" [ ])
        (mkHost "framework" "joshua" "x86_64-linux" [ ])
        (mkHost "homelab" "joshua" "x86_64-linux" [ ])
        (mkHost "msi" (lib.elemAt inputs.nix-resources.secrets.usernames 0) "x86_64-linux" [ ])
        # (mkHost "surface-pro" "joshua" "x86_64-linux" [ ])
      ];
    };

  # To identify which inputs are causing evaluation warnings use NIX_ABORT_ON_WARN=1
  # with the --impure flag and inspect the stack trace
}
