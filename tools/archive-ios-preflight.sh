#!/bin/bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"
PROJECT="$PROJECT_ROOT/client/ios/Nowgether.xcodeproj"
ARCHIVE_PATH="${ARCHIVE_PATH:-${TMPDIR:-/tmp}/nowgether-release-preflight.xcarchive}"

if ! command -v xcodebuild >/dev/null 2>&1; then
  echo "xcodebuild is required. Run this script on a Mac with Xcode." >&2
  exit 2
fi

if [[ -e "$ARCHIVE_PATH" ]]; then
  echo "Archive path already exists. Set ARCHIVE_PATH to a new location or move the old archive." >&2
  exit 2
fi

xcodebuild \
  -project "$PROJECT" \
  -scheme Nowgether \
  -configuration Release \
  -destination 'generic/platform=iOS' \
  -archivePath "$ARCHIVE_PATH" \
  -parallel-testing-enabled NO \
  CODE_SIGNING_ALLOWED=NO \
  archive

APP="$ARCHIVE_PATH/Products/Applications/Nowgether.app"
if [[ ! -d "$APP" ]]; then
  echo "Release app was not found in the archive." >&2
  exit 1
fi

BUNDLE_ID=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$APP/Info.plist")
if [[ "$BUNDLE_ID" != 'com.nowgether.app' ]]; then
  echo "Unexpected bundle identifier in archive: $BUNDLE_ID" >&2
  exit 1
fi

for key in NSCameraUsageDescription NSMotionUsageDescription NSPhotoLibraryAddUsageDescription; do
  description=$(/usr/libexec/PlistBuddy -c "Print :$key" "$APP/Info.plist" 2>/dev/null || true)
  if [[ ! "$description" =~ [^[:space:]] ]]; then
    echo "Missing permission description for $key" >&2
    exit 1
  fi
done
if /usr/libexec/PlistBuddy -c 'Print :NSPhotoLibraryUsageDescription' "$APP/Info.plist" >/dev/null 2>&1; then
  echo "Unexpected Photos read access declaration" >&2
  exit 1
fi
echo "Camera, motion and add-only Photos descriptions verified"

for resource in Assets.car PrivacyInfo.xcprivacy Settings.bundle/{Root.plist,en.lproj/Root.strings,ko.lproj/Root.strings}; do
  if [[ ! -f "$APP/$resource" ]]; then
    echo "Missing release resource: $resource" >&2
    exit 1
  fi
done

SETTINGS="$APP/Settings.bundle"
plutil -lint "$SETTINGS/Root.plist" "$SETTINGS/"*.lproj/Root.strings >/dev/null
index=0
while /usr/libexec/PlistBuddy -c "Print :PreferenceSpecifiers:$index" "$SETTINGS/Root.plist" >/dev/null 2>&1; do
  path=":PreferenceSpecifiers:$index"
  key=$(/usr/libexec/PlistBuddy -c "Print $path:Key" "$SETTINGS/Root.plist" 2>/dev/null || true)
  if [[ "$key" == coachEnabled ]]; then
    break
  fi
  index=$((index + 1))
done
if [[ "${key:-}" != coachEnabled ]] ||
   [[ "$(/usr/libexec/PlistBuddy -c "Print $path:Type" "$SETTINGS/Root.plist")" != PSToggleSwitchSpecifier ]] ||
   [[ "$(/usr/libexec/PlistBuddy -c "Print $path:DefaultValue" "$SETTINGS/Root.plist")" != true ]]; then
  echo "Shooting guidance must be available and enabled by default." >&2
  exit 1
fi

if [[ -e "$APP/cafe.png" ]]; then
  echo "Simulator cafe sample must not be present in the release archive." >&2
  exit 1
fi

echo "Unsigned iOS release archive preflight passed."
echo "Bundle identifier: $BUNDLE_ID"
echo "AppIcon and privacy manifest: present"
echo "Shooting guidance toggle and localized settings: present"
echo "Simulator cafe sample: absent"
echo "Archive path: $ARCHIVE_PATH"
echo "This archive is not a signed distribution or TestFlight upload."
