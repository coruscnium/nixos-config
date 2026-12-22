# Local packages that have no nixpkgs equivalent.
#
# Imported as an overlay in flake.nix. Scripts live in ./scripts.nix so that
# modules/services.nix can reference the same store paths.
{
  rosemaryPkg,
  butterPkg,
  shellconfPkgs,
  astraAirlockPkg,
  wallpaperEnginePkg,
  hyprExpoSrc,
}:
final: prev:
let
  lib = prev.lib;

  # nixpkgs' glfw is 3.4; pin 3.3.10 for mangohud (see the override below).
  glfw33 = prev.glfw.overrideAttrs (_: {
    version = "3.3.10";
    src = prev.fetchFromGitHub {
      owner = "glfw";
      repo = "GLFW";
      rev = "3.3.10";
      hash = "sha256-kTRXsfQ+9PFurG3ffz0lwnITAYAXtNl3h/3O6FSny5o=";
    };
    # nixpkgs' postPatch rewrites Wayland dlopen paths in a file the 3.3.x tree
    # does not have.
    postPatch = "";
  });

  # nixpkgs pins 2.0.0, but the Lossless Scaling `lsfg-vk` branch switched its
  # DLL to the LSFG 4.0 shader layout. 2.0.0 loads the new shaders without error
  # and then renders garbled generated frames; 2.1.0 patches the bindings and
  # adds LSFG 4.0 + HDR. Both packages share the same upstream source tree.
  lsfgVkSrc = prev.fetchgit {
    url = "https://git.lsfg-vk.dev/lsfg-vk.git";
    tag = "2.1.0";
    hash = "sha256-ESEhMBocJssqVzHKRC5w+AnSwo3b4SBgnp1VVxwCoqk=";
  };

  # nixpkgs pins the patch to the pre-amend GitHub .diff hash (w4fD...), but
  # the commit's diff changed before the 2026-12-15 nixpkgs bump picked up the
  # new hash (Sk1e...). Override the scope rather than bumping nixpkgs so
  # every kdePackages consumer keeps the same store paths.
  kdePackagesFixed = prev.kdePackages.overrideScope (
    selfKde: prevKde: {
      qtutilities = prevKde.qtutilities.overrideAttrs (_: {
        patches = [
          (prev.fetchpatch {
            name = "fix-quick-controls-style-module-name.patch";
            url = "https://github.com/Martchus/qtutilities/commit/4ab34adf6d8ab95cce2c49bf4ee3478eb9981fae.diff";
            hash = "sha256-Sk1ecwlQ69jtEO1rU3oUD9qK2YQ/rPCKzpUg7iROrsk=";
          })
        ];
      });
      qtforkawesome = prevKde.qtforkawesome.override { qtutilities = selfKde.qtutilities; };
    }
  );
in
(import ./scripts.nix final prev)
// {
  kdePackages = kdePackagesFixed;
  # all-packages hands syncthingtray the un-overridden kdePackages binding, so
  # it has to be rebuilt against the fixed scope explicitly.
  syncthingtray = prev.syncthingtray.override { kdePackages = kdePackagesFixed; };

  # Replace nixpkgs' partial Almamu engine with the WallpaperEngineLover fork
  # (https://github.com/WallpaperEngineLover/linux-wallpaperengine-kde).
  # Shadowing the same attribute keeps every consumer on one build.
  linux-wallpaperengine = wallpaperEnginePkg;

  cherry-studio = prev.callPackage ./cherry-studio.nix { pkgs = prev; };
  elegooslicer = prev.callPackage ./elegooslicer.nix { };
  astra = prev.callPackage ./astra.nix { };
  ddmm = prev.callPackage ./ddmm.nix { };
  openmouse-desktop = prev.callPackage ./openmouse.nix { };
  beautysolar = prev.callPackage ./beautysolar.nix { };
  openmono = prev.callPackage ./openmono.nix { };
  olsvr = prev.callPackage ./olsvr.nix { };
  # System-wide Carl suite, for anything outside coru's home profile (the
  # greeter no longer needs it -- Airlock draws its own UI).
  carl-theme = prev.callPackage ./carl-theme.nix { themesDir = ../themes; };

  # Airlock 2.x, republished from the flake input. Its derivation omits
  # meta.mainProgram, and nixpkgs' display-manager module calls lib.getExe on
  # it -- getExe throws rather than guessing, so supply the name here.
  astra-airlock = astraAirlockPkg.overrideAttrs (old: {
    meta = (old.meta or { }) // {
      mainProgram = "astra-airlock";
    };
  });

  # -------------------------------------------------------------------- floorp
  # nixpkgs removed everything floorp on 2026-11-27; it is Coru's daily browser,
  # so the package lives in ./floorp-bin.nix and is wrapped here the way
  # nixpkgs used to wrap it.
  floorp-bin-unwrapped = prev.callPackage ./floorp-bin.nix { };
  floorp-bin = prev.wrapFirefox final.floorp-bin-unwrapped { pname = "floorp-bin"; };

  # ----------------------------------------------------------------- reigntweak
  # Elden Ring: Nightreign ultrawide / 60 FPS patcher, built from source (plain
  # C++17 + pthread); upstream's prebuilt binary is not used.
  reigntweak = prev.stdenv.mkDerivation {
    pname = "reigntweak";
    version = "unstable-2026-04-18";

    src = prev.fetchFromGitHub {
      owner = "Minksh";
      repo = "ReignTweak";
      rev = "6f999c4f5c2483bed73c2cce715ebeee4a721d8a";
      hash = "sha256-Lt8++TRIFnsG6h5PDNwBqTIPAePaYV2mTCSukdjZcjY=";
    };

    buildPhase = ''
      runHook preBuild
      $CXX -std=c++17 reigntweak.cpp fps_patch.cpp ultrawide_patch.cpp \
        depth_buffer_patch.cpp -o reigntweak -lpthread
      runHook postBuild
    '';

    installPhase = ''
      runHook preInstall
      install -Dm755 reigntweak $out/bin/reigntweak
      runHook postInstall
    '';

    meta = {
      description = "Ultrawide and 60 FPS patcher for Elden Ring: Nightreign";
      homepage = "https://github.com/Minksh/ReignTweak";
      license = lib.licenses.unfree; # no license declared upstream
      platforms = [ "x86_64-linux" ];
    };
  };

  # ------------------------------------------------------------------- mangohud
  # Pinned to glfw 3.3.10: against nixpkgs' glfw 3.4 mangoapp's X11 init fails
  # ("X11: Platform not initialized") and it segfaults, so the HUD never shows
  # (upstream MangoHud#1261). Overriding mangohud, not glfw, keeps every other
  # glfw consumer on 3.4. Both consumers pick this up: programs.mangohud and
  # programs.steam.extraPackages.
  mangohud = prev.mangohud.override { glfw = glfw33; };

  # ------------------------------------------------------------------- lsfg-vk
  lsfg-vk = prev.lsfg-vk.overrideAttrs (_: {
    version = "2.1.0";
    src = lsfgVkSrc;
  });

  lsfg-vk-ui = prev.lsfg-vk-ui.overrideAttrs (_: {
    version = "2.1.0";
    src = lsfgVkSrc;
  });

  # --------------------------------------------------------------- easyeffects
  # Startup SEGV while Qt 6.12 incubates the restored plugin page; see the
  # package file. Overriding rather than patching the call site keeps the fix in
  # one place and survives nixpkgs bumps of the package.
  # `callPackage` resolves args against the final set, so the base package has to
  # be passed explicitly or this recurses into itself.
  easyeffects = prev.callPackage ./easyeffects.nix { easyeffects = prev.easyeffects; };

  # ------------------------------------------------------------- input-remapper
  # The GUI will not open when it can't pkexec its reader service. That service
  # only reads event devices, and this user is in `input`; see the package file.
  input-remapper = prev.callPackage ./input-remapper.nix {
    input-remapper = prev.input-remapper;
  };

  # ------------------------------------------------- xdg-desktop-portal-hyprland
  # Window share freezes when the shared window is resized (xdph#451). Fixed on
  # upstream main, unreleased; see the package file. programs.hyprland's
  # portalPackage defaults to this attribute, so the session picks it up.
  xdg-desktop-portal-hyprland = prev.callPackage ./xdg-desktop-portal-hyprland.nix {
    xdg-desktop-portal-hyprland = prev.xdg-desktop-portal-hyprland;
  };

  # ------------------------------------------------------------------- r2modman
  # No override. nixpkgs' r2modman now takes electron_44 directly (the Buffer
  # shim Electron 45 removed is why), so the old `override { electron = ...; }`
  # became an unexpected-argument error when that argument was dropped.

  # --------------------------------------------------------------------- pince
  # pince needs no override on this nixpkgs. The makeWrapperArgs re-split that
  # fixed "makeCWrapper: Unknown argument --chdir ..." only applies from the
  # 2026-10-23 rev, where structured attrs flatten the list -- applied here the
  # wrap phase dies with "--chdir takes 1 argument" instead. Re-add it when
  # nixpkgs moves forward again.

  # -------------------------------------------------------------------- equibop
  # Repacked release tarball, not nixpkgs. nixpkgs stopped updating this at
  # 3.2.2 (2026-10-07) and never carried 3.3.x; 3.3.3's screenshare rewrite is
  # what made Wayland capture work again. See ./equibop.nix.
  equibop = prev.callPackage ./equibop.nix { };

  # ---------------------------------------------------------------- rosemary
  # macOS compatibility layer -- runs macOS binaries on Linux (Wine-shaped).
  # Flake input (flake.nix); installed from nixos/system.nix; prefixes live in
  # ~/.local/share/rosemary.
  #
  # Built with upstream's `fullnative` Cargo profile (LTO, codegen-units=1,
  # panic=abort -- their Cargo.toml) and native CPU flags, rather than the
  # release profile its flake exposes. --profile changes the target dir, so this
  # rebuilds every dependency; worth it once, not on every rebuild. RUSTFLAGS is
  # not otherwise set, so nothing is clobbered. target-cpu=native bakes in this
  # host's CPU, which is the point -- single-host flake, not portable by design.
  rosemary = rosemaryPkg.overrideAttrs (_: {
    CARGO_PROFILE = "fullnative";
    RUSTFLAGS = "-C target-cpu=native";
    CFLAGS = "-march=native";
    CXXFLAGS = "-march=native";
  });

  # ------------------------------------------------------------------- butter
  # Rosemary's prefix and runner manager (flake.nix). Republished here for the
  # same reason as rosemary: nixos/ and modules/ see one attribute, not the
  # flake output, and every host installs the identical store path.
  butter = butterPkg;

  # ------------------------------------------------------------ shellconf shell
  # The Hyprland session's shell (flake input shellconf -> ~/Projects/ShellConf):
  # a wrapper around quickshell that reads the live QML tree, so an edit plus a
  # shell restart shows up with nothing to rebuild.
  shellconf = shellconfPkgs.default;

  # ---------------------------------------------------------------- hypr-expo
  # Hyprland workspace overview (flake input hypr-expo). Built through the
  # plugin's own default.nix against pkgs.hyprland, so the closure keeps one
  # compositor instead of the second Hyprland the plugin's flake would bring.
  hyprexpo = prev.callPackage (import "${hyprExpoSrc}/default.nix") { };
}
