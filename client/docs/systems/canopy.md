# Forest, street, traversal and spell review

This pass builds on the [outfit and motion work](atelier.md). It covers the street relief, the controller's
contacts and the spells. The meshes, materials and timing come from the client bake, the existing spell book and new
procedural geometry.

The trees have since been rebuilt: see [Trees and shrubs](grove.md) for their bodies, levels of detail, shadows and the
way they are drawn.

## World

See [Close foliage and meadow contact](botany.md) for the near plants, branch geometry and foot response.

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
composite share [one picture of the clouds](sky.md#the-picture), whose rays walk to the surface without fixed steps.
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

## Limits

The terrain contacts are sampled approximations. A single boot can still bridge small gaps, and decorative trim is too
shallow to act as a ledge. The arena uses plain geometry to isolate movement.
