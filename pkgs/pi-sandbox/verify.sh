#!/usr/bin/env bash
# Checks the isolation of pi-sandbox from the outside; no LLM involved.
# Usage: verify.sh [path to pi-sandbox]
set -uo pipefail

# absolute, since the checks run in another directory
if ! sandbox="$(command -v "${1:-pi-sandbox}")"; then
  echo "not found: ${1:-pi-sandbox}" >&2
  exit 1
fi
[[ "$sandbox" = /* ]] || sandbox="$PWD/$sandbox"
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
inside() { "$sandbox" exec bash --norc -c "$@" 2>/dev/null; }

mkdir -p "$HOME/.pi" "$HOME/.cache"
scratch="$(mktemp -d /tmp/pi-sandbox-verify.XXXXXX)"
outside="$(mktemp "$HOME/.pi-sandbox-verify.XXXXXX")"
link="$HOME/.pi/verify-link.$$"
direnv_allow="$HOME/.local/share/direnv/allow"
agent_pid=
cleanup() {
  cd / || return
  [ -z "$agent_pid" ] || kill "$agent_pid"
  rm -rf "$scratch" "$outside" "$link"
  # "direnv deny" would leave an entry in the deny list
  grep -rlF "$scratch/" "$direnv_allow" 2>/dev/null | while IFS= read -r f; do rm "$f"; done
}
trap cleanup EXIT
mkdir "$scratch/cwd"
touch "$scratch/other"
cd "$scratch/cwd" || exit 1
git init -q .
git config user.name "Repo Local"

# command line
ok "pi starts" "$sandbox" --version
# the negative checks below would pass without a working sandbox
[ "$failed" -eq 0 ] || exit 1
"$sandbox" exec 2>/dev/null
ok "exec without command is a usage error" [ $? -eq 2 ]
"$sandbox" exec bash -c 'exit 7'
ok "exec passes the exit code on" [ $? -eq 7 ]
ok "exec keeps arguments intact" [ "$("$sandbox" exec printf '%s|' 'a b' '' '*')" = 'a b||*|' ]

# environment
allowed='_|SHLVL|PWD|OLDPWD|HOME|PATH|TERM|LANG|SSH_AUTH_SOCK|NIX_PATH|DIRENV_[A-Z_]+|GIT_(AUTHOR|COMMITTER)_(NAME|EMAIL)|NODE_EXTRA_CA_CERTS|SSL_CERT_FILE|__CF_USER_TEXT_ENCODING'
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
  ok "/etc is not writable" not inside 'touch /etc/pi-sandbox-verify'
  inside 'echo changed >"$1"' -- "$outside"
  ok "direnv allow list is not writable" not inside 'touch ~/.local/share/direnv/allow/x'
  if [ -d "$HOME/.config/nix" ]; then
    ok "nix config is visible" inside 'test -d ~/.config/nix'
    ok "nix config is not writable" not inside 'touch ~/.config/nix/pi-sandbox-verify'
  fi
  if [ -d "$HOME/.agents/skills" ]; then
    ok "skills are readable" [ "$(inside 'cat ~/.agents/skills/*/SKILL.md' | cksum)" = \
      "$(cat "$HOME"/.agents/skills/*/SKILL.md 2>/dev/null | cksum)" ]
    write_skill='f=~/.agents/skills/pi-sandbox-verify; touch $f && rm $f'
    ok "skills are not writable" not inside "$write_skill"
    cd "$HOME" || exit 1
    ok "skills are not writable from HOME" not inside "$write_skill"
    cd "$scratch/cwd" || exit 1
  fi
  ok "files in HOME are not writable" [ ! -s "$outside" ]
}
ok "/bin/sh works" "$sandbox" exec /bin/sh -c 'exit 0'

# an agent socket below /tmp
eval "$(ssh-agent -a "$scratch/agent")" >/dev/null
agent_pid="$SSH_AGENT_PID"
"$sandbox" exec ssh-add -l >/dev/null 2>&1
ok "ssh agent is reachable" [ $? -eq 1 ] # 1: no identities, 2: no agent

# what an agent needs to work
ok "git objects are writable" inside 'echo x | git hash-object -w --stdin >/dev/null'
if command -v nix >/dev/null; then
  # storePath makes bash an input, otherwise it is missing in the build sandbox
  # shellcheck disable=SC2016
  ok "nix build works" inside 'nix-build --no-out-link -E "derivation {
    name = \"pi-sandbox-verify\";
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
  ok "files in HOME are not visible" not inside "test -e '$outside'"
  ln -s "$outside" "$link"
  ok "symlink targets of ~/.pi are readable" [ "$(inside "cat '$link'")" = content ]
  ok "symlink targets of ~/.pi are read-only" not inside "echo x >'$link'"
  ok "/tmp of the host is not visible" not inside "test -e '$scratch/other'"
  ok "/run is not mounted as a whole" not inside 'test -e /run/user || test -e /run/docker.sock'
  ok "own PID namespace" \
    [ "$("$sandbox" exec readlink /proc/self/ns/pid)" != "$(readlink /proc/self/ns/pid)" ]
fi

exit "$failed"
