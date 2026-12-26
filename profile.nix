{ lib, pkgs, ... }:
let
  # Pi loads local packages from their path, so it installs nothing at runtime.
  # Install runtime dependencies at build time, leaving peer dependencies to Pi.
  pi-plugins = pkgs.importNpmLock.buildNodeModules {
    npmRoot = ./pi;
    inherit (pkgs) nodejs;
    derivationArgs.npmFlags = [
      "--legacy-peer-deps"
      "--ignore-scripts"
    ];
  };

  pi-simplify = pkgs.fetchzip {
    url = "https://registry.npmjs.org/pi-simplify/-/pi-simplify-0.2.3.tgz";
    hash = "sha256-uzGPAOjqmgsMNaoOy34c1wcWYlvzpoTwMzsyrYVNZM8=";
  };

  pi-review = pkgs.fetchFromGitHub {
    owner = "earendil-works";
    repo = "pi-review";
    rev = "f1de050504936046c0f85b21fec0e0a93ef394eb";
    hash = "sha256-bvdJjLudTd9YQF8ip30jIvi6MY3MAcw5GXVONx1DLuQ=";
  };

  settings = {
    # Never show the changelog. Pi can not store the version it has seen, as the
    # settings are read-only.
    lastChangelogVersion = "99.99.99";
    defaultProvider = "openrouter";
    defaultModel = "deepseek/deepseek-v4-flash-0731";
    defaultThinkingLevel = "high";
    theme = "light";
    enableInstallTelemetry = false;
    packages = [
      "${pi-simplify}"
      "${pi-review}"
      "${pi-plugins}/node_modules/@tintinweb/pi-subagents"
    ];
    hideThinkingBlock = false;
    enabledModels = [
      "openrouter/qwen/qwen3.7-plus"
      "openrouter/google/gemini-3.5-flash"
      "openrouter/google/gemini-3.1-pro-preview"
      "openrouter/deepseek/deepseek-v4.1-flash"
      "openrouter/deepseek/deepseek-v4-flash-0731"
    ];
  };
in
{
  packages = [ pkgs.nodejs ];
  agents = {
    instructions = lib.mkDefault (builtins.readFile ./AGENTS.global.md);
    skills = lib.mkDefault ./skills;
    programs = {
      antigravity-cli.enable = lib.mkDefault true;
      claude-code.enable = lib.mkDefault true;
      codex.enable = lib.mkDefault true;
      pi = {
        enable = lib.mkDefault true;
        extensions = lib.mkDefault ./pi/extensions;
        settings = lib.mapAttrs (_: lib.mkDefault) settings;
      };
    };
  };
}
