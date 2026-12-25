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
ffmpeg -v error -f lavfi -i color=c=blue:s=320x180:r=30:d=1 \
    -f lavfi -i sine=frequency=880:duration=1 -f lavfi -i sine=frequency=220:duration=1 \
    -map 0:v -map 1:a -map 2:a -c:v libx264 -pix_fmt yuv420p -c:a aac -t 1 "$easyrec_fixture_dir/second.mp4"
ffmpeg -v error -i "$easyrec_fixture_dir/first.mp4" -map 0:v -map 0:a:0 -c copy "$easyrec_fixture_dir/system.mp4"
ffmpeg -v error -i "$easyrec_fixture_dir/first.mp4" -map 0:v -map 0:a:0 -c:v copy -c:a aac -ar 48000 -ac 2 "$easyrec_fixture_dir/tone.mp4"
ffmpeg -v error -i "$easyrec_fixture_dir/second.mp4" -map 0:v -map 0:a:0 -c:v copy -c:a aac -ar 48000 -ac 2 "$easyrec_fixture_dir/restored.mp4"
swiftc Sources/EasyRec/App/AppLanguage.swift -parse-as-library Sources/EasyRec/Capture/RecordingSegments.swift \
    Tests/SegmentChecks.swift -o build/segment-checks
build/segment-checks "$easyrec_fixture_dir"
ffmpeg -v error -xerror -i "$easyrec_fixture_dir/joined.mp4" -map 0 -fps_mode passthrough -enc_time_base demux -f null -
python3 - "$easyrec_fixture_dir" <<'PY'
import array
import json
import pathlib
import subprocess
import sys

# Decode the timeline to check that each track goes quiet only when absent.
def peaks(name, index):
    samples = array.array("h")
    samples.frombytes(subprocess.check_output([
        "ffmpeg", "-v", "error", "-i", str(pathlib.Path(sys.argv[1]) / name),
        "-map", f"0:a:{index}", "-af", "aresample=async=1:first_pts=0",
        "-ar", "8000", "-ac", "1", "-f", "s16le", "-",
    ]))
    return [max(map(abs, samples[t:t + 4000])) for t in (2000, 10000, 18000)]

for name, index in [("joined.mp4", 0), ("joined.mp4", 1), ("muted.mp4", 1), ("mic-only.mp4", 0)]:
    before, during, after = peaks(name, index)
    assert before > 500 and during < 50 and after > 500, (name, index, before, during, after)
assert min(peaks("muted.mp4", 0)) > 500
print("PASS: Muted tracks go silent and return while the other track stays audible")

for name in ("joined.mp4", "trimmed-joined.mp4"):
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
