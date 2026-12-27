{
  lib,
  buildGoModule,
  pins,
}:
buildGoModule {
  pname = "ctrld";
  inherit (pins._meta.ctrld) version;
  src = pins.ctrld;

  vendorHash = "sha256-3AoBS9xTe2OOTAflCjEv7fWe85cOSxnddXfEXdZnP7o=";

  ldflags = [
    "-s"
    "-w"
    "-X=main.version=${pins._meta.ctrld.tag}"
    "-X=main.commit=${pins._meta.ctrld.rev}"
  ];

  doCheck = false;

  meta = {
    description = "A highly configurable, multi-protocol DNS forwarding proxy";
    homepage = "https://github.com/Control-D-Inc/ctrld";
    license = lib.licenses.mit;
    mainProgram = "ctrld";
  };
}
