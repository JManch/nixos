{
  lib,
  stdenv,
  callPackage,
  bzip2,
  coreutils,
  dejavu_fonts,
  jemalloc,
  ncurses,
  patchelf,
  xz,
  zlib,
  zstd,
  pins,
  self,
}:
stdenv.mkDerivation {
  pname = "fluxer-server";
  inherit (pins._meta.fluxer-server) version;
  src = pins.fluxer-server;

  nativeBuildInputs = [
    patchelf
    zstd
  ];

  dontUnpack = true;

  installPhase = ''
    runHook preInstall

    mkdir $out
    cd $out
    tar --zstd -xf $src

    # Libraries from share/runtime-packages. The bundled libraries look for
    # their dependencies in this directory.
    ln -st lib \
      ${lib.getLib stdenv.cc.cc}/lib/{libatomic.so.1,libgcc_s.so.1,libstdc++.so.6} \
      ${lib.getLib bzip2}/lib/libbz2.so.1.0 \
      ${lib.getLib jemalloc}/lib/libjemalloc.so.2 \
      ${lib.getLib ncurses}/lib/libtinfo.so.6 \
      ${lib.getLib xz}/lib/liblzma.so.5 \
      ${lib.getLib zlib}/lib/libz.so.1

    # RPATH, unlike RUNPATH, also applies to libraries which don't set their own
    for file in bin/* gateway/erts-*/bin/*; do
      if patchelf --print-interpreter "$file" &>/dev/null; then
        patchelf --set-interpreter ${stdenv.cc.bintools.dynamicLinker} \
          --force-rpath --set-rpath $out/lib "$file"
      fi
    done

    # fluxerd only adds bin and FHS directories to PATH
    ln -st bin ${coreutils}/bin/*
    patchShebangs gateway/bin
    substituteInPlace share/fonts.conf \
      --replace-fail /usr/share/fonts ${dejavu_fonts}/share/fonts

    runHook postInstall
  '';

  # Stripping or patching the bundled libraries breaks some of them
  dontFixup = true;

  passthru.tests.vm = callPackage ./test.nix { inherit lib self; };

  meta = {
    description = "Self-hosted Fluxer server";
    homepage = "https://fluxer.com";
    license = lib.licenses.agpl3Plus;
    sourceProvenance = [ lib.sourceTypes.binaryNativeCode ];
    platforms = [ "x86_64-linux" ];
    mainProgram = "fluxerd";
  };
}
