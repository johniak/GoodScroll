#!/bin/bash
# Builds the downloadable release: a universal, Developer ID-signed, notarized
# GoodScroll.app inside a notarized disk image.
#
#   GOODSCROLL_NOTARY_PROFILE=<name> scripts/release.sh
#
# GOODSCROLL_NOTARY_PROFILE  the name given to `xcrun notarytool
#                            store-credentials`; the script never sees the
#                            Apple ID or its password, only this name
# GOODSCROLL_SIGN_IDENTITY   optional; defaults to "Developer ID Application",
#                            which matches the only such certificate in the
#                            keychain
#
# This sends the app to Apple's notary service and waits for the answer.
# Prints the path of the disk image on the last line.
set -euo pipefail
cd "$(dirname "$0")/.."

PROFILE=${GOODSCROLL_NOTARY_PROFILE:?set GOODSCROLL_NOTARY_PROFILE to a notarytool keychain profile}
export GOODSCROLL_SIGN_IDENTITY=${GOODSCROLL_SIGN_IDENTITY:-Developer ID Application}

APP=build/GoodScroll.app
VERSION=$(/usr/libexec/PlistBuddy -c "Print CFBundleShortVersionString" Resources/Info.plist)
DMG=build/GoodScroll-$VERSION.dmg
WORK=$(mktemp -d)
trap 'rm -rf "$WORK"' EXIT

# Sends one file to Apple and fails unless it comes back Accepted.
notarize() {
    xcrun notarytool submit "$1" --keychain-profile "$PROFILE" --wait --output-format json >"$WORK/answer.json"
    local status id
    status=$(plutil -extract status raw -o - "$WORK/answer.json")
    id=$(plutil -extract id raw -o - "$WORK/answer.json")
    if [ "$status" != Accepted ]; then
        xcrun notarytool log "$id" --keychain-profile "$PROFILE" >&2 || true
        echo "Apple did not accept $1: $status" >&2
        exit 1
    fi
    echo "Accepted by Apple: $1 ($id)" >&2
}

scripts/build-app.sh --universal --hardened >&2

# Nothing is sent before the signature is known to be what Apple requires.
DETAILS=$(codesign -dvv "$APP" 2>&1)
grep -q '^Authority=Developer ID Application: ' <<<"$DETAILS" || { echo "$APP is not signed with a Developer ID" >&2; exit 1; }
grep -Eq '^CodeDirectory .*flags=0x[0-9a-f]+\([^)]*runtime' <<<"$DETAILS" || { echo "$APP lacks the hardened runtime" >&2; exit 1; }
grep -q '^Timestamp=' <<<"$DETAILS" || { echo "$APP lacks Apple's timestamp" >&2; exit 1; }
[ "$(lipo -archs "$APP/Contents/MacOS/GoodScroll" | tr ' ' '\n' | sort | xargs)" = "arm64 x86_64" ] ||
    { echo "$APP is not universal" >&2; exit 1; }

# The app first, so the copy inside the image carries its own ticket and
# opens without a network connection.
ditto -c -k --keepParent "$APP" "$WORK/GoodScroll.zip"
notarize "$WORK/GoodScroll.zip"
xcrun stapler staple "$APP" >&2
xcrun stapler validate "$APP" >&2

# The image holds the app next to a link to /Applications: GoodScroll has to
# live there for its Input Monitoring grant and login item to stick.
mkdir "$WORK/image"
cp -R "$APP" "$WORK/image/"
ln -s /Applications "$WORK/image/Applications"
rm -f "$DMG"
hdiutil create -volname GoodScroll -srcfolder "$WORK/image" -format UDZO -ov "$DMG" >&2
codesign --force --sign "$GOODSCROLL_SIGN_IDENTITY" --timestamp "$DMG"
notarize "$DMG"
xcrun stapler staple "$DMG" >&2
xcrun stapler validate "$DMG" >&2

VERDICT=$(spctl --assess --type execute -vv "$APP" 2>&1) || { echo "Gatekeeper refuses $APP: $VERDICT" >&2; exit 1; }
grep -q '^source=Notarized Developer ID$' <<<"$VERDICT" || { echo "Unexpected Gatekeeper verdict: $VERDICT" >&2; exit 1; }
spctl --assess --type open --context context:primary-signature -vv "$DMG" >&2

shasum -a 256 "$DMG" >&2
echo "$DMG"
