#!/bin/bash
# Builds build/GoodScroll.app. With --install, also replaces the copy in
# /Applications and launches it.
set -euo pipefail
cd "$(dirname "$0")/.."

APP=build/GoodScroll.app
BUNDLE_ID=dev.goodscroll.app

swift build -c release
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS"
cp "$(swift build -c release --show-bin-path)/GoodScroll" "$APP/Contents/MacOS/GoodScroll"
cp Resources/Info.plist "$APP/Contents/Info.plist"

# A real identity keeps the Input Monitoring grant across rebuilds; ad hoc
# signing changes the app's identity every build, so macOS asks again.
IDENTITIES=$(security find-identity -v -p codesigning 2>/dev/null || true)
IDENTITY=$(echo "$IDENTITIES" | awk '/Apple Development/ {print $2; exit}')
[ -n "$IDENTITY" ] || IDENTITY=$(echo "$IDENTITIES" | awk '/^ *[0-9]+\)/ {print $2; exit}')
[ -n "$IDENTITY" ] || IDENTITY=-
codesign --force --sign "$IDENTITY" --identifier "$BUNDLE_ID" "$APP"
[ "$IDENTITY" = "-" ] && echo "Signed ad hoc" || echo "Signed with a local identity"
echo "Built $APP"

if [ "${1:-}" = "--install" ]; then
    osascript -e "quit app id \"$BUNDLE_ID\"" 2>/dev/null || true
    sleep 1
    rm -rf /Applications/GoodScroll.app
    cp -R "$APP" /Applications/GoodScroll.app
    open /Applications/GoodScroll.app
    echo "Installed and launched /Applications/GoodScroll.app"
fi
