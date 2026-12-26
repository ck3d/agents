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
      pkgsFor = system: nixpkgs.legacyPackages.${system}.extend self.overlays.default;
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
          pkgs = pkgsFor builtins.currentSystem;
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
        inherit (pkgsFor system) hjem pi-sandbox;
      });

      checks = forAllSystems (
        system:
        import ./checks.nix {
          inherit self;
          pkgs = pkgsFor system;
        }
      );

      formatter = forAllSystems (system: nixpkgs.legacyPackages.${system}.nixfmt-tree);
    };
}
