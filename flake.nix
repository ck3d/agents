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
      lib.mkHome = import ./lib/mkHome.nix hjem;
      homeModules.default = import ./home-manager.nix self.lib.mkHome;

      overlays.default =
        final: _:
        let
          inherit (final.stdenv.hostPlatform) system;
        in
        {
          llm-agents = llm-agents.packages.${system};
          inherit (hjem.packages.${system}) hjem;
          agent-sandbox = final.callPackage ./pkgs/agent-sandbox { };
        };

      packages = forAllSystems (system: {
        inherit (pkgsFor system) agent-sandbox;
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
