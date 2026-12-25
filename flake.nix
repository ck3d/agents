{
  description = "Skills and packages for coding agents";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixpkgs-26.11";
    llm-agents.url = "github:numtide/llm-agents.nix";
    llm-agents.inputs.nixpkgs.follows = "nixpkgs";
    hjem.url = "github:feel-co/hjem";
    hjem.inputs.nixpkgs.follows = "nixpkgs";
  };

  outputs =
    { nixpkgs, hjem, ... }:
    let
      inherit (nixpkgs) lib;
      forAllSystems = lib.genAttrs [
        "aarch64-darwin"
        "aarch64-linux"
        "x86_64-linux"
      ];

      # Link each skill on its own, as Orca and the agents add skills next to them.
      files = lib.concatMapAttrs (name: _: {
        ".agents/skills/${name}" = ./skills + "/${name}";
        ".claude/skills/${name}" = ./skills + "/${name}";
      }) (builtins.readDir ./skills);

      mkManifest = home: {
        version = 3;
        files = lib.mapAttrsToList (target: source: {
          type = "symlink";
          source = "${source}";
          target = "${home}/${target}";
        }) files;
      };
    in
    {
      homeModules.default.home.file = lib.mapAttrs (_: source: { inherit source; }) files;

      # For `hjem standalone switch`, named after the user.
      hjemConfigurations.orca.manifest = mkManifest "/home/orca";

      lib = { inherit mkManifest; };

      packages = forAllSystems (system: {
        inherit (hjem.packages.${system}) hjem;
      });

      checks = forAllSystems (
        system:
        let
          pkgs = nixpkgs.legacyPackages.${system};
        in
        {
          skills = pkgs.runCommand "check-skills" { } ''
            for dir in ${./skills}/*; do
              name=''${dir##*/}
              header=$(awk '/^---$/ { if (n++) exit; next } n' "$dir/SKILL.md")
              grep -qx "name: $name" <<< "$header" || { echo "$name: wrong name"; exit 1; }
              grep -q "^description: ." <<< "$header" || { echo "$name: no description"; exit 1; }
            done
            touch $out
          '';
          format = pkgs.runCommand "check-format" { nativeBuildInputs = [ pkgs.nixfmt ]; } ''
            nixfmt --check ${./flake.nix}
            touch $out
          '';
        }
      );

      formatter = forAllSystems (system: nixpkgs.legacyPackages.${system}.nixfmt-tree);
    };
}
