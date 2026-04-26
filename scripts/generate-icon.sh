#!/bin/bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$SCRIPT_DIR/.."

WORK=".build/icon-work"
ICONSET="$WORK/AppIcon.iconset"
mkdir -p "$ICONSET"

MASTER="$WORK/master.png"
swift "$SCRIPT_DIR/generate-icon.swift" "$MASTER"

# All sizes the .iconset format requires
declare -a SIZES=(
    "16:icon_16x16.png"
    "32:icon_16x16@2x.png"
    "32:icon_32x32.png"
    "64:icon_32x32@2x.png"
    "128:icon_128x128.png"
    "256:icon_128x128@2x.png"
    "256:icon_256x256.png"
    "512:icon_256x256@2x.png"
    "512:icon_512x512.png"
    "1024:icon_512x512@2x.png"
)

for entry in "${SIZES[@]}"; do
    SIZE="${entry%%:*}"
    NAME="${entry##*:}"
    sips -z "$SIZE" "$SIZE" "$MASTER" --out "$ICONSET/$NAME" >/dev/null
done

iconutil -c icns "$ICONSET" -o Resources/AppIcon.icns
echo "Built: Resources/AppIcon.icns"
