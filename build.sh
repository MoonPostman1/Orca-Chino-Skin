#!/bin/bash
set -euo pipefail

project="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
if [[ "$#" -gt 1 || ( "$#" -eq 1 && "$1" != --universal ) ]]; then
    printf '用法：%s [--universal]\n' "$0" >&2
    exit 2
fi
cd "$project"
output="${ORCA_CHINO_BUILD_DIR:-$project/build}"
app="$output/Orca Chino.app"
mkdir -p "$output"
stage="$(mktemp -d "$output/.build.XXXXXXXX")"
trap 'rm -rf -- "$stage"' EXIT

bundle="$stage/Orca Chino.app"
mkdir -p "$bundle/Contents/MacOS" "$bundle/Contents/Resources/voices" "$stage/module-cache"
cp "$project/Info.plist" "$bundle/Contents/Info.plist"
cp "$project/LICENSE" "$bundle/Contents/Resources/LICENSE"
cp "$project/assets/ARTWORK.md" "$bundle/Contents/Resources/ARTWORK.md"
cp "$project/assets/"{chino-cafe.png,chino-blink.png,chino-outline.png,chino-intro.m4a,chino-chimes.m4a,chino-pet-open.png,chino-pet-blink.png} "$bundle/Contents/Resources/"
cp "$project/assets/voices/"*.m4a "$bundle/Contents/Resources/voices/"
export MACOSX_DEPLOYMENT_TARGET=13.0
executable="$bundle/Contents/MacOS/OrcaChino"
if [[ "$#" -eq 1 ]]; then
    for architecture in arm64 x86_64; do
        xcrun swiftc -O -target "$architecture-apple-macos13.0" -file-prefix-map "$project=." \
            -module-cache-path "$stage/module-cache/$architecture" Sources/*.swift -o "$stage/$architecture"
    done
    xcrun lipo -create "$stage/arm64" "$stage/x86_64" -output "$executable"
else
    xcrun swiftc -O -file-prefix-map "$project=." -module-cache-path "$stage/module-cache" Sources/*.swift -o "$executable"
fi
codesign --force --sign - "$bundle"
# Keep the signed bundle intact and preserve the previous build if compilation fails.
if [[ -e "$app" ]]; then
    mv "$app" "$stage/previous.app"
fi
if ! mv "$bundle" "$app"; then
    if [[ -e "$stage/previous.app" ]]; then mv "$stage/previous.app" "$app"; fi
    exit 1
fi
printf '%s\n' "$app"
