# life: the City of Magic's people and the hometown folk

Two modules of `systems/life` (see `systems/life/life.gd`): `city` (web `life/city-flyers.js`, `city-crowds.js`,
`city-flyers-bake.js`, `city-flyers-plan.js`, `builders/mage-folk.js`; web `docs/api/life.md` "Citylife round") and
`folk` (client-only: the web 2.1.0 has no hometown folk). Both are purely visual: no colliders, no save state, no
gameplay events, no player-visible text. `--nocity` skips the city module (A/B); `--nolife` skips everything.

## Files

| file | what |
|---|---|
| `systems/life/city.gd` | the module: lifecycle (wait / loading / live / off), camera + frustum, the draw loop, stats, shots |
| `systems/life/city_plan.gd` | the exported layout (`data/life_city.json`): grids, perches, lanes, streets, shops, keep-out zones |
| `systems/life/town_pose.gd` | shoulder, resting hand, boarding arc and one-handed greeting in the offline bake |
| `systems/life/post_broom.gd` | two scales of birch twigs, shaft and satchel in each flying body |
| `systems/life/city_bodies.gd` | the five baked bodies (parts, broom bone, LODs) and the draw pool (one MultiMesh per body x LOD); while somebody speaks it draws nobody within 2.8 m of the lens or 2.4 m of the heroine |
| `systems/life/people_pack.gd`, `data/life/people` | checked local meshes, one shared animation atlas |
| `tools/life/bake_people.gd`, `tools/life/people_lod.mjs` | offline sampler and pose-aware surface reduction |
| `systems/life/city_body.gdshader` | skinning (vat.gdshaderinc) + costume palette + hatless / parcel flags + robe / hair flutter, toon light |
| `systems/life/city_flyers.gd` | flyers (roles, legs, paths, the heroine) and the shared state (plan, keep-out, focus, her) |
| `systems/life/city_crowds.gd` | townsfolk (balconies, walkers, shop fronts) and the ten gate / market residents |
| `systems/life/city_trails.gd`, `city_trail.gdshader` | faint additive broom trails, one draw |
| `systems/life/folk.gd` | hometown folk |
| `tests/test_life_city.gd` | `tools/test.sh --only=life_city` |

## How it works

**Layout.** The web derives the plan from the built city at run time; the client reads what
`tools/life/export-city.mjs` exported from the running web build: the `sky` (4 m cells, highest top + 2.5 m pad) and
`top` grids (int16 dm), the 2 m `walk` grid (street-level obstacles), the 4 m `inside` grid (inside the walls), 1065
perches (balcony / roof / bridge / wall), 38 spires and towers, 15 streets, 5 squares, 147 shop fronts, 15 lanes
(5 exported canyon / ring / gate lanes, trusted; 3 rings + 7 chords derived, already lifted over the roofs), the gate,
the practice field and the always-on keep-out zones. `sky_at / raw_top / blocked / in_city / clearance` are the web
plan helpers over these grids.

**Bodies.** `char_saya`, `char_exam_witch`, `char_fran` (witches: apprentice, travelling witch, older witch),
`char_innkeeper`, `char_elaina_father` (townswoman, townsman) are baked offline with `Vat.bake` through the shared clip
libraries (ClipLib), with 15 states in the same rows for every body: ride, boost, rwave (ride + Wave on the right arm,
neck and head), mount, dismount, idle, walk, jog, talk, listen (fold arms), rail, call, lookup (neck + head pitched
back 0.62 rad), wave, carry. On top of Vat: every surface is sorted into a costume part by material name (web
`partOf`: robe, hat, hair, trim, hat trim recoloured per instance from a 4-colour palette row; skin, eyes, leather
kept), with the texture's own light / dark detail kept as a shade (luminance over the surface mean, 0.35..1.7). A
townswoman wears no hat: that slot of her palette dyes her shawl and tints her blouse (`shawled` in
`city_body.gdshader`, which knows the two by their colour), so two in one street are not twins. A
broom and satchel use a visibility track that collapses on foot. Only the three flying roles carry these meshes.
Grip placement uses the player's curved shaft and two-arm solver during the offline bake. A greeting frees the
forward hand while the back hand stays braced. The ground poses start with clean joints, including translations
that have no animation tracks. Mounts, dismounts and waves hold their last row while fading into the next state.
The geometry uses the same rest recipe as portraits and shipping actors. `courier_fold.gd` then gathers
the skirts over the seat before the broom unfolds from under the rider. The pleats use the ordinary four
weights and the original pelvis and thigh transforms on foot. The short hem is faced after reduction.
Keep wrist width along the flank, preserving the original forward swing. While boarding, carry the wrist
around the gathering skirt before taking hold. Keep the high wave and relax the other hand. All five bodies
share this correction. At a distance pin both sides of the waist in the two long coats, since collapsing a
triangle from the shoulder to the hem can pass through the fingertips even when the pose itself is clear.
`test_couriers.gd` intersects actual finger and skirt faces in five ground clips on all five bodies. It measures the reduced grip and checks the shaft against the cloth at all three detail levels.
The build-time simplifier in the existing Three package runs on each material separately. It measures normals and
the actual skinned positions in a riding pose, a stride and a wave as well as the bind pose. This protects the
hands, boots, face and hat that whole-object pruning sometimes dropped even when the triangle budget was met.
All three levels use the same skin, with fine features at the closest level and no small decorative strips at
the farthest. The shader reads untinted RGB from UV2 and the unused shade component on both rendering paths.

Rebuild after edits to a source rig, fitting, animation, attachment or surface. Run from the client directory
with the repository's JS dependencies and imported assets available. The optimizer runs only in the tool.
The second command repeats the entire bake and compares every table and the atlas byte for byte on the same host.

```sh
tools/godot.sh --headless --path . -s res://tools/life/bake_people.gd -- --nosave --write-people
tools/godot.sh --headless --path . -s res://tools/life/bake_people.gd -- --nosave --check-people
```

Only weighted joints survive. A joint can share its column with any other whose complete animation track
matches including the inverse bind. The five current figures address 71 tracks over 396 rows, stored losslessly
as one 213 by 396 RGBA32F texture. The city and hometown share the uploaded bodies. A schema, clip list,
size bound, file hashes and the atlas digest protect lookup. Absent or incompatible data retains the original
live bake with regular Godot mesh reduction, actual normals and a guard against undersized levels.

**Drawing.** One `MultiMeshInstance3D` per (body, LOD), 15 at most, plus one for the trails. Per instance: the model
transform (pitch / yaw / bank, scale x fade x far boost) and `INSTANCE_CUSTOM` = (row A, row B, mix, palette row +
1024 x (flags + 4 x flutter)). Palettes live in a small RGBAH texture (4 texels per agent), updated only when a
costume changes. Agents are culled on the CPU: by distance (flyers 700 m, balcony folk 280 m, street folk 150 m,
residents 88 m) and by the camera frustum beyond 20-25 m. LOD by distance with whole-town budgets for the two near
LODs (high: 4 at LOD0, 24 at LOD1; low: 2 / 12) and adaptive distances (LOD0 <= 14 m, LOD1 <= 55 m), overflow
demoted one LOD; shadows only from LOD0 / LOD1. Flyers 100-300 m out in the air are drawn up to 1.8x larger (web
readability boost). The trail is a camera-facing additive ribbon from the brush end with a minimum on-screen width.

**Flyers** (web numbers): roles at high tier `local` 40, `lane` 28 + `looper` 2, `hop` 22 + `delivery` 3, `circle` 8,
`commute` 10, `trio` 3. Paths: Catmull-Rom through the leg's control points into <= 160 arc-length samples, rebuilt
only when a leg starts; every sample lifted over the roofs (`sky` + 4.5 m; trusted canyon lanes use `top` + 2 m; the
last 9 m into a balcony and the gate arch untouched), the lifted bumps smoothed. Bank from yaw rate (<= 0.85 rad),
pitch from climb / dive (<= 0.6 rad), boost clip above 17 m/s, robe-hem and hair flutter (shader). Legs started
more than 230 m from her head back towards her part of town. Hop: balcony to balcony 14-110 m (delivery 40-200 m),
an arc over anything in between, a slow glide in, dismount, stand 6-20 s (idle / talk / rail / listen), sometimes step
inside for 10-30 s. The heroine: they wave (`rwave`) within 18 m when she is on the broom (cool-down 22-40 s), perched
witches wave on foot within 16 m (20-35 s), they give way inside 10 m (a sprung offset) and scatter from the life
threats (r x 1.5 + 6 m); after 3 s of fast straight flight (> 8 m/s) a nearby witch falls in beside her for 6-9 s
(catch-up <= +10 m/s), then peels off (escorts: 2 on high, 1 below). A balcony she lands on is hers for 4 s.

**Townsfolk** (high: 50 balconies, 16 walkers, 14 shop fronts): pairs chat facing each other, others lean on the
rail, call out, wave at her or a passing broom, look up, turn to a witch who lands beside them; walkers keep to the
street lines (never into a blocked 2 m cell), sidestep and stop for her, step round whoever stands in their way (the story's
cast, people at rest, each other: `_pass`, a shoulder's width to the nearer side that is free), pause to look up at a low broom; browsers
stand at the shop fronts. Folk far from her or behind the camera are moved (one move per 0.5 s, never someone the
camera can see) to balconies 20-70 m ahead of where she looks, to streets / shop fronts near her. Residents: the ten
mage-folk.js people at their spots round the gate and the market (strollers, the merchant and a customer, the old
witch watching the brooms), low 7 / med 8 / high 10.

**Story safety.** Active keep-out zones are refreshed twice a second (`city_plan.gd refresh_keep`, web
`activeKeepOut`): the exported zones always (accident roof, crash path, jeweller flight, shop, inn); the crash roof
r 34 during `collision` / `repair` (else r 12); the inn (r + 2, up to ground + 24 m); the practice field (r + 45 m,
up to field + 70 m) during `teach` / `course` / `praise`; the gate (r 42 m) during `gate` / `depart` (gate lanes
and the gate arrival unused then). Nobody inside an active zone is drawn (scale fade), local waypoints are pushed out,
perches inside are not used. The step comes from `G.sys("story").current_id()` (tests: `flyers.step_override`).
Dialogue and cutscenes leave everyone as they are.

**Hometown folk** (`folk.gd`). Elaina's town is her house in the middle of eight cottages (place `peacefulCountry`,
~64 x 61 m) with the home walk and the forest road. A small cast in the mage-folk resident style, on the two town
bodies recoloured to country clothes (terracotta, sage and blue dresses, brown / moss / navy coats, grey-haired
elders, two children): a woman with a basket strolling the lane south of the house, a farmer and his neighbour
talking by the east cottages, an old man watching the sky west of the house, a girl running up and down the green, a
carter walking the home walk, two women talking north of the house, a farmer and a boy by the road, a stroller out
on the forest road, an old woman on the south green. Low 5, med 8, high / ultra 12, listed by importance. They wave at
her now and then (within 16 m, cool-down 18-30 s), turn to her within 6 m, strollers stop to let her by. Keep-outs
round the story anchors (`home` 10 m, `homeDoor` 7 m, `book` 4 m, `townWitch` 8 m); every spot and stretch was checked
against the baked colliders (>= 2.3 m from a wall, >= 1.5 m outside a keep-out). Baked when she is within 600 m of
the town (the game starts there: two bodies, one per frame), drawn within 150 m, <= 6 draws.

**Cost.** Nothing is allocated per frame: paths, control points, MultiMesh buffers and palette rows are preallocated
and reused (clip choices come from constant lists); no scene walks per frame. Agents away from her (flyers > 40 m,
folk > 30 m) are stepped every 4th frame when out of sight and every 2nd when far in sight (flyers > 120 m, folk >
60 m), staggered by id, with the time gathered meanwhile; between steps they are drawn at `x + v * acc` (velocity of
the last step), so far motion stays smooth. Escorts and the trio step every frame.

## Measured

Counts per tier (L.tier = quality `life`: low 0.3, med 0.65, high 1.0, ultra 1.3; density = tier, x 0.7 on low):

| tier | flyers (incl. trio 3) | balcony / walkers / shops | residents | hometown |
|---|---|---|---|---|
| Android low (0.24) | 24 | 8 / 3 / 2 | 7 | 5 |
| low | 28 | 11 / 3 / 3 | 7 | 5 |
| med | 76 | 33 / 10 / 9 | 8 | 8 |
| high | 116 | 50 / 16 / 14 | 10 | 12 |
| ultra | 150 | 65 / 21 / 18 | 10 | 12 |

Triangles per body (LOD0 / LOD1 / LOD2) are 16923 / 4414 / 1385 for Saya, 16058 / 3815 / 1245 for
the exam witch, 16174 / 3818 / 1247 for Fran, 13976 / 3129 / 932 for the innkeeper and 12970 / 3412 /
1094 for Elaina's father. The compact files total about 2.39 MiB. The single atlas occupies 1,026,432 bytes, down from 16,746,048 before sharing. The Mac GL probe
measured the five cold body preparations together in about 14 ms, down from 1.12 s for the former live bake.
This isolates loading and the upload calls. Frame times on a phone need a device run.

From `tools/test.sh --only=life_city` (high tier, her at the gate square, 120 + 240 frames headless) and the shots:

- draws: city 8-12 (max <= 16 asserted: 15 body buckets + 1 trail), hometown 2-4.
- shots (`--life-shots=city_flyers,city_street,city_market,folk_hometown`): each picks its camera from the live
  agents (`city.gd best_view`: candidate cameras over the roofs / along the streets / round the square, the one that
  sees most people through clear rays): ~30 witches in the sky shot, 6 balcony folk down the canyon, 3 browsers at the
  market, 8 of the 12 hometown folk.
- triangles drawn: city ~48-63k in the test, 97-165k in the staged shots (street canyon: many balconies at LOD1);
  hometown ~32-42k.
- shown (not hidden inside, not in a keep-out): ~105-110 of 116 flyers, all 80 townsfolk, the 10 residents.
- update (CPU, one frame, steady state over 240 frames): city mean 1.2 ms (flyers 0.52 / crowds 0.30 / draw 0.34),
  worst 1.8 ms; hometown ~0.15-0.3 ms. Before the step levels: 1.45 ms. Measured headless on a loaded machine (load
  average ~14); the windowed shot runs (GPU, slower frames, staging teleports) read 2.6-4.6 ms smoothed.

## Deviations from the web

- Give way is measured from the flyer's displaced position (path + offset), not the bare path point: with her
  sitting exactly on a flyer's path the web offset could swing through zero as the path point passed her; now the push
  keeps its side.
- Walkers' height is the terrain height (`world.height_at`); the web uses `groundAt` (bridges, steps).
- Street walkers recompute the segment after moving to the next one (the web drew one frame at the old segment's end).

## Missing

- Stall keepers (web `CITY_LIFE.vendors`, filled by the market builder): not in the export, so the shop-front count
  is 14 instead of 17.
- Residents' carried props (sculpted basket, straw hat, flat cap: web `G.sculpt` figures) are not drawn.
- Residents' strollers do not resolve collisions (their stretches lie on the street lines).
- No ink outline on the instanced bodies; faces beyond vertex colour only at LOD0 (as the web).
- Flyers do not avoid each other (as the web). No sound.
- New bodies are still uploaded on the main thread, one per frame when their neighbourhood loads.
