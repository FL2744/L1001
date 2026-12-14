#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
# Icon Composer fills the system tile on macOS 26+ and generates a legacy
# ICNS fallback for macOS 15. Keeping both avoids the gray inset frame.
mkdir -p build/native-icon
xcrun actool "$PWD/Assets/L1001.icon" --compile "$PWD/build/native-icon" \
  --platform macosx --minimum-deployment-target 15.0 --app-icon L1001 \
  --output-partial-info-plist "$PWD/build/native-icon/Info.plist" \
  --output-format human-readable-text > build/native-icon/compile.log
cp build/native-icon/L1001.icns Assets/L1001.icns
