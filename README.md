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

## Use in other flakes

| Output | Content |
| --- | --- |
| `overlays.default` | `llm-agents`, `hjem`, `pi-sandbox` and `agents-manifest`, needed by the outputs below |
| `lib.agentPackages` | Function from `pkgs` to the agents and what they need, see `packages.nix` |
| `homeModules.default` | Home Manager module: installs the agents and `pi-sandbox`, links the skills |
| `packages.<system>.pi-sandbox` | Runs Pi in a sandbox, see [CONTEXT.md](pkgs/pi-sandbox/CONTEXT.md) |

`grilling` and `handoff` are based on
[mattpocock/skills](https://github.com/mattpocock/skills), see their `LICENSE`.
