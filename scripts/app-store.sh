#!/usr/bin/env bash
# Builds RawComp for the Mac App Store.

set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
PROJECT="$ROOT_DIR/AppStore/RawComp.xcodeproj"
EXPORT_OPTIONS="$ROOT_DIR/AppStore/ExportOptions.plist"
DERIVED_DATA_PATH="$ROOT_DIR/.build/app-store"
ARCHIVE_PATH="$ROOT_DIR/.build/app-store/RawComp.xcarchive"
OUTPUT_DIR="$ROOT_DIR/dist/app-store"

usage() {
  cat <<'USAGE'
Usage: ./scripts/app-store.sh check|export|upload

  check    Archive without an Apple account and verify the result.
  export   Archive, sign and save the installer package in dist/app-store.
  upload   Archive, sign and upload the build to App Store Connect.

export and upload use the Apple account that is signed in to Xcode. They register the bundle
identifier and create certificates and profiles in that account when they are missing.

To use an App Store Connect API key instead, as the App Store workflow does, set all of:
  ASC_API_KEY_PATH    Absolute path of the AuthKey_<key ID>.p8 file
  ASC_API_KEY_ID      Key ID
  ASC_API_ISSUER_ID   Issuer ID
USAGE
}

fail() {
  printf 'error: %s\n' "$1" >&2
  exit 1
}

# Fills PROVISIONING_ARGS with what xcodebuild needs to sign for the App Store.
prepare_provisioning() {
  local name

  PROVISIONING_ARGS=(-allowProvisioningUpdates)
  if [[ -z "${ASC_API_KEY_PATH:-}${ASC_API_KEY_ID:-}${ASC_API_ISSUER_ID:-}" ]]; then
    return
  fi

  for name in ASC_API_KEY_PATH ASC_API_KEY_ID ASC_API_ISSUER_ID; do
    [[ -n "${!name:-}" ]] || fail "$name is not set."
  done
  [[ -f "$ASC_API_KEY_PATH" ]] || fail "There is no API key file at ASC_API_KEY_PATH."

  PROVISIONING_ARGS+=(
    -authenticationKeyPath "$ASC_API_KEY_PATH"
    -authenticationKeyID "$ASC_API_KEY_ID"
    -authenticationKeyIssuerID "$ASC_API_ISSUER_ID"
  )
}

archive() {
  rm -rf "$ARCHIVE_PATH"
  xcodebuild archive \
    -project "$PROJECT" \
    -scheme RawComp \
    -destination "generic/platform=macOS" \
    -derivedDataPath "$DERIVED_DATA_PATH" \
    -archivePath "$ARCHIVE_PATH" \
    -quiet \
    "$@"
}

verify_archive() {
  local app="$ARCHIVE_PATH/Products/Applications/RawComp.app"
  local binary="$app/Contents/MacOS/RawComp"
  local entitlements
  local arch
  local key

  [[ -d "$app" ]] || fail "The archive contains no app."
  codesign --verify --deep --strict "$app"

  entitlements="$(codesign -d --entitlements - --xml "$app" 2>/dev/null)"
  [[ "$entitlements" == *com.apple.security.app-sandbox* ]] || fail "The app is not sandboxed."
  [[ "$entitlements" != *get-task-allow* ]] || fail "The app allows debugging."

  for arch in arm64 x86_64; do
    lipo "$binary" -verify_arch "$arch" || fail "The app does not support ${arch}."
  done

  # The App Store does not accept apps that update themselves.
  if otool -L "$binary" | grep -q Sparkle || [[ -e "$app/Contents/Frameworks/Sparkle.framework" ]]; then
    fail "The app contains Sparkle."
  fi

  for key in CFBundleIdentifier CFBundleShortVersionString CFBundleVersion CFBundleIconName \
    LSApplicationCategoryType LSMinimumSystemVersion ITSAppUsesNonExemptEncryption; do
    /usr/libexec/PlistBuddy -c "Print :$key" "$app/Contents/Info.plist" >/dev/null 2>&1 \
      || fail "Info.plist has no ${key}."
  done

  [[ -f "$app/Contents/Resources/PrivacyInfo.xcprivacy" ]] || fail "The privacy manifest is missing."
  [[ -f "$app/Contents/Resources/AppIcon.icns" ]] || fail "The app icon is missing."
}

export_archive() {
  local destination="$1"
  local options="$DERIVED_DATA_PATH/ExportOptions.plist"

  cp "$EXPORT_OPTIONS" "$options"
  /usr/libexec/PlistBuddy -c "Set :destination ${destination}" "$options"
  xcodebuild -exportArchive \
    -archivePath "$ARCHIVE_PATH" \
    -exportOptionsPlist "$options" \
    -exportPath "$OUTPUT_DIR" \
    "${PROVISIONING_ARGS[@]}"
}

case "${1:-}" in
  check)
    archive CODE_SIGN_STYLE=Manual CODE_SIGN_IDENTITY=- DEVELOPMENT_TEAM=
    verify_archive
    printf 'The archive is ready for the App Store, apart from its signature.\n'
    ;;
  export | upload)
    prepare_provisioning
    archive "${PROVISIONING_ARGS[@]}"
    verify_archive
    export_archive "$1"
    ;;
  *)
    usage
    exit 1
    ;;
esac
