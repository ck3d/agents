# agents

This repository is public. Never add secrets, host names, addresses or
details of private projects.

Add a skill when a workflow recurs across projects. Keep knowledge about a single
project in the repository of that project.

- A skill lives in `skills/<name>/SKILL.md`. Its frontmatter needs a `name` equal
  to the directory name and a `description` that says when to use it.
- Extend an existing skill instead of adding a similar one.
- For skills from others, add their `LICENSE` and name the source in `README.md`.
- Work in your own worktree and open a pull request. Never push to `master` and
  never merge, as every agent follows what is merged.
- Run `nix flake check` before you open the pull request.
