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

echo "• Side panel"
swiftc -O -swift-version 5 "$ROOT/src/Panel.swift" -o "$BUILD/mirrorbay-panel"

# set_plist <app> <key> <type> <value>
set_plist() { plutil -replace "$2" "-$3" "$4" "$1/Contents/Info.plist"; }
finish_app() {   # <app> <bundle id> <name>
  local app="$1"
  cp "$BUILD/AppIcon.icns" "$app/Contents/Resources/applet.icns"
  rm -f "$app/Contents/Resources/Assets.car"
  plutil -remove CFBundleIconName "$app/Contents/Info.plist" 2>/dev/null || true
  set_plist "$app" CFBundleIdentifier string "$2"
  set_plist "$app" CFBundleName string "$3"
  set_plist "$app" CFBundleShortVersionString string "$VERSION"
  set_plist "$app" CFBundleVersion string "$VERSION"
}

echo "• MirrorBay.app"
osacompile -o "$APP" "$ROOT/src/launcher.applescript"
cp "$ROOT/src/mirrorbay.sh" "$ROOT/src/window-frame.js" "$BUILD/mirrorbay-panel" "$BUILD/AppIcon.icns" "$APP/Contents/Resources/"
chmod +x "$APP/Contents/Resources/mirrorbay.sh"
finish_app "$APP" io.github.tekangun.mirrorbay MirrorBay

# Ad-hoc signature (no developer account needed)
codesign -s - --force "$APP/Contents/Resources/mirrorbay-panel"
codesign -s - --force --deep "$APP"

echo "• Installing into $DEST"
mkdir -p "$DEST"
# "MirrorBay Commands.app" was a separate app before 0.2.1; the command menu now lives in MirrorBay
rm -rf "$DEST/MirrorBay.app" "$DEST/MirrorBay Commands.app"
cp -R "$APP" "$DEST/"
LSREG=/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister
"$LSREG" -f "$DEST/MirrorBay.app" >/dev/null 2>&1 || true

echo "Done: open \"$DEST/MirrorBay.app\""
