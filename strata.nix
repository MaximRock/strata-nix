{
  lib,
  stdenv,
  fetchurl,
  makeWrapper,
  cacert,
  python312,
  coreutils,
  findutils,
  gnugrep,
  gnused,
  gnutar,
  gzip,
  pciutils,
}:

let
  releaseTag = "v0.2.38";

  pythonEnv = python312.withPackages (
    ps: with ps; [
      certifi
      charset-normalizer
      idna
      urllib3
      requests
      jinja2
      markupsafe
      markdown-it-py
      mdit-py-plugins
      linkify-it-py
      mdurl
      platformdirs
      pygments
      rich
      textual
      tqdm
      truststore
      typing-extensions
      numpy
      pillow
      psutil
      pyyaml
      regex
      zstandard
    ]
  );
in
stdenv.mkDerivation (finalAttrs: {
  pname = "strata";
  version = "0.1.90";

  src = fetchurl {
    url = "https://github.com/Niko1221/Strata/releases/download/${releaseTag}/strata-control-${finalAttrs.version}-linux-x86_64.tar.gz";
    hash = "sha256-gR4N+aVJ50stzF8+kG5y9qP+Z7EcAKKUpMSQD9FX5mQ=";
  };

  sourceRoot = ".";

  nativeBuildInputs = [
    makeWrapper
  ];

  dontConfigure = true;
  dontBuild = true;

  installPhase = ''
    runHook preInstall

    mkdir -p "$out/libexec/strata" "$out/bin"
    cp -a . "$out/libexec/strata/"

    # Use nixpkgs Python 3.12 with the same package set instead of the
    # bundled relocatable CPython (which cannot run unpatched on NixOS).
    rm -rf "$out/libexec/strata/python"

    makeWrapper "$out/libexec/strata/bin/strata" "$out/bin/strata" \
      --run 'unset HSA_OVERRIDE_GFX_VERSION' \
      --set STRATA_PYTHON "${pythonEnv}/bin/python3" \
      --set PYTHONNOUSERSITE 1 \
      --set-default SSL_CERT_FILE "${cacert}/etc/ssl/certs/ca-bundle.crt" \
      --prefix PATH : "${
        lib.makeBinPath [
          pythonEnv
          coreutils
          findutils
          gnugrep
          gnused
          gnutar
          gzip
          pciutils
        ]
      }"

    runHook postInstall
  '';

  meta = {
    description = "Strata Terminal — local AI inference engine controller";
    homepage = "https://github.com/Niko1221/Strata";
    license = lib.licenses.mit;
    sourceProvenance = with lib.sourceTypes; [ binaryNativeCode ];
    platforms = [ "x86_64-linux" ];
    mainProgram = "strata";
    maintainers = [
      {
        name = "MaximRock";
        github = "MaximRock";
      }
    ];
  };
})
