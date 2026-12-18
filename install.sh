#!/bin/bash
# Builds MirrorBay.app and installs it.
#   ./install.sh                 → installs into ~/Applications
#   ./install.sh /Applications   → somewhere else
#   ./install.sh --zip           → no install, only build/MirrorBay-<version>.zip to share
# The binaries are universal (Apple Silicon + Intel) and run on macOS 13 or later.
# Needs: Xcode Command Line Tools (swiftc). To run: scrcpy and adb (installed with Homebrew).
set -euo pipefail

ROOT="$(cd "$(dirname "$0")" && pwd)"
DEST="${1:-$HOME/Applications}"
BUILD="$ROOT/build"
APP="$BUILD/MirrorBay.app"
VERSION="$(cat "$ROOT/VERSION")"

command -v swiftc >/dev/null || { echo "swiftc not found: run  xcode-select --install"; exit 1; }
# Same places mirrorbay.sh looks in
TOOLS="/opt/homebrew/bin:/usr/local/bin:$HOME/Applications/scrcpy:$PATH"
missing=0
PATH="$TOOLS" command -v scrcpy >/dev/null || { missing=1; echo "Warning: scrcpy not found. Install it with:  brew install scrcpy"; }
PATH="$TOOLS" command -v adb >/dev/null || { missing=1; echo "Warning: adb not found. Install it with:  brew install --cask android-platform-tools"; }
if [ "$missing" = 1 ] && ! PATH="$TOOLS" command -v brew >/dev/null; then echo "Homebrew is needed first: https://brew.sh"; fi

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

# Without -target swiftc builds only for this Mac's processor and macOS version
universal() {
  local src="$1" out="$2" arch
  for arch in arm64 x86_64; do
    swiftc -O -swift-version 5 -target "$arch-apple-macos13.0" "$src" -o "$out-$arch"
  done
  lipo -create "$out-arm64" "$out-x86_64" -output "$out"
}

echo "• App"
universal "$ROOT/src/App.swift" "$BUILD/MirrorBay"

echo "• Side panel"
universal "$ROOT/src/Panel.swift" "$BUILD/mirrorbay-panel"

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

if [ "${1:-}" = --zip ]; then
  ZIP="$BUILD/MirrorBay-$VERSION.zip"
  ditto -c -k --keepParent "$APP" "$ZIP"
  echo "Done: $ZIP"
  exit 0
fi

echo "• Installing into $DEST"
mkdir -p "$DEST"
# "MirrorBay Commands.app" was a separate app before 0.2.1; the command menu now lives in MirrorBay
rm -rf "$DEST/MirrorBay.app" "$DEST/MirrorBay Commands.app"
cp -R "$APP" "$DEST/"
LSREG=/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister
"$LSREG" -f "$DEST/MirrorBay.app" >/dev/null 2>&1 || true

echo "Done: open \"$DEST/MirrorBay.app\""
