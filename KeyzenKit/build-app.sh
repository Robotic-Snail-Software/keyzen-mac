#!/bin/sh
# Builds an ad hoc signed Keyzen.app next to this script, in build/.
set -eu
cd "$(dirname "$0")"
swift build -c release --product KeyzenApp
app="build/Keyzen.app"
rm -rf "$app"
mkdir -p "$app/Contents/MacOS"
cp "$(swift build -c release --show-bin-path)/KeyzenApp" "$app/Contents/MacOS/KeyzenApp"
cat > "$app/Contents/Info.plist" <<'P'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleExecutable</key><string>KeyzenApp</string>
<key>CFBundleIdentifier</key><string>local.keyzen.mac</string>
<key>CFBundleName</key><string>Keyzen</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleShortVersionString</key><string>0.1</string>
<key>CFBundleVersion</key><string>1</string>
<key>LSMinimumSystemVersion</key><string>14.0</string>
<key>NSHighResolutionCapable</key><true/>
</dict></plist>
P
codesign --force --sign - "$app"
echo "$app"
