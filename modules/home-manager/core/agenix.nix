{
  lib,
  config,
  inputs,
  osConfig,
  vmVariant,
}:
let
  inherit (lib) ns;
in
{
  enableOpt = false;

  imports = with inputs; [
    agenix.homeManagerModules.default
    nix-resources.homeManagerModules.secrets
  ];

  # Read straight from persist so that the key doesn't need a bind mount
  age.identityPaths = [
    (lib.${ns}.impermanencePrefix osConfig "${config.xdg.configHome}/age/agenix_key")
  ];
  age.enable = lib.mkIf vmVariant (lib.mkVMOverride false);
}
