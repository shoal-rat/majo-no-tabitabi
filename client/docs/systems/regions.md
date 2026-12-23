# The ground of the island: lands, regions, water, coast

The baked island (assets/world, from the web build) had one kind of ground from shore to shore: bumps two metres high every
hundred metres, two brooks as straight ditches 26 m wide, and the same thirty-degree ramp all round the coast. This is the
relief that replaces it. It is data, made by a generator; nothing in `assets/world` changes.

    node tools/map/gen-map.mjs [--preview=<dir>] [--no-relief]     landforms, relief, regions -> data/map/patch.bin,
                                                                   landforms.json, regions.json, snow.bin  (about 25 s)
    node tools/map/gen-lands.mjs                                   what each land is painted and planted with
    node tools/map/gen-banks.mjs                                   how far a river is: gravel, mud, damp ground (4 s)
    node tools/map/gen-trails.mjs [--preview=<file.ppm>]           the footpaths, finger posts, the places' floors (2 s)
    node tools/map/gen-woods.mjs                                   where the trees stand (docs/systems/woods.md)
    tools/map/bake.sh                                              the pause map's picture

Run them in that order after any change; each reads what the one before wrote. All are deterministic.

| file | what it does |
|---|---|
| `tools/map/gen-map.mjs` | the kept places, the round-20 landforms (map-design.md), then `relief()` and `shape()`, the outputs |
| `tools/map/relief.mjs` | the broad relief: the ground of each land, the Long Edge, ponds, brooks, the Mirror Lake, the coast |
| `tools/map/regions.mjs` | nine regions with a landform of their own, and the trails that climb them |
| `tools/map/gen-banks.mjs` | `banks.bin`: the distance to a river (b of the terrain's data texture) where the valleys have moved |
| `tools/map/gen-trails.mjs` | `trails.json`, `trails.bin`: the footpaths, laid over the finished ground |
| `systems/world/map_patch.gd` | lays the patch on the height grid and the data texture at load |

## What stays where it is

Every anchor, place, story point, errand, camp, chest, cairn, puzzle, wind bell, wind post, road (10 m either side) and
every collider of a structure keeps its ground to the centimetre, and so do the rice banks and the crop plots by the coast. Round it the ground may only change as fast as a bank
stands: at most 0.24 d + 0.0065 d² metres at d metres from it. The distance is made uneven and blurred, or each kept
place would stand on a round plinth. Three things do not hold the ground: flight rings (they hang in the air; `rings` in
the generator lists them, the ground may sink under one but must not rise into it), the hilltop stars (`pk_*`, they take the
ground's height when they are built) and the anchor `lake_lantern`, which nothing uses and which now lies in the lake.

## The lands

`data/map/lands.json` says whose ground a place is (twenty lands with uneven borders). `FORM` in `relief.mjs` says how each
is built: how much of the old bumps it keeps, its long swells, how hard running water works on it, and one habit of its own.

| land | ground | learned from |
|---|---|---|
| home | quiet meadow, low swells | |
| heather | moor with five broad domes, each to carry a tor | Dartmoor |
| hay | swells of 11 m, 430 m long, almost no small bumps | Biei, Furano, Val d'Orcia |
| steppe | waves 11 m high, 250 m apart, three times as long as wide | the Palouse, Mongolia |
| lakeside | old shorelines one above the other, a lake in the middle | |
| alpine | the bake's own relief, steeper, with ribs and cut valleys | |
| birch | drumlins 13 m high, all pointing one way, kettle ponds between them | Clew Bay |
| pass | ribs of rock 11 m high | |
| avenue | a river terrace with a 7 m step | |
| deepwood | steep small valleys | |
| vale | dry combes cut into chalk downs | the South Downs |

Valleys are cut by a small erosion model (stream power with a threshold of drained area, creep on the ridges) on an 8 m
grid and laid back on the 2 m grid with a cubic B-spline, so smooth ground stays smooth.

- **The Long Edge**: a cuesta across the middle of the island, x about 505 to 640, z -650 to 260: a green slope 340 m long
  that ends in a wall 36 to 60 m high over the steppe, with buttresses, gullies and a ledge; the main road goes through a
  gap in it.
- **Ponds**: eighteen, each in the nearest hollow with room: kettles in the birch land, tarns on the moor, a salt pan on the
  steppe, farm ponds, dew ponds on the downs. Rows of `landforms.json` `pools` with `pond: true`, so they are water bodies.

## Water

- **East brook**: rises in a blue spring under a rock at (1420, 530), wanders over a flood plain up to 120 m wide with gravel
  inside its bends, cut banks outside and wet old arms, rests in the Mirror Lake and leaves through a green valley to the
  south coast. The plain narrows where a bridge, a ford or a house stands by the water.
- **镜湖, the Mirror Lake** (160, 402): 470 m long, 200 m wide, to 9.5 m deep, right under the Frostwatch: from the south shore
  the peak stands in it upside down. Meadow and gravel on the north side, a steep wooded shore on the south, a headland with
  the old cairn, one isle at (214, 392). It lies in the sea's plane, so it needs no water body of its own and the planar
  mirror works on it. (Lake Kawaguchi, Lake Matheson, Bled.)
- **West brook**: from (-455, -532) through the Hollow Cedars' gorge to the sea at Cedar Cove.

- **The great fall** of the table mountain drops 674 m into a plunge gorge under its east rim, 6 m deep, that the sea
  reaches through the Pillar Bay's arm.

`regions.json` `rivers` holds the new courses as [x, z, half width].

## The coast

A new shoreline, 11 km long, in stretches of 200 to 500 m: cliffs with fallen boulders at their feet, beaches with a dune
line and a shelf 95 m wide, wave-cut rock platforms with pools, green slopes. Eight coves (home, lighthouse, west, cedar,
silver, blossom, amber, downs) and four green heads; skerries off the cliffs. Within 96 m of the map's edge the sea is deep,
so no shelf ends in a line.

## The nine regions

`regions.json` `regions` lists for each its centre, radius, water levels, trails, and named spots with their height: the
places for landmarks, small scenes and activities.

| region | centre | landform | learned from |
|---|---|---|---|
| 烬冠 cinder_crown | (-1680, -1292) | a volcano broken open to the sea, 302 m, three wells of coloured water in benched craters, radial gullies | Kelimutu, Okama, Stromboli |
| 空杉谷 hollow_cedars | (-820, -960) | a gorge of throats and fern rooms, two drops with a ledge, walls 40 to 75 m, a fallen cedar over the narrowest place | Yakushima, Takachiho, the Hoh |
| 碎星冰湖 calf_water | (6, -1330) | a glacier's snout, a lagoon, a black bar torn open by the tide | Jokulsarlon, Diamond Beach |
| 低音岸 organ_shore | (1900, -860) | basalt columns of 7 m, a stepped causeway, a round hall, a fan of columns 104 m high | Staffa, Giant's Causeway, Studlagil |
| 染丘 painted_downs | (1640, 815) | three banded ridges with rills, a slot canyon, a hill wound like a spool | Zhangye, Painted Hills, Bryce |
| 白梳滩 white_combs | (520, 830) | crescent dunes 15 to 28 m high with rain lagoons, seven fins in the surf | Lençóis Maranhenses |
| 镜滩 glass_flats | (-2020, 330) | a tidal plain with creeks behind a low scarp, islets | Panjin, Uyuni, the Wadden Sea |
| 灯芯泽 lampwick_fen | (-380, 70) | pools at 13.2 m in rows between strings of peat | string bogs of Lapland |
| 天水阶 sky_stair | (-868, 78) | a hill of water terraces, 2.8 m a step, 76 m high | Honghe, Shiroyone Senmaida |

A 2 m grid cannot hold a step narrower than about three cells: its rim turns into a saw blade. So the terraces are not in
the height grid. The hill there is plain and lies one step lower, and `data/map/stair.bin` (zlib of int16 pairs on a 4 m
grid, the row's `cut` says where) gives for every point t, the height the terraces follow (paddy k lies where t is between
k and k + 1 steps, level at k steps), and w, how deep they are cut (0 at the foot, 1000 on the hill). The region's script
builds paddies, banks and walls from it.

## What stands in them

`systems/regions/regions.gd` (system `regions`) owns what is built on this ground. Each region has one script,
`systems/regions/places/<id>.gd`, which extends `place.gd` and has two parts: **far** (the landmark, always in the world,
seen from other lands) and **near** (small places, props, paths; built on a worker thread when she comes within 300 m of
the region's edge, freed at 460 m). `sky_stair.gd` is the one to copy from.

    var R = G.sys("regions")
    R.at(x, z)       the region whose ground it is, "" outside        R.share(id)   how much she stands in it, 0..1, eased
    R.place(id)      its script                                       R.state(id)   what is saved for it: {seen, done, …}
    events: region:arrive {id, first} · region:done {id}

| in a place script | use |
|---|---|
| `part(name, {from, to, finish, shadow})` | a kit (`systems/world/wonder_mesh.gd`): one mesh, one draw, filled in world coordinates |
| `surface(name, arrays, {…})`, `sow(name, mesh, rows, {to, cell})` | ready-made arrays; many copies of a small mesh in cells |
| `Forms` (`forms.gd`) | hut, steps, bench, parasol, path_lamp, signpost, punt, stepping stones, and the colours they share |
| `solid…`, `solid_faces` | collision; large surfaces are cut and prepared on the worker thread, set in one a frame |
| `pool(x, z, r, level)` | still water at its own height |
| `hotspot(pos, radius, prompt, call)` | something to press the interact key at |
| `guests(kind, spots, from, to)` | small life that belongs here: cranes, dragonflies, frogs, glowmoths, gulls … by the clock |
| `state()`, `done()` | the save's row; done() tells the quest and reward layer once |

Finishes for kit pieces beside the ones in `render/ornament.gdshader`: 22 straw thatch (`render/thatch.gdshaderinc`), 30 dry
stone (`render/drystone.gdshaderinc`), 31 a painted board under a roof, with a little light of its own. Budget: at most 6 draws and 60 k triangles from afar, 20 draws and 150 k triangles
near (the sown plants beside that, each cell one draw within 60 m).

`data/regions.json` is written by hand: for each region `air` (fog, tint), `ways` (lines the woods keep open) and `trees`
([x, z, species, height]) that belong to its places; `tools/map/gen-woods.mjs` reads the last two. Names and lines of text are
in `data/locales_client/regions.json` under `regions.name.<id>`, `regions.sub.<id>`, `regions.<id>.*`.

### Smaller places

A row of `data/regions.json` with `site: [x, z]` and `r` is a small place that lives by the same rules: its own script, a far
and a near part, `near` metres at which the near part is built, `named: true` if it greets her as a region does. A row whose
id is one of the map's coves (`regions.json` `coves`) takes its place, size and direction from there unless it gives its own.
`trails` are its last steps, `clear` its floors ([x, z, r], nothing grows on them).

| place | what stands there | what one does there | learned from |
|---|---|---|---|
| 镜湖 mirror_lake | an isle with a small shrine, a boathouse, a jetty, lotus | skip flat stones so that they ring five glass bells | Kawaguchi, Matheson, Bled |
| 听雨桥 rain_bridge | an 88 m covered bridge on three piers over the east brook | seven painted boards under its roof: a meeting one way, a coming home the other; walk both | the wind-and-rain bridges of the Dong, the Kapellbrücke |
| 结绳桥 gorge_bridge | a hanging bridge of plaited grass, 60 m over the west brook's gorge | tie a thread to the knot in the middle; it is there on later days, a little paler | Q'eswachaka |
| 渔船湾 home_cove | a shed, nets, three boats left high by a spring tide | blow them down their rollers to the sea | Beer, Étretat |
| 潮池湾 lighthouse_cove | five rock basins with what lives in them | find a shell for a hermit crab that lives in a thimble | Botanical Beach, Yaquina Head |
| 玻璃湾 west_cove | the ruin of a bottle works, a window frame on the sand | gather six pieces of sea glass; the evening sun lays them out in colours | Seaham, the glass cone at Catcliffe |
| 漂木湾 cedar_cove | silver trunks, a windbreak | set seven stones one on the other, letting go at the right moment | Rialto Beach, Ruby Beach |
| 海豹滩 silver_cove | six seals and an old one on watch | come close while it is not looking, sit down, keep still | Blakeney Point, the Farne Islands |
| 落花湾 blossom_cove | old cherries over the water | write a line in the sand; half a day later there is an answer, three times | Kaizu-Osaki on Lake Biwa |
| 琥珀湾 amber_cove | groynes, brushwood fences, the amber fishers' nets | when the sun is low, find four pieces by their flash and blow the sand off | the Curonian Spit, Jantarny |
| 彩沙湾 downs_cove | five fans of coloured sand, a stall with bottles | fill a bottle in layers of her own choice; the last five stay on the plank | Alum Bay |

The coves' scripts extend `shore.gd`: `measure()` finds the water's edge between the headlands, `beach(u, v)` is a spot on it
(u -1 to 1 along the water, v metres inland), `lie()` the slope as a basis, `wrack()` what the tide leaves in its two lines,
`cast_of()` reads a spell of hers. `forms.gd` has the pieces they share: boulders cut by planes, drift trunks, rock basins,
skiffs, nets, walkways, sea creatures.

**天水阶, the Sky Stair.** Five wheels, 24 to 36 m across, lift the brook hub to foot to a pool at the top; from there it
comes down through twenty-six rows of paddies. `terraces.gd` turns `stair.bin` into paddies, banks and walls (far: every other
cell, near: all of them, in four quarters), `render/paddy.gdshader` paints them: the sky in still water (from the water
system's sky probe), cat's paws, stars and the evening star at night, rows of rice and irises, red water fern, dry-stone walls
under hanging turf. `height_at` gives the paddy's floor there, so whoever asks for the ground gets the terrace. On the long
stair stand five sluices, one to a course of five rows; each turns its own course and its neighbours from empty to full or
back. When all five are full the whole hill is one mirror, and stays so.

## Footpaths

`gen-trails.mjs` lays 25 km of footpaths between landmarks, the regions' spots and the coves: `NET` lists the chains of stops,
each leg is the cheapest way over the 2 m ground (slope costs its square, a steep flank much more, an older path or the road
less), so paths join and part as real ones do. They cross water only at `LINKS`. `trails.bin` holds the distance to a path for
every texel near one; `systems/world/trails.gd` writes it into the terrain's data texture at load (after the banks and the
brooks), so the ground is worn there and no grass or tree stands on it. The places' floors go the same way.

`systems/regions/paths.gd` furnishes them: where paths part a finger post says what lies which way, by the nearest named place
that each branch leads to and how many paces it is (`trails.json` `signs`, worked out over the whole net); where a path climbs
more than 0.42 it has stone steps. `trails.lines` is there for the chart, `trails.nearest(p)` for whatever wants to stand
beside a path.

## Walls

After the regions, `walls()` in `relief.mjs` goes over every steep place that was moved: no wall is steeper than 4.4 : 1
(only tops give way), its crest is rounded, and steep contour lines and shores are combed straight, or they would show the
grid's steps as teeth. The organ shore's columns are meant to be steps and are left out; the painted downs keep most of
their rills.

## What lies on the ground

Trees, stones and small plants are set down on the new ground when their chunk loads (`ground_block`, `ground_cyl`). The
crop plots are baked meshes that lie on the ground: `drape()` moves each corner with it and leaves out what would hang on a
cliff.

## The patch file

`data/map/patch.bin` is the difference from the baked grid (2561², 2 m) in tiles of 64 x 64 cells, zlib-compressed. First a
head of four bytes for every tile (column, row, unit in cm, 0), then for every tile 64 x 64 little-endian int16, row = z, in
units, each stored as its difference from left + up - up-left. `landforms.json` `patch` holds the number of tiles and bytes.
`map_patch.gd` decodes the tiles on the worker threads (about 0.13 s for 750 tiles with the data texture) and keeps the
deltas, so `delta_at(x, z)` is one lookup; later edits of the ground (town terraces, brooks, stone roads) go through
`register_region` into the same tiles. Tools read the finished ground with `patchedHeights()` from `relief.mjs`.

## Tests

`tests/test_relief.gd` (the lake, the gorge, the Edge, the brooks, the coves, the regions, the crop plots, the roads), `tests/test_landforms.gd`
(every fixed place keeps its ground), `tests/test_woods.gd` (no plant stands in water or on a cliff), `tests/test_map.gd` (the
map's picture belongs to this patch), `tests/test_regions.gd` (every region has its name, its place builds and is freed
without a trace, the terraces cover their ground, the sluices can be solved, every small place's activity can be done),
`tests/test_trails.gd` (paths stay dry, off cliffs, hang together with the road, every board has a name).
