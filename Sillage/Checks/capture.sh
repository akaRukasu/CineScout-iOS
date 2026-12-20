#!/usr/bin/env bash
set -euo pipefail

preview_root="$RUNNER_TEMP/sillage-liquid-glass"
screenshots="$1"
mkdir -p "$preview_root" "$screenshots"
swiftc ../Checks/CheckScreenshot.swift -o "$preview_root/check-screenshot"
cp -R Sillage project.yml "$preview_root/"
sed -i '' '/^@main$/d' "$preview_root/Sillage/SillageApp.swift"
cp Checks/SillagePreview.swift "$preview_root/Sillage/"

device=$(xcrun simctl list devices available -j | jq -r '
  [.devices | to_entries[] | select(.key | contains("iOS-26"))
    | .value[] | select(.name == "iPhone 17 Pro") | .udid] | last // empty
')
test -n "$device"
trap 'xcrun simctl spawn "$device" log show --last 8m --style compact --predicate '\''process == "Sillage"'\'' > "$screenshots/simulator.log" 2>&1 || true
find "$HOME/Library/Logs/DiagnosticReports" -name "Sillage*" -exec cp {} "$screenshots/" \; 2>/dev/null || true' EXIT
xcrun simctl boot "$device"

cd "$preview_root"
xcodegen generate
xcodebuild -project Sillage.xcodeproj -scheme Sillage -configuration Debug \
  -sdk iphonesimulator -destination "generic/platform=iOS Simulator" -derivedDataPath build \
  ARCHS="$(uname -m)" ONLY_ACTIVE_ARCH=YES CODE_SIGNING_ALLOWED=NO build
xcrun simctl bootstatus "$device" -b

preview_app=build/Build/Products/Debug-iphonesimulator/Sillage.app
xcrun simctl install "$device" "$preview_app"
xcrun simctl status_bar "$device" override --time 9:41 --dataNetwork wifi --wifiMode active \
  --wifiBars 3 --cellularMode active --cellularBars 4 --batteryState discharging --batteryLevel 100

capture() {
  local path="$screenshots/$1"
  for attempt in 1 2 3 4; do
    xcrun simctl io "$device" screenshot "$path"
    if "$preview_root/check-screenshot" "$path"; then return 0; fi
    sleep 7
  done
  echo "The simulator did not render $1."
  return 1
}

xcrun simctl ui "$device" appearance dark
for screen in selection explorer melange playlists intelligente ecoute titres journal lancement; do
  xcrun simctl terminate "$device" com.akarukasu.sillage || true
  xcrun simctl launch "$device" com.akarukasu.sillage "--$screen"
  sleep 5
  capture "$screen.png"
done
