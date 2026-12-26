{
  lib,
  stdenv,
  writeShellApplication,

  # stdenv-derived baseline (bash already in function args)
  bash,
  bzip2,
  coreutils,
  diffutils,
  findutils,
  gawk,
  gnugrep,
  gnused,
  gnutar,
  gzip,
  patch,

  # pi-specific tools
  which,
  curl,
  direnv,
  fd,
  gitMinimal,
  jq,
  openssh,
  ps,
  python3,
  ripgrep,
  file,

  bubblewrap,
  cacert,

  llm-agents,
}:
let
  # stdenv-derived baseline. See https://nixos.org/manual/nixpkgs/stable/#sec-tools-of-stdenv
  # Patchelf deliberately excluded — build tool, not a pi runtime tool.
  runtimeDeps = [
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
  ]
  # pi-specific additions — not in stdenv, included because pi or
  # its agents invoke them directly.
  ++ [
    curl
    direnv
    fd
    gitMinimal
    jq
    openssh
    ps
    python3
    ripgrep
    which
    file
  ];

  inherit (stdenv.hostPlatform) isLinux;
in
writeShellApplication {
  name = "pi-sandbox";

  text = ''
    pi=${lib.getExe llm-agents.pi}
    bash=${lib.getExe bash}
    healthcheck=${./healthcheck.sh}
    runtime_path=${lib.makeBinPath runtimeDeps}
    ${
      if isLinux then
        "bwrap=${lib.getExe bubblewrap}"
      else
        "ca_bundle=${cacert}/etc/ssl/certs/ca-bundle.crt"
    }

    ${builtins.readFile ./common.sh}
    ${builtins.readFile (if isLinux then ./linux.sh else ./darwin.sh)}
  '';
}
