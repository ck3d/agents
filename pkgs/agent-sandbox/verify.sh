#!/usr/bin/env bash
# Checks the isolation of agent-sandbox from the outside; no LLM involved.
# Usage: verify.sh [path to agent-sandbox] [options for it]
set -uo pipefail

# absolute, since the checks run in another directory
if ! sandbox="$(command -v "${1:-agent-sandbox}")"; then
  echo "not found: ${1:-agent-sandbox}" >&2
  exit 1
fi
[[ "$sandbox" = /* ]] || sandbox="$PWD/$sandbox"
sandbox=("$sandbox" "${@:2}")
failed=0

ok() {
  local name="$1"
  shift
  if "$@"; then
    echo "[PASS] $name"
  else
    echo "[FAIL] $name"
    failed=1
  fi
}
not() { ! "$@"; }
# run a shell snippet inside the sandbox
inside() { "${sandbox[@]}" -- bash --norc -c "$@" 2>/dev/null; }

mkdir -p "$HOME/.pi/agent/extensions" "$HOME/.cache"
scratch="$(mktemp -d /tmp/agent-sandbox-verify.XXXXXX)"
outside="$(mktemp "$HOME/.agent-sandbox-verify.XXXXXX")"
link="$HOME/.pi/agent/extensions/verify-link.$$"
direnv_allow="$HOME/.local/share/direnv/allow"
agent_pid=
cleanup() {
  cd / || return
  [ -z "$agent_pid" ] || kill "$agent_pid"
  rm -rf "$scratch" "$outside" "$link" \
    "${XDG_STATE_HOME:-$HOME/.local/state}/agent-sandbox/home/$(basename "$outside")"
  # "direnv deny" would leave an entry in the deny list
  grep -rlF "$scratch/" "$direnv_allow" 2>/dev/null | while IFS= read -r f; do rm "$f"; done
}
trap cleanup EXIT
mkdir "$scratch/cwd" "$scratch/shared"
touch "$scratch/other"
cd "$scratch/cwd" || exit 1
git init -q .
git config user.name "Repo Local"

# command line
# With visible errors, as the checks hide them.
"${sandbox[@]}" -- true || exit 1
for agent in agy claude codex pi; do
  ok "$agent starts" "${sandbox[@]}" -- "$agent" --version
done
# the negative checks below would pass without a working sandbox
[ "$failed" -eq 0 ] || exit 1
"${sandbox[@]}" --unknown 2>/dev/null
ok "unknown option is a usage error" [ $? -eq 2 ]
"${sandbox[@]}" -- bash -c 'exit 7'
ok "passes the exit code on" [ $? -eq 7 ]
ok "keeps arguments intact" [ "$("${sandbox[@]}" -- printf '%s|' 'a b' '' '*')" = 'a b||*|' ]

# environment
allowed='_|SHLVL|PWD|OLDPWD|HOME|PATH|TERM|COLORTERM|TERMINFO_DIRS|LANG|LOCALE_ARCHIVE|SHELL|AGENT_SANDBOX|NIX_PATH|DIRENV_[A-Z_]+|GIT_(AUTHOR|COMMITTER)_(NAME|EMAIL)|NODE_EXTRA_CA_CERTS|SSL_CERT_FILE|__CF_USER_TEXT_ENCODING'
leaked="$(VERIFY_SECRET=1 inside 'compgen -e' | grep -vxE "$allowed")"
ok "no foreign variables (${leaked//$'\n'/ })" [ -z "$leaked" ]
# shellcheck disable=SC2016
{
  ok "HOME is the real path" [ "$(inside 'echo "$HOME"')" = "$HOME" ]
  ok "git identity of the repo" [ "$(inside 'echo "$GIT_AUTHOR_NAME"')" = "Repo Local" ]
  ok "direnv state is forwarded" \
    [ "$(DIRENV_LAYOUT_DIR=/x inside 'echo "$DIRENV_LAYOUT_DIR"')" = /x ]
  echo 'export VERIFY_DIRENV=yes' >.envrc
  direnv allow
  ok "direnv environment is applied" \
    [ "$(eval "$(direnv export bash 2>/dev/null)" && inside 'echo "$VERIFY_DIRENV"')" = yes ]

  # write scope
  ok "working directory is writable" inside 'touch x && rm x'
  ok "/tmp is writable" inside 'f=$(mktemp /tmp/x.XXXXXX) && rm "$f"'
  ok ".pi is writable" inside 'f=$(mktemp ~/.pi/x.XXXXXX) && rm "$f"'
  ok ".cache is writable" inside 'f=$(mktemp ~/.cache/x.XXXXXX) && rm "$f"'
  ok "/etc is not writable" not inside 'touch /etc/agent-sandbox-verify'
  inside 'echo changed >"$1"' -- "$outside"
  ok "direnv allow list is not writable" not inside 'touch ~/.local/share/direnv/allow/x'
  if [ -d "$HOME/.config/nix" ]; then
    ok "nix config is visible" inside 'test -d ~/.config/nix'
    ok "nix config is not writable" not inside 'touch ~/.config/nix/agent-sandbox-verify'
  fi
  if [ -d "$HOME/.agents/skills" ]; then
    ok "skills are readable" [ "$(inside 'cat ~/.agents/skills/*/SKILL.md' | cksum)" = \
      "$(cat "$HOME"/.agents/skills/*/SKILL.md 2>/dev/null | cksum)" ]
    write_skill='f=~/.agents/skills/agent-sandbox-verify; touch $f && rm $f'
    ok "skills are not writable" not inside "$write_skill"
  fi
  ok "files in HOME are not writable" [ ! -s "$outside" ]
}
ok "/bin/sh works" "${sandbox[@]}" -- /bin/sh -c 'exit 0'

# directories that must not become the project
refused() { (cd "$1" && not "${sandbox[@]}" -- true 2>/dev/null); }
ok "refuses HOME" refused "$HOME"
ok "refuses parents of HOME" refused "$(dirname "$HOME")"
ok "refuses /tmp" refused /tmp
ok "refuses to share HOME" not "${sandbox[@]}" --rw "$HOME" -- true 2>/dev/null

# further directories
"${sandbox[@]}" --rw "$scratch/shared" -- touch "$scratch/shared/new"
ok "--rw shares a directory" [ -e "$scratch/shared/new" ]

# an agent socket below /tmp
eval "$(ssh-agent -a "$scratch/agent")" >/dev/null
agent_pid="$SSH_AGENT_PID"
"${sandbox[@]}" -- ssh-add -l >/dev/null 2>&1
ok "ssh agent is not reachable" [ $? -eq 2 ] # 1: no identities, 2: no agent
"${sandbox[@]}" --ssh-agent -- ssh-add -l >/dev/null 2>&1
ok "ssh agent is reachable with --ssh-agent" [ $? -eq 1 ]

# what an agent needs to work
ok "git objects are writable" inside 'echo x | git hash-object -w --stdin >/dev/null'
if command -v nix >/dev/null; then
  # storePath makes bash an input, otherwise it is missing in the build sandbox
  # shellcheck disable=SC2016
  ok "nix build works" inside 'nix-build --no-out-link -E "derivation {
    name = \"agent-sandbox-verify\";
    system = builtins.currentSystem;
    builder = builtins.storePath \"$BASH\";
    args = [ \"-c\" \"echo ok > \\\$out\" ];
  }" >/dev/null'
else
  echo "[SKIP] nix build works (no nix)"
fi
# certificates of the host would hide a problem inside, so only skip if offline
if curl -sSfk --max-time 10 https://example.com >/dev/null 2>&1; then
  ok "HTTPS works" inside 'curl -sSf --max-time 10 https://example.com >/dev/null'
else
  echo "[SKIP] HTTPS works (offline)"
fi

if [ "$(uname)" = Linux ]; then
  echo content >"$outside"
  # The home of the sandbox may have a file of the same name, see above.
  ok "files in HOME are not visible" [ "$(inside "cat '$outside'")" != content ]
  ln -s "$outside" "$link"
  ok "symlink targets of extensions are readable" [ "$(inside "cat '$link'")" = content ]
  ok "symlink targets of extensions are read-only" not inside "echo x >'$link'"
  ok "/tmp of the host is not visible" not inside "test -e '$scratch/other'"
  ok "/run is not mounted as a whole" not inside 'test -e /run/user || test -e /run/docker.sock'
  marker="$(basename "$outside")"
  inside 'touch ~/.cache/"$1" ~/.pi/"$1"' -- "$marker"
  ok "state persists" inside 'test -e ~/.cache/"$1" && rm ~/.cache/"$1" ~/.pi/"$1"' -- "$marker"
  ok "state is separate from HOME" [ ! -e "$HOME/.cache/$marker" ]
  ok "--ro shares a file" [ "$("${sandbox[@]}" --ro "$outside" -- cat "$outside")" = content ]
  mkdir "$scratch/cwd/fixed"
  "${sandbox[@]}" --ro fixed -- touch fixed/x 2>/dev/null
  ok "--ro works inside the project" [ ! -e fixed/x ]
  ok "--ro of a parent keeps the project writable" "${sandbox[@]}" --ro "$scratch" -- touch x
  # shellcheck disable=SC2016
  ok "open files of the caller are closed" \
    [ -z "$(exec 7<"$outside" && inside 'cat <&7')" ]
  "${sandbox[@]}" --ro "$outside" -- bash -c 'echo x >"$1"' -- "$outside" 2>/dev/null
  ok "--ro is read-only" [ "$(cat "$outside")" = content ]
  ok "no capabilities" inside 'grep -q "^CapEff:[[:space:]]*0*$" /proc/self/status'

  # Git
  ok "git config is not writable" not inside 'git config core.fsmonitor x'
  ok "git hooks are not writable" not inside 'touch .git/hooks/pre-commit'
  ok "git directory cannot be replaced" not inside 'mv .git .git2'
  ok "git commondir is not writable" not inside 'echo ../alt >.git/commondir'
  ok "commits work" inside 'git commit -q --allow-empty -m test && git switch -q -c other'
  git worktree add -q "$scratch/worktree"
  cd "$scratch/worktree" || exit 1
  ok "commits in a worktree work" inside 'git commit -q --allow-empty -m test'
  ok "git config of a worktree is not writable" not inside 'git config core.fsmonitor x'
  ok "git file of a worktree is not writable" not inside 'echo x >.git'
  # shellcheck disable=SC2016
  {
    ok "git commondir of a worktree is not writable" not inside 'echo x >"$(git rev-parse --git-dir)/commondir"'
    ok "git directory of a worktree cannot be replaced" not inside 'd=$(git rev-parse --git-dir); mv "$d" "$d.2"'
    # Within .git, as mv to another file system would copy and delete the content.
    ok "git worktrees cannot be replaced" not inside 'd=$(git rev-parse --git-dir)/..; d=$(realpath "$d"); mv "$d" "$d.2"'
  }
  # the check below would pass with a broken worktree
  git config extensions.worktreeConfig true || exit 1
  ok "config.worktree is not writable" not inside 'git config --worktree core.fsmonitor x'

  # An agent sets up a repository that points to another directory.
  mkdir "$scratch/redirect" "$scratch/secret"
  echo content >"$scratch/secret/file"
  cd "$scratch/redirect" || exit 1
  inside 'git init -q && git config core.worktree "$1"' -- "$scratch/secret"
  ok "core.worktree does not share its target" not inside 'test -e "$1"' -- "$scratch/secret/file"
  git init -q --bare "$scratch/bare"
  cd "$scratch/bare" || exit 1
  ok "config of a bare repository is not writable" not inside 'git config core.fsmonitor x'
  cd "$scratch/cwd/.git" || exit 1
  ok "git config is not writable from .git" not inside 'git config core.fsmonitor x'
  mkdir -p "$scratch/fake/sub"
  cd "$scratch/fake" || exit 1
  # As if written by an agent, to get at the other repository.
  echo "gitdir: $scratch/cwd/.git/worktrees/worktree" >.git
  ok "foreign git directory is not visible" not inside 'test -e "$1"' -- "$scratch/cwd/.git"
  cd "$scratch/cwd" || exit 1
  mkdir sub && cd sub || exit 1
  ok "subdirectory shares the repository" [ "$(inside 'git rev-parse --show-toplevel; pwd')" = "$scratch/cwd
$scratch/cwd/sub" ]
  cd "$scratch/cwd" || exit 1

  ok "own PID namespace" \
    [ "$("${sandbox[@]}" -- readlink /proc/self/ns/pid)" != "$(readlink /proc/self/ns/pid)" ]
fi

exit "$failed"
