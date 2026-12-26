# Hjem module with the settings, packages and extensions of Pi.
{ lib, pkgs, ... }:
let
  # Pi loads local packages from their path, so it installs nothing at runtime.
  # Only works for packages without runtime dependencies.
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
  files = {
    ".pi/agent/settings.json".source = (pkgs.formats.json { }).generate "pi-settings.json" settings;
  }
  # Link each extension on its own, as Orca adds extensions next to them.
  // lib.mapAttrs' (
    name: _: lib.nameValuePair ".pi/agent/extensions/${name}" { source = ./extensions + "/${name}"; }
  ) (builtins.readDir ./extensions);
}
