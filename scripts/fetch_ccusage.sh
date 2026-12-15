#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."

CCUSAGE_VERSION="20.1.3"
url="https://registry.npmjs.org/@ccusage/ccusage-darwin-arm64/-/ccusage-darwin-arm64-${CCUSAGE_VERSION}.tgz"
archive_sha=9e1ff873f1b875609910cc7a2f54537b7673f16029efce987dff2d6339a90308
binary_sha=a9a2a44b1e4296cbfa47e01f3f002ce8df5c1f26674be35f6fe3ddd425d7cccb
cache="build/vendor/ccusage-${CCUSAGE_VERSION}-arm64"

verify_sha256() {
    printf '%s  %s\n' "$1" "$2" | shasum -a 256 -c - >/dev/null
}

mkdir -p build/vendor
if [[ ! -f "$cache/ccusage" || ! -s "$cache/LICENSE" ]] || ! verify_sha256 "$binary_sha" "$cache/ccusage"; then
    scratch=$(mktemp -d build/vendor/.ccusage.XXXXXXXX)
    trap 'rm -rf "$scratch"' EXIT
    curl -fsSL --retry 3 "$url" -o "$scratch/archive.tgz"
    verify_sha256 "$archive_sha" "$scratch/archive.tgz"
    tar -xzf "$scratch/archive.tgz" -C "$scratch" package/bin/ccusage package/LICENSE
    verify_sha256 "$binary_sha" "$scratch/package/bin/ccusage"
    test -s "$scratch/package/LICENSE"
    mv "$scratch/package/bin/ccusage" "$scratch/package/ccusage"
    chmod 755 "$scratch/package/ccusage"
    if [[ -e "$cache" ]]; then mv "$cache" "$scratch/old"; fi
    mv "$scratch/package" "$cache"
fi
chmod 755 "$cache/ccusage"
printf '%s\n' "$cache"
