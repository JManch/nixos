# Nixpkgs is stuck on 1.1.1 which can't paste through Hyprland
{
  lib,
  voxtype,
  rustPlatform,
  fetchFromGitHub,
  vulkan-loader,
}:
voxtype.overrideAttrs (
  final: prev: {
    version = "1.4.4";

    src = fetchFromGitHub {
      owner = "peteonrails";
      repo = "voxtype";
      tag = "v${final.version}";
      hash = "sha256-9kWzdtVGZji5FkeqqVIcCZtINustmjFP2NrEKt50CZk=";
    };

    cargoDeps = rustPlatform.fetchCargoVendor {
      inherit (final) src;
      name = "voxtype-${final.version}";
      patches = prev.cargoPatches;
      hash = "sha256-VUvozvXqlLme/d2Edhqbok3LyvC/3/WliK0KPhhHf38=";
    };

    # The built-in engine runs on the CPU or any GPU that supports Vulkan
    buildFeatures = [
      "native-engine"
      "cohere-gguf"
    ];
    cargoBuildFeatures = final.buildFeatures;

    postInstall = prev.postInstall + ''
      wrapProgram $out/bin/voxtype \
        --suffix LD_LIBRARY_PATH : "${lib.getLib vulkan-loader}/lib"
    '';

    # The default settings take far longer to compile
    env = prev.env // {
      CARGO_PROFILE_RELEASE_LTO = "false";
      CARGO_PROFILE_RELEASE_CODEGEN_UNITS = "16";
    };

    # Needs everything to be compiled again and some tests expect other engines
    doCheck = false;
  }
)
