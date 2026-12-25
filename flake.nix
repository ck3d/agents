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
      # Hjem only expands `~` with `--impure` and skips these files without it.
      hjemConfigurations.default.manifest = {
        version = 3;
        # Link each skill on its own, as Orca and the agents add skills next to them.
        files =
          lib.mapCartesianProduct
            (
              { dir, name }:
              {
                type = "symlink";
                source = "${./skills + "/${name}"}";
                target = "~/${dir}/skills/${name}";
              }
            )
            {
              dir = [
                ".agents"
                ".claude"
              ];
              name = lib.attrNames (builtins.readDir ./skills);
            };
      };

      packages = forAllSystems (system: {
        inherit (hjem.packages.${system}) hjem;
      });

      checks = forAllSystems (
        system:
        let
          pkgs = nixpkgs.legacyPackages.${system};
          manifest = pkgs.writeText "manifest.json" (
            builtins.toJSON self.hjemConfigurations.default.manifest
          );
        in
        {
          format = self.formatter.${system}.check self;
          manifest =
            pkgs.runCommand "check-manifest" { nativeBuildInputs = [ self.packages.${system}.hjem ]; }
              ''
                export HOME=$PWD
                hjem activate --impure --manifest ${manifest} --state $PWD/state
                for skill in ${./skills}/*; do
                  test -f ~/.agents/skills/''${skill##*/}/SKILL.md
                  test -f ~/.claude/skills/''${skill##*/}/SKILL.md
                done
                touch $out
              '';
        }
      );

      formatter = forAllSystems (system: nixpkgs.legacyPackages.${system}.nixfmt-tree);
    };
}
