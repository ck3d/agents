# Home Manager module. Expects the packages of overlays.default.
{ lib, pkgs, ... }:
{
  # Without --impure, Hjem does not expand ~ and skips the links.
  home.activation.hjem = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
    run ${lib.getExe pkgs.hjem} standalone switch --impure --manifest ${pkgs.agents-manifest}
  '';

  home.packages = import ./packages.nix pkgs ++ [ pkgs.pi-sandbox ];
}
