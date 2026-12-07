#!/bin/bash
# Regenerates Resources/dmg-background.tiff (standard and Retina in one file)
# from scripts/make-dmg-background.swift. Only needed when the design changes.
set -euo pipefail
cd "$(dirname "$0")/.."

WORK=$(mktemp -d)
trap 'rm -rf "$WORK"' EXIT

swift scripts/make-dmg-background.swift "$WORK/background.png" 1
swift scripts/make-dmg-background.swift "$WORK/background@2x.png" 2
tiffutil -cathidpicheck "$WORK/background.png" "$WORK/background@2x.png" -out Resources/dmg-background.tiff
echo "Wrote Resources/dmg-background.tiff"
