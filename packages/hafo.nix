{
  lib,
  buildHomeAssistantComponent,
  pins,
}:
buildHomeAssistantComponent {
  owner = "hass-energy";
  domain = "hafo";
  inherit (pins._meta.hafo) version;
  src = pins.hafo;

  meta = {
    description = "Home Assistant entity forecast";
    homepage = "https://github.com/hass-energy/hafo";
    license = lib.licenses.mit;
    maintainers = with lib.maintainers; [ JManch ];
  };
}
