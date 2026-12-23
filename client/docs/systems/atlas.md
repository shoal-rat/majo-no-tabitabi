# Island art and streaming

This pass covers the playable island, its three settlements and the existing
45 rows of `LANDMARKS`. See [World](world.md) for ownership and the web bake,
[Canopy](canopy.md) for the first street and tree pass and
[Wonders](wonders.md) for the large landforms. The authored changes live on
the client. They require no rebake or change to saved games.

See [Town districts](districts.md) for the later extensions to the three
settlements, including their streets, residents and map layer.

## Field studies

- [Eguisheim, Alsace](https://www.tripadvisor.cn/Tourism-g196493-Eguisheim_Haut_Rhin_Grand_Est-Vacations.html)
  informed the climbing roses on blank plaster, small baskets under the sill
  and a few lines of cloth high across a street. These establish the scale of
  a person against a house without blocking a doorway.
- [The Cotswolds and Windrush valley](https://ukbiketours.com/tours/cotswolds-bike-tour)
  informed the low dry stone wall at the mills, broken edges of cultivated
  fields, white umbels along lanes and the gaps between groups of flowers.
- On the Cornish coast the [sea pinks on Trevelgue Head](https://www.uksouthwest.net/cornwall/trevelgue-head/trevelgue-sea-thrift2.html)
  grow in compact groups above the splash line. [Bedruthan Steps](https://www.naturalworldphotography.net/blog/bedruthan-steps)
  has detached blocks, beds, and dark rock at the waterline. Shingle gives
  way to thrift further uphill. Lee pockets around the lighthouse hold flowers.
- [Bryce Canyon](../story/scripts/ep2-02.md) is the existing reference for
  the pass. Inset softer layers below the hard ledges and carry several
  buff bands across the sunlit orange face.
- In-game views of [paths](https://www.hoyolab.com/article/7836808),
  [woodland](https://www.hoyolab.com/article/110306),
  [streets](https://wiki.hoyolab.com/pc/genshin/entry/2539?lang=ru-ru),
  [night](https://www.hoyolab.com/article/273193),
  [waterfalls](https://www.hoyolab.com/article/19168546) and
  [shores](https://www.hoyolab.com/article/153327) in Genshin Impact informed
  the clear middle of the path, warm light on upper floors, cool shadow planes,
  sparse foreground accents and the value steps between ridges. All geometry,
  placement and shading here come from this project. No reference image ships.

## Terrain and planting

`understory.gd` takes immutable slices of the post-patch terrain data and
woodland images during world setup. Each 256 m tile uses 128 × 128 cells.
The two compressed layers are read by the LOD 0 tile worker with its own
seeded RNG. A plant's origin is sampled on the actual pair of ground
triangles (including a dig or flood). The lower-left triangle uses the
two edge gradients. On the other triangle add the fourth corner residual
times `max(0, u+v-1)`. Roots extend 52 mm into the ground. Reject a height
delta over 0.91 m from the field, steep cells, the road centre, rooms,
the city, floodwater and authored beds. A little submerged shingle is allowed.
One RNG draw per cell keeps a hole from rearranging the rest of the hillside.

What grows on open ground is the land's ([lands.md](lands.md)): its set of
kinds, how much of it they cover, colonies by the noise, flowers in the drifts.
`field_plants.gd` builds thirteen shared meshes: umbels, bracken, rushes, sea
pinks, shingle, flower spikes, heather, gorse, feather grass, cotton grass,
cushions, irises and toadstools, each with a plainer level from about 20 m on.
A 4 × 4 grid per tile keeps submission local. The main thread installs only
nonempty MultiMeshes after the existing tile version check. The shader gives
petals the land's flower colours, applies wind, seasonal changes and a smooth
distance falloff. Coarser LODs release the layer. Close plants do not cast shadows.

| Detail | High | Medium | Low |
| --- | --- | --- | --- |
| Initial sample probability before habitat tests | 0.56 | 0.32 | 0.074 |
| Plant fade ends | 76 m | 49 m | 28 m |
| Street fittings, before batch radius | 112 m | 76 m | off |
| Country meshes | 45 | 45 | 7 major silhouettes |
| Gorge sides per pillar | 11 | 9 | 7 |

The terrain and grass shaders share the land's colours and their change from
crown to hollow. Trail wear, broken stone margins, shallow sand, staggered paving, short turf
along the 26 × 17 m field grid and furrow shading are evaluated in world space.
The original layout of rice, bare soil and vegetables is preserved. The water
shader breaks the continuous white line along quiet riverbanks. Sky and cloud
veil use the same billow density function and the sky adds high streaks of ice
cloud. Near bark and stone pick up small patches of lichen. The original five
flora prototypes without web material ids now retain their vertex pigments.

## Inhabited places and rocks

`window_trim.gd` adds 11 trees and 19 shrubs to the eastern town's existing
instance buffers. `street.gd` batches ten types of fittings from `shop.gd`.
The east town uses the nine house frames. Other streets use the baked pane
positions and chunk hashes. Porch ornaments on the two cutaway homes belong
to their shells. Lamp positions travel with their batch, so the existing
night collector discovers them only once and drops stale sources. No light
nodes or additional per-frame scene scans are required.

The street kits in `street_garden.gd` build ruffled cups, cupped ivy,
layered climbing roses and hanging racemes. A separate finish (19)
lights the underside of the petals in sunshine. The timber, lights and
ground contacts are unchanged. Godot selects two smaller index lists
on the same mesh at distance. Each list references the same stalks and
the same coloured vertices as the close view. `test_atlas.gd` checks
the reductions and the surviving stems in all five planted kits.

The camera used to enter a flower box across from the apothecary on an
upward look. Ground planters and rose pots now carry one shared box or
cylinder shape per batch. Only the base is solid, 48 or 50.8 cm high, below
the 55 cm step. Unloading the batch takes its body with it. Small details
such as baskets use the normal near cut in the ornament shader. Mirror
and shadow passes keep the full shape.

`countryside.gd` indexes the landmark data by static chunk. A site contributes
one cacheable mesh, assembled from `rural.gd` and `outcrop.gd` using the
ground sampler. Local +Z faces out. The pier uses 5π/16, the broken bridge
uses the site's heading minus π/2 and the crag uses the measured lip of the
original pool. The fallen giant has no static parent in its cell. The adjacent
watchtower chunk hosts its root fan and hollow trunk, aligned with the
original log by `World.on_slope`. `landforms.gd` replaces the old flat
waterfall only if the crag pool is present. Its three flows descend from
115.42 m to 85.634 m with spray and foam from the existing cascade system.
The quarry, keep and waterfall persist out to 760 m, smaller sites to 310 m.

The chapter two gorge retains its 2202 seed and all original random draws,
cylinder positions and wind rules. Each layer now takes the last ring of its
neighbour, cyclically aligned to the nearest corner. Medium and high add two
short intermediate rings per interval. The same four material batches carry
the ledges, leaving the existing lookout, pool and steps in place.

## Reproduce

From the client worktree with the game's baked assets available, run
`tools/test.sh --only=test_atlas`. The checks build every mesh, verify the
streaming anchors and lamp discovery, exercise terrain triangles and changed
heights, and check the shared rings on all three gorge profiles. Pass
`--quality=med` or `--quality=low` to the test runner to exercise tier gates.

Run a small selection of the 62 comparison cameras with the existing probe.
For a strictly independent view omit `--shared`. Shared runs can retain a
small amount of exposure adaptation after rain or a story switch.

```sh
tools/audit/sweep/probe.sh atlas_ --probe-setups=res://tools/look/atlas.json --probe-only=lane,road,highpass,crag_falls --nosave
tools/godot.sh --path . --fixed-fps 60 --disable-render-loop --disable-vsync \
  --resolution 1x1 --position -30000,-30000 -- --offscreen --size=1280x720 \
  --take=res://tools/look/atlas_take.gd --take-out=.tmp/atlas/road --nosave --atlas-view=road
```

The travelling camera accepts `lane`, `road`, `farm`, `fly`, `crag`, `pond`
and `arch`. Each take has 1.65 s of warmup, then 3.5 s at 60 simulation steps
per second. Offline frame cadence is independent of interactive frame time.

## Reference run

On an Apple M5 at 1280 × 720, Godot 4.7.2 Forward+ on Metal, high quality,
the median per-camera change relative to 8db7d24 was +1.26% visible
primitives and +1.63% draw calls in 62 pairs. Weather, time, camera position
and water time matched. Streaming history and moving actors can change the
counts, so use the flight below to measure actual frame times.

```sh
tools/godot.sh --path . --disable-vsync --resolution 1x1 --position -30000,-30000 \
  -- --offscreen --size=1280x720 --nosave --quality=high --world-bench=24
```

This 2160 m flight recorded 1476 frames, with 15.2 ms at the median, 26.3 ms
at p95 and 40.1 ms at the maximum. Four frames took over 33 ms. Streaming on
the main thread took 0.05 ms at the median and 4.65 ms at p95. The worst
streaming frame took 28.6 ms. The route samples part of the island only.

## Lifetime across journeys

The first flight above used the art commit. A second pass addressed retained
runtime objects found while testing the island with repeated story loads.

- [Wilds](wilds.md) unregisters each retired puzzle, then clears its runtime
  dictionary. The definition survives independently. The closures used to
  retain a rune MultiMesh after every new journey. The test in
  `test_wilds_puzzles.gd` watches the old resource with a weak reference
  through a reset and a load, after deferred scene deletion.
- [Town life](life-city.md) keeps the village partner's index. Balcony pairs
  and perch occupants survive ordinary culling and are disconnected when
  the city module goes away. The final animal groups, inactive rigs,
  trial candles, campsite records and ford are released with their owners.
- [Effects](fx.md) keep the animation items independently of the caller's
  decal handles. Shape and light handles share a weak reference to their respective pool.
  Terminating a light beam twice is safe. Ice and stone structures break
  the callbacks that point back to them. A rain control retained before the
  delayed downpour still stops it. See `test_fx.gd` and `test_magic.gd`.
- [Story](story.md) step callbacks read the active step from the quest
  context. The stage releases detached props and the flower cup prototype.
  The jeweller releases all three crystal reactors after the lesson.

Another run of the same 2160 m flight recorded 1509 frames. The median was
14.6 ms, p95 was 26.7 ms, p99 was 29.8 ms and the maximum was 46.7 ms. Three
frames took over 33 ms. The main thread spent 0.05 ms streaming at the median,
3.66 ms at p95 and 27.7 ms at the maximum. These are short samples. At exit
Godot reported six ObjectDB instances, down from 194 on the first flight.
The second log had no retained resources or renderer RID errors. The three null materials once reported in the headless puzzle suite were
traced to disposal of short-lived cooked food overrides. Each cooked item now keeps one set of tints.

## Limits

Except for the two planter bases the fittings and rock aprons are visual.
Existing interaction, quest anchors and save data remain authoritative. Small plants follow rebuilt
tiles. Cached static architecture does not deform with excavation. The low
tier retains the original window treatment and omits most small furnishings.
The cliff and canopy silhouettes can still show facets at very close range.
The measures above describe the island bake in this worktree. Regenerate the
pane index and review hand-fitted anchors after a layout change.
