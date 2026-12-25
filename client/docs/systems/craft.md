# Craft: star thread, knots, sails, rafts, fellable trees, 溯光

Round 2 port of the web craft (web `src/craft/*`, `src/data/craft.js`, `src/props/catalog.js`, the felling half of
`src/world/flora/life.js`; web `docs/api/craft.md`). Same rules and numbers as the web 2.1.0. Better where the web
faked it: parts are Jolt rigid bodies that really float (per-cell buoyancy on the water's surface), knots are Jolt
fixed joints, and the rewind adds a fine screen-space ripple.

| Script | What |
|---|---|
| `systems/craft/craft.gd` | `G.sys("craft")`: thread, knots, sails, gusts, rafts, parts registry, hooks for magic |
| `systems/craft/part.gd` | `CraftPart` (RigidBody3D): buoyancy, drag, wind, rolling, impacts, damage, burning |
| `systems/craft/part_models.gd` | `CraftModels`: shapes, buoyancy cells, mass and the drawn model per part type |
| `systems/craft/craft_data.gd` | `CraftData`: the web numbers (`data/gen/craft.json`, `props.catalog.json`, physics consts) |
| `systems/craft/knots.gd`, `knot.gdshader` | star glints where parts are tied / would tie (one MultiMesh) |
| `systems/craft/trees.gd` | fellable trees: the world's baked tree instances, chop / fell / char, wreck records |
| `systems/craft/rewind.gd` | 「溯光」: scan, tick ring, shards, motes, screen ripple, restores |
| `systems/craft/stand_in.gd` | scorch + flames + crater rim with magic's calls, used only when no magic system is loaded |
| `systems/craft/lessons.gd` | learning by quest step, first-use beats, the woodpile and lantern-post sites |
| `systems/craft/shots.gd` | off-screen captures (`--craft-shots`) |
| `systems/craft/sprites.gd`, `mote.gdshader`, `flame.gdshader`, `ring.gdshader`, `warp.gdshader`, `beam.gdshader`, `highlight.gdshader` | drawing |

Nothing craft keeps is saved except what the web saves: learned arts (save `abilities`) and mended sites
(`state.craft.sites`). Parts, ties, wrecks and remembered breaks are session state, as on the web.

## Numbers (web)

| | web | Godot |
|---|---|---|
| gravity, mass | GRAVITY 22, MASS_SCALE 100 | Jolt gravity 9.8 × `gravity_scale` 22 / 9.8; mass = density × volume × 100 |
| water | ρ 100, dragH 1.7, dragV 4.2, dragA 3.2 | buoyancy ρ·g·V per cell at the cell, drag on the cell's point velocity |
| thread | RANGE 20, MAX_MASS 600, MAX_LIFT 1800, DIST 2.4–13 (step 0.7, rate 4), MANA 1.5/s, TURN 0.006, STEP π/4, WALK 0.6 | same (velocity drive: the part stays dynamic) |
| knots | MANA 3, REACH 0.35, MAX_PREVIEW 4, MAX_SHOWN 96, CAPS by tier | same; magnet = shape query + `body_test_motion` toward each candidate |
| sails | K 4, MAX 160, GUST 2.5, GUST_RANGE 16 | same: force at the cloth's centre of effort, a gust adds ≤ 2.5 m/s (× 1.8 big) |
| rewind | RANGE 34, PICK 2.5, MANA 16 + 2 × min(10, size + height), DUR 1.8, CD 1.2, SCAN 0.1, SHARDS 24, KEEP 8/10/16/24 | same |
| chopping | CHOP sun .36 ice .42 earth .75 wind .2 fire .12 water .05; falls at 1 + 2.5 × trunk radius | same, 20 s memory |
| strong blows | thunder split / ≥ .6, earth ≥ .9, heavy, fire ≥ 2.2, wind ≥ 1.6 | same (`trees.hit`) |
| fall | angle u²(1.6 − 0.6u) · 1.42 over 1.1 + 0.06 H s; 1 log (≤ 7 m) or 2 | same |

Measured (`tests/test_craft.gd`, flooded trial lake): a log floats 0.35–0.75 under; a crate floats, an iron ball
sinks; a 6-log raft with a sail rides upright (up·UP 0.999) and one gust of her wind sends it 3.4 m in 5 s at
≤ 2.3 m/s, upright throughout. No faster than the web's formula (each part ≤ GUST m/s, then the water's drag).

## How it works

- **Parts** (`CraftPart`): layer 1|16, mask 1|2|16; held: layer 16, mask 1|16, gravity 0 (she walks through what she
  carries). Body origin = model box centre. Logs are cylinders along their length with 4 buoyancy cells; other parts
  box / sphere / cylinder per the catalog `shape`. The catalog `tint` multiplies the model like the web's instance
  colour. Far parts (> 170 m) freeze, wake again inside 150 m.
- **Thread**: a camera ray picks the aimed part (gold rim highlight); {attack} catches it; the part (and every part
  tied to it) is driven toward her aim at the held distance (wheel / craftNear / craftFar), turned with {guard} +
  mouse (the camera holds still) or craftTurn / craftTilt by π/4. Mana drains 1.5/s; she walks at 0.6
  (`player.move_mul`). {attack} lets go and ties, {cast} snips. The contact preview and
  apprentice lesson share `ready_to_tie`, including the short grace window. Releasing a part, dropping a reel or
  finishing a pull fades the looping upper-body channel without cancelling a new action.
- **Knots**: on release every held part looks for loose parts within REACH (shape query, then a test motion toward
  each: the travel is the gap, the contact point is the knot). Each knot costs KNOT.MANA and respects the tier caps.
  A tie is a Generic6DOFJoint3D (all axes locked = fixed joint) with collisions between the pair off.
- **Sails**: a tied sail feels `magic.wind_at(pos)` (else the web's breeze × sky wind) at its centre of effort.
  Her wind casts (`spell:cast` from the player, element wind) shove every sail in a 0.6 cone within 16 m once.
- **Trees** (`trees.gd`): reads the world's own instance tables and proto meshes; a tree is found by position. Felling
  hides the instance in the world's MultiMeshes (and again when the chunk streams back), switches its trunk collider
  off in the world's chunk body (rechecked every 2 s as bodies are rebuilt), draws the fall from the instance's own
  row, then lays 1–2 `log` parts and leaves a stump. The wreck record keeps the fall for the rewind. The fall is a Jolt
  rigid body hinged at the stump (docs/systems/physics.md): its start spin is solved so it lands in the web's
  1.1 + .06 h s on flat ground; the slope and what it strikes change the rest; the logs lie along the trunk where it
  came down, moving as it moved. A broken part's splinters are physics debris bodies.
- **Rewind** (`rewind.gd`): {rewind} lights it; the target under her aim is the nearest of: wrecked trees, broken
  parts (`prop:broken`, KEEP by tier) and remembered site breaks, craters (`scars()`), burns. {attack} runs it: the
  silver-blue tick ring (36 ticks, 96 dashes) turns the wrong way, motes are drawn into the target, a screen ripple
  rolls inward. A felled tree's logs fly back into the trunk and it rises (ease-out from where it lay); a charred tree's
  colours come back; a burn drains in 6 steps, a crater in 3; a broken part re-forms from 12 shards where it broke.
- **Lessons** (`lessons.gd`): LEARN by `quests.passed(quest, step)` (banner + toast, or a quiet toast for a save past
  the beat); BEATS through `onboarding.add`; SITES: Fran's woodpile spawns its parts within 70 m once the thread is
  hers, and beyond 160 m they go again, except what she holds, has tied or has with her; a mend site within 120 m is remembered as a broken `lantern_post` with rubble, and mending it stands a fixed
  post, marks `state.craft.sites[id]` and pays its reward.

## API — `G.sys("craft")`

- State: `mode` (off | aim | hold), `aimed`, `holding`, `busy`, `turning`, `parts`, `sails`, `ties`, `stats`,
  `stats_row()`, `aim` {origin, dir, point, body, dist}, `time`, `trees`, `rewind`, `lessons`, `stand_in`.
- Arts: `knows(art)`, `learn(art, silent)`.
- Parts: `spawn(type, pos, {yaw, basis, persistent, sleep, burning, fixed}) -> CraftPart`, `remove_part(p)`,
  `parts_near(pos, r)`, `assembly_of(p)`, `caps()`. A part: `damage(n, info)`, `ignite()`, `break_apart(info)`.
- Thread and knots (tests, scripted scenes): `set_aim(point, body?)` (pins the aim), `clear_aim()`, `grab(p)`,
  `release(tie)`, `tie(a, b, point?)`, `snip(p)`, `knot_point(tie)`, `hand()`, `drop()`.
- `thread_mesh()`: the golden thread's own mesh for other systems. On a light foe {thread} asks [her knots](knots.md)
  (`stitch()`) before it takes aim; `add_reel(point, pull)` gives it something to pull that is no part (point: Callable → Vector3
  or null, pull: Callable → bool).
- Wind: `wind_at(pos)`, `breeze()`, `gust(origin, dir, big) -> sails hit`, `build_raft(centre, n, yaw, sail)`.
- Magic's hooks: `tree_hit(pos, element, power, {team, dir, blast, split, heavy, from})`, `fell_tree(pos, dir)`,
  `char_tree(pos)`, `trees_near(pos, r) -> [{id, pos, height, trunk_r}]`.
- Rewind: `rewind.restore_at(pos)` (tests / scenes; costs mana, no cooldown), `rewind.remember(rec)`,
  `rewind.toggle(on)`, `rewind.scan(point)`, `rewind.running`, `rewind.broken`, `rewind.sites`.
  `rewind.offer(kind, pos, r = 0.8, h = 1.7) -> rec` · `rewind.withdraw(rec)` · `rewind.offers`: a story's own
  target that is not broken (a person, a memory): the scan picks it like a site (range, pick, mana and cooldown as
  any rewind), the light plays, nothing in the world changes; `craft:rewind` / `craft:restored` carry `kind`, and
  `craft:restored` the rec.
- Trees: `trees.find(pos, maxd)`, `trees.near(pos, r)`, `trees.wrecks`, `trees.records()`, `trees.guards`
  (Callables `(x, z) -> bool`: story places that are never felled). `ancient(t)`: a stem thicker than 1.05 m takes the blow,
  drops some leaves and stands.

Events: `craft:mode {mode}`, `craft:grab`, `craft:release`, `craft:tie`, `craft:snip`, `craft:sail`,
`craft:learned {id}`, `craft:rewind {kind, sub, pos}`, `craft:restored {kind, sub, rec, pos}`, `craft:site {id,
unpaid}`, `flora:chop {id, k}`, `flora:fell {id, pos, dir}`, `prop:broken {type, pos, quat, by}`. Listens:
`spell:cast` (her wind on sails), `prop:broken` (remembered for the rewind).

### Shared keys

The thread shares its key with the paper birds, the rewind with the gathered light ([arts](arts.md)). `systems/input/split.gd`
decides which one a press means:

| {summon} / {ultimate} | on foot | on the broom |
|---|---|---|
| only the craft art known, or the other cannot be used now (birds already out, light not gathered) | the thread / the rewind, on the press | nothing |
| both possible | tap = thread / rewind on release, held 0.35 s = birds / pillar | birds / pillar, on the press |
| only the spell art known | birds / pillar, on the press | the same |

`spells.key_arts(tap)` answers each tick what the key could mean; `craft.hands_free` is its part of the question. Any release
before 0.35 s is a tap, so no press is lost. The ring at the reticle fills while the finger decides. Pad: left stick click
and the right arm of the cross (straight-ahead flight in the saddle). Touch: the same two buttons, held; a medal on the rim
shows the second art. Tests and touch name the art they mean (`sim_tap("thread")`, `sim_tap("summon")`) and are not split.
Rebinding {summon} or {ultimate} moves its partner along.

### Threading a light object

The reticle first honours a direct hit on a movable part. Otherwise it scores candidates within hand range by
distance to the camera ray, bounded by the first hit. The tolerance grows with distance from 0.32 to 0.85 m.
This also works with open sky or water behind the object. Tests can pin a ray from the hand with `set_aim`.

`add_reel(point, pull)` registers a point provider and a one-shot pull for an object with its own path.
Return null from the point provider when unavailable or finished. The thread draws the knot and moving beam
and consumes the usual attack input. The [ferry](errands.md) owns the path and save state. The original
part grab, rotation, mass, mana and joining rules still apply to loose parts. See `test_craft.gd` and
`test_ferry.gd`.

## Contracts

- **magic** (`G.sys("magic")`, merged): elements calls the hooks above (`trees_near`, `tree_hit`, `char_tree`);
  craft reads `wind_at`, `burns` ([{x, z, r, s}] per 4 m cell), `unburn(x, z, r, level)`, `scars()` ([x, z, r,
  depth]), `uncarve(x, z, r, k)`. Without magic the rewind uses `stand_in` (same calls;
  `stand_in.burn(pos, r, s, flame_s)`, `stand_in.crater(pos, r, depth)`).
- **player**: `pos`, `aiming`, `face_yaw`, `face_aim_t`, `move_mul` (two lines added for the carry slowdown),
  `mana` / `spend_mana` / `add_mana`, `play_action` (falls back to `cast_fire`: no `cast_channel` / `cast_raise`
  clips yet), the actor's `handR` bone, `control`, `state`, `on_broom`.
- **world**: `height_at`, `water_level_at`, `set_flooded`, `settle`, `root` (`inst_<key>` holders), and its
  instance tables, holders, proto meshes and chunk bodies (`_inst`, `_fl_inst`, `_use_flooded`, `_instances`, `_proto`, `_bodies`) for the
  trees. A public world call for these would be cleaner (see below).
- **story** (branch `r2-story`): `quests.passed`, `onboarding.add`, `story.state()` for `craft.sites`.
- camera `fov_kick`, ui `toast` / `banner`, audio `sfx`, input actions `thread rewind attack cast guard craftTurn
  craftTilt craftNear craftFar`.

## Tests and captures

`tools/test.sh --only=craft` (≈ 90 s on the 60 Hz physics): numbers, floating, the raft under one gust, thread
lift / swing / carry speed, knots (magnet, mana, assembly carry, snip), a real birch felled and stood up again, a
charred tree, a scorch and a crater (magic's destruction when it is loaded) and a broken crate rewound, the lake road's lantern post mended. The headless dummy
renderer keeps no MultiMesh data, so the hidden / restored instance checks only run with a renderer.

Captures (renders off-screen, nothing on the desktop):
`tools/godot.sh --path . --resolution 1x1 --position -30000,-30000 -- --offscreen --size=1280x720 --play
--craft-shots[=swing,knots,raft_run,fell,rewind_tree,fire,rewind_burn,rewind_crater,prop_reform]` →
`.tmp/shots/craft_<name>.png`, framed after the web trailer's group C shot scripts. The fire is magic's ground fire
(`elements.ignite_ground`), the crater its `destruction.carve`; the stand-in only without magic. The crater shot is
on the trial lake's sand: in the meadow the grass does not sink over craters yet (look), which hides the pit.

## Not yet

- Without magic the burns and craters come from the stand-in: its scorch is a decal and its crater a rim and a dark
  floor. With magic the rewind drains magic's burn cells and stamps; a burn is restored one 4 m cell (plus 1.2 m) at
  a time.
- The rewind does not yet restore cracked rocks (web flora rock wrecks, `uncrack`), magic's fields (puddles, ice,
  lava) or ponds; the web has no broken bridges yet either.
- Site rewards raise `save.state.upgrades.stamina` here (capped by items `UPGRADES`) because save has no
  `apply_upgrade` yet; stardust goes through `save.add_item`. `craft:site` carries anything that could not be paid.
- Felled trees are not saved (`trees.records()` is ready for the save system); story guards are empty until story
  registers its places.
- The trees read world internals (`_inst`, `_instances`, `_proto`, `_bodies`); a small public world API (`instance_rows(key)`,
  `proto_meshes(id)`, `chunk_body(key)`) would replace that.
- Woodpile and site spots only step off water (the web also steps off roads and solid colliders).
- No `cast_raise` / `cast_channel` clips: she plays `cast_fire` when she catches or rewinds.

## Immersed volume

`systems/physics/immersion.gd` evaluates a horizontal cut through each tilted rectangular or cylindrical cell.
The sphere cap remains analytic. Drag uses current at the part centre, gated by local surface height. See the
[character and motion review](atelier.md) for the regression scenes.

## 溯光 presentation and scope

`watch.gd` caches the dial, slanted hoops, hands and motes in one mesh. The restoration clock drives
the counter-rotation, inward refraction and short afterglow. Distortion stays local to the target.
The small highlights take a cue from [the first episode's spell lighting](https://benigmatica.wordpress.com/2020/10/02/majo-no-tabitabi-episode-01/).

For a prop or crater, `rewind.gd` asks physics to return matching live fragments over 96% of the cast.
Each accepted piece replaces a decorative shard. If the material is already gone, staggered arcs fill in.
Craft still owns the chosen target, cost and repair. Time, enemy health, nearby actors and the rest
of the scene continue normally. The `time` and `crate` views in [combat](combat.md#replay) record
how many real paths have been recovered. The watch also works for story targets without physical debris.
