# Coding agents and what they need, shared by Home Manager and containers.
# Expects the packages of overlays.default.
pkgs:
pkgs.lib.optionals pkgs.stdenv.hostPlatform.isLinux [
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
]
