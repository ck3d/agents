# Hjem module with the agents, their skills, instructions and Pi configuration.
# Expects the packages of overlays.default.
{
  config,
  lib,
  pkgs,
  ...
}:
let
  inherit (config.agents) extraInstructions;
  instructions = pkgs.writeText "AGENTS.md" (
    builtins.readFile ./AGENTS.global.md
    + lib.optionalString (extraInstructions != "") "\n${extraInstructions}"
  );

  # Link entries individually so Orca and the agents can add their own alongside them.
  linkEntries =
    source: target:
    lib.mapAttrs' (name: _: lib.nameValuePair "${target}/${name}" { source = source + "/${name}"; }) (
      builtins.readDir source
    );
in
{
  imports = [ ./pi ];

  options.agents.extraInstructions = lib.mkOption {
    type = lib.types.lines;
    default = "";
    description = "Instructions for all agents that only apply to this environment.";
  };

  config = {
    packages =
      lib.optionals pkgs.stdenv.hostPlatform.isLinux [
        # Codex warns if bwrap is not in the PATH, although it bundles a copy.
        pkgs.bubblewrap
      ]
      ++ [
        pkgs.llm-agents.pi
        pkgs.llm-agents.claude-code
        pkgs.llm-agents.codex
        pkgs.llm-agents.antigravity-cli

        # used by the agents
        pkgs.nodejs
      ];

    files =
      lib.genAttrs
        [
          ".claude/CLAUDE.md"
          ".codex/AGENTS.md"
          ".gemini/GEMINI.md"
          ".pi/agent/AGENTS.md"
        ]
        (_: {
          source = instructions;
        })
      // linkEntries ./skills ".agents/skills"
      // linkEntries ./skills ".claude/skills"
      // linkEntries ./pi/extensions ".pi/agent/extensions";
  };
}
