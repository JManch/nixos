{
  pins,
  rclone,
}:
rclone.overrideAttrs (old: {
  pname = "filen-rclone";
  version = "0-unstable-${pins._meta.filen-rclone.rev}";
  # Due to finalAttrs pattern changein
  # https://github.com/NixOS/nixpkgs/pull/487704, even though we override
  # ldflags it still complains about missing tag attribute for the old
  # ldflags??
  src = {
    outPath = pins.filen-rclone;
    tag = "";
  };
  patches = [ ];

  ldflags = [
    "-s"
    "-w"
    "-X github.com/rclone/rclone/fs.Version=${pins._meta.filen-rclone.rev}"
  ];

  vendorHash = "sha256-GVbec1V8hejhNekCPJ808i23qkDZOvNI4xneEFVZKTI=";
  dontVersionCheck = true;
})
