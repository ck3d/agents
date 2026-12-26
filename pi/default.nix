{
  agentsLib,
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.agents.programs.pi;
  inherit (config.agents) instructionsFile;
  json = pkgs.formats.json { };
in
{
  options.agents.programs.pi = {
    enable = lib.mkEnableOption "Pi";
    package = lib.mkPackageOption pkgs [ "llm-agents" "pi" ] { };
    settings = lib.mkOption {
      type = lib.types.attrsOf json.type;
      default = { };
      description = "JSON object for ~/.pi/agent/settings.json. An empty object leaves the file unmanaged.";
    };
    extensions = lib.mkOption {
      type = lib.types.nullOr lib.types.path;
      default = null;
      description = "Directory of extensions to link individually into ~/.pi/agent/extensions.";
    };
  };

  config = lib.mkIf cfg.enable {
    packages = [ cfg.package ];
    files = lib.mkMerge [
      {
        ".pi/agent/AGENTS.md" = lib.mkIf (instructionsFile != null) { source = instructionsFile; };
        ".pi/agent/settings.json" = lib.mkIf (cfg.settings != { }) {
          generator = json.generate "pi-settings.json";
          value = cfg.settings;
        };
      }
      (lib.mkIf (cfg.extensions != null) (
        agentsLib.files.linkEntries cfg.extensions ".pi/agent/extensions"
      ))
    ];
  };
}
