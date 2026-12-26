# Shared by both platforms: decide what to run and build its environment.

case "${1:-}" in
healthcheck)
  cmd=("$bash" "$healthcheck")
  ;;
exec)
  shift
  if [ $# -eq 0 ]; then
    echo "usage: pi-sandbox exec <command> [args...]" >&2
    exit 2
  fi
  cmd=("$@")
  ;;
*)
  cmd=("$pi" "$@")
  ;;
esac

# Runs inside the sandbox: re-apply the caller's direnv environment, then exec.
# shellcheck disable=SC2016
inner='
  if [ -n "${DIRENV_DIR:-}" ]; then
    eval "$(direnv export bash 2>/dev/null)" || true
  fi
  exec "$@"
'
# --norc: with a socket as stdin, bash -c would read bashrc and replace PATH.
cmd=("$bash" --norc -c "$inner" -- "${cmd[@]}")

# Use whatever nix the caller has installed.
path="$runtime_path"
nix_bin="$(readlink -f "$(command -v nix 2>/dev/null)" 2>/dev/null || true)"
if [ -x "$nix_bin" ]; then
  path="$(dirname "$nix_bin"):$path"
fi

# The complete environment inside the sandbox; nothing else leaks in.
env=(HOME="$HOME" PATH="$path")
for var in \
  TERM LANG SSH_AUTH_SOCK NIX_PATH \
  DIRENV_DIR DIRENV_DIFF DIRENV_WATCHES DIRENV_LAYOUT_DIR; do
  if [ -n "${!var:-}" ]; then
    env+=("$var=${!var}")
  fi
done

# The git config is not visible in the Linux sandbox, so pass the identity on.
git_name="$(git config --get user.name 2>/dev/null || true)"
if [ -n "$git_name" ]; then
  env+=(GIT_AUTHOR_NAME="$git_name" GIT_COMMITTER_NAME="$git_name")
fi
git_email="$(git config --get user.email 2>/dev/null || true)"
if [ -n "$git_email" ]; then
  env+=(GIT_AUTHOR_EMAIL="$git_email" GIT_COMMITTER_EMAIL="$git_email")
fi
