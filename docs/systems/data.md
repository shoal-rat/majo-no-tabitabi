# data: converted web tables, text and assets

The client reads the web edition's content as data. Nothing in `data/gen/` or `assets/web/` is edited by hand: both are
regenerated from the web repo (sibling folder `../majo-no-tabitabi-public`, or `$MAJO_WEB`) and are gitignored.

```
node tools/convert-data.mjs          # tables + text → data/gen/ (≈1 s, prints a summary)
tools/sync-web-assets.sh --import    # assets → assets/web/, then Godot --headless --import
tools/test.sh --only=data            # tests/test_data.gd
```

## How the converter works

- It imports the web ES modules **by path under Node**, so a table is the value the game computes at load time, not
  a regex guess. `three` resolves from the web repo's own `node_modules`.
- Browser globals are stubbed: `document`, `localStorage`, `AudioContext` … are one proxy that answers every read,
  call and `new` with itself (numbers read from it are 0). `window`/`self` are `globalThis`. `Math.random` is a seeded
  mulberry32, so modules that roll at load time give the same bytes on every run. All 300 web modules import this way;
  none needed a hand-extracted literal.
- A **load hook** (`module.registerHooks`) appends `export const __convertLocals__ = { get NAME() … }` to every module
  under `src/`, so the non-exported top-level constants (`MODES` in `fran-spar.js`, `BEATS` in `onboarding.js`, `C` in
  `combat.js` …) are reachable. A small tokenizer finds the `const|let|var` declarators at bracket depth 0.
- Which modules: every module in `data story combat spells elements gameplay craft player audio core ui physics props
  world world/life actors`, plus a few single files from `fx/`, `render/`, `world/flora/`, `world/builders/`,
  `world/landforms/`, `world/water/` that hold tables (see `EXTRA` / `SKIP` in the script). A module that yields no
  data is listed as `empty` in `index.json`.
- What is kept: every exported value that is data; non-exported `UPPER_CASE` constants; other non-exported `const`s
  only when they hold plain non-empty data (`let`s are module state: counters, caches, timers).
- What is dropped: functions at the top level (listed per table under `functions`), system objects (`*System`, and any
  top-level object whose values are mostly functions), module state (non-exported lowercase / one-letter objects that
  carry methods, scratch records of only zeros), three.js objects (meshes, geometries, textures), shader and style
  strings (multi-line GLSL / CSS), typed arrays over 4096 entries. Each drop is listed under `dropped` in `index.json`.

## Output

| file | what |
|---|---|
| `data/gen/<table>.json` | one per web module: `src/data/x.js` → `x`, `src/a/b/x.js` → `a.b.x` (`G.data("combat.types")`) |
| `data/gen/quests.json` | `makeQuests(S)` of `src/story/questdefs.js` with a stand-in `S`: both episodes' steps |
| `data/gen/web.systems.json` | the web `systems.manifest.json` (init / update order) |
| `data/gen/index.json` | the summary: per table its source, top-level keys with counts, exported / local / function names, drops; locale key counts per namespace |
| `data/gen/locales/zh_CN.json` | `src/locales/zh-CN/*` flattened like the web `i18n.flatten()`: `"ns.key.sub": value`, sorted |

Value encoding (JSON has no Infinity, Map, three.js types):

| web value | JSON |
|---|---|
| `Vector2/3/4`, `Quaternion`, `Euler` | `[x, y(, z(, w))]` |
| `Color` | `"#rrggbb"` |
| a material inside a palette table (roof tints, awnings) | `{"$material": type, "color", "emissive", "opacity", …}` |
| `±Infinity` / `NaN` / `-0` | `±1e308` / `null` / `0` (compare as usual: `1e308` behaves as infinity for game numbers) |
| `Map` / `Set` | object / array |
| `RegExp` | `{"$re": source, "flags"}` |
| a function inside a table (quest `check`, step `target`, onboarding `ctx`/`check`) | `{"$fn": "<its JS source>"}`; bodies over 900 chars (mesh builders) keep only `[function name: n chars, see the web source]` — quests keep the full source |
| an object met again inside itself | `{"$ref": "<path>"}` |

The `$fn` sources are reference for porting, never run: the story, onboarding and activities rounds re-implement the
logic in GDScript and read the numbers next to it.

## Tables that needed special handling

- `quests` — not a table but `makeQuests(S)`: called with a stand-in `S` whose methods return null; steps keep `id`,
  `npc`, `anchor`, `action`, `prompt`, `grant` as data and `check` / `progress` / `target` / `done` / `onComplete` as
  JS source.
- `core.save` — `defaultState()` and `defaultSettings()` are called and stored under their names (the save schema).
  Same for `gameplay.common` `DEFAULT_GP()` and `world.landforms.pools` `POOL_LANDMARKS()`.
- `episodes` — the registry is a closure; its non-exported `EPISODES` and `COUNTRIES` come through the load hook.
- Story cast placement per step (`homes()` in `src/story/episode-cast.js`) is a closure over the quest state, not a
  table: only `CAST_ASSETS` / `CAST_PLACES` (`journey-cast`) convert. The story round ports `homes()` from the source.
- `story.fran-spar` (`MODES`, `CYCLE`, `ANSWERS`), `story.spar-lessons` (`BEATS`), `gameplay.onboarding` (`BEATS`),
  `player.move-hints` (`BEATS`), `combat.trials` (`ROUNDS`), `combat.rogues` (`MAGE_CFG` …) are non-exported and come
  through the load hook. Function-local tables inside factories (`PAT` in `createFranSpar`) do not convert.
- `world.sky` `LM.acc` (a 65536-entry typed array) and the shader strings of `render.post`, `combat.wards`,
  `elements.flames`/`weather`, `gameplay.mechanics`, `actors.celmat`/`creature` are dropped (the look round owns them).
- `core/game.js`, `core/i18n.js`, `ui/style.js`, `core/bakecache.js`, `core/boottime.js` and the face/hair shading
  modules are skipped: runtime state, CSS, or shaders only.
- Engine leftovers still convert (they are web data) but are not live in the journey: `placements` (moon tears, ema,
  chests `ch_*`, fox kits, kite, fireflies, lotus, rests, races, vents, barrier, crystal puzzle), `world` `ANCHORS`/`POI`
  (old-map coordinates), `combat.duel` `RIVALS`, `camps` `ARENAS`/`DUEL_RINGS`. `docs/PARITY.md` marks them n/a.

## Text in the client

- `G.t(key, args)` reads `data/gen/locales/zh_CN.json` with `data/locales_client.json` merged over it (client keys win;
  new player-visible keys go in the client file, namespaced `client.*` unless they replace a web key).
- Placeholders are unchanged (`{place}`, `{guard}` …); `G.t` fills `{name}` from `args`. Key placeholders such as
  `{cast}` are filled by the input system with the bound key's label (as web `fill()`), not by `G.t`.
- `G.raw(key)` returns arrays (dialogue scripts are arrays of `{who, text, act}`), and for a group key (`ui.credits`)
  rebuilds the Dictionary from the flat keys, like the web `raw()`. Empty groups stay `{}` (`core.meta.lettering`).
- No locale value is a function in web 2.0.1 (the converter would keep one as `{"$fn"}` and report it).

## Assets

`tools/sync-web-assets.sh` mirrors `models/ fonts/ textures/ lettering/ licenses/ manifest.json` of the web `assets/`
into `assets/web/` (≈480 MB with the import cache; the web terrain bake cache is not copied). `rsync --delete` keeps
what Godot made there: `*.import` files and the textures extracted from the GLBs (`models/**.png|jpg`). Two things are
changed on the way, both because Godot 4.7 cannot read the web files as they ship:

- **Audio is Opus.** The web `.ogg` files hold Opus, which Godot's Ogg importer rejects ("Ogg Vorbis decoding
  failed"). They are mirrored into `assets/web/_audio_src/` (hidden by a `.gdignore`) and transcoded with ffmpeg +
  LAME V0 to `assets/web/audio/<folder>/<id>.mp3`, only when missing or older than the source. Godot trims the LAME
  delay and padding, so loops stay gapless (checked: the imported length equals the Opus sample count). Needs ffmpeg
  built with libmp3lame (Homebrew's is).
- **Sparse morph targets.** The VRoid-converted characters (43 GLBs, 4902 blocks) store morph-target deltas as sparse
  accessors whose indices / values sit at an offset inside a shared bufferView. That is valid glTF, but Godot's importer
  demands an exact-size bufferView ("Sparse indices buffer view size did not exactly match") and drops the morph.
  The script adds one exact-size bufferView per block. Only the JSON chunk changes: the binary chunk is
  byte-identical, and gltf-validator reports the same issues as for the original, plus two unused bufferViews.
  After import, Godot's blend shapes match the source: `char_villager_a` has 104 morph targets, of which 57 carry
  position deltas in the GLB and 57 move vertices in Godot (VRoid writes empty targets for primitives an expression
  doesn't touch).

Import settings (`project.godot` `[importer_defaults]`, plus per-file params the script writes):

| kind | setting |
|---|---|
| GLB (`scene`) | materials as shipped (the look round replaces shaders at load), embedded images extracted (VRAM-compressed), LODs off, `nodes/use_node_type_suffixes` off (no physics or other nodes from `-col` style names), animations imported |
| MP3 (`mp3`) | default no loop (SFX). Music loops from its web `MUSIC_LOOP` start (a `_hot` intensity layer shares its track's start, as the web deck does); ambience loops from 0. The script writes these into each file's `.import` and only patches the loop lines later, so uids stay |
| fonts (`font_data_dynamic`) | MSDF off |

`tools/sync-web-assets.sh --import` then runs `Godot --headless --path . --import` and counts errors and warnings in
`.tmp/data/import.log`. At web 2.0.1 with Godot 4.7.2: **0 errors, 0 warnings**.

## Numbers carried over

Everything in `data/gen/` is the web's own numbers. Counts at web 2.0.1: 161 tables (+ quests, web.systems),
1716 text keys in 20 namespaces; 570 GLB (43 with rewritten sparse bufferViews), 195 audio files (Opus →
MP3: 17 music, 10 ambience, 168 SFX).

## Still missing

- Function-local tables inside web factories (e.g. `PAT` in `createFranSpar`, `homes()` in `createCast`) are logic,
  ported by their rounds from the source.
- Only zh-CN exists in the web edition; other languages would be another `src/locales/<code>` → `data/gen/locales/`.
