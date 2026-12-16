{
  config,
  lib,
  pkgs,
  ...
}:

# Plasma 6 desktop and everything the session needs.
{
  # ---- Display manager ------------------------------------------------------
  # Airlock over greetd. It remembers the last session per user in
  # /var/cache/astra-airlock/greeter.json, so the first pick sticks and
  # services.displayManager.defaultSession (GDM/SDDM-only) is not needed. cage
  # keeps the greeter off the Hyprland version treadmill, and --only stops it
  # lighting DP-2 and HDMI-A-1 -- Airlock drives wlr-randr itself.
  services.displayManager.airlock = {
    enable = true;
    package = pkgs.astra-airlock;
    extraArgs = [
      "--only"
      "DP-1"
    ];
  };

  # greetd opens its PAM session before XDG_SESSION_TYPE exists, so pam_kwallet5
  # logs "not a graphical session, skipping" and never reaches the code that forks
  # the wallet daemon -- the journal shows exactly that on every boot, and no
  # org.freedesktop.secrets owner ever appears under Hyprland. force_run is the
  # module's own answer for X/TTY-launched Wayland sessions. greetd generates its
  # stack as `include login`, so the setting goes on login, not greetd.
  # pam_kwallet5 then hashes the login password, starts ksecretd already unlocked
  # and exports PAM_KWALLET5_LOGIN; the session autostart hands that daemon the
  # compositor environment. Only works while the wallet uses the login password,
  # which is KWallet's default -- a separate wallet password still prompts.
  security.pam.services.login.kwallet.forceRun = true;

  services.desktopManager.plasma6.enable = true;
  services.xserver.enable = true;

  # Hyprland as a second session. The session entry is for a real login later;
  # for now the binary is enough -- run from a Plasma terminal, it nests in a
  # window so the live session (YouTube, calls) carries on untouched.
  # defaultSession stays "plasma". UWSM is off deliberately: it switches dbus
  # to dbus-broker system-wide, and nested runs do not use the session entry.
  programs.hyprland = {
    enable = true;
    withUWSM = false;
  };

  # discover (Plasma's GUI package store) rides in on the plasma6 module whenever
  # flatpak is enabled. Packages here are declarative, so drop it.
  environment.plasma6.excludePackages = [ pkgs.kdePackages.discover ];

  # ---- Audio ----------------------------------------------------------------
  services.pipewire = {
    enable = true;
    alsa.enable = true;
    alsa.support32Bit = true;
    pulse.enable = true;

    # No JACK emulation: nothing here is a JACK client, and the option works by
    # putting its libs on every process's LD_LIBRARY_PATH (deprecated for that
    # reason). A JACK app, if one ever arrives, launches through `pw-jack`.

    # LE Audio roles, stated explicitly even though PipeWire 1.6.9's compiled
    # default (bluez5-dbus.c parse_roles) already enables the BAP set -- this
    # pins the intent so a future upstream default change cannot silently drop
    # it. HFP is not in that mask; it is governed by bluez5.headset-roles.
    wireplumber.extraConfig."51-le-audio" = {
      "monitor.bluez.properties" = {
        # Quoted: unquoted, Nix reads this as a nested { bluez5 = { roles }; }
        # and WirePlumber never sees the bluez5.roles property.
        "bluez5.roles" = [
          "a2dp_sink"
          "a2dp_source"
          "hfp_hf"
          "hfp_ag"
          "bap_sink"
          "bap_source"
          "bap_bcast_sink"
          "bap_bcast_source"
        ];
      };
    };
  };
  security.rtkit.enable = true;

  # ---- Power / input --------------------------------------------------------
  services.upower.enable = true;
  services.power-profiles-daemon.enable = true;
  services.libinput.enable = true;
  services.udisks2.enable = true;

  # Logitech peripherals. programs.solaar supplies the udev rules (without them
  # the hidraw node is root-only) and a tray-only user service.
  programs.solaar = {
    enable = true;
    userService.enable = true;
    userService.window = "hide";
  };

  # Bluetooth stack only (bluez); Plasma's applet is the manager.
  hardware.bluetooth = {
    enable = true;
    powerOnBoot = false;
    # LE Audio profiles (BAP/GMAP) are .experimental in bluez and
    # src/profile.c rejects them with -ENOTSUP unless the experimental
    # D-Bus flag is on. Runtime only -- there is no build flag for this.
    settings.General = {
      Experimental = true;
      # ISO socket, still a kernel experimental feature. Without it bluez
      # cannot create CIS: LE Audio connects and then never streams.
      KernelExperimental = "6fbaf188-05e0-496a-9885-d6ddfdb4e03e";
    };
  };

  # ---- LAN discovery --------------------------------------------------------
  services.avahi = {
    enable = true;
    nssmdns4 = true;
    openFirewall = true;
  };

  # The module owns the firewall side: it opens 1714-1764 TCP+UDP, which is what
  # kdeconnectd actually listens on (1716) and what the phone dials back to. The
  # package itself moved here from modules/desktop.nix -- installing it in both
  # would duplicate it.
  programs.kdeconnect.enable = true;

  # Spotify Connect. The desktop client advertises itself on 57621 (TCP+UDP) and
  # the phone connects to that port; without it the desktop never shows up as a
  # device on the phone. mDNS (UDP 5353) is already covered by avahi above.
  networking.firewall = {
    allowedTCPPorts = [ 57621 ];
    allowedUDPPorts = [ 57621 ];
  };

  # ---- Printing and scanning ------------------------------------------------
  services.printing.enable = true;

  # Brother ADS scanner.
  hardware.sane = {
    enable = true;
    brscan5.enable = true;
  };

  # ---- Portal / toolkit glue ------------------------------------------------
  xdg.portal = {
    enable = true;
    extraPortals = [ pkgs.kdePackages.xdg-desktop-portal-kde ];
  };
  environment.sessionVariables.NIXOS_OZONE_WL = "1"; # Wayland for Electron

  # The hypr-expo plugin's store path, read by HyprConf at session start to
  # `hyprctl plugin load`. Nix owns the path, HyprConf owns the load.
  environment.sessionVariables.HYPR_PLUGIN_DIR = "${pkgs.hyprexpo}";

  # MEGAsync's InfoDialog is a popup that hides itself on focus-out. This makes
  # it a regular window instead (InfoDialog.cpp reads it via getValue), so it
  # stays open without stealing focus.
  environment.sessionVariables.USE_MEGASYNC_AS_REGULAR_WINDOW = "1";

  # MUST be "kde" on Plasma -- "qt6ct" makes app widgets read qt6ct's palette while
  # Plasma chrome stays dark (the half-light/half-dark bug).
  environment.sessionVariables.QT_QPA_PLATFORMTHEME = "kde";

  # ---- Screen capture -------------------------------------------------------
  # KMS capture grabs the framebuffer through gsr-kms-server, which needs
  # CAP_SYS_ADMIN. Without a setcap wrapper the recorder shells out to pkexec and
  # pops a polkit password prompt on every start. This installs the recorder
  # system-wide and creates /run/wrappers/bin/gsr-kms-server with cap_sys_admin,
  # making capture promptless. The GTK frontend stays per-user (modules/media.nix).
  programs.gpu-screen-recorder.enable = true;

  # ---- Themes outside coru's profile ---------------------------------------
  # Carl is user-side now (modules/theming.nix), plain files in ~/.local/share.
  # These two stay system-wide: Plasma resolves the icon theme through
  # XDG_DATA_DIRS, and Steam's sandbox cannot see the user profile, so the
  # cursor theme has to be in a tree it can reach.
  environment.systemPackages = with pkgs; [
    beautysolar # icon theme (see pkgs/beautysolar.nix)
    bibata-cursors # cursor theme (nixpkgs name -- not bibata-cursor-theme)
  ];

  # systemPackages links only the share/ subdirs named here. (/share/icons is
  # deliberately absent -- a module already adds it.)
  environment.pathsToLink = [
    "/share/color-schemes"
    "/share/plasma"
    "/share/aurorae"
  ];

  # System-wide fonts so the greeter and anything outside the session renders.
  fonts.packages = with pkgs; [
    openmono
    noto-fonts
    noto-fonts-cjk-sans
    noto-fonts-color-emoji
  ];

  # OpenMono Nerd is under test as the monospace default (2026-12-02). Keep the
  # KDE fixed font and kitty's font_family in step with this.
  fonts.fontconfig.defaultFonts.monospace = [ "OpenMono Nerd" ];
}
