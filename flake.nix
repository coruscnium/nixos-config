{
  description = "coru's NixOS + Home Manager flake";

  inputs = {
    # Was held at the last rev shipping Plasma 6.8.0: 6.8.1 regressed mixed-refresh
    # compositing (KDE bug 527668), where Overview and fullscreen animations stutter
    # on 240 + 144 + 60 Hz while every counter reads idle. Unpinned for 6.8.2, which
    # is the first release that fixes kwin's multi-GPU EGL-copy synchronisation
    # (KDE bug 527591). Re-pin only if 527668 turns out to have survived into 6.8.2.
    nixpkgs.url = "github:nixos/nixpkgs/nixos-unstable";
    home-manager = {
      url = "github:nix-community/home-manager";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    # bootvine -- live systemd boot tree on the console. It replaced Plymouth on
    # 2026-11-09 and takes tty12 from sysinit to the display manager. Pinned in
    # flake.lock; `nix flake update bootvine` moves it.
    bootvine = {
      url = "git+https://codeberg.org/wvhulle/bootvine";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    # Secure Boot. Lanzaboote builds a signed UKI per generation with our key
    # from /var/lib/sbctl; it replaces Limine, which cannot carry a verified,
    # measured chain. The EAC strict entry is separate (eacnix, below).
    lanzaboote = {
      url = "github:nix-community/lanzaboote";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    # EAC Linux v2's strict boot target: NixOS userspace on Fedora's signed
    # kernel, through Fedora's shim and GRUB. Desktop-only -- the module is
    # added to hosts/coru, not to every host.
    eacnix = {
      url = "github:samos667/eacnix";
      inputs.nixpkgs.follows = "nixpkgs";
      inputs.lanzaboote.follows = "lanzaboote";
    };

    chaotic = {
      # CachyOS-on-NixOS bridge. The linux-cachyos kernel was dropped for the
      # stock one (nixos/boot.nix); proton-cachyos is still wanted.
      url = "github:chaotic-cx/nyx/nyxpkgs-unstable";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    plasma-manager = {
      # Applies KDE settings with kwriteconfig at activation -- kdeglobals/kwinrc/
      # plasmarc get rewritten by KDE, so they cannot be store symlinks.
      url = "github:nix-community/plasma-manager";
      inputs.nixpkgs.follows = "nixpkgs";
      inputs.home-manager.follows = "home-manager";
    };

    # Declarative flatpak app list -- nixpkgs' flatpak module has no app option.
    nix-flatpak.url = "github:gmodena/nix-flatpak";

    # Windscribe VPN client -- ParkerrDev's community flake (binary .deb repack
    # + NixOS module). Replaced our own windscribe-nix: his module handles the
    # helper's hardcoded PATH and the realpath("/opt/windscribe") check ours did
    # not, and is VM-tested across every protocol.
    windscribe = {
      url = "github:ParkerrDev/nixpkgs-windscribe";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    # macOS compatibility layer -- runs macOS binaries on Linux (Wine-shaped, not
    # a launcher). A flake, not in nixpkgs. nixpkgs.follows shares our eval so
    # SDL3 (needs >= 3.4.0) and the Rust toolchain resolve against nixos-unstable;
    # drop the follows if it ever fails to build against our nixpkgs.
    rosemary = {
      url = "github:microlift/rosemary";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    # Butter -- Rosemary's prefix and runner manager (GTK4 + libadwaita).
    # Tracks release tags, not main: unlike rosemary, upstream tags properly and
    # main moves between releases. The tag below is kept current by
    # scripts/bump-release-tags (nixupd calls it first) -- `nix flake update` on
    # its own can never move a tag pin. Shares our nixpkgs; its rust-overlay
    # still pins its own toolchain.
    butter = {
      url = "github:microlift/butter/v1.3.0";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    # CoruFrame -- Coru's own Warframe companion (relic HUD, inventory ledger,
    # market tools). Ships packages plus NixOS/home-manager modules. Its Rust and
    # Tauri builds are pinned by cargoHash/pnpmDeps, so it must follow our nixpkgs
    # or the pinned hashes break. modules/gaming.nix enables it, and
    # coruframe.homeManagerModules.default sits on the shared module list.
    #
    # Tracks the `nightly` branch: the lockfile holds a commit, so "latest" means
    # `nix flake update coruframe` before rebuilding -- a plain build keeps
    # whatever commit was last locked. Release tags were the pin until
    # 2026-10-28; nightly still carries zbus 5, so it is not the v1.0.0 breakage.
    coruframe = {
      url = "github:coruscnium/CoruFrame/nightly";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    # The Hyprland shell: our from-scratch Quickshell tree at ~/Projects/ShellConf
    # (beside HyprConf), built by its own flake. A path input, not github:,
    # because the point is to edit that tree -- the flake only wraps quickshell,
    # and the QML runs live from disk. The dirty-tree copy lands in the store on
    # each evaluation; it is ignored at runtime.
    shellconf = {
      url = "path:/home/coru/Projects/ShellConf";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    # hypr-expo -- Exposé-style workspace overview plugin for Hyprland, the
    # maintained fork of the original hyprwm/hyprexpo (which no longer exists).
    # Its flake pins the exact Hyprland rev we run, but pkgs/default.nix builds
    # it against pkgs.hyprland so the closure keeps one compositor. Bump with
    # `nix flake update hypr-expo` only alongside a Hyprland bump.
    hypr-expo = {
      url = "github:sandwichfarm/hyprexpo";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    # Wallpaper Engine renderer: WallpaperEngineLover's fork of Almamu's
    # linux-wallpaperengine, with near-parity scene rendering (3D scenes,
    # shadows, V8 scripts, HDR, transitions). nixpkgs only carries Almamu's
    # partial version. `generic` builds without the KDE Plasma integration.
    linux-wallpaperengine = {
      # pinned to the v0.9.13 tag commit; git+https so submodules are fetched
      # (the scene assets live in a submodule, and the github: fetcher rejects
      # the upstream flake's self.submodules attribute).
      url = "git+https://github.com/WallpaperEngineLover/linux-wallpaperengine-kde?rev=00be0d0cb467201d4341b611e569270ef06591f2&submodules=1";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    # Airlock -- the greetd greeter Coru picked 2026-12-09. nixpkgs carries
    # 1.3.0, which cannot run under Hyprland. Tracks main rather than the
    # v2.1.0 tag: the tag's derivation looks for QtQml.prl under qtbase's lib,
    # where a split-Qt nixpkgs does not put it, and dies in qt-build-utils.
    # main adds a qt6-combined qmake wrapper and still reports 2.1.0. The lock
    # holds the commit; `nix flake update airlock` moves it.
    airlock = {
      url = "github:AstraSuite/Airlock";
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };

  outputs =
    {
      nixpkgs,
      home-manager,
      chaotic,
      plasma-manager,
      nix-flatpak,
      windscribe,
      rosemary,
      butter,
      coruframe,
      bootvine,
      lanzaboote,
      eacnix,
      shellconf,
      hypr-expo,
      airlock,
      linux-wallpaperengine,
      ...
    }:
    let
      system = "x86_64-linux";

      # Rosemary's CLI (`rosemary` and `default` are the same derivation). Built
      # by its own flake; pkgs/default.nix republishes it as pkgs.rosemary.
      rosemaryPkg = rosemary.packages.${system}.rosemary;

      # Butter's flake exposes `butter` and `default` as the same derivation.
      butterPkg = butter.packages.${system}.butter;

      # ShellConf's package: a wrapper that points quickshell at the live tree.
      # See shellconf/flake.nix.
      shellconfPkgs = shellconf.packages.${system};

      # Airlock's flake exposes the greeter as `default` and `astra-airlock`.
      astraAirlockPkg = airlock.packages.${system}.default;

      # The generic (no KDE integration) build; Hyprland is the session that
      # uses it.
      wallpaperEnginePkg = linux-wallpaperengine.packages.${system}.generic;

      # Nyx's proton-cachyos-bin_x86_64_v3 forwards through the deprecated
      # `proton-cachyos` alias, which warns on every evaluation. Shadow the
      # alias with the renamed attribute so the forward stays silent.
      chaoticProtonAlias = _final: prev: {
        proton-cachyos = prev.proton-cachyos-bin_edge;
      };

      # `pkgs` is passed explicitly to homeManagerConfiguration, so home-manager
      # ignores its own nixpkgs.config -- package config (unfree, overlays) MUST
      # live here.
      pkgs = import nixpkgs {
        inherit system;
        overlays = [
          (import ./pkgs {
            inherit
              rosemaryPkg
              butterPkg
              shellconfPkgs
              astraAirlockPkg
              wallpaperEnginePkg
              ;
            hyprExpoSrc = hypr-expo.outPath;
          })
          windscribe.overlays.default
          chaotic.overlays.default
          chaoticProtonAlias
        ];
        config = {
          allowUnfree = true;
        };
      };
    in
    {
      # `nix fmt` -- nixfmt (RFC style) across the tree via treefmt (see ./treefmt.toml).
      formatter.${system} = pkgs.writeShellApplication {
        name = "treefmt";
        runtimeInputs = [
          pkgs.treefmt
          pkgs.nixfmt
        ];
        text = ''exec treefmt --config-file ${./treefmt.toml} "$@"'';
      };

      nixosConfigurations =
        let
          # The repo's own packages (floorp-bin, the scripts, ...). The desktop
          # gets it via `common`; the server takes just this one so its apps can
          # match the desktop's (floorp-bin has no nixpkgs copy).
          localOverlay = import ./pkgs {
            inherit
              rosemaryPkg
              butterPkg
              shellconfPkgs
              astraAirlockPkg
              wallpaperEnginePkg
              ;
            hyprExpoSrc = hypr-expo.outPath;
          };

          common = [
            lanzaboote.nixosModules.lanzaboote
            windscribe.nixosModules.default
            home-manager.nixosModules.home-manager
            nix-flatpak.nixosModules.nix-flatpak
            bootvine.nixosModules.default

            # Without the nyx cache every nyx package (proton-cachyos) builds
            # from source.
            chaotic.nixosModules.nyx-cache

            {
              # One overlay set for every host, so each machine resolves the
              # same attribute to the same store path -- notably
              # pkgs.usb-port-power-cycle, which a sudoers rule and a wrapper
              # both pin.
              nixpkgs.overlays = [
                localOverlay
                windscribe.overlays.default
                chaotic.overlays.default
                chaoticProtonAlias
              ];
              nixpkgs.config.allowUnfree = true;

              home-manager = {
                useGlobalPkgs = true;
                useUserPackages = true;
                # Real files exist where home-manager wants to symlink; move them
                # aside instead of aborting activation.
                backupFileExtension = "hm-backup";
                # ...and overwrite a stale backup from an earlier collision instead
                # of erroring. KDE periodically rewrites mimeapps.list (a HM-owned
                # symlink) into a real file; that re-triggers the backup on the
                # next activation, and without this the second occurrence collides
                # with the first backup and fails the whole switch.
                overwriteBackup = true;
              };
            }
          ];

          # What every user profile gets: the entry point plus the flake-input
          # modules. The category set (./modules) is imported by each host's own
          # hm.nix, so the shared/deskbound split stays visible where the host is.
          commonHm = [
            ./home.nix
            plasma-manager.homeModules.plasma-manager
            rosemary.homeManagerModules.default
            coruframe.homeManagerModules.default
          ];

          # Each host supplies its own machine modules and its own user profile --
          # that split is the point of hosts/. The flake inputs a user profile needs
          # (plasma-manager, rosemary, coruframe) are in lexical scope here, which
          # is why the list is passed in rather than written inside each host.
          mkNixos =
            { extra, hm }:
            nixpkgs.lib.nixosSystem {
              inherit system;
              modules = extra ++ common ++ [ { home-manager.users.coru.imports = commonHm ++ hm; } ];
            };
        in
        {
          # The attribute name must equal networking.hostName
          # (hosts/coru/default.nix): `nh os switch` and `nixos-rebuild --flake .`
          # both infer the attribute from the machine's hostname, so a short label
          # like `desk` makes every one of them fail with "does not provide
          # attribute".
          coru = mkNixos {
            extra = [
              ./hosts/coru
              eacnix.nixosModules.default
            ];
            hm = [ ./hosts/coru/hm.nix ];
          };

          # The headless server is deliberately NOT built from `common` or
          # `mkNixos`: those carry the desktop's overlays and HM profile
          # (plasma-manager, rosemary, coruframe). hosts/server/default.nix
          # explains why it also skips nixos/ and modules/ entirely.
          server = nixpkgs.lib.nixosSystem {
            system = "x86_64-linux";
            modules = [
              ./hosts/server
              home-manager.nixosModules.home-manager
              {
                # Only the local packages (floorp-bin); the desktop's other
                # overlays/inputs stay off this box.
                nixpkgs.overlays = [ localOverlay ];
              }
              {
                home-manager = {
                  useGlobalPkgs = true;
                  useUserPackages = true;
                  # Hyprland autogenerates hyprland.lua on first start; move it
                  # aside instead of aborting activation.
                  backupFileExtension = "hm-backup";
                  users.coru = import ./hosts/server/hm.nix;
                };
              }
            ];
          };
        };
    };
}
