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

for resource in Assets.car PrivacyInfo.xcprivacy; do
  if [[ ! -f "$APP/$resource" ]]; then
    echo "Missing release resource: $resource" >&2
    exit 1
  fi
done

if [[ -e "$APP/cafe.png" ]]; then
  echo "Simulator cafe sample must not be present in the release archive." >&2
  exit 1
fi

echo "Unsigned iOS release archive preflight passed."
echo "Bundle identifier: $BUNDLE_ID"
echo "AppIcon and privacy manifest: present"
echo "Simulator cafe sample: absent"
echo "Archive path: $ARCHIVE_PATH"
echo "This archive is not a signed distribution or TestFlight upload."
