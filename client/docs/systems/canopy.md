# Forest, street, traversal and spell review

This pass builds on the [outfit and motion work](atelier.md) on the same isolated branch.
The art direction borrows the separation of near foliage from distant tree groups in the
[Mondstadt scenery footage](https://www.youtube.com/watch?v=_XwlRU2lrPM) and the use of distinct colours around
a shared impact in [elemental reaction gameplay](https://gurugamer.com/mobile-games/genshin-impact-elemental-reactions-tier-list-18393).
The meshes, materials and timing here come from the client bake, the existing spell book and new procedural geometry.

## Forest draw distance

Large tree groups (120 or more in one 256 m tile) are partitioned into at
most sixteen small spatial batches in `tree_blocks.gd`. The two levels of every
tree share the same ordered placement indices. The simulation, collision and
saved record keep the original ID. Craft maps it to the correct visible slot,
including the distant crown when a tree falls, chars or rewinds. Only the
original mesh parts attach to the falling pivot. The cast gate and source
lookups use retained prototype IDs even when Godot renames sibling nodes.
`test_tree_blocks.gd` covers the mapping, vertex data and real streamed forest.

For eligible trees the daylight shadow uses the original detailed source
up close and an opaque depth-only version of the distant mesh out to the
existing shadow limit. Both shaders choose the same switch distance per
tree (28–46 m in plan view). Only one writes depth. Block bounds cut
unnecessary shadow passes for groups wholly outside either range. A
guard band covers camera motion between block updates. Winter thins the
deciduous lobe footprint. The proxy shares the transform buffer, so it
disappears on the same slot as a cut tree. The moving trunk and crown
then use independent full-detail materials. Disabling the shadow gate
restores the original source everywhere.

## World

See [Close foliage and meadow contact](botany.md) for the near plants, branch geometry and foot response.

- In `systems/world/canopy.gd` every eligible tree batch shares its original transform, colour and custom data with a
  distant MultiMesh. Each crown is built once per species from its centre, radii and trunk width. The new meshes
  use a triangular trunk and four tapered tiers or four species-shaped overlapping leaf masses. The silhouette stays
  three-dimensional when flying. Wind, the seasonal map, sky lighting and aerial perspective also reach this tier.
- The far batch becomes a visibility parent at the horizontal batch radius plus the larger of 186 m and the tree
  shadow gate plus 42 m. It fades its children over a 26 m margin. Far trees cast no shadows. The outer cutoff
  stays at the quality tier's existing distance. Source trees that support felling and the ancient landmark keep
  their original paths. No new colliders or per-frame tree walk are needed.
- `python3 tools/look/window_trim.py` extracts 1,534 **pane faces** across seven chunks in this bake. The count
  includes reverse faces. Run this again after rebaking the world, then inspect the diff in `data/window_trim.json`.
  Unmatched chunk hashes skip the relief. The builder mounts a shared mesh inside the imported chunk node,
  using the pane's local axes for the sill, brackets, painted wood and brass ornament. The window glass responds
  to view direction and sky brightness. Surface shading adds staggered courses and filters the joints at distance.
  Residential trim is decorative. The same bake pairs **147** warm panes with their first
  awning stripe on six city tiles, including three matches across a tile boundary. This is
  separate from the residential count. Shop windows, projecting canopies, the 96 hanging
  hems and goods have simple contacts even on the lowest tier. They keep an automatic
  grab from following the wall through the canvas. `test_shops.gd` queries the loaded
  display and clearance on each facade. `test_inn_lane.gd` runs and jumps into a bookshop.

  Each sheltered display reuses its original panel width. Two to five panels share
  one draw, with 24 mesh variants across six trades. Each shop has a single lighting
  schedule. Deep blue joinery, diamond lights above the display and a mix of upright
  and face-out books were informed by a [photograph of Le Pont Traversé in Paris](https://www.messynessychic.com/2014/05/28/the-old-butchers-bookshop-paris/).
  No external geometry or texture is used. A finish offset of 32 distinguishes the cabinet
  light in `ornament.gdshader`. The glass below the transoms responds to view direction.
  A newly streamed district builds at most one panel per frame, for up to 30 frames.
  Explicit `world.settle` calls drain this queue, including when a saved game loads
  in front of a shop. The small geometry ends at 23 m on Low or 54 m on other tiers.

- The street batch also contains 513 solid doors, including 251 with a curved head.
  Their painted leaves and panels sat 40 and 5 mm inside the rendered wall respectively.
  The extractor recognises the two leaf heights in the original wood batch. It ignores
  the separate room portals. The face now clears even the 100 mm boxed surround.
  Two persistent silhouettes per loaded street tile use the room lighting schedule,
  plus two matching sets of fittings culled in 32 m blocks. Only the enamel uses
  the six per-house tints. A white instance colour preserves the original vertex
  colours on the rest of the mesh in Compatibility.

The 10,000 s sweep also exposed horizon stripes from long-running cloud motion. The sky and the depth
composite now use the same [bounded drift and radial sampling](sky.md#clouds-on-long-saves).
A/B checks used `hill_vista` with the veil off, fog off and the ordinary rendering path.

## Controller and physics

The simulation uses the project's Jolt backend and fixed physics tick. Step tests retain the step's own support
normal and do not inherit a wall's velocity. After a mantle the controller reacquires the floor before it can enter
coyote time. A discontinuity in a downhill support plane gets a visual offset capped at 31 cm. The collider keeps
its real height. Boot support uses heel and toe rays and eases off at speed. Palm and boot placement at a wall
searches nearby valid contacts and orients each limb using its own normal.

Air drag reads relative velocity and projected area per mass. A strong spell updraft can entrain light debris.
The impulse's offset spins slivers. The spherical cap fraction `u²(3 − 2u)` sets the displaced volume in water.
Drag is relative to the flow, with an exponential bound on each update. An ice platform and its art share an
AnimatableBody3D, radius 0.86 of the growing floe. An analytic damped spring tilts it under the player's off-centre
load and relaxes on release. This models one rider. It does not solve general fluid dynamics.

## Spells

A swept physical core, a centre ray and reactor capsules locate contacts on the same tick. The two hemispheres
flatten on wide low targets. A piercing spell only has its unused path left after a hit. Guard tests and spar
contacts respect the solid path. A finite funnel competes with the first solid, reactor or water entry. Surface
entry checks use live water, including excavated ponds. Lateral shore crossings use at most 16 subdivisions
and seven refinements of the first bracket. Very narrow bodies between samples can still be missed.

The release shapes have distinct geometry for all eight elements. Nearby reactions draw two counter-rotating
colours with a 220 ms cooldown. Repeated quiet ticks stay quiet. A hit from a second school can change the
vortex while the first is still visible. The test shot uses the planner's gesture delays and directs six calls to
`cast` at a fixed point. It exercises the effects and reaction simulation independently of mana and input timing.

## Reproduction

Use an imported checkout with the world bake available. The following commands run from the client root.
For the arena route add `--traverse=arena` after the double dash on a second traversal take and give it a fresh output directory.

```sh
tools/godot.sh --headless --path . -s res://tests/runner.gd -- --only=test_canopy --nosave
for take in traverse_take resonance_take
do
  tools/godot.sh --path . --fixed-fps 60 --disable-render-loop --disable-vsync --resolution 1x1 \
    --position -30000,-30000 -- --offscreen --size=1280x720 --nosave \
    --take=res://tools/look/$take.gd --take-out=.tmp/atelier3/$take
done
tools/godot.sh --path . --fixed-fps 60 --disable-render-loop --disable-vsync --resolution 1x1 \
  --position -30000,-30000 -- --offscreen --size=1280x720 --nosave \
  --take=res://tools/audit/sweep/probe.gd --take-out=.tmp/atelier3/recheck \
  --probe-prefix=recheck_ --probe-setups=res://tools/look/canopy.json
tools/godot.sh --path . --resolution 1x1 --position -30000,-30000 -s res://tools/perf/probe.gd \
  -- --offscreen --size=1920x1080 --nosave --quality=high --perf-views=meadow,wood,city,water,close,bay \
  --perf-frames=45 --perf-bursts=3 --perf-own=0 --perf-out=res://.tmp/atelier3/recheck.jsonl --perf-shots
```

## Measurements

Godot 4.7.2, Forward+ on Apple M5, 1920 × 1080 high. The previous branch tip was `ec9d7b5`.
Each result is the median of 30 samples from three bursts of the same view. The probe estimates render time
on Metal from back-to-back draws. These figures cannot predict interactive frame rate. The videos use a
fixed 60 Hz simulation and an offline encoder.

| View | GPU ms before | GPU ms after | Change | Primitives | Reported VRAM MB |
| --- | ---: | ---: | ---: | ---: | ---: |
| meadow | 60.322 | 30.398 | -49.6% | 16203737 → 9894471 | 858.6 → 884.4 |
| wood | 63.357 | 57.359 | -9.5% | 24590133 → 21459523 | 1020.9 → 1043.7 |
| city | 31.036 | 27.306 | -12.0% | 15774575 → 14896198 | 1013.3 → 1036.4 |
| water | 53.641 | 35.564 | -33.7% | 25887441 → 17327008 | 904.7 → 898.9 |
| close | 44.655 | 37.131 | -16.8% | 16126798 → 13900185 | 885.1 → 893.6 |
| bay | 40.014 | 35.698 | -10.8% | 12629898 → 9762642 | 885.1 → 898.3 |

The wooded view is still costly. The six shots show a memory cost of up to about 26 MB. Both runs reported
18 resources still in use at shutdown. Recheck on other renderers, with streaming during long flights and in a
full playthrough. The new terrain contacts are sampled approximations. A single boot can still bridge small gaps,
and decorative trim is too shallow to act as a ledge. The arena uses plain geometry to isolate movement.
