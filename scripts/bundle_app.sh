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
sdk_ver=$(xcrun --sdk macosx --show-sdk-version)
swift build -c release --arch arm64 \
    -Xlinker -platform_version -Xlinker macos -Xlinker 14.0 -Xlinker "$sdk_ver"
bin=$(swift build -c release --arch arm64 --show-bin-path)
vendor=$(./scripts/fetch_ccusage.sh)
for binary in "$bin/TokenDeck" "$vendor/ccusage"; do
    archs=$(lipo -archs "$binary")
    [[ " $archs " == *" arm64 "* ]] || { echo "error: $binary missing arm64: $archs" >&2; exit 1; }
done
rm -rf "$app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp "$bin/TokenDeck" "$app/Contents/MacOS/TokenDeck"
cp "$vendor/ccusage" "$app/Contents/MacOS/ccusage"
chmod 755 "$app/Contents/MacOS/ccusage"
mkdir -p "$app/Contents/Resources/THIRD_PARTY_LICENSES"
cp "$vendor/LICENSE" "$app/Contents/Resources/THIRD_PARTY_LICENSES/ccusage-LICENSE"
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
CODESIGN_IDENTITY="${CODESIGN_IDENTITY:--}"
sign_flags=(--force --sign "$CODESIGN_IDENTITY")
if [[ "$CODESIGN_IDENTITY" != "-" ]]; then
    sign_flags+=(--options runtime --timestamp)
fi
codesign "${sign_flags[@]}" "$app/Contents/MacOS/ccusage"
codesign "${sign_flags[@]}" "$app"
codesign --verify --deep --strict --verbose=2 "$app"
du -sh "$app"
