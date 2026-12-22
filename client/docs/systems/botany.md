# Close foliage and meadow contact

These are components of [World](world.md) and [Look](look.md). The island bake
still determines species, placements, story states and the palette. The far
silhouettes are described in [Trees and shrubs](grove.md). This pass uses original
indexed geometry generated from the existing prototype data.

## Prototype coverage

The source of truth is the baked prototype catalogue. Every 20-float
instance block arrives in `botany.gd` after terrain and site fixes. The
current build has 24 trees, 18 plants and four wood props. Six site-tree
crowns reuse their species templates. Ten secondary layers retain the
same placements. An extra leaf layer hands off with its parent, while a
solid bark layer remains. Apple, berry and gorse fruit or blossom parts
each own a separate layer. Multi-part crops, pads and mushrooms have one
owner each, independent of GLB node order.

- In `botanical_mesh.gd`, UV2 offsets locate billboard centres. Fixed
  leaves in a mixed crown have zero offsets. Sample them in local space
  to recover their extent. Their original surfaces fade with the other
  underlayers. Root colours and the basal radius are sampled from the actual
  wood vertices. Each tree has a fluted collar with shared normals and swept
  side roots. The latter flatten to boot height outside the trunk in world
  metres. Negative CUSTOM1.x marks root wood, CUSTOM1.y is the local radius.
  `bark.gdshaderinc` keeps moss, grain and fissures continuous across both meshes.
  Leaves include lobed oak, toothed birch, split maple, fan-shaped ginkgo,
  drooping willow and folded oval profiles. A pine follows the top of its
  own trunk, with descending whorls and a narrow terminal tuft.
- Wildflowers have cupped petals, sepals, buds and anthers. Ferns have
  alternating leaflets and croziers. Rushes have either seed heads or
  loose panicles. Wheat has alternating grains and awns. Lavender has
  whorled flowers. Pad radii come from connected islands in the imported
  mesh so the outer rings survive. Water lilies drift as a group.
- The first grass ring has a real midrib in every tier. High and ultra
  use four segments, medium and low use three. The other rings share
  tapered margins, wind, stem bending and shading. The wildflower rings
  have seven-point near petal outlines and four-point distant outlines.
  The chapter-three flower sea keeps its scripted five-point spent state.
- The independent paths include the six ground-cover meshes, town and
  window vegetation, rural flowers, cliff pines and distant forest hulls.
  See [Atlas](atlas.md), [Trees and shrubs](grove.md) and [Canopy](canopy.md).

## Streaming and rendering

| Layer | High and ultra horizontal radius |
| --- | --- |
| Wheat, lavender | 8 m |
| Other small plants | 10 m |
| Shrubs, hedges and fallen wood | 16 m |
| Trees | 23 m plus 1.62 times the larger horizontal crown radius, clamped to 25–68 m |

Medium uses 74% and low 49% of those distances. A tree can extend its
vertical range up to 2.35 times that radius for flybys. The CPU query
and all three shaders share this ellipsoid. A tree's horizontal scale
never increases the number of surrounding cells visited.
`render/botanical_lod.gdshaderinc` keeps wind displacement consistent
across the trunk, folds and distant crown. During the outer 29% of the
range, detail shrinks about each bud while the source returns. In
the middle distance the original textured sprays acquire a stable fold.
The distant canopy, shadow and mirror passes keep lightweight meshes.

A worker builds private packed arrays once per prototype from a snapshot of
its mesh. The main thread publishes the resulting surface. Templates are
shared by site and wilderness trees. A 24 m grid gathers candidate roots.
The camera's four side planes reject off-screen bounds, with a margin for
the 1.5 m travel and roughly 3.4 degree rotation between updates. One
MultiMesh per nearby species or fruit part reuses its capacity. Visibility
and tint follow the source MultiMesh, including scorch, felling and rewind.
A falling tree takes the same template on its own pivot. Unloading a chunk
drops its spatial groups. Synchronous world settlement waits for pending
geometry before a capture or teleport.

## Distant flower sea

`flower_sea.gd` supplies two topologies for the same instance and shader data.
The close cup uses 120 triangles. The 60-triangle distant version removes the
four already collapsed inner rings and the four hidden side stalks, retaining
the full central ten-spoke cup for the spent star and both painted layers.
`distance_mesh.gd` uses distance to the nearest point of each batch AABB,
switching out at 25 m and back at 20 m, before `stalk_far` (16 m). Each swap
keeps the existing MultiMesh buffer so the chapter material, scripted sway,
fading and reload behaviour are preserved.

## Contact

`systems/world/meadow_motion.gd` sweeps the grounded player's stride across
a 64 × 64 wrapping field with 16 cm cells. The normal radius is 49 cm,
growing by up to 29 cm at speed. A hard landing adds up to 56 cm. Only live
cells integrate the damped spring at 60 Hz. A brief rebound subsides after
the player leaves. A settled stance stops uploading the field. Teleports
over 3 m reset the trail. Pausing suspends simulation, and a mounted or
airborne player leaves no new foot pressure.

`render/meadow.gdshaderinc` reconstructs weighted contact height so a bridge
does not press the ground below. Grass bends along a circular arc, preserving
length under the sole. Stems and bushes are stiffer. Existing blast, burn,
frost and broom wake maps supply their own longer-lived effects. The field
models local visual contact. It does not add rigid bodies, animal footprints
or saved changes to the terrain.

## Verification

Run `tools/test.sh --only=botany` and repeat with a real off-screen renderer
for MultiMesh reads. The dummy renderer does not keep per-instance data.
The catalogue test registers every species and checks ownership, geometry
budgets, real index ranges, finite positions and normals, masks and pad
extent. GPU checks include the live tree, its falling copy and its colour
and transform after restoration.

```sh
tools/godot.sh --path . --fixed-fps 60 --resolution 1x1 --position -30000,-30000 \
  -s res://tests/runner.gd -- --offscreen --size=960x540 --nosave --only=test_botany

tools/godot.sh --path . --fixed-fps 60 --disable-render-loop --disable-vsync \
  --resolution 1x1 --position -30000,-30000 -- --offscreen --size=1600x900 \
  --take=res://tools/look/botany_take.gd --take-out=.tmp/botany/take --nosave
```

The take orbits a crown, approaches a flower clump and uses the player
controller for the run and jump. Review the ground after the feet leave,
the shade under the leaves, and the transition to the next distance band.

## Five fixed views

One local comparison against `716512d`, using Godot 4.7.2 Metal Forward+
at 1280 × 720, high quality, on Apple M5. The performance probe warmed
each camera and measured 40 frames. Values are median GPU time in ms.
Both runs visited the views in table order. Streaming, temperature and
background load affect the results.

| View | Before | After |
| --- | ---: | ---: |
| Wood | 50.13 | 56.07 |
| Meadow | 28.99 | 31.37 |
| Flowers | 49.02 | 51.76 |
| City | 20.04 | 20.57 |
| Water | 31.50 | 35.10 |

The dense wood submitted 27.3 million primitives per frame, up from
24.5 million. Expanding the range in all three axes had submitted
37.2 million in the same view. Keep the distance calculation in the
instance index and the shader include in sync. The probe reported
three objects at shutdown on both builds.
