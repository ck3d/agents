{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.agents.programs.antigravity-cli;
  inherit (config.agents) instructionsFile;
in
{
  options.agents.programs.antigravity-cli = {
    enable = lib.mkEnableOption "Antigravity CLI";
    package = lib.mkPackageOption pkgs [ "llm-agents" "antigravity-cli" ] { };
  };

  config = lib.mkIf cfg.enable {
    packages = [ cfg.package ];
    files.".gemini/GEMINI.md" = lib.mkIf (instructionsFile != null) { source = instructionsFile; };
  };
}
