#!/bin/bash
set -euo pipefail

cd "$(dirname "$0")/.."

usage() {
    cat <<'EOF'
Usage: ./scripts/release_dmg.sh [options]

Build TokenStats.app and package a compressed arm64 DMG for distribution.

Options:
  --version <ver>           Release version (default: CFBundleShortVersionString in Resources/Info.plist)
  --identity <identity>     Codesign identity or "-" for ad-hoc (default: $CODESIGN_IDENTITY or "-")
  --notary-profile <name>   Keychain profile for xcrun notarytool (default: $NOTARY_PROFILE)
  --skip-notarize           Skip notarization, stapling, and Gatekeeper checks
  --output <dir>            Output directory (default: dist)
  -h, --help                Show this help message
EOF
}

version=""
identity="${CODESIGN_IDENTITY:--}"
notary_profile="${NOTARY_PROFILE:-}"
skip_notarize=false
output_dir="dist"

while [[ $# -gt 0 ]]; do
    case "$1" in
        --version)
            [[ $# -ge 2 ]] || { echo "error: --version requires a value" >&2; exit 1; }
            version="$2"
            shift 2
            ;;
        --identity)
            [[ $# -ge 2 ]] || { echo "error: --identity requires a value" >&2; exit 1; }
            identity="$2"
            shift 2
            ;;
        --notary-profile)
            [[ $# -ge 2 ]] || { echo "error: --notary-profile requires a value" >&2; exit 1; }
            notary_profile="$2"
            shift 2
            ;;
        --skip-notarize)
            skip_notarize=true
            shift
            ;;
        --output)
            [[ $# -ge 2 ]] || { echo "error: --output requires a value" >&2; exit 1; }
            output_dir="$2"
            shift 2
            ;;
        -h|--help)
            usage
            exit 0
            ;;
        *)
            echo "error: unknown option: $1" >&2
            usage >&2
            exit 1
            ;;
    esac
done

if [[ -z "$version" ]]; then
    version=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' Resources/Info.plist)
fi
version="${version#v}"

mkdir -p "$output_dir"
dmg_name="TokenStats-${version}-arm64.dmg"
dmg_path="${output_dir%/}/${dmg_name}"
sha_path="${dmg_path}.sha256"

echo "==> Building TokenStats.app (version ${version}, identity: ${identity})"
APP_VERSION="$version" CODESIGN_IDENTITY="$identity" ./scripts/bundle_app.sh

rm -f "$dmg_path" "$sha_path"

dmgbuild_bin="${DMGBUILD:-$(command -v dmgbuild || true)}"
if [[ -n "$dmgbuild_bin" && -f "scripts/dmg_settings.py" && -f "Resources/dmg-background.tiff" ]]; then
    echo "==> Creating styled compressed UDZO DMG with dmgbuild: ${dmg_path}"
    "$dmgbuild_bin" \
        -s scripts/dmg_settings.py \
        -D app="build/TokenStats.app" \
        -D background="Resources/dmg-background.tiff" \
        -D icon="Resources/AppIcon.icns" \
        "TokenStats" \
        "$dmg_path"
else
    stage=$(mktemp -d "${TMPDIR:-/tmp}/tokenstats-dmg.XXXXXXXX")
    trap 'rm -rf "$stage"' EXIT

    echo "==> Staging DMG contents"
    ditto "build/TokenStats.app" "$stage/TokenStats.app"
    ln -s /Applications "$stage/Applications"

    echo "==> Creating compressed UDZO DMG: ${dmg_path}"
    hdiutil create \
        -volname "TokenStats" \
        -srcfolder "$stage" \
        -ov \
        -format UDZO \
        -imagekey zlib-level=9 \
        "$dmg_path"
fi

if [[ "$identity" != "-" ]]; then
    echo "==> Signing DMG with ${identity}"
    codesign --force --sign "$identity" --timestamp "$dmg_path"
    codesign --verify --verbose=2 "$dmg_path"

    if [[ "$skip_notarize" == false ]]; then
        if [[ -z "$notary_profile" ]]; then
            echo "error: notarization requested for Developer ID build, but --notary-profile / NOTARY_PROFILE is not set." >&2
            echo "       Configure a profile with 'xcrun notarytool store-credentials' or pass --skip-notarize." >&2
            exit 1
        fi
        echo "==> Submitting DMG for notarization (profile: ${notary_profile})"
        notary_args=(--keychain-profile "$notary_profile" --wait)
        if [[ -n "${SIGNING_KEYCHAIN:-}" ]]; then
            notary_args+=(--keychain "$SIGNING_KEYCHAIN")
        fi
        xcrun notarytool submit "$dmg_path" "${notary_args[@]}"
        echo "==> Stapling notarization ticket"
        xcrun stapler staple "$dmg_path"
        xcrun stapler validate "$dmg_path"
        echo "==> Running Gatekeeper verification"
        spctl -a -vvv -t exec "build/TokenStats.app"
        spctl -a -t open --context context:primary-signature -v "$dmg_path"
    else
        echo "==> Skipping notarization (--skip-notarize)"
    fi
else
    echo "==> Ad-hoc build (skipping DMG Developer ID signing and notarization)"
fi

echo "==> Generating SHA-256 checksum: ${sha_path}"
(cd "$output_dir" && shasum -a 256 "$dmg_name" > "${dmg_name}.sha256")

cat "$sha_path"
du -sh "$dmg_path"
