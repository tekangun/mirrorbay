#!/bin/bash
# Builds build/MirrorBay-Windows-<version>.zip (one self-contained MirrorBay.exe for 64-bit Windows).
#   windows/build.sh         → build
#   windows/build.sh --test  → only run the checks
# Needs the .NET 10 SDK or later; works on Windows (Git Bash), macOS and Linux.
set -euo pipefail

HERE="$(cd "$(dirname "$0")" && pwd)"
OUT="$HERE/../build"
VERSION="$(tr -d '[:space:]' < "$HERE/../VERSION")"
ZIP="MirrorBay-Windows-$VERSION.zip"

if [ "${1:-}" = --test ]; then exec dotnet run --project "$HERE/Tests"; fi

mkdir -p "$OUT"
dotnet publish "$HERE/MirrorBay.csproj" -c Release -o "$OUT/windows"
rm -f "$OUT/$ZIP"
cd "$OUT/windows"
if command -v zip >/dev/null; then zip -q "../$ZIP" MirrorBay.exe
else powershell -NoProfile -Command "Compress-Archive MirrorBay.exe '../$ZIP'"; fi
echo "Done: build/$ZIP"
