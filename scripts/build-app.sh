#!/bin/bash
# Builds build/Harf.app. Usage: build-app.sh [release|debug]
set -euo pipefail
cd "$(dirname "$0")/.."
source scripts/versions.sh
config=${1:-release}

swift build -c "$config" --product Harf
app=build/Harf.app
rm -rf "$app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources/Models"
cp "$(swift build -c "$config" --show-bin-path)/Harf" "$app/Contents/MacOS/"
cp Resources/Info.plist "$app/Contents/"
cp -R Resources/catalog.json Resources/Harf.icns Resources/en.lproj Resources/fa.lproj "$app/Contents/Resources/"
cp LICENSE THIRD_PARTY.md "$app/Contents/Resources/"
for model in $BUNDLED_MODELS; do cp "models/$model" "$app/Contents/Resources/Models/"; done

# Ad-hoc by default. With a Developer ID, set CODESIGN_IDENTITY to keep permissions across builds.
codesign --force --sign "${CODESIGN_IDENTITY:--}" --identifier app.harf.Harf "$app"
echo "$app ($(du -sh "$app" | cut -f1 | tr -d ' '))"
