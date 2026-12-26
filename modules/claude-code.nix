{
  agentsLib,
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.agents.programs.claude-code;
  inherit (config.agents) instructionsFile skills;
in
{
  options.agents.programs.claude-code = {
    enable = lib.mkEnableOption "Claude Code";
    package = lib.mkPackageOption pkgs [ "llm-agents" "claude-code" ] { };
  };

  config = lib.mkIf cfg.enable {
    packages = [ cfg.package ];
    files = lib.mkMerge [
      { ".claude/CLAUDE.md" = lib.mkIf (instructionsFile != null) { source = instructionsFile; }; }
      (lib.mkIf (skills != null) (agentsLib.files.linkEntries skills ".claude/skills"))
    ];
  };
}
