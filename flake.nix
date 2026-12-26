{
  description = "Skills and packages for coding agents";

  inputs = {
    llm-agents.url = "github:numtide/llm-agents.nix";
    hjem.url = "github:feel-co/hjem";
    hjem.inputs.nixpkgs.follows = "llm-agents/nixpkgs";
  };

  outputs =
    {
      self,
      llm-agents,
      hjem,
    }:
    let
      inherit (llm-agents.inputs) nixpkgs;
      inherit (nixpkgs) lib;
      forAllSystems = lib.genAttrs [
        "aarch64-darwin"
        "aarch64-linux"
        "x86_64-linux"
      ];
    in
    {
      hjemModules.default = ./hjem.nix;

      # Evaluates the Hjem module without NixOS. Returns the packages to install
      # and the manifest, also as a file for the Hjem CLI.
      lib.mkHome =
        {
          pkgs,
          # Absolute path of the home directory.
          directory,
          # Additional Hjem modules. Only `packages` and `files` have an effect.
          modules ? [ ],
        }:
        let
          hjem-lib = hjem.hjem-lib.${pkgs.stdenv.hostPlatform.system};
          inherit
            (pkgs.lib.evalModules {
              class = "hjem";
              specialArgs = { inherit hjem-lib pkgs; };
              modules = [
                "${hjem}/modules/common/user.nix"
                self.hjemModules.default
                {
                  inherit directory;
                  # Hjem moves existing files to `.backup-*`.
                  clobberFiles = false;
                }
              ]
              ++ modules;
            })
            config
            ;
        in
        rec {
          inherit (config) packages;
          manifest = {
            version = 3;
            files = map hjem-lib.fileToJson (lib.filter (file: file.enable) (lib.attrValues config.files));
          };
          manifestFile = pkgs.writeText "agents-manifest.json" (builtins.toJSON manifest);
        };

      homeModules.default = import ./home-manager.nix self.lib.mkHome;

      # For the Hjem CLI. Needs `--impure` to get the home directory and system.
      hjemConfigurations.default.manifest =
        let
          directory = builtins.getEnv "HOME";
        in
        assert lib.assertMsg (directory != "") "Pass --impure to get the home directory";
        (self.lib.mkHome {
          inherit directory;
          pkgs = nixpkgs.legacyPackages.${builtins.currentSystem}.extend self.overlays.default;
        }).manifest;

      overlays.default =
        final: _:
        let
          inherit (final.stdenv.hostPlatform) system;
        in
        {
          llm-agents = llm-agents.packages.${system};
          inherit (hjem.packages.${system}) hjem;
          pi-sandbox = final.callPackage ./pkgs/pi-sandbox { };
        };

      packages = forAllSystems (system: {
        inherit (nixpkgs.legacyPackages.${system}.extend self.overlays.default) hjem pi-sandbox;
      });

      checks = forAllSystems (
        system:
        let
          pkgs = nixpkgs.legacyPackages.${system}.extend self.overlays.default;
          home = self.lib.mkHome {
            inherit pkgs;
            directory = "/home/test";
            modules = [ { agents.extraInstructions = "Extra instructions"; } ];
          };
        in
        {
          format = self.formatter.${system}.check self;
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
      );

      formatter = forAllSystems (system: nixpkgs.legacyPackages.${system}.nixfmt-tree);
    };
}
