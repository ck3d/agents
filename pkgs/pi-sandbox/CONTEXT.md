# pi-sandbox

Sandboxed runtime wrapper for pi across macOS and Linux. Provides hermetic
execution via bubblewrap (Linux) and sandbox-exec (Darwin), with a curated
baseline Unix toolbox on PATH and scoped write access to the host.

## Language

**Hermeticity**:
The degree to which a sandboxed process is isolated from the host. Measured in levels — H2 means clear environment + scoped writable paths. Per platform: Linux uses an empty namespace with only explicit mounts (no host root at all); Darwin allows full reads but denies all writes except to scoped paths.
_Avoid_: Isolation, confinement, jail

**RuntimeDeps**:
The Nix store paths of tools placed on PATH inside the sandboxed environment. Comprises a stdenv-derived baseline (bash, coreutils, findutils, diffutils, etc.) plus pi-specific additions (fd, rg, jq, python3, gitMinimal, curl, ps, …).
_Avoid_: dependencies, tools, binaries

**SBPL profile**:
A Seatbelt Profile Language text that declares allowed/denied sandbox operations for macOS `sandbox-exec`. Inline string generated per-invocation with runtime-interpolated paths.
_Avoid_: sandbox config, Apple sandbox, entitlements

**Exec**:
`pi-sandbox exec <command>` runs an arbitrary command instead of pi in the same sandbox. Used for inspection and by `verify.sh`.
_Avoid_: shell mode, debug mode

**Write scope**:
The set of filesystem paths the sandbox permits write access to. On Linux (multi-user Nix): `/dev`, CWD, `/tmp`, `~/.pi`, `~/.cache` (`/nix` is read-only when `nix-daemon` is present; `/run` is not mounted wholesale). On Darwin: `/nix`, `/dev`, CWD, `/tmp`, `~/.pi`, `~/.cache`.
_Avoid_: writable paths, allowed writes, rw paths

**bwrap**:
bubblewrap — the Linux unprivileged sandbox tool used by the pi wrapper for H2 hermeticity.
_Avoid_: bubblewrap, container, chroot

**sandbox-exec**:
macOS built-in sandbox tool that enforces an SBPL profile. Documented as deprecated by Apple but still present in every release for ~15 years.
_Avoid_: Apple sandbox, App Sandbox, Seatbelt

**Healthcheck**:
A pre-flight capability check run inside the sandbox before pi starts. Verifies git write access, nix build, network (HTTPS), and SSH agent reachability. All checks must pass; any failure exits non-zero.
_Avoid_: smoke test, self-test, diagnostic
