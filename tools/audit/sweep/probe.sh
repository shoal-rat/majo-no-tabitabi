#!/bin/bash
# probe.sh <prefix> [--shared] [extra game args]: capture the matched web setups on the client (off-screen, 1280x720,
# quality high) → .tmp/sweep/img/<prefix><setup>.png (+ <prefix><setup>.json: tracked boxes of the NPC rows), log
# .tmp/sweep/probe_<prefix>.log. Extra args: --probe-only=a,b --probe-setups=res://… --probe-variants=pre:spec;pre:spec
# Every setup runs in its own Godot process, so a setup gives the same frame alone or in a full run (r12: in one process
# state carried from row to row — the sky clock, weather, story, streaming, caches — and moved patches by up to d 160).
# --shared: all rows in one process (faster; A/B variants inside a row stay fair, rows are not independent).
cd "$(dirname "$0")/../../.." || exit 1
PRE="$1"; shift
SHARED=0; ONLY=""; SET="tools/audit/sweep/setups.json"; ARGS=()
for a in "$@"; do
  case "$a" in
    --shared) SHARED=1 ;;
    --probe-only=*) ONLY="${a#--probe-only=}" ;;
    --probe-setups=*) SET="${a#--probe-setups=}"; SET="${SET#res://}"; ARGS+=("$a") ;;
    *) ARGS+=("$a") ;;
  esac
done
mkdir -p .tmp/sweep/img
LOG=".tmp/sweep/probe_$PRE.log"
run() {
  tools/godot.sh --path . --fixed-fps 60 --disable-render-loop --disable-vsync --resolution 1x1 --position -30000,-30000 \
    -- --offscreen --size=1280x720 --take=res://tools/audit/sweep/probe.gd --take-out=.tmp/sweep/takeout \
    --probe-prefix="$PRE" "$@" "${ARGS[@]}" >> "$LOG" 2>&1
}
: > "$LOG"
if [ "$SHARED" = 1 ]; then
  run ${ONLY:+--probe-only="$ONLY"}
else
  for s in $(python3 -c "import json,sys; o=[x for x in sys.argv[2].split(',') if x]; print(' '.join(r['name'] for r in json.load(open(sys.argv[1])) if not o or r['name'] in o))" "$SET" "$ONLY"); do
    run --probe-only="$s"
  done
fi
rm -rf .tmp/sweep/takeout
grep -E "^\[probe\]|SCRIPT ERROR|ERROR:" "$LOG" | grep -vE "never freed|still in use|leaked at exit|vstats|\] stats " | head -80
