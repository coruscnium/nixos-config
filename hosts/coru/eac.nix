{ ... }:

# EAC Linux v2's strict boot target. Kept per-host because it is only useful on
# the desktop that runs Fortnite. The normal entry stays the NixOS kernel; this
# adds the `eac` specialisation, which boots Fedora's signed kernel through
# Fedora's shim and GRUB as a separate firmware entry. Reach it with
# `eac-reboot` or from the firmware boot menu -- never from the normal menu,
# where it would put the loader in the measured chain.
{
  eacnix = {
    enable = true;
    vendor = "fedora";
    mode = "specialisation";
    boot = {
      addToBootOrder = true;
      label = "NixOS EAC";
    };
  };
}
