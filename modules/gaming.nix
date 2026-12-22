{ pkgs, ... }:

# The basic gaming userland every host gets: launchers, mod clients, and the
# Proton/compat tooling that has to resolve the same Proton Steam does. Desk-only
# pieces -- VR, the ultrawide fix -- live in hosts/coru/hm.nix.
{
  home.packages = with pkgs; [
    heroic
    prismlauncher
    r2modman

    # Epic's own launcher. Fortnite on Linux is installed and started by it, and
    # the EAC v2 service comes down with it -- Heroic/Legendary never runs the
    # Windows launcher, so the service never starts and the game refuses. Added
    # as a non-Steam game in Steam so the overlay (and the Steam Controller
    # config) carries into the game.
    epic-games-launcher

    # Roblox is Quadra now, a flatpak (hosts/coru/flatpaks.nix) -- it bundles its
    # own Rosemary, so nothing here builds. Ginrose was a flake input until
    # 2026-12-09; every nixpkgs bump rebuilt its Rust tree, and its tests are
    # not sandbox-safe.

    # Butter is the GUI over rosemary: runners (Rosemary builds) and bottles
    # (prefixes). Installed from the flake input; it downloads its runners, so
    # it needs no build-time coupling to pkgs.rosemary.
    butter

    protonup-qt
    protonplus
    # CachyOS Proton (SLR), x86-64-v3, is NOT installable: upstream now ships it
    # through mkProtonBinDerivation, whose `out` is a one-line text file telling
    # you to use programs.steam.extraCompatPackages. The tool lives in its
    # `steamcompattool` output and is registered by nixos/gaming.nix.
    protontricks

    # goverlay is dropped: it pulls in lazarus-qt6, which fails to build on this
    # nixpkgs revision. mangojuice covers MangoHud config.
    mangojuice
    vkbasalt
    lsfg-vk
    # Upstream's UI imports QtQuick.Controls, which under the KDE platform theme
    # resolves to org.kde.breeze and pulls in org.kde.kirigami. nixpkgs only
    # passes qtdeclarative to wrapQtAppsHook, and the system QML path's
    # org/kde/kirigami lacks a qmldir, so the UI fails to load. Adding kirigami
    # as a build input puts its qml dir on the wrapper's import path.
    (lsfg-vk-ui.overrideAttrs (prev: {
      buildInputs = (prev.buildInputs or [ ]) ++ [ kdePackages.kirigami ];
    }))
  ];

  # NixOS registers our custom Proton with Steam via STEAM_EXTRA_COMPAT_TOOLS_PATHS,
  # but only inside Steam's own FHS profile. Tools run standalone (protontricks,
  # protonplus) never see that, so they cannot resolve the Steam-default Proton --
  # "Proton-CachyOS x86-64-v3" -- and bail with "Could not find configured Proton
  # installation!". Publish the same path to the whole session. It must be
  # environment.d, not home.sessionVariables: the latter only reaches login shells,
  # while the Protontricks GUI launches from Plasma. Steam re-assigns this var
  # identically in its own profile, so Steam itself is unaffected.
  # The path must be the `steamcompattool` output, not `out` -- `out` is the
  # "do not install me" stub. nixpkgs' steam module does the same via
  # lib.makeSearchPathOutput.
  xdg.configFile."environment.d/60-steam-compat-tools.conf".text = ''
    STEAM_EXTRA_COMPAT_TOOLS_PATHS=${pkgs.proton-cachyos-bin_x86_64_v3.steamcompattool}/
  '';

  # User-facing mangohud + its config. Steam gets its own copy inside the sandbox
  # (nixos/gaming.nix); this covers a plain terminal.
  programs.mangohud.enable = true;

  # Rosemary as a Steam compatibility tool -- drops it into compatibilitytools.d
  # so a macOS app runs under Steam's "Rosemary" entry. Rosemary itself is the
  # system runtime (nixos/system.nix, pkgs.rosemary); pin `package` to that build
  # so the tool reuses it instead of the flake's own default derivation.
  # Upstream module: rosemary.homeManagerModules.default (flake.nix commonHm).
  programs.rosemary = {
    steam.enable = true;
    package = pkgs.rosemary;
  };

  # CoruFrame -- Coru's Warframe companion (relic reward HUD, inventory ledger,
  # market tools). Upstream flake's home-manager module; the one package carries
  # both `coruframe-app` and the `coruframe` CLI, with Tesseract on their PATH.
  # The HUD needs KWin's wlr-layer-shell plus a one-time portal screencast grant.
  # Every host runs Plasma 6, so it is shared.
  programs.coruframe.enable = true;
}
