# Fluxer desktop on Electron 45. Upstream's Electron 44 (Chromium 152) has no
# ext-idle-notify-v1 support so idle detection doesn't work on wlroots-based
# compositors such as Hyprland. Electron 45 (Chromium 156) adds it.
{
  lib,
  stdenv,
  fetchurl,
  appimageTools,
  autoPatchelfHook,
  addDriverRunpath,
  makeWrapper,
  electron_45,
  pipewire,
  systemdLibs,
  libfido2,
  libva,
  sources,
  # Command Fluxer writes into its autostart entry. Defaults to this package's
  # store path which breaks once garbage collected.
  launcherPath ? null,
}:
let
  pin = sources.fluxer-desktop;
  # npins records GitHub's expiring signed asset URL so only use it to get the
  # version and download from the stable versioned URL instead
  version = lib.head (builtins.match ".*Fluxer-([0-9.]+)-linux.*" pin.url);
in
stdenv.mkDerivation {
  pname = "fluxer-electron45";
  inherit version;

  src = appimageTools.extract {
    pname = "fluxer";
    inherit version;
    src = fetchurl {
      name = "fluxer-${version}.AppImage";
      url = "https://pkgs.fluxer.com/desktop/stable/linux/x64/${version}/appimage";
      inherit (pin) hash;
    };
  };

  nativeBuildInputs = [
    autoPatchelfHook
    makeWrapper
  ];

  # Libraries needed by the prebuilt native modules in app.asar.unpacked
  buildInputs = [
    stdenv.cc.cc.lib
    pipewire
    systemdLibs
    libfido2
  ];

  # The hardware encoder module loads the NVIDIA driver libraries for NVENC
  appendRunpaths = [ "${addDriverRunpath.driverLink}/lib" ];

  # Only the native modules need patching, not the copied Electron binary
  dontAutoPatchelf = true;
  dontStrip = true;

  installPhase = ''
    runHook preInstall

    if [ "$(cut -d. -f1 version)" -ge 45 ]; then
      echo "Fluxer now bundles Electron $(cat version) which supports ext-idle-notify-v1; drop fluxer-electron45" >&2
      exit 1
    fi

    # Mirror Electron's directory with the binary renamed so that processes
    # are named fluxer. Chromium spawns its helpers from the real binary path
    # so it has to be a copy rather than a symlink.
    app=$out/libexec/fluxer
    mkdir -p $app/resources
    for f in ${electron_45.dist}/*; do
      case "$(basename "$f")" in
        electron | resources) ;;
        *) ln -s "$f" $app/ ;;
      esac
    done
    cp ${electron_45.dist}/electron $app/fluxer
    cp -r resources/app.asar resources/app.asar.unpacked resources/icons $app/resources/

    # Reduce the idle status timeout from 10 to 5 minutes in the renderer
    idle=$(grep -rlF 'applyInactiveDuration(e){this.idle=e>=6e5' $app/resources/app.asar.unpacked/dist/renderer || true)
    if [ "$(echo "$idle" | grep -c .)" != 1 ]; then
      echo "Couldn't find the renderer file to patch the idle timeout in" >&2
      exit 1
    fi
    chmod u+w "$idle"
    substituteInPlace "$idle" \
      --replace-fail 'applyInactiveDuration(e){this.idle=e>=6e5' 'applyInactiveDuration(e){this.idle=e>=3e5' \
      --replace-fail 'lastNonZeroSystemIdleTime<Math.min(6e5,' 'lastNonZeroSystemIdleTime<Math.min(3e5,'

    mkdir -p $out/share
    cp -r usr/share/icons $out/share/

    # Reuse the environment from nixpkgs' Electron wrapper
    install -Dm755 ${lib.getExe electron_45} $out/bin/fluxer
    substituteInPlace $out/bin/fluxer --replace-fail ${electron_45.dist}/electron $app/fluxer

    # Fluxer uses APPIMAGE (or Electron's own path) as the command it writes
    # into its autostart entry. Chromium only honours the last
    # --enable-features and loads libva at runtime for VA-API video decoding.
    wrapProgram $out/bin/fluxer \
      --add-flags "\''${NIXOS_OZONE_WL:+\''${WAYLAND_DISPLAY:+--ozone-platform-hint=auto --enable-wayland-ime=true}}" \
      --add-flags "--enable-features=AcceleratedVideoDecodeLinuxGL\''${NIXOS_OZONE_WL:+\''${WAYLAND_DISPLAY:+,WaylandWindowDecorations,WebRTCPipeWireCapturer}}" \
      --prefix LD_LIBRARY_PATH : ${lib.makeLibraryPath [ libva ]} \
      --set-default ELECTRON_FORCE_IS_PACKAGED 1 \
      --set FLUXER_DISABLE_DESKTOP_FILE 1 \
      --set FLUXER_DISABLE_UPDATE_CHECK 1 \
      --set FLUXER_DISABLE_MODULE_UPDATES 1 \
      --set APPIMAGE ${if launcherPath != null then launcherPath else "$out/bin/fluxer"} \
      --inherit-argv0

    install -Dm444 app.fluxer.FluxerDesktop.desktop -t $out/share/applications
    substituteInPlace $out/share/applications/app.fluxer.FluxerDesktop.desktop \
      --replace-fail 'Exec=AppRun' "Exec=$out/bin/fluxer" \
      --replace-fail '"/opt/Fluxer/fluxer"' "$out/bin/fluxer"

    runHook postInstall
  '';

  postFixup = ''
    autoPatchelf $out/libexec/fluxer/resources/app.asar.unpacked
  '';

  meta = {
    description = "Fluxer desktop app running on Electron 45 for Wayland idle detection";
    homepage = "https://fluxer.app";
    license = lib.licenses.agpl3Plus;
    sourceProvenance = [ lib.sourceTypes.binaryNativeCode ];
    platforms = [ "x86_64-linux" ];
    mainProgram = "fluxer";
  };
}
