#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
: "${SIGNING_IDENTITY:?Set your Developer ID Application identity}"
: "${NOTARY_PROFILE:?Set your notarytool profile name}"
mkdir -p release
python3 scripts/sign-release.py
ditto -c -k --sequesterRsrc --keepParent dist/L1001.app release/L1001-submit.zip
xcrun notarytool submit release/L1001-submit.zip --keychain-profile "$NOTARY_PROFILE" --wait --output-format json > release/notarization.json
python3 -c 'import json; assert json.load(open("release/notarization.json"))["status"] == "Accepted"'
xcrun stapler staple dist/L1001.app
xcrun stapler validate dist/L1001.app
codesign --verify --deep --strict dist/L1001.app
spctl --assess --type execute --verbose=2 dist/L1001.app
ditto -c -k --sequesterRsrc --keepParent dist/L1001.app release/L1001-0.1-macOS-arm64.zip
(cd release && shasum -a 256 L1001-0.1-macOS-arm64.zip > SHA256SUMS.txt)
