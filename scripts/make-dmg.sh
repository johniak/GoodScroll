#!/bin/bash
# Wraps an app in a disk image with a designed install window: the app, a
# link to /Applications, a background and a fixed icon layout.
#
#   scripts/make-dmg.sh <path/to/GoodScroll.app> <output.dmg>
#
# The layout is set by scripting Finder, so this needs a logged-in desktop
# session and, the first time, permission for the terminal to control Finder.
# The image is neither signed nor notarized here; scripts/release.sh does that.
set -euo pipefail
cd "$(dirname "$0")/.."

APP=$1
OUT=$2
VOLUME=GoodScroll
MOUNT=/Volumes/$VOLUME

[ -d "$APP" ] || { echo "no app at $APP" >&2; exit 1; }
[ ! -e "$MOUNT" ] || { echo "$MOUNT is already mounted; eject it first" >&2; exit 1; }

WORK=$(mktemp -d)
cleanup() {
    [ -d "$MOUNT" ] && hdiutil detach "$MOUNT" -quiet -force || true
    rm -rf "$WORK"
}
trap cleanup EXIT

mkdir -p "$WORK/image/.background"
cp -R "$APP" "$WORK/image/GoodScroll.app"
ln -s /Applications "$WORK/image/Applications"
cp Resources/dmg-background.tiff "$WORK/image/.background/background.tiff"

hdiutil create -volname "$VOLUME" -srcfolder "$WORK/image" -fs HFS+ -format UDRW -size 24m -ov "$WORK/rw.dmg" >/dev/null
hdiutil attach "$WORK/rw.dmg" -readwrite -noverify -noautoopen >/dev/null

# Positions are icon centres in points from the top-left of the window and
# match scripts/make-dmg-background.swift. The window is 640×400 plus the
# title bar.
osascript <<APPLESCRIPT
tell application "Finder"
    tell disk "$VOLUME"
        open
        set theWindow to container window
        set current view of theWindow to icon view
        set toolbar visible of theWindow to false
        set statusbar visible of theWindow to false
        set pathbar visible of theWindow to false
        set bounds of theWindow to {200, 120, 840, 548}
        set theOptions to icon view options of theWindow
        set arrangement of theOptions to not arranged
        set icon size of theOptions to 112
        set text size of theOptions to 13
        set label position of theOptions to bottom
        set background picture of theOptions to file ".background:background.tiff"
        set position of item "GoodScroll.app" to {170, 200}
        set position of item "Applications" to {470, 200}
        update without registering applications
        delay 1
        close
        open
        delay 1
        close
    end tell
end tell
APPLESCRIPT

# Finder writes the layout a moment after the window closes.
for _ in $(seq 1 20); do
    [ -s "$MOUNT/.DS_Store" ] && break
    sleep 0.5
done
[ -s "$MOUNT/.DS_Store" ] || { echo "Finder did not save the window layout" >&2; exit 1; }

# The volume icon goes in last: Finder removes it while laying out the window.
cp Resources/AppIcon.icns "$MOUNT/.VolumeIcon.icns"
SetFile -a C "$MOUNT"
sync

hdiutil detach "$MOUNT" -quiet
rm -f "$OUT"
hdiutil convert "$WORK/rw.dmg" -format UDZO -imagekey zlib-level=9 -o "$OUT" >/dev/null
echo "Wrote $OUT"
