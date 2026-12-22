{
  pkgs ? null,
  callPackage ? (pkgs.callPackage or null),
}:

let
  lib = pkgs.lib;
  data = builtins.fromJSON (builtins.readFile ./engines.json);

  mkEngine =
    e:
    callPackage ./engine.nix (
      {
        attrName = e.attr;
      }
      // {
        inherit (e)
          componentId
          shape
          version
          platform
          backend
          variant
          folderName
          componentRelPath
          url
          hash
          archs
          ;
      }
    );

  engineAttrs = map (e: {
    name = e.attr;
    value = mkEngine e;
  }) data.engines;

  packages = builtins.listToAttrs engineAttrs;
in
{
  inherit packages;
  overlay = _final: _prev: packages;
}
