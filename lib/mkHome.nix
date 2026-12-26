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
  files = lib.concatMap (entries: lib.filter (file: file.enable) (lib.attrValues entries)) [
    config.files
    config.xdg.cache.files
    config.xdg.config.files
    config.xdg.data.files
    config.xdg.state.files
  ];
  byTarget = builtins.groupBy (file: file.target) files;
  duplicates = lib.attrNames (lib.filterAttrs (_: entries: lib.length entries > 1) byTarget);
  manifest =
    assert lib.assertMsg (
      duplicates == [ ]
    ) "Duplicate Hjem manifest targets: ${lib.concatStringsSep ", " duplicates}";
    {
      version = 3;
      files = map hjem-lib.fileToJson files;
    };
in
{
  inherit (config) packages;
  inherit manifest;
  manifestFile = pkgs.writeText "agents-manifest.json" (builtins.toJSON manifest);
}
