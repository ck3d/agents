# The root is an empty tmpfs: only what is mounted below exists. Host paths
# keep their location, so $HOME is the real path with almost nothing in it.

mkdir -p "$HOME/.pi" "$HOME/.cache"

# With nix-daemon, nix needs no direct write access to /nix.
if [ -S /nix/var/nix/daemon-socket/socket ]; then
  mounts=(--ro-bind /nix /nix)
else
  mounts=(--bind /nix /nix)
fi

# pi spawns shell commands via the fixed path /bin/sh.
mounts+=(
  --dev /dev
  --proc /proc
  --ro-bind /etc /etc
  --tmpfs /tmp
  --tmpfs /bin
  --symlink "$bash" /bin/sh
)

# Never mount /run as a whole: even read-only, it would allow connecting to
# host sockets such as /run/docker.sock.
mounts+=(--ro-bind-try /run/current-system /run/current-system)
resolv_conf="$(readlink -f /etc/resolv.conf || true)"
case "$resolv_conf" in
/run/*) mounts+=(--ro-bind-try "$resolv_conf" "$resolv_conf") ;;
esac

# Has to come after the /tmp tmpfs, since the socket may be located there.
if [ -S "${SSH_AUTH_SOCK:-}" ]; then
  mounts+=(--bind "$SSH_AUTH_SOCK" "$SSH_AUTH_SOCK")
fi

mounts+=(
  --bind "$HOME/.pi" "$HOME/.pi"
  --bind "$HOME/.cache" "$HOME/.cache"
  # read-only, since the nix outside of the sandbox uses it as well
  --ro-bind-try "$HOME/.config/nix" "$HOME/.config/nix"
)

# Without its allow list, direnv refuses to load any .envrc. Read-only, so that
# nothing can be allowed from inside.
direnv_allow="$HOME/.local/share/direnv/allow"
mounts+=(--ro-bind-try "$direnv_allow" "$direnv_allow")

# ~/.pi may contain symlinks into a dotfiles repo; mount their targets.
real_pi="$(readlink -f "$HOME/.pi")"
while IFS= read -r link; do
  target="$(readlink -f "$link" || true)"
  case "$target" in
  "$real_pi" | "$real_pi"/*) ;;
  "$HOME"/*) mounts+=(--ro-bind-try "$target" "$target") ;;
  esac
done < <(find "$real_pi" -type l 2>/dev/null)

# After the mounts above, so that the working directory is writable.
cwd="$(pwd)"
mounts+=(--bind "$cwd" "$cwd" --chdir "$cwd")

# Skills shared by all agents, mostly links into /nix/store. Last, so that they
# are read-only even if the working directory contains them.
mounts+=(--ro-bind-try "$HOME/.agents/skills" "$HOME/.agents/skills")

exec env -i "${env[@]}" "$bwrap" \
  --die-with-parent \
  --new-session \
  --unshare-pid \
  --unshare-ipc \
  --unshare-uts \
  --unshare-cgroup-try \
  "${mounts[@]}" \
  -- "${cmd[@]}"
