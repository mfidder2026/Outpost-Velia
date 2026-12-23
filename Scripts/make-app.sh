#!/bin/zsh
# Builds a release binary and bundles it into build/OutpostVelia.app
set -euo pipefail
cd "$(dirname "$0")/.."

VERSION="2.1.1"
swift build -c release

APP="build/OutpostVelia.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp .build/release/OutpostVelia "$APP/Contents/MacOS/OutpostVelia"

# The game renders its own icon.
WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT
.build/release/OutpostVelia --shots "$WORK" icon
mkdir "$WORK/icon.iconset"
for size in 16 32 128 256 512; do
    sips -z $size $size "$WORK/icon.png" --out "$WORK/icon.iconset/icon_${size}x${size}.png" >/dev/null
    sips -z $((size * 2)) $((size * 2)) "$WORK/icon.png" --out "$WORK/icon.iconset/icon_${size}x${size}@2x.png" >/dev/null
done
iconutil -c icns "$WORK/icon.iconset" -o "$APP/Contents/Resources/OutpostVelia.icns"

cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleExecutable</key>
    <string>OutpostVelia</string>
    <key>CFBundleIdentifier</key>
    <string>nl.muzabv.outpostvelia</string>
    <key>CFBundleName</key>
    <string>Outpost Velia</string>
    <key>CFBundleIconFile</key>
    <string>OutpostVelia</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>CFBundleShortVersionString</key>
    <string>$VERSION</string>
    <key>CFBundleVersion</key>
    <string>4</string>
    <key>LSMinimumSystemVersion</key>
    <string>14.0</string>
    <key>LSApplicationCategoryType</key>
    <string>public.app-category.strategy-games</string>
    <key>NSHighResolutionCapable</key>
    <true/>
</dict>
</plist>
PLIST

codesign --force --sign - "$APP"
echo "Created $APP ($VERSION)"
