{ pkgs, username }:
{
  programs.adb.enable = true;
  users.users.${username}.extraGroups = [ "adbusers" ];
  # Use go-mtpfs to mount android file systems (couldn't get other tools to work)
  ns.userPackages = [ pkgs.go-mtpfs ];
}
