# Home Manager module. Expects the packages of overlays.default.
mkHome:
{
  config,
  lib,
  pkgs,
  ...
}:
let
  home = mkHome {
    inherit pkgs;
    directory = config.home.homeDirectory;
  };
in
{
  home.activation.hjem = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
    run ${lib.getExe pkgs.hjem} standalone switch --manifest ${home.manifestFile}
  '';

  home.packages = home.packages ++ [
    pkgs.agent-sandbox
    pkgs.pi-sandbox
  ];
}
