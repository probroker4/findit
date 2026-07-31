#!/bin/bash
# Builds FindIt via Swift Package Manager and wraps the binary in a proper
# FindIt.app bundle so macOS treats it as a real app for TCC purposes
# (Full Disk Access, hotkey/accessibility prompts, etc).
#
# Usage: ./Scripts/build_app.sh [debug|release]

set -euo pipefail

CONFIG="${1:-release}"
ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT_DIR"

echo "==> Building FindIt ($CONFIG)…"
swift build -c "$CONFIG"

BIN_PATH="$(swift build -c "$CONFIG" --show-bin-path)/FindIt"
APP_DIR="$ROOT_DIR/build/FindIt.app"
CONTENTS_DIR="$APP_DIR/Contents"
MACOS_DIR="$CONTENTS_DIR/MacOS"
RESOURCES_DIR="$CONTENTS_DIR/Resources"

echo "==> Assembling app bundle at $APP_DIR"
rm -rf "$APP_DIR"
mkdir -p "$MACOS_DIR" "$RESOURCES_DIR"

cp "$BIN_PATH" "$MACOS_DIR/FindIt"
cp "$ROOT_DIR/Resources/Info.plist" "$CONTENTS_DIR/Info.plist"

# Prefer a real "Apple Development" identity (from an Apple ID added in Xcode > Settings >
# Accounts — a free personal team is enough) so the bundle is signed the same way Xcode's
# automatic signing would sign it. Falls back to ad-hoc if none is configured. Either way the
# identity stays stable across rebuilds, which keeps macOS TCC (Full Disk Access, Apple
# Intelligence) grants from being forgotten every time you rebuild.
IDENTITY="$(security find-identity -v -p codesigning 2>/dev/null | grep "Apple Development" | head -1 | sed -E 's/.*"(.*)"/\1/' || true)"
if [ -z "$IDENTITY" ]; then
    echo "==> No Apple Development identity found — falling back to ad-hoc signing"
    IDENTITY="-"
else
    echo "==> Code-signing with: $IDENTITY"
fi
codesign --force --deep --sign "$IDENTITY" "$APP_DIR"

echo "==> Done: $APP_DIR"
echo "    Run with:  open \"$APP_DIR\""
