# pi-sandbox

Runs Pi in a sandbox: with bubblewrap on Linux and `sandbox-exec` on macOS.

```sh
pi-sandbox [pi arguments]
pi-sandbox exec <command> [arguments]   # any other command, e.g. to inspect the sandbox
```

Never use `pi-sandbox '<command>'`: Pi sends positional arguments to the model.

## What is visible inside

| | Linux | macOS |
| --- | --- | --- |
| Readable | Only the mounts in `linux.sh` | Everything |
| Writable | Working directory, `~/.pi`, `~/.cache`, `/dev`, private `/tmp` | Same, but the `/tmp` of the host, and `/nix` |
| `/nix` | Read-only with `nix-daemon`, otherwise writable | Writable |
| Always read-only | `~/.agents/skills` | `~/.agents/skills` |

The environment is cleared except for the variables in `common.sh`.
`PATH` contains the tools in `default.nix` and the Nix of the caller.
Project-specific tools come from the forwarded direnv state.

## Test changes

Building the package runs shellcheck on the wrapper of that platform.
Run the checks on each affected platform: `common.sh` affects both, `linux.sh` and `darwin.sh` only one.

```sh
nix build .#pi-sandbox
pkgs/pi-sandbox/verify.sh result/bin/pi-sandbox
```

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
- A synthetic `HOME` on Linux: no additional isolation, but breaks absolute symlinks and paths.
- Tools from `stdenv.initialPath`: `PATH` would change silently with nixpkgs.
