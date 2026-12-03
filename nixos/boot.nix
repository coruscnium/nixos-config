{
  config,
  lib,
  pkgs,
  ...
}:

# Boot policy every host shares: the loader choice, the kernel, the boot console, and
# the derived kernel params. Anything that depends on the panel or the disk --
# the Limine wallpaper and interface resolution -- stays in hosts/<name>/boot.nix.
{
  # rootflags is DERIVED from fileSystems."/" and emitted only when it names a
  # subvolume. A root that is the btrfs DEFAULT subvolume (no subvol=) gets
  # nothing -- hardcoding subvol=@ would point the initrd at a subvolume that
  # does not exist and the system would not boot.
  boot.kernelParams = [
    "quiet"
    "nowatchdog"
  ]
  ++ (
    let
      rootSubvol = builtins.filter (o: lib.hasPrefix "subvol=" o) config.fileSystems."/".options;
    in
    lib.optionals (config.fileSystems."/".fsType == "btrfs" && rootSubvol != [ ]) [
      "rootflags=${builtins.head rootSubvol}"
    ]
  );

  boot.initrd.supportedFilesystems = [ "btrfs" ];
  boot.tmp.cleanOnBoot = true;

  # ntsync is Wine's in-kernel replacement for fsync/esync. Proton switches to it
  # automatically the moment /dev/ntsync exists (opt-out is PROTON_NO_NTSYNC), and
  # it is what stops VRChat dying with Mono's "SuspendThread loop failed" -- the
  # fsync path loses thread suspensions the GC is waiting on. CONFIG_NTSYNC is =m
  # in linuxPackages_latest, so the module has to be asked for explicitly.
  boot.kernelModules = [ "ntsync" ];

  nix.gc = {
    automatic = true;
    dates = "weekly";
    options = "--delete-older-than 30d";
  };
  nix.optimise.automatic = true;

  # --- loader ---------------------------------------------------------------
  # Secure Boot is always on now, so every entry must be signed. Lanzaboote
  # builds a UKI per generation (kernel + initrd + cmdline in one PE binary) and
  # signs it with our key from /var/lib/sbctl. Limine is retired: it cannot
  # carry a verified, measured chain, and EAC rejects anything it loads.
  boot.loader.systemd-boot.enable = lib.mkForce false;
  boot.loader.efi.canTouchEfiVariables = lib.mkDefault true;
  boot.loader.timeout = 5;
  boot.lanzaboote = {
    enable = true;
    pkiBundle = "/var/lib/sbctl";
    # The ESP is 1 GiB and a UKI is large. Keep three generations, the old
    # Limine limit, or an install fills the ESP and fails.
    configurationLimit = 3;
    # Lanzaboote defaults `default = "nixos-*"`, which matches every NixOS
    # entry, so systemd-boot never resolves one and never draws its menu --
    # the machine boots straight in. Pin the newest normal generation and give
    # the menu real time to show. The `eac` UKIs stay hidden on purpose: only
    # the shim/GRUB entry is a compliant way in, so `eac-reboot` is the switch.
    settings = {
      default = "@latest";
      timeout = 10;
      editor = false;
    };
  };

  # Stock kernel, not the CachyOS patchset: linuxPackages_latest carries the
  # same version (7.2.9) without the patches that started misbehaving
  # 2026-10-14. mkDefault so a host can pin something else.
  boot.kernelPackages = lib.mkDefault pkgs.linuxPackages_latest;

  # bootvine draws the boot console on tty12, from the initrd through the root
  # switch to the display manager. It is the whole boot screen now; Plymouth was
  # removed 2026-11-09. No LUKS here, so its passphrase agent never runs.
  services.bootvine.enable = true;
}
