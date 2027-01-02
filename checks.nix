{ self, pkgs }:
let
  inherit (pkgs) lib;
  directory = "/home/test";
  home = self.lib.mkHome {
    inherit pkgs directory;
    modules = [
      {
        agents.extraInstructions = "Extra instructions";
        files.".pi/agent/example" = {
          text = "extra file";
          type = "copy";
          permissions = "0600";
          clobber = true;
        };
        xdg.state.directory = "${directory}/state-dir";
        xdg.state.files.example.text = "state";
        xdg.state.files.skip.enable = false;
      }
    ];
  };
  collision = self.lib.mkHome {
    inherit pkgs directory;
    modules = [
      {
        files.".config/test".text = "home";
        xdg.config.files.test.text = "xdg";
      }
    ];
  };
in
{
  format = self.formatter.${pkgs.stdenv.hostPlatform.system}.check self;
  inherit (pkgs) agent-sandbox;
  packages =
    assert lib.all (pkg: lib.elem pkg home.packages) [
      pkgs.llm-agents.antigravity-cli
      pkgs.llm-agents.codex
      pkgs.llm-agents.pi
      pkgs.nodejs
    ];
    assert !pkgs.stdenv.hostPlatform.isLinux || lib.elem pkgs.bubblewrap home.packages;
    pkgs.buildEnv {
      name = "agent-packages";
      paths = home.packages;
      pathsToLink = [ "/bin" ];
      postBuild = ''
        grep -q CLAUDE_CODE_DISABLE_AUTO_MEMORY $out/bin/claude
        grep -Fq '"outputStyle":"Concise"' $out/bin/claude
      '';
    };
  manifest =
    assert !(builtins.tryEval collision.manifestFile.drvPath).success;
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
        grep -qx state state-dir/example
        test ! -e state-dir/skip
        test ! -L .pi/agent/example
        grep -qx 'extra file' ~/.pi/agent/example
        jq -e --slurpfile plugins ${./pi/package.json} '
          .theme == "light" and .defaultProvider == "openrouter" and
          (.enabledModels | length > 0) and
          ([.packages[] | split("/node_modules/") | last] | sort) == ($plugins[0].dependencies | keys)
        ' ~/.pi/agent/settings.json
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
