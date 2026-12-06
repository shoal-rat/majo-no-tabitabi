# life

`systems/life/life.gd` (system `life`, after `world`). It ports the web's ambient world life (`src/world/life.js`,
`src/world/life/*`, `docs/api/life.md`). Life is purely visual: no colliders, no physics bodies, no save state, no
gameplay events and no player-visible text. The modules have their own pages:

| module | page | what |
|---|---|---|
| `small` | [life-small.md](life-small.md) | birds, insects, frogs, fish in groups round her (web `life/meshes.js`, `kinds.js`) |
| `herds` | [life-herds.md](life-herds.md) | deer, stags, foxes, rabbits, sheep at the web's countryside sites |
| `city` | [life-city.md](life-city.md) | City of Magic flyers on sky lanes, townsfolk on streets and plazas, the market and 6 trades, balcony residents; `folk` = hometown folk |
| `ambient` | [life-ambient.md](life-ambient.md) | City of Magic chimney smoke, lanterns, pigeons, cats, glints, book carts, warm windows, the mist skirt |

## The shell

- **Modules** are RefCounted scripts in `systems/life/<name>.gd` with `setup(life)` (may await), `update(dt)`,
  `clear()`, `stats()` and optionally `shots()`. A module is loaded only when its file is present. Updates run in
  the order small, herds, city, ambient, folk. `--nolife` skips all of them; `--nocity` skips the City of Magic.
- **Density** comes from the quality row `life` (data/quality.json): low 0.3 · med 0.65 · high 1 · ultra 1.3. These
  are the web's multipliers, with ultra added. Each module scales its caps by it.
- **Her this frame**: `player_info` = {x, y, z, yaw, fast, speed, broom, valid}. `fast` = on the broom, gliding,
  sprinting or faster than 6 m/s. The modules read it instead of the player system.
- **Threats** (web `life.scare` and the blast hooks): pooled dictionaries {x, y, z, r, k, t}, 0.5 s each, queried
  with `threat_at(x, y, z, pad)`. Fed by these events:

  | event | radius | strength |
  |---|---|---|
  | `element:applied` | 6 + 2.5·radius | 1 |
  | `element:reaction` | 14 | 1.2 |
  | `spell:cast` | 7 | 0.7 |
  | `physics:impact` (speed > 4) | 9 | 1 |
  | `spell:meteor` | 40 | 1.5 |
  | `enemy:killed` | 10 | 1 |
  | `prop:broken` | 8 | 1 |
  | `player:land` (faster than 8 m/s) | 10 at her | — |

- **API**: `enabled`, `root`, `tier`, `modules`, `set_enabled(on)`, `scare(pos, r, k)`, `add_threat`, `threat_at`,
  `spawn(id, x, z, force)` (small life, for tests), `clear()`, `stats()` ({ms, threats, tier, enabled,
  <module>: …}).

## Instanced skinning (`vat.gd`, `vat.gdshaderinc`, `vat_toon.gdshader`)

Port of web `life/skinned.js`. Many animated bodies cost one draw per body type.

- **Bake.** The body's skeleton is played through its clips on the CPU. Every bone's model-space matrix (bind pose
  folded in) goes into an RGBA32F texture: one row per frame, three texels per bone (the 3 × 4 matrix rows). Rigid
  parts (meshes parented to a bone) become one-bone skins. Each vertex keeps its four largest weights, renormalised.
  Material colour × vertex colour × the texture sampled at the vertex (linear) is baked into vertex colours, so a
  body is one ArrayMesh with one material.
- **Draw.** `Vat.Pool` is one MultiMesh with custom data. Per instance: 12 floats of transform rows plus
  INSTANCE_CUSTOM = (row A, row B, mix, packed tint). The tint packs r + 256 g + 65536 b in 1/128 steps; 0 means no
  tint. `put()` writes into a reused PackedFloat32Array, and `commit()` uploads it in one
  `RenderingServer.multimesh_set_buffer` call. Nothing is allocated per frame, and there is no culling (huge custom
  AABB).
- **Shade.** The vertex shader blends the two rows and skins with four weights. The light is the client toon
  `light()` (`look.gdshaderinc` cloud shadow, ambient, roll-off).
- **Probe** (`--life-shots=vat`): 6 deer (2096 tris, 46 bones, idle / walk / eat, 168 rows) and 6 innkeepers
  (40 788 tris, 175 bones, idle / walk / wave, 104 rows) in 2 draws.

## Data exported from the web build

The web fills part of its city and countryside layout at runtime, so `tools/life/*.mjs` run the web build headless
(`tools/play.mjs --script`) and save the result:

- `tools/life/export-city.mjs` → `data/life_city.json` (473 KB): the city plan (sky / top / walk / inside grids),
  1065 perches, 15 sky lanes, 15 streets, squares, 147 shop fronts, towers and spires, the gate, plus the city
  dressing (146 smoke flues, 72 lanterns, pigeon roosts, 59 cats, 45 glints, 5982 windows) and 70 mist puffs.
- `tools/life/export-herds.mjs` → `data/life_herds.json`: the herd sites (deer 230, fox 105, rabbit 131, sheep 12).

Re-run them when the web's city builder, countryside plan or terrain changes.

## Captures

`tools/godot.sh --path . --resolution 1x1 --position -30000,-30000 -- --offscreen --size=1600x900 --life-shots=a,b,…`
(`systems/life/shots.gd`) stages each scene, saves `G.sys("debug").capture("life_<scene>")` and prints the life and
weather stats. Scenes come from `shots()` in every module and in the weather system. Captures never write the save.
