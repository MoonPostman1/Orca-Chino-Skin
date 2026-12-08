#!/bin/bash
set -euo pipefail

project="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
output="${ORCA_CHINO_BUILD_DIR:-$project/build}"
if [[ "$#" -gt 1 ]]; then
    printf '用法：%s [应用路径]\n' "$0" >&2
    exit 2
fi
if [[ "$#" -eq 1 ]]; then
    app="$1"
else
    app="$("$project/build.sh")"
fi
mkdir -p "$output"
codesign --verify --strict "$app"
cmp "$project/LICENSE" "$app/Contents/Resources/LICENSE"
cmp "$project/assets/ARTWORK.md" "$app/Contents/Resources/ARTWORK.md"
preview="$output/startup-preview.png"
"$app/Contents/MacOS/OrcaChino" --render-preview "$preview"
background="$output/background-preview.png"
"$app/Contents/MacOS/OrcaChino" --render-background "$background"
pet="$output/pet-preview.png"
"$app/Contents/MacOS/OrcaChino" --render-pet "$pet"
sips -g pixelWidth -g pixelHeight "$preview"
sips -g pixelWidth -g pixelHeight -g hasAlpha "$background"
sips -g pixelWidth -g pixelHeight -g hasAlpha "$pet" | awk '
    { print }
    /pixelWidth:/ { width = $2 }
    /pixelHeight:/ { height = $2 }
    /hasAlpha:/ { alpha = $2 }
    END { exit !(width > 0 && height > 0 && alpha == "yes") }
'
for pose in open blink; do
    texture="chino-pet-$pose.png"
    cmp "$project/assets/$texture" "$app/Contents/Resources/$texture"
    sips -g pixelWidth -g pixelHeight -g hasAlpha "$app/Contents/Resources/$texture" | awk '
        /pixelWidth:/ { width = $2 }
        /pixelHeight:/ { height = $2 }
        /hasAlpha:/ { alpha = $2 }
        END { exit !(width == 366 && height == 640 && alpha == "yes") }
    '
done
for asset_voice in "$project/assets/voices/"*.m4a; do
    voice="$(basename "$asset_voice" .m4a)"
    clip="voices/$voice.m4a"
    cmp "$project/assets/$clip" "$app/Contents/Resources/$clip"
    afinfo "$app/Contents/Resources/$clip" | awk '
        /Data format:/ { rate = /48000 Hz, aac/ }
        /estimated duration:/ { duration = $3 }
        END { exit !(rate && duration > 0) }
    '
done
"$app/Contents/MacOS/OrcaChino" --check-pet-voices
for track in chino-intro chino-chimes; do
    afinfo "$app/Contents/Resources/$track.m4a" | awk '
        /File:/ { print }
        /Data format:/ { print; stereo48 = /2 ch, +48000 Hz, aac/ }
        /estimated duration:/ { print; duration = $3 }
        /^bit rate:/ { print; bitrate = $3 }
        END { exit !(stereo48 && duration >= 7.49 && duration <= 7.51 && bitrate >= 156000 && bitrate <= 164000) }
    '
done
"$app/Contents/MacOS/OrcaChino" --check-orca
