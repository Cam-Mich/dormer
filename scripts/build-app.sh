#!/bin/bash
# Builds Dormer.app. Usage: scripts/build-app.sh [folder to put it in, default: dist]
set -euo pipefail
cd "$(dirname "$0")/.."
OUT="${1:-dist}"; VERSION="0.1.0"
swift build -c release --product Dormer

# Assemble and sign outside the project: macOS refuses to sign apps inside iCloud-synced folders.
STAGE="$(mktemp -d)"; trap 'rm -rf "$STAGE"' EXIT
APP="$STAGE/Dormer.app"; mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$(swift build -c release --show-bin-path)/Dormer" "$APP/Contents/MacOS/Dormer"
swift scripts/make-icon.swift "$STAGE/Dormer.iconset"
iconutil -c icns "$STAGE/Dormer.iconset" -o "$APP/Contents/Resources/Dormer.icns"
cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>CFBundleExecutable</key><string>Dormer</string>
  <key>CFBundleIdentifier</key><string>app.dormer.Dormer</string>
  <key>CFBundleName</key><string>Dormer</string>
  <key>CFBundleIconFile</key><string>Dormer</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>$VERSION</string>
  <key>CFBundleVersion</key><string>1</string>
  <key>LSMinimumSystemVersion</key><string>14.6</string>
  <key>LSApplicationCategoryType</key><string>public.app-category.utilities</string>
  <key>NSHighResolutionCapable</key><true/>
  <key>NSDesktopFolderUsageDescription</key><string>Your Windows spaces or installers may be stored on your Desktop.</string>
  <key>NSDownloadsFolderUsageDescription</key><string>Dormer opens Windows installers from your Downloads folder.</string>
  <key>NSDocumentsFolderUsageDescription</key><string>Your Windows spaces or installers may be stored in Documents.</string>
</dict></plist>
PLIST
xattr -cr "$APP"; codesign --force -s - "$APP"; codesign --verify --strict "$APP"
mkdir -p "$OUT"; rm -rf "$OUT/Dormer.app"; ditto "$APP" "$OUT/Dormer.app"
echo "Built $OUT/Dormer.app"
