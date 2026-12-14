# OpenMouse Desktop -- OpenMouse-Project/Desktop, a GPUI app that configures
# gaming mice and keyboards (DPI, polling, button remaps, macros, per-game
# profiles) over raw HID.
#
# Repacked from the release tarball, not built from source. Upstream's tarball
# is one self-contained 97 MB ELF -- the QuickJS mouse drivers and the icon are
# embedded -- and building it means the full Rust + Node driver-bridge toolchain
# (`npm ci` feeds gpui/build.rs), LTO release profile included, for a binary
# that is re-cut on every upstream tag. Same call as equibop and ddmm.
#
# Not packaged here: the mouse-only udev rule. It lives with this desk in
# hosts/coru/peripherals.nix, since it is a system policy, not a binary.
#
# Bump: version, then src.hash (nix hash file on the downloaded tarball, or
# lib.fakeHash and read the "got:" from a failed build).
#
# The in-app updater cannot work under Nix: it downloads upstream's tarball and
# runs it in --update mode against the running binary's own directory, which is
# the read-only store. Turn automatic update checks off in Settings; bump this
# file instead.
{
  lib,
  stdenv,
  fetchurl,
  autoPatchelfHook,
  makeWrapper,
  copyDesktopItems,
  makeDesktopItem,
  libglvnd,
  libxcb,
  libxkbcommon,
  systemd,
  vulkan-loader,
  wayland,
}:

stdenv.mkDerivation rec {
  pname = "openmouse-desktop";
  version = "1.8.0";

  src = fetchurl {
    url = "https://github.com/OpenMouse-Project/Desktop/releases/download/v${version}/openmouse-desktop-linux-x86_64.tar.gz";
    hash = "sha256-9Igsonm8nbt2PwOAW24aqxinVyXJNK225qm3XFHbeTA=";
  };

  nativeBuildInputs = [
    autoPatchelfHook
    makeWrapper
    copyDesktopItems
  ];

  buildInputs = [
    libxcb
    libxkbcommon
    libglvnd
    stdenv.cc.cc.lib
    systemd
    vulkan-loader
    wayland
  ];

  # wgpu (vulkan-loader), wayland-backend (libwayland-client/-egl) and ANGLE's
  # libEGL all dlopen their library at runtime, which a binary's RUNPATH does
  # not cover -- the same gap olsvr hits. Everything else is DT_NEEDED and gets
  # patched by autoPatchelfHook.
  postFixup = ''
    wrapProgram $out/bin/openmouse-desktop --prefix LD_LIBRARY_PATH : ${
      lib.makeLibraryPath [
        libglvnd
        libxkbcommon
        vulkan-loader
        wayland
      ]
    }
  '';

  installPhase = ''
    runHook preInstall

    install -Dm755 openmouse-desktop $out/bin/openmouse-desktop
    install -Dm644 openmouse-app-icon.png $out/share/pixmaps/openmouse-desktop.png
    install -Dm644 README-LINUX.txt $out/share/doc/openmouse-desktop/README-LINUX.txt

    # The udev rule calls this by store path (hosts/coru/peripherals.nix); it is
    # vendored here because the release tarball only carries the binary, and
    # upstream keeps the helper inside install-linux.sh.
    install -Dm755 ${./openmouse-udev-helper.sh} $out/lib/udev/openmouse-desktop-is-mouse

    runHook postInstall
  '';

  desktopItems = [
    (makeDesktopItem {
      name = "openmouse-desktop";
      desktopName = "OpenMouse Desktop";
      comment = "Configure gaming mice and keyboards";
      exec = "openmouse-desktop";
      icon = "openmouse-desktop";
      categories = [
        "Utility"
        "Settings"
        "HardwareSettings"
      ];
    })
  ];

  meta = {
    description = "Desktop app for configuring gaming mice and keyboards";
    homepage = "https://github.com/OpenMouse-Project/Desktop";
    license = lib.licenses.agpl3Plus;
    mainProgram = "openmouse-desktop";
    platforms = [ "x86_64-linux" ];
    sourceProvenance = [ lib.sourceTypes.binaryNativeCode ];
  };
}
