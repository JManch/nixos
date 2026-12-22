{
  python3Packages,
  pins,
}:
python3Packages.buildPythonPackage {
  pname = "hyprpy";
  inherit (pins._meta.hyprpy) version;
  src = pins.hyprpy;

  patches = [ ../patches/hyprpy-always-on-top.patch ];

  pyproject = true;
  build-system = [ python3Packages.setuptools ];
  dependencies = [ python3Packages.pydantic ];
}
