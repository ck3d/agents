# Hjem module with the agents, their skills, instructions and Pi configuration.
# Expects the packages of overlays.default.
{
  config,
  lib,
  pkgs,
  ...
}:
let
  instructions = pkgs.writeText "AGENTS.md" (
    lib.concatStringsSep "\n" (
      [ (builtins.readFile ./AGENTS.global.md) ]
      ++ lib.optional (config.agents.extraInstructions != "") config.agents.extraInstructions
    )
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
      # Link each skill on its own, as Orca and the agents add skills next to them.
      // lib.listToAttrs (
        lib.mapCartesianProduct
          ({ dir, name }: lib.nameValuePair "${dir}/skills/${name}" { source = "${./skills + "/${name}"}"; })
          {
            dir = [
              ".agents"
              ".claude"
            ];
            name = lib.attrNames (builtins.readDir ./skills);
          }
      );
  };
}
