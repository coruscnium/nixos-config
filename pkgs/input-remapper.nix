# The GUI starts a "reader service" at launch so it can show which button you
# pressed, and it hard-exits (status 11, no window) if starting it fails. That
# start goes through `pkexec input-remapper-control --command start-reader-service`,
# so on this host the GUI depends on a polkit prompt completing at every launch.
# It doesn't: polkitd restarts on every switch and the Hyprland agent never
# re-registers, so pkexec falls back to a text agent with no terminal and dies.
#
# The reader service only opens /dev/input/event* for reading. coru is in the
# `input` group, so it works unprivileged -- run it directly instead of granting
# passwordless root for an input-injection binary. Verified by starting it as
# coru: it enumerates every device and the GUI comes up.
{ input-remapper }:

input-remapper.overrideAttrs (old: {
  postPatch = (old.postPatch or "") + ''
    substituteInPlace inputremapper/gui/reader_service.py \
      --replace-fail \
        'cmd = f"pkexec input-remapper-control --command start-reader-service{debug}"' \
        'cmd = f"input-remapper-control --command start-reader-service{debug}"'
  '';
})
