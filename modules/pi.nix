{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.agents.programs.pi;
  json = pkgs.formats.json { };
in
{
  options.agents.programs.pi = {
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
    files = lib.mkMerge [
      {
        ".pi/agent/settings.json" = lib.mkIf (cfg.settings != { }) {
          generator = json.generate "pi-settings.json";
          value = cfg.settings;
        };
      }
      # Leave room for local extensions alongside the managed ones.
      (lib.mkIf (cfg.extensions != null) (
        lib.mapAttrs' (
          name: _: lib.nameValuePair ".pi/agent/extensions/${name}" { source = cfg.extensions + "/${name}"; }
        ) (builtins.readDir cfg.extensions)
      ))
    ];
  };
}
