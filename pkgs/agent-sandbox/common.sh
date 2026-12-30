# Shared by both platforms: parse the options, decide what to share and run, and
# build the environment.

usage() {
  cat <<'EOF'
usage: agent-sandbox [options] [--] [command [args...]]

Runs a command, by default a shell, that can only write to the current project
and to a home of its own.

  --ro PATH        also share PATH read-only
  --rw PATH        also share PATH writable
  --forward PORTS  let the host reach these TCP ports on its localhost, e.g. 3000,8000-8010
  --allow-net NET  allow an address or network of the LAN, e.g. 192.168.1.10
  --host-net       use the network of the host, including localhost and the LAN
  --ssh-agent      let the agents use your SSH agent
  --dry-run        print the command instead of running it

See README.md for the differences on macOS.
EOF
}
die() {
  echo "agent-sandbox: $*" >&2
  exit 1
}

ro=() rw=() allow_net=() forward='' host_net='' ssh_agent='' dry_run=''
while [ $# -gt 0 ]; do
  case "$1" in
  --ro | --rw | --forward | --allow-net)
    [ $# -ge 2 ] || die "$1 needs an argument"
    case "$1" in
    --ro) ro+=("$2") ;;
    --rw) rw+=("$2") ;;
    --forward) forward="$2" ;;
    --allow-net) allow_net+=("$2") ;;
    esac
    shift
    ;;
  --host-net) host_net=1 ;;
  --ssh-agent) ssh_agent=1 ;;
  --dry-run) dry_run=1 ;;
  -h | --help)
    usage
    exit
    ;;
  --)
    shift
    break
    ;;
  -*)
    usage >&2
    exit 2
    ;;
  *) break ;;
  esac
  shift
done
[ -z "$forward" ] || [[ "$forward" =~ ^[0-9]+(-[0-9]+)?(,[0-9]+(-[0-9]+)?)*$ ]] ||
  die "invalid ports: $forward"
[ -z "$host_net" ] || [ -z "$forward" ] || die "--forward has no effect with --host-net"
[ $# -gt 0 ] || set -- "$bash"

# Set $path to the real path of a directory or file that may be shared.
check_path() {
  path="$(readlink -f "$1")" && [ -e "$path" ] || die "not found: $1"
  local home
  home="$(readlink -f "$HOME")"
  case "$home/" in
  "${path%/}/"*) die "refusing to share $path, as it contains your home" ;;
  esac
  case "$path/" in
  # They contain sockets and files of other programs.
  /tmp/ | /private/tmp/ | /var/tmp/ | /run/* | /dev/* | /proc/* | /sys/*)
    die "refusing to share $path"
    ;;
  esac
}

# The project is the repository around the working directory, or only the latter.
check_path .
cwd="$path"
project="$cwd"
toplevel="$(git rev-parse --show-toplevel 2>/dev/null || true)"
if [ -n "$toplevel" ] && [ "$(readlink -f "$toplevel")" != "$(readlink -f "$HOME")" ]; then
  check_path "$toplevel"
  project="$path"
else
  # For example ~/.ssh. Repositories are fine, they may contain dotfiles.
  case "$cwd" in
  "$(readlink -f "$HOME")"/.*) die "refusing to share $cwd, as it is hidden and not a repository" ;;
  esac
fi

# Runs inside the sandbox: re-apply the caller's direnv environment, then exec.
# shellcheck disable=SC2016
inner='
  if [ -n "${DIRENV_DIR:-}" ]; then
    eval "$(direnv export bash 2>/dev/null)" || true
  fi
  exec "$@"
'
# --norc: with a socket as stdin, bash -c would read bashrc and replace PATH.
cmd=("$bash" --norc -c "$inner" -- "$@")

# Use whatever nix the caller has installed.
path="$runtime_path"
nix_bin="$(readlink -f "$(command -v nix 2>/dev/null)" 2>/dev/null || true)"
if [ -x "$nix_bin" ]; then
  path="$(dirname "$nix_bin"):$path"
fi

# The complete environment inside the sandbox; nothing else leaks in.
env=(HOME="$HOME" PATH="$path" SHELL="$bash" AGENT_SANDBOX=1)
[ -z "$ssh_agent" ] || [ -S "${SSH_AUTH_SOCK:-}" ] || die "no SSH agent found"
for var in \
  TERM COLORTERM TERMINFO_DIRS LANG LOCALE_ARCHIVE NIX_PATH ${ssh_agent:+SSH_AUTH_SOCK} \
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

# Replace this shell with the given command.
run() {
  if [ -n "$dry_run" ]; then
    printf '%q ' "$@"
    echo
    exit
  fi
  exec "$@"
}
