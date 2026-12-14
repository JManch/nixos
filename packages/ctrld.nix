{
  lib,
  buildGoModule,
  go,
  sources,
}:
buildGoModule {
  pname = "ctrld";
  inherit (sources.ctrld) version;
  src = sources.ctrld;

  vendorHash = "sha256-3AoBS9xTe2OOTAflCjEv7fWe85cOSxnddXfEXdZnP7o=";

  # system-update(2026-12-14): go.mod wants go 1.27.5, nixpkgs has 1.27.4. Remove once go updates.
  postPatch =
    assert lib.assertMsg (go.version == "1.27.4") "ctrld go.mod workaround can be removed";
    ''
      sed -i -E 's/^go 1\.27\.[0-9]+$/go 1.27.4/' go.mod
    '';

  ldflags = [
    "-s"
    "-w"
    "-X=main.version=${sources.ctrld.version}"
    "-X=main.commit=${sources.ctrld.revision}"
  ];

  doCheck = false;

  meta = {
    description = "A highly configurable, multi-protocol DNS forwarding proxy";
    homepage = "https://github.com/Control-D-Inc/ctrld";
    license = lib.licenses.mit;
    mainProgram = "ctrld";
  };
}
