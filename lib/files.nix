{ lib }:
{
  # Leave room for local entries alongside the managed ones.
  linkEntries =
    source: target:
    lib.mapAttrs' (name: _: lib.nameValuePair "${target}/${name}" { source = source + "/${name}"; }) (
      builtins.readDir source
    );
}
