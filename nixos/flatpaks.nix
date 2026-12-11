# Flatpak policy that is a property of the *app*, not of the machine. The app
# lists themselves are per-host (hosts/<name>/flatpaks.nix) -- what a sandboxed
# app needs to reach is not.
{
  services.flatpak = {
    # Quadra (Roblox via the macOS client) comes up without a usable controller
    # or Discord Rich Presence otherwise: its Flathub manifest grants only
    # network/ipc/wayland/pulseaudio/dri. VR is not wired yet -- that needs
    # hidraw and whatever socket WiVRn/Monado publishes; verify before adding.
    overrides.settings."org.quadrahq.Quadra".Context = {
      filesystems = [
        "xdg-run/app/com.discordapp.Discord:create"
        "xdg-run/discord-ipc-0"
      ];
      devices = [ "input" ];
    };

    # Weekly upgrade timer. Policy, not per-host: any host with flatpak apps
    # wants them current, and nix-flatpak has no per-app scope.
    update.auto.enable = true;
  };
}
