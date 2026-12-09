#!/bin/bash
# Build "Filip's Mac Fixes" and install it to /Applications.
set -euo pipefail

cd "$(dirname "$0")"

APP="Filip's Mac Fixes.app"
BIN="MacFixes"
BUILD="build"
BUNDLE_ID="com.filipkin.macfixes"

# Prefer Xcode's toolchain when installed: the standalone Command Line Tools
# (27.x) ship the SDK but not the SwiftUI macro plugin, so SwiftUI code
# fails to compile with "plugin for module 'SwiftUIMacros' not found".
if [ -z "${DEVELOPER_DIR:-}" ] && [ -d /Applications/Xcode.app/Contents/Developer ]; then
    export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
fi

echo "Compiling (release) with $(xcrun --find swift 2>/dev/null || echo swift)..."
swift build -c release

echo "Assembling $APP..."
rm -rf "$BUILD/$APP"
mkdir -p "$BUILD/$APP/Contents/MacOS"
mkdir -p "$BUILD/$APP/Contents/Resources"

cp ".build/release/$BIN" "$BUILD/$APP/Contents/MacOS/$BIN"

cat > "$BUILD/$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleName</key>          <string>Filip's Mac Fixes</string>
    <key>CFBundleDisplayName</key>   <string>Filip's Mac Fixes</string>
    <key>CFBundleExecutable</key>    <string>$BIN</string>
    <key>CFBundleIdentifier</key>    <string>$BUNDLE_ID</string>
    <key>CFBundleVersion</key>       <string>1.2.8</string>
    <key>CFBundleShortVersionString</key> <string>1.2.8</string>
    <key>CFBundlePackageType</key>   <string>APPL</string>
    <key>LSMinimumSystemVersion</key><string>14.0</string>
    <key>LSUIElement</key>           <true/>
    <key>NSScreenCaptureUsageDescription</key>
    <string>Filip's Mac Fixes uses screen capture for screenshots and screen recording.</string>
    <key>NSMicrophoneUsageDescription</key>
    <string>Filip's Mac Fixes records the microphone when you enable audio in a screen recording.</string>
    <key>NSAppleEventsUsageDescription</key>
    <string>Filip's Mac Fixes asks System Events to sleep, restart or shut down the Mac from the Start menu, and Finder to open windows.</string>
    <key>NSLocalNetworkUsageDescription</key>
    <string>Filip's Mac Fixes finds your phone on the local network to send files and share the clipboard.</string>
    <key>NSBonjourServices</key>
    <array><string>_kdeconnect._udp</string></array>
    <key>NSServices</key>
    <array>
        <dict>
            <key>NSMenuItem</key>        <dict><key>default</key><string>Send to Phone</string></dict>
            <key>NSMessage</key>         <string>sendToPhone</string>
            <key>NSPortName</key>        <string>Filip's Mac Fixes</string>
            <key>NSSendFileTypes</key>   <array><string>public.item</string></array>
            <key>NSRequiredContext</key> <dict/>
        </dict>
    </array>
    <key>CFBundleURLTypes</key>
    <array>
        <dict>
            <key>CFBundleURLName</key>    <string>$BUNDLE_ID</string>
            <key>CFBundleURLSchemes</key> <array><string>macfixes</string></array>
        </dict>
    </array>
</dict>
</plist>
PLIST

# Signing, best first:
# 1. Developer ID Application (Apple Developer Program): hardened runtime +
#    timestamp, so release.sh can notarise the build and Gatekeeper opens it.
# 2. "MacFixes Self-Signed" (./setup-signing.sh): stable identity for source
#    builds, so macOS keeps Accessibility / Screen Recording grants on rebuild.
# 3. Ad-hoc: grants reset on every rebuild.
DEV_ID="$(security find-identity -v -p codesigning | sed -nE 's/.*"(Developer ID Application: [^"]+)".*/\1/p' | head -n1)"
CERT_NAME="MacFixes Self-Signed"
if [ -n "$DEV_ID" ]; then
    echo "Signing with $DEV_ID (hardened runtime)..."
    codesign --force --options runtime --timestamp \
        --entitlements MacFixes.entitlements \
        --identifier "$BUNDLE_ID" --sign "$DEV_ID" "$BUILD/$APP"
elif security find-identity -v -p codesigning | grep -qF "$CERT_NAME"; then
    echo "Signing with $CERT_NAME..."
    codesign --force --deep --sign "$CERT_NAME" --identifier "$BUNDLE_ID" "$BUILD/$APP"
else
    echo "Ad-hoc signing (run ./setup-signing.sh once so permissions persist across rebuilds)."
    codesign --force --deep --sign - --identifier "$BUNDLE_ID" "$BUILD/$APP"
fi
codesign --verify --strict --verbose=2 "$BUILD/$APP"

echo "Installing to /Applications..."
rm -rf "/Applications/$APP"
cp -R "$BUILD/$APP" "/Applications/$APP"

echo "Done. Launch it:"
echo "  open \"/Applications/$APP\""
