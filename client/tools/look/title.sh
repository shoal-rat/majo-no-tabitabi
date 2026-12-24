#!/bin/bash
# The title page's stills, off-screen and silent (tools/look/title_take.gd, views in tools/look/title.json).
#   tools/look/title.sh [--only=dawn,day] [--size=1280x720] [--prefix=a_] [--title-views=<file>]   PNGs → .tmp/title/
#   tools/look/title.sh pack     .tmp/title/{dawn,day,dusk,night}.png → assets/title/*.webp, 2560x1440 (then import once)
cd "$(dirname "$0")/../.." || exit 1
if [ "$1" = pack ]; then
  mkdir -p assets/title
  for n in dawn day dusk night; do
    [ -f ".tmp/title/$n.png" ] || continue
    q=90
    while :; do     # q 90, and never more than 600 KB
      cwebp -quiet -q $q -m 6 -sharp_yuv -resize 2560 1440 ".tmp/title/$n.png" -o "assets/title/$n.webp" || exit 1
      [ "$(stat -f %z "assets/title/$n.webp" 2>/dev/null || stat -c %s "assets/title/$n.webp")" -le 614400 ] || [ $q -le 70 ] && break
      q=$((q - 2))
    done
    echo "$n q$q $(stat -f %z "assets/title/$n.webp" 2>/dev/null)"
  done
  exit 0
fi
SIZE=2560x1440; ARGS=()
for a in "$@"; do case "$a" in --size=*) SIZE="${a#--size=}" ;; *) ARGS+=("$a") ;; esac; done
mkdir -p .tmp/title
tools/godot.sh --path . --fixed-fps 60 --disable-render-loop --disable-vsync --resolution 1x1 --position -30000,-30000 \
  -- --offscreen --nosave --size=$SIZE --take=res://tools/look/title_take.gd ${ARGS[@]+"${ARGS[@]}"} > .tmp/title/log.txt 2>&1 &
G=$!
# a script that does not load leaves the game standing there: it goes after LIMIT s, and at once when the log says so
for ((i = 0; i < ${LIMIT:-600}; i += 2)); do
  kill -0 $G 2>/dev/null || break
  grep -q "Failed to load script" .tmp/title/log.txt && break
  sleep 2
done
pkill -P $G 2>/dev/null; kill $G 2>/dev/null; wait $G 2>/dev/null
grep -E "^\[title\]|SHADER ERROR|SCRIPT ERROR" .tmp/title/log.txt | sort | uniq -c | head -60
