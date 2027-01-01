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

# Prefer a stable signing identity so macOS TCC keeps Microphone & Accessibility permissions across rebuilds.
identity="${CODESIGN_IDENTITY:-}"
if [ -z "$identity" ]; then
    identities=$(security find-identity -v -p codesigning 2>/dev/null || true)
    if printf '%s\n' "$identities" | grep -Fq '"Harf Local"'; then
        identity="Harf Local"
    else
        identity=$(printf '%s\n' "$identities" | sed -n 's/.*"\(Developer ID Application:[^"]*\|Apple Development:[^"]*\)".*/\1/p' | head -n 1)
    fi
fi

if [ -n "$identity" ]; then
    codesign --force --sign "$identity" --identifier app.harf.Harf "$app"
    echo "$app ($(du -sh "$app" | cut -f1 | tr -d ' '), signed with '$identity')"
else
    codesign --force --sign - --identifier app.harf.Harf "$app"
    echo "$app ($(du -sh "$app" | cut -f1 | tr -d ' '), ad-hoc signed — run 'make cert' once to keep permissions across rebuilds)"
fi
