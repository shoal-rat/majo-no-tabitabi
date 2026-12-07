# world

The island of the web edition (2.1.0), baked out of the running web build and streamed around the camera. The client
does not port the web's procedural world builders: `tools/bake/bake.mjs` runs the web game headless, reads the
finished scene and writes it to `assets/world/` (generated, gitignored, ~530 MB), and `systems/world/world.gd` loads
those files.

## Bake (`tools/bake/`)

```
node tools/bake/bake.mjs                       # everything (about 30 s once the web build is running)
node tools/bake/bake.mjs --only instances      # one part: terrain, static, instances, colliders, water, anchors, flooded
node tools/bake/bake.mjs --force               # ignore the per-chunk cache
```

- `bake.mjs` starts a small HTTP receiver on 127.0.0.1, bundles three + GLTFExporter from the web repo's own
  `node_modules` (same three version as the game), and runs the web repo's `tools/play.mjs` (throwaway profile,
  quality high) with `page.js` as the page script. The page reads `G` and POSTs every file back. Nothing in the web
  repo changes; its `.tmp/play/bake-world` output folder is removed at the end.
- Pass `--web <path>` when the web repo is not the sibling folder `../majo-no-tabitabi-public`. `git pull` it first.
- Cached per chunk: each chunk file has a content hash in its index (`chunks.json`, `instances.json`,
  `colliders.json`, `flooded/chunks.json`). An unchanged chunk is not exported again. `FORMAT` in `page.js` is part
  of every hash: bump it when the file layout changes. Material ids are stable between partial runs.
- Run `tools/test.sh` (or Godot `--import`) after a bake so Godot imports the new GLBs.

### Output (`assets/world/`)

| file | what |
| --- | --- |
| `world.json` | grid (256 m chunks, 20×20 over ±2560 m, key `i_j`), terrain metadata, bake version |
| `terrain/height_f32.bin` | ground height, 2561² corners on the 2 m grid (float32, row = z). Matches web `heightAt` within 2.4 cm at p95, 1.41 m worst (steep cliff edges) |
| `terrain/data_rgba16f.bin` | the web's terrain data texture, 2560² half float: height, footpath distance (cap 30), river distance (cap 120), wall shade |
| `terrain/noise_rgba8.bin`, `woodland_r8.bin` | the terrain shader's noise (256², tileable) and forest-floor mask (2560²) |
| `terrain/web_terrain_cache.gz`, `samples.json` | the web's own terrain cache; 300 web `heightAt` samples + every anchor, for the test |
| `chunks/<i_j>.glb` + `chunks.json` | static geometry per chunk, chunk-local; 59 chunks, 3.18 M triangles. Mesh materials are placeholders named `wm<id>` |
| `materials.json` | 191 web materials (type, colour, emissive, opacity, alpha test, side, vertex colours, toon gradient, maps, `userData.look` rim / wrap / shadow tint, shader uniforms) and 7 textures (`textures/t<id>.png`) |
| `instances/<i_j>.bin` + `instances.json` | 321,140 flora + 840 instanced props in 167 chunks, already in Godot's MultiMesh buffer layout (below) |
| `protos/<id>.glb` + `protos.json` | 81 instance prototypes (55 flora species, their close-up detail parts, instanced props) with each part's colour rule, side, texture and `card` flag |
| `parts/*.glb` + `parts.json` | 28 separately placed parts: 17 room shells (house walls and roofs the web hides from inside and beyond 480 m) and 11 animated groups (mill sails …) with their world transform |
| `colliders/<i_j>.json` + `colliders.json` | 74,028 web colliders (boxes, cylinders, walkable platforms), formats in the index |
| `water.json` | sea level 0 (every point whose ground is below 0 is water: sea, lake, rivers, moat, spring), rivers, moat, lake, the two rock pools with their levels, the trial lake survey |
| `anchors.json` | 52 named anchors (JOURNEY_ANCHORS + world anchors, y = topmost surface), POI, roads, rivers, place bounds, bounce pads, sun direction, mountain |
| `placements.json` | 124 objects left for later systems, with their placement (list below) |
| `flooded/` | episode-two state (flag `majo_trial_lake`): height patch (32,349 samples), 8 chunks, 26,077 instances and 8,550 colliders that replace the dry ones |

Instance buffer, 20 floats per instance: the 3×4 transform by rows (Godot MultiMesh layout), colour, custom data.
Flora: colour = tint `c0` (linear) + glow hue, custom = land multiplier `c1` + glow strength (−1 = charred).
Instanced props: colour = instance colour, custom = 0.

Foliage cards: the web draws tree crowns and bushes as camera-facing cards (`aCard` = corner, size, spin; the vertex
shader turns them). The bake moves each corner by its card offset in the object XY plane and keeps the offset in UV2,
so `flora_card.gdshader` can turn the card to the camera again (40 card parts).

## Runtime (`systems/world/world.gd`)

- **Terrain**: 400 tiles of 256 m, built on worker threads from the height grid with 5 LODs (vertex every 2^k grid
  steps) and a skirt against cracks; LOD rings 384 / 768 / 1536 / 3072 m (high). Heightfield collision for tiles
  within 192 m. Placeholder shader `terrain_basic.gdshader`: the web's day palette driven by the data texture.
- **Static chunks**: threaded loads of the imported GLBs within 1500 m of the chunk box (1.15× hysteresis to drop),
  three per frame. Materials come from `material(id)`.
- **Instances**: one MultiMesh per chunk, prototype and part, out to the tree range; each block hides itself by its
  visibility range (trees 900 m, rocks 500 m, plants 300 m, props 600 m on high). Prototypes load once at setup.
- **Parts** within 900 m; **colliders** within 192 m, parsed on a worker thread, one static body per chunk.
- **Flooded lake**: `set_flooded(true)` swaps the height patch, chunks, instances, colliders and parts inside the
  lake's chunk range. `-- --flooded` starts that way.
- Radii by quality tier are in `TIERS`; a `world` dictionary in a `data/quality.json` tier overrides keys.
- Water: without a `water` system, one placeholder plane at y = 0 follows the camera. With it, systems/water draws
  the sea and the rock pools from `water.json`, and the pools' disc meshes in the static chunks are hidden. Light: a
  basic sun and sky only when no `sky` system exists.
- With a `look` system (class `Look`, r1-look), found at run time: the terrain uses
  `Look.terrain_material(data texture, Vector4(-2560, -2560, 5120, 5120))`, painted where the grass stays off by
  `Look.terrain_ground(material, the web clearings, terrain noise)` (settlements and farm, once at load), and
  `Look.grass(...)` rings that follow the camera (`Look.grass_follow`). Checked in a throwaway merge of r1-bake + r1-look (systems order sky, look, water,
  world, debug): world test 24/24, sky, toon buildings, toon terrain, grass and sea all show.

API (`G.sys("world")`): `height_at(x, z)`, `ground_normal(x, z)`, `anchor(name)` (Vector3.INF if unknown),
`anchor_names()`, `water_level_at(x, z)` (sea level, a rock pool's level, or −INF), `grass_clear_zones()` (room
floors from the room shells, the water bodies and the web's settlements, city box, crown ring, flower sea and farm
ring, where the look's grass stays off or short: look.md "Grass"), `set_flooded(on)`,
`settle(pos)` (load everything a position needs, now), `chunk_key(x, z)`, `is_loaded(kind, key)`, `stats()`,
`material(id)`, `material_factory`.

Look hook: set `material_factory = func(row: Dictionary) -> Material` (systems/look does it in its setup() with
`Look.world_material`). Setting it after chunks loaded re-resolves the materials of everything loaded. `row` is a `materials.json` row; for instance parts it also has `"instanced": true`, `"card": bool` and
the part's texture id in `"map"`. Return null to keep the placeholder. Nothing needs re-baking for new materials.

Debug camera: `-- --fly` (WASD, Q/E, right mouse to look, Shift ×6), `-- --cam=px,py,pz,tx,ty,tz [--fov=60]`.
Captures: `tools/shot.sh <name> 120 --cam=… --fov=60`. Bench:
`tools/godot.sh --path . --resolution 1x1 --position -30000,-30000 -- --offscreen --size=1920x1080 --world-bench=60` flies from the home anchor
to the city gate at 90 m/s, prints frame times, the main-thread streaming cost and the worst step, and quits. Run
Godot only through `tools/godot.sh` (headless, or off-screen as above: nothing appears on the desktop). On exit the world finishes its threaded loads and worker tasks first, so a quit
in the middle of streaming exits cleanly.

## Numbers (2026-12-05, Apple Silicon, 1920×1080, high, other Godot runs on the machine at the same time)

Bench home → city gate (4.4 km in 49 s): streaming work on the main thread p50 0.38 ms, p95 7.3 ms, p99 27 ms, worst
65 ms (a terrain tile upload). Frame time p50 35 ms, p95 69 ms: rendering bound, about 8.9 M primitives and 980 draw
calls per frame with the placeholder sun's shadows, mostly flora drawn at full detail out to 900 m. Before moving
parsing to a worker thread and adding collider shapes before the body joins the space, one city collider chunk took
1.2 s. The same bench rerun with the machine fully loaded (load average 224) measured 2–3× slower everywhere
(streaming p95 28 ms, frame p50 55 ms), so compare numbers only from a quiet machine. The first off-screen run
after main d2f6fe0 (forced draws while the parked window is occluded) started at load average 6 and ended at 65 as
other sessions started work: frame p50 90 ms, streaming p95 57 ms, 7.7 M primitives and 650 draw calls. A clean
off-screen number still needs an idle machine; the windowed run above is the best measurement so far.

## Still missing

- The look: toon materials, sky, clouds, fog, city mist, water, post. The world uses StandardMaterial placeholders
  (flora colours are only multiplied: the web's tint / mul rules, land multiplier and glow are in the data but not
  applied), and the terrain shader leaves out grass blades, flower drifts, settlement paving, plazas, farm plots,
  dusk / night lands and the street-canyon wall shade. Grass blades (`flora:grass`) and terrain clutter are not baked.
- Far flora: the web switches trees to blobs / impostors beyond the species' `dist` (150 m for broadleaf). Here they
  stay full meshes to the visibility range, which is most of the frame cost.
- Paddies (`paddy:young/ripe`, GPU crops), the near-camera city window bays (`cityBays`), wind on flora, the animated
  parts' motion (they are placed, not animated).
- Material row 97 is a non-material object (no type / side / opacity): defaults apply.

## Left for systems (`placements.json`, not in the static chunks)

Chests (14), ring gates (31), page trials (19 meshes over 6 sites), wilds puzzles (briar, rubble, runes: 7), stray
stars, errands (5), pickups (star, heart, orb), story scenes (5), the Antiquarian Guild camps (23 camps from
`G.combat.encounters`, web #64: encounters, so not baked; listed as `foe_camp` / `foe_elite`), stone lanterns, great
lanterns and crystal pedestals, NPCs, creatures and city life (`life`, city ambient, wind couriers), the player, fx,
destruction ponds, warm-up sculpts, lights and cameras.

## Tests

`tools/test.sh --only=world` (24 checks): heights vs 300 web samples (p95 < 0.1 m, max < 1.5 m) and every anchor,
anchors resolve, chunks stream in and drop out (home ↔ city gate), terrain LODs near and far, rays hit the ground and
a city roof, the flooded lake swaps heights and chunks and back, rock pool level.
