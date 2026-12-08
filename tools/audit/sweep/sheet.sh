#!/bin/bash
# sheet.sh out.jpg "setupA setupB ..." prefixA prefixB [prefixC]: one row per setup (640x360 per column), labelled
cd "$(dirname "$0")/../../../.tmp/sweep" || exit 1   # frames in .tmp/sweep/img; out.jpg relative to it
OUTF="$1"; LIST="$2"; shift 2
F=/System/Library/Fonts/Geneva.ttf
ROWS=()
for s in $LIST; do
  COLS=()
  for p in "$@"; do
    f="img/${p}${s}.png"
    [ -f "$f" ] || f="xc:#333"
    COLS+=( \( -size 1280x720 "$f" -resize 640x360! -fill white -undercolor '#000a' -font $F -pointsize 17 -annotate +8+22 " ${p%_} · ${s} " \) )
  done
  ROWS+=( \( "${COLS[@]}" +append \) )
done
magick "${ROWS[@]}" -append -quality 86 "$OUTF"
