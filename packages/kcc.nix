{
  kcc,
  pins,
  ...
}:
kcc.overrideAttrs (old: {
  inherit (pins._meta.kcc) version;
  src = pins.kcc;
  patches = (old.patches or [ ]) ++ [ ../patches/kcc-supernote-profiles.patch ];
  # Upstream depends on pymupdf-lite which provides the same `pymupdf` module
  # as the full pymupdf package already in dependencies
  pythonRemoveDeps = (old.pythonRemoveDeps or [ ]) ++ [ "pymupdf-lite" ];
})
