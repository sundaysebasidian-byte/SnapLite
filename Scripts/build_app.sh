#!/bin/zsh
set -euo pipefail
ROOT="${0:A:h}/.."
cd "$ROOT"
swift build -c release --arch arm64
swift build -c release --arch x86_64
APP="$ROOT/outputs/SnapLite.app"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
lipo -create \
  "$ROOT/.build/arm64-apple-macosx/release/SnapLite" \
  "$ROOT/.build/x86_64-apple-macosx/release/SnapLite" \
  -output "$APP/Contents/MacOS/SnapLite"
cat > "$APP/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "https://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleDisplayName</key><string>SnapLite</string>
    <key>CFBundleExecutable</key><string>SnapLite</string>
    <key>CFBundleIdentifier</key><string>com.snaplite.app</string>
    <key>CFBundleName</key><string>SnapLite</string>
    <key>CFBundlePackageType</key><string>APPL</string>
    <key>CFBundleShortVersionString</key><string>0.1.0</string>
    <key>CFBundleVersion</key><string>1</string>
    <key>LSMinimumSystemVersion</key><string>13.0</string>
    <key>LSUIElement</key><true/>
    <key>NSHighResolutionCapable</key><true/>
    <key>NSScreenCaptureUsageDescription</key><string>SnapLite 需要屏幕录制权限来截取你选择的屏幕区域。</string>
</dict>
</plist>
PLIST
codesign --force --deep --sign - "$APP" >/dev/null
printf '%s\n' "$APP"
