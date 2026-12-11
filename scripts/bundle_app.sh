#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
app="$PWD/build/TokenDeck.app"
mkdir -p build
scratch=$(mktemp -d "${TMPDIR:-/tmp}/tokendeck.XXXXXXXX")
trap 'rm -rf "$scratch"' EXIT
if [[ " $* " == *" --regen-icon "* || ! -s Resources/AppIcon.icns ]]; then
    swift scripts/render_icon.swift "$scratch/AppIcon.iconset"
    if ! iconutil -c icns "$scratch/AppIcon.iconset" -o "$scratch/AppIcon.icns"; then
        swift scripts/render_icon.swift --pack-iconset "$scratch/AppIcon.iconset" "$scratch/AppIcon.icns"
    fi
    cp "$scratch/AppIcon.icns" Resources/AppIcon.icns
fi
# Host architecture by default; pass --universal for an arm64 + x86_64 binary.
architectures=(--arch "$(uname -m)")
if [[ " $* " == *" --universal "* ]]; then
    architectures=(--arch arm64 --arch x86_64)
fi
if ! swift build -c release "${architectures[@]}"; then
    architectures=(--arch "$(uname -m)")
    swift build -c release "${architectures[@]}"
fi
bin=$(swift build -c release "${architectures[@]}" --show-bin-path)
rm -rf "$app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp "$bin/TokenDeck" "$app/Contents/MacOS/TokenDeck"
cp Resources/Info.plist "$app/Contents/Info.plist"
cp Resources/AppIcon.icns "$app/Contents/Resources/AppIcon.icns"
plutil -lint "$app/Contents/Info.plist"
codesign --force --deep --sign - "$app"
codesign --verify --deep --strict "$app"
du -sh "$app"
