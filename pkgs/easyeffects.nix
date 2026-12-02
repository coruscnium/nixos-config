# EasyEffects restores the last-opened plugin page at startup and Qt 6.12 dies
# incubating it -- QQmlVMEResolvedList -> QmlListWrapper::toVariant, SEGV before
# the window settles (wwmm/easyeffects#5456, #5477, #5120; 8.3.3 has no fix and
# nothing on master does either).
#
# The saved page lives in ~/.config/easyeffects/db/easyeffectsrc, so deleting it
# by hand only holds until the app writes it back -- quitting on an effect page
# re-arms its own crash. Start the stream page on the Streams view instead; the
# plugin toggle still reaches the plugin page once the window is up.
{ easyeffects }:

easyeffects.overrideAttrs (old: {
  postPatch = (old.postPatch or "") + ''
    substituteInPlace src/contents/ui/PageStreamsEffects.qml \
      --replace-fail \
        '        updateStackPages();' \
        '        streamDB.visiblePage = 0; updateStackPages();'
  '';
})
