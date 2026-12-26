{ hjem, hjemModules }:
{
  pkgs,
  directory,
  profile ? true,
  modules ? [ ],
}:
let
  inherit (pkgs) lib;
  hjem-lib = hjem.hjem-lib.${pkgs.stdenv.hostPlatform.system};
  inherit
    (lib.evalModules {
      class = "hjem";
      specialArgs = { inherit hjem-lib pkgs; };
      modules = [
        "${hjem}/modules/common/user.nix"
        (if profile then hjemModules.default else hjemModules.agents)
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

  # Match Hjem's per-user manifest, including custom XDG directories.
  manifest = {
    version = 3;
    files =
      lib.concatMap
        (files: map hjem-lib.fileToJson (lib.filter (file: file.enable) (lib.attrValues files)))
        [
          config.files
          config.xdg.cache.files
          config.xdg.config.files
          config.xdg.data.files
          config.xdg.state.files
        ];
  };
in
{
  inherit (config) packages;
  inherit manifest;
  manifestFile = pkgs.writeText "agents-manifest.json" (builtins.toJSON manifest);
}
