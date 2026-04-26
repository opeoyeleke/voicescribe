#!/bin/bash
set -euo pipefail

# Run from the package root (where Package.swift lives), regardless of where
# the script was invoked from.
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$SCRIPT_DIR/.."

# Build release configuration. Pipe through xcbeautify if installed.
if command -v xcbeautify > /dev/null; then
    swift build -c release 2>&1 | xcbeautify
else
    swift build -c release
fi

APP=".build/release/VoiceScribe.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS"
mkdir -p "$APP/Contents/Resources"
cp .build/release/VoiceScribe "$APP/Contents/MacOS/"
cp Resources/Info.plist "$APP/Contents/"
cp Resources/AppIcon.icns "$APP/Contents/Resources/"

# Sign with the stable self-signed identity if scripts/setup-signing.sh has
# been run; otherwise fall back to ad-hoc. Stable identity → permission grants
# (Accessibility, Microphone) survive across rebuilds.
SIGN_ID="VoiceScribe Dev"
if security find-identity -p codesigning | grep -q "$SIGN_ID"; then
    codesign --force --deep --sign "$SIGN_ID" "$APP" > /dev/null
else
    echo "warning: '$SIGN_ID' not in keychain — falling back to ad-hoc signing."
    echo "         Run scripts/setup-signing.sh once to stop AX permission churn."
    codesign --force --deep --sign - "$APP" > /dev/null
fi

echo ""
echo "Built: $APP"
echo "Run:   open $APP"
