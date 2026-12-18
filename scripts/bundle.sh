#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT_DIR"

if [ -d "/Applications/Xcode.app/Contents/Developer" ]; then
    export DEVELOPER_DIR="/Applications/Xcode.app/Contents/Developer"
fi

CONFIG="${BUILD_CONFIG:-release}"
RUN_AFTER=0
for arg in "$@"; do
    case "$arg" in
        --debug) CONFIG="debug" ;;
        --release) CONFIG="release" ;;
        --run) RUN_AFTER=1 ;;
    esac
done

echo "==> Building Daozai ($CONFIG)..."
swift build -c "$CONFIG"

BIN_PATH="$(swift build -c "$CONFIG" --show-bin-path)/Daozai"
APP_DIR="$ROOT_DIR/build/Daozai.app"
CONTENTS_DIR="$APP_DIR/Contents"
MACOS_DIR="$CONTENTS_DIR/MacOS"
RESOURCES_DIR="$CONTENTS_DIR/Resources"

rm -rf "$APP_DIR"
mkdir -p "$MACOS_DIR" "$RESOURCES_DIR"
cp "$BIN_PATH" "$MACOS_DIR/Daozai"
if [ -f "$ROOT_DIR/assets/AppIcon.icns" ]; then
    cp "$ROOT_DIR/assets/AppIcon.icns" "$RESOURCES_DIR/AppIcon.icns"
fi

cat > "$CONTENTS_DIR/Info.plist" << 'EOF'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleDevelopmentRegion</key>
    <string>zh_CN</string>
    <key>CFBundleDisplayName</key>
    <string>岛仔</string>
    <key>CFBundleExecutable</key>
    <string>Daozai</string>
    <key>CFBundleIconFile</key>
    <string>AppIcon</string>
    <key>CFBundleIdentifier</key>
    <string>com.daozai.macos</string>
    <key>CFBundleInfoDictionaryVersion</key>
    <string>6.0</string>
    <key>CFBundleName</key>
    <string>Daozai</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>CFBundleShortVersionString</key>
    <string>0.2.0</string>
    <key>CFBundleVersion</key>
    <string>2</string>
    <key>LSMinimumSystemVersion</key>
    <string>14.0</string>
    <key>LSUIElement</key>
    <true/>
    <key>NSHighResolutionCapable</key>
    <true/>
    <key>NSCalendarsFullAccessUsageDescription</key>
    <string>岛仔需要读取您的系统日历以在信息岛中展示今日日程与会议提醒。</string>
    <key>NSCalendarsUsageDescription</key>
    <string>岛仔需要读取您的系统日历以在信息岛中展示今日日程与会议提醒。</string>
    <key>NSAppleEventsUsageDescription</key>
    <string>岛仔需要与 Apple Music、Spotify 等播放器通信以显示正在播放的歌曲与控制切歌。</string>
    <key>NSBluetoothAlwaysUsageDescription</key>
    <string>岛仔需要访问蓝牙状态以展示已连接的耳机、键盘、鼠标等无线设备电量。</string>
</dict>
</plist>
EOF

# Use an explicit signing identity via CODESIGN_IDENTITY (recommended so macOS TCC permissions
# survive rebuilds); otherwise default to fast ad-hoc signing (-).
SIGN_IDENTITY="${CODESIGN_IDENTITY:--}"
if [ "$SIGN_IDENTITY" != "-" ]; then
    echo "==> Signing with identity: $SIGN_IDENTITY"
    if ! codesign --force --deep --sign "$SIGN_IDENTITY" "$APP_DIR"; then
        echo "==> Signing with $SIGN_IDENTITY failed; falling back to ad-hoc signature (-)"
        codesign --force --deep --sign - "$APP_DIR" >/dev/null 2>&1 || true
    fi
else
    codesign --force --deep --sign - "$APP_DIR" >/dev/null 2>&1 || true
fi

touch "$APP_DIR"
echo "==> Packaged successfully: $APP_DIR"
if [ "$RUN_AFTER" -eq 1 ]; then
    echo "==> Launching Daozai.app..."
    if pkill -x Daozai >/dev/null 2>&1; then
        sleep 0.5
    fi
    open "$APP_DIR"
fi
