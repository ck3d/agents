---
name: linux-sandbox-verify
description: Verify the pi-sandbox wrapper after code changes. Use when modifying files in pkgs/pi-sandbox, after bwrap or sandbox-related changes, or when the pi-sandbox package fails to build/run.
---

# Sandbox Verification

Building the package runs shellcheck on the wrapper of that platform. The
checks need no LLM and have to be run on each platform that is affected:
`common.sh` affects both, `linux.sh` and `darwin.sh` only one.

```bash
nix build .#pi-sandbox
pkgs/pi-sandbox/verify.sh result/bin/pi-sandbox   # isolation
result/bin/pi-sandbox healthcheck                 # git, nix, network, ssh agent
```

- `verify.sh` needs direnv, git and openssh on `PATH`.
- `healthcheck` needs a git repository as working directory and an ssh agent
  with at least one key.
- Inspect the sandbox with `pi-sandbox exec <command>`, e.g.
  `pi-sandbox exec env`. Never use `pi-sandbox '<command>'`: pi sends
  positional arguments to the model.
- `mount` is not available inside, use `cat /proc/self/mountinfo`.
- When the environment or the mounts change on purpose, adjust `verify.sh`.
