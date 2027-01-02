{
  config,
  lib,
  pkgs,
  ...
}:
let
  mattpocock-skills = pkgs.fetchFromGitHub {
    owner = "mattpocock";
    repo = "skills";
    tag = "v1.3.2";
    hash = "sha256-ej0ATi0BWaAx+83dBwgCQxr9J2L2qEwKhUIeIRJ03Go=";
  };

  # Claude Code writes to settings.json, so keep profile settings in the wrapper.
  claude-code = pkgs.symlinkJoin {
    inherit (pkgs.llm-agents.claude-code) name meta;
    paths = [ pkgs.llm-agents.claude-code ];
    nativeBuildInputs = [ pkgs.makeBinaryWrapper ];
    postBuild = ''
      wrapProgram $out/bin/claude \
        --set-default CLAUDE_CODE_DISABLE_AUTO_MEMORY 1 \
        --add-flag --settings \
        --add-flag '${builtins.toJSON { outputStyle = "Concise"; }}'
    '';
  };

  skills = dir: {
    "${dir}/grilling".source = "${mattpocock-skills}/skills/productivity/grilling";
    "${dir}/handoff".source = "${mattpocock-skills}/skills/productivity/handoff";
  };

  instructions = pkgs.writeText "AGENTS.md" (
    builtins.readFile ./AGENTS.global.md
    + lib.optionalString (config.agents.extraInstructions != "") (
      "\n" + config.agents.extraInstructions
    )
  );
in
{
  imports = [ ./pi/profile.nix ];

  options.agents.extraInstructions = lib.mkOption {
    type = lib.types.lines;
    default = "";
    description = "Environment-specific instructions appended to the shared instructions.";
  };

  config = {
    packages = [
      pkgs.nodejs
      pkgs.llm-agents.antigravity-cli
      claude-code
      pkgs.llm-agents.codex
      pkgs.llm-agents.pi
    ]
    ++ lib.optional pkgs.stdenv.hostPlatform.isLinux pkgs.bubblewrap;

    files = {
      ".gemini/GEMINI.md".source = instructions;
      ".claude/CLAUDE.md".source = instructions;
      ".codex/AGENTS.md".source = instructions;
      ".pi/agent/AGENTS.md".source = instructions;
    }
    // skills ".agents/skills"
    // skills ".claude/skills";
  };
}
