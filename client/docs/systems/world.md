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
| `chunks/<i_j>.glb` + `chunks.json` | static geometry per chunk, chunk-local; 62 chunks, 3.66 M triangles. Mesh materials are placeholders named `wm<id>` |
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
so `flora_card.gdshader` can turn the card to the camera again (40 card parts). Every proto part with leaf clumps (web
procgen.js `aLeaf`: the clump's centre in model space and its phase) keeps them as TEXCOORD_2 (x, y) and TEXCOORD_3
(z, phase), with the vertex colour's green as TEXCOORD_4 (Godot imports them as CUSTOM0 and CUSTOM1.x; since round 15,
docs/systems/look.md "Baked flora").

## Runtime (`systems/world/world.gd`)

A normal interactive boot shows the title before building the terrain. Coarse steps
follow the real map, district, prop and canopy setup. The first region uses the
standard worker and upload queues, with up to 32 pump calls per slice, stopping
after an 18 ms budget or when waiting on workers. A single upload can overrun
that budget. The progress bar counts remaining jobs in this phase. A final
synchronous `settle` still finishes physics, landmark geometry and prototype
work before play. Fixed-camera captures, save shortcuts and headless tests
keep the direct synchronous path. Closing the title joins the landmark worker
before its terrain data goes away, without attaching any late meshes. Systems
that have not reached setup yet do not run or own unparented feedback nodes.
City and hometown bystanders build their pose samplers only in the sampling
step. This keeps callbacks out of suspended work at the final handoff.

To check interrupted boot, run once for each `N` in `4 8 18 26 46 52 80 91`
(on a host with a renderer). Each run must print `Exiting during load`, exit 0,
and produce no errors, leaked instances or resources left in use.

```sh
tools/godot.sh --verbose --path . --rendering-method gl_compatibility \
  --resolution 1x1 --position -30000,-30000 --disable-vsync --disable-render-loop \
  -s res://tools/ci/boot_exit.gd -- --offscreen --nosave --title --size=960x540 \
  --android-preview --quality=low --stop-at="$N"
```

- **Terrain**: 400 tiles of 256 m, built on worker threads from the height grid with 5 LODs (vertex every 2^k grid
  steps) and a skirt against cracks; LOD rings 384 / 768 / 1536 / 3072 m (high). Heightfield collision for tiles
  within 192 m. Placeholder shader `terrain_basic.gdshader`: the web's day palette driven by the data texture.
- **Hewn rock against the great walls** (`crags.gd`) and the sea stacks (`skerries.gd`) are cut while the world loads, one
  worker thread a wall, before the woods and the grass ask which ground is free (`landforms.gd` `hew()`, `hewn()`;
  [map-design.md](map-design.md) §7).
- **Looking round** (`_scan`): every 8 m, and after 90 frames at the latest, the lists of tiles, houses, plants and
  bodies are gone through, one of the four a frame (`_scan_next`). `settle()` does all four at once.
- **Static chunks**: threaded loads of the imported GLBs within 1500 m of the chunk box (1.15× hysteresis to drop),
  three per frame. A chunk goes up bare; its crop parcels, window joinery, landmark relief and country sites follow one
  step a frame (`_outfit`). Workers lay the parcels on the ground (`map_patch.drape_arrays`) and fill the kits
  (`place_detail.fill`, `countryside.fill`); the main thread only makes the meshes. Something new for house chunks is a
  step in `_outfit`, with whatever it computes in `_fill_kits`. Materials come from `material(id)`. Dense opaque architecture gets independently culled
  draws at bake time (`tools/bake/blocks.mjs`). Keep each pair of triangles together for the shop, wall and door
  readers. Keep the GLB hierarchy and material names, adding `_0`, `_1`, etc. only to the sibling mesh node names.
  Split across the longer horizontal axis while over 29,600 triangles and 55 m, skipping thin tails. Within each
  batch weld corners only after comparing every bit of every attribute, including colour and shading seams.
  The source hash still identifies content to the window trim. The separate layout revision invalidates old caches.
  The dry and flooded builds together keep 3,215,291 triangles in the ten touched tiles, with 5,915,536 vertices
  instead of 9,596,087. Collision meshes are generated from the same triangles in the new order. To verify changes
  use `node --test tools/bake/blocks.test.mjs` and `test_world.gd` after re-baking and importing.
- **Instances**: one MultiMesh per chunk, prototype and part, out to the tree range; each block hides itself by its
  visibility range (trees 900 m, rocks 500 m, plants 300 m, props 600 m on high). Prototypes load once at setup.
  Workers read them (`systems/world/plots.gd`: `ask`, `take`, `read`): cut the file into blocks, set every plant and
  stone down on the ground (`fix_block`), sort the trees into the grove's 64 m beds and into 32 m squares. The main
  thread hangs the finished blocks up for `HANG_US` = 1.5 ms a frame. Two chunks are in flight at a time (four while
  booting). Two rules keep this safe: a worker reads the world's data and writes only its own `Plot`, and nothing a
  worker reads may be built on first use (make it in `plots.setup`). The trees by squares (`stand(key, wet)`) serve
  felling, birds and the wind in the crowns; those of a chunk that is not up are read when asked for, and the last
  twelve are kept.
- **Parts** within 900 m; **colliders** within 192 m, parsed on a worker thread: one primitive compound per chunk, and in
  the towns the true surfaces beside it. The bodies go up over several frames (`_raise`, `RAISE_US` = 1.5 ms each):
  the shapes first, then the town's mesh in pieces of about 1,500 triangles (`shell_pieces`; parts that hang together
  stay in one piece, so no seam catches her feet). The city's largest chunk has 60,000 triangles: 77 ms in one frame
  before. Its ground counts as ready (`ground_ready`) when all of it stands.
- Physics follows her as well as the camera: terrain heightfields and collider chunks stream within 192 m of the
  camera, of the player's feet, and of the last `settle(pos)` for `PIN_MS` = 5 s (the camera stays where it was
  until the teleport after the settle). The chunks within 8 m of the last firm ground she stood on (`player.safe`) stay
  in however far she flies: the way back leads there.
  Heightfields and collider chunks build nearest first; a chunk parsed before a lake change is read again at once.
  `ground_ready(x, z, terrain_only = false)` says both (or the heightfield alone) are in there; the player's loading
  guard waits on it (player.md "World contract").
- **Flooded lake**: `set_flooded(true)` swaps the height patch, chunks, instances, colliders and parts inside the
  lake's chunk range. `-- --flooded` starts that way.
- **Hearth fire** (`systems/world/hearths.gd`, web journey-rooms.js): one shared warm OmniLight3D (`ffb373`,
  17.5 + 1.1 sin(3.77 t) cd / π, range 12 m, decay 1.55, no shadow) that sits in the hearth of the room she stands in
  (her home, Fran's house, the two inns) and is hidden elsewhere. Default layer 1: the view and the water mirror both
  see it, as the web's mirror renders every light (no room holds water). Still off (r11 sweep): the dark grate and
  back of Fran's hearth read 106,37,5 against the web's 183,116,75. Not the light: the toon shader's point-light roll
  (`render/toon.gdshader`, also flora, flora_card, terrain, flower) caps the irradiance, where the web's CLAMP_DIRECT
  caps the reflected light (irradiance × albedo), so a dark surface 0.7 m from the fire is dimmed ~7×. Rolling
  `e * ALBEDO` instead of `e` (A/B on toon): hearth centre d 52.6 → 5.3, cottage_in 25.7 → 11.8.
- **Lamp pools by night** (`systems/world/lamps.gd`, web light r3): the lanterns light the ground and walls round
  them with no light objects. The lantern materials are the web's glow rows of `materials.json` (basic, not tone
  mapped, warm and bright: `is_lamp_row`); each such surface of a loaded chunk or part is clustered once (0.5 m cells,
  26-connected; more than 64 cells, longer than 1.7 m or thinner than .14 m is a pane, not a lantern), 3 ms per frame
  at most, rescanned every 1.5 s, only by night. Every live lamp within the 128 × 128 m camera-centred map (1 m
  texels, snapped to 8 m) is splatted as a cubic pool (reach 2.4 + 3 × size, ≤ 6 m; colour pushed toward amber, 5 at
  full strength) into `mv_lamp_map` (r flame, g witch light, b and a the first and second moment of its height, so that a
  post pools on the paving under strings of lanterns), re-baked only when the map moves or the set changes. Hand-built
  lanterns bring their size: a post's lamp makes a pool, one of a string a glimmer. `mv_lamp_box` = origin, the height the
  lamps are counted from, night fade smoothstep(.45, .85, max(night, eclipse × .8)).
  `render/lamps.gdshaderinc` reads it (look.md "How it fits together").
- **Lit globes** (`render/glow_glass.gdshader`): the glow rows without a map (lamp globes, orbs, small flames) are
  drawn as glass with a light in it: pale in the middle, the row's own colour deeper toward the rim, over the whole ball
  as bright as the flat colour.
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
ring, where the look's grass stays off or short: look.md "Grass"), `set_grass_zone(id, zone | null)` (one more of
those for a thing that comes and goes: a stall, an oven somebody uses), `bare_at(x, z)` (ground such a zone of kind `paved`
keeps bare, out to its `stop` if it has one: a meadow fire stops there), `set_flooded(on)`,
`settle(pos)` (load everything a position needs, now; its colliders stay 5 s), `ground_ready(x, z)` (the terrain
heightfield and the chunk's colliders there are in), `chunk_key(x, z)`, `is_loaded(kind, key)`, `stats()`,
`material(id)`, `material_factory`. `reach(pos)` settles a place only if it is not loaded yet;
`fit(pos, radius = 0.4, height = 1.6)` says whether there is room for a body with its feet at `pos` (an upright capsule
touches no solid; ask only where `ground_ready`).

Putting something up in the country: `fit` sees what is solid; `loose(x, z, r)` returns the footprints of what has no body
(field walls, fences, hedges, bales, crops, bushes, logs) round a place, `off(things, x, z)` the distance to the nearest.
They are read from the chunk files: once per place, not per frame.

**Low walls** (`systems/world/low_walls.gd`): the field walls and rail fences of the bake (3,148 pieces in 34 chunks, at most
320 in one) have a box each in a body of their own per collider chunk, on physics layer 8 and nowhere else. Only her own
feet ask for that layer ([player](player.md)): foes, herds, the broom, thrown things, the camera and every ray of the world
go on as if nothing stood there, so nobody is caught behind a fence. Hedges, bales and crops stay without a body.

Look hook: set `material_factory = func(row: Dictionary) -> Material` (systems/look does it in its setup() with
`Look.world_material`). Setting it after chunks loaded re-resolves the materials of everything loaded. `row` is a `materials.json` row; for instance parts it also has `"instanced": true`, `"card": bool` and
the part's texture id in `"map"`. Return null to keep the placeholder. Nothing needs re-baking for new materials.

Source hooks (by protos.json `source`, for loaded blocks at once and for chunks that load later):
`set_source_look(source, mesh, material, shadow)` gives every instance of a source another mesh and its own material
(the look draws the flower sea's heads as clumps of painted flowers and its stems as thin leafy strips this way,
without shadows; a null mesh gives the bake's back); `set_source_material(source, m)` overrides the material on top
(chapter three's moving heads; null: their own again); `set_fade(source, k, how)` rewrites their instance colours and transforms from the bake (the grey return).

The bake partitions only the flower sea into 24 m beds inside the normal 256 m stream chunks.
Each head and stem has its original transform and tint. The source name and byte interval still
drive the story, including when several beds have the same prototype id. Use `_block_id` for that
id, never a scene-tree name. Regenerate with `--only instances` to update an older cache. Unsplit
files remain playable. At runtime the closest point of the entire box, with a metre of movement
slack and hysteresis, selects one mesh. Fresh distant clumps use the same five outer rims without
the collapsed inner fans. At the lowest Android and touch Web tier a clump uses 26 triangles at
distance and 10 beyond 90 m. The grey return still gets the full two-ring, ten-spoke central
flower, including when the camera is stationary. Stems past the shader's 30 m limit stop drawing.
These changes do not thin the story grid, alter physics, or affect the nearby 120-triangle clump.

Sun-shadow casters of the instance blocks (round 11, web `world/flora.js` repack + `flora/impostor.js`): the web packs
only the 32 m flora chunks whose crown-padded box is in the camera's view, and a prefix of them casts: trees out to
the impostor shadow reach, rocks out to the near-model reach, plants never. Godot drew every 256 m block (plants too)
into every cascade it reached, so at a low sun the trees behind the camera laid long shade over the meadow the web
leaves lit (golden hour at the look-test patch: grass in the shade 45,63,25 vs the web's 96,108,45). Now
`_cast_kind(proto)` gives trees 1, rocks 2, plants −1 (cast off), site props and the trial basin's shelves 0 (cast as
before); trees and rocks carry it as the instance uniform `mv_cast_kind`, and `render/cast_gate.gdshaderinc` (in
`render/flora.gdshader` and `render/flora_card.gdshader`) collapses an instance to a point in a shadow pass
(orthographic projection) when its 32 m chunk (padded 6 m, its foot to 28 m up) is out of the camera's view or
farther (xz) than the reach. `_cast_view` sets the view right before each draw (`frame_pre_draw`, the root's current
camera with the 3D view's aspect: `mv_cast` = camera x, z, tree reach, rock reach; `mv_cast_planes` = the four side
planes; `mv_cast_near`), and after a move of 1 m or a turn of 2° takes the tree / rock blocks whose whole chunk is
out of reach or out of view out of the shadow pass. Reaches per tier:
`data/quality.json` `flora_shadows` [rocks, trees] = low [30, 100], med [42, 150], high and ultra [52, 170] (web
shadowD / impShadowD). `cast_gate = false` gives the old casting back (A/B: `tools/perf` part `castgate`).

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

## City collision

The source pillars and walls keep their primitives. `tools/bake/contacts.mjs` reads the pinned GLB chunks and
the separately streamed room roofs. It groups complete rows of five, seven and nine roof strips across chunk
boundaries. Each row becomes a continuous two- or four-sided roof. Tile joints would catch the walking capsule.
Above these solids it keeps the exposed structural faces, including the cathedral dome, ribs, belfries, apse
and chimney stacks. The old nave box covered air above the low aisles. Only its centre remains solid.

`contacts/<key>.bin` stores a 32-bit count, that many sorted platform indices, then clockwise float32 triangle
positions in world metres. The same layout is used below `flooded/`. Positions share a 1/128 m grid. The world
reads both files in the same streaming job and creates a separate two-sided Jolt mesh so the large compound
does not exhaust its sub-shape index bits. Both bodies retire together, including during a flood. Without
contact data a local development build keeps the original primitives.

A full bake and `tools/ci/prepare.sh --skip-bake` refresh the contact files. For an older local bake, run
`node tools/bake/contacts.mjs` from the client directory, then `tools/ci/world-check.sh`. Update the checked-in
digest after deliberate changes to the bake. The pinned dry world contains 434 reconstructed roofs and five
obsolete cathedral strips. `tests/test_city_contacts.gd` queries the live physics space at all 2,239 former
supports, at both water levels in the east, from 24 directions around the dome and across the district details.
The samples test clearance and support. Small fittings, textiles and fully scripted camera moves need visual review.

## The country's landmarks

What the bake draws of the landmarks outside the towns (falls and tors, dry walls, haystacks, the aqueduct, ruins, piers) has
hardly a solid. `data/shells/<chunk>.bin` holds their hard faces (a 32-bit count, then the deflated float32 triangles in world
metres), and `<chunk>_more.bin` those of the details the client adds (`countryside.gd`: trestles, hives, stacks, the mills'
galleries), left out on low, where these are not drawn. `bake_fixes.gd` joins them to the chunk's collision shell. After a world
bake or a change to a landmark: `tools/world/country_faces.gd` (headless, writes the details' triangles), then
`tools/world/shells.py` (`--list=<chunk>` prints the pieces it keeps and drops; cloth, leaves and what is too small to stop
anybody go). `tests/test_bake_fixes.gd` sends a ray at one landmark of each kind. The boulders of the wonders over 0.6 m
(`wonder_mesh.gd shard`) are solid by themselves.

## Sweeps that look for faults

All headless and read-only, usage in their headers; the places come from `tools/audit/stands.gd` (about 900: regions and their
spots, sites, camps, byways, signs, landmarks).

| tool | looks for |
|---|---|
| `wander.gd` | plays badly, with the real keys: where she is held, inside something, under the land, moved, the lens in a solid |
| `things.gd` | what is drawn against what is solid: walked through, invisible, no floor; `--lens` the follow camera |
| `people.gd` | the cast at every step, the byways' people, the travellers: in the air, sunk, in a wall, in each other |
| `talks.gd` | the shots of every conversation from three sides: the lens in something, a face behind something |
| `props.gd` | what the story sets out at every step: groups of pieces with no land, wall or floor within a hand |
| `boost.gd` | hurried flights over the island: what comes or goes before her eyes, ground that does not carry |
| `hanging.py` | from the triangles of `things.gd --dump`: what hangs in the air or has sunk |

## Clipping audit

`tools/audit/clip_audit.gd` (headless, read-only; usage in its header) walks the 167 chunks in 3×3 windows with its
own collision on layers 21–23: the static chunks' and parts' solid triangles (what is drawn), the web colliders, the
trunk cylinders, and the instances as trunk cylinders / crown and rock ellipsoids. It checks:

The audit reads the live stamped terrain field from the same compressed tiles used for ground cover. Pass
`--baked-field` to compare with the raw source path mask. Rock piles at the foot of the curtain walls are
partly buried by design. Check a reported surface and its direction before moving a wall or a story marker.

- a: story places, web anchors, cast homes (stand points) and prop spots: a 0.3 m body from 0.2 to 1.7 m inside a
  solid, feet floating or buried more than 0.25 m, closer than 0.4 m to a wall; flight points (and broom points
  whose people all fly) only for a 0.5 m ball in a solid. Object spots (a well, a desk) sit in their own mesh and
  rank low. The chapter-one set pieces: feet off the ground, deep through a wall.
- b: grass blades through the topmost floor near the ground, and the drawn terrain (its triangles, not the
  bilinear `height_at`) over a floor where it shows lawn or blades; flora rooted under a floor.
- c: trunks, crowns and rocks through buildings, trunks in trunks, fences through trunks and rocks, props floating
  or sunk.

Each item gets severity (3 … 1) × visibility (story spot within 80 m, footpath within 30 m, settlement) and a
suggestion for spots (the nearest place with 0.5 m clear on the same level). It writes `report.json` and `REPORT.md`
to `majo-trailer-2/audit/clipworld/` (or `--out`); `tools/audit/clip_stills.gd` renders the top items off-screen
into `stills/`. `--probe=x,y,z` prints the solids round a point and the surfaces under it (for moving a spot);
`--map=x0,z0,x1,z1` draws the floor cells of an area. A full run takes 2–8 min.

## Field stones

The bake laid 266 slabs and heaps of four shapes round the trial lake, all the same way up and side by side in pairs.
`field_stones.gd` takes those rows out (`BAKED`) and gives about half of the places a company instead: one large stone with two
or three small ones, of six shapes built by `Forms.sack` and painted as the country's own rock (`render/field_stone.gdshader`,
moss 1). They stand a third to a half deep in the turf, turned and tilted freely, the large ones 6 m and the small ones 2.5 m
off every way. Whatever stands higher than a step is solid. `plan(W, key)` is the same every time; `plots.gd` hangs the blocks
and `placed_cylinders` adds the colliders. Test: `test_field_stones.gd`.

## Clipping fixes (`data/world_fixes.json`)

The baked world is generated, so the client corrects it at load (systems/world); the audit reads the same tables:

- `instances`: per chunk key, `{proto, at: [x, z], drop | offset, why}`. Props match within 15 cm.
  A tree and its millimetre-rounded collision centre match within 2 cm. Changes to a trunk also
  apply to its detail meshes, distant canopy and harvest index. An offset with `ground: true`
  adds the local elevation difference. A shared origin with a climbable rock keeps the rock. A moved boulder takes its
  own collider along (`stones` in world.gd: the same link as for the trunks).
  The orchard follows the original source indices. Identities survive cuts for roads, buildings,
  streams, steep slopes and the subsequent spatial partition. `test_forest_contacts` checks the
  actual centres and upper and lower caps, including a ridge on the threshold and a removed birch.
- `cuts`: `{chunk: [{wm, box, why}]}`. The triangles of one bake material inside a box go, from the picture and from the
  city's collision shell (`systems/world/bake_fixes.gd`, once per chunk as it streams in): the little roofs of 21 oriels
  that came up through the floor of the balcony above them, and a flower trough that stood in the basin of the square's
  fountain. `data/cut_runs.json` (`tools/world/cut_runs.gd`, run it after a world bake or a change to the cuts) knows these
  triangles by their number in the imported mesh and in the welded one its shadow is drawn from, so they fall into one point
  where they lie, in the video memory. Reading a mesh back from there to look for them stopped the frame for 13 ms, 88 ms in
  the chunk of the market. A mesh the table does not know is still cut that way.
- `trees`: `{chunk: [{proto, at: [x, z], size, yaw, hue, why}]}`. A tree of the grove's kit where `cuts` took a baked one away:
  the oak that bears the swing at the master's house. The bake's own cylinder stays its trunk.
- `kits` and `solids`: what the bake draws without anything to stop a walker. A kit is a thing's boxes and cylinders in
  its own frame, in the order of the collision bake's rows; `solids` says where one stands. The market stalls of the
  city's square have only their counter as a box in the bake: posts, barrel, sacks, crate and awning come from here, and
  so do the pillars of the three fountains and the flower pots at the doors of the home town and the flower lane. A row
  with `drop` takes the bake's own box away where its thing was cut. The banner poles and pots that
  `systems/world/place_detail.gd` adds at build time carry their solids themselves.
- `roofs`: `{chunk: [{at: [x, z], ridge, slope, over: [side, eaves] | top, why}]}`. The bake gives a country house one box up to
  the middle of its roof. The box ends at the eaves here and the two slopes and gables are faces, so that she lands on what is
  drawn; `top` sets the height of a flat one (the gate's towers).
- `own`: tags of baked cylinders that are left out. The puzzles of the wilds build their chest, heap, thicket, lantern,
  wheel and beacon with a solid of their own and take it away when it is broken, burnt or flown; the bake's copy stayed
  behind as an invisible wall round the chest.
- `fit` aligns short fallen trunks with the local bank and checks all four corners of the footprint. The large
  landmark trunk retains its two-end fit so the attached details follow it. The panels of fences and field walls follow
  the land under both ends too: the bake pitched them for its own relief, and hung where the client's differs.
- `grass_clear`: paved boxes the bake's clearings miss (kind `paved`; band −0.2 … 0.8 m): the crown country's gates,
  the City of Magic's wall line outside the gate, the trial ground's paving, decks and floors by the paths, and the stone
  floors `tools/audit/clip_audit.gd` found blades in (at most twelve boxes within 150 m of each other: the shader takes
  32 zones round the eye).
- Rural compounds also stamp packed earth around equipment, thresholds, plinths and equipment tracks with
  `yard_ground.gd` at boot. It rotates each stamp with the landmark, keeps existing paths and paving,
  and reuses the terrain map's green distance channel for ground cover and the terrain material.
- `anchors`: web anchors moved clear (merged over anchors.json): `market` (the roof flyer stood 0.8 m deep in the
  stalls), `townWitch` (in the house wall).

Story data moved with the same intent: ep2 `c_e2_menderSpot` (out of the roof ridge), `c_e2_belfry` (hover over the
ridge, not in it), the rivals' table and seats 0.9 m off a potted plant, and `c_e2_kidsTalk` meets the roof children
on their deck by the hatch (`c_e2_kidsRoofA`–`C`; they stood 2.8 m over a roof slope at the race's hover point).
Chapter one: the washing line's poles and the felled log follow the ground under them.

Audit 2026-12-08 after the fixes: 0 high (before: 79: 13 spots and set pieces, 2 grass, 64 trees and rocks in
buildings). Left as is, severity 2 or lower: the ep1 window and clock set pieces sit in their house walls by design;
object spots (well, desk, sill, book) lie in their own meshes; the crown country's ring wall and some city rooms have
floors under the terrain inside closed walls (the terrain's lawn would need terrain-shader paving there); 143 pairs of
touching trunks in woods and settlements and 11 crowns brushing city facades (dropping them would thin the woods);
24 rocks and logs floating 0.25–0.5 m at one edge away from paths; walk point `c_e1_walk4` under an open arch.

## Distant trees and architectural relief

See [Trees and shrubs](grove.md) for the tree bodies and the way they are drawn, and the
[street review](canopy.md) for the pane bake and its lighting. Rebuild `data/window_trim.json` with `python3 tools/look/window_trim.py`
after changing chunk geometry.

## Sightlines from rooms

`room_portal.gd` reserves layer 14 for exterior-only vegetation and district details. From a camera
fully inside one of the four opaque shells, `sky.gd` can omit those batches and layer 18 (meadow
and fine vegetation) from the main view only when the padded south doorway is outside the frustum.
The door frame, terrain, all room props and speakers remain visible. Projection offsets and cameras
near the walls take the unrestricted path. If a room gains a second opening or a transparent window,
extend the portal test for it before drawing that opening.

## Interior detail and contact

The exported shell includes partitions and the inn counter. Each of the four rooms (home, cottage, the two inns) also
has one local body for its furniture: desks, tables, chairs, beds, bookshelves, fireplaces, potted plants, the
standing lamp, the stacked books. `room_contacts.gd`
follows the room builder dimensions. The camera, spells and player share those solids.
On restore, a capsule embedded in new furniture moves to the nearest tested clear spot
on its own floor. This check leaves players standing on furniture in place.
The bake's beds are boxes: `hearths.gd` makes them up (`bed.gd` over each: head end with posts, pillow, linen turned
down over a quilt with a hem and stitched lozenges, one mesh of 2.2 k triangles a colour, drawn within 36 m).
`hearths.gd` adds a local
`room_dress.gd` mesh, a `room_light.gd` mesh and an `illuminated_page.gd` spread per room.
The inns reuse all three resources. Window light responds to cloud, night and eclipse.
The book inscription and result name use the game's locale and embedded fonts.
`foot_contacts.gd` collects up to twelve nearby grounded cast members in one depth-tested
draw. It follows rendered feet on the physics plane, corrects the higher board and rug surfaces,
and fades with height. A mounted character never gets a grounded contact. The sun shadow pass
is unchanged. `tests/test_parlours.gd` checks the placement, shared batches and support frame.

## World details

The [island art guide](atlas.md) covers the near-terrain plant worker, field
and riverbank changes, street fittings and lamps, 45 landmark meshes, pass
geometry, quality settings and repeatable review cameras.

## Natural wonders

See [Natural wonders](wonders.md) for the worker-built cliffs, summit snow, karst vegetation, waytree, and the surface path from waterfall to tarn. The height patch, playable collision and existing trunk seeds remain unchanged.

## Tests

`tools/test.sh --only=world` (38 checks): heights vs 300 web samples (p95 < 0.1 m, max < 1.5 m) and every anchor,
anchors resolve, chunks stream in and drop out (home ↔ city gate), terrain LODs near and far, rays hit the ground and
a city roof, the flooded lake swaps heights and chunks and back, rock pool level, a settle pins the trial ground's
physics while the camera stands 4.3 km off (`ground_ready`), the flower sea's source material and look hooks.
