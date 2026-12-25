#!/bin/zsh
set -eu
cd "${0:A:h}"
app="${TIGER_BUNDLE:-爪印伙伴.app}"
dst="$app/Contents"
mkdir -p .build/Star.iconset "$dst/MacOS" "$dst/Resources"
swiftc -swift-version 5 -target arm64-apple-macos14.0 -O Sources/*.swift -o .build/PawMate
.build/PawMate --proof .build
for x in 16 32 128 256 512; do
  sips -z "$x" "$x" .build/icon.png --out ".build/Star.iconset/icon_${x}x${x}.png" >/dev/null
  sips -z "$((x*2))" "$((x*2))" .build/icon.png --out ".build/Star.iconset/icon_${x}x${x}@2x.png" >/dev/null
done
iconutil -c icns .build/Star.iconset -o "$dst/Resources/Star.icns"
cp -f .build/PawMate "$dst/MacOS/PawMate.new"
mv -f "$dst/MacOS/PawMate.new" "$dst/MacOS/PawMate"
cp -f Assets/*.wav Assets/Pets.metal Assets/Companions.metal "$dst/Resources"
cat > "$dst/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleName</key><string>爪印伙伴</string>
<key>CFBundleDisplayName</key><string>爪印伙伴</string>
<key>CFBundleDevelopmentRegion</key><string>zh_CN</string>
<key>CFBundleIdentifier</key><string>local.wan.PawMate</string>
<key>CFBundleExecutable</key><string>PawMate</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleIconFile</key><string>Star</string>
<key>CFBundleVersion</key><string>18</string>
<key>CFBundleShortVersionString</key><string>0.18.0</string>
<key>LSMinimumSystemVersion</key><string>14.0</string>
<key>LSUIElement</key><true/>
<key>NSHighResolutionCapable</key><true/>
</dict></plist>
PLIST
plutil -lint "$dst/Info.plist"
codesign --force --sign - "$app"
codesign --verify --strict --deep "$app"
