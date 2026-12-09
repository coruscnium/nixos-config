# Floorp -- Coru's daily browser. nixpkgs threw away both `floorp-bin` and
# `floorp-bin-unwrapped` on 2026-11-27 (no maintainer, no committer), so the
# package has to live here now. Body is upstream's last derivation, minus the
# Darwin branches this machine never touches.
#
# The pin is deliberately ours: bump `version` and the `src` hash together.
# Upstream publishes a `floorp-linux-x86_64.tar.xz` per release.
{
  lib,
  stdenv,
  fetchurl,
  wrapGAppsHook3,
  autoPatchelfHook,
  alsa-lib,
  adwaita-icon-theme,
  curl,
  dbus-glib,
  gtk3,
  libxtst,
  libva,
  pciutils,
  pipewire,
  patchelfUnstable,
  writeText,
}:

let
  # There is no updater in the store, and the profile must not be moved behind
  # this package's back -- nixupd is the only thing that may bump it.
  policiesJson = writeText "floorp-policies.json" (
    builtins.toJSON {
      policies.DisableAppUpdate = true;
    }
  );
in
stdenv.mkDerivation (finalAttrs: {
  pname = "floorp-bin-unwrapped";
  version = "12.21.5";

  src = fetchurl {
    url = "https://github.com/Floorp-Projects/Floorp/releases/download/v${finalAttrs.version}/floorp-linux-x86_64.tar.xz";
    hash = "sha256-sUENdhLkckAuVxjwSuTkrG6LZnUo1fAOVL0Ja1G1ldg=";
  };

  nativeBuildInputs = [
    wrapGAppsHook3
    autoPatchelfHook
    patchelfUnstable
  ];

  buildInputs = [
    gtk3
    adwaita-icon-theme
    alsa-lib
    dbus-glib
    libxtst
  ];

  runtimeDependencies = [
    curl
    pciutils
    libva.out
  ];

  # Firefox dlopen()s libpipewire on the system path, not through DT_NEEDED.
  appendRunpaths = [ "${pipewire}/lib" ];

  # Firefox uses "relrhack", which processes relocations from a fixed offset --
  # the default patchelf flags would corrupt it.
  patchelfFlags = [ "--no-clobber-old-sections" ];

  installPhase = ''
    runHook preInstall

    # The updater is disabled in policiesJson, so these are dead weight.
    rm -v updater icons/updater.png updater.ini update-settings.ini

    mkdir -p "$prefix/lib" "$prefix/bin"
    cp -r . "$prefix/lib/floorp-bin-${finalAttrs.version}"
    ln -s "$prefix/lib/floorp-bin-${finalAttrs.version}/floorp" "$out/bin/floorp"

    mkdir -p "$out/lib/floorp-bin-${finalAttrs.version}/distribution"
    ln -s ${policiesJson} "$out/lib/floorp-bin-${finalAttrs.version}/distribution/policies.json"

    runHook postInstall
  '';

  # Read by wrapFirefox when this is wrapped into `floorp-bin`.
  passthru = {
    binaryName = "floorp";
    applicationName = "Floorp";
    libName = "floorp-bin-${finalAttrs.version}";
    withFFmpeg = true;
    withGSSAPI = true;
    gtk3 = gtk3;
  };

  meta = {
    description = "Fork of Firefox that seeks balance between versatility, privacy and web openness";
    homepage = "https://floorp.app/";
    changelog = "https://blog.floorp.app/en/release/${finalAttrs.version}/";
    license = with lib.licenses; [
      mpl20
      mit
    ];
    platforms = [ "x86_64-linux" ];
    mainProgram = "floorp";
    sourceProvenance = with lib.sourceTypes; [ binaryNativeCode ];
  };
})
