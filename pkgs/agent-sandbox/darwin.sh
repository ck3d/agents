# Everything is readable, but only the paths below are writable. SBPL matches
# physical paths, so symlinks have to be resolved (/tmp is /private/tmp).
# See README.md. The options for the network and --ro have no effect.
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
(allow file-write* (subpath \"$project\"))
(allow file-write* (subpath \"/dev\"))
(allow iokit-open)
(allow file-ioctl)
(allow sysctl-read)"

# The state of the agents. Claude Code replaces ~/.claude.json with a temporary file
# next to it.
for dir in .cache .claude .codex .gemini .pi; do
  mkdir -p "$HOME/$dir"
  profile+="
(allow file-write* (subpath \"$(readlink -f "$HOME/$dir")\"))"
done
home_regex="$(readlink -f "$HOME" | sed 's/[^a-zA-Z0-9/_-]/[&]/g')"
profile+="
(allow file-write* (regex #\"^$home_regex/[.]claude[.]json\"))"

for extra in "${rw[@]}"; do
  check_path "$extra"
  profile+="
(allow file-write* (subpath \"$path\"))"
done

# The last matching rule wins: keep the skills shared by all agents read-only
# even if the working directory contains them.
if [ -d "$HOME/.agents/skills" ]; then
  profile+="
(deny file-write* (subpath \"$(readlink -f "$HOME/.agents/skills")\"))"
fi

# Neither Node.js nor curl/openssl can reach the Keychain from the sandbox.
env+=(NODE_EXTRA_CA_CERTS="$ca_bundle" SSL_CERT_FILE="$ca_bundle")

run /usr/bin/sandbox-exec -p "$profile" \
  /usr/bin/env -i "${env[@]}" "${cmd[@]}"
