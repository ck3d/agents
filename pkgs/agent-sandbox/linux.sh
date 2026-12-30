# The root is an empty tmpfs: only what is mounted below exists. Host paths
# keep their location, so $HOME is the real path with the home of the sandbox in it.

# Shared by the sandboxes of all projects, but never used outside of them.
# Otherwise, a hook or cache entry added inside would take effect outside.
box_home="${XDG_STATE_HOME:-$HOME/.local/state}/agent-sandbox/home"
[ -d "$box_home" ] || mkdir -p "$box_home/.cache"
chmod 0700 "$box_home"
box_home="$(readlink -f "$box_home")"

# With nix-daemon, nix needs no direct write access to /nix.
if [ -S /nix/var/nix/daemon-socket/socket ]; then
  mounts=(--ro-bind /nix /nix)
else
  mounts=(--bind /nix /nix)
fi

# Some agents spawn shell commands via the fixed path /bin/sh, and scripts use
# /usr/bin/env.
mounts+=(
  --dev /dev
  --proc /proc
  --ro-bind /etc /etc
  --tmpfs /tmp
  --tmpfs /bin
  --symlink "$bash" /bin/sh
  --symlink "$env_bin" /usr/bin/env
)

# Never mount /run as a whole: even read-only, it would allow connecting to
# host sockets such as /run/docker.sock.
mounts+=(--ro-bind-try /run/current-system /run/current-system)
resolv_conf="$(readlink -f /etc/resolv.conf || true)"
if [ -z "$host_net" ]; then
  mounts+=(--ro-bind "$sandbox_resolv_conf" "${resolv_conf:-/etc/resolv.conf}")
else
  case "$resolv_conf" in
  /run/*) mounts+=(--ro-bind-try "$resolv_conf" "$resolv_conf") ;;
  esac
fi

# Has to come after the /tmp tmpfs, since the socket may be located there.
if [ -n "$ssh_agent" ]; then
  mounts+=(--bind "$SSH_AUTH_SOCK" "$SSH_AUTH_SOCK")
fi

mounts+=(--bind "$box_home" "$HOME")

# Configuration of the host that applies inside, too. Without its allow list,
# direnv refuses to load any .envrc. Read-only, so that nothing can be allowed
# from inside.
for file in \
  .agents/skills \
  .claude/CLAUDE.md .claude/skills \
  .codex/AGENTS.md \
  .gemini/GEMINI.md \
  .pi/agent/{AGENTS.md,settings.json,extensions} \
  .config/nix \
  .local/share/direnv/allow; do
  [ -e "$HOME/$file" ] || continue
  mounts+=(--ro-bind "$HOME/$file" "$HOME/$file")
  # They may contain symlinks into a dotfiles repo; mount their targets.
  while IFS= read -r link; do
    target="$(readlink -f "$link" || true)"
    case "$target" in
    "$HOME/$file"/*) ;;
    "$HOME"/*) mounts+=(--ro-bind-try "$target" "$target") ;;
    esac
  done < <(find -H "$HOME/$file" -type l 2>/dev/null)
done

# Git runs commands from the hooks and the configuration, also outside of the
# sandbox. Mounting a directory on itself keeps agents from replacing it.
protect_git_dir() {
  local dir="$1" file worktree files
  for file in "$dir"/{commondir,config,config.worktree,hooks,modules,worktrees}; do
    [ ! -L "$file" ] || die "$file is a symlink, which is not supported"
  done
  files=("$dir"/{commondir,config,hooks,modules})
  if [ -z "$dry_run" ]; then
    mkdir -p "$dir/hooks"
    # Git reads the configuration from the directory named there. Without the
    # file, agents could create it. This value is the default.
    [ -e "$dir/commondir" ] || echo . >"$dir/commondir"
  fi
  mounts+=(--bind "$dir" "$dir")
  [ ! -d "$dir/worktrees" ] || mounts+=(--bind "$dir/worktrees" "$dir/worktrees")
  for worktree in "$dir" "$dir"/worktrees/*; do
    [ -d "$worktree" ] && [ ! -L "$worktree" ] || continue
    if [ "$worktree" != "$dir" ]; then
      mounts+=(--bind "$worktree" "$worktree")
      files+=("$worktree"/{commondir,gitdir})
    fi
    # Git only reads this file with the extension.
    if [ -z "$dry_run" ] && [ ! -e "$worktree/config.worktree" ] &&
      [ "$(git config --file "$dir/config" --type=bool --get extensions.worktreeConfig)" = true ]; then
      touch "$worktree/config.worktree"
    fi
    files+=("$worktree/config.worktree")
  done
  for file in "${files[@]}"; do
    [ ! -L "$file" ] || die "$file is a symlink, which is not supported"
    [ ! -e "$file" ] || mounts+=(--ro-bind "$file" "$file")
  done
}

share_writable() {
  local dir="$1" git_dir
  case "$box_home/" in
  "$dir"/*) die "refusing to share $dir, as it contains the home of the sandbox" ;;
  esac
  case "$dir/" in
  "$box_home"/*) die "refusing to share $dir, as it belongs to the sandbox" ;;
  esac
  mounts+=(--bind "$dir" "$dir")
  [ ! -L "$dir/.git" ] || die "$dir/.git is a symlink, which is not supported"
  if [ -d "$dir/.git" ]; then
    protect_git_dir "$dir/.git"
  elif [ -f "$dir/.git" ]; then
    # A linked worktree needs the Git directory of its main repository. Agents may
    # have written this file, so only trust it if the repository links back.
    mounts+=(--ro-bind "$dir/.git" "$dir/.git")
    git_dir="$(sed -n 's/^gitdir: //p' "$dir/.git")"
    [[ "$git_dir" = /* ]] || git_dir="$dir/$git_dir"
    git_dir="$(readlink -f "$git_dir" || true)"
    if [[ "$git_dir" = */worktrees/* ]] && [ -f "$git_dir/gitdir" ] &&
      [ "$(cd "$git_dir" && readlink -f "$(cat gitdir)")" = "$dir/.git" ]; then
      protect_git_dir "${git_dir%/worktrees/*}"
    elif [[ "$git_dir" = "$dir"/* ]] && [ -d "$git_dir" ]; then
      protect_git_dir "$git_dir"
    else
      echo "agent-sandbox: $dir is not a linked worktree, so Git may not work" >&2
    fi
  elif is_bare_repo "$dir"; then
    protect_git_dir "$dir"
  fi
}

declare -A shares=(["$project"]=rw)
for extra in "${rw[@]}"; do
  check_path "$extra"
  shares["$path"]=rw
done
for extra in "${ro[@]}"; do
  check_path "$extra"
  shares["$path"]=ro
done
# Sorted, so that a directory never hides the mounts below it.
while IFS= read -r -d "" path; do
  if [ "${shares["$path"]}" = ro ]; then
    mounts+=(--ro-bind "$path" "$path")
  else
    share_writable "$path"
  fi
done < <(printf '%s\0' "${!shares[@]}" | LC_ALL=C sort -z)
mounts+=(--chdir "$cwd")

flags=(
  --die-with-parent
  # Also when started by the root user of the namespace of pasta.
  --unshare-user
  --uid "$(id -u)"
  --gid "$(id -g)"
  --cap-drop ALL
  --unshare-pid
  --unshare-ipc
  --unshare-uts
  --unshare-cgroup-try
)
# Without a new session, programs could type into the terminal on old kernels.
# With one, the shell has no job control.
if [ "$(cat /proc/sys/dev/tty/legacy_tiocsti 2>/dev/null)" != 0 ]; then
  flags+=(--new-session)
fi

sandbox=("$env_bin" -i "${env[@]}" "$bwrap" "${flags[@]}" "${mounts[@]}" -- "${cmd[@]}")
if [ -n "$host_net" ]; then
  run "${sandbox[@]}"
fi

# Networks that the host reaches without a gateway, such as the global IPv6 prefix
# of the LAN and VPNs. pasta copies only the routes of one interface.
attached=()
for family in -4 -6; do
  while read -r net route; do
    if [[ $net =~ ^[0-9a-f:.]+(/[0-9]+)?$ && $route != *"via "* ]]; then
      attached+=("$net")
    fi
  done < <("$ip" "$family" route show 2>/dev/null)
done

# Runs in the network namespace, before bwrap drops the right to change it.
# pasta would also connect to the LAN, so reject these destinations by rules. They do
# not affect the way to the gateway.
# shellcheck disable=SC2016
setup='
  set -euo pipefail
  ip=$1 dns=$2 count=$3
  shift 3
  for net in "$dns" "${@:1:count}"; do
    family=-4
    [[ $net != *:* ]] || family=-6
    [[ $family = -4 || -e /proc/net/if_inet6 ]] || continue
    "$ip" $family rule add pref 10 to "$net" lookup main
  done
  shift "$count"
  count=$1
  shift
  declare -A rejected
  reject() {
    # The kernel may have IPv6 disabled.
    [[ $1 = -4 || -e /proc/net/if_inet6 ]] || return 0
    # Several routes may lead to the same network.
    [[ -z ${rejected[$2]:-} ]] || return 0
    rejected[$2]=1
    "$ip" "$1" rule add pref 20 to "$2" unreachable
  }
  for net in 10.0.0.0/8 100.64.0.0/10 169.254.0.0/16 172.16.0.0/12 192.168.0.0/16 224.0.0.0/4 240.0.0.0/4; do
    reject -4 "$net"
  done
  for net in fc00::/7 fec0::/10 fe80::/10 ff00::/8; do
    reject -6 "$net"
  done
  for net in "${@:1:count}"; do
    family=-4
    [[ $net != *:* ]] || family=-6
    reject $family "$net"
  done
  shift "$count"
  exec "$@"
'
if [ -n "$forward" ]; then
  ports=(-t "127.0.0.1/$forward" --host-lo-to-ns-lo)
else
  ports=(-t none)
fi
# Ctrl+C is for the command and must not stop pasta.
run "$env_bin" --ignore-signal=INT,QUIT \
  "$pasta" --config-net --quiet --no-map-gw --dns-forward "$sandbox_dns" \
  "${ports[@]}" -u none -T none -U none -- \
  "$env_bin" --default-signal=INT,QUIT \
  "$bash" --norc -c "$setup" -- "$ip" "$sandbox_dns" "${#allow_net[@]}" "${allow_net[@]}" \
  "${#attached[@]}" "${attached[@]}" \
  "${sandbox[@]}"
