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
# Host architecture by default; pass --universal for an arm64 + x86_64 binary (fails fast if unavailable).
universal=false
if [[ " $* " == *" --universal "* ]]; then
    universal=true
    architectures=(--arch arm64 --arch x86_64)
else
    architectures=(--arch "$(uname -m)")
fi
sdk_flags=()
if sdk_ver=$(xcrun --sdk macosx --show-sdk-version 2>/dev/null) && [[ -n "$sdk_ver" ]]; then
    sdk_flags=(-Xlinker -platform_version -Xlinker macos -Xlinker 14.0 -Xlinker "$sdk_ver")
fi
swift build -c release "${architectures[@]}" "${sdk_flags[@]}"
bin=$(swift build -c release "${architectures[@]}" --show-bin-path)
if $universal; then
    archs=$(lipo -archs "$bin/TokenDeck")
    [[ $archs == *arm64* && $archs == *x86_64* ]] || { echo "error: universal build missing an architecture: $archs" >&2; exit 1; }
fi
rm -rf "$app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp "$bin/TokenDeck" "$app/Contents/MacOS/TokenDeck"
cp Resources/Info.plist "$app/Contents/Info.plist"
cp Resources/AppIcon.icns "$app/Contents/Resources/AppIcon.icns"
cp LICENSE "$app/Contents/Resources/LICENSE"
for language in en zh-Hans; do
    cp -R "Sources/TokenDeckCore/Resources/$language.lproj" "$app/Contents/Resources/"
    plutil -lint "$app/Contents/Resources/$language.lproj/Localizable.strings"
done
if [[ -d "$bin/TokenDeck_TokenDeckCore.bundle" ]]; then
    cp -R "$bin/TokenDeck_TokenDeckCore.bundle" "$app/Contents/Resources/"
fi
plutil -lint "$app/Contents/Info.plist"
codesign --force --deep --sign - "$app"
codesign --verify --deep --strict "$app"
du -sh "$app"
