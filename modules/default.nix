{ lib, ... }:
{
  _class = "hjem";
  imports = [
    ./resources.nix
    ./antigravity-cli.nix
    ./claude-code.nix
    ./codex.nix
    ../pi
  ];

  _module.args.agentsLib.files = import ../lib/files.nix { inherit lib; };
}
