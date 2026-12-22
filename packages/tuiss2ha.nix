{
  home-assistant,
  pins,
}:
home-assistant.python3Packages.callPackage (
  {
    buildHomeAssistantComponent,
    bleak,
    bleak-retry-connector,
    ...
  }:
  buildHomeAssistantComponent {
    owner = "pink88";
    domain = "tuiss2ha";
    version = "0-unstable-${pins._meta.tuiss2ha.rev}";
    src = pins.tuiss2ha;

    dependencies = [
      bleak
      bleak-retry-connector
    ];

    meta = {
      description = "Integrates Tuiss Smartview BLE blinds with Home Assistant";
      homepage = "https://github.com/pink88/Tuiss2HA";
    };
  }
) { }
