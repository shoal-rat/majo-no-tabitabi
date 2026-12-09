#!/bin/bash
# web/shoot.sh <prefix> [setup ...]: the web side of the sweep, every setup in its own play.mjs run (a fresh page, as
# probe.sh gives every setup a fresh process) → this repo's .tmp/sweep/img/<prefix><frame>.png and, for NPC rows,
# <prefix><setup>.json (the tracked face box). Default: every setup. SETUPS=<file> (default ../setups.json),
# WEB=<web repo> (default: majo-no-tabitabi-public beside this repo). Each run's folder in the web repo's .tmp/play is
# removed once its frames are copied; logs stay in .tmp/sweep/web/<setup>.log.
HERE="$(cd "$(dirname "$0")" && pwd)"
ROOT="$(cd "$HERE/../../../.." && pwd)"
WEB="${WEB:-$ROOT/../majo-no-tabitabi-public}"
SET="${SETUPS:-$HERE/../setups.json}"
PRE="$1"; shift
IMG="$ROOT/.tmp/sweep/img"; TMP="$ROOT/.tmp/sweep/web"
mkdir -p "$IMG" "$TMP"
NAMES="$*"
[ -n "$NAMES" ] || NAMES=$(python3 -c "import json,sys; print(' '.join(r['name'] for r in json.load(open(sys.argv[1]))))" "$SET")
for s in $NAMES; do
  python3 -c "import json,sys; json.dump([r for r in json.load(open(sys.argv[1])) if r['name'] == sys.argv[2]], open(sys.argv[3], 'w'))" "$SET" "$s" "$TMP/one.json"
  "$HERE/gen.sh" "$TMP/one.json" "$PRE" > "$TMP/capture.js"
  D="sweep-$PRE$s"
  (cd "$WEB" && node tools/play.mjs --name "$D" --quality high --size 1280x720 --timeout 900 --script "$TMP/capture.js") > "$TMP/$s.log" 2>&1
  cp "$WEB/.tmp/play/$D/$PRE$s"*.png "$IMG/" 2>/dev/null || echo "[web] $s: no frames (see $TMP/$s.log)"
  rm -rf "$WEB/.tmp/play/$D"
  python3 - "$TMP/$s.log" "$s" "$IMG/$PRE$s.json" <<'PY'
import json, sys, re
log, name, side = sys.argv[1:4]
txt = open(log).read()
m = re.search(r'^result: (.*?)^(?:screenshots:|OK \(|FINISHED)', txt, re.S | re.M)
if not m:
    print(f'[web] {name}: no result'); sys.exit()
out = json.loads(m.group(1))
for l in out.get('log', []):
    print('[web]', l)
info = out.get(name, {})
print(f"[web] {name} cam {info.get('cam')} sunDir {info.get('sunDir')} cover {info.get('cover')} wTime {info.get('wTime')}")
if f'{name}_face' in out:
    box = out[f'{name}_face']
    eh = out.get(f'{name}_eye_h')
    json.dump({'face': box, 'eye_h': eh} if box else {}, open(side, 'w'))
    print(f'[web] {name} face box {box} eye height {eh}')
PY
done
rm -f "$TMP/one.json" "$TMP/capture.js"
