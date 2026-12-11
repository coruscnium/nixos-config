{ lib, ... }:

# Declarative MIME/URL-scheme defaults. home-manager owns ~/.config/mimeapps.list
# here, so KDE's System Settings can no longer persist a change to it -- edits go
# through this file. Desktop ids resolve via the profile's share/applications, so a
# rename upstream leaves a dangling association rather than a boot failure.
let
  # Every video container mpv's own .desktop claims, plus the playlist and
  # streaming types that arrive as media links. umpv, not mpv: same player,
  # single-instance socket, so a second file queues into the window already
  # open instead of spawning another. Audio is deliberately absent -- those
  # stay on whatever KDE picks.
  videoMimeTypes = [
    "video/mpeg"
    "video/x-mpeg2"
    "video/x-mpeg3"
    "video/mp4"
    "video/mp4v-es"
    "video/x-m4v"
    "application/x-extension-mp4"
    "video/divx"
    "video/vnd.divx"
    "video/msvideo"
    "video/x-msvideo"
    "video/avi"
    "video/x-avi"
    "video/vnd.avi"
    "video/quicktime"
    "video/ogg"
    "video/x-theora"
    "video/x-theora+ogg"
    "video/x-matroska"
    "video/mkv"
    "application/x-matroska"
    "video/webm"
    "video/x-flv"
    "video/flv"
    "video/x-flic"
    "video/fli"
    "video/x-flc"
    "video/x-ms-wmv"
    "video/x-ms-wmx"
    "video/x-ms-wvxvideo"
    "video/x-ms-asf"
    "video/x-ms-afs"
    "video/vnd.rn-realvideo"
    "video/x-ogm"
    "video/x-ogm+ogg"
    "application/x-ogm-video"
    "video/mp2t"
    "video/3gp"
    "video/3gpp"
    "video/3gpp2"
    "video/dv"
    "application/mxf"
    "application/sdp"
    "application/smil"
    "application/x-smil"
    "application/streamingmedia"
    "application/x-streamingmedia"
    "application/vnd.rn-realmedia"
    "application/vnd.rn-realmedia-vbr"
    "application/x-mpegurl"
    "application/vnd.apple.mpegurl"
    "video/vnd.mpegurl"
  ];

  # Gwenview's own declared raster types, minus inode/directory (Gwenview claims
  # folders too, but Dolphin is the folder handler) and minus the layered editing
  # formats -- psd, openraster, krita -- that Photocraft exists to edit. Without
  # this list no image default was declared, so Photocraft's self-integrating
  # AppImage (~/Downloads) claimed every image type into the desktop cache
  # on 2026-11-27 and became the fallback default.
  imageMimeTypes = [
    "image/avif"
    "image/bmp"
    "image/gif"
    "image/heif"
    "image/jpeg"
    "image/jxl"
    "image/png"
    "image/svg+xml"
    "image/svg+xml-compressed"
    "image/tiff"
    "image/webp"
    "image/x-eps"
    "image/x-icns"
    "image/x-ico"
    "image/x-portable-bitmap"
    "image/x-portable-graymap"
    "image/x-portable-pixmap"
    "image/x-tga"
    "image/x-webp"
    "image/x-xbitmap"
    "image/x-xcf"
    "image/x-xpixmap"
  ];
in
{
  xdg.mimeApps.enable = true;

  # Quadra handles roblox:// links on its command line -- main.rs sets
  # HANDLES_COMMAND_LINE and command_line.rs routes a bare URI to a Roblox
  # launch -- but its own desktop entry declares no MimeType and no %U, so
  # nothing can route a link to it. This entry fills exactly that gap. NoDisplay
  # keeps it out of the menu; the real Quadra entry stays the visible one.
  xdg.dataFile."applications/quadra-roblox.desktop".text = ''
    [Desktop Entry]
    Type=Application
    Name=Quadra
    Comment=Open Roblox links in Quadra
    Exec=flatpak run org.quadrahq.Quadra %U
    Icon=org.quadrahq.Quadra
    Terminal=false
    NoDisplay=true
    MimeType=x-scheme-handler/roblox;x-scheme-handler/roblox-player;
  '';

  xdg.mimeApps.defaultApplications =
    lib.genAttrs videoMimeTypes (_: "umpv.desktop")
    // lib.genAttrs imageMimeTypes (_: "org.kde.gwenview.desktop")
    // {
      "x-scheme-handler/mailto" = "tutanota-desktop.desktop";
      "x-scheme-handler/tuta" = "tutanota-desktop.desktop";

      "x-scheme-handler/http" = "floorp.desktop";
      "x-scheme-handler/https" = "floorp.desktop";
      "x-scheme-handler/chrome" = "floorp.desktop";
      "text/html" = "floorp.desktop";
      "application/xhtml+xml" = "floorp.desktop";
      "application/x-extension-htm" = "floorp.desktop";
      "application/x-extension-html" = "floorp.desktop";
      "application/x-extension-shtml" = "floorp.desktop";
      "application/x-extension-xhtml" = "floorp.desktop";
      "application/x-extension-xht" = "floorp.desktop";

      "x-scheme-handler/cherrystudio" = "CherryStudio.desktop";
      "x-scheme-handler/ror2mm" = "r2modman.desktop";

      # Roblox player deep links. Was Sober, then nutmeg, then ginrose; now
      # Quadra, through the handler entry above because upstream's own desktop
      # file claims no scheme. roblox-studio*/place/model stay on Vinegar.
      "x-scheme-handler/roblox" = "quadra-roblox.desktop";
      "x-scheme-handler/roblox-player" = "quadra-roblox.desktop";
    };

  # Kept so "open with" ordering matches what KDE had written by hand.
  xdg.mimeApps.associations.added = {
    "x-scheme-handler/http" = [
      "floorp.desktop"
      "brave-origin.desktop"
    ];
    "x-scheme-handler/https" = [
      "floorp.desktop"
      "brave-origin.desktop"
    ];
    "text/html" = [
      "brave-origin.desktop"
      "floorp.desktop"
    ];
    "x-scheme-handler/chrome" = [ "floorp.desktop" ];
    "application/x-extension-htm" = [ "floorp.desktop" ];
    "application/x-extension-html" = [ "floorp.desktop" ];
    "application/x-extension-shtml" = [ "floorp.desktop" ];
    "application/xhtml+xml" = [ "floorp.desktop" ];
    "application/x-extension-xhtml" = [ "floorp.desktop" ];
    "application/x-extension-xht" = [ "floorp.desktop" ];
    "x-scheme-handler/ror2mm" = [ "r2modman.desktop" ];
    "x-scheme-handler/mailto" = [ "tutanota-desktop.desktop" ];
  };
}
