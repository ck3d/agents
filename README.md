# agents

Skills, instructions and packages for Claude Code, Codex, Pi and Antigravity CLI.

## Apply the default profile

Use [Hjem](https://github.com/feel-co/hjem) to link the shared skills, global instructions and Pi configuration:

```sh
nix run github:ck3d/agents#hjem -- standalone switch --impure \
  --flake github:ck3d/agents --flake-attr hjemConfigurations.default
```

The flake needs `--impure` to get your home directory and system.
Hjem moves existing files to `.backup-*`.
The CLI applies the manifest; it does not install the agent packages.

## Use in other flakes

Add `inputs.agents.url = "github:ck3d/agents";` and apply `agents.overlays.default` to your `pkgs` for `llm-agents`, `hjem`, `agent-sandbox` and `pi-sandbox`.

| Output | Content |
| --- | --- |
| `hjemModules.agents` | Hjem user module with no packages or files enabled by default |
| `hjemModules.default` | The same module plus [my profile](profile.nix): all four agents, Node.js, skills, instructions, Pi settings, plugins and extensions |
| `lib.mkHome` | Standalone evaluator returning `packages`, `manifest` and `manifestFile` |
| `homeModules.default` | Home Manager integration that installs the default profile, `agent-sandbox` and `pi-sandbox` and activates the manifest |
| `packages.<system>.agent-sandbox` | Runs the agents in a sandbox, see [its README](pkgs/agent-sandbox/README.md) |
| `packages.<system>.pi-sandbox` | Runs Pi in the same sandbox |

### Configure a Hjem user

Import one module in your Hjem user configuration, for example:

```nix
hjem.users.alice = {
  imports = [ agents.hjemModules.agents ];
  agents = {
    instructions = "Run the project tests before finishing.";
    skills.my-skill = ./skills/my-skill;
    programs = {
      codex.enable = true;
      pi = {
        enable = true;
        settings.theme = "dark";
        extensions = ./extensions;
      };
    };
  };
};
```

Each of `agents.programs.{antigravity-cli,claude-code,codex,pi}` has `enable` and `package` options.
Packages default to the corresponding `pkgs.llm-agents` entry.
The default profile wraps Claude Code to disable its auto memory; set `CLAUDE_CODE_DISABLE_AUTO_MEMORY=0` to enable it.
Codex also installs Bubblewrap on Linux.

Enabled agents share one instructions file.
Set `agents.instructions` to replace the profile text or `agents.extraInstructions` to append environment-specific lines.
Empty instructions leave the files unmanaged.
`agents.skills` is an attribute set mapping skill names to directories, linked into `~/.agents/skills` and, when Claude Code is enabled, `~/.claude/skills`.
The default profile includes `grilling` and `handoff` from [mattpocock/skills](https://github.com/mattpocock/skills).
Set an entry to `null` to disable a profile skill, or use `lib.mkForce { }` to clear all profile skills.
`agents.programs.pi.extensions` links each entry of a directory into `~/.pi/agent/extensions`; set it to `null` to opt out.
Local entries can coexist with these links.

`agents.programs.pi.settings` is a JSON object for `~/.pi/agent/settings.json`.
Each top-level key overrides its profile default independently, including list values.
Lists from multiple ordinary definitions merge; use `lib.mkAfter` to control ordering.
An empty result leaves the file unmanaged; use `lib.mkForce { }` to clear all profile settings.

### Evaluate without NixOS

```nix
agents.lib.mkHome {
  inherit pkgs;
  directory = "/home/alice";
  modules = [
    {
      agents.extraInstructions = "Use the local build cache.";
      agents.programs.pi.settings.theme = "dark";
      xdg.config.files."example.txt".text = "example";
    }
  ];
}
```

`profile` defaults to `true`; set `profile = false` to start with `hjemModules.agents` instead.
The adapter collects `packages`, `files` and `xdg.{cache,config,data,state}.files` from Hjem user modules.
It neither installs packages nor activates the manifest.

## Checks

`nix flake check` tests module defaults and overrides, builds the package environment and activates Hjem in a temporary build home to check the links and Pi commands offline.
