# Darwin pi sandbox via sandbox-exec SBPL

The `pi-sandbox` wrapper on Linux runs pi inside a bubblewrap sandbox (H2
hermeticity: `--clearenv`, empty namespace with explicit mounts only — no host
root, writes scoped to `/nix` + CWD + `/tmp` + `~/.pi` + `~/.cache` + `/dev`).
Darwin was previously a bare passthrough. We decided to bring Darwin to sandbox
parity using Apple's `sandbox-exec` with an inline SBPL profile, accepting the
"deprecated" risk. The design mirrors Linux H2 with the divergences below.

## Divergences from Linux

1. **Visibility of `$HOME`.** Both platforms keep the real `$HOME` path. On
   Linux only `~/.pi` and `~/.cache` are mounted there, plus read-only
   `~/.config/nix`, `~/.agents/skills`, the direnv allow list and the targets
   of symlinks in `~/.pi`. Darwin can read everything; write isolation is
   enforced by the SBPL deny-default policy.

2. **CA bundle set on Darwin.** Neither Node.js nor curl/openssl inside
   `sandbox-exec` can reach the macOS Keychain / system certificate store for
   TLS root CA validation. The wrapper points `NODE_EXTRA_CA_CERTS` and
   `SSL_CERT_FILE` at the Nix CA bundle so HTTPS succeeds. Linux uses the
   host's `/etc` (bind-mounted read-only), so no equivalent is needed.

Everything else, in particular the environment, is shared in `common.sh`.

## SBPL profile

```scheme
(version 1)
(deny default)
(allow process-exec)
(allow process-fork)
(allow signal (target self))
(allow mach-lookup)
(allow network*)
(allow file-read* (subpath "/"))
(allow file-write* (subpath "/nix"))
(allow file-write* (subpath "/private/tmp"))
(allow file-write* (subpath "$REAL_HOME_.pi"))
(allow file-write* (subpath "$REAL_HOME_.cache"))
(allow file-write* (subpath "$REAL_CWD"))
(allow file-write* (subpath "/dev"))
(allow iokit-open)
(allow file-ioctl)
(allow sysctl-read)
(deny file-write* (subpath "$REAL_HOME_.agents/skills")) ; if it exists
```

The last matching rule wins, so the final `deny` keeps the skills read-only even
if CWD contains them.

Key SBPL quirks discovered empirically:
- `/private/tmp` not `/tmp` — macOS `/tmp` is a symlink to `/private/tmp`; SBPL does not follow symlinks.
- Physical (realpath) paths in `subpath` rules — SBPL resolves syscall paths to their real path before matching against rules, but does **not** resolve the rule paths themselves. Any symlink in a rule path causes the rule to silently fail to match. This is the same issue as `/tmp` vs `/private/tmp`, generalised. In practice this matters for `~/.pi` (commonly a symlink into a dotfiles repo) and CWD (which may contain symlink components). The wrapper resolves all dynamic paths via `readlink -f` before embedding them in the profile.
- `(target self)` not `(target same-process)` — the latter is unbound on macOS 26+.
- `/dev` blanket — needed for `/dev/null`, `/dev/urandom`, `/dev/tty`, `/dev/fd/*`.

## Exec chain

`sandbox-exec` → `env -i` with the curated environment → `bash`, which
re-applies direnv → pi (or the command given to `pi-sandbox exec`).

`sandbox-exec` sits outermost, since it inherits the full outer env for
mach-lookup. On Linux `env -i` comes first and `bwrap` inherits its result.

## Rejected alternatives

- **App Sandbox (`com.apple.security.app-sandbox`)** — entitlement-based, requires code signing, inapplicable to a Nix wrapper.
- **Passthrough forever** — hermeticity gap between platforms with no upgrade path.
- **Synthetic HOME** — formerly used on Linux: `~/.pi` and `~/.cache` were
  mounted below `/tmp`. The root is empty anyway, so it added no isolation, but
  broke absolute symlinks and paths.
- **`PI_DEV_SHELL`** — formerly a file sourced before pi started. Project
  toolchains come from the forwarded direnv state instead.
- **macOS system paths (`/usr/bin:/bin`) on inner PATH** — breaks purity goal; `open`/`pbcopy` UX gap accepted.
- **Feature gate (`PI_SANDBOX`)** — adds a second code path to maintain; Linux is unconditional, so is Darwin.
