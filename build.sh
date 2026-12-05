#!/bin/bash
set -euo pipefail

cd "$(dirname "$0")"

CONFIG="${1:-release}"
APP_NAME="fatMate"
APP_BUNDLE="build/${APP_NAME}.app"

ARCH="$(uname -m)"
if [[ "${ARCH}" != "arm64" && "${ARCH}" != "x86_64" ]]; then
    ARCH="arm64"
fi

mkdir -p build
rm -rf "${APP_BUNDLE}"
mkdir -p "${APP_BUNDLE}/Contents/MacOS"
mkdir -p "${APP_BUNDLE}/Contents/Resources"

OPT_FLAGS="-O"
if [[ "${CONFIG}" == "debug" ]]; then
    OPT_FLAGS="-Onone -g"
fi

echo "Building ${APP_NAME} (${CONFIG}, ${ARCH})..."
swiftc \
    -target "${ARCH}-apple-macosx13.0" \
    ${OPT_FLAGS} \
    -module-cache-path /tmp/fatmate-module-cache \
    -framework AppKit \
    -framework WebKit \
    -framework CoreGraphics \
    -framework ApplicationServices \
    -framework ServiceManagement \
    -framework SwiftUI \
    Sources/fatMate/*.swift \
    -o "${APP_BUNDLE}/Contents/MacOS/${APP_NAME}"

chmod +x "${APP_BUNDLE}/Contents/MacOS/${APP_NAME}"

if [[ -f "Resources/AppIcon.icns" ]]; then
    cp "Resources/AppIcon.icns" "${APP_BUNDLE}/Contents/Resources/AppIcon.icns"
fi

cat > "${APP_BUNDLE}/Contents/Info.plist" << 'EOF'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleDevelopmentRegion</key>
    <string>ja</string>
    <key>CFBundleExecutable</key>
    <string>fatMate</string>
    <key>CFBundleIconFile</key>
    <string>AppIcon</string>
    <key>CFBundleIdentifier</key>
    <string>io.github.fatcorn753.fatMate</string>
    <key>CFBundleInfoDictionaryVersion</key>
    <string>6.0</string>
    <key>CFBundleName</key>
    <string>fatMate</string>
    <key>CFBundleDisplayName</key>
    <string>fatMate</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>CFBundleShortVersionString</key>
    <string>1.0.0</string>
    <key>CFBundleVersion</key>
    <string>1</string>
    <key>LSMinimumSystemVersion</key>
    <string>13.0</string>
    <key>LSUIElement</key>
    <true/>
    <key>NSHighResolutionCapable</key>
    <true/>
    <key>NSPrincipalClass</key>
    <string>NSApplication</string>
</dict>
</plist>
EOF

echo "Built ${APP_BUNDLE}"
if [[ "${2:-}" == "--run" ]] || [[ "${1:-}" == "--run" ]]; then
    pkill -x "${APP_NAME}" 2>/dev/null || true
    sleep 0.2
    open "${APP_BUNDLE}"
    echo "Launched ${APP_BUNDLE}"
fi
