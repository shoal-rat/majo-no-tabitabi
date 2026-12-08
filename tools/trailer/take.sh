#!/bin/bash
# Render one trailer take off-screen: 1920x1080, 60 fps, a fixed 1/60 s game step per frame, then H.264.
#
#   tools/trailer/take.sh <shot> [--master] [--keep-raw] [game args …]
#
# <shot>: a name in tools/trailer/shots/ (s01_flowersea_broom), a path to a .gd, or a res:// path. How to write one:
# tools/trailer/shot.gd. Extra args go to the game after `--` (e.g. --hour=17 to try another light).
# Output: $TAKES_DIR/<name>/ (default: the folder majo-trailer-2/takes beside this repo, outside any repo):
#   <name>.mp4         H.264 High, CRF 14, yuv420p BT.709 (tv range), 1 s GOP, faststart
#   <name>.master.mkv  with --master: lossless FFV1 (RGB) for grading
#   still.jpg          the middle frame, 960 px wide (a contact still)
#   take.json          frames, timing (s/frame), the fixed-step check; take.log is the game's log
# Godot runs only through tools/godot.sh: off-screen (1x1 px window parked at -30000,-30000, no Dock icon, no focus),
# with --fixed-fps 60 (no real-time sync: slow renders still give an exact 60 fps take) and --disable-render-loop (the
# rig draws each frame once itself). Journeys are never saved (off-screen runs and --nosave).
set -u
cd "$(dirname "$0")/../.." || exit 1
GODOT="${GODOT:-tools/godot.sh}"
[ $# -ge 1 ] || { sed -n 2,16p "$0"; exit 2; }
SHOT="$1"; shift
MASTER=0; KEEP=0; EXTRA=()
for a in "$@"; do
  case "$a" in
    --master) MASTER=1 ;;
    --keep-raw) KEEP=1 ;;
    *) EXTRA+=("$a") ;;
  esac
done
case "$SHOT" in
  res://*) RES="$SHOT" ;;
  *.gd) RES="res://${SHOT#./}" ;;
  *) RES="res://tools/trailer/shots/$SHOT.gd" ;;
esac
FILE="${RES#res://}"
[ -f "$FILE" ] || { echo "take: no shot file $FILE" >&2; exit 2; }
NAME="$(basename "$FILE" .gd)"
TAKES="${TAKES_DIR:-$(cd .. && pwd)/majo-trailer-2/takes}"
OUT="$TAKES/$NAME"
mkdir -p "$OUT" || exit 1
OUT="$(cd "$OUT" && pwd)"
rm -f "$OUT/frames.rgb" "$OUT/take.json"

echo "take $NAME → $OUT"
START=$(date +%s)
"$GODOT" --path . --fixed-fps 60 --disable-render-loop --disable-vsync --resolution 1x1 --position -30000,-30000 \
  -- --offscreen --size=1920x1080 --take="$RES" --take-out="$OUT" ${EXTRA[@]+"${EXTRA[@]}"} > "$OUT/take.log" 2>&1
CODE=$?
grep -E "^\[take\]|SCRIPT ERROR|^ERROR: .*(take|shot)" "$OUT/take.log" | head -40
[ -f "$OUT/take.json" ] || { echo "take: the run left no take.json (exit $CODE); see $OUT/take.log" >&2; exit 1; }

read -r W H FR < <(python3 -c "import json,sys; d=json.load(open(sys.argv[1])); print(d['width'], d['height'], d['frames'])" "$OUT/take.json")
BYTES=$(stat -f %z "$OUT/frames.rgb" 2>/dev/null || stat -c %s "$OUT/frames.rgb")
[ "$BYTES" = "$((W * H * 3 * FR))" ] || { echo "take: frames.rgb holds $BYTES bytes, want $((W * H * 3 * FR))" >&2; exit 1; }

RAW=(-f rawvideo -pix_fmt rgb24 -video_size "${W}x${H}" -framerate 60 -i "$OUT/frames.rgb")
ffmpeg -y -hide_banner -loglevel error "${RAW[@]}" \
  -vf "scale=out_color_matrix=bt709:out_range=tv:flags=bicubic+accurate_rnd+full_chroma_int,format=yuv420p" \
  -c:v libx264 -preset slow -crf 14 -profile:v high -g 60 -x264-params aq-mode=3 \
  -colorspace bt709 -color_primaries bt709 -color_trc bt709 -color_range tv -movflags +faststart "$OUT/$NAME.mp4" || exit 1
if [ "$MASTER" = 1 ]; then
  ffmpeg -y -hide_banner -loglevel error "${RAW[@]}" -vf format=gbrp -c:v ffv1 -level 3 -g 1 -slices 16 \
    "$OUT/$NAME.master.mkv" || exit 1
fi
[ "$KEEP" = 1 ] || rm -f "$OUT/frames.rgb"
MID=$(python3 -c "print(round($FR / 2 / 60, 3))")
ffmpeg -y -hide_banner -loglevel error -ss "$MID" -i "$OUT/$NAME.mp4" -frames:v 1 -vf scale=960:-1 -q:v 3 "$OUT/still.jpg"

# the checks: size, rate, frame count, and near-duplicate frames (mpdecimate drops ~0 on a moving shot)
PROBE=$(ffprobe -v error -select_streams v:0 -count_frames \
  -show_entries stream=width,height,r_frame_rate,nb_read_frames -of csv=p=0 "$OUT/$NAME.mp4")
KEPT=$(ffprobe -v error -f lavfi -i "movie=$OUT/$NAME.mp4,mpdecimate" -count_frames \
  -show_entries stream=nb_read_frames -of csv=p=0)
python3 - "$OUT/take.json" "$PROBE" "$KEPT" "$(( $(date +%s) - START ))" <<'PY'
import json, sys
d = json.load(open(sys.argv[1]))
w, h, rate, n = sys.argv[2].split(",")
kept, wall = int(sys.argv[3]), int(sys.argv[4])
ok = (int(w), int(h), rate, int(n)) == (1920, 1080, "60/1", d["expected"]) and d["bad_steps"] == d["time_slips"] == 0
print(f"take: {w}x{h} {rate} fps, {n} frames (expected {d['expected']} = {d['seconds'] + 2 * d['handles']:g} s x 60), "
      f"mpdecimate drops {int(n) - kept}, bad steps {d['bad_steps']}, time slips {d['time_slips']}, "
      f"{d['s_per_frame']} s/frame, {wall} s in all "
      f"-> {'OK' if ok else 'CHECK'}")
sys.exit(0 if ok else 1)
PY
