{ config, pkgs, ... }:

# The Hyprland session's user side: the live config link and the tools the
# config launches. The compositor and its portals are NixOS-side
# (programs.hyprland in nixos/desktop.nix).
{
  # Config lives in its own repo (~/Projects/HyprConf) so it can be edited and
  # reloaded while a nested session runs. mkOutOfStoreSymlink, not source=: the
  # link has to track the working tree, not freeze a store snapshot into each
  # generation.
  xdg.configFile."hypr".source =
    config.lib.file.mkOutOfStoreSymlink "${config.home.homeDirectory}/Projects/HyprConf/hypr";

  # Portal defaults for the Hyprland session: hyprland + gtk backends, KDE's
  # file chooser. Selected by DesktopNames, so harmless under Plasma.
  xdg.configFile."xdg-desktop-portal/hyprland-portals.conf".source =
    config.lib.file.mkOutOfStoreSymlink "${config.home.homeDirectory}/Projects/HyprConf/xdg-desktop-portal/hyprland-portals.conf";

  # Per-screen layout (bar edge, dashboard edge, skip) is the table at the top
  # of ~/Projects/ShellConf/config.qml, not a JSON override tree. HDMI-A-1 is
  # absent there, so the shell skips the TV entirely.

  # `ruru` relaunches the shell without tying up the terminal: -d detaches
  # quickshell from it (the same flag autostart.lua uses), and -n makes an
  # existing instance win instead of stacking a second bar on top. It is a
  # no-op while the shell is already up.
  programs.zsh.shellAliases.ruru = "shellconf -d -n";

  # Already installed elsewhere, deliberately not repeated here: dolphin
  # (desktop.nix), floorp-bin (browsing.nix), wl-clipboard (hardware.nix),
  # pipewire-control-center (audio.nix), qtstyleplugin-kvantum (theming.nix),
  # solaar (programs.solaar), bibata-cursors (nixos/desktop.nix), plus
  # kio-extras + plasma-integration, which Plasma 6 already pulls in
  # system-wide. The portals come from programs.hyprland.
  home.packages = with pkgs; [
    # Our shell (flake input shellconf): a quickshell wrapper that reads
    # ~/Projects/ShellConf live; autostart.lua starts it.
    shellconf
    kitty # programs.lua: terminal
    hyprshell # Alt+Tab preview switcher; run from autostart.lua
    hyprpolkitagent # autostart.lua starts the user unit; Plasma has its own agent
    blueman # tray applet -- Plasma's Bluetooth applet does not exist here
    grim
    slurp
    cliphist
    fuzzel
    satty
    matugen
    # Wallpaper Engine scene/web/video wallpapers on wlr-layer-shell (Hyprland),
    # reading the assets Steam already installed at
    # ~/.local/share/Steam/steamapps/common/wallpaper_engine. Replaces the KDE
    # plasma plugin, which only loads inside plasmashell.
    linux-wallpaperengine

    # Steam Input drives the pointer through XTEST, and the portal route Steam
    # uses instead (RemoteDesktop) exists only on GNOME/KDE -- under Hyprland
    # the controller moves an invisible cursor and games get nothing. extest
    # reimplements XTEST over uinput. The shadow only applies while Hyprland
    # runs: under Plasma this execs the system binary untouched, so the store
    # Steam keeps its own, working pointer path.
    (writeShellScriptBin "steam" ''
      if [ -n "''${HYPRLAND_INSTANCE_SIGNATURE:-}" ]; then
        export LD_PRELOAD="${extest}/lib/libextest.so''${LD_PRELOAD:+:$LD_PRELOAD}"
      fi
      exec /run/current-system/sw/bin/steam "$@"
    '')
  ];
}
