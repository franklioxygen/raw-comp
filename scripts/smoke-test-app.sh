#!/usr/bin/env bash
# Checks that a packaged app is signed correctly and keeps running after launch.
# Catches missing resources and frameworks, which only show up in the bundled app.

set -euo pipefail

APP="${1:?Usage: smoke-test-app.sh path/to/RawComp.app}"
SECONDS_TO_RUN="${SECONDS_TO_RUN:-8}"
EXECUTABLE="$APP/Contents/MacOS/$(/usr/libexec/PlistBuddy -c 'Print :CFBundleExecutable' "$APP/Contents/Info.plist")"
WORK_DIR="$(mktemp -d)"
PID=""

cleanup() {
  [[ -z "$PID" ]] || kill "$PID" 2>/dev/null || true
  rm -rf "$WORK_DIR"
}
trap cleanup EXIT

codesign --verify --deep --strict "$APP"

# A home folder of its own keeps the test away from the settings and sessions of an installed copy.
CFFIXED_USER_HOME="$WORK_DIR" "$EXECUTABLE" >"$WORK_DIR/output.log" 2>&1 &
PID=$!

for ((second = 0; second < SECONDS_TO_RUN; second++)); do
  sleep 1
  if ! kill -0 "$PID" 2>/dev/null; then
    status=0
    wait "$PID" || status=$?
    PID=""
    echo "error: the app quit after launch (exit status $status)" >&2
    cat "$WORK_DIR/output.log" >&2
    exit 1
  fi
done

echo "The app launched and kept running for $SECONDS_TO_RUN seconds."
