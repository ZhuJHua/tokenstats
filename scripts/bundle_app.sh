#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
app="$PWD/build/TokenStats.app"
mkdir -p build
scratch=$(mktemp -d "${TMPDIR:-/tmp}/tokenstats.XXXXXXXX")
trap 'rm -rf "$scratch"' EXIT
if xcrun --find actool >/dev/null 2>&1 && [[ -d Resources/AppIcon.icon ]]; then
    mkdir -p "$scratch/icon"
    if xcrun actool Resources/AppIcon.icon --compile "$scratch/icon" --app-icon AppIcon \
        --minimum-deployment-target 14.0 --platform macosx --target-device mac \
        --output-partial-info-plist "$scratch/icon-info.plist" && \
        [[ -s "$scratch/icon/Assets.car" && -s "$scratch/icon/AppIcon.icns" ]]; then
        icons=("$scratch/icon/Assets.car" "$scratch/icon/AppIcon.icns")
        if [[ " $* " == *" --regen-icon "* || ! -s Resources/AppIcon.icns ]]; then
            cp "$scratch/icon/AppIcon.icns" Resources/AppIcon.icns
        fi
    else
        echo "warning: actool could not compile Resources/AppIcon.icon; falling back to Resources/AppIcon.icns" >&2
        icons=(Resources/AppIcon.icns)
    fi
else
    icons=(Resources/AppIcon.icns)
fi
sdk_ver=$(xcrun --sdk macosx --show-sdk-version)
swift build -c release --arch arm64 \
    -Xlinker -platform_version -Xlinker macos -Xlinker 14.0 -Xlinker "$sdk_ver"
bin=$(swift build -c release --arch arm64 --show-bin-path)
vendor=$(./scripts/fetch_ccusage.sh)
for binary in "$bin/TokenStats" "$vendor/ccusage"; do
    archs=$(lipo -archs "$binary")
    [[ " $archs " == *" arm64 "* ]] || { echo "error: $binary missing arm64: $archs" >&2; exit 1; }
done
rm -rf "$app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp "$bin/TokenStats" "$app/Contents/MacOS/TokenStats"
cp "$vendor/ccusage" "$app/Contents/MacOS/ccusage"
chmod 755 "$app/Contents/MacOS/ccusage"
mkdir -p "$app/Contents/Resources/THIRD_PARTY_LICENSES"
cp "$vendor/LICENSE" "$app/Contents/Resources/THIRD_PARTY_LICENSES/ccusage-LICENSE"
cp Resources/Info.plist "$app/Contents/Info.plist"
if [[ -n "${APP_VERSION:-}" ]]; then
    /usr/libexec/PlistBuddy -c "Set :CFBundleShortVersionString ${APP_VERSION#v}" "$app/Contents/Info.plist"
fi
cp "${icons[@]}" "$app/Contents/Resources/"
cp LICENSE "$app/Contents/Resources/LICENSE"
for language in en zh-Hans; do
    cp -R "Sources/TokenStatsCore/Resources/$language.lproj" "$app/Contents/Resources/"
    plutil -lint "$app/Contents/Resources/$language.lproj/Localizable.strings"
done
if [[ -d "$bin/TokenStats_TokenStatsCore.bundle" ]]; then
    cp -R "$bin/TokenStats_TokenStatsCore.bundle" "$app/Contents/Resources/"
fi
plutil -lint "$app/Contents/Info.plist"
while IFS= read -r rpath; do
    [[ -n "$rpath" ]] || continue
    case "$rpath" in
        /usr/lib/*|/System/Library/*|@*) ;;
        *)
            install_name_tool -delete_rpath "$rpath" "$app/Contents/MacOS/TokenStats"
            ;;
    esac
done < <(otool -l "$app/Contents/MacOS/TokenStats" | awk '
    $1 == "cmd" && $2 == "LC_RPATH" { in_rpath = 1; next }
    in_rpath && $1 == "path" {
        sub(/^[[:space:]]*path[[:space:]]+/, "")
        sub(/[[:space:]]+\(offset[[:space:]]+[0-9]+\)$/, "")
        print
        in_rpath = 0
    }
')
remaining_bad_rpaths=$(otool -l "$app/Contents/MacOS/TokenStats" | awk '
    $1 == "cmd" && $2 == "LC_RPATH" { in_rpath = 1; next }
    in_rpath && $1 == "path" {
        sub(/^[[:space:]]*path[[:space:]]+/, "")
        sub(/[[:space:]]+\(offset[[:space:]]+[0-9]+\)$/, "")
        if ($0 !~ /^(\/usr\/lib\/|\/System\/Library\/|@)/) print
        in_rpath = 0
    }
')
if [[ -n "$remaining_bad_rpaths" ]]; then
    echo "error: non-system LC_RPATH entries remain in TokenStats:" >&2
    printf '%s\n' "$remaining_bad_rpaths" >&2
    exit 1
fi
CODESIGN_IDENTITY="${CODESIGN_IDENTITY:--}"
sign_flags=(--force --sign "$CODESIGN_IDENTITY")
if [[ "$CODESIGN_IDENTITY" != "-" ]]; then
    sign_flags+=(--options runtime --timestamp)
fi
codesign "${sign_flags[@]}" "$app/Contents/MacOS/ccusage"
codesign "${sign_flags[@]}" "$app"
codesign --verify --deep --strict --verbose=2 "$app"
du -sh "$app"
