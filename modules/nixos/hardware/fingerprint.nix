# Setup: `sudo fprintd-enroll <username>`
{ lib, config }:
{
  enableOpt = false;
  conditions = [ config.services.fprintd.enable ];

  ns.persistence.directories = lib.singleton {
    directory = "/var/lib/fprint";
    mode = "0700";
  };

  # Passwords can only be entered once the reader has timed out. The default is 30
  # seconds.
  security.pam.services.polkit-1.rules.auth.fprintd.settings.timeout = 10;
}
