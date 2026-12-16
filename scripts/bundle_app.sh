#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
app="$PWD/build/TokenDeck.app"
mkdir -p build
scratch=$(mktemp -d "${TMPDIR:-/tmp}/tokendeck.XXXXXXXX")
trap 'rm -rf "$scratch"' EXIT
if xcrun --find actool >/dev/null 2>&1 && [[ -d Resources/AppIcon.icon ]]; then
    mkdir -p "$scratch/icon"
    xcrun actool Resources/AppIcon.icon --compile "$scratch/icon" --app-icon AppIcon \
        --minimum-deployment-target 14.0 --platform macosx --target-device mac \
        --output-partial-info-plist "$scratch/icon-info.plist"
    icons=("$scratch/icon/Assets.car" "$scratch/icon/AppIcon.icns")
    if [[ " $* " == *" --regen-icon "* || ! -s Resources/AppIcon.icns ]]; then
        cp "$scratch/icon/AppIcon.icns" Resources/AppIcon.icns
    fi
else
    icons=(Resources/AppIcon.icns)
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
cp "${icons[@]}" "$app/Contents/Resources/"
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
