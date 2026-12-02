# Screencasts freeze the moment the shared window is resized or made
# fullscreen. The compositor fails the toplevel-export frame when the source
# changes size mid capture, and the portal answers by setting FRAME_FAILED and
# returning -- it never hands the buffer back or queues another frame, so the
# session makes no further copies and the stream sits on its last frame.
# hyprwm/xdg-desktop-portal-hyprland#451, seen here as floorp-to-Discord window
# share.
#
# Fixed upstream in b52bfe4 (2026-11-19, merged 2026-11-24) by treating a
# failed frame as a retry, which is what the workspace path already did.
# Unreleased: v1.5.0 is still the newest tag and nixpkgs carries it unpatched.
# Patching the tag rather than pinning main keeps nixpkgs' build inputs
# authoritative; when a release carries the fix the patch stops applying and
# this file should go.
{ xdg-desktop-portal-hyprland }:

xdg-desktop-portal-hyprland.overrideAttrs (old: {
  patches = (old.patches or [ ]) ++ [ ./xdg-desktop-portal-hyprland-failed-frame.patch ];
})
