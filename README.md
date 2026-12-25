# agents

Skills and packages for my coding agents (Claude Code, Codex, Pi).

- With home-manager, import `homeModules.default`.
- Without it, run `hjem standalone switch --flake .` using
  `hjemConfigurations.<user>`.

Both link every directory in `skills/` to `~/.agents/skills` and
`~/.claude/skills`.

`grilling` and `handoff` are based on
[mattpocock/skills](https://github.com/mattpocock/skills), see their `LICENSE`.
