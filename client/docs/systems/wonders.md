# Natural wonders

The four large landforms and the waytree share the existing height patch,
tower and sweep rings, trunk transforms and water system. Terrain, collision,
vegetation, ambient life and exploration use the same surveyed map anchors.

## Measured relief

All lengths are in world metres. Use the same endpoints for the model and
the survey. For a mountain these are the visible foot and the crown. For a
waterfall, measure from the actual outlet to the first impact. The chart
still covers 5.12 km on each side. The longer approaches and the extents of
whole mountain ranges remain compressed. The two floating isles retain
their authored altitudes and spring levels.

| In-game measurement | Previous | Current | Reference and design choice |
| --- | ---: | ---: | --- |
| Frostwatch, tarn to crown | 219.8 m | 1,000 m | [Sassolungo, Via Pichl ascent](https://www.giovanemontagna.org/public/files/articoli/2020-1-01-numero_completo.pdf#page=56). Use the route's local relief. Recess the crown 188 m to give the south face room above the cirque. |
| Frostwatch, ice lip to bench | 35.1 m | 300 m | [Staubbachfall](https://www.jungfrau.ch/de-ch/lauterbrunnen/staubbachfall/). Keep a continuous plunge to the bench and a separate brook to the tarn. |
| Pillar Bay, highest freestanding pillar | 218 m | 350 m | [Wulingyuan, Golden Whip Rock](https://dkj.gxzf.gov.cn/cxzt/dxkp/P020230428680975809740.pdf#page=1). Scale the tall end of the distribution while keeping the bridge supports in place. |
| Moor Tepui, main outlet to sea | 112.9 m | 674 m | [Kukenán, single drop](https://www.worldwaterfalldatabase.com/tallest-waterfalls/free-falling). The two arms drain a table at about 676 m above a stepped apron. |
| South Cliffs, central bluff above sea | 54.5 m | 120 m | [Hag's Head, Cliffs of Moher](https://www.cliffsofmoher.ie/wp-content/uploads/2024/06/Ciffs-of-Moher-2040-Strategy-Draft-SEA-Environmental-Report-June-2024.pdf#page=39). Taper down towards the lower headlands. |
| Coastal needle above sea | 28 m | 51 m | [Étretat](https://www.lehavre-etretat-tourisme.com/fr/fiche/etretat/les-falaises-d-etretat_TFOPNANOR076V50SWW5/). Keep the adjacent stacks small. |
| Arch, nominal opening width | 24 m | 30 m | [Durdle Door](https://sipocketguide.app/en/guide/gb-durdle-door). The eroded collision span at 3 m above the water measures 29.6 m. |
| Chalk stream, mouth to sea | 51.1 m | 30 m | [Múlafossur at Gásadalur](https://www.filmshusid.fo/en/location/gasadalur/). Lower the last reach together with its bed, preserving the divide. |
| Waytree, height and horizontal spread | 41.3 m and 62.5 × 48.3 m | 13.6 m and 25.0 × 19.3 m | [Miharu Takizakura](https://www.town.miharu.fukushima.jp/soshiki/19/digital-museum030.html). Use the town's tree height of 13.5 m and opposing branch lengths of 25 and 20 m. |

The rock faces have metre-scale detail near the ground and broader beds at
distance. Snow accumulates on wind-sheltered folds above the 455 m snow
line. The chart uses the same snow zone so the high green table stays green.
The snow landing, the solid opening, the table star, old save placement and
water clearance are covered by `test_landforms.gd`, `test_watersheds.gd` and
`test_wonders.gd`. The latter samples the centre of each mainland sheet
between 4% and 96% of the drop. The existing lip and impact tests check
the ends.

## Landscape studies

| Place | Field reference | Choices in the client |
| --- | --- | --- |
| Frostwatch | [Alpe di Siusi and the Dolomites](https://www.dolomites.com/regions-hotspots/dolomites-north-south-tyrol/alpe-di-siusi) | Warm larch pockets interrupt the dark conifers below the walls. White stone shelves carry broken snow above the line. Leave ribs of blue rock between the snow-filled gullies. Small blue flowers edge the tarn. |
| Pillar Bay and the two isles | [Zhangjiajie National Forest Park](https://www.aiyoutravel.com/location/detail/9c5ffbbc63b2c6ba4d01df3011ef1e79) | Asymmetric pines grow into light from actual shelf samples. Patches of golden leaves punctuate the cooler walls. Mist runs in streaks between the feet. Hanging gardens and a broken lower rim give the islands a visible underside. Clear a lane along both spring outlets. |
| Moor Tepui | [Gran Sabana table mountains](https://www.nationalgeographicla.com/historia/2023/02/quienes-son-los-yanomami-y-que-territorio-ocupan-en-la-amazonia) | A continuous dark green rim crowns rust and violet walls. Wet stains, long vertical breaks and descending vines lead the eye down to the spray. The headwater widens before the split plunge. |
| South Cliffs | [Étretat in Normandy](https://www.fabexpat.com/living-in-france/15-most-beautiful-places-to-visit-in-france/) | Pale chalk, dark flint and a weathered tide notch. Break the horizontal ledges into short runs. Sample the sea intersection of each arch foot separately to keep the passage open. |
| Waytree | [Weeping cherries in Japan, including Miharu Takizakura](https://livejapan.com/en/article-a0004906/) | A new lower tier of forking boughs and hanging flower sprays on the old trunk. Roots follow the knoll. Sparse petals and tufts leave gaps of grass between the roots. |

[Dragonspine in-game views](https://store.epicgames.com/uk/news/genshin-impact-winter-camp-in-dragonspine)
informed the value separation of rock and snow.
[Liyue field views](https://m.ruliweb.com/etcs/board/300781/read/58895087)
informed the cool recesses and small warm accents visible through mist.
The terrain layout, meshes, shaders and camera paths are local to this project.
None of the reference images are shipped.

## Build and shading

- `Landforms.setup` creates the detail builder for the live world. The offline
  map bake still works with its smaller ground interface. Placement uses separate
  deterministic random streams for each 185 m group and for the leaf geometry.
  Existing trunk and collision generators keep their seeds.
- `wonder_detail.gd` samples the near rings before they are released. On a
  heightfield, ten bisections find points at different heights on the scarp.
  Avoid steep-bank decorations around the fall mouths. Only the main thread
  builds rendering resources. Worker buffers are cleared after attachment.
- `wonder_mesh.gd` builds tapering limbs, layered projecting shoots, folded
  petals and broken shelves. The vegetation material applies the scene's
  wind, moving light and atmospheric perspective. Stone is a second surface
  of the same mesh with the terrain material. Blue zero marks a stone outcrop
  so a small upward-facing shelf does not turn into a grass platform. Alpha
  sets its relative value. Keep the four generated tint rows in their existing
  order of scree, karst, tepui and chalk.
- The camera-facing details fade at 242 m on high and 152 m on low.
  Larger features last to 930 m on high and 630 m on low. Small accents
  cast no shadows. The waytree keeps separate bounds for the trunk and
  crown, with 32 m of extra visibility beyond the added boughs.
- On the journey map the detail builder reports 610,248 triangles across
  48 groups on high and 106,805 across 46 on low. The high baseline at
  `c261ae8` was 648,842. These are counts from `wonder_tris` only. Water,
  island caps, grass, terrain, other instancing and shadow passes have
  separate costs. Fixed-timestep probes do not measure interactive FPS.

## Sightlines and playable terrain

The [Odle group](https://www.suedtirolerland.it/images/cms/main/754x435/B_0693-geisler.JPG)
inspired the long split ribs and bands of angular debris. Each rib is
surveyed along several height contours. Its outer edges turn into the
wall. Share the resulting surface with collision on every preset.
A band of weathering fractures the steep faces while snow collects on
shelves and in sheltered gullies. Cushion plants at the toe follow the
[alpine tundra](https://www.nps.gov/romo/learn/nature/alpine_tundra_ecosystem.htm)
pattern of low growth sheltered below the wind. Grass and meadow blooms
thin out below the snow line.

The tarn frames the gully, which leads to a shelf below the fall. The
last three shoulders are part of the 2 m height grid. Keep the highest
one clear so the view opens towards Pillar Bay. The high point is now
at (24, 1088.4, -992). The [Wulingyuan sandstone pillars](https://whc.unesco.org/en/list/640/)
inform the sparse crown pines and ledge vegetation there. At the coast
the pale arch frames the sea from above. Dark flint beds and tidal algae
appear on a second pass near the waterline.

## Water route

`catchments.gd` runs after the authored map patch, before the terrain,
heightfield and grass sample it. Six paths use the same positions and
widths for the bed, exposed gravel, tree exclusion, bank plants and
flowing surface. Interpolate the plan cubically and water levels linearly
to avoid rising segments. Preserve the existing steep alpine bed.
The frost fall meets a bench at about 131 m, then follows the gully to
the 88.4 m tarn. The chalk creek drains in two directions from its divide.

As at [Canaima](https://whc.unesco.org/en/list/701/), an uneven lip
splits the headwater on the table mountain. One row of measured points
per outlet drives both the end of the stream and the start of the fall.
The stream's UVs account for the difference in setback. On the islands
both cap meshes have a groove leading from the spring to the open rim.
The cut follows each radial sector to avoid folded triangles. The near
cap and shell provide contact, including the hollow under the spring.
Falling sheets narrow and then spread into threads. The foot combines
a scalloped foam patch, spray and ballistic drops in the existing passes.

The two shallow crossings have five uneven stones each. Their visible
caps and sides supply the collision triangles attached to the existing
static body. Small gravel and roots are decorative. These streams are
wadeable terrain with animated water. Pool heights, swimming rules and
quest anchors stay in place. There is no fluid-volume or erosion solver.
See [small life](life-small.md) and [field stops](wilds.md) for the
wildlife and exploration links.

## Reproduction

Run `test_landforms`, `test_wonders` and `test_watersheds` through the wrapper. Repeat on low
with `--quality=low` after the double dash. Tests cover support, water levels,
mesh bounds, finite vertices, index ranges, distances, material assignment,
budgets, crest clearance, contact on each ford, continuity of the water
meshes, local populations and one-shot discoveries.

```sh
tools/godot.sh --headless --path . -s res://tests/runner.gd -- --nosave --only=test_wonders
tools/godot.sh --headless --path . -s res://tests/runner.gd -- --nosave --only=test_watersheds
tools/audit/sweep/probe.sh wonders_ --shared --probe-setups=res://tools/look/wonders.json
tools/audit/sweep/probe.sh close_ --shared --probe-setups=res://tools/look/watersheds.json
tools/godot.sh --path . --fixed-fps 60 --disable-render-loop --disable-vsync \
  --resolution 1x1 --position -30000,-30000 -- --offscreen --size=1280x720 \
  --take=res://tools/look/wonder_take.gd --take-out=.tmp/wonders/ridge --nosave --wonder-view=ridge
```

The fixed cameras in `tools/look/wonders.json` span 15 views.
`tools/look/watersheds.json` adds close views including both crossings,
the crest, the waterline, rain at the tarn, moths at dusk and eagle flight. For the six
moving shots choose `ridge`, `bay`, `isle`, `table`, `arch` or `tree` and a fresh
output directory for each. Each high take includes 210 recorded frames at
60 Hz after 1.65 seconds of warmup.
