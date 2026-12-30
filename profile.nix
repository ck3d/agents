{ lib, pkgs, ... }:
let
  mattpocock-skills = pkgs.fetchFromGitHub {
    owner = "mattpocock";
    repo = "skills";
    tag = "v1.3.2";
    hash = "sha256-ej0ATi0BWaAx+83dBwgCQxr9J2L2qEwKhUIeIRJ03Go=";
  };

  # Claude Code writes to its settings.json, so disable auto memory through the
  # environment instead of managing that file.
  claude-code = pkgs.symlinkJoin {
    inherit (pkgs.llm-agents.claude-code) name meta;
    paths = [ pkgs.llm-agents.claude-code ];
    nativeBuildInputs = [ pkgs.makeBinaryWrapper ];
    postBuild = ''
      wrapProgram $out/bin/claude --set-default CLAUDE_CODE_DISABLE_AUTO_MEMORY 1
    '';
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
      claude-code = {
        enable = lib.mkDefault true;
        package = lib.mkDefault claude-code;
      };
      codex.enable = lib.mkDefault true;
      pi.enable = lib.mkDefault true;
    };
  };
}
