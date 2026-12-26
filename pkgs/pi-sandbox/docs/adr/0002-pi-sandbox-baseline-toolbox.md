# Pi sandbox ships a complete baseline Unix toolbox

The `pi-sandbox` wrapper used to ship a small set of hand-picked tools on
its inner PATH (`fd`, `ripgrep`, `jq`, `python3`, `curl`, `ps`, `gitMinimal`)
and rely on `PI_DEV_SHELL` to inject everything else. That made `PI_DEV_SHELL`
load-bearing: without it, the sandbox had no basic Unix toolbox (no
`coreutils`, no `findutils`, no `diffutils`, no `tar`, no `patch`, no `awk`),
so a pi user who never configured a dev shell was running in a degraded
environment. The invariant is now "the sandbox provides a complete, useful
baseline PATH regardless of `PI_DEV_SHELL`"; `PI_DEV_SHELL` is purely for
project-specific extras (toolchains, SDKs). The runtime is split into two
annotated sections — stdenv-derived baseline and pi-specific additions —
so each entry's reason for existing is legible when reading `default.nix`.

`PI_DEV_SHELL` has since been removed; project-specific extras come from the
forwarded direnv state. The baseline decision is unaffected.

## Considered options

- **Literal stdenv-following** — derive `runtimeDeps` from
  `stdenv.initialPath` at evaluation time. Rejected: the sandbox's PATH
  would drift silently with nixpkgs bumps, and the resulting set becomes
  unevaluable-by-reading — antithetical to the explicit-curation style
  used throughout this repo.
- **Curated-then-stable baseline** (chosen) — enumerate the stdenv-derived
  tools explicitly, mirroring stdenv's `initialPath`, in alphabetical
  order. Reviewable like any other dependency addition; stable across
  nixpkgs upgrades; easy to add or remove individual tools deliberately.
- **Include every stdenv tool without exception** — rejected: `patchelf`
  is in stdenv but is a build tool with no runtime call site inside a
  sandboxed pi; included on role, not on stdenv membership.

## Consequences

- `patchelf` is the single stdenv tool deliberately not shipped. The
  exclusion is recorded as a comment next to the stdenv section of
  `runtimeDeps` to stop future readers thinking it was an oversight.
- The CONTEXT.md glossary entry for *RuntimeDeps* records the structural
  shape (stdenv baseline + pi-specific additions) rather than enumerating
  the tool list, so the glossary stays stable as tools are added or
  removed in code.
