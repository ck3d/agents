# Global instructions

- Prioritize Nix (`nix shell`, `nix search`, `nix build`) for packages, sources and build environments.
- A sandbox without `/dev/kvm` can still use KVM in builds of the Nix daemon.
- Prefer `fd` and `rg`, if installed, over `find` and `grep`.
- Ignore `.git` directories during searches and traversals.
- When generating documentation in formats where a single newline does not start a new paragraph (e.g., Markdown, Typst), start each sentence on a new line.
- When working in a Git repository managed by a Nix flake, add newly created files to Git.
