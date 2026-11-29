#!/bin/zsh
set -eu
cd "${0:A:h}"
APP="${1:-$PWD/build/Zip It.app}"
MODULE_CACHE="${ZIPIT_MODULE_CACHE:-$PWD/build/ModuleCache}"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources" "$MODULE_CACHE"
cp Assets/ZipIt.icns "$APP/Contents/Resources/ZipIt.icns"
swiftc -module-cache-path "$MODULE_CACHE" -swift-version 5 -O \
  -target arm64-apple-macosx13.0 Sources/*.swift \
  -o "$APP/Contents/MacOS/ZipIt" \
  -framework AppKit -framework CoreAudio -framework Carbon \
  -framework ServiceManagement -framework UserNotifications
cat > "$APP/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleExecutable</key><string>ZipIt</string>
<key>CFBundleIdentifier</key><string>local.sunanda.MicBar</string>
<key>CFBundleIconFile</key><string>ZipIt</string>
<key>CFBundleName</key><string>Zip It</string>
<key>CFBundleDisplayName</key><string>Zip It</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleSignature</key><string>????</string>
<key>CFBundleInfoDictionaryVersion</key><string>6.0</string>
<key>CFBundleSupportedPlatforms</key><array><string>MacOSX</string></array>
<key>NSPrincipalClass</key><string>NSApplication</string>
<key>CFBundleShortVersionString</key><string>2.0</string>
<key>CFBundleVersion</key><string>29</string>
<key>LSMinimumSystemVersion</key><string>13.0</string>
<key>LSUIElement</key><true/>
</dict></plist>
PLIST
printf 'APPL????' > "$APP/Contents/PkgInfo"
# Keep the original bundle ID for existing preferences and notification permissions.
# Remove only Finder presentation metadata from this build, never quarantine.
xattr -dr com.apple.FinderInfo "$APP" 2>/dev/null || true
codesign --force --sign - "$APP"
codesign --verify --strict "$APP"
echo "Built: $APP"
