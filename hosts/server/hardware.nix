# Disk layout + hardware facts for the laptop-turned-server. UUIDs are filled in
# from `blkid` after the wipe (see the install notes); nothing here is shared.
{
  pkgs,
  ...
}:

{
  nixpkgs.hostPlatform = "x86_64-linux";

  fileSystems = {
    "/" = {
      device = "/dev/disk/by-uuid/09aa5eb9-473c-4ea0-90cd-4d65ae7f5130";
      fsType = "ext4";
    };
    "/boot" = {
      device = "/dev/disk/by-uuid/C590-4B44";
      fsType = "vfat";
      options = [
        "fmask=0077"
        "dmask=0077"
      ];
    };
  };

  boot.initrd.availableKernelModules = [
    "nvme"
    "xhci_pci"
    "usbhid"
    "uas"
    "usb_storage"
  ];

  hardware.cpu.intel.updateMicrocode = true;
  # Ships the iwlwifi firmware for the 8265 and the i915 firmware.
  hardware.enableRedistributableFirmware = true;
  hardware.graphics = {
    enable = true;
    # VA-API (QuickSync) encode for wayvnc H.264. The CPU is a Kaby Lake HD 630.
    extraPackages = [ pkgs.intel-media-driver ];
  };
}
