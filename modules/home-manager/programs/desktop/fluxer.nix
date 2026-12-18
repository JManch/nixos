{ pkgs }:
{
  home.packages = [ pkgs.fluxer-bin ];

  ns.persistence.directories = [ ".config/fluxer" ];
}
