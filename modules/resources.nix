{
  agentsLib,
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.agents;
  text = lib.concatStringsSep "\n" (
    lib.filter (s: s != "") [
      cfg.instructions
      cfg.extraInstructions
    ]
  );
in
{
  options.agents = {
    instructions = lib.mkOption {
      type = lib.types.lines;
      default = "";
      description = "Shared instructions for enabled agents.";
    };
    extraInstructions = lib.mkOption {
      type = lib.types.lines;
      default = "";
      description = "Environment-specific instructions appended to agents.instructions.";
    };
    instructionsFile = lib.mkOption {
      internal = true;
      readOnly = true;
      type = lib.types.nullOr lib.types.package;
      default = if text == "" then null else pkgs.writeText "AGENTS.md" text;
    };
    skills = lib.mkOption {
      type = lib.types.nullOr lib.types.path;
      default = null;
      description = "Directory of skills to link individually into ~/.agents/skills and, for Claude Code, ~/.claude/skills.";
    };
  };

  config.files = lib.mkIf (cfg.skills != null) (
    agentsLib.files.linkEntries cfg.skills ".agents/skills"
  );
}
