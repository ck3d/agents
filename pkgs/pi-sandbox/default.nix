# Pi in agent-sandbox. Kept for existing habits and scripts.
{
  lib,
  agent-sandbox,
  writeShellApplication,
}:
writeShellApplication {
  name = "pi-sandbox";
  text = ''
    if [ "''${1:-}" != exec ]; then
      exec ${lib.getExe agent-sandbox} -- pi "$@"
    fi
    shift
    if [ $# -eq 0 ]; then
      echo "usage: pi-sandbox exec <command> [args...]" >&2
      exit 2
    fi
    exec ${lib.getExe agent-sandbox} -- "$@"
  '';
}
