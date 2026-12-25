#!/bin/bash
# The look studio (tools/look/studio.gd): one off-screen, silent game that takes orders.
#   tools/look/studio.sh <name> do '<order as JSON>' [timeout s]    send an order and wait for the answer; the game is
#                                                                   started first when it is not running (about 40 s)
#   tools/look/studio.sh <name> [--size=1280x720] [--quality=high] [more game args]   start it with other settings
#                                                                   (run in the background)
# It leaves by itself after a few idle minutes, or on '{"quit":true}'. Script changes (.gd) need a fresh start.
cd "$(dirname "$0")/../.." || exit 1
N="$1"; shift
D=".tmp/studio/$N"; mkdir -p "$D"
alive() { [ -f "$D/pid" ] && kill -0 "$(cat "$D/pid")" 2>/dev/null; }
if [ "$1" = do ]; then
  if ! alive; then
    nohup "$0" "$N" > /dev/null 2>&1 &
    for _ in $(seq 1 600); do sleep 0.3; [ "$(head -1 "$D/done.txt" 2>/dev/null)" = ready ] && break; done
  fi
  ID="$(date +%s)$RANDOM"
  python3 - "$D" "$ID" "$2" <<'P' || exit 1
import json, os, sys
d, i, o = sys.argv[1:4]
o = json.loads(o); o["id"] = i
open(d + "/order.tmp", "w").write(json.dumps(o)); os.rename(d + "/order.tmp", d + "/order.json")
P
  for _ in $(seq 1 $(( ${3:-100} * 5 ))); do
    [ "$(head -1 "$D/done.txt" 2>/dev/null)" = "$ID" ] && { tail -n +2 "$D/done.txt"; echo; grep -E "SHADER ERROR|SCRIPT ERROR|^ERROR" "$D/log.txt" | sort | uniq -c | tail -8; exit 0; }
    alive || break
    sleep 0.2
  done
  echo "no answer; log:"; tail -5 "$D/log.txt"; exit 1
fi
rm -f "$D/order.json" "$D/done.txt"
echo $$ > "$D/pid"
SIZE=1280x720; ARGS=()
for a in "$@"; do case "$a" in --size=*) SIZE="${a#--size=}" ;; *) ARGS+=("$a") ;; esac; done
exec tools/godot.sh --path . --fixed-fps 60 --disable-render-loop --disable-vsync --resolution 1x1 --position -30000,-30000 \
  -- --offscreen --nosave --size=$SIZE --take=res://tools/look/studio.gd --take-out="$D/takeout" --studio="$N" "${ARGS[@]}" > "$D/log.txt" 2>&1
