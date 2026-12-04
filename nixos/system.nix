{
  config,
  lib,
  pkgs,
  ...
}:

# Identity, locale, nix daemon settings, admin tooling.
{
  # Feeds NAME/PRETTY_NAME in /etc/os-release. ID stays "nixos" so fastfetch keeps
  # its snowflake logo. Drop for stock NixOS.
  system.nixos.distroName = "CoruscOS";

  time.timeZone = "America/Chicago";
  i18n.defaultLocale = "en_US.UTF-8";
  console.keyMap = "us";

  nix.settings = {
    experimental-features = [
      "nix-command"
      "flakes"
    ];
    trusted-users = [
      "root"
      "coru"
    ];
    auto-optimise-store = true;

    # Hydra never builds unfree, so steam/steam-run have no cache.nixos.org
    # entry and build locally on every nixpkgs bump. nix-community's cache does
    # carry them (verified 2026-11-03 against the 0bb2eed rev's exact paths).
    extra-substituters = [ "https://nix-community.cachix.org" ];
    extra-trusted-public-keys = [
      "nix-community.cachix.org-1:mB9FSh9qf2dCimDSUo8Zy7bkq5CX+/rkCWyvRCYg3Fs="
    ];
  };

  # A crash loop must not be able to put gigabytes of cores on disk: the baloo
  # abort storm on 2026-10-30 wrote 4.1 GiB in eight seconds. This keeps the
  # newest cores and evicts the oldest.
  systemd.coredump.settings.Coredump.MaxUse = "1G";

  # REQUIRED: prebuilt binaries (AppImages, Resolve, LM Studio) need an FHS
  # dynamic loader NixOS does not provide.
  programs.nix-ld.enable = true;

  # nix-ld exposes ONLY the lib dirs of the packages listed here -- never their
  # transitive deps -- so a GUI binary needs its whole closure named. The module
  # default is 14 bare libs; the Unity Editor (VRChat avatar work, launched
  # natively by ALCOM) needs the GTK3/X11/GL stack on top. Its own DT_NEEDED is
  # libGL libX11 libXcursor libXrandr libgtk-3 libgdk-3 libgdk_pixbuf libgio
  # libglib libgobject libudev libxml2.so.2 libz; the rest below is that closure.
  # Verified 2026-10-12 by running the Editor against exactly this set:
  # `NIX_LD_LIBRARY_PATH=<these>/lib Unity -version` -> 2022.3.22f1, exit 0.
  #
  # libxml2 here is 2.15 (soname libxml2.so.16) but the Editor was built against
  # libxml2.so.2 -> libxml2_13. Defining `libraries` REPLACES the module default,
  # so the base set is repeated first.
  programs.nix-ld.libraries = with pkgs; [
    # module default (repeated because defining `libraries` drops it)
    zlib
    zstd
    stdenv.cc.cc
    curl
    openssl
    attr
    libssh
    bzip2
    libxml2
    acl
    libsodium
    util-linux
    xz
    systemd

    # GTK3 + GL
    gtk3
    gdk-pixbuf
    glib
    pango
    cairo
    atk
    harfbuzz
    fontconfig
    freetype
    fribidi
    libpng
    brotli
    pixman
    expat
    graphite2
    libthai
    libdatrie
    libepoxy
    libffi
    pcre2
    libselinux
    json-glib
    tinysparql
    libjpeg_turbo
    libnotify
    gsettings-desktop-schemas
    libglvnd
    # Poiyomi refuses to compile on OpenGL, so the Editor needs Vulkan. Unity
    # dlopens libvulkan.so.1 itself (it is not a DT_NEEDED of the binary), and
    # that loader is the one piece this set lacked -- without it the Editor logs
    # "LoadVulkanLibrary failed to load libvulkan.so.1", falls back to OpenGL,
    # and Poiyomi aborts. The mesa ICDs are already reachable via
    # /run/opengl-driver/share/vulkan/icd.d, so the loader alone closes the gap.
    # vulkan-loader/lib is the loader; it finds libvulkan_radeon.so by absolute
    # path from the ICD json, so no driver package belongs here.
    vulkan-loader
    libxkbcommon
    dbus
    nss
    nspr
    icu
    alsa-lib
    wayland
    libxml2_13

    # X11
    libX11
    libXcursor
    libXrandr
    libXinerama
    libXext
    libXfixes
    libXcomposite
    libXdamage
    libXrender
    libXi
    libXtst
    libXxf86vm
    libxcb
    libXau
    libXdmcp
    libSM
    libICE
    libXScrnSaver
    libxshmfence
  ];

  programs.appimage.enable = true;

  # nh wraps nixos-rebuild and prints a readable generation diff. NH_FLAKE makes
  # `nh os switch` (and `nh home switch`) resolve this flake with no argument.
  programs.nh = {
    enable = true;
    flake = "/home/coru/Projects/NixClone/nixos-config";
  };

  # comma -- `, <cmd>` runs any nixpkgs binary without installing it. Installing
  # it here (not in modules/) means the binary and its zsh command-not-found
  # handler come from one place. The handler is the flake-friendly replacement
  # for programs.command-not-found, which only works on channels.
  programs.comma = {
    enable = true;
    enableZshIntegration = true;
  };

  # No system text editor: nano's module defaults to on and vim was the other
  # entry in systemPackages below -- both dropped. micro (home-manager,
  # modules/desktop.nix) is the editor Coru uses. nixpkgs points EDITOR at nano,
  # so repoint it rather than leave it dangling.
  programs.nano.enable = false;
  environment.variables.EDITOR = lib.mkForce "micro";

  # LACT, and it has to be the service, not a package. LACT is a root daemon
  # plus a thin client: `lact` in home.packages gives a GUI with nothing to
  # connect to. The daemon needs root to write power caps and clocks, and that
  # rule is identical on every host, so it lives here. The amdgpu ppfeaturemask
  # unlock is the desktop-only piece, and it lives in hosts/coru/hardware.nix.
  services.lact.enable = true;

  # `locate` needs the service, not the package. plocate in home.packages sat
  # inert: the database is root-owned, and only the setgid wrapper this module
  # installs at /run/wrappers/bin/locate can read it -- with the service off
  # there is no database at all. Enabling it gives the setgid wrapper plus the
  # nightly updatedb timer, and puts plocate on PATH everywhere.
  # Its default prunePaths already covers /nix/store and /nix/var/log/nix, so
  # nothing needs setting beyond enable.
  services.locate.enable = true;

  # Admin/system tooling only -- btop, ripgrep, duf, ... are per-user in modules/.
  environment.systemPackages = with pkgs; [
    btrfs-progs
    nvme-cli
    smartmontools
    hdparm
    dmidecode
    pciutils
    usbutils
    hwinfo
    lm_sensors
    efibootmgr
    # Lanzaboote uses pkgs.sbctl internally but does not put it on PATH; the
    # Secure Boot workflow (verify, re-enroll) needs it as a real command.
    sbctl
    dosfstools
    exfatprogs
    ntfs3g
    gptfdisk
    rsync
    git
    curl
    wget
    jq
    file
    lsof
    strace
    psmisc
    tcpdump
    bind.dnsutils
    inetutils
    screen
    tmux

    # macOS compatibility layer -- a system-level runtime so anything that
    # shells out to `rosemary` finds it on PATH. Coru runs it by hand, and
    # Butter looks for one the same way. Built by the rosemary flake input
    # (flake.nix -> pkgs/default.nix). ginrose does NOT use this one -- its
    # wrapper prepends the fork's build, which wins the PATH lookup.
    rosemary
  ];

  # sshd is deliberately off: a listening sshd is a decision, not a default.
  #   services.openssh = { enable = true; settings.PasswordAuthentication = false; };
  #   networking.firewall.allowedTCPPorts = [ 22 ];
}
