{
  prev,
  coreutils,
  pins,
}:
prev.brightnessctl.overrideAttrs {
  version = "0-unstable-${pins._meta.brightnessctl.rev}";
  src = pins.brightnessctl;

  postPatch = ''
    substituteInPlace 90-brightnessctl.rules \
      --replace-fail /bin/ ${coreutils}/bin/
  '';

  preBuild = ''
    ./configure --dbus-provider=systemd --enable-logind
  '';

  makeFlags = [
    "PREFIX="
    "DESTDIR=$(out)"
  ];
}
