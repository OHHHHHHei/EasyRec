#!/bin/zsh
set -euo pipefail
cd "${0:A:h:h}"
if ! command -v ffmpeg >/dev/null; then
    print -u2 "This media integration check requires ffmpeg."
    exit 1
fi
mkdir -p build
easyrec_fixture_dir="$(mktemp -d "$PWD/build/media-check.XXXXXX")"
ffmpeg -v error -f lavfi -i color=c=red:s=320x180:r=30:d=1 \
    -f lavfi -i sine=frequency=440:duration=1 -f lavfi -i sine=frequency=660:duration=1 \
    -map 0:v -map 1:a -map 2:a -c:v libx264 -pix_fmt yuv420p -c:a aac -t 1 "$easyrec_fixture_dir/first.mp4"
ffmpeg -v error -f lavfi -i color=c=green:s=320x180:r=30:d=1 \
    -c:v libx264 -pix_fmt yuv420p "$easyrec_fixture_dir/silent.mp4"
# Extend only the movie, track and edit durations in this one-second fixture.
# ScreenCaptureKit can leave the media samples unchanged while a window stays still.
for fps in 30 60; do
    ffmpeg -v error -f lavfi -i "testsrc2=s=320x180:r=$fps:d=1" \
        -c:v libx264 -movie_timescale 1000 -use_editlist 1 "$easyrec_fixture_dir/motion-$fps.mp4"
done
python3 - "$easyrec_fixture_dir" <<'PY'
import pathlib
import struct
import sys

root = pathlib.Path(sys.argv[1])
for fps in (30, 60):
    data = bytearray((root / f"motion-{fps}.mp4").read_bytes())
    for box, offset in [(b"mvhd", 20), (b"tkhd", 24), (b"elst", 12)]:
        position = data.index(box) + offset
        assert struct.unpack_from(">I", data, position)[0] == 1000
        struct.pack_into(">I", data, position, 3000)
    (root / f"held-{fps}.mp4").write_bytes(data)
PY
ffmpeg -v error -f lavfi -i color=c=blue:s=320x180:r=30:d=1 \
    -f lavfi -i sine=frequency=880:duration=1 -f lavfi -i sine=frequency=220:duration=1 \
    -map 0:v -map 1:a -map 2:a -c:v libx264 -pix_fmt yuv420p -c:a aac -t 1 "$easyrec_fixture_dir/second.mp4"
ffmpeg -v error -i "$easyrec_fixture_dir/first.mp4" -map 0:v -map 0:a:0 -c copy "$easyrec_fixture_dir/system.mp4"
ffmpeg -v error -i "$easyrec_fixture_dir/first.mp4" -map 0:v -map 0:a:0 -c:v copy -c:a aac -ar 48000 -ac 2 "$easyrec_fixture_dir/tone.mp4"
ffmpeg -v error -i "$easyrec_fixture_dir/second.mp4" -map 0:v -map 0:a:0 -c:v copy -c:a aac -ar 48000 -ac 2 "$easyrec_fixture_dir/restored.mp4"
# Capture can stop producing new pictures while the microphone keeps recording.
ffmpeg -v error -i "$easyrec_fixture_dir/silent.mp4" \
    -f lavfi -i "sine=frequency=1213:sample_rate=48000:duration=1.25" \
    -map 0:v -map 1:a -c:v copy -c:a aac -ac 2 "$easyrec_fixture_dir/ending.mp4"
# Two long frames exercise the final picture after an earlier segment needed extension.
ffmpeg -v error -f lavfi -i color=c=green:s=320x180:r=2:d=1 \
    -f lavfi -i "sine=frequency=1213:sample_rate=48000:duration=1" \
    -map 0:v -map 1:a -c:v libx264 -c:a aac -ac 2 "$easyrec_fixture_dir/slow.mp4"
# Match two capture restarts: a short audio tail, then AAC with 25 ms of
# leading silence. A longer pause inside an audio track must stay silent.
for delay in 0 25 180; do
    ffmpeg -v error -i "$easyrec_fixture_dir/silent.mp4" \
        -f lavfi -i "sine=frequency=1213:sample_rate=48000:duration=1" \
        -map 0:v -map 1:a -c:v copy -af "adelay=${delay}:all=1,atrim=duration=0.99" \
        -c:a aac -ac 2 "$easyrec_fixture_dir/restart-$delay.mp4"
done
swiftc Sources/EasyRec/App/AppLanguage.swift -parse-as-library Sources/EasyRec/Capture/RecordingSegments.swift \
    Sources/EasyRec/Capture/AudioJoin.swift Sources/EasyRec/Capture/RecordingRecovery.swift \
    Sources/EasyRec/Capture/RecordingDetails.swift Tests/SegmentChecks.swift -o build/segment-checks
build/segment-checks "$easyrec_fixture_dir"
ffmpeg -v error -xerror -i "$easyrec_fixture_dir/joined.mp4" -map 0 -fps_mode passthrough -enc_time_base demux -f null -
python3 - "$easyrec_fixture_dir" <<'PY'
import array
import itertools
import json
import pathlib
import subprocess
import sys

# Decode the timeline to check that each track goes quiet only when absent.
def peaks(name, index, trim=0):
    samples = array.array("h")
    samples.frombytes(subprocess.check_output([
        "ffmpeg", "-v", "error", "-i", str(pathlib.Path(sys.argv[1]) / name),
        "-map", f"0:a:{index}", "-af", "aresample=async=1:first_pts=0",
        "-ar", "8000", "-ac", "1", "-f", "s16le", "-",
    ]))
    return [max(map(abs, samples[t - trim:t - trim + 4000])) for t in (2000, 10000, 18000)]

for name, index in [("joined.mp4", 0), ("joined.mp4", 1), ("muted.mp4", 1), ("mic-only.mp4", 0)]:
    before, during, after = peaks(name, index)
    assert before > 500 and during < 50 and after > 500, (name, index, before, during, after)
assert min(peaks("muted.mp4", 0)) > 500
print("PASS: Muted tracks go silent and return while the other track stays audible")

root = pathlib.Path(sys.argv[1])

def decode(path):
    pcm = array.array("h")
    pcm.frombytes(subprocess.check_output([
        "ffmpeg", "-v", "error", "-xerror", "-threads", "1", "-i", str(path),
        "-map", "0:a:0", "-ar", "48000", "-ac", "1", "-f", "s16le", "-",
    ]))
    return pcm

# Scan the whole signal in 1 ms windows at -60 dBFS. Affected exports could
# go quiet within the first 200 ms, well before the first segment boundary.
def longest_gap(pcm):
    powers = (sum(x*x for x in pcm[i:i+48]) / 48 for i in range(0, len(pcm), 48))
    quiet = (power < (32768 * 0.001)**2 for power in powers)
    return max((len(list(group)) for silent, group in itertools.groupby(quiet) if silent), default=0)

exports = sorted(root.glob("restarts-*.mp4"))
assert len(exports) == 12
for path in exports:
    pcm = decode(path)
    assert abs(len(pcm) - 4 * 48000) < 2000, path
    gap = max(longest_gap(pcm[:3000*48]), longest_gap(pcm[3180*48:3990*48]))
    assert gap < 5, (path, "Unexpected silence in ms", gap)
    assert longest_gap(pcm[3000*48:3180*48]) >= 175, (path, "Intentional pause shifted")
    assert max(map(abs, pcm[145000:150000])) < 50, (path, "Intentional silence was removed")
    assert max(map(abs, pcm[160000:165000])) > 500, path
print("PASS: 12 consecutive exports preserve the tone, intentional pause and restart timing")

for name, ms, fps in [("ending-single.mp4", 1250, 60), ("ending-joined.mp4", 3500, 30)]:
    path = root / name
    pcm = decode(path)
    assert len(pcm) >= ms*48 and longest_gap(pcm[:(ms-2)*48]) < 5, (name, "Truncated microphone tail")
    frames = subprocess.check_output([
        "ffmpeg", "-v", "error", "-xerror", "-i", str(path), "-vf", f"fps={fps},scale=1:1",
        "-pix_fmt", "rgb24", "-f", "rawvideo", "-",
    ])
    assert len(frames) == ms * fps // 1000 * 3, (name, "Truncated video tail", len(frames) // 3)
    assert all(g > r and g > b for r, g, b in zip(frames[::3], frames[1::3], frames[2::3])), name
print("PASS: Single and joined recordings retain the picture and audio to the last frame")

for name, expected in [("saved-30-1.mp4", 3), ("saved-30-2.mp4", 6), ("saved-60-2.mp4", 6)]:
    path = pathlib.Path(sys.argv[1]) / name
    duration = subprocess.check_output([
        "ffprobe", "-v", "error", "-select_streams", "v:0", "-show_entries",
        "stream=duration", "-of", "csv=p=0", str(path),
    ])
    assert abs(float(duration) - expected) < 0.05, (name, duration)
    if expected == 6:
        # A gap filled with black would have the correct duration but lose the picture.
        pixels = subprocess.check_output([
            "ffmpeg", "-v", "error", "-i", str(path), "-ss", "5", "-frames:v", "1",
            "-vf", "scale=32:18", "-pix_fmt", "gray", "-f", "rawvideo", "-",
        ])
        assert pixels and max(pixels) > 100, name
print("PASS: Single and joined recordings preserve the static tail in other players")

# A 0.7 s trim inside the green middle section must contain only green frames.
frames = subprocess.check_output([
    "ffmpeg", "-v", "error", "-xerror", "-i", str(pathlib.Path(sys.argv[1]) / "joined-trim-2.mp4"),
    "-vf", "scale=1:1", "-pix_fmt", "rgb24", "-f", "rawvideo", "-",
])
assert frames and all(g > r and g > b for r, g, b in zip(frames[::3], frames[1::3], frames[2::3]))
for index in (0, 1):
    before, during, after = peaks("joined-trim.mp4", index, trim=2000)
    assert before > 500 and during < 50 and after > 500
print("PASS: Trimmed frames exclude both ends and preserve two audio tracks and silence")

for name in ("joined.mp4", "trimmed-joined.mp4", "saved-30-2.mp4", "saved-60-2.mp4", "joined-trim.mp4"):
    path = pathlib.Path(sys.argv[1]) / name
    result = subprocess.check_output([
        "ffprobe", "-v", "error", "-select_streams", "v:0", "-show_packets",
        "-show_entries", "packet=pts_time,dts_time", "-of", "json", str(path),
    ])
    packets = json.loads(result)["packets"]
    decode_times = [float(packet["dts_time"]) for packet in packets]
    presentation_times = [packet["pts_time"] for packet in packets]
    assert all(a < b for a, b in zip(decode_times, decode_times[1:])), name
    assert len(set(presentation_times)) == len(presentation_times), name
print("PASS: Exported MP4 timestamps remain ordered across trimmed H.264 boundaries")
PY
print "Media fixtures: $easyrec_fixture_dir"
