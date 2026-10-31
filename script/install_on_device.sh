#!/bin/zsh
# Restore and re-sign the checked-out ScreenPilot version for a connected iPhone.
set -euo pipefail
cd "$(dirname "$0")/.."
device_id="${1:-}"
if [[ -z "$device_id" ]]; then
  print -u2 'Usage: ./script/install_on_device.sh <iPhone-UDID> [Apple-Team-ID]'
  print -u2 'Find the UDID with: xcrun devicectl list devices'
  exit 64
fi
team_args=()
if [[ -n "${2:-}" ]]; then team_args+=("DEVELOPMENT_TEAM=$2"); fi
build_dir="$PWD/work/DeviceInstall"
xcodebuild -project ScreenPilot.xcodeproj -scheme ScreenPilot -configuration Debug \
  -sdk iphoneos -destination "id=$device_id" -derivedDataPath "$build_dir" \
  -clonedSourcePackagesDirPath work/SourcePackages \
  -allowProvisioningUpdates -allowProvisioningDeviceRegistration "${team_args[@]}" build
app_path="$build_dir/Build/Products/Debug-iphoneos/ScreenPilot.app"
codesign --verify --deep --strict "$app_path"
xcrun devicectl device install app --device "$device_id" "$app_path"
bundle_id=$(/usr/libexec/PlistBuddy -c 'Print CFBundleIdentifier' "$app_path/Info.plist")
if ! xcrun devicectl device process launch --device "$device_id" "$bundle_id"; then
  print -u2 'App installed. If iOS requests developer trust, confirm it on the iPhone and open ScreenPilot again.'
  exit 1
fi
