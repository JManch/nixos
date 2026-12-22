{
  lib,
  home-assistant,
  pins,
}:
home-assistant.python3Packages.callPackage (
  {
    buildHomeAssistantComponent,
    aiohttp,
    aiofiles,
    watchdog,
    watchfiles,
    asyncinotify,
    ...
  }:
  buildHomeAssistantComponent {
    owner = "BJReplay";
    domain = "solcast_solar";
    inherit (pins._meta.solcast-solar) version;
    src = pins.solcast-solar;

    dependencies = [
      aiohttp
      aiofiles
      watchdog
      watchfiles
      asyncinotify
    ];

    meta = {
      description = "Solcast Integration for Home Assistant";
      homepage = "https://github.com/BJReplay/ha-solcast-solar";
      maintainers = with lib.maintainers; [ JManch ];
    };
  }
) { }
