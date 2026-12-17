#!/usr/bin/env bash
# Capture one screenshot per tab in the iOS Simulator.
# Run by the Codemagic `screenshots` workflow; no Apple
# Developer account or signing needed.
# Output: screenshots/BankrollMate-tab<n>.png
set -uo pipefail

APP="BankrollMate"
BUNDLE_ID="com.bankrollmate.app"
TAB_COUNT=4

echo "== Building $APP for iOS Simulator (unsigned) =="
if ! xcodebuild build \
    -project "$APP.xcodeproj" \
    -scheme "$APP" \
    -sdk iphonesimulator \
    -destination 'generic/platform=iOS Simulator' \
    -derivedDataPath build \
    CODE_SIGNING_ALLOWED=NO; then
  echo "ERROR: xcodebuild failed"
  exit 1
fi

APP_PATH="$(find build/Build/Products -maxdepth 2 -name "$APP.app" | head -n 1)"
if [ -z "$APP_PATH" ]; then
  echo "ERROR: $APP.app not found under build/Build/Products"
  exit 1
fi
echo "Built: $APP_PATH"

echo "== Picking an iPhone simulator =="
UDID="$(xcrun simctl list devices available \
  | grep -E 'iPhone' \
  | head -n 1 \
  | grep -oE '[0-9A-Fa-f]{8}-[0-9A-Fa-f-]{27,}' \
  | head -n 1)"
if [ -z "$UDID" ]; then
  echo "ERROR: no available iPhone simulator"
  xcrun simctl list devices available
  exit 1
fi
echo "Simulator: $UDID"
xcrun simctl boot "$UDID" 2>/dev/null || true
xcrun simctl bootstatus "$UDID" -b

echo "== Installing $APP =="
xcrun simctl install booted "$APP_PATH"

# Pre-grant permissions so system dialogs do not cover the UI.
# Services the app does not use simply fail and are ignored.
for service in location microphone; do
  xcrun simctl privacy booted grant "$service" "$BUNDLE_ID" 2>/dev/null || true
done
# Clean status bar for readable screenshots.
xcrun simctl status_bar booted override \
  --time "9:41" --batteryState charged --batteryLevel 100 2>/dev/null || true

mkdir -p screenshots
captured=0
for ((i = 0; i < TAB_COUNT; i++)); do
  echo "== Tab $i =="
  xcrun simctl terminate booted "$BUNDLE_ID" 2>/dev/null || true
  if ! xcrun simctl launch booted "$BUNDLE_ID" -screenshotTab "$i"; then
    echo "WARNING: launch failed for tab $i, continuing"
    continue
  fi
  sleep 5
  if xcrun simctl io booted screenshot "screenshots/$APP-tab$i.png"; then
    captured=$((captured + 1))
  else
    echo "WARNING: screenshot failed for tab $i, continuing"
  fi
done
xcrun simctl terminate booted "$BUNDLE_ID" 2>/dev/null || true

echo "== Captured $captured of $TAB_COUNT screenshots =="
ls -la screenshots/
if [ "$captured" -eq 0 ]; then
  echo "ERROR: no screenshots captured"
  exit 1
fi
