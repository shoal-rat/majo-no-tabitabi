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
    python3 tools/map/gen-boughs.py                                trees whose boughs hang across a footpath: left out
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

- **墨蓝泉, the Ink Spring** (1412, 528): the brook's source, a well 30 m deep under a rock wall. It lies in the sea's plane like
  the lake; the drowned stair in it is lit from below by its own lamps.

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
| 碎星冰湖 calf_water | (6, -1330) | a glacier's snout 25 to 40 m high, a lagoon, a black bar torn open by the tide | Jokulsarlon and its Diamond Beach, the ice bridge of Perito Moreno, the Bossons glacier, the ice harvest of northern lakes |
| 低音岸 organ_shore | (1900, -860) | a cliff of basalt columns 40 to 60 m high, a causeway of their stumps, a round hall in the sea, a fan of columns 104 m high | Staffa, Giant's Causeway, Svartifoss, the fan at Yangnam, the Sea Organ of Zadar |
| 染丘 painted_downs | (1640, 815) | three banded ridges with rills, a slot canyon, a hill wound like a spool | Zhangye, Painted Hills, Bryce |
| 白梳滩 white_combs | (520, 830) | crescent dunes 15 to 28 m high with rain lagoons, seven fins in the surf, a hamlet half under the sand | Lençóis Maranhenses, Tottori, Porto Katsiki, Skagen |
| 镜滩 glass_flats | (-2020, 330) | salt flats at the water's own height behind a low scarp: level pans a hand deep, creeks, lawns of glasswort, a steep pine islet of 25 m | the red beach of Panjin, the Salar de Uyuni, Miyajihama at Fukutsu, the sea-bed road of Nagabeta, Matsushima |
| 灯芯泽 lampwick_fen | (-348, 62) | rings of long pools at 13.2 m round a tarn, strings of peat between them, islets with single pines | the raised bogs of Männikjärve and Endla, the Flow Country, Oze |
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
    events: region:arrive {id, first} · region:done {id, pay}

| in a place script | use |
|---|---|
| `part(name, {from, to, finish, shadow})` | a kit (`systems/world/wonder_mesh.gd`): one mesh, one draw, filled in world coordinates |
| `surface(name, arrays, {…})` | ready-made arrays |
| `sow(name, mesh, rows, {to, cell, lite, fine})` | many copies of a small mesh, in cells of `cell` m; a cell stands in the world only while the eye is within `to` + 24 m of it (`open_cells`, asked every 0.2 s). `lite`: a plainer mesh that takes over beyond `fine` m, at that very distance: a margin on both sides of the border would keep both away from whoever arrives inside it (the engine asks more of an instance that is not shown yet). `show_sown(name, shown)` lights or hides them by the hour |
| `Forms` (`forms.gd`) | hut, steps, bench, parasol, path_lamp, signpost, punt, stepping stones, and the colours they share |
| `Talus` (`talus.gd`) | what has fallen from a wall: a slope along its foot that covers the tents where a cliff drops a whole step of the 2 m height grid; it takes a line before the wall, follows the foot by itself, sinks into the ground where the wall leaps back or forth (none hangs across a bend), and says where the foot runs (`feet`) for blocks and ferns. `stone`: its upper edge lies uneven and grows turf in patches; clay (the Slot, the Blue Spring) keeps one line and grows none |
| `solid…`, `solid_hull`, `solid_faces`, `solid_roof` | collision of the near part (`solid_hull` takes the corners of one block, `solid_faces` triangles, `solid_roof` the measures of `Forms.roof_on`: a hut's roof is solid only when the place asks for it), asked for in `near()` (set in one a frame) or `wake()`; not in `far()`, which nobody touches |
| `pool(x, z, r, level)` | still water at its own height |
| `hotspot(pos, radius, prompt, call)` | something to press the interact key at |
| `guests(kind, spots, from, to)` | small life that belongs here: cranes, dragonflies, frogs, glowmoths, gulls … by the clock |
| `state()`, `done()` | the save's row; done() is the end of the place's own task, once: it pays her (`regions.gd PAY`: 40 for a shaped land, 20 for a site with a name, 6 for a small thing beside a path; `pay` in the row for another sum) and sends `region:done {id, pay}` |
| `numbers(key)` | a list of indices in that row (found, fitted, gone out), as ints also after a load |
| `today()`, `clock()` | the number of the game day, the shops' own count, and the seconds so far: waited hours are in both |
| `begin()` | runs at every approach and after a load, so it reads what `state()` says and resets nothing she has in hand |

Finishes for kit pieces beside the ones in `render/ornament.gdshader`: 22 straw thatch (`render/thatch.gdshaderinc`), 30 dry
stone (`render/drystone.gdshaderinc`), 31 a painted board under a roof, with a little light of its own. Sawn wood is 9
(`WOOD`): every `block` and `beam` of it tells the shader where along and across the board a point lies, so the grain runs the
long way of each and no two are of one piece; a surface made with `face` gets the same from `grain()`. Budget: at most 6 draws and 60 k triangles from afar,
20 single meshes and 170 k triangles near, 250 k with all that is sown round her (the Sky Stair's rice: 400 k).

`far()` and `near()` run on a worker thread while tests and captures wait for it on the main thread. So they must not `load()`
anything and must not ask a mesh for its arrays (`get_mesh_arrays` of a SphereMesh, `surface_get_arrays`): both wait for the main
thread, and the two stand still for good. Load in `make_materials()`; `orb()` and `band()` make small round shapes,
`tube(r, high, sides)` a round wall, `sheet(frame, size)` one square with its UV, `mist_sheets(mid, wide, ups, few)` the layers
`render/fen_mist.gdshader` lies on; `normal_at(x, z)` tells how the ground leans and `lying(n, yaw)` lays a thing down on it.

`data/regions.json` is written by hand: for each region `air`, `ways` (lines the woods keep open) and `trees`
([x, z, species, height]) that belong to its places; `tools/map/gen-woods.mjs` reads the last two. `air` is `fog`, how many times
as thick as the country's (Sky Stair 0.7, Cinder Crown 1.4, Lampwick Fen 1.5, Hollow Cedars 1.3), and `tint`, its colour against
the country's: `R.breath` follows her into it within some seconds and `systems/sky` lays it on the haze and the ground mist. Names and lines of text are
in `data/locales_client/regions.json` under `regions.name.<id>`, `regions.sub.<id>`, `regions.<id>.*`.

**天水阶, the Sky Stair.** Five wheels, 24 to 36 m across, lift the brook hub to foot to a pool at the top; from there it
comes down through twenty-six rows of paddies. `terraces.gd` turns `stair.bin` into paddies, banks and walls (far: every other
cell, near: all of them, in four quarters), `render/paddy.gdshader` paints them: the sky in still water (from the water
system's sky probe), cat's paws, stars and the evening star at night, rows of rice and irises, red water fern, dry-stone walls
under hanging turf. `height_at` gives the paddy's floor there, so whoever asks for the ground gets the terrace. On the long
stair stand five sluices, one to a course of five rows; each turns its own course and its neighbours from empty to full or
back. When all five are full the whole hill is one mirror, and stays so. The country's footpaths run on over the paddies on
dams (`_lay_dams()`): slabs between two strips of turf, faced with field stones, a hand over the highest bank they cross; to the
next row they climb by steps that begin in good time (0.62 rise over run). They go round the turf isles, end at the tea bench's
lawn, and where two meet they have one height; at both ends they come down to the footpath they are part of. Their
steps cost a walker 3 to 4 % of the road's time. No rice, spill or bank grass stands in their way.

**灯芯泽, the Lampwick Fen.** Eleven rushes 28 to 46 m tall stand in the tarn in the middle (`giant_rush.gd`,
`render/lamp_rush.gdshader`); the pith of a rush was a lamp's wick once, and after dark five of them burn with a cold flame
(`render/cold_flame.gdshader`). Five lights went astray on the bog, and each wants to be won in its own way: one is shy and
comes only to somebody who stands still, one plays and leads round in rings, one sleeps under a lily and wants to be woken
gently, one is afraid of the water, one is caught in a whirl of reeds and wants the wind stilled. What is won follows her
home to its rush. The water is one sheet for all pools (`water.add_sheet`: a byte a cell says where it is wet); its mask is
flooded from the ground, so no edge ever hangs in the air. Boards on sleepers cross from shore to shore as in Oze, with a
spur to a raft hut where three frogs lodge; nine frogs in three places know one line each and all of them together the tune of
the holed stones (`frog_song.gd`). At the western gate a frog in office asks a toll: one thing she has seen on her way, told.
A blue mist lies in the hollows, thin by day, thick before sunrise, by night and under cloud (`render/fen_mist.gdshader`).

**烬冠, the Cinder Crown.** Three wells of mineral water stand in the broken summit at 118, 146 and 156 m
(`render/mineral_lake.gdshader`: turbid colour, crusts of sulphur along the shore, a patch that boils) and over the crown a
column of steam 300 m high that everybody on the island can see (`steam.gd`, `render/steam_puff.gdshader`: it comes in breaths, each
wider and thicker than the pause after it, wanders on its way up and dries up at its head: gaps open, wisps are left). A cast of hers
colours the well it goes into, each element in its own colour, spreading from where it struck; the column takes the mean of
the three. On the rim hangs a dyer's rack with three stamped cloths: orders for the colour of the evening steam. Whoever
gives the mountain that colour and lets it stand for some breaths has filled the order, and far away a bell answers.

**空杉谷, the Hollow Cedars.** A wood of giants (`gen-woods.mjs` `giants`: 40 to 61 m) on both sides of the west brook's gorge.
In the moss of the boulders in its water lives a light (`places/hollow_cedars.gd`). Touched at the first stone, where the
cedar path comes down to the gorge's mouth, it comes with her for 22 seconds; every stone takes it in from the path along
either bank (17 m), stays alight (`render/field_stone.gdshader` `lamps`) and gives it back fresh. On foot, along the winding
bank with some wading, it is 8 to 18 s from stone to stone. Faster than 11 m/s the wind eats it: the broom at a stroll has
time to spare, at full speed none. The stones stand 61 m apart in the
brook, then 42 m apart beside the stair that climbs to the Thousand-Ring (`ring_stair` in `gen-trails.mjs`). How far it came is
saved; whoever comes back takes it up at that stone. Brought to the tree, it runs through the rings of the table, climbs the
furrows of the bark (`render/old_wood.gdshader`) and stays there, and from then on the stones glow by night.
**千轮杉, the Thousand-Ring** (`places/thousand_ring.gd`), is 74 m of bole broken off by a storm and 99 m to the tips of the
cedars that have seeded themselves on it. It is one mesh in polar form, `outer(a, y)` and `inner(a, y)`, with the openings cut in
the shader and their throats and lips modelled; the trees on its limbs are the grove's own, hung in the air. Also in the gorge:
at the walls' feet a slope of what has come down (`Talus`) with mossy blocks in heaps and ferns between them (`_foot()`, none
where a path goes up), a fallen cedar that carries her across and can be flown through, roots that arch over the paths, nurse
logs with a row of young trees, shafts of sun that stand where the sun stands (`render/light_shaft.gdshader`), wisps of mist that drift down the brook
(`steam.gd wisps()`, `render/wisp.gdshader`: upright cards, thinner at noon). What is fastened to a trunk asks the tree for its
girth there (`tree_kit.gd girth(species, up, tall)`).

**低音岸, the Organ Shore** (`places/organ_shore.gd`): half a mile of cliff that cooled into columns, and before it a causeway of
their stumps. `columns.gd` makes both out of one irregular honeycomb: every cell has a height of its own, three cells share a
corner, so there are no gaps, and a side is built only where the neighbour is lower. What each cell is follows from where it
lies: at the plateau's edge it is as high as the plateau less what has broken off, before the wall a stump, further out a
terrace 0.46 m over the next, so that she walks everywhere without a jump. The wall's face stands 5.6 m before the edge of the
ground (`DEEP`): from a distance the ground is drawn with 4 m and 8 m triangles, which would look over it. Where that strip lies under a
lawn the columns are as high as the lawn would be there (`_brow()`), so that one looks from the grass over their heads. Six stacks of the
same columns stand in the sea (`STACKS`), and beyond 690 m a honeycomb twice as broad takes the place of all of it. The bands of life on the rock (weed, barnacles, the
black, the orange, the grey, turf) are `render/basalt.gdshader`'s, by height over the sea. A stair of narrower columns runs
from the end of the mill path down through a cleft and along the wall (`column_stair`, 239 m); the ground under it and under
the causeway's walks is an even bank (`trail(..., {fine})` in `regions.mjs`).
In a round bay stand five rows of hollow columns (-3, 2, 4, 7 and 9 semitones, low in the east). Every ten seconds or so the
swell plays a phrase on them; from the islet in the middle she sends it back, a cast towards each row (any element: it is the
air that counts) or a knock at the pipes. Three phrases, three, four and six notes, are the first half of the holed stones' tune;
after that each swell plays one line of the whole of it. **石扇, the Fan** (`Columns.fan`) is the same honeycomb bent round an
arch: columns 45 to 100 m long that stand out from the gate like ribs. A fast pass under it makes it hum. The birds on the
ledges are one MultiMesh; what frightens them is a circle and a time, and `render/seabird.gdshader` flies them out and home.

**染丘, the Painted Downs** (`places/painted_downs.gd`, `places/dye_yard.gd`, `dyes.gd`): ridges of banded clay, their colours
laid on in level beds by the ground's shader, and the Spindle, a hill the wind has wound up like thread, with a ledge that
climbs it in three turns to a bobbin as big as a house. Eight pockets of coloured earth lie about the region (three beside the
ledge, one each by the way, in the Slot, in the cove at its end, on the saddle over the sea and under the first ridge). In
the dyers' yard eight vats stand round a mast, each before its own two bars of cloth, so that the yard lies in the valley like
a flower with eight petals. Everything made of cloth here shares one material (`Dyes.cloth()`, `render/dyed_cloth.gdshader`):
a piece knows which of the eight colours is its own, and `have[i]` says how far that colour has climbed. The sun behind a length
shows through it, brighter between the folds, the ground throws light up on its hem, and a few hang there dyed from other years. Pouring an earth into
its vat therefore dyes the lengths behind it, a ribbon of the mast, every eighth pennant of the line that runs 270 m from the
bobbin down to the yard, and a streamer on the hill. The cloth gives way to her (`her`) and fills with a cast of wind (`gust`).
From the Spindle's foot a course of cloth gates leads the broom through the Slot, out between floats on the sea and up to the
bell on the saddle; the best time is kept, nothing depends on it.
Along both feet of the Slot lies what has come down from its walls (`Talus`): it starts a step before the first of the height
grid's tents, lies over them up to about 3 m, is solid, and leaves a bay where the red earth is dug. The clay has dried into
plates (`tr_crust` in `render/terrain_body.gdshaderinc`), and hewn clods of it lie about, never on steep ground. The cone that stands alone in the neck above
it still wears the stone that kept the rain off it.

**白梳滩, the White Combs** (`places/white_combs.gd`, `places/buried_hamlet.gd`, `places/salt_sledges.gd`, `sand_sail.gd`):
crescent dunes that lie across the island's wind, cream on the long back and rosy in the lee, with ripples the ground's shader
writes (`render/dunes.gdshaderinc`), and rain water at 4.6 m in every hollow that is closed towards the sea (one `add_sheet`;
`wet_cells()` floods the plan from the sea and keeps the rest). On a dune's back stand sledges with a sail at the head of three
courses of nine pairs of ribbon poles, 0.7 to 0.8 km each, that all end in the salt-makers' yard. The sledge takes the reins of
the broom (`broom.reins`): she keeps her riding seat, `sand_sail.gd` moves her. It slides down a slope, the wind at its back
takes it up the next, over a crest it leaves the ground, and what is fast enough skims the water; between two poles the wind
gives it 4 m/s. No tree stands on the courses (`ways` in `data/regions.json`). On average it is slower than the broom's cruise (12 to 13 m/s), so it is no short cut. Best times are kept.
Out in the surf seven white fins stand side by side. The wind leaves them in seven strands (`render/wind_strand.gdshader`: each a
skein of thin threads that begin and end where they like) that
stream out over the sea; a broom that weaves through all six gaps, seaward through one and landward through the next, plaits
them. The plait hangs there until the next day, and the region is hers.
In 沙下村 the dune has walked into the houses. Five heaps of sand (their material is the ground's own) hide a weather vane, a
door, a well, a boat's name board and a hopscotch; a cast of wind or two hands uncover them. Whoever lives behind the attic's
half door knows what each was; when all five have been told of, lamps burn at night in the windows under water.

**碎星冰湖, the Calf Water** (`places/calf_water.gd`, `ice.gd`, `render/{glacier_ice,clear_ice,aurora}.gdshader`,
`render/cold_shore.gdshaderinc`): behind the Frostwatch a glacier comes down to the sea. Snow lies over the black sand: here it
comes down to the wash, there it leaves a broad black beach with the sea's stones in it. Close by it is packed in thin plates that
lie over each other down the wind, with torn rims, and the footpath through it is full of prints (`tr_snow` in
`render/terrain_body.gdshaderinc`, for all snow one can stand on). The generator gives its back
(`ice`, an ellipse the ground's shader paints as firn); the front is built on the outline of that ground: `_trace()` walks out
from the glacier's middle degree by degree, `_wall()` sets hewn blocks along it, none flush with the next, `_arch()` lets
some of them reach 90 m out into the lagoon (`ARCH`: the deck one walks on, the underside one flies under). Where the rock stands
back behind that outline the blocks reach further in, so that nobody looks behind them. Three falls hang frozen on the cliff
(`FALLS`, `_fall()`): the great one comes over the saddle between the two summits and keeps to the gully under it. String beside
string they begin a few metres wide, clear and blue, hang over two or three ledges in a curtain of icicles, go on wider and
whiter behind them and end in a fan on the snow. `ice.gd` makes two kinds of body: `hewn()` cuts a box by planes and gives every face a thin rim
that glows, for what has just broken; `block()` melts the same planes round, for what has been in the water. Old ice is opaque, with cracks and bubbles at three depths
(`glacier_ice`); the pieces on the black sand, the blocks with something in them and the seals' stones are seen through
(`clear_ice`: the finished picture, read back where the bent ray comes out; `milk` clouds it, as in the blocks sawn for the
hut). Four towers stand loose before the front: while she looks on, one falls now and then, and the bergs ride its swell.
What fell into the crevasse at the upper bridge comes out at the front sixty-one years later: an ice cutter has done that sum
in a ledger in the hut on the west shore. Five things drift in clear ice (`FINDS`); a cast of wind or the bow of her broom
pushes them, the current turns them slowly, and within `REACH` of the slip the hook catches them; fire (a cast or the hut's
stove) thaws them on the cradle. One is the post, with a letter of the ice cutter's own, answered a day later. With all five
on the shelf the ice sings the holed stones' tune and there are northern lights on every clear night instead of one in three.

**海豹冰场, the seals' rink** (`places/seal_rink.gd`, `seal.gd`): in the corner the wind does not reach the lagoon freezes over
0.42 m above the sea, and five seals keep a sheet of it swept. Three ends, two stones a side; the camera sets the way, a ring
that runs out and back the weight, a gust along the way carries a stone on as sweeping does. The rival aims for the middle
with an error drawn from a bell curve (about a metre). Its sheet is `glacier_ice` with `still`: snow blown over it in
feathered drifts, long white cracks, scratches. `done()` comes with the first game won; nothing depends on it.

**镜滩, the Glass Flats** (`places/glass_flats.gd`, `silver_tree.gd`, `star_walk.gd`, `render/{silver_bark,mirror_leaf,star_thread}.gdshader`):
a hand of water on level sand, so wide and still that it holds the whole sky, between lawns of crimson glasswort and crusts of
dried salt (`mv_flats` in `render/lands.gdshaderinc`: no surf, no wrack, turf down to the water). In the middle stands the Tree
Below, 74 m of bare silver wood; in the water the same tree is in full leaf and blossom. It is built twice: the bare one is left
out of the water's mirror, the one in leaf and its lamps are on the layer only the mirror draws (`systems/water/mirror.gd`
`SKIP_LAYER`, `BELOW_LAYER`). `silver_tree.gd` grows it from its twigs inwards: their ends lie on a dome and are gathered two by
two, every limb as thick as what it bears.
By night some stars lie down in three of the pans. `star_walk.gd` holds the three figures (a broom, a hat, a goose): each is a
drawing that can be walked in one stroke, every line once, from two of its stars and from no other. A dead end lets the thread
go again line by line; after two of them the stars to begin at wear a ring. A figure that is whole goes back up into the sky and
stays there, and a third of the lamps in the tree below take fire; after the third the tree above wears leaves of light every
night. The hut on stilts keeps the night log that tells of it, a spyglass that names the figure still missing, and a bench on
which one may wait for the dusk (byways `rest_until()`: the hours pass for everything). It is walked, not flown: from the broom no star
answers.

### Smaller places

A row of `data/regions.json` with `site: [x, z]` and `r` is a small place that lives by the same rules: its own script, a far
and a near part, `near` metres at which the near part is built, `named: true` if it greets her as a region does. A row whose
id is one of the map's coves (`regions.json` `coves`) takes its place, size and direction from there unless it gives its own.
`trails` are its last steps, `clear` its floors ([x, z, r], nothing grows on them).

| place | what stands there | what one does there | learned from |
|---|---|---|---|
| 镜湖 mirror_lake | an isle with a small shrine, a boathouse, a jetty, lotus | skip flat stones so that they ring five glass bells (27 to 63 m out); while she holds one, sparks over the water show where it would touch if she let go now | Kawaguchi, Matheson, Bled |
| 听雨桥 rain_bridge | an 88 m covered bridge on three piers over the east brook | seven painted boards under its roof: a meeting one way, a coming home the other; walk both | the wind-and-rain bridges of the Dong, the Kapellbrücke |
| 结绳桥 gorge_bridge | a hanging bridge of plaited grass, 60 m over the west brook's gorge | tie a thread to the knot in the middle; it is there on later days, a little paler | Q'eswachaka |
| 墨蓝泉 blue_spring | the well under its rock, a drowned stair with lamps, a rack of leaf boats | write a letter, set it on a leaf boat and see it down the brook with small gusts to the covered bridge, where a lantern is lit for it; three letters | the Blautopf at Blaubeuren, the great butterburs of Ashoro, lantern floating |
| 渔船湾 home_cove | a shed, nets, three boats left high by a spring tide | blow them down their rollers to the sea | Beer, Étretat |
| 潮池湾 lighthouse_cove | five rock basins with what lives in them | find a shell for a hermit crab that lives in a thimble | Botanical Beach, Yaquina Head |
| 玻璃湾 west_cove | the ruin of a bottle works, a window frame on the sand | gather six pieces of sea glass; the evening sun lays them out in colours | Seaham, the glass cone at Catcliffe |
| 漂木湾 cedar_cove | silver trunks, a windbreak | set seven stones one on the other, letting go at the right moment | Rialto Beach, Ruby Beach |
| 海豹滩 silver_cove | six seals and an old one on watch | come close while it is not looking (a walk is not heard, a sprint is), sit down, keep still | Blakeney Point, the Farne Islands |
| 落花湾 blossom_cove | old cherries over the water | write a line in the sand; half a day later there is an answer, three times | Kaizu-Osaki on Lake Biwa |
| 琥珀湾 amber_cove | groynes, brushwood fences, the amber fishers' nets | when the sun is low, find four pieces by their flash and blow the sand off | the Curonian Spit, Jantarny |
| 彩沙湾 downs_cove | five fans of coloured sand, a stall with bottles | fill a bottle in layers of her own choice; the last five stay on the plank | Alum Bay |
| 暖石汤 warmstone_bath | three basins the warm water has built itself (`basin(…, sinter)` in `forms.gd`: a rim in scalloped steps), a roofed footbath, three capybaras | sit with her feet in the water: a quarter of a minute makes her whole | Baishuitai, the footbaths under Aso |
| 琉璃浪 glass_slope | a tongue of lava that shot off a ledge, curled over and stood still as glass: 68 m from shoulder to lip end, thick and blue in the back, clear in the lip, froth of pumice, tears on threads (`render/wave_glass.gdshader`, opaque: how far light has run in it is baked into UV2) | walk or fly through the barrel: each of its 36 flutes has its note; a gust plays it from end to end, fire wakes the heat it was born with | Lipari, Landmannalaugar |
| 墨湾 ink_cove | black sand between black walls, raked in rings round three stones (`render/raked_sand.gdshader`), cobbles where it goes under the water, a board of nine lines by nine laid out in shell | play five in a row against the crab it belongs to (`five.gd`); a wave clears the board | Reynisfjara, Punaluʻu |
| 千轮杉 thousand_ring | the oldest tree, see the Hollow Cedars above | read the ten rings that tell something; sit on the bracket fungus outside the knot-hole | the Jomon cedar and Wilson's stump on Yakushima, fire-hollowed redwoods |
| 苔泉 moss_spring | a pool under mossy boulders, bamboo pipes, a hollowed stone, a jar buried upside down | pour a ladle of water on the pebbles and hear it drip in the jar: four ladles, four lines of the holed stones' tune (`jar_song.gd`) | the water basins and buried jars of Kyoto's gardens |
| 采石人的小屋 stone_bothy | a turf-roofed house whose gable is laid of short columns with their ends outward; eight splinters of basalt on a beam | strike them: every stroke is the next note of the tune, at her own pace; when the hall is hers the sea gives the line back | the blackhouses of Lewis, Stolpen, the musical stones of Skiddaw |
| 白鸟崖 bird_ledges | a breastwork of columns, a slate with a tally in fives, a bone whistle | blow it, and the whole face of the cliff goes up | Látrabjarg, the Farne Islands |
| 吊床林 hammocks | five giants in a ring, three hammocks between them, one of them ten metres up | lie down and look up to where the crowns close round a piece of sky | |
| 长崖 long_edge | a slab over 35 m of air, a box of paper, a wind sock, three flags in the meadow, half-cut millstones | fold a paper plane and let it go when the sock fills: it flies for real, lifted by the wind that goes up the wall and by the warm air over dark rock further out, where the eagles circle; pass the three flags | Stanage, Curbar and Froggatt Edge |

The coves' scripts extend `shore.gd`: `measure()` finds the water's edge between the headlands, `beach(u, v)` is a spot on it
(u -1 to 1 along the water, v metres inland), `lie()` the slope as a basis, `wrack()` what the tide leaves in its two lines,
`cast_of()` reads a spell of hers. `forms.gd` has the pieces they share: boulders cut by planes, drift trunks, rock basins,
skiffs, nets, walkways, sea creatures, frogs; `hut()` builds a small house, `roof_on()` its roof alone. Dry sand that has drifted over something is `render/soft_sand.gdshader`: a low heap whose
vertex alpha says how much sand lies there, thinning out in grains.

### Waysides

Small things beside the paths and roads: six kinds, four of each, and eight fires. Rows with a `script` and `k` (which of its kind).
They extend `wayside.gd`, greet nobody and stand on no chart. The first time she comes close, and not in the middle of a scene,
a race, a spar or a fight, one line says what she sees
(`regions.<kind>.meet`; the eight fires have one each, `meet.1` to `meet.7`); each can be done once and keeps its state, the
fourth of a kind has a line for all four (`all`).

| kind | what it is | what one does | learned from |
|---|---|---|---|
| kite | a paper kite caught in a tree, a post with a reel | two gusts, or her own hand from the broom, bring it down; put up again it flies from that post for good, seen from afar, with a lamp after dark; a pull on the string makes it loop | the sand swallows of Beijing, Weifang |
| scarecrow | a scarecrow in a wattle-fenced plot, pointing | it turns until its arm points at what the wind took from it; brought back, it bows and points to the next of its brothers | Kamiyama and Nagoro in Shikoku |
| season_door | a door in a field, no house | through it the same view is in another season (`render/season_pane.gdshader` repaints the finished picture); who walks through carries petals, seeds, leaves or snow along for 45 s (`render/carried.gdshader`) | Teshima, folding screens of the four seasons |
| old_sky | a round water in a ring of stones that is a day behind | by day it shows the stars, by night a blue sky (`render/old_sky.gdshader`); a hand in the water brings up one star | the dew ponds of Sussex, the mirror basins of Kyoto |
| hum_stone | a holed stone | a gust through the hole makes it sing one of four lines of a tune (`systems/audio/stone_song.gd`), its carved notes light up in turn; when all four are awake each sings all of it. The holes frame the crater, the table mountain, the western sea and the lake | Mên-an-Tol, the Blowing Stone |
| milestone | an old stone with a face | one question a day, answered truthfully: the nearest place she has not seen, where the next post's paths lead, or its own story. Each has a word for one of the others | the ichirizuka of the Tōkaidō, dōsojin |
| fireside | a shelter under turf, open to a fire with a kettle, a rack of split wood, a striped pennant 5.6 m up | sits down at it ([campfire](campfire.md)); reads what is scratched into the lid; picks glowshrooms after dark at the even ones, sunflower seeds by day at the odd ones, two a day. Eight of them; on her map once she has been near | the laavu of the Finnish hiking paths |

A new one is a row and nothing else, unless it is a new kind. The site has to be even ground (0.9 m in 2 m at most). Keys of a
row beside `site`, `script` and `k`: `yaw`, `trees`, `ways`, `open` (no trunk within so many metres), `glades` (`[x, z, r]`, the same elsewhere), `clear` (a floor:
`[x, z, r]` paved, `[x, z, r, 1]` bare earth), `basin` (a round hollow for a small water, cut by `gen-trails.mjs`), `trails`, and
what its script asks for (`lost`: where the scarecrow's thing lies; `hang`: where the kite hangs, from the foot of its tree).

Stones that stand in the open wear `render/field_stone.gdshader` (`stone()` in `wayside.gd`; `rise()` tells the points how high
above the ground they are): three painted tones, cracks that end, lichens in soft lobes, rain marks, moss where water stays.
Vertex alpha says how rough it is: 1 weathered, 0 worn smooth by hands or feet. The door's pane reads the finished opaque
picture; crowns (alpha to coverage) are not in it yet and stand black there, so the pane paints those itself.

### Cords beside the way

Six rows `chain_*` stand at six landmarks and hold the things of the [chains](wilds.md#chains). Their scripts extend `chain.gd`, which
extends `wayside.gd`: the cord with its knots, what the hand reads there, the step that is lost. Keys beside `site`, `script`
and `yaw` (that of the landmark, so that both have one plan): `cord` (`[x, z, yaw]` in that plan), `bare` (`[[x, z, r, stop], …]`
in that plan: no flower stands within r, and her fire does not run off through the meadow within stop), and `top` and `water`,
two heights that nothing else knows. A script overrides `begun()`, `settle_in()`, `lost(i)` and `finale()`, and calls `hear(on, at)`.

### Tors and rocking stones

Five bare hilltops carry a tor, each with a silhouette of its own that is seen from two valleys away: a castle, a pile that is
widest at the top, a ship's bow, a nest and a sleeper (`logan_1` to `logan_5`, `places/logan.gd`; blocks from
`forms.gd sack()`, solid as the hull of their corners: `solid_hull`). None stands within 20 m of a page's trial. Beside each lies a stone of some fifty tons on one point. A push or a gust sets it rocking and it knocks its
own number, one to five (`logan_knock`); rings on the ground show the count to whoever plays without sound. They wake only in
the order of their numbers, one after the other over as many days as she likes, and a wrong one just goes back to sleep. A
woken one gets a wide ring of flowers for good and counts itself at sunset. Learned from the Logan Rock of Treen and the
Cheesewring in Cornwall, Hound Tor on Dartmoor, Rokkestenen on Bornholm and La Roche Tremblante at Huelgoat.

## Footpaths

`gen-trails.mjs` lays 25 km of footpaths between landmarks, the regions' spots and the coves: `NET` lists the chains of stops,
each leg is the cheapest way over the 2 m ground (slope costs its square, a steep flank much more, an older path or the road
less), so paths join and part as real ones do. They cross water only at `LINKS`; a crossing with a course of its own (the
boards of the fen) has it in `COURSE`, and a place's walk over the wet is its row's `boards`. `trails.bin` holds the distance to a path for
every texel near one; where a path crosses a flank it lies on a bench cut into it (`bench.bin`, [grid cell, cm] pairs that
`trails.gd` hands to `map_patch.gd add_cells`, so the ground is really flat under her feet). The seven towns' terraces
(`systems/world/terraces.gd`, read by `districts()` in `relief.mjs`) are shut to paths: they end at the town's edge.
`systems/world/trails.gd` writes the distances into the terrain's data texture at load (after the banks and the
brooks), so the ground is worn there and no grass or tree stands on it. The places' floors go the same way.

`systems/regions/paths.gd` furnishes them: where paths part a finger post says what lies which way, by the nearest named place
that each branch leads to and how many paces it is (`trails.json` `signs`, worked out over the whole net), its lantern on the
side where no board points; where a path climbs more than 0.42 it has hewn stone slabs for steps (`Forms.tread`). `trails.lines` is there for the chart, `trails.nearest(p)` for whatever wants to stand
beside a path.

## Walls

After the regions, `walls()` in `relief.mjs` goes over every steep place that was moved: no wall is steeper than 4.4 : 1
(only tops give way), its crest is rounded, and steep contour lines and shores are combed straight, or they would show the
grid's steps as teeth. The organ shore's cliff is left out, its columns stand before it; the painted downs keep most of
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
without a trace, all that stands round her keeps to its triangles, what is sown stands only within sight, the terraces cover
their ground, the dams begin and end without an edge, the sluices can be solved, an unsteady hand rings each bell within six
throws, every small place's activity can be done),
`tests/test_waysides.gd` (even ground, cost, each kind can be done and stays done), `tests/test_logan.gd` (the order of the
stones, what a push and a gust do, sunset), `tests/test_long_edge.gd` (how far a plane gets, by the moment and the direction),
`tests/test_lampwick_fen.gd` (the sheet of water ends in the ground everywhere, the boards carry her, each light can be won),
`tests/test_cinder_crown.gd` (the wells, the orders, the bath, the glass, the crab's game),
`tests/test_hollow_cedars.gd` (the steps in the tree, the light's way up the gorge, the jar, the hammocks),
`tests/test_painted_downs.gd` (every earth can be reached, gates with room and a free line between them, a timed ride, a dyed yard),
`tests/test_white_combs.gd` (rain water that does not run out, three courses really sailed, the plait, the five heaps),
`tests/test_calf_water.gd` (the arch bears her and lets a broom through, what drifts stays in the water and comes home, a tower
falls into the lagoon, a whole game with the seals),
`tests/test_glass_flats.gd` (each figure closes in one stroke, dead ends let go, boards and stair carry her, which tree the water shows),
`tests/test_organ_shore.gd` (no step on the stair, the causeway or the way to the islet that would stop her, the phrases, the gate),
`tests/test_trails.gd` (paths stay dry, off cliffs, hang together with the road, every board has a name).
