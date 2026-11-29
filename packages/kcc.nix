{ kcc, ... }:
kcc.overrideAttrs (old: {
  patches = (old.patches or [ ]) ++ [ ../patches/kcc-supernote-profiles.patch ];
})
