# agents

Skills and packages for my coding agents (Claude Code, Codex, Pi).

Link every directory in `skills/` to `~/.agents/skills` and `~/.claude/skills`
with [Hjem](https://github.com/feel-co/hjem):

```sh
nix run github:ck3d/agents#hjem -- standalone switch --impure \
  --flake github:ck3d/agents --flake-attr hjemConfigurations.default
```

Always pass `--impure`, also to `rollback`. Without it, Hjem does not expand `~`
and skips the links.

`grilling` and `handoff` are based on
[mattpocock/skills](https://github.com/mattpocock/skills), see their `LICENSE`.
