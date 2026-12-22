{
  pkgs,
  lib,
  ...
}:

# Custom systemd USER units, ported from ~/.config/systemd/user/. Every
# /usr/bin/... path is replaced with a store path.
#
# Deliberately NOT ported: lock-displays, shelly-notifications (ALPM-only),
# pwctl-chain@ (generated at runtime by PipeWire Controller), voxtype, the
# Hyprland drop-ins, and octoeverywhere.service (needs root -- see
# hosts/server/octoeverywhere.nix).
{
  # The unit below pins olsvr's store path, so it runs on every host regardless.
  # Listing it here keeps the binary on PATH for `olsvr run --now` -- the unit and
  # its package are one declaration, not two files that can drift.
  home.packages = [ pkgs.olsvr ];

  systemd.user.services = {
    mega-mount = {
      Unit = {
        Description = "MEGAcmd server with the persistent FUSE mount";
        After = [ "network-online.target" ];
        Wants = [ "network-online.target" ];
      };
      Service = {
        Type = "simple";
        Environment = [
          "PATH=${
            lib.makeBinPath [
              pkgs.megacmd
              pkgs.procps
              pkgs.coreutils
            ]
          }"
        ];
        # The server runs in the foreground so systemd tracks the real process.
        # A hard stop can leave $HOME/MEGA as a dead mount ("Transport endpoint
        # is not connected"), which makes the next fuse-enable fail -- clear it.
        ExecStart = "${pkgs.writeShellScript "mega-mount-start" ''
          set -eu
          /run/wrappers/bin/fusermount3 -u "$HOME/MEGA" 2>/dev/null || true
          exec ${pkgs.megacmd}/bin/mega-cmd-server
        ''}";
        # The mount is persistent (fuse-add, PERSISTENT YES) but the server does
        # not re-enable it on start, so ask for it once the server is up.
        ExecStartPost = "${pkgs.writeShellScript "mega-mount-enable" ''
          set -eu
          for _ in $(seq 1 30); do
            ${pkgs.megacmd}/bin/mega-exec fuse-enable MEGA >/dev/null 2>&1 && exit 0
            sleep 1
          done
          exit 1
        ''}";
        # mega-cmd-server ignores SIGTERM, so a bare signal burns the whole 90 s
        # TimeoutStopSec on every shutdown before systemd kills it. mega-quit is
        # the documented stop: it asks the server to exit and flushes state, and
        # pending uploads resume on the next start. The timeout is a backstop.
        ExecStop = "${pkgs.writeShellScript "mega-mount-stop" ''
          ${pkgs.megacmd}/bin/mega-exec fuse-disable MEGA || true
          ${pkgs.megacmd}/bin/mega-quit || true
        ''}";
        TimeoutStopSec = "15s";
        Restart = "on-failure";
        RestartSec = 10;
      };
      Install.WantedBy = [ "default.target" ];
    };

    # olsvr -- OLED burn-in screensaver. Idle-activated, which is exactly what a
    # VR session looks like to the desktop: input goes to the headset, so the
    # monitor sits idle and the panel blanks instead of holding a static frame.
    # Any keyboard/mouse input dismisses it. Triggered manually with
    # `olsvr run --now`.
    # Same ordering rule as input-remapper-autoload (services-desktop.nix):
    # wanted by the session target rather than ordered after it, or default.target
    # loops through the session chain again.
    olsvr = {
      Unit.Description = "olsvr OLED screensaver";
      Service = {
        ExecStart = "${pkgs.olsvr}/bin/olsvr run";
        Restart = "on-failure";
        RestartSec = 5;
      };
      Install.WantedBy = [ "graphical-session.target" ];
    };

    mega-cache-clean = {
      Unit.Description = "Clean MEGA FUSE cache older than 7 days";
      Service = {
        Type = "oneshot";
        ExecStart = "${pkgs.findutils}/bin/find %h/.megaCmd/fuse-cache/ -type f -mtime +7 -delete";
      };
    };
  };

  systemd.user.timers = {
    mega-cache-clean = {
      Unit.Description = "Weekly MEGA FUSE cache cleanup";
      Timer = {
        OnCalendar = "weekly";
        Persistent = true;
      };
      Install.WantedBy = [ "timers.target" ];
    };
  };
}
