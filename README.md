# agents

Skills, instructions and packages for my coding agents (Claude Code, Codex, Pi,
Antigravity).

Link every directory in `skills/` to `~/.agents/skills` and `~/.claude/skills`,
and `AGENTS.global.md` to the global instructions of each agent with [Hjem](https://github.com/feel-co/hjem):

```sh
nix run github:ck3d/agents#hjem -- standalone switch --impure \
  --flake github:ck3d/agents --flake-attr hjemConfigurations.default
```

The flake needs `--impure` to get your home directory. Hjem moves existing files to
`.backup-*`.

## Use in other flakes

| Output | Content |
| --- | --- |
| `overlays.default` | `llm-agents`, `hjem` and `pi-sandbox`, needed by the outputs below |
| `hjemModules.default` | Hjem module with the agents, skills, instructions and Pi configuration, see `hjem.nix` and `pi/` |
| `lib.mkHome` | Evaluates the Hjem module for `pkgs` and a home `directory`, returns `packages` and `manifestFile` |
| `homeModules.default` | Home Manager module: installs the agents and `pi-sandbox`, links the skills, instructions and Pi configuration |
| `packages.<system>.pi-sandbox` | Runs Pi in a sandbox, see [CONTEXT.md](pkgs/pi-sandbox/CONTEXT.md) |

Set `agents.extraInstructions` in the `modules` of `lib.mkHome` to add instructions
that only apply to one environment.

`grilling` and `handoff` are based on
[mattpocock/skills](https://github.com/mattpocock/skills), see their `LICENSE`.
