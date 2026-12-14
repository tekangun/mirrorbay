#!/bin/bash
# Builds MirrorBay.app and installs it.
#   ./install.sh                 → installs into ~/Applications
#   ./install.sh /Applications   → somewhere else
# Needs: Xcode Command Line Tools (swiftc), scrcpy + adb (brew install scrcpy).
set -euo pipefail

ROOT="$(cd "$(dirname "$0")" && pwd)"
DEST="${1:-$HOME/Applications}"
BUILD="$ROOT/build"
APP="$BUILD/MirrorBay.app"
VERSION="$(cat "$ROOT/VERSION")"

command -v swiftc >/dev/null || { echo "swiftc not found: run  xcode-select --install"; exit 1; }
if ! command -v scrcpy >/dev/null && [ ! -x "$HOME/Applications/scrcpy/scrcpy" ]; then
  echo "Warning: scrcpy not found. Install it with:  brew install scrcpy"
fi

rm -rf "$BUILD"; mkdir -p "$BUILD"

echo "• Icon"
swiftc -O "$ROOT/scripts/make-icon.swift" -o "$BUILD/make-icon"
"$BUILD/make-icon" "$BUILD/icon.png"
ICONSET="$BUILD/AppIcon.iconset"; mkdir -p "$ICONSET"
for s in 16 32 128 256 512; do
  sips -z $s $s "$BUILD/icon.png" --out "$ICONSET/icon_${s}x${s}.png" >/dev/null
  sips -z $((s*2)) $((s*2)) "$BUILD/icon.png" --out "$ICONSET/icon_${s}x${s}@2x.png" >/dev/null
done
iconutil -c icns "$ICONSET" -o "$BUILD/AppIcon.icns"

echo "• App"
swiftc -O -swift-version 5 "$ROOT/src/App.swift" -o "$BUILD/MirrorBay"

echo "• Side panel"
swiftc -O -swift-version 5 "$ROOT/src/Panel.swift" -o "$BUILD/mirrorbay-panel"

echo "• MirrorBay.app"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BUILD/MirrorBay" "$APP/Contents/MacOS/"
cp "$ROOT/src/mirrorbay.sh" "$ROOT/src/window-frame.js" "$BUILD/mirrorbay-panel" "$BUILD/AppIcon.icns" "$APP/Contents/Resources/"
chmod +x "$APP/Contents/Resources/mirrorbay.sh"
cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
	<key>CFBundleExecutable</key><string>MirrorBay</string>
	<key>CFBundleIdentifier</key><string>io.github.tekangun.mirrorbay</string>
	<key>CFBundleName</key><string>MirrorBay</string>
	<key>CFBundleDisplayName</key><string>MirrorBay</string>
	<key>CFBundleIconFile</key><string>AppIcon</string>
	<key>CFBundlePackageType</key><string>APPL</string>
	<key>CFBundleShortVersionString</key><string>$VERSION</string>
	<key>CFBundleVersion</key><string>$VERSION</string>
	<key>CFBundleDevelopmentRegion</key><string>en</string>
	<key>CFBundleLocalizations</key><array><string>en</string><string>tr</string></array>
	<key>LSMinimumSystemVersion</key><string>13.0</string>
	<key>NSHighResolutionCapable</key><true/>
</dict>
</plist>
PLIST

# Ad-hoc signature (no developer account needed)
codesign -s - --force "$APP/Contents/Resources/mirrorbay-panel"
codesign -s - --force "$APP"

echo "• Installing into $DEST"
mkdir -p "$DEST"
# "MirrorBay Commands.app" was a separate app before 0.2.1; the command menu now lives in MirrorBay
rm -rf "$DEST/MirrorBay.app" "$DEST/MirrorBay Commands.app"
cp -R "$APP" "$DEST/"
LSREG=/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister
"$LSREG" -f "$DEST/MirrorBay.app" >/dev/null 2>&1 || true

echo "Done: open \"$DEST/MirrorBay.app\""
