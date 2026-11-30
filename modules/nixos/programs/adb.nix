{ pkgs }:
{
  ns.userPackages = with pkgs; [
    android-tools
    # Use go-mtpfs to mount android file systems (couldn't get other tools to work)
    go-mtpfs
  ];
}
