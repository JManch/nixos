{
  lib,
  buildHomeAssistantComponent,
  pins,
  ...
}:
buildHomeAssistantComponent rec {
  owner = "dolezsa";
  domain = "thermal_comfort";
  inherit (pins._meta.thermal_comfort) version;
  src = pins.thermal_comfort;

  dontBuild = true;

  meta = {
    changelog = "https://github.com/dolezsa/thermal_comfort/releases/tag/v${version}";
    description = "Thermal Comfort sensor for HA";
    homepage = "https://github.com/dolezsa/thermal_comfort";
    license = lib.licenses.mit;
  };
}
