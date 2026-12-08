#!/bin/bash
set -euo pipefail

project="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
if [[ "$#" -gt 1 ]]; then
    printf '用法：%s [配音文件]\n' "$0" >&2
    exit 2
fi
if [[ "$#" -eq 1 && ! -f "$1" ]]; then
    printf '找不到配音文件：%s\n' "$1" >&2
    exit 2
fi
mkdir -p "$project/build"
work="$(mktemp -d "$project/build/.audio.XXXXXXXX")"
trap 'rm -rf -- "$work"' EXIT
python3 - "$work/chimes.wav" <<'PY'
import math
import sys
import wave

rate = 48000
opening_length = 7.50

# Soft door chimes lead into a gently rolled D-add9 chord on the flash.
# start, frequency, strength, ring decay, stereo position
chimes = (
    (0.320, 587.33, 0.073, 0.50, -0.24),
    (0.346, 880.00, 0.027, 0.36, 0.13),
    (1.280, 739.99, 0.061, 0.56, 0.19),
    (1.316, 987.77, 0.023, 0.38, -0.13),
    (3.000, 587.33, 0.098, 1.03, -0.20),
    (3.063, 739.99, 0.054, 0.91, -0.05),
    (3.132, 880.00, 0.040, 0.81, 0.23),
    (3.205, 1318.51, 0.024, 0.77, 0.12),
    (4.340, 1567.98, 0.016, 0.48, 0.08),
)
# Measured in units of each chime's fundamental. Brighter modes damp sooner.
modes = (
    (1.000, 1.00, 1.00),
    (2.006, 0.16, 0.50),
    (2.747, 0.10, 0.29),
    (4.073, 0.046, 0.16),
    (5.431, 0.023, 0.095),
)
frames = round(opening_length * rate)
left = [0.0] * frames
right = [0.0] * frames
for start, frequency, strength, decay, pan in chimes:
    offset = round(start * rate)
    length = min(frames - offset, round(4 * decay * rate))
    left_gain = strength * (1 - 0.45 * pan)
    right_gain = strength * (1 + 0.45 * pan)
    for i in range(length):
        age = i / rate
        attack = 1 - math.exp(-age / 0.006)
        release = min(1, (length - i) / (rate * 0.065))
        # The small initial pitch relaxation gives the impact a less electronic edge.
        cycles = frequency * (age + 0.000072 * (1 - math.exp(-age / 0.024)))
        tone = sum(level * math.exp(-age / (decay * ring))
                   * math.sin(math.tau * cycles * ratio) for ratio, level, ring in modes)
        sample = tone * attack * release
        left[offset + i] += left_gain * sample
        right[offset + i] += right_gain * sample

# A small, dark room return. Different early reflections widen the dry chimes
# slightly, with a quiet decaying tail and no reverberation applied to the voice.
room = []
filtered = 0.0
for l, r in zip(left, right):
    filtered += 0.12 * ((l + r) * 0.5 - filtered)
    room.append(filtered)
reflections = (
    (0.014, 0.062, 0.027), (0.022, 0.024, 0.053),
    (0.040, 0.032, 0.051), (0.067, 0.033, 0.018),
    (0.103, 0.023, 0.030), (0.149, 0.017, 0.013),
    (0.207, 0.011, 0.014), (0.291, 0.007, 0.005),
    (0.386, 0.004, 0.006), (0.487, 0.003, 0.002),
)
for delay, gain_l, gain_r in reflections:
    offset = round(delay * rate)
    for i in range(offset, frames):
        reflection = room[i - offset]
        left[i] += gain_l * reflection
        right[i] += gain_r * reflection

def pcm(sample):
    value = round(max(-1, min(0.999999, sample)) * 8388608)
    return value.to_bytes(3, "little", signed=True)

output = bytearray()
for l, r in zip(left, right):
    output.extend(pcm(l))
    output.extend(pcm(r))
with wave.open(sys.argv[1], "wb") as audio:
    audio.setparams((2, 3, rate, 0, "NONE", "not compressed"))
    audio.writeframes(output)

PY
afconvert -f m4af -d aac@48000 -s 0 -b 160000 -q 127 "$work/chimes.wav" "$work/chimes.m4a"
if [[ "$#" -eq 1 ]]; then
    xcrun swiftc -O -module-cache-path "$work/module-cache" \
        "$project/Sources/IntroVoice.swift" "$project/scripts/mix-intro-voice.swift" -o "$work/mix-intro-voice"
    "$work/mix-intro-voice" "$1" "$work/chimes.wav" "$work/intro.wav"
    afconvert -f m4af -d aac@48000 -s 0 -b 160000 -q 127 "$work/intro.wav" "$work/intro.m4a"
else
    cp "$work/chimes.m4a" "$work/intro.m4a"
fi
mv "$work/chimes.m4a" "$project/assets/chino-chimes.m4a"
mv "$work/intro.m4a" "$project/assets/chino-intro.m4a"
