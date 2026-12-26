{ self, pkgs }:
let
  home = self.lib.mkHome {
    inherit pkgs;
    directory = "/home/test";
    modules = [ { agents.extraInstructions = "Extra instructions"; } ];
  };
in
{
  format = self.formatter.${pkgs.stdenv.hostPlatform.system}.check self;
  inherit (pkgs) pi-sandbox;
  packages = pkgs.buildEnv {
    name = "agent-packages";
    paths = home.packages;
    pathsToLink = [ "/bin" ];
  };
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
        sed "s|/home/test|$HOME|g" ${home.manifestFile} > manifest.json
        hjem activate --manifest manifest.json --state $PWD/state
        for file in .claude/CLAUDE.md .codex/AGENTS.md .gemini/GEMINI.md .pi/agent/AGENTS.md; do
          grep -q "^# Global instructions" ~/$file
          grep -q "^Extra instructions" ~/$file
        done
        for skill in ${./skills}/*; do
          test -f ~/.agents/skills/''${skill##*/}/SKILL.md
          test -f ~/.claude/skills/''${skill##*/}/SKILL.md
        done
        test -f ~/.pi/agent/extensions/notify.ts
        echo '{"type":"get_commands"}' | pi --offline --mode rpc > pi.log
        for command in simplify review; do
          jq -e --arg name $command 'select(.command == "get_commands") | .data.commands[] | select(.name == $name)' pi.log
        done
        touch $out
      '';
}
