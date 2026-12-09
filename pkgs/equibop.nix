# Equibop, repacked from the upstream release tarball.
#
# nixpkgs froze this package at 3.2.2 on 2026-10-07 and has never carried 3.3.x,
# so `nix flake update` cannot reach a current build -- there is no route to one
# through nixpkgs at all. 3.3.3 is the release that rewrote the screenshare path
# and moved to Electron 45, and it is the fix for the Wayland capture failure
# 3.2.2 exhibits here (Chromium 4x asked KWin for a BGRA buffer, had every frame
# marked content-free, and tore the stream down).
#
# Repack rather than build from source: upstream ships a self-contained tarball
# with its own Electron runtime, which is far more predictable than maintaining a
# bun + electron-builder build plus a node_modules FOD against a moving tree.
#
# Version and tarball come from nvfetcher (`equibop` in nvfetcher.toml), so
# bumping is `nix run nixpkgs#nvfetcher` and nothing else.
{
  lib,
  stdenv,
  callPackage,
  fetchurl,
  autoPatchelfHook,
  copyDesktopItems,
  makeDesktopItem,
  alsa-lib,
  at-spi2-core,
  cups,
  dbus,
  expat,
  glib,
  gtk3,
  libdrm,
  libgbm,
  libGL,
  libice,
  libnotify,
  libpulseaudio,
  libsm,
  libx11,
  libxcb,
  libxcomposite,
  libxdamage,
  libxext,
  libxfixes,
  libxi,
  libxkbcommon,
  libxrandr,
  libxrender,
  libxtst,
  nspr,
  nss,
  pipewire,
  systemd,
}:

let
  sources = callPackage ../_sources/generated.nix { };
  inherit (sources.equibop) pname version src;

  # The release tarball ships no icon; upstream keeps it in the repo instead.
  # Pinned to the v3.3.4 tag commit rather than `version`: it is a repo file, not
  # a release asset, so riding the version would invalidate the hash on every
  # bump for a logo that never changes.
  icon = fetchurl {
    url = "https://raw.githubusercontent.com/Equicord/Equibop/8e2746f4a422e8c3da5741c603bb0a013b992e7a/build/icon.svg";
    hash = "sha256-SWW6UYNr3B1NDJ1nK06Yq1m5GJwG/20j5cJ+LFmtLwU=";
  };
in
stdenv.mkDerivation {
  inherit pname version src;

  nativeBuildInputs = [
    autoPatchelfHook
    copyDesktopItems
  ];

  buildInputs = [
    alsa-lib
    at-spi2-core
    cups
    dbus
    expat
    gtk3
    libdrm
    libgbm
    libGL
    libice
    libnotify
    libpulseaudio
    libsm
    libx11
    libxcb
    libxcomposite
    libxdamage
    libxext
    libxfixes
    libxi
    libxkbcommon
    libxrandr
    libxrender
    libxtst
    nspr
    nss
    systemd
  ];

  # Electron dlopen()s libnotify; it is never a NEEDED entry, so
  # autoPatchelfHook only adds it to the RPATH when listed here. Without it
  # Electron disables notifications outright.
  runtimeDependencies = [ libnotify ];

  # The release binary is already stripped upstream; re-stripping 230 MB of
  # Electron every build buys nothing.
  dontStrip = true;

  desktopItems = [
    (makeDesktopItem {
      name = "equibop";
      desktopName = "Equibop";
      exec = "equibop %U";
      icon = "equibop";
      startupWMClass = "Equibop";
      genericName = "Internet Messenger";
      keywords = [
        "discord"
        "equibop"
        "electron"
        "chat"
      ];
      categories = [
        "Network"
        "InstantMessaging"
        "Chat"
      ];
    })
  ];

  installPhase = ''
    runHook preInstall

    mkdir -p $out/opt/equibop
    cp -r . $out/opt/equibop

    # Electron's setuid sandbox helper cannot be setuid inside the store. Removing
    # it makes Chromium fall back to the user-namespace sandbox, which NixOS
    # permits, instead of aborting on the empty helper.
    rm -f $out/opt/equibop/chrome-sandbox

    install -Dm644 ${icon} $out/share/icons/hicolor/scalable/apps/equibop.svg

    # Flags match what the nixpkgs wrapper passed when NIXOS_OZONE_WL was set.
    # Unconditional: --ozone-platform-hint=auto resolves to X11 when Wayland is
    # absent, so this is correct under either session.
    mkdir -p $out/bin
    cat > $out/bin/equibop <<'WRAPPER'
    #!${stdenv.shell}
    # Native modules live INSIDE app.asar. Electron extracts them to a temp dir
    # before dlopen()ing, so they carry no RUNPATH and autoPatchelfHook cannot see
    # them at all -- everything they need must already be searchable. Measured per
    # module: venmic-x64.node -> libpipewire + libpulse (this is the audio device
    # picker), game-detection-x64.node -> libstdc++, libvesktop-x64.node ->
    # libglib/libgio/libgobject + libstdc++. Missing any one of these is silent:
    # the feature's list just comes up empty.
    #
    # libGL is libglvnd. Chromium's ANGLE dlopen()s libEGL.so.1, which is the
    # libglvnd dispatcher, not the Mesa driver in /run/opengl-driver. The binary
    # links it but does not carry it in RUNPATH, so it must be on the path.
    #
    # Electron's notification backend dlopen()s libnotify; without it the app
    # silently runs with notifications disabled.
    LD_LIBRARY_PATH=${
      lib.makeLibraryPath [
        glib
        libGL
        libnotify
        libpulseaudio
        pipewire
        stdenv.cc.cc.lib
      ]
    }''${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}
    export LD_LIBRARY_PATH

    # Chromium takes Xft.dpi/96 as a base device scale and THEN multiplies by the
    # Wayland output's fractional scale. KWin exports Xft.dpi 129 (the 135% output),
    # so the app lands on 1.6125 against a 1.2 screen and 1.68 against the 1.25
    # portrait -- UI a third too big, window wider than the monitor. Pinning the base
    # to 1 leaves the factor equal to the output's own scale (measured 1.2 and 1.25).
    # Keep the renderer running when Discord sits on an inactive workspace;
    # Chromium otherwise backgrounds/occludes it and Discord sends nothing.
    exec ${placeholder "out"}/opt/equibop/equibop \
      --force-device-scale-factor=1 \
      --ozone-platform-hint=auto \
      --enable-features=WaylandWindowDecorations \
      --enable-wayland-ime=true \
      --disable-renderer-backgrounding \
      --disable-background-timer-throttling \
      --disable-backgrounding-occluded-windows \
      "$@"
    WRAPPER
    chmod +x $out/bin/equibop

    runHook postInstall
  '';

  meta = {
    description = "Custom Discord app with Equicord preinstalled";
    homepage = "https://github.com/Equicord/Equibop";
    changelog = "https://github.com/Equicord/Equibop/releases/tag/v${version}";
    license = lib.licenses.gpl3Only;
    sourceProvenance = [ lib.sourceTypes.binaryNativeCode ];
    platforms = [ "x86_64-linux" ];
    mainProgram = "equibop";
  };
}
