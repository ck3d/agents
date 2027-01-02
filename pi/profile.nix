{ lib, pkgs, ... }:
let
  # Pi loads local packages from their path, so it installs nothing at runtime.
  # Install runtime dependencies at build time, leaving peer dependencies to Pi.
  pi-plugins = pkgs.importNpmLock.buildNodeModules {
    npmRoot = ./.;
    inherit (pkgs) nodejs;
    derivationArgs.npmFlags = [
      "--legacy-peer-deps"
      "--ignore-scripts"
    ];
  };

  pluginNames = lib.attrNames (lib.importJSON ./package.json).dependencies;

  settings = {
    # Never show the changelog. Pi can not store the version it has seen, as the
    # settings are read-only.
    lastChangelogVersion = "99.99.99";
    defaultProvider = "openrouter";
    defaultModel = "deepseek/deepseek-v4-flash-0731";
    defaultThinkingLevel = "high";
    theme = "light";
    enableInstallTelemetry = false;
    packages = map (name: "${pi-plugins}/node_modules/${name}") pluginNames;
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
    ".pi/agent/extensions/notify.ts".source = ./extensions/notify.ts;
  };
}
