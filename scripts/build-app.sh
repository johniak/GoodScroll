#!/bin/bash
# Builds build/GoodScroll.app.
#
#   scripts/build-app.sh [--universal] [--hardened] [--install]
#
#   --universal  build for Apple Silicon and Intel (needs full Xcode)
#   --hardened   sign with the hardened runtime and Apple's timestamp, as
#                notarization requires
#   --install    replace the copy in /Applications and launch it
#
# GOODSCROLL_SIGN_IDENTITY picks the signing identity (anything `codesign
# --sign` accepts). Without it the script uses an "Apple Development"
# identity if there is one, otherwise any valid identity, otherwise ad hoc.
set -euo pipefail
cd "$(dirname "$0")/.."

APP=build/GoodScroll.app
BUNDLE_ID=$(/usr/libexec/PlistBuddy -c "Print CFBundleIdentifier" Resources/Info.plist)

UNIVERSAL=0 HARDENED=0 INSTALL=0
for arg in "$@"; do
    case "$arg" in
        --universal) UNIVERSAL=1 ;;
        --hardened) HARDENED=1 ;;
        --install) INSTALL=1 ;;
        *) echo "unknown argument: $arg" >&2; exit 2 ;;
    esac
done

BUILD=(swift build -c release)
[ "$UNIVERSAL" = 1 ] && BUILD+=(--arch arm64 --arch x86_64)
"${BUILD[@]}"

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$("${BUILD[@]}" --show-bin-path)/GoodScroll" "$APP/Contents/MacOS/GoodScroll"
cp Resources/Info.plist "$APP/Contents/Info.plist"
cp Resources/AppIcon.icns "$APP/Contents/Resources/"
cp -R Resources/*.lproj "$APP/Contents/Resources/"

# A real identity keeps the Input Monitoring grant across rebuilds; ad hoc
# signing changes the app's identity every build, so macOS asks again.
IDENTITY=${GOODSCROLL_SIGN_IDENTITY:-}
if [ -z "$IDENTITY" ]; then
    IDENTITIES=$(security find-identity -v -p codesigning 2>/dev/null || true)
    IDENTITY=$(echo "$IDENTITIES" | awk '/Apple Development/ {print $2; exit}')
    [ -n "$IDENTITY" ] || IDENTITY=$(echo "$IDENTITIES" | awk '/^ *[0-9]+\)/ {print $2; exit}')
    [ -n "$IDENTITY" ] || IDENTITY=-
fi
SIGN=(codesign --force --sign "$IDENTITY" --identifier "$BUNDLE_ID")
[ "$HARDENED" = 1 ] && SIGN+=(--options runtime --timestamp)
"${SIGN[@]}" "$APP"
codesign --verify --strict "$APP"
[ "$IDENTITY" = "-" ] && echo "Signed ad hoc" || echo "Signed with a local identity"
echo "Built $APP ($(lipo -archs "$APP/Contents/MacOS/GoodScroll"))"

if [ "$INSTALL" = 1 ]; then
    osascript -e "quit app id \"$BUNDLE_ID\"" 2>/dev/null || true
    sleep 1
    rm -rf /Applications/GoodScroll.app
    cp -R "$APP" /Applications/GoodScroll.app
    open /Applications/GoodScroll.app
    echo "Installed and launched /Applications/GoodScroll.app"
fi
