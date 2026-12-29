{ lib, pkgs, ... }:
{
  imports = [ ./pi/profile.nix ];

  packages = [ pkgs.nodejs ];
  agents = {
    instructions = lib.mkDefault (builtins.readFile ./AGENTS.global.md);
    skills = lib.mkDefault ./skills;
    programs = {
      antigravity-cli.enable = lib.mkDefault true;
      claude-code.enable = lib.mkDefault true;
      codex.enable = lib.mkDefault true;
      pi.enable = lib.mkDefault true;
    };
  };
}
