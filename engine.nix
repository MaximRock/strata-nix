{
  lib,
  stdenv,
  fetchurl,
  autoPatchelfHook,
  python3,
  zlib,
  attrName,
  componentId,
  shape ? null,
  version,
  platform,
  backend,
  variant ? "",
  folderName,
  componentRelPath,
  url,
  hash,
  archs ? [ ],
  description ? "Strata inference engine component",
}:

stdenv.mkDerivation (finalAttrs: {
  pname = attrName;
  inherit version;

  src = fetchurl {
    inherit url hash;
  };

  sourceRoot = ".";

  nativeBuildInputs = [
    autoPatchelfHook
    python3
  ];

  buildInputs = [
    stdenv.cc.cc.lib
    zlib
  ];

  dontConfigure = true;
  dontBuild = true;
  dontAutoPatchelf = true;

  installPhase = ''
    runHook preInstall

    manifest_dir="$(dirname "$(find . -maxdepth 3 -name engine-component.json -print -quit)")"
    test -f "$manifest_dir/engine-component.json"

    dest="$out/share/strata/components/${componentRelPath}"
    mkdir -p "$dest"
    cp -a "$manifest_dir"/. "$dest"/

    runHook postInstall
  '';

  postFixup = ''
    autoPatchelf "$out/share/strata/components/${componentRelPath}"
    python3 ${./scripts/fix_engine_manifest.py} "$out/share/strata/components/${componentRelPath}" --unsigned
  '';

  passthru = {
    engineRelPath = "share/strata/components/${componentRelPath}";
    inherit componentRelPath;
    componentFolder = folderName;
    inherit
      attrName
      componentId
      shape
      backend
      variant
      archs
      platform
      ;
  };

  meta = {
    inherit description;
    homepage = "https://github.com/Niko1221/Strata";
    license = lib.licenses.mit;
    sourceProvenance = with lib.sourceTypes; [ binaryNativeCode ];
    platforms = [ "x86_64-linux" ];
    maintainers = [
      {
        name = "MaximRock";
        github = "MaximRock";
      }
    ];
  };
})
