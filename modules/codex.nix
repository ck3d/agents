{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.agents.programs.codex;
  inherit (config.agents) instructionsFile;
in
{
  options.agents.programs.codex = {
    enable = lib.mkEnableOption "Codex";
    package = lib.mkPackageOption pkgs [ "llm-agents" "codex" ] { };
  };

  config = lib.mkIf cfg.enable {
    # Codex warns if bwrap is not in PATH, although it bundles a copy.
    packages = [ cfg.package ] ++ lib.optional pkgs.stdenv.hostPlatform.isLinux pkgs.bubblewrap;
    files.".codex/AGENTS.md" = lib.mkIf (instructionsFile != null) { source = instructionsFile; };
  };
}
