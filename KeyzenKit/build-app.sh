#!/bin/sh
# Builds "Configurator for the Azeron Keyzen.app" for this Mac, ad hoc signed, in build/.
# release.sh sets: OUT, VERSION, BUILD_NUMBER, SIGN_IDENTITY, UNIVERSAL=1
set -eu
cd "$(dirname "$0")"
out="${OUT:-build}"
version="${VERSION:-0.1}"
number="${BUILD_NUMBER:-1}"
identity="${SIGN_IDENTITY:--}"

set -- -c release --product KeyzenApp
[ "${UNIVERSAL:-0}" = 1 ] && set -- "$@" --arch arm64 --arch x86_64
swift build "$@"
binary="$(swift build "$@" --show-bin-path)/KeyzenApp"

app="$out/Configurator for the Azeron Keyzen.app"
rm -rf "$app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp "$binary" "$app/Contents/MacOS/KeyzenApp"
cp ../LICENSE "$app/Contents/Resources/LICENSE.txt"
cp Icon/AppIcon.icns "$app/Contents/Resources/AppIcon.icns"
cat > "$app/Contents/Info.plist" <<P
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleExecutable</key><string>KeyzenApp</string>
<key>CFBundleIconFile</key><string>AppIcon</string>
<key>CFBundleIdentifier</key><string>com.roboticsnailsoftware.keyzen-mac</string>
<key>CFBundleName</key><string>Configurator</string>
<key>CFBundleDisplayName</key><string>Configurator for the Azeron Keyzen</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleShortVersionString</key><string>$version</string>
<key>CFBundleVersion</key><string>$number</string>
<key>LSMinimumSystemVersion</key><string>14.0</string>
<key>NSHighResolutionCapable</key><true/>
<key>NSHumanReadableCopyright</key><string>Copyright © 2026 Robotic Snail Software LLC. MIT License. Not affiliated with Azeron.</string>
</dict></plist>
P
plutil -lint -s "$app/Contents/Info.plist"
if [ "$identity" = - ]; then
    codesign --force --options runtime --sign - "$app"
else
    codesign --force --options runtime --timestamp --sign "$identity" "$app"
fi
codesign --verify --strict "$app"
echo "$app"
