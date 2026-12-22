{ prev, pins }:
prev.claude-code.overrideAttrs {
  inherit (pins._meta.claude-code) version;
  src = pins.claude-code;
}
