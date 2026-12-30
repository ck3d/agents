{
  lib,
  pkgs,
  writeShellApplication,
  writeText,
  # Agents to provide inside.
  agents ? with pkgs.llm-agents; [
    antigravity-cli
    claude-code
    codex
    pi
  ],
}:
let
  # The PATH inside the sandbox.
  runtimeDeps =
    with pkgs;
    [
      # The tools of stdenv, listed explicitly to not change with nixpkgs.
      # Without patchelf, which is a build tool.
      bashInteractive
      bzip2
      coreutils
      diffutils
      findutils
      gawk
      gnugrep
      gnused
      gnutar
      gzip
      patch

      # Used by the agents.
      curl
      direnv
      fd
      file
      gitMinimal
      jq
      openssh
      ps
      python3
      ripgrep
      which
    ]
    # Codex warns if bwrap is not in PATH.
    ++ lib.optional isLinux bubblewrap
    ++ agents;

  inherit (pkgs.stdenv.hostPlatform) isLinux;

  # Answered by pasta on behalf of the resolver of the host.
  dns = "169.254.1.1";
in
writeShellApplication {
  name = "agent-sandbox";

  text = ''
    bash=${lib.getExe pkgs.bashInteractive}
    runtime_path=${lib.makeBinPath runtimeDeps}
    ${
      if isLinux then
        ''
          bwrap=${lib.getExe pkgs.bubblewrap}
          pasta=${lib.getExe' pkgs.passt "pasta"}
          ip=${lib.getExe' pkgs.iproute2 "ip"}
          env_bin=${lib.getExe' pkgs.coreutils "env"}
          sandbox_dns=${dns}
          sandbox_resolv_conf=${writeText "resolv.conf" "nameserver ${dns}\n"}
        ''
      else
        "ca_bundle=${pkgs.cacert}/etc/ssl/certs/ca-bundle.crt"
    }

    ${builtins.readFile ./common.sh}
    ${builtins.readFile (if isLinux then ./linux.sh else ./darwin.sh)}
  '';
}
