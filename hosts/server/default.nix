# The headless server: Lenovo Yoga 720-15IKB (i7-7700HQ, iGPU only, 8 GB RAM),
# gutted into a box behind the desk, installed 2026-12-16 replacing CachyOS.
#
# Standalone on purpose -- it imports NONE of ../../nixos or ../../modules. Those
# are desktop policy: Lanzaboote/Secure Boot (the laptop boots with Secure Boot
# off), Plasma, Steam, Windscribe, syncthing, ollama. None of that belongs on a
# headless box. Everything true of this machine lives here; the flake wires
# hosts/server into its own nixSystem, not into mkNixos's `common`.
{ pkgs, ... }:

{
  imports = [
    ./hardware.nix
    ./privatebin.nix
    ./cloudflared.nix
    ./wiki.nix
    ./site.nix
    ./updates.nix
    ./octoeverywhere.nix
  ];

  networking.hostName = "server";
  system.stateVersion = "25.11";

  nixpkgs.config.allowUnfree = true;

  # --- boot -----------------------------------------------------------------
  # Plain systemd-boot. No Secure Boot, no Lanzaboote, no specialisations.
  boot.loader.systemd-boot.enable = true;
  boot.loader.efi.canTouchEfiVariables = true;
  boot.loader.timeout = 3;
  boot.tmp.cleanOnBoot = true;

  # Coru's call: a 2017 Kaby Lake on a home LAN box -- disable the CPU
  # vulnerability mitigations for the ~5-15% they cost.
  boot.kernelParams = [ "mitigations=off" ];

  # The lid is closed in the drawer behind the desk -- closing it must never
  # suspend the server. All three variants so AC/battery/dock all behave.
  services.logind.settings.Login = {
    HandleLidSwitch = "ignore";
    HandleLidSwitchExternalPower = "ignore";
    HandleLidSwitchDocked = "ignore";
  };

  # 12 GiB swapfile on the root fs + zram on top of it.
  swapDevices = [
    {
      device = "/swapfile";
      size = 12288;
    }
  ];
  zramSwap.enable = true;

  # Mains-powered headless box: the i7-7700HQ booted on powersave with
  # intel_pstate.no_turbo=1, i.e. capped at its 2.8 GHz base clock. Run the
  # performance governor and turn turbo back on (up to 3.8 GHz).
  powerManagement.cpuFreqGovernor = "performance";

  systemd.services.cpu-turbo = {
    description = "Enable Intel turbo boost (intel_pstate.no_turbo=0)";
    wantedBy = [ "multi-user.target" ];
    after = [ "sysinit.target" ];
    serviceConfig = {
      Type = "oneshot";
      RemainAfterExit = true;
    };
    script = "echo 0 > /sys/devices/system/cpu/intel_pstate/no_turbo";
  };

  nix.gc = {
    automatic = true;
    dates = "weekly";
    options = "--delete-older-than 30d";
  };
  nix.optimise.automatic = true;
  nix.settings = {
    experimental-features = [
      "nix-command"
      "flakes"
    ];
    # The desktop builds and pushes closures over ssh (`nixos-rebuild switch
    # --target-host`). Locally-built paths are unsigned, and the daemon
    # refuses them under the default require-sigs = true.
    require-sigs = false;
  };

  # --- network --------------------------------------------------------------
  # Wi-Fi only, one NetworkManager profile. The ATTemHHjvg.nmconnection file is
  # written straight into /etc/NetworkManager/system-connections by the install
  # (not here) so its PSK never reaches this repo or the Nix store.
  networking.networkmanager = {
    enable = true;
    wifi.powersave = false;
  };

  # wayvnc listens on 5900; sshd opens its own port via the module.
  networking.firewall.allowedTCPPorts = [ 5900 ];

  services.openssh = {
    enable = true;
    settings = {
      PasswordAuthentication = false;
      KbdInteractiveAuthentication = false;
      PermitRootLogin = "no";
    };
  };

  # --- user -----------------------------------------------------------------
  users.users.coru = {
    isNormalUser = true;
    uid = 1000;
    home = "/home/coru";
    shell = pkgs.zsh;
    description = "coru";
    initialPassword = "changeme";
    extraGroups = [
      "wheel"
      "video"
      "render"
      "networkmanager"
    ];
    openssh.authorizedKeys.keys = [
      "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIKUGpGhBZt9P7vdzR9WpS7guooy0osJ+o9hDjQyYfdYY coru@nixos"
    ];
  };
  programs.zsh.enable = true;

  # Desktop builds, laptop activates: nixos-rebuild --target-host coru@...
  # cannot type a sudo password.
  security.sudo.wheelNeedsPassword = false;

  # --- headless session -----------------------------------------------------
  # greetd autologins coru straight into Hyprland at boot. No display manager,
  # no greeter. hyprland.conf (hm.nix) creates the headless output and runs
  # wayvnc on it.
  programs.hyprland.enable = true;

  services.greetd = {
    enable = true;
    # default_session IS the autologin: there is no greeter, greetd launches
    # Hyprland as coru and stays out of the way. No initial_session -- greetd
    # 0.10 rejects a config whose default_session has no command.
    restart = false;
    settings.default_session = {
      command = "${pkgs.hyprland}/bin/start-hyprland";
      user = "coru";
    };
  };

  # wayvnc is what the desktop's workspace 10 connects to. hyprland's exec-once
  # runs it (see hm.nix) so it inherits WAYLAND_DISPLAY from the compositor.
  environment.systemPackages = with pkgs; [
    wayvnc
    wl-clipboard
  ];

  services.fstrim.enable = true;
}
