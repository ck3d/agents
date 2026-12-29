{ lib, pkgs, ... }:
let
  mattpocock-skills = pkgs.fetchFromGitHub {
    owner = "mattpocock";
    repo = "skills";
    tag = "v1.3.2";
    hash = "sha256-ej0ATi0BWaAx+83dBwgCQxr9J2L2qEwKhUIeIRJ03Go=";
  };
in
{
  imports = [ ./pi/profile.nix ];

  packages = [ pkgs.nodejs ];
  agents = {
    instructions = lib.mkDefault (builtins.readFile ./AGENTS.global.md);
    skills = lib.mapAttrs (_: lib.mkDefault) {
      grilling = "${mattpocock-skills}/skills/productivity/grilling";
      handoff = "${mattpocock-skills}/skills/productivity/handoff";
    };
    programs = {
      antigravity-cli.enable = lib.mkDefault true;
      claude-code.enable = lib.mkDefault true;
      codex.enable = lib.mkDefault true;
      pi.enable = lib.mkDefault true;
    };
  };
}
