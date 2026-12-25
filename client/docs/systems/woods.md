# Woods: where the trees stand

`systems/world/woods.gd` · `tools/map/gen-woods.mjs` · `data/flora/woods.{bin,json}` · `tests/test_woods.gd`

The bake packs its trees into sixteen ellipses and sprinkles the rest evenly over the open land, every species
everywhere. This plan replants the island land by land, without touching the bake: a mask says which baked trees and
shrubs go, a list says what stands there instead. How a tree looks is another matter: see [grove.md](grove.md).

## What the plan plants

| Kind | Rule |
| --- | --- |
| Woods | The baked ones with a new outline (bays and tongues of 40 to 200 m) and round glades, one in three around an old tree. Neighbours share a stand: 74 % the main species of the spot, 20 % the second, 6 % the third. Great trees first, then the others, then saplings |
| Flanks | Steep ground was never mown: the mountains carry fir and pine up to a ragged tree line. The forest keeps to the ribs, the gullies stay open where snow slides. Summits are bald, for the view |
| Rim | Small trees that flower (hawthorn, cherry, apple, birch) 1 to 14 m outside a wood, with gaps |
| Groves | 3 to 48 trees on knolls and in hollows, drawn out along the contour, tall in the middle, one or two species |
| Single trees | Old and large, on the swells of the open land, 75 to 200 m apart by land |
| Lines | Poplar or ginkgo windbreaks, standards in the field hedges, willows by the water, an avenue along the main road before the city |
| Orchards | Short rows of cherry and apple across the gentle slopes of the vale |
| Cliffs | Stone pines and Scots pines within 75 m of the sea |

The road breathes: where a stretch closes in, groves come close; the next one opens to the view.

Each land has its own row in `LANDS` (stands, density, groves per km², single trees, lines, rim, tree line) and each
species its heights in `TALL`. The lands come from `data/map/lands.json` and its `.bin`.

## What stays

A baked tree stays where something depends on it: 9 m round every story anchor, the places, camps, sites, waysides,
errands and byways, every coordinate a script names, the wind bells' roads, the home orchard's tile (indexed after its
trees) and the old beeches of the deep wood. Four things overrule that: footpaths (`trails.json`) and `clear` floors, which
nothing stands on, `ways`, lines of sight and flight kept open, and `trees`, single plants put exactly where a place wants
one. The last three are written by hand in `data/regions.json`. A tree
whose boughs would hang across a footpath lower than she is tall is left out too: `tools/map/gen-boughs.py` finds them in the bake
and in the plan (`data/map/boughs.json`), and `trails.gd` counts their ground as the path's own. Nothing new grows within a wider ring round the same places, on a road, in
water, within 1.5 m of a field wall or a fence (a shrub: 0.5 m), or where a district, a brook or a paved road has taken the ground since (`Woods._rows` asks the world for those).

## Data

`woods.bin` is zlib over: one bit per 4 m cell for trees that go, the same for shrubs, the forest floor (8 bit, 1280²),
and 8 bytes a plant: x and z in 1/200 m from the tile's corner, scale in 1/1000, yaw, tint. `woods.json` holds the
offsets and `tile → [species, first, count]`.

- `fix_block()` in `world.gd` drops and adds, so every reader (grove, far skyline, felling, leaf litter, map picture)
  sees the same trees. A planted tree's number starts at `OWN` (100000): old saves keep their felled trees.
- `placed_cylinders()` drops the colliders of trees that went and adds one for each new stem.
- A stem on a slope starts lower, so its downhill side meets the ground.
- A wood stands in groups: `_stand` lifts and lowers all plants of the plan together, some 40 m of them at a time, by 0.74 to
  1.16, so no edge is an even hem. Cedars and the trees a place asked for (`trees` in `data/regions.json`) keep the height
  they were given. A plant under a pillar of a great wall (`map_patch.gd` `under_rock`) is left out.
- Stone pine, poplar, cherry and cedar are new to the bake: `enlist()` gives them a prototype row and an empty block.
- `giants` in a land's row plants trees of a given height range on a loose grid of their own (`gap`), away from the brook: the
  Hollow Cedars' 555 cedars of 40 to 61 m, with the ordinary stand of maples, beeches and pines under them. A stem thicker than
  1.05 m at the foot takes a blow and never falls (`systems/craft/trees.gd` `ancient`).

## Run it again

After `gen-map.mjs`, `gen-banks.mjs` and `gen-trails.mjs` (in this order), or a change to the lands: `node tools/map/gen-woods.mjs [--preview=<file.ppm>]` and `python3 tools/map/gen-boughs.py`, then
`tools/map/bake.sh` for the map picture. Same input, same bytes; about 8 s. It moves nearly every tree, and a new site does not
need it: the circle its row in `data/regions.json` keeps clear (`open`) is taken out of the plan while it is laid (`_keep_clear`).

## Places it learned from

- The dehesas of Extremadura: single holm oaks at a distance that lets each keep its full crown.
- The hills round Biei, Hokkaido: one tree or one row on a swell of fields, seen against the sky.
- English parkland (Petworth, Blenheim): clumps on knolls, an edge that opens and closes the view from the road.
- Larch meadows above Val Badia, South Tyrol: forest on the steep ground, hay on the gentle, trees thinning upward.
- The Allgäu and the High Tatras: avalanche lanes in the gullies, spruce on the ribs, a ragged tree line.
- Yoshino, Nara: hillsides planted with one cherry.

## Numbers

68,300 trees became 64,200 over 200 ha of wood (161 before), in 28 species; 218 groves, 287 single trees, 29 lines, 13
orchards, 90 glades, 36 bald summits, 555 giants.
