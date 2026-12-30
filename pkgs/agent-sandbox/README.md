# agent-sandbox

Runs Claude Code, Codex, Antigravity CLI, Pi or any other command in a sandbox: with bubblewrap and pasta on Linux and `sandbox-exec` on macOS.
It is meant for agents that you supervise and that work directly on your files.

```sh
cd ~/projects/example
agent-sandbox            # a shell, start the agents from there
agent-sandbox -- claude  # or start one directly
agent-sandbox --forward 3000 -- codex
```

`agent-sandbox --help` lists the options.
`pi-sandbox [pi arguments]` and `pi-sandbox exec <command>` still work and run Pi or a command in the same sandbox.

## What is visible inside

| | Linux | macOS |
| --- | --- | --- |
| Project | Writable, except for the Git configuration and hooks | Writable |
| `$HOME` | A separate home, shared by all projects | Your home, readable |
| State of the agents and `~/.cache` | In the separate home | Your own, writable |
| Skills, instructions, Pi settings, direnv permissions, `~/.config/nix` | Yours, read-only | Yours, only `~/.agents/skills` is read-only |
| Other files | Only `/etc`, `/nix` and what you share | Everything readable |
| `/tmp` | Private | That of the host |
| `/nix` | Read-only with `nix-daemon`, otherwise writable | Writable |
| Network | Internet, but neither LAN nor `localhost` of the host | Unrestricted |
| SSH agent | Only with `--ssh-agent` | Same, but only the variable is removed |

The project is the Git repository around the working directory, or only the working directory outside of a repository.
For a linked worktree, the Git directory of the main repository is writable, too.
The sandbox creates `.git/commondir` with the default value, as agents could otherwise use the file to replace the configuration.
Read-only paths of `--ro` can be inside the project.
The sandbox refuses to start in your home, its parents and hidden directories that are not in a repository.

The environment is cleared except for the variables in `common.sh`.
`PATH` contains the agents and tools in `default.nix` and the Nix of the caller.
Project-specific tools come from the forwarded direnv state.

## First start on Linux

The separate home is `~/.local/state/agent-sandbox/home`.
Sign in to each agent once inside the sandbox.
Your logins outside are neither visible nor changed.
To start over, delete the directory.

Commit inside and push outside, as there are no Git credentials inside.
Commands that change the Git configuration only work outside, such as `git remote add` and setting an upstream.

## Limits

The sandbox limits the damage of mistakes and curious tools.
It does not make untrusted code safe:

- Agents can read their own logins and send them and the shared files to the Internet.
- Agents can change files that you later run outside, such as `.envrc`, `flake.nix`, a `justfile` or scripts. Review the changes first, or run them inside.
- Agents can create a nested repository with its own Git configuration. Git then runs commands from it outside, even for `git status` in the project.
  `git config --global diff.ignoreSubmodules dirty` prevents this for `git status` and `git diff`, but not for `git add -A`.
- In a directory without a repository, agents can create one with their own hooks.
- Agents can damage the repository and place files of a bare one in the project, whose configuration Git would then read.
  `git config --global safe.bareRepository explicit` prevents this.
- The protection of Git covers its usual files. If in doubt, run `git status` and `git diff` inside, too.
- The Nix daemon runs outside. Fixed-output builds have its network access, including the LAN, and all store paths are readable.
- With `--host-net`, abstract sockets such as that of X11 are reachable.
- The kernel is shared.

## Test changes

Building the package runs shellcheck on the wrapper of that platform.
Run the checks on each affected platform: `common.sh` affects both, `linux.sh` and `darwin.sh` only one.

```sh
nix build .#agent-sandbox
pkgs/agent-sandbox/verify.sh result/bin/agent-sandbox
```

On Linux, `nix flake check` also runs `verify.sh` and tests of the network in VMs, which need KVM.

`verify.sh` needs curl, direnv, git and openssh on `PATH`.
Adjust it when the environment or the mounts change on purpose.
`mount` is not available inside, use `cat /proc/self/mountinfo`.

## macOS profile

Apple marks `sandbox-exec` as deprecated, but still ships it.
Learned by trial:

- The last matching rule wins.
- Rules only match physical paths, and symlinks in a rule are not resolved.
  A rule for `/tmp` instead of `/private/tmp` silently never matches, hence `readlink -f`.
- `(target self)` works, `(target same-process)` is unbound since macOS 26.
- `/dev` is needed for `/dev/null`, `/dev/urandom`, `/dev/tty` and `/dev/fd/*`.
- The Keychain is unreachable for Node.js, curl and OpenSSL, so the wrapper sets a CA bundle.

## Rejected alternatives

- App Sandbox: requires entitlements and code signing.
- No sandbox on macOS, or a switch to disable it: a gap or a second code path to maintain.
- `/usr/bin` and `/bin` on `PATH` on macOS: impure. `open` and `pbcopy` are therefore missing.
- Another path for `HOME` on Linux: breaks absolute symlinks and paths. So the separate home is mounted at the real path.
- A home per project: agents such as Codex rotate their refresh tokens, so copies of a login invalidate each other.
- Packet filter instead of routing rules: needs nftables in the network namespace, for the same result.
- Tools from `stdenv.initialPath`: `PATH` would change silently with nixpkgs.
