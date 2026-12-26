{
  lib,
  pkgs,
  writeShellApplication,
}:
let
  # The PATH inside the sandbox.
  runtimeDeps = with pkgs; [
    # The tools of stdenv, listed explicitly to not change with nixpkgs.
    # Without patchelf, which is a build tool.
    bash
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

    # Used by pi or its agents.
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
  ];

  inherit (pkgs.stdenv.hostPlatform) isLinux;
in
writeShellApplication {
  name = "pi-sandbox";

  text = ''
    pi=${lib.getExe pkgs.llm-agents.pi}
    bash=${lib.getExe pkgs.bash}
    runtime_path=${lib.makeBinPath runtimeDeps}
    ${
      if isLinux then
        "bwrap=${lib.getExe pkgs.bubblewrap}"
      else
        "ca_bundle=${pkgs.cacert}/etc/ssl/certs/ca-bundle.crt"
    }

    ${builtins.readFile ./common.sh}
    ${builtins.readFile (if isLinux then ./linux.sh else ./darwin.sh)}
  '';
}
