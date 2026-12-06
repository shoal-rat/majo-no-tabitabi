#!/bin/bash
# The world bake is deterministic: one web commit and one version of tools/bake give the same bytes on any machine
# (GPU or SwiftShader, macOS or Linux). tools/ci/world.sha256 records those files; this compares a bake with it.
#
#   tools/ci/world-check.sh [--dir assets/world] [--out list.sha256]   compare; exit 1 when a file differs
#   tools/ci/world-check.sh --record                                    write the record from assets/world
#
# Record after a bake from the pinned web commit whenever the pin or the bake tools change (same commit as that change).
# A record made for another web commit is not compared: the check says so and passes, so a pin move is not blocked.
set -euo pipefail
cd "$(dirname "$0")/../.."
LOCK=tools/ci/world.sha256
DIR=assets/world OUT= RECORD=
while [ $# -gt 0 ]; do
  case "$1" in
    --dir) DIR=$2; shift 2 ;;
    --out) OUT=$2; shift 2 ;;
    --record) RECORD=1; shift ;;
    *) echo "world-check: unknown option $1" >&2; exit 2 ;;
  esac
done
if command -v sha256sum >/dev/null; then SUM=(sha256sum); else SUM=(shasum -a 256); fi
note() { if [ -n "${GITHUB_ACTIONS:-}" ]; then echo "::$1::$2"; else echo "world-check: $2"; fi; }

[ -f "$DIR/world.json" ] || { echo "world-check: no bake in $DIR" >&2; exit 1; }
web=$(grep -o '"commit":"[0-9a-f]\{40\}"' "$DIR/world.json" | head -1 | cut -d'"' -f4 || true)
[ -n "$web" ] || { echo "world-check: $DIR/world.json names no web commit (a bake from before the deterministic bake?)" >&2; exit 1; }
# every file the bake wrote, by path inside the world folder; bake-summary.json is the run's log (times, durations)
list=$(cd "$DIR" && find . -type f ! -name bake-summary.json ! -name '*.import' ! -name .DS_Store | LC_ALL=C sort | tr '\n' '\0' | xargs -0 "${SUM[@]}")
agg=$(printf '%s\n' "$list" | "${SUM[@]}" | cut -d' ' -f1)
n=$(printf '%s\n' "$list" | wc -l | tr -d ' ')
[ -z "$OUT" ] || printf '%s\n' "$list" > "$OUT"

if [ -n "$RECORD" ]; then
  { echo "# assets/world baked from web $web by tools/bake at this commit: $n files, aggregate $agg."
    echo "# Written by tools/ci/world-check.sh --record; CI compares every fresh bake with it (docs/systems/ci.md)."
    echo "web=$web"
    printf '%s\n' "$list"; } > "$LOCK"
  echo "world-check: recorded $n files from web ${web:0:7} → $LOCK (aggregate $agg)"
  exit 0
fi

[ -f "$LOCK" ] || { note warning "no $LOCK yet: world aggregate $agg ($n files), not compared"; exit 0; }
want_web=$(sed -n 's/^web=//p' "$LOCK")
if [ "$want_web" != "$web" ]; then
  note warning "$LOCK records web ${want_web:0:7}, this bake is from web ${web:0:7}: not compared (record it: tools/ci/world-check.sh --record)"
  echo "world aggregate $agg ($n files)"
  exit 0
fi
want=$(grep -v -e '^#' -e '^web=' "$LOCK")
if [ "$want" = "$list" ]; then
  echo "world matches $LOCK: $n files, aggregate $agg (web ${web:0:7})"
  exit 0
fi
# name the files that differ: path present in one list only, or present in both with another hash
diffs=$(diff <(printf '%s\n' "$want") <(printf '%s\n' "$list") | sed -n 's/^\([<>]\) [0-9a-f]*  \(.*\)/\2/p' | LC_ALL=C sort | uniq -c \
  | awk '{ print ($1 > 1 ? "changed " : "added or missing ") $2 }' || true)
note error "the bake differs from $LOCK (web ${web:0:7}): $(printf '%s\n' "$diffs" | wc -l | tr -d ' ') files; aggregate $agg"
printf '%s\n' "$diffs" | head -n 60
exit 1
