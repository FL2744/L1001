#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p build/token_cache dist
PYTHON_BIN="${PYTHON_BIN:-$PWD/.venv/bin/python}"
export TIKTOKEN_CACHE_DIR="$PWD/build/token_cache"
"$PYTHON_BIN" -c 'import tiktoken; tiktoken.get_encoding("o200k_base")'
"$PYTHON_BIN" -m PyInstaller --noconfirm --clean --onedir --name l1001-engine \
  --distpath build/engine-dist --workpath build/pyinstaller --specpath build \
  --collect-all tiktoken_ext --collect-all markdown --collect-all docx \
  --add-data "$PWD/build/token_cache:token_cache" engine/bridge.py
./scripts/build-icon.sh
swift build -c release
APP="$PWD/dist/L1001.app"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp .build/release/L1001 "$APP/Contents/MacOS/L1001"
cp Assets/L1001.icns "$APP/Contents/Resources/L1001.icns"
cp build/native-icon/Assets.car "$APP/Contents/Resources/Assets.car"
# ditto updates the bundled runtime while preserving executable modes and links.
rm -rf "$APP/Contents/Resources/engine"
ditto build/engine-dist/l1001-engine "$APP/Contents/Resources/engine"
cat > "$APP/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleName</key><string>L1001</string>
<key>CFBundleDisplayName</key><string>L1001</string>
<key>CFBundleIdentifier</key><string>edu.vt.l1001.native</string>
<key>CFBundleIconFile</key><string>L1001</string>
<key>CFBundleIconName</key><string>L1001</string>
<key>CFBundleExecutable</key><string>L1001</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleShortVersionString</key><string>0.1</string>
<key>CFBundleVersion</key><string>3</string>
<key>LSMinimumSystemVersion</key><string>15.0</string>
<key>NSHighResolutionCapable</key><true/>
<key>NSPrincipalClass</key><string>NSApplication</string>
</dict></plist>
PLIST
codesign --force --deep --sign - "$APP"
echo "Built $APP"
