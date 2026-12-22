{ pkgs, ... }:

# KDE Plasma 6 applications and Qt theming. Qt6-era packages live under
# pkgs.kdePackages; the bare names are throwing aliases.
{
  home.packages = with pkgs; [
    # ark, dolphin, kate, konsole, okular and spectacle are NOT listed: plasma6's
    # own module installs them system-wide (its optionalPackages set). Naming them
    # here too would install them twice (AGENTS rule 11). filelight and
    # partitionmanager are home-only because plasma6 does not ship them.
    kdePackages.filelight
    kdePackages.partitionmanager

    micro # terminal editor, preferred sudoedit
  ];

  # Vendored Plasma additions, referenced from the repo instead of hand-installed.
  home.file = {
    ".local/share/plasma/plasmoids/com.owljet.simpleweather".source =
      ../plasma-widgets/plasma-simple-weather;

    # Dir name must match the script's metadata Id.
    ".local/share/kwin/scripts/movewindowtodesktop".source = ../kwin-scripts/move-window-to-desktop;

    # Rescues windows whose frame misses every output (stale saved geometry,
    # layout changes). Id is offscreenrescue, so the dir and the enable key match it.
    ".local/share/kwin/scripts/offscreenrescue".source = ../kwin-scripts/offscreen-rescue;
  };

  # baloo's file extractor is a QGuiApplication in a headless process. When
  # kde-baloo.service starts before the compositor exports WAYLAND_DISPLAY, Qt
  # aborts in init_platform -- once per queued file. On a machine that hit it
  # that was ~17.9k aborts in eight seconds (4.1 GiB of cores); the desktop logs
  # the same signature. offscreen makes the indexer independent of the session.
  #
  # LimitCORE is the second half. Every abort left a core, and DrKonqi then
  # drained the backlog at ~7 spawns/s (1.1 GiB of them, still on disk from
  # 2026-10-30) -- that, not the indexer, is what the desktop feels. With cores
  # off, a recurrence costs a restart instead of a storm.
  #
  # Indexing scope stays at the defaults: full content search over $HOME, and
  # baloofilerc remains KDE's to write, so System Settings works. Do not "tame"
  # baloo here to buy speed -- the crash is the platform plugin, not the scope.
  xdg.configFile."systemd/user/kde-baloo.service.d/qt-platform.conf".text = ''
    [Service]
    Environment=QT_QPA_PLATFORM=offscreen
    LimitCORE=0
  '';

  # The scripts ship EnabledByDefault=false, so KWin has to be told to load them.
  programs.plasma.configFile."kwinrc"."Plugins" = {
    movewindowtodesktopEnabled = true;
    offscreenrescueEnabled = true;
  };
}
