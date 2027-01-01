{ self, pkgs }:
let
  inherit (pkgs) lib;
  directory = "/home/test";
  mkHome = args: self.lib.mkHome ({ inherit pkgs directory; } // args);
  mkBareHome =
    module:
    mkHome {
      profile = false;
      modules = [ module ];
    };
  home = mkHome {
    modules = [ { agents.extraInstructions = "Extra instructions"; } ];
  };
  empty = mkBareHome { };
  invalid = mkBareHome {
    agents.programs.pi = {
      enable = true;
      settings = [ ];
    };
  };
  minimal = mkBareHome {
    agents.programs.pi = {
      enable = true;
      package = pkgs.hello;
      settings = { };
    };
  };
  custom = mkHome {
    modules = [
      {
        agents.skills = {
          extra = ./pi/extensions;
          grilling = pkgs.emptyDirectory;
          handoff = null;
        };
        agents.programs = {
          claude-code.enable = false;
          codex.enable = false;
          pi.settings = {
            theme = "dark";
            enabledModels = [ "first" ];
          };
        };
      }
      { agents.programs.pi.settings.enabledModels = lib.mkAfter [ "second" ]; }
    ];
  };
  noSkills = mkHome {
    modules = [ { agents.skills = lib.mkForce { }; } ];
  };
  collision = mkBareHome {
    files.".config/test".text = "home";
    xdg.config.files.test.text = "xdg";
  };
  xdg = mkBareHome {
    files.".config/test".enable = false;
    xdg = {
      cache.files.test.text = "cache";
      config.files.test.text = "config";
      data.files.test.text = "data";
      state.directory = "${directory}/state";
      state.files.test.text = "state";
      state.files.skip.enable = false;
    };
  };
  targets = result: map (file: file.target) result.manifest.files;
  fileFor =
    target: result: lib.findSingle (file: file.target == target) null null result.manifest.files;
  piSettings = fileFor "${directory}/.pi/agent/settings.json" custom;
in
{
  format = self.formatter.${pkgs.stdenv.hostPlatform.system}.check self;
  inherit (pkgs) agent-sandbox pi-sandbox;
  packages = pkgs.buildEnv {
    name = "agent-packages";
    paths = home.packages;
    pathsToLink = [ "/bin" ];
    postBuild = ''
      grep -q CLAUDE_CODE_DISABLE_AUTO_MEMORY $out/bin/claude
      grep -Fq '"outputStyle":"Concise"' $out/bin/claude
    '';
  };
  modules =
    assert lib.all (pkg: lib.elem pkg home.packages) [
      pkgs.llm-agents.antigravity-cli
      pkgs.llm-agents.codex
      pkgs.llm-agents.pi
      pkgs.nodejs
    ];
    assert empty.packages == [ ] && empty.manifest.files == [ ];
    assert !(builtins.tryEval invalid.manifestFile.drvPath).success;
    assert !(builtins.tryEval collision.manifest.files).success;
    assert minimal.packages == [ pkgs.hello ] && minimal.manifest.files == [ ];
    assert
      targets xdg == map (dir: "${directory}/${dir}/test") [
        ".cache"
        ".config"
        ".local/share"
        "state"
      ];
    assert (fileFor "${directory}/.agents/skills/grilling" custom).source == pkgs.emptyDirectory;
    assert lib.elem "${directory}/.agents/skills/extra" (targets custom);
    assert !lib.elem "${directory}/.agents/skills/handoff" (targets custom);
    assert lib.all (
      target:
      !lib.hasPrefix "${directory}/.agents/skills/" target
      && !lib.hasPrefix "${directory}/.claude/skills/" target
    ) (targets noSkills);
    assert lib.all (
      target:
      !lib.hasPrefix "${directory}/.claude/" target && !lib.hasPrefix "${directory}/.codex/" target
    ) (targets custom);
    assert
      !pkgs.stdenv.hostPlatform.isLinux
      || (lib.elem pkgs.bubblewrap home.packages && !lib.elem pkgs.bubblewrap custom.packages);
    pkgs.runCommand "check-agent-modules" { } ''
      ${lib.getExe pkgs.jq} -e --slurpfile plugins ${./pi/package.json} '
        .theme == "dark" and .defaultProvider == "openrouter" and
        .enabledModels == ["first", "second"] and
        ([.packages[] | split("/node_modules/") | last] | sort) == ($plugins[0].dependencies | keys)
      ' ${piSettings.source}
      touch $out
    '';
  manifest =
    pkgs.runCommand "check-manifest"
      {
        nativeBuildInputs = [
          pkgs.hjem
          pkgs.jq
          pkgs.llm-agents.pi
        ];
      }
      ''
        export HOME=$PWD
        sed "s|${directory}|$HOME|g" ${home.manifestFile} > manifest.json
        mkdir -p .agents/skills/local .pi/agent/extensions
        touch .pi/agent/extensions/local.txt
        hjem activate --manifest manifest.json --state $PWD/state
        test -d .agents/skills/local
        test -f .pi/agent/extensions/local.txt
        for file in .claude/CLAUDE.md .codex/AGENTS.md .gemini/GEMINI.md .pi/agent/AGENTS.md; do
          grep -q "^# Global instructions" ~/$file
          grep -q "^Extra instructions" ~/$file
        done
        for skill in grilling handoff; do
          test -f ~/.agents/skills/$skill/SKILL.md
          test -f ~/.claude/skills/$skill/SKILL.md
        done
        test -f ~/.pi/agent/extensions/notify.ts
        jq -e '.theme == "light" and (.enabledModels | length > 0)' ~/.pi/agent/settings.json
        echo '{"type":"get_commands"}' | pi --offline --mode rpc > pi.log
        for command in simplify review agents; do
          jq -e --arg name $command 'select(.command == "get_commands") | .data.commands[] | select(.name == $name)' pi.log
        done
        touch $out
      '';
}
// lib.optionalAttrs pkgs.stdenv.hostPlatform.isLinux (
  lib.mapAttrs' (name: lib.nameValuePair "agent-sandbox-${name}") (
    import ./pkgs/agent-sandbox/test.nix {
      inherit pkgs;
      inherit (pkgs) testers;
    }
  )
)
