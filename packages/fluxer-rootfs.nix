# Unpacked upstream OCI image, used as a systemd RootDirectory to avoid
# running a container runtime inside a NixOS container
{
  lib,
  runCommand,
  dockerTools,
  undocker,
  libarchive,
  sources,
}:
let
  inherit (sources) fluxer;
  # Pinned to the `latest` tag so use the digest as the version
  version = lib.substring 7 12 fluxer.image_digest;

  image = dockerTools.pullImage {
    imageName = fluxer.image_name;
    imageDigest = fluxer.image_digest;
    inherit (fluxer) hash arch;
    finalImageName = fluxer.image_name;
    finalImageTag = fluxer.image_tag;
    os = "linux";
  };
in
runCommand "fluxer-rootfs-${version}"
  {
    nativeBuildInputs = [
      undocker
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
    undocker ${image} rootfs.tar
    mkdir "$out"
    # bsdtar drops setuid/setgid bits when not run as root
    bsdtar -xf rootfs.tar -C "$out"
    chmod -R u+w "$out"

    mkdir -p "$out"/{proc,sys,dev,tmp,run/fluxer,var/tmp,var/lib/fluxer,etc/fluxer}

    # Bind mount targets for the host's network config
    for file in etc/resolv.conf etc/hosts etc/hostname; do
      rm -f "$out/$file"
      touch "$out/$file"
    done

    find "$out" \( -type b -o -type c -o -type s -o -type p \) -delete
  ''
