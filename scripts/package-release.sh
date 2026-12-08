#!/bin/bash
set -euo pipefail

project="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
output="$project/build/release"
mkdir -p "$output"
stage="$(mktemp -d "$output/.release.XXXXXXXX")"
trap 'rm -rf -- "$stage"' EXIT

app="$(ORCA_CHINO_BUILD_DIR="$stage/build" "$project/build.sh" --universal)"
name="Orca-Chino-macOS-Universal.zip"
ditto -c -k --keepParent --norsrc --noextattr --noqtn --noacl "$app" "$stage/$name"
ditto -x -k "$stage/$name" "$stage/extracted"

extracted="$stage/extracted/Orca Chino.app"
xcrun lipo "$extracted/Contents/MacOS/OrcaChino" -verify_arch arm64 x86_64
ORCA_CHINO_BUILD_DIR="$stage/previews" "$project/scripts/verify.sh" "$extracted" >&2

theme="$project/themes/cream-mist-blue"
theme_bundle="$stage/cream-mist-blue"
theme_name="Orca-Cream-Mist-Blue-Theme.zip"
mkdir -p "$theme_bundle/themes" "$theme_bundle/terminal"
cp "$project/LICENSE" "$theme_bundle/"
cp "$theme/"{README.md,orca-plugin.json,source-details.css} "$theme_bundle/"
cp "$theme/themes/light.json" "$theme_bundle/themes/"
cp "$theme/terminal/light.json" "$theme_bundle/terminal/"
ditto -c -k --keepParent --norsrc --noextattr --noqtn --noacl "$theme_bundle" "$stage/$theme_name"

mv "$stage/$name" "$output/$name"
mv "$stage/$theme_name" "$output/$theme_name"
printf '%s\n' "$output/$name" "$output/$theme_name"
