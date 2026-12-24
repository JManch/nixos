# Nixpkgs is stuck on 1.1.1 which can't paste through Hyprland
{
  voxtype-onnx,
  rustPlatform,
  fetchFromGitHub,
  bubblewrap,
  curl,
  dbus,
  python3,
  which,
}:
voxtype-onnx.overrideAttrs (
  final: prev: {
    version = "1.3.2";

    src = fetchFromGitHub {
      owner = "peteonrails";
      repo = "voxtype";
      tag = "v${final.version}";
      hash = "sha256-PtnVXhyOqUb11bmpwGBY9l5e3fDbkPQfDr7/lHaplZ0=";
    };

    cargoDeps = rustPlatform.fetchCargoVendor {
      inherit (final) src;
      name = "voxtype-${final.version}";
      patches = prev.cargoPatches;
      hash = "sha256-M4RwhRlXdhNcwVpeRBTFNh2SXtq7th6WyR49QK+r91k=";
    };

    # Same as the upstream flake
    nativeCheckInputs = (prev.nativeCheckInputs or [ ]) ++ [
      bubblewrap
      curl
      dbus
      python3
      which
    ];
    checkFlags = (prev.checkFlags or [ ]) ++ [
      # Needs /usr
      "--skip=meeting::assistant::tests::codex_runs_in_a_jail_that_hides_home"
    ];
  }
)
