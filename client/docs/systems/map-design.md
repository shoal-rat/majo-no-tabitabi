# Map design

The ground of the whole island (lands, nine regions, rivers, the coast) is described in [regions.md](regions.md), its
woods in [woods.md](woods.md). This page is about the landforms that stand on it: the Frostwatch, the Pillar Bay, the
table on the Moor. See [measured relief](wonders.md#measured-relief) for their heights, widths and field references; the
round 20–21 surveys below describe the island before.

Rebuild with the commands in regions.md, in that order, and commit everything they write into `data/map` and
`data/flora` together. The chart tiles are generated locally and excluded from Git.

The owner asked for a map designer to make the island more beautiful, more spectacular and more fun to explore, on
the broom and on foot. This page is the survey of the island as baked from the web edition, the principles we design
by, the real places each new landform starts from, and the ranked list of changes. Round 1 builds the four marked ★.

## 1. The island today (survey, 2026-12-10)

Measured on the baked height grid (`assets/world/terrain/height_f32.bin`, 2 m) and on 17 off-screen vistas from story
spots, road crests and broom height (`tools/audit/sweep/probe.sh` with our own setups).

- **Size and shape.** Land is 35 % of the 5.12 km square: one long east–west island about 4.9 × 1.8–2.3 km. The road
  (`crossing`, 4.6 km) runs along its spine from the hometown in the east to the City of Magic in the west.
- **Relief.** The ground is a soft noise of low swells over a 19–40 m base with fourteen round Gaussian mounds of
  76–218 m (the web's `ridge()` bumps). 51 % of the land slopes 5–15°, 14 % is flatter, only 3.7 % is steeper than
  45°. 3.1 % of the land rises above 100 m: 58 % of that is the cluster of horns behind the city, the rest the tops
  of the domes. Away from the city every high point is the same rounded dome; nothing has a silhouette.
- **No skyline.** From the farewell hill, the trial-lake crossing, the moor road and the standing stones the horizon is
  a flat line of tree crowns. The only landmark that orients the traveller is the city's horn cluster, and only in the
  last kilometre. The 12 vistas show it frame after frame (`.tmp/map/vistas_before.jpg`).
- **The northern range was never built.** The web data names it (霜见岳, `MOUNTAIN` at (−20, −540), its summit shrine
  at h 176), the web's terrain shader has a mountain mask for snow on ledges, but the height there is 42 m. The
  whole north half of the island (z < −500) is an empty rolling field with a few farms and two mounds.
- **Coasts.** Every coast is the same 90 m grass ramp from +46 m to −17 m (`naturalHeightAt`'s coast smoothstep): no
  cliffs, headlands, stacks, coves or beaches with a shape, so the sea never frames anything.
- **Water.** All water is at sea level: the two brooks are 55 m-wide troughs at −2.4 m, the lake is a flooded dip. No
  falls, no rapids, no water at height (the two rock pools aside).
- **Reveals.** The road never climbs to a crest that opens a view; the ground undulates too gently to hide anything.
  The one designed reveal is chapter two's gorge on the western pass (the story layer's `ep2_stage.gd`: banded stacks
  26–46 m and a lookout spur toward the city), which is built only within 300 m of the pass, so it is not part of the
  skyline either.
- **Density.** Small things are well spread already (56 landmark sites from the web, 48 stray stars, 17 puzzles, 23
  camps, 31 ring gates, 14 chests). Along the 4.6 km road, half of it has nothing within 60 m and 14 % nothing within
  120 m; the long empty stretches are the trial lake's south shore (608 m), the west road from (−624, −276) to
  (−1010, −228) (390 m) and the city road from (−1400, −343) to (−1680, −333) (289 m).
- **Biomes.** Meadow, broadleaf woods with autumn accents, dark conifers and the flower sea are there and work.
  Pale rock, snow and water at height are missing, so no view has the full contrast range.

## 2. Principles

Our own summary of what open-world level-design analyses and the classical garden-design canon agree on, written as
rules we can check against a render.

1. **A wonder per region.** Each region owns one thing larger than life that reads as a silhouette from two
   kilometres: a peak, a tower field, a table mountain, a cliff line. It names the region without a label and tells the
   traveller where she is. Wonders differ in kind, so two never read alike from afar.
2. **Hide, then reveal (障景 → 豁然开朗).** The path first narrows or climbs (a wood, a cleft, a rise), the wonder is
   hidden or only its tip shows, then the ground drops away and the whole of it opens at once, framed (框景). Every
   wonder gets one designed reveal point on foot and one on the broom.
3. **Verticality.** Height differences make choices: climb or go round, fly over or through. Prefer flat tops with
   sheer sides (mesas, towers, cliff tops) over round domes: a flat top is a destination, a sheer side is a silhouette,
   a round dome is neither.
4. **Something every 60–120 m.** Along routes a small thing worth a look: a lone tree on a knoll, a ruin, a shrine, a
   camp, a puzzle, a colour accent. Big wonders pull from afar; small things pace the walk.
5. **Water composes.** Falls mark edges and give sound and motion; a lake doubles what stands round it; stacks and
   arches turn a coast into a picture; shallows give the turquoise band.
6. **Contrast inside one view.** Meadow green, dark conifers, autumn red-gold, pale rock, snow and sea in the same
   frame. Pale rock and snow are what we lack.
7. **Lead the eye.** Roads, tree lines and valleys point at the next wonder (借景: borrow the far view into the near
   frame); warm accents (autumn crowns, lanterns) sit where we want the eye to land.
8. **The broom changes the scale.** On the broom (cruise 15 m/s, ceiling 300 m) the island crosses in five minutes, so
   wonders must also work from above and from inside: towers to weave between, a peak to circle, falls to fly through,
   a mist to dive into.

The magic follows the real logic: we start from the most beautiful real place with that landform, keep its geology
and ecology, then add one magical turn that the place could plausibly have.

## 3. Real places studied

| Landform | Place | What we borrow | Why |
|---|---|---|---|
| Spire crown | Sassolungo / Langkofel group and the Five-Finger peak (Dolomites) | pale dolomite fins rising sheer from a meadow plinth, scree cones at their feet, snow lying on ledges | the most legible mountain silhouette there is: a row of fingers reads at 2 km |
| Alpine apron | Alpe di Siusi (Dolomites) | wide green pedestal meadow, larch and stone-pine belt up to the walls, hay huts | the walkable approach and the place to land the broom |
| Hanging valley | Lauterbrunnen falls (Swiss Alps) | a fall dropping off a hanging cirque into a tarn below the wall | water at height, sound and motion on a rock face |
| Tower karst | Zhangjiajie (Wulingyuan, Hunan) | slender quartz-sandstone pillars 100–200 m, vertical joints, pines on every top, valleys filled with cloud | the broom's playground: weave, perch, dive into the mist |
| Drowned karst | Ha Long Bay (Vietnam) | towers rising straight out of sea water in a sheltered bay | why our pillars stand in water: a karst valley drowned by the sea |
| Table mountain | Roraima and Kukenán tepuis (Venezuela), Table Mountain (Cape Town) | a flat-topped sandstone block with sheer walls, ribbon falls off its rim, the cloud "tablecloth" spilling over the edge | turns a round mound into a silhouette and a destination; the spilling cloud links it to the mist bay |
| Bedded sea cliffs | Cliffs of Moher (Clare) | horizontal shale and sandstone beds, grass to the very edge, stacks standing off the wall | a coast that frames the sea; the terrain shader's 5.5 m beds already match |
| Chalk arch | Étretat (Normandy), Durdle Door (Dorset) | a buttress the sea has cut through, a needle stack beside it | the one shape a heightfield cannot make, and the most photographed coast form |
| Cliff fall | Múlafossur (Vágar, Faroe) | a stream that runs across the cliff-top meadow and drops straight into the sea | gives the cliffs motion and a reason to walk to the edge |
| Lone tree | the lone trees of Biei (Hokkaido), Miharu Takizakura (Fukushima) | one great tree on a bare knoll, nothing near it | a landmark at walking scale; marks the first stretch of the journey |

The magic on top: the Frostwatch's wind shrine (the data's 风祠) keeps snow on the fins all year; two small islands float
over the pillar bay, held up by an old spell, and their springs pour down into the bay, which is why its mist never
lifts (real logic: spray from a fall makes mist; here the falls never stop).

## 4. Ranked changes

Coordinates are metres, +x east, +z south (north is −z). Effort: S < 1 day, M 1–2 days, L 3+ days of agent work.
Perf is the extra cost on the high tier when the thing is in view.

### ★1 霜见岳 Frostwatch — the heartland peak
- **Where:** pedestal centred (70, −790), 660 × 540 m; fins along (−62, −842) → (216, −716); summit (50, −790) at 273 m.
- **What:** the northern range the data always named: a meadow and pine pedestal to ~105 m, a plinth wall to ~150 m,
  six pale fins 230–273 m across the chain (snow on ledges above 190 m), scree aprons, a hanging cirque on the south
  face whose 85 m fall drops into a tarn at 91 m.
- **Why:** principles 1, 3, 6. It is the skyline for the whole middle of the island: 24° above the standing stones
  (480 m), 6° over the horizon from the farewell hill (2.2 km), the eastern skyline of the City of Magic (2.2 km).
  Reveal on foot: the bench-northwood path leaves the wood and the fins fill the sky; on the broom: circle the crown,
  fly through the notches between the fins. From the east end it is a small pale crown on the horizon behind the
  tepui (sketch from the farewell hill): the east gets its own wonders (★3, ★2).
- **Touches:** terrain patch (heights, data texture, colliders, physics); terrain shader: snow above the snow line on
  ledges (the stratified rock already shows on steep ground); flora: re-ground or drop the instances on the patch,
  add pines on the pedestal belt; water: the tarn as a pool body; one fall ribbon; the mountain mask moved to the new
  centre.
- **Story / quest risk:** low. Kept exactly as baked: tor north and its puzzle, the bench, the wind-altar anchor and the
  `rikka` camp at (−20, −530), the crag falls and their puzzle at (−300, −760) (protected discs, §5).
- **Perf:** terrain only (same tile count); ~3 k pine instances in the existing blocks; one fall: ≤ 0.3 ms.
- **Effort:** M (after the patch layer, which it shares).

### ★2 云海石林 the Pillar Bay — towers in a sea of mist
- **Where:** the empty north coast, bay centred (955, −1000), about 700 × 450 m, open to the sea to the north; an arm
  reaches the Moor Tepui's foot at (1262, −705).
- **What:** the land is lowered into a drowned valley (sea water at 0, floor −9 m); 38 slender towers (r 6–18 m,
  40–180 m) in five clusters, each top with grass and one to three trees (a third autumn red); two floating isles at
  150 and 178 m whose falls pour into the bay; a mist layer 0–30 m over the water. The wilds star `pk_farnorth` keeps
  its ground as a small islet.
- **Why:** principles 1, 2, 3, 5, 8: the broom's playground. From the moor road only tower tops peek over the rim;
  crossing the farm-north fields the rim drops and the whole bay opens.
- **Touches:** terrain patch (bay carve); new meshes: towers (procedural, jointed, tops), isles; colliders (cylinders
  per tower drum, tops walkable); mist sheets (new shader, stacked planes with soft depth fade); two fall ribbons;
  flora on tops placed by the same rules as the bake's.
- **Story / quest risk:** none (no story place within 400 m).
- **Perf:** towers ~50–80 k tris near (two LODs, one draw per material); mist 3 planes high / 1 plane low, ~0.4 ms at
  1080p when the bay fills the screen; ≤ 0.8 ms in all.
- **Effort:** L.

### ★3 东原台地 the Moor Tepui
- **Where:** the 115 m mound at (1296, −575): a table top 300 × 185 m at 114.6 m (the peak star `pk_northmoor` keeps its
  spot), walls down to the moor, its north wall straight into the bay's arm.
- **What:** turns the round dome into a sheer-sided table mountain; a 110 m ribbon fall off the north rim into the mist
  of the bay.
- **Why:** principles 1, 3. The first wonder on the journey: from the farewell hill (1 km) and the moor road it is a
  dark block on the right of the road, the Frostwatch fins far behind it, tower tips beyond: three depths in one frame.
  It is also the gatepost of the Pillar Bay.
- **Touches:** terrain patch; one fall ribbon; flora drop on the walls; a rock tint for its walls (dark sandstone, so
  it never reads like the pale Frostwatch behind it: a few tint discs in the terrain shader, also used for the chalky
  south cliffs).
- **Story / quest risk:** low; the ep2 camp (1342, −88) is 490 m south and unchanged.
- **Perf:** one fall; terrain only. **Effort:** S.

### ★4 南崖 the South Cliffs
- **Where:** the south coast from (−1165, 590) to (−800, 640), below the stone crown and south of the crown country.
- **What:** the coastal ramp becomes a meadow plateau at 45–66 m that ends in a bedded sea wall; four stacks 28–55 m;
  one arch (a buttress pierced by the sea) at (−858, 640); a stream from the reed tarn (−1100, 320) across the
  meadow that falls 50 m into the sea at (−1040, 576). The south cove's boathouse keeps its beach notch.
- **Why:** principles 5, 6, 2: walking south from the flower valley the meadow just ends and the sea opens 50 m below;
  from the broom along the coast the arch and stacks frame the stone crown on its hill.
- **Touches:** terrain patch; meshes: arch, stacks (bedded rock in the terrain's rock style); one fall ribbon and a
  stream ribbon; colliders.
- **Story / quest risk:** low–medium: the crown country (chapter three) is 150 m north and untouched; its dawn view
  south gains a cliff line. Checked again with the ep3 suite.
- **Perf:** ~15 k tris, one fall. **Effort:** M.

### 5 the lone waytree
- **Where:** a new 11 m knoll at (1640, −300), south of the trial lake road. **What:** one broadleaf at 3.6× (about 50 m)
  alone on the knoll. **Why:** principle 4 on the longest empty stretch (608 m along the trial lake). **Touches:** a
  small patch, one instance. **Risk:** none. **Perf:** nil. **Effort:** S (can ride along with round 1).

### 6 the lake: islets and shallows
- (120, 400): three small rock islets with single pines, a turquoise shelf at −0.6 … −1.5 m along the north shore, a
  low travertine step where the brook enters. Principle 5. Terrain patch + rocks. Risk low (the lake lantern and the
  ferryman keep their spots). Effort M.

### 7 the lighthouse cape
- (2355, −15): the cape under the lighthouse becomes a 30 m cliff with a stack; the lighthouse keeps its ground.
  Principles 1, 5 at the very start (visible from home). Risk: hometown chapter-one staging within 150 m. Effort M.

### 8 route accents in the measured gaps
- Trial lake south shore, west road (−624 … −1010), city road (−1400 … −1680): per 100 m one small thing (a lone tree
  on a knoll, a broken wall, an autumn grove, a cairn line toward the Frostwatch). Principle 4, 7. Effort S each.

### 9 the pass as a skyline (question for the story layer)
- Chapter two's gorge stacks stand only within 300 m of the pass. Keeping the tallest stacks built at all times (far
  LOD only) would give the west its own skyline mark between the Frostwatch and the city horns. A later round, with
  the story layer (`ep2_stage.gd` is left alone in round 1).

## 5. How round 1 is built

Data → load → draw, nothing written into `assets/world`:

- **Generator** `tools/map/gen-map.mjs` (Node, ~30 s; `--preview=<dir>` also writes the finished heights). It reads the
  baked heights and every gameplay point, and writes `data/map/patch.bin` (what the ground differs from the bake by) and
  `data/map/landforms.json` (towers, arch, bridge, isles, falls, pools, streams, surf, boulders, flora zones, rock tints,
  snow, mist, cloud holes, the summit) and `data/map/snow.bin` (the snow mask). Seeded and deterministic: edit the
  generator, run it, commit all of it. The broad relief of the whole island came later and is laid over what is described
  here: regions.md.
- **Protected ground.** Every story anchor and client place (r 10), cairn (8), puzzle (14), placement (chests, page
  trials, errands 8; camps and foes 22), story walk point (8), camp (22), every non-flora collider of the bake (r + 6)
  and 10 m either side of every road keep their ground; round them the ground changes no faster than a bank stands
  (regions.md, "What stays where it is"). `tests/test_landforms.gd` checks every fixed site and the height of the table
  star.
- **Height patch** `systems/world/map_patch.gd`: at load, before any tile, heightfield or grass reads them, the
  difference goes on the height grid (and the flooded lake's grid) and the data texture's height channel, tile by tile
  on the worker threads; terrain tiles under a landform stay at LOD 2 (8 m) or finer at any distance (the crown and the
  walls keep their shape). Flora instances and trunk colliders in a touched chunk move with the ground, or go where it
  is now rock face (normal y < 0.8), water, or above the tree line (178 m).
- **Landform layer** `systems/world/landforms.gd`, built on a worker thread (~1.3 s, during the load): towers and
  stacks lofted as one surface (a jointed plan of 4–9 faces kept the whole height, wandering vertical joints, flutes,
  beds of varied thickness with the soft ones weathered back, shelves where a slab fell from one side, undercuts under
  overhanging lips, taper, lean, the wave notch; crown spires on the bigger tops); the bridge and the arch swept along
  a path; the floating isles with a lobed plan and an underside hanging in spurs. Two LODs per 160 m group (near to
  560 m), drawn with the terrain material itself (its strata, moss, grass on what faces the sky, snow, tints), one
  trimesh body for the rock. Trees on caps and shelves (tops crowded with pines, a few autumn), the pedestal's
  forest belt, the tepui's top wood, the waytree and the boulders go into the world's instance layout.
- **Water.** `render/falls.gdshader`: ribbons that fray and break into strands past `breakup`, spray puffs, a foam
  disc where the water lands, brooks on the ground, on low a strip of surf round every cliff in the sea. Pools (the
  tarn, the isles' springs) are water bodies.
- **Mist** `render/mist.gdshader`: 2 / 3 / 4 layers (low / med / high) of noise banks, densest at the tower feet (a
  density map from the tower list), open in between so the water shows; thinned near the camera, soft against the
  ground; alpha ≤ 0.38 so it never whitens the frame.
- **Terrain shader**: the Frostwatch's snow from a mask the generator writes (`data/map/snow.bin`, 4 m, 216²): it
  lies on the ground above 196 m where the slope holds it, fills the couloir floors down to the plinth (where snow
  lies longest), and keeps off the pedestal and the meadow; ledges of the landform rock above the line take it too.
  The landforms' rock tints (pale grey dolomite, warm sandstone tepui, chalky cliffs), the
  wave notch and weed line at the sea, beds of varied thickness.
- **Cloud holes.** The fair-weather clouds hang from 320 m up ([sky.md](sky.md)), where the highest rock stands; no thermals
  rise off snow or cool water, so they leave the Frostwatch and the bay open (`mv_map_dry_a/b`, `render/look.gdshaderinc`);
  a wet front closes them with the city's pocket.
- **Solid as drawn.** Every hewn face is in the collider too; only the roots under the isles can be brushed aside.
- **Pause map.** `tools/map/bake.sh` paints the patch and the landforms (rock, trees, falls, brooks, high pools, snow;
  no mist): re-run it after `gen-map.mjs`. `tests/test_map.gd` fails on a bake that does not match `patch.bin`.

What was built (2026-12-10):

| | numbers |
|---|---|
| Frostwatch | pedestal 660 × 540 m; plinth 120–195 m with buttresses and slots; 13 fins 188–276 m round one summit at 308 m (24, −804); 18 couloirs; hanging cirque, its fall 166 → 67 m into the tarn (92, −648); snow mask 2.3 KB; forest belt 66–172 m; meadow above |
| Pillar Bay | drowned valley 3–17 m deep; 70 towers (3 heroes r 21–31 m, 172–218 m; ridges, clusters, 14 needles r 3–6, mid towers, 9 knobs at the mouth); one stone bridge at 74 m; 2 floating isles (150, 178 m) with springs and falls; mist 0–34 m |
| Moor Tepui | table 300 × 185 m at 114.6 m, buttresses, 6 slot gullies, top wood; its fall (an 18 m ribbon) drops 113 m sheer into a plunge gorge of the bay's arm, turned to face the farewell hill |
| South Cliffs | plateau ~52 m, a sea wall with a notch, wave-cut platform 6–28 m, 58 fallen boulders, surf; 5 stacks (ragged plans of 5–8 faces, leaning up to 6 %); an arch; a brook from the reed tarn that falls 51 m into the sea |
| waytree | an 11 m knoll at (1640, −318), one broadleaf at 3.6× |
| cost | patch 0.70 km², 176 k cells; 189 k near tris (high), 923 trees and rocks, 18 water meshes, 16 rock groups, built in ~1.3 s |

Later (not this round): the pass as a skyline (§4.9, the story layer's `ep2_stage.gd`), the lake islets (6), the
lighthouse cape (7), route accents (8).

Checks: `tests/test_landforms.gd` (patch laid, no gameplay point moved, summit, bay, tepui top, data texture, LOD
tiles, landforms built, a tower is solid, pools hold, falls), `test_world` (web heights compared without the patch),
`test_map` (the pause-map bake), the story suites, `test_look`, `test_player`, import; the clip audit; perf.

Measured 2026-12-10 (`--no-map` gives the same build without the patch and the landforms):

- Clip audit over the 49 touched chunks: 118 findings, 0 high without the map; 117, 0 high with it.
- Perf, `tools/perf/run.sh … --perf-views=meadow,bay,frost,cliffs`, one run each, GPU otherwise idle. High:
  primitives +2.4 M (meadow), +3.1 M (bay), +3.0 M (frost), +0.4 M (cliffs), draws +45 to +90, video memory unchanged;
  frame GPU time 153/89/105/99 ms before, 118/92/105/93 ms after (within run-to-run noise). Low: primitives +0.4 M
  (bay), +1.2 M (frost), GPU own time 8.8–10.8 ms after against 8.9–9.8 ms before.

## 6. Round 21: from CG to painted nature

The five landmarks star in the next promo at 4K, where they read as impressive CG rather than nature: rock like
stacked bricks, towers like cylinders, a pale milky bay, a hard flat cliff ring round the Frostwatch, a fall 13 px wide
from the farewell hill, dark cones under the floating isles. Each fix borrows from a real place, then adds the magic.

| | real place | what we took | where |
|---|---|---|---|
| Rock faces | Zhangjiajie quartz sandstone; the Dolomites' walls | big planes with straight edges, bevels knocked off the proud ones, a few open joints that end; planes that run through all the beds (no brick courses), beds of 3–8 m that dip and pinch out, every 30 m or so, at uneven heights and only on its own stretch of the wall, one that stands out as a ledge over a shaded undercut; broad dark stains where water seeps out under a hard bed, paler weathered tops, moss and grass on the ledges; warm light planes against cool shade planes, no photo noise | `render/rock.gdshaderinc` and the rock block of `render/terrain_body.gdshaderinc` ([look.md](look.md) §Rock), per landform `map_tint_style` (seep stains, flint bed, joints, green) from `tools/map/gen-map.mjs` |
| Tower shapes | Zhangjiajie (Wulingyuan) pillars; Ha Long's towers | a plan of 4–8 straight sides, a break on the long ones, deep V joints up the whole wall; beds of varied thickness, each a block with its own setback and its own turn of every corner, so no two faces lie in one plane; real ledges where a slab has fallen, several on a tall wall; column / cone / bottle / needle profiles, crowns split by a cleft, buttresses up one side, fused pairs and triples | `systems/world/landforms.gd` `_tower`, `_turns`, `_levels`, `_ring`, cut into flat faces with split normals by `_hewn` |
| Bay water | Ha Long's sheltered shallows | clear turquoise over the shelves round the feet, deep teal in the channels, a lower mirror so the water keeps its colour against the pale towers; a ring of surf at every foot; mist in distinct banks, cool grey-blue, ~0.3 where all layers stack | `render/water.gdshader` `clear_bay` (landforms.json `clear`), `render/mist.gdshader` |
| Chalk | Étretat | whiter chalk, a ragged bed of dark flint at the head of a tier, few joints, grass to the edge | the cliffs' tint and style |
| Frostwatch foot | Sassolungo and the Sella over the Alpe di Siusi | gullies cut the plinth into buttresses; each runs out on a concave talus fan (pale scree high up, grassed lower, blocks at the toe); a low grassed skirt of old talus the meadow climbs; pines and larches up the gully floors; a moraine-dammed tarn | `gen-map.mjs` (gullies, `coneR` fans, flora zone per gully, boulders); terrain talus per landform (`map_tint.w`) |
| Tepui | Roraima and Kukenán | the darker red-brown sandstone with black algae streaks; the fall in two strands from lips 3 m apart, a sheet most of the way, the cloud of spray a big plunge throws up, dark wet rock behind it; a faint primary rainbow in the spray (40.6–42.4° round the antisolar point, red outside: only with the sun behind the camera) | falls `strands`, `render/falls.gdshader`, terrain `map_wet` |
| Floating isles | the magic: a piece of a tower's cap torn loose | a rounded bowl of stepped beds under the rim (a ledge every ~4.5 m), short spurs below, roots and vines hanging from the rim and the ledges, the spring in a hollow of the grass and its trickle to the lip | `landforms.gd` `_isle`, `_root`, `_trickle` |

Also: the cast gate's `mv_cast_kind` was an instance uniform, and every instanced block paid 16 of the 65 536 global
slots (4 096 at most; the engine warned "Too many instances using shader instance variables", 514 times over the 18
views); it is now a plain uniform on one material per kind (`systems/world/world.gd` `_inst_material`): no warning.

As built (2026-12-10, `tests/test_landforms.gd` numbers unchanged: no shape it measures moved):

| | round 20 | round 21 |
|---|---|---|
| near rock tris (high) | 189 k | 235 k |
| trees and blocks | 923 | 1 473 (gully pines, partners' and buttresses' trees, 32 blocks) |
| water meshes | 18 | 22 (foot surf, the tepui's second strand, the isles' trickles) |
| landform build | ~1.3 s | ~1.5–2.3 s (worker thread, during the load) |
| tepui fall | 18 m ribbon, ~13 px at 1080p from the farewell hill | 30 m in two strands, ~31 px |
| Frostwatch tarn | level 66.7 m under its 73.8 m bed (dry) | dammed, level 88.4 m |

Measured 2026-12-10 (round 20 = the same build at `bc74164`):

- Engine warnings over the 18 compare views: "Too many instances using shader instance variables" 514 → 0.
- Clip audit over the 49 touched chunks: 117 findings, 0 high (round 20: 117, 0 high).
- Perf, `tools/perf/run.sh … --perf-views=bay,frost,cliffs`, one run each; the GPU was 99–100 % busy in every
  window with other processes' work, so frame times are loaded. High: primitives +2.0 M (bay), +1.8 M (frost), ±0
  (cliffs), draws +2 or 3, video memory within 4 MB; frame GPU time 62/97/85 ms before, 61/79/74 ms after; this
  process's own GPU time 17.5/14.7/14.7 → 18.8/18.7/21.5 ms (the rock shading: three face-plane lookups per noise
  and two joint patterns on every rock pixel; the first place to look if high needs it back). Low: own GPU time
  8.9/11.6/9.9 → 10.1/10.6/10.0 ms, primitives +0.4 M (bay), +0.6 M (frost).

## 7. The great walls

A wall of the height grid is one plane from its foot to its crest: two metres a cell draw nothing smaller, so 200 to 670 m
of rock read as an unfinished block. When the world loads, `systems/world/crags.gd` lays a second and a third size of form
against thirteen of them (`WALLS`: the Frostwatch and the rim of its tarn, the chalk coast, the table, the cedar gorge, the
spring's head, the long edge, the mirror lake, the west scarp, the lighthouse bluffs, two heads and the west shore; the
painted downs have none, they are clay and rain rounds clay off), and `systems/world/skerries.gd` puts hewn stacks where the grid had cones in the sea, and the black needles of the Ink Cove. Neither writes any data:
heights in, triangles out, one worker thread a wall. (What stands in the sea and the fire mountain's rim are changed in the
grid itself, before anything reads it: `skerries.gd` `sink()`, `dykes.gd` `wear_rim()`, called by `map_patch.gd`.) A wall lower than 18 m is dressed in a smaller measure.

| | real place | what we took |
|---|---|---|
| Pillars | El Capitan and the Cathedral Rocks (Yosemite), the aiguilles of Chamonix | on the two mountains they end as needles, elsewhere broad and chiselled off; buttresses shoulder to shoulder with gullies between them, each climbing the fall line from break to break; at a break a slab has come off one side and leaves a ledge; the breaks lie in the beds of the mountain, which all dip one way |
| Flakes and ribs | the exfoliating walls of the same valley | sheets that come out of the face higher up; small ribs a third as wide at the foot, so three sizes stand side by side |
| Ledges | Huangshan's pines, the Verdon's terraces | stone along the brink, turf with a torn rim behind it, a few trees together that lean out to the light |
| Scree | the Wastwater Screes (Lake District) | half cones in the gullies, 28 to 34 degrees, flatter towards the toe, painted by the ground they run out on, the largest blocks furthest out: wall and meadow join in a slope |
| Far blocks | the boulder field of the Cinque Torri (Dolomites) | round the two mountains a few great blocks have rolled 26 to 95 m out among the trees, small ones beside them |
| Dykes | the walls that run out from Shiprock (New Mexico) | fifteen fins of dark basalt that run out from the middle of the fire mountain (`systems/world/dykes.gd`), 3 to 7 m thick and up to 21 m high, broken into blocks, breached where a way or a place lies |
| The fire mountain's flanks | the rain gullies of the Koko Crater (Oahu), the lava tongues of the Teide (Tenerife) | fifteen gullies run straight down between ribs, on some ribs a long dark tongue of the last lava; trees hold in the gullies and on the gentle ground below, not on the ribs |
| The fire mountain's rim | the broken rim of the Rano Kau (Rapa Nui) | the eastern horn has fallen in to a long low shoulder with a few teeth, a notch stands open beside the summit: no two horns alike |
| Blocks | any foot of any cliff | heaps of two to five along the feet with gaps between them; along the paths under the Frostwatch stones from a fist to a table on both sides; round its tarn heaps of scree, the large stones in the middle |
| Sea stacks | the Duncansby Stacks and the Old Man of Hoy (Caithness, Orkney) | square-shouldered towers in level beds, a wave-cut foot, turf on the broad heads |

- **They leave free what the island is played on** (`Crags.kept`): 3.5 m either side of every trail's line, the regions' own
  ways, boards, open lines and the slot, every landmark, placement, small place and region spot, footings of old walls, the
  way through under the arch, what one sees a fall over, the stray stars, cairns and
  puzzles, a page's whole arena, and the line a ring course is flown along; nor does rock hang over
  any of it. No pillar stands on a road, a stream or a stair,
  before a fall, in a gully that would swallow it, or past a corner of the wall where nothing is behind it: there a
  narrower one is tried.
- **Nothing grows inside them**: the ground they cover is marked (`map_patch.gd` `under_rock`, 4 m cells), and grass, trees
  and trunks keep off it.
- **Their ledges are no lids**: a brink stands at most 2.6 m and a twentieth of its face's height before the wall, and has
  slumped, here more, there less, so no wall shows a box against the sky.
- **They are solid as drawn**, scree, stacks and every block over half a metre included (`landform_solid`, shapes `crag_*`), so she can stand on a ledge.
- **They wear the ground's own material** ([look.md](look.md) §Rock). The vertex colour says how: r 1, g 1 less what is
  weathered, b 0.5 for hewn rock, 0 for a broken piece that is stone on its upper side too (a ledge's brink), 1 for ground
  (the scree); between two of them the paint tears its own rim; a is the shade in corners and cracks.
- **Two meshes a group of 256 m**, near and far; the far one leaves out cracks, worn edges, ribs and every stone under two
  metres. It takes over at 560 m; round the tarn, where the scree is thousands of small stones, at 300 m, with the stones from
  0.9 m up. In all 1250 pillars, 3600 blocks and 190 k triangles near, cut in a second on the worker threads.

`tests/test_landforms.gd` (`_walls`) sends a ray down on every trail and every kept place, and looks for trunks under rock.
