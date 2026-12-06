#!/bin/bash
# Copy the web edition's shipped assets into assets/web/ (gitignored) where Godot imports them.
#
#   tools/sync-web-assets.sh [--import]
#
#   - models (GLB), fonts, textures, lettering, licenses and manifest.json are mirrored as they are; the web's terrain
#     bake cache (_terrain_cache) is not copied (the client bakes its own world, tools/bake/).
#   - Audio: the web ships Opus in .ogg files, which Godot cannot import. The Opus files are mirrored into
#     assets/web/_audio_src/ (hidden from Godot by a .gdignore) and transcoded with ffmpeg + LAME (V0) to
#     assets/web/audio/<folder>/<id>.mp3 when missing or older than their source. Godot trims the LAME delay and
#     padding, so loops are gapless (checked: imported length = the Opus sample count).
#   - GLB: Godot's glTF importer rejects sparse accessors whose indices / values sit at an offset inside a shared
#     bufferView (the VRoid-converted characters' morph targets, valid glTF). The script gives each such block its own
#     exact-size bufferView: only the JSON chunk changes, the binary data and the model stay byte-identical.
#   - Re-runnable: rsync --delete mirrors the web folder but keeps what Godot made here (*.import files and the
#     textures it extracts from the GLBs), so a re-sync does not force a full re-import.
#   - Import settings: project.godot [importer_defaults] (GLB: materials as shipped, no LODs, no nodes from name
#     suffixes; MP3: no loop; fonts: no MSDF). Music and ambience loop: this script writes their .import params — music
#     loops from its loop start (web MUSIC_LOOP, data/gen/audio.names.json; a hot layer shares its track's), ambience
#     from 0. Existing .import files keep their uid; only the loop lines are changed.
#   - --import runs `Godot --headless --import` afterwards and writes the log to .tmp/data/import.log.
# Needs: rsync, node, ffmpeg with libmp3lame. The web repo defaults to ../majo-no-tabitabi-public (or $MAJO_WEB).
set -euo pipefail
cd "$(dirname "$0")/.." || exit 1
WEB="${MAJO_WEB:-../majo-no-tabitabi-public}"
GODOT="${GODOT:-/Applications/Godot.app/Contents/MacOS/Godot}"
SRC="$WEB/assets"
DEST="assets/web"
if [ ! -d "$SRC/models" ]; then echo "[sync] no web assets at $SRC (set MAJO_WEB)" >&2; exit 1; fi
command -v ffmpeg >/dev/null || { echo "[sync] ffmpeg (with libmp3lame) is needed for the audio" >&2; exit 1; }
mkdir -p "$DEST/_audio_src" "$DEST/audio"
touch "$DEST/_audio_src/.gdignore"

# rsync uses the first rule that matches: the protect rules (what Godot made here) must come before the includes.
# audio/ and _audio_src/ are excluded here (so never deleted by this pass) and handled below.
rsync -a --delete \
  --filter='P *.import' \
  --filter='P /models/**.png' --filter='P /models/**.jpg' --filter='P /models/**.jpeg' \
  --exclude='.DS_Store' \
  --include='/models/***' --include='/fonts/***' --include='/textures/***' \
  --include='/lettering/***' --include='/licenses/***' --include='/manifest.json' \
  --exclude='*' \
  "$SRC/" "$DEST/"
rsync -a --delete --filter='P .gdignore' --exclude='.DS_Store' "$SRC/audio/" "$DEST/_audio_src/"

# GLB: one exact-size bufferView per sparse indices / values block (deterministic: same input, same bytes)
node - "$DEST/models" <<'NODE'
const fs = require('fs'), path = require('path');
const SIZE = { 5120: 1, 5121: 1, 5122: 2, 5123: 2, 5125: 4, 5126: 4 }, N = { SCALAR: 1, VEC2: 2, VEC3: 3, VEC4: 4, MAT2: 4, MAT3: 9, MAT4: 16 };
const files = [];
(function walk(d) { for (const f of fs.readdirSync(d).sort()) { const p = path.join(d, f); if (fs.statSync(p).isDirectory()) walk(p); else if (f.endsWith('.glb')) files.push(p); } })(process.argv[2]);
let fixed = 0, blocks = 0;
for (const f of files) {
  const b = fs.readFileSync(f);
  if (b.readUInt32LE(0) !== 0x46546c67) continue;
  const jlen = b.readUInt32LE(12);
  const j = JSON.parse(b.slice(20, 20 + jlen).toString('utf8'));
  let changed = 0;
  for (const a of j.accessors || []) {
    const s = a.sparse;
    if (!s) continue;
    for (const [part, size] of [['indices', s.count * SIZE[s.indices.componentType]], ['values', s.count * N[a.type] * SIZE[a.componentType]]]) {
      const r = s[part], bv = j.bufferViews[r.bufferView];
      if (bv.byteLength === size && !r.byteOffset) continue;
      j.bufferViews.push({ buffer: bv.buffer, byteOffset: (bv.byteOffset || 0) + (r.byteOffset || 0), byteLength: size });
      r.bufferView = j.bufferViews.length - 1;
      delete r.byteOffset;
      changed++;
    }
  }
  if (!changed) continue;
  let js = Buffer.from(JSON.stringify(j), 'utf8');
  if (js.length % 4) js = Buffer.concat([js, Buffer.alloc(4 - (js.length % 4), 0x20)]);
  const rest = b.slice(20 + jlen);   // the BIN chunk (header + data), unchanged
  const head = Buffer.alloc(20);
  head.writeUInt32LE(0x46546c67, 0); head.writeUInt32LE(2, 4); head.writeUInt32LE(20 + js.length + rest.length, 8);
  head.writeUInt32LE(js.length, 12); head.writeUInt32LE(0x4e4f534a, 16);
  fs.writeFileSync(f, Buffer.concat([head, js, rest]));
  fixed++; blocks += changed;
}
console.log(`[sync] glb: ${files.length} models, ${fixed} given exact sparse bufferViews (${blocks} blocks)`);
NODE

# Audio: Opus (.ogg) → MP3 V0, only what is missing or stale; drop MP3s whose source is gone
list=$(mktemp)
trap 'rm -f "$list"' EXIT
while IFS= read -r src; do
  rel="${src#"$DEST/_audio_src/"}"; out="$DEST/audio/${rel%.ogg}.mp3"
  if [ ! -f "$out" ] || [ "$src" -nt "$out" ]; then echo "$src|$out"; fi
done < <(find "$DEST/_audio_src" -name '*.ogg' | sort) > "$list"
n_new=$(wc -l < "$list" | tr -d ' ')
if [ "$n_new" -gt 0 ]; then
  # shellcheck disable=SC2016
  tr '\n' '\0' < "$list" | xargs -0 -P 8 -n 1 sh -c 'src="${1%%|*}"; out="${1#*|}"; mkdir -p "$(dirname "$out")"; ffmpeg -v error -y -i "$src" -map_metadata -1 -id3v2_version 0 -c:a libmp3lame -q:a 0 "$out"' _
fi
n_gone=0
while IFS= read -r out; do
  rel="${out#"$DEST/audio/"}"
  if [ ! -f "$DEST/_audio_src/${rel%.mp3}.ogg" ]; then rm -f "$out" "$out.import"; n_gone=$((n_gone + 1)); fi
done < <(find "$DEST/audio" -name '*.mp3')
find "$DEST/audio" \( -name '*.ogg' -o -name '*.ogg.import' \) -delete   # left by the first version of this script
echo "[sync] audio: $n_new transcoded to MP3, $n_gone removed"

# MP3 loop params for music and ambience (SFX keep the importer default: no loop)
node - "$DEST" <<'NODE'
const fs = require('fs'), path = require('path');
const dest = process.argv[2];
let loops = {};
try { loops = JSON.parse(fs.readFileSync('data/gen/audio.names.json', 'utf8')).MUSIC_LOOP || {}; }
catch { console.warn('[sync] data/gen/audio.names.json missing: run tools/convert-data.mjs first; music loops from 0 for now'); }
const want = (folder, file) => {
  if (folder === 'ambience') return 0;
  const id = file.replace(/\.mp3$/, '');
  return loops[id] ?? loops[id.replace(/_hot$/, '')] ?? 0;
};
let written = 0, patched = 0, n = 0;
for (const folder of ['music', 'ambience']) {
  const dir = path.join(dest, 'audio', folder);
  if (!fs.existsSync(dir)) continue;
  for (const f of fs.readdirSync(dir).filter((x) => x.endsWith('.mp3')).sort()) {
    n++;
    const off = want(folder, f), imp = path.join(dir, f + '.import');
    if (!fs.existsSync(imp)) {
      fs.writeFileSync(imp, `[remap]\n\nimporter="mp3"\ntype="AudioStreamMP3"\n\n[params]\n\nloop=true\nloop_offset=${off}\nbpm=0\nbeat_count=0\nbar_beats=4\n`);
      written++;
      continue;
    }
    const txt = fs.readFileSync(imp, 'utf8');
    const out = txt.replace(/^loop=.*$/m, 'loop=true').replace(/^loop_offset=.*$/m, `loop_offset=${off}`);
    if (out !== txt) { fs.writeFileSync(imp, out); patched++; }
  }
}
console.log(`[sync] mp3 loops: ${n} music/ambience files (${written} new .import, ${patched} updated)`);
NODE

count() { find "$DEST/$1" -type f -name "$2" 2>/dev/null | wc -l | tr -d ' '; }
echo "[sync] $DEST: $(count models '*.glb') glb, $(count audio '*.mp3') mp3, $(count fonts '*.ttf') ttf + $(count fonts '*.woff2') woff2," \
  "$(count textures '*.png') + $(count textures '*.webp') textures, $(du -sh "$DEST" | cut -f1)"

if [ "${1:-}" = "--import" ]; then
  mkdir -p .tmp/data
  echo "[sync] importing with $GODOT (the first run takes minutes) …"
  "$GODOT" --headless --path . --import > .tmp/data/import.log 2>&1 || true
  errs=$(sed 's/\x1b\[[0-9;]*m//g' .tmp/data/import.log | grep -cE '^(ERROR|SCRIPT ERROR)' || true)
  warns=$(sed 's/\x1b\[[0-9;]*m//g' .tmp/data/import.log | grep -cE '^WARNING' || true)
  echo "[sync] import done: $errs errors, $warns warnings (log: .tmp/data/import.log)"
fi
