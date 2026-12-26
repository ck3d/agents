# pi-sandbox healthcheck — pre-flight capability checks run inside the sandbox.
# All checks must pass.  Exit 0 on success, exit 1 on any failure.
# This script runs INSIDE the sandbox — it has direct access to the
# sandboxed environment and does not need to shell out to pi-sandbox.

pass_count=0
fail_count=0

check_pass() {
  printf '[PASS] %s\n' "$1"
  pass_count=$((pass_count + 1))
}

check_fail() {
  printf '[FAIL] %s (%s)\n' "$1" "$2" >&2
  fail_count=$((fail_count + 1))
}

# ---------------------------------------------------------------
# 1. Git write — can we write objects into the current repo's
#    .git/objects?
# ---------------------------------------------------------------
if echo healthcheck | git hash-object -w --stdin >/dev/null 2>&1; then
  check_pass "git write"
else
  check_fail "git write" "hash-object -w failed (not a git repo or .git not writable)"
fi

# ---------------------------------------------------------------
# 2. nix build — can we build a trivial derivation?
#    Uses $BASH (the shell running this script) as the builder.
#    bash is in runtimeDeps and always available. storePath makes it an
#    input, otherwise it is missing in the build sandbox of nix.
# ---------------------------------------------------------------
if _nix_out="$(nix-build --no-out-link -E "
  derivation {
    name = \"pi-healthcheck-probe\";
    system = builtins.currentSystem;
    builder = builtins.storePath \"$BASH\";
    args = [\"-c\" \"echo ok > \$out\"];
  }
" 2>&1)"; then
  check_pass "nix build"
else
  check_fail "nix build" "$_nix_out"
fi

# ---------------------------------------------------------------
# 3. Network — can we reach the internet over HTTPS?
# ---------------------------------------------------------------
if _curl_out="$(curl -sSf --max-time 10 https://example.com 2>&1)"; then
  check_pass "network"
else
  check_fail "network" "$_curl_out"
fi

# ---------------------------------------------------------------
# 4. SSH agent — is ssh-add reachable and an agent running with
#    at least one key loaded?
# ---------------------------------------------------------------
if _ssh_out="$(ssh-add -l 2>&1)"; then
  check_pass "ssh agent"
else
  check_fail "ssh agent" "$_ssh_out"
fi

# ---------------------------------------------------------------
# Summary
# ---------------------------------------------------------------
printf '\n%d/%d passed\n' "$pass_count" "$((pass_count + fail_count))"

if [ "$fail_count" -gt 0 ]; then
  exit 1
fi