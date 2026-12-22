#!/usr/bin/env bash
# Build RawComp and launch as a real .app bundle (fixes missing CFBundleIdentifier in Xcode console).
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
APP_NAME="RawComp"
APP="$ROOT/dist/${APP_NAME}-Debug.app"
BIN="$ROOT/.build/debug/${APP_NAME}"
PLIST_SRC="$ROOT/Sources/RawComp/Info.plist"

cd "$ROOT"
swift build -c debug

RESOURCE_BUNDLE="$ROOT/.build/debug/${APP_NAME}_${APP_NAME}.bundle"
[[ -d "$RESOURCE_BUNDLE" ]] || { echo "ERROR: resource bundle not found: $RESOURCE_BUNDLE" >&2; exit 1; }

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"

cp "$BIN" "$APP/Contents/MacOS/$APP_NAME"
cp "$PLIST_SRC" "$APP/Contents/Info.plist"

cp -R "$RESOURCE_BUNDLE" "$APP/Contents/Resources/"

# Sparkle (SwiftPM debug link path)
SPARKLE_FW="$(find "$ROOT/.build" -name 'Sparkle.framework' -print -quit 2>/dev/null || true)"
if [[ -n "$SPARKLE_FW" ]]; then
  mkdir -p "$APP/Contents/Frameworks"
  rsync -a "$SPARKLE_FW" "$APP/Contents/Frameworks/"
  install_name_tool -add_rpath "@executable_path/../Frameworks" "$APP/Contents/MacOS/$APP_NAME" 2>/dev/null || true
fi

# install_name_tool (and copying the binary) invalidates the original ad-hoc code
# signature, which makes macOS kill the process on launch with
# "SIGKILL (Code Signature Invalid)". Re-sign the bundle ad-hoc so it runs.
codesign --force --deep --sign - "$APP" >/dev/null 2>&1 || true

echo "Launching $APP"
open "$APP"
