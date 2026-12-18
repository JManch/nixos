# Unpacked upstream OCI image, used as a systemd RootDirectory to avoid
# running a container runtime inside a NixOS container
{
  lib,
  runCommand,
  dockerTools,
  jq,
  libarchive,
}:
let
  version = "2026.1218.144604";

  image = dockerTools.pullImage {
    imageName = "ghcr.io/fluxerapp/fluxer";
    imageDigest = "sha256:02e483387d803c73a2cca6d9fa135e7725d4abb1747943ed19675b9af59f3add";
    hash = "sha256-ui8fFNv5VwcDpWijSMJIGd9EeR0+/UFeFLvU6IjeT9g=";
    finalImageName = "ghcr.io/fluxerapp/fluxer";
    finalImageTag = version;
    os = "linux";
    arch = "amd64";
  };
in
runCommand "fluxer-rootfs-${version}"
  {
    nativeBuildInputs = [
      jq
      libarchive
    ];

    passthru = { inherit version image; };

    meta = {
      description = "Root filesystem of the Fluxer all-in-one OCI image";
      homepage = "https://fluxer.com";
      license = lib.licenses.agpl3Plus;
      platforms = [ "x86_64-linux" ];
    };
  }
  ''
    export LC_ALL=C.UTF-8
    mkdir image "$out"
    tar -xf ${image} -C image

    for layer in $(jq -r '.[0].Layers[]' image/manifest.json); do
      bsdtar -tf "image/$layer" | { grep -E '(^|/)\.wh\.' || true; } | while read -r wh; do
        dir=$(dirname "$wh")
        name=$(basename "$wh")
        if [ "$name" = ".wh..wh..opq" ]; then
          find "$out/$dir" -mindepth 1 -maxdepth 1 -exec rm -rf {} +
        else
          rm -rf "$out/$dir/''${name#.wh.}"
        fi
      done
      # bsdtar drops setuid/setgid bits when not run as root
      bsdtar -xf "image/$layer" -C "$out" --exclude '.wh.*' --exclude '*/.wh.*'
      chmod -R u+w "$out"
    done

    for dir in proc sys dev tmp run var/tmp var/lib/fluxer run/fluxer etc/fluxer; do
      if [ ! -d "$out/$dir" ]; then
        rm -f "$out/$dir"
        mkdir -p "$out/$dir"
      fi
    done

    # Bind mount targets for the host's network config
    for file in etc/resolv.conf etc/hosts etc/hostname; do
      rm -f "$out/$file"
      touch "$out/$file"
    done

    find "$out" \( -type b -o -type c -o -type s -o -type p \) -delete
  ''
