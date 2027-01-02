# agents

Shared profile for Claude Code, Codex, Pi and Antigravity CLI.
The [profile](profile.nix) installs the agents, Node.js and, on Linux, Bubblewrap.
It links [global instructions](AGENTS.global.md), the grilling and handoff skills from [mattpocock/skills](https://github.com/mattpocock/skills) and the [Pi configuration](pi/profile.nix).
Local skills and Pi extensions can coexist with these links.

The Claude Code wrapper sets the output style to Concise and disables auto memory by default.
Set `CLAUDE_CODE_DISABLE_AUTO_MEMORY=0` to enable it.

## Home Manager

Add `inputs.agents.url = "github:ck3d/agents";` to your flake and apply `agents.overlays.default` to the package set used by Home Manager.
The overlay provides `llm-agents`, `hjem` and `agent-sandbox`.

Import `agents.homeModules.default` in your Home Manager configuration.
It installs the profile and [agent-sandbox](pkgs/agent-sandbox/README.md) and activates the files with Hjem.
Hjem moves existing files to `.backup-*`.

## Custom activation

Use the same overlay and pass the resulting package set to `agents.lib.mkHome`.

```nix
agents.lib.mkHome {
  inherit pkgs;
  directory = "/home/alice";
  modules = [
    {
      agents.extraInstructions = "Use the local build cache.";
      files.".config/example.txt".text = "example";
    }
  ];
}
```

The result contains `packages` and `manifestFile`.
Install the packages in your environment and pass the manifest file to `hjem activate --manifest` with a state path via `--state`.

## Sandbox

Run Pi in the sandbox from a project directory with `agent-sandbox -- pi` or `nix run github:ck3d/agents#agent-sandbox -- -- pi`.
The sandbox also accepts other commands.

## Checks

Run `nix flake check` to build the profile, activate it in a temporary home and test Pi offline.
On Linux this also runs the sandbox VM tests.
