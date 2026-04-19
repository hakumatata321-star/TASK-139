#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")" && pwd)"
IOS_DIR="$ROOT/ios"
PROJECT="$IOS_DIR/MeridianOps.xcodeproj"
DERIVED="$IOS_DIR/build"
APP_PATH="$DERIVED/Build/Products/Debug-iphonesimulator/MeridianOps.app"
BUNDLE_ID="com.meridianops.app"

SIM_NAME="${SIM_NAME:-iPhone 17}"

resolve_udid() {
  if [[ -n "${SIM_UDID:-}" ]]; then
    echo "$SIM_UDID"
    return 0
  fi
  export SIM_NAME
  local udid
  udid="$(xcrun simctl list devices available | perl -ne 'if (/^\s*\Q$ENV{SIM_NAME}\E \(([A-F0-9-]+)\)/) { print "$1\n"; exit 0; }')"
  if [[ -z "${udid}" ]]; then
    echo "No simulator matching SIM_NAME='$SIM_NAME'. Set SIM_UDID or SIM_NAME." >&2
    echo "Available devices:" >&2
    xcrun simctl list devices available >&2
    exit 1
  fi
  echo "$udid"
}

main() {
  [[ -d "$PROJECT" ]] || { echo "Missing Xcode project: $PROJECT" >&2; exit 1; }

  local udid
  udid="$(resolve_udid)"

  echo "Booting simulator $udid (${SIM_NAME})..."
  xcrun simctl boot "$udid" 2>/dev/null || true
  open -a Simulator

  echo "Building MeridianOps (iphonesimulator)..."
  if [[ "${CLEAN:-}" == "1" ]]; then
    rm -rf "$DERIVED"
  fi
  (
    cd "$IOS_DIR"
    xcodebuild \
      -project MeridianOps.xcodeproj \
      -scheme MeridianOps \
      -configuration Debug \
      -destination "platform=iOS Simulator,id=$udid" \
      -derivedDataPath "$DERIVED" \
      ONLY_ACTIVE_ARCH=YES \
      build
  )

  [[ -d "$APP_PATH" ]] || { echo "Build failed: missing $APP_PATH" >&2; exit 1; }

  echo "Installing on simulator..."
  xcrun simctl install "$udid" "$APP_PATH"

  echo "Launching $BUNDLE_ID..."
  xcrun simctl launch "$udid" "$BUNDLE_ID"
  echo "Done."
}

main "$@"
