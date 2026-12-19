#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
if [[ -z "${SIMULATOR_ID:-}" ]]; then
    SIMULATOR_ID=$(xcrun simctl list devices available -j | python3 -c '
import json, sys
devices = json.load(sys.stdin)["devices"]
phones = [d for k in sorted(devices, reverse=True) if ".iOS-" in k
          for d in devices[k] if d["name"].startswith("iPhone")]
if not phones:
    raise SystemExit("Install an iOS simulator runtime in Xcode.")
print(phones[0]["udid"])')
fi
xcodebuild -project Smartuse.xcodeproj -scheme Smartuse -jobs 2 \
  -destination "platform=iOS Simulator,id=$SIMULATOR_ID" \
  -parallel-testing-enabled NO test "$@"
