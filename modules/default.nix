{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.agents;
  programs = {
    antigravity-cli = {
      name = "Antigravity CLI";
      instructions = ".gemini/GEMINI.md";
    };
    claude-code = {
      name = "Claude Code";
      instructions = ".claude/CLAUDE.md";
    };
    codex = {
      name = "Codex";
      instructions = ".codex/AGENTS.md";
      # Codex warns if bwrap is not in PATH, although it bundles a copy.
      extraPackages = lib.optional pkgs.stdenv.hostPlatform.isLinux pkgs.bubblewrap;
    };
    pi = {
      name = "Pi";
      instructions = ".pi/agent/AGENTS.md";
    };
  };

  text = lib.concatStringsSep "\n" (
    lib.filter (s: s != "") [
      cfg.instructions
      cfg.extraInstructions
    ]
  );
  instructionsFile = pkgs.writeText "AGENTS.md" text;

  # Leave room for local entries alongside the managed ones.
  linkEntries =
    source: target:
    lib.mkIf (source != null) (
      lib.mapAttrs' (name: _: lib.nameValuePair "${target}/${name}" { source = source + "/${name}"; }) (
        builtins.readDir source
      )
    );

  programModule =
    key: program:
    let
      agent = cfg.programs.${key};
    in
    {
      options.agents.programs.${key} = {
        enable = lib.mkEnableOption program.name;
        package = lib.mkPackageOption pkgs [ "llm-agents" key ] { };
      };

      config = lib.mkIf agent.enable {
        packages = [ agent.package ] ++ (program.extraPackages or [ ]);
        files.${program.instructions} = lib.mkIf (text != "") { source = instructionsFile; };
      };
    };
in
{
  _class = "hjem";
  imports = [ (import ./pi.nix linkEntries) ] ++ lib.mapAttrsToList programModule programs;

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
    skills = lib.mkOption {
      type = lib.types.nullOr lib.types.path;
      default = null;
      description = "Directory of skills to link individually into ~/.agents/skills and, for Claude Code, ~/.claude/skills.";
    };
  };

  config.files = lib.mkMerge [
    (linkEntries cfg.skills ".agents/skills")
    (lib.mkIf cfg.programs.claude-code.enable (linkEntries cfg.skills ".claude/skills"))
  ];
}
