# Everything is readable, but only the paths below are writable. SBPL matches
# physical paths, so symlinks have to be resolved (/tmp is /private/tmp).
# See docs/adr/0001-darwin-pi-sandbox-sbpl.md.
profile="(version 1)
(deny default)
(allow process-exec)
(allow process-fork)
(allow signal (target self))
(allow mach-lookup)
(allow network*)
(allow file-read* (subpath \"/\"))
(allow file-write* (subpath \"/nix\"))
(allow file-write* (subpath \"/private/tmp\"))
(allow file-write* (subpath \"$(readlink -f "$HOME/.pi")\"))
(allow file-write* (subpath \"$(readlink -f "$HOME/.cache")\"))
(allow file-write* (subpath \"$(readlink -f "$(pwd)")\"))
(allow file-write* (subpath \"/dev\"))
(allow iokit-open)
(allow file-ioctl)
(allow sysctl-read)"

# The last matching rule wins: keep the skills shared by all agents read-only
# even if the working directory contains them.
if [ -d "$HOME/.agents/skills" ]; then
  profile+="
(deny file-write* (subpath \"$(readlink -f "$HOME/.agents/skills")\"))"
fi

# Neither Node.js nor curl/openssl can reach the Keychain from the sandbox.
env+=(NODE_EXTRA_CA_CERTS="$ca_bundle" SSL_CERT_FILE="$ca_bundle")

exec /usr/bin/sandbox-exec -p "$profile" \
  /usr/bin/env -i "${env[@]}" "${cmd[@]}"
