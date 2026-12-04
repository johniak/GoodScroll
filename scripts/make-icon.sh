#!/bin/bash
# Regenerates Resources/AppIcon.icns and docs/assets/icon.png from
# scripts/make-icon.swift. Only needed when the icon design changes.
set -euo pipefail
cd "$(dirname "$0")/.."

WORK=$(mktemp -d)
trap 'rm -rf "$WORK"' EXIT

swift scripts/make-icon.swift "$WORK/icon.png"
mkdir "$WORK/AppIcon.iconset"
for size in 16 32 128 256 512; do
    sips -z "$size" "$size" "$WORK/icon.png" --out "$WORK/AppIcon.iconset/icon_${size}x${size}.png" >/dev/null
    sips -z $((size * 2)) $((size * 2)) "$WORK/icon.png" --out "$WORK/AppIcon.iconset/icon_${size}x${size}@2x.png" >/dev/null
done
iconutil --convert icns "$WORK/AppIcon.iconset" --output Resources/AppIcon.icns
mkdir -p docs/assets
sips -z 256 256 "$WORK/icon.png" --out docs/assets/icon.png >/dev/null
echo "Wrote Resources/AppIcon.icns and docs/assets/icon.png"
