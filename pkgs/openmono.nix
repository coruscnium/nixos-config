# OpenMono — Anomaly's Iosevka-based monospace family, its Kinky variant and
# the Nerd build with icons. Not in nixpkgs; upstream publishes only release
# zips (building it needs Punch, Iosevka and Node). Only ttf/ is installed --
# woff2/ is the web build.
{
  lib,
  stdenvNoCC,
  fetchurl,
  unzip,
}:

stdenvNoCC.mkDerivation (finalAttrs: {
  pname = "openmono";
  version = "1.001";

  src = fetchurl {
    url = "https://github.com/anomalyco/openmono/releases/download/v${finalAttrs.version}/OpenMonoAll-${finalAttrs.version}.zip";
    hash = "sha256-lCTswIYVC5q++nyJJ7R08ridjVaFpeBnuJMygJwjDmY=";
  };

  nativeBuildInputs = [ unzip ];

  # Three top-level family directories, so there is no single root to cd into.
  unpackPhase = ''
    runHook preUnpack
    unzip -q "$src"
    runHook postUnpack
  '';

  installPhase = ''
    runHook preInstall
    for family in OpenMono OpenMonoKinky OpenMonoNerd; do
      install -Dm644 -t $out/share/fonts/truetype "$family-${finalAttrs.version}"/ttf/*.ttf
    done
    runHook postInstall
  '';

  meta = {
    description = "OpenMono, OpenMono Kinky and OpenMono Nerd monospace families";
    homepage = "https://openmono.com";
    license = lib.licenses.ofl;
    platforms = lib.platforms.all;
  };
})
