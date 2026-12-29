#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT_DIR"

if [ -z "${DEVELOPER_DIR:-}" ] && [ -d "/Applications/Xcode.app/Contents/Developer" ]; then
    export DEVELOPER_DIR="/Applications/Xcode.app/Contents/Developer"
fi

CONFIG="${BUILD_CONFIG:-release}"
VERSION="${APP_VERSION:-1.1.0}"
BUILD_NUMBER="${APP_BUILD_NUMBER:-12}"
ARCH_MODE="${ARCH_MODE:-native}"   # native | arm64 | universal
RUN_AFTER=0
MAKE_DIST=0

while [ $# -gt 0 ]; do
    case "$1" in
        --debug) CONFIG="debug" ;;
        --release) CONFIG="release" ;;
        --run) RUN_AFTER=1 ;;
        --dist) MAKE_DIST=1 ;;
        --universal) ARCH_MODE="universal" ;;
        --version)
            shift
            VERSION="${1#v}"
            ;;
        --build-number)
            shift
            BUILD_NUMBER="$1"
            ;;
        *)
            echo "Unknown option: $1" >&2
            exit 1
            ;;
    esac
    shift
done

echo "==> Building Daozai ($CONFIG, v$VERSION, arch=$ARCH_MODE)..."

ARCH_LABEL="$(uname -m)"
if [ "$ARCH_MODE" = "universal" ]; then
    if swift build -c "$CONFIG" --arch arm64 --arch x86_64; then
        BIN_PATH="$(swift build -c "$CONFIG" --arch arm64 --arch x86_64 --show-bin-path)/Daozai"
        ARCH_LABEL="universal"
    else
        echo "==> Universal build unsupported by current SDK; falling back to native ($ARCH_LABEL)..."
        swift build -c "$CONFIG"
        BIN_PATH="$(swift build -c "$CONFIG" --show-bin-path)/Daozai"
    fi
elif [ "$ARCH_MODE" = "arm64" ]; then
    swift build -c "$CONFIG" --arch arm64
    BIN_PATH="$(swift build -c "$CONFIG" --arch arm64 --show-bin-path)/Daozai"
    ARCH_LABEL="arm64"
else
    swift build -c "$CONFIG"
    BIN_PATH="$(swift build -c "$CONFIG" --show-bin-path)/Daozai"
fi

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

cat > "$CONTENTS_DIR/Info.plist" << EOF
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
    <string>${VERSION}</string>
    <key>CFBundleVersion</key>
    <string>${BUILD_NUMBER}</string>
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
    <key>CFBundleURLTypes</key>
    <array>
        <dict>
            <key>CFBundleTypeRole</key>
            <string>Viewer</string>
            <key>CFBundleURLName</key>
            <string>com.daozai.macos.url</string>
            <key>CFBundleURLSchemes</key>
            <array>
                <string>daozai</string>
            </array>
        </dict>
    </array>
</dict>
</plist>
EOF

# Signing resolution:
# 1. Explicit CODESIGN_IDENTITY env var wins.
# 2. For local builds (non-dist), auto-use "Daozai Local Signing" if installed via scripts/setup-local-cert.sh
#    so macOS TCC permissions (Accessibility, Calendar, Automation) persist across rebuilds!
# 3. Otherwise fall back to fast ad-hoc signing (-).
if [ -n "${CODESIGN_IDENTITY:-}" ]; then
    SIGN_IDENTITY="$CODESIGN_IDENTITY"
elif [ "$MAKE_DIST" -eq 0 ] && security find-certificate -c "Daozai Local Signing" >/dev/null 2>&1; then
    SIGN_IDENTITY="Daozai Local Signing"
else
    SIGN_IDENTITY="-"
fi

if [ "$SIGN_IDENTITY" != "-" ]; then
    echo "==> Signing with stable identity: $SIGN_IDENTITY"
    if ! codesign --force --deep --timestamp=none --sign "$SIGN_IDENTITY" "$APP_DIR"; then
        echo "==> Signing with $SIGN_IDENTITY failed; falling back to ad-hoc signature (-)"
        codesign --force --deep --sign - "$APP_DIR" >/dev/null 2>&1 || true
    fi
else
    codesign --force --deep --sign - "$APP_DIR" >/dev/null 2>&1 || true
fi

touch "$APP_DIR"
echo "==> Packaged app: $APP_DIR"

if [ "$MAKE_DIST" -eq 1 ]; then
    DIST_DIR="$ROOT_DIR/build/dist"
    DMG_STAGE="$ROOT_DIR/build/dmg-stage"
    rm -rf "$DIST_DIR" "$DMG_STAGE"
    mkdir -p "$DIST_DIR" "$DMG_STAGE"

    ZIP_NAME="Daozai-v${VERSION}-macos-${ARCH_LABEL}.zip"
    DMG_NAME="Daozai-v${VERSION}-macos-${ARCH_LABEL}.dmg"

    echo "==> Creating ZIP: $ZIP_NAME"
    ditto -c -k --sequesterRsrc --keepParent "$APP_DIR" "$DIST_DIR/$ZIP_NAME"

    echo "==> Creating DMG: $DMG_NAME"
    cp -R "$APP_DIR" "$DMG_STAGE/Daozai.app"
    ln -s /Applications "$DMG_STAGE/Applications"
    hdiutil create \
        -volname "Daozai v${VERSION}" \
        -srcfolder "$DMG_STAGE" \
        -ov \
        -format UDZO \
        "$DIST_DIR/$DMG_NAME" >/dev/null
    rm -rf "$DMG_STAGE"

    (
        cd "$DIST_DIR"
        shasum -a 256 "$DMG_NAME" "$ZIP_NAME" > SHA256SUMS.txt
    )

    echo "==> Release artifacts ready in $DIST_DIR:"
    ls -lh "$DIST_DIR"
    cat "$DIST_DIR/SHA256SUMS.txt"
fi

if [ "$RUN_AFTER" -eq 1 ]; then
    echo "==> Launching Daozai.app..."
    if pkill -x Daozai >/dev/null 2>&1; then
        sleep 0.5
    fi
    open "$APP_DIR"
fi
