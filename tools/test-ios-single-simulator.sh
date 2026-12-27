#!/bin/bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"
PROJECT="$PROJECT_ROOT/client/ios/Nowgether.xcodeproj"
SCHEME="Nowgether"
DESTINATION="platform=iOS Simulator,name=iPhone 17 Pro"
DERIVED_DATA="${DERIVED_DATA:-${TMPDIR:-/tmp}/nowgether-ios-single-simulator}"
RESULT_BUNDLE="${RESULT_BUNDLE:-${TMPDIR:-/tmp}/nowgether-ios-tests.xcresult}"

if ! command -v xcodebuild >/dev/null 2>&1; then
  echo "xcodebuild is required. Run this script on a Mac with Xcode." >&2
  exit 2
fi

if ! xcrun simctl list devices available | grep -Fq "iPhone 17 Pro ("; then
  echo "The iPhone 17 Pro simulator runtime is unavailable in the selected Xcode." >&2
  exit 2
fi

if [[ -e "$RESULT_BUNDLE" ]]; then
  echo "Result bundle already exists. Set RESULT_BUNDLE to a new path or move the old result." >&2
  exit 2
fi

echo "Running Nowgether tests on one iPhone 17 Pro simulator."
xcodebuild \
  -project "$PROJECT" \
  -scheme "$SCHEME" \
  -destination "$DESTINATION" \
  -derivedDataPath "$DERIVED_DATA" \
  -resultBundlePath "$RESULT_BUNDLE" \
  -parallel-testing-enabled NO \
  -maximum-concurrent-test-simulator-destinations 1 \
  "$@" test
