#!/usr/bin/env bash
# Run the actual iOS unit tests on a Mac or a GitHub-hosted macOS runner.
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/.."

xcodebuild -version
# The unit test target requires iOS 26.1. Select an installed iPhone simulator
# rather than depending on a particular device name or point release.
device_id="$(xcrun simctl list devices available --json | python3 -c '
import json, sys
devices = json.load(sys.stdin)["devices"]
candidates = []
for runtime, entries in devices.items():
    if not runtime.startswith("com.apple.CoreSimulator.SimRuntime.iOS-"):
        continue
    version = tuple(int(part) for part in runtime.rsplit("iOS-", 1)[1].split("-"))
    if version < (26, 1):
        continue
    for entry in entries:
        if entry.get("isAvailable", True) and entry["name"].startswith("iPhone"):
            candidates.append((version, entry["name"], entry["udid"]))
if not candidates:
    sys.exit("No available iPhone simulator running iOS 26.1 or newer. Install a compatible iOS runtime.")
print(max(candidates)[2])
')"

work_dir="$(mktemp -d "${TMPDIR:-/tmp}/grindsheet-ci.XXXXXX")"
trap 'rm -rf "$work_dir"' EXIT
result_path="${RESULT_BUNDLE_PATH:-$work_dir/GrindSheet.xcresult}"
echo "Testing simulator $device_id"
xcodebuild \
    -project GrindSheet_Swift.xcodeproj \
    -scheme GrindSheet_Swift \
    -configuration Debug \
    -destination "platform=iOS Simulator,id=$device_id" \
    -destination-timeout 120 \
    -derivedDataPath "$work_dir/DerivedData" \
    -resultBundlePath "$result_path" \
    -onlyUsePackageVersionsFromResolvedFile \
    -only-testing:GrindSheet_SwiftTests \
    -parallel-testing-enabled NO \
    CODE_SIGNING_ALLOWED=NO \
    test
