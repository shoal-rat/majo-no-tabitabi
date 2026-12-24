# Client architecture

The client is a Godot 4.7 port of the web edition (`../majo-no-tabitabi-public` (sibling folder), three.js). The
goal of edition 0.x is full content parity with web main (2.1.0: both episodes, every system and side activity), then
client-only upgrades (GI, volumetrics, view distance, density). The web repo stays the content source until parity.

## Stack

- Godot 4.7, GDScript (statically typed where it helps), Forward+ renderer, Jolt physics, 60 physics ticks.
- No plugins that are not in the repo. No C#. GDExtension only if a hot path proves it needs one (ask first).
- Targets include Windows x86_64, universal macOS, the web export and an [Android ARM64 preview](systems/android.md).
  Web and Android use the Compatibility renderer with their own platform budgets.

## Runtime shape

- **One global, `G`** (`core/game.gd`, autoload), like the web `G`.
  - `G.sys("name")` returns a system, or null when it is absent; callers must cope with null.
  - `G.on/emit/off` is the event bus. Events keep the web edition's names: `boot:progress`, `player:hurt`,
    `quest:advance` ….
  - `G.data("name")` reads JSON: `data/<name>.json` holds client data written by hand, `data/gen/<name>.json` is
    converted from the web edition.
  - `G.t("key", {args})` / `G.raw("key")` read text; keys are the web locale keys (`ui.title.start` …).
  - `G.mode` is boot | title | play | talk | menu | cutscene | ending. "menu" pauses the tree: the interface layer,
    ui, input, audio, save and debug run on (`PROCESS_MODE_ALWAYS`), everything else stands still.
  - `G.frame` fires once per frame the game runs. A loop that counts time or moves something awaits it, not
    `SceneTree.process_frame`, which goes on in a pause; a timer is `create_timer(sec, false)` for the same reason.
  - `G.quality` is the tier row from `data/quality.json`.
  - `G.params` holds command-line user args after `--` (tests, captures).
- **Systems.** `systems.json` lists `{name, script}` in init and update order, like the web `systems.manifest.json`.
  - A system is a `Node` script in `systems/<name>/`, with an optional `setup()` that may `await`.
  - World content goes under `G.world_root` and UI under `G.ui_root`.
  - Nothing reaches into another system's nodes; ask the system.
- **Main scene.** `scenes/boot.tscn` (World Node3D + UI CanvasLayer) → `G.start()`.

## Content pipeline (parity phase)

- **Data**: `tools/convert-data.mjs` runs in the web repo's Node context. It imports `src/data/*`, `src/story/*`,
  quest/foe/spell definitions and `src/locales/zh-CN/*`, and writes `data/gen/*.json` plus
  `data/gen/locales/zh_CN.json`, flat `key → value` with arrays kept. It is re-runnable and deterministic.
- **Assets**: `tools/sync-web-assets.sh` copies the web `assets/` (models, audio, fonts, textures) into `assets/web/`
  (gitignored, about 400 MB), where Godot imports them. Client-only assets live in `assets/client/` (committed).
- **World**: the web world is procedural (about 34k lines of builders). Don't port the generators. **Bake** them:
  `tools/bake/` runs the web build headless (its `tools/play.mjs`) and exports per-chunk static geometry
  (GLTFExporter), the terrain height/splat fields, instance lists for repeated props and flora (MultiMesh
  transforms), colliders, water bodies and every named anchor into `assets/world/` (gitignored, regenerable).
  `systems/world` streams the chunks. Interactive things (destructible props, craft trees, puzzles, page trials,
  NPCs) are not baked into static meshes; they come from data plus their system.
- **Look**: the web cel look (`toonify`: cel bands, rim, outlines, the manifest's `mats`) is re-implemented as
  Godot shaders in `render/` and assigned at import or load. The soft default look is fixed (web `F look`).

## Tests and captures

- `tools/test.sh [--only=name,name…]`: headless, at a fixed 60 frames a second of game time; every `tests/test_*.gd` with
  `run(t)`. `await t.boot()` gives a running game as it is after a boot. `tools/test_shards.sh [n]` runs the whole suite
  in n processes at once (3 need about 6 GB). Details: `docs/systems/ci.md` "The test runner".
- `tools/audit/play/<sweep>.gd`: players that try to break the running game by its real inputs and say what they found
  (`tools/godot.sh --headless --fixed-fps 60 --path . -s res://tools/audit/play/<sweep>.gd -- --nosave`): `pages` (every
  page in every state of `states.gd`), `moments` (she falls or is spoken to in each of them), `mash` (keys, pad or touch
  at random), `texts` (every text in every shape of window), `saves`, `settings`, `money`, `fights`, `long` (what climbs
  in an hour); `frames` photographs the pages and the HUD at one window size. Options: their headers.
- `tools/shot.sh <name> [frames] [-- args]`: a real GPU render, off-screen window, saves `.tmp/shots/<name>.png`.
  Systems read `G.params` to set up the shot (position, camera, time of day).
- `tools/trailer/take.sh <shot>`: one trailer take from a shot file (`tools/trailer/shots/*.gd`, API in
  `tools/trailer/shot.gd`), off-screen at 1920x1080 and a fixed 1/60 s step per frame (`--fixed-fps 60`), encoded to
  H.264 in `../majo-trailer-2/takes/<shot>/`.
- `docs/PARITY.md` lists every web feature with its client status. It is the definition of done for 0.x.

## Rules that carry over from the web edition

- The game is unofficial and non-profit. Never put official anime art, stills or music in the repo, and never name
  the anime's OP/ED songs.
- Faces, hair and clothes may be redrawn (docs/systems/atelier.md). Who a person is stays: her silver hair and blue eyes,
  Fran's black-blue hair over one eye, Saya's short black hair. The two swim outfits stay as they are.
- Swimsuits unlock only after the finished flag; designs stay modest.
- The City of Magic is a vertical city.
- Never shorten play time or speed up travel without the maintainer's OK.
- Player text lives in the locale JSON (keys); dev text is English.
