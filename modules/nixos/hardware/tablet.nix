{
  hardware.opentabletdriver.enable = true;

  systemd.user.services.opentabletdriver = {
    after = [ "graphical-session.target" ];
    requisite = [ "graphical-session.target" ];
    serviceConfig.SuccessExitStatus = 143;
  };

  ns.persistenceHome.directories = [ ".config/OpenTabletDriver" ];
}
