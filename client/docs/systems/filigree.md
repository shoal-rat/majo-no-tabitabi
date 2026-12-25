# Coastal water, distant views and costume detail

This pass extends the existing [wardrobe](atelier.md), [canopy](canopy.md), [world](world.md),
[water](water.md) and [effects](fx.md) systems. The main changes since `10b0c1f` are geometry that
holds a silhouette from more than one direction, and shading driven by the surface being lit.

## Visual references

- Pale stone, darker planting and broken blue reflections of a harbour city informed the contrast between water, masonry and
  vegetation.
- The [episode two street and roof views](https://dwa.hatenablog.com/entry/2020/10/10/100000) and the
  [series artwork](https://majotabi.jp/) informed the rhythm of rooflines, tall windows, narrow streets,
  the contrast between the ivory blouse and the dark coat, and the lightness of the hems.
- [Étretat in Normandy](https://en.normandie-tourisme.fr/unmissable-sites/etretat/) suggested a pale wave-cut opening paired with a separate
  needle, rock shelves near the tide line and short turf on broad tops.
  [Drangarnir in the Faroe Islands](https://visitfaroeislands.com/en/whatson/places/place/drangarnir-the-sea-stacks) informed the darker tilted fins and the
  variation in exposed slopes. The smallest spires stay bare. Exposed offshore rock carries
  no trees or houses. Wide gaps preserve the sun path.

All added shapes are built locally. The source models, story, maps, collision and unlock flags stay intact.
No screenshots, external meshes or new texture atlases ship with this change.

## Water

`render/water.gdshader` and `systems/water/water.gd` retain the three web swell amplitudes
of 0.18, 0.10 and 0.05 m. Two shorter crossing wave trains have wavelengths near 11.9 and 9.5 m,
angular speeds of 2.28 and 2.544 rad/s, and amplitudes of 0.056 and 0.029 m before wind scaling.
A small second harmonic sharpens the crests. The wind multiplier is 0.72 + 0.32 × wind.
The same height calculation drives surface queries. Omitting the optional wind argument to
`swell_at` still isolates the web reference. The deep-water factor ramps up from 4 to 10 m,
is suppressed on calm bodies and fades from 140 to 380 m away from the camera.

The near surface uses analytic slopes, broken crest foam and a cell pattern at the waterline.
Reflection distortion breaks the outline of offshore rocks. Refraction rejects foreground
geometry at the displaced sample. Reconstructing the receiver anchors shallow caustics to the
bed for the first 120 m. The existing base wave texture and mirror remain in use. Local impact
ripples, foam and fine specular detail remain visual effects. The surface query does not simulate
the motion of every small ripple.

## Forest and coastline

`systems/world/skyline.gd` reads only eligible tree blocks from the existing 20-float instance
records, applies the normal world fixes and shares one crown and stem mesh of 18 triangles, or
of 30 with a second belt on low and medium, where the hulls begin nearer than 800 m.
One MultiMesh covers a 256 m cell. Near instances take priority and the outer queue drains
during a settle. Switching the flood state invalidates affected cells. The canopy shader varies
the outline by species, slope and season and tapers the outer transition. The terrain shader
uses curvature, woodland and rock masks to separate cooler low ground from exposed shelves.

The upper distance limit is 2.2 times the tree range on low (450 to 990 m), 1.51 times on medium
(650 to 981.5 m) and 1.82 times on high (900 to 1,638 m). These are fade limits. Terrain, fog and cell culling can hide trees sooner.
At home the high-tier test found 18,315 outer trees across 51 populated batches.
`sea_stacks.gd` instances four mesh compositions at ten locations beyond the 2,800 m movement
boundary. All ten bounding boxes lie outside the playable square. They are scenery with no
collision, quests or landing zones.

## Landmarks and cities

The layout follows the sibling web project's `src/world/builders/landmarks.js`, `mage-city.js`,
`city-market.js`, `bellcrown.js` and `journey-rooms.js`, plus the exported chunk and part transforms.
`place_detail.gd` builds 22 batches from `atelier_mesh.gd` on first use. The full set has 199,276
vertices. Each site has one indexed surface, attached to its normal static chunk and skipped on
alternate flooded chunks. Most details fade at 172 m, the larger silhouettes at 440 m. Medium
uses 76 percent of those ranges. The visual additions do not change pathfinding or climb contacts.

- The pier follows the 5π/16 bearing at (2360, 350). Mesh ropes, knots, a fishing net, ladder,
  signal mast and a braced shed follow the deck and the slope. A rotating highlight travels around
  the lighthouse lens. Mill platforms and field rails clear the existing sails.
- The bridge arch has 13 stone segments on each face. Ivy, a pierced rosette, well hardware,
  two rings of standing stones and five shrines use measured ground heights.
- The gate, avenue, market, 52-step approach, cathedral and Crown street use relief, fittings and
  banners. The cathedral uses the baked scale of 1.45. Three fountain sites each have eight arcing
  jets with travelling highlights, droplets and impact rings. The streams follow fixed curves.
- Window gardens and awnings reuse the paired window index and select faces by height and position.
  They cost at most two extra instance groups per eligible chunk. The shared ornament shader uses
  the world wind, daylight and season. Glass emission supplies the small lantern highlights.

## Wardrobe

`actors/garment_fit.gd` makes cached runtime copies of the affected garment surfaces at all
quality levels. The back of the short jacket rolls out 29 mm to clear the cloak. Both
lower front corners come in by up to 27 mm under the swinging hands. The two sides of the cloak
sample the same chain weights by UV location. The 192 lace intervals take their hinge
weights from the 128 pleat intervals. Boots blend from foot to shin through the ankle.
The two organza layers share their first two rows of weights, with at least 3.5 mm of
projected allowance at paired sample points in the rest pose.

`actors/lap_drape.gd` gives the three skirts 16 supports under the waistband.
On foot, the hem and lace share neighbouring supports. The final knee directions
in pelvis space open only the necessary sectors. Gravity lets the folds settle
and relative air adds a small travelling ripple. Teleporting resets the lag.
During side-saddle flight the front
opens over the lap and follows the pelvis, while the cloak remains free to trail
behind the seat. The rear panel rises by up to 30 mm and moves up to 40 mm across
the shaft to clear the bracing wrist. The seat shape and the raised trim fade in
with the seat lift. Each panel resolves `seatTuck` by name so `wallFold` can keep
its original slot on the travel coat. Climbing suppresses the seated fold.

The festival shirt has an additional normalized shape at index 1. Its loose corner pulls
up 45 mm and back 44 mm at full weight, with falloff into the shoulder and centre seam.
The rear corner opens by up to 36 mm. The reaching sleeve slides up to 18 mm along the
upper arm and tapers back to its original length before the elbow. The seat modifier
drives this shape on both the cloth and its trim. The original riding key
stays at index 0. Tucking ends as the mount weight falls on dismount.

`actors/needlework.gd` runs after cloth re-skinning. It reads seam rows in UV space or walks
the open boundary of the shirt panels that lack UVs. Each stitch stores the four original skin weights.
A change in surface normal rotates the raised work around its anchor during each fold.
The festival blossoms use actual vertices two rows inside the hem. A single winding per
row keeps the braid continuous around cuffs, including the mirrored sleeve.
The travel coat's fourth panel gathers with its facing, welt and outer layer on the wall.
A cache keyed by outfit gives each visible costume one additional surface. The source GLBs,
body proportions and face meshes are unchanged in this pass.

| Existing outfit | Raised bands | Added triangles | Main features |
| --- | ---: | ---: | --- |
| Apprentice | 3 | 3,570 | Rose piping on the skirt's hem and the boots, hair clasp |
| Traveller | 10 | 6,416 | Rose piping on overcoat, cuffs, skirt and boots, linen inner cuffs, brass lines on the satchel |
| Beach A | 5 | 8,539 | Two-tone waves, five petal appliqués, skirt and sleeve embroidery, clasp |
| Beach B | 2 | 6,845 | Double scalloped neckline and peplum, folded bow, hair and wrist fittings |

`test_tailoring.gd` checks the sampled gaps, hinges, heel weights and shape registration.
`test_clip.gd` includes all four outfits and applies the active tuck before CPU skinning.
It samples hands, wand, shaft and twig lines during scripted movement. On the broom it
checks both wrists and lines 20 mm inward during cruise, turns and acceleration. Rays at
62% of thigh length (40% for the shorter festival hem) must reach the skirt itself at all
17 samples on both sides. Each sample also checks the festival shirt edges against
the posed body. The empty-handed travel coat turn is checked on every frame from 150
to 288, including the stop. Extreme combinations of motion and wind still need visual review.

Fine garment relief is visible up to 10 m on medium and 18 m on high and ultra.
Low omits the extra garment surface. It draws place relief at half its range, the street's
dressing to 46 m and window gardens to 26 m, all without shadows, and keeps skyline, stacks,
the added waves and mesh fire. Phones and touch browsers on low (`compact_world`) omit skyline,
stacks, relief, dressing and window gardens; a browser without worker threads has no skyline.

## Fire

The existing 2 m fire grid, timing and spell events feed `systems/fx/flames.gd`. A shared
mesh carries three closed, independently bent tongues, a solid spark and the quad still needed by
soft smoke and ground glow. The vertex shader selects the relevant pieces for each instance.
No flame image is needed. The bloom pool still reserves 48 tongues and 12 smoke slots.

The two parlours use seven fire cells and ten sparks over a bed of coals. The room trigger
includes a margin. The actual rooms are 16 m deep. In Fran's grate the inner opening extends
from z = −41.690 to −41.6175 m. Negative aspect selects sheltered fire and a negative swirl
confines the sparks. The shared 17.5 ± 1.1 cd light still reaches 12 m. Both inns retain their
existing light. Room changes hide the batch, an effects reset rebuilds its handle, and shutdown
releases live flame handles.

## Verification

Godot 4.7.2, Forward+ on Apple M5, high tier at 1920 × 1080. The probe ran 45 frames and three
bursts per view before and after the changes. Each GPU median uses 30 back-to-back draw samples.
The numbers are one paired run on one machine. Background load affects the timings and the probe
does not measure interactive frame rate.

| View | Before, ms | After, ms | Extra draws | After, MB of video memory |
| --- | ---: | ---: | ---: | ---: |
| meadow | 30.405 | 31.092 | 39 | 902.3 |
| wood | 56.113 | 57.996 | 38 | 1065.2 |
| city | 26.994 | 27.514 | 20 | 1055.6 |
| water | 35.613 | 37.037 | 42 | 911.0 |
| close | 37.090 | 37.825 | 40 | 903.5 |
| bay | 35.829 | 36.205 | 20 | 909.2 |

Twenty regression files passed 1,224 checks on the default run. Repeating the new suite on low,
medium and ultra and the climbing test on low added 196 passing checks. The captures use
1280 × 720, with four fixed-step takes of 240 frames each. No bad steps or time slips were recorded.
Wind, particles and passers-by may differ between captures. The renderer still reports resources
at shutdown. The performance probe reported 18 before and 16 after, plus RID warnings. The
headless physics test also reports a dummy renderer dependency on exit. Long sessions, other
devices and the combined work of the separate rendering branches remain unverified.

### Reproduce

Use a checkout with the imported assets and a fresh scratch directory. The capture probe writes
to `.tmp/sweep/img`. The continuous take also writes raw frames to its output directory.

```sh
tools/godot.sh --headless --path . --import
for tier in low med high ultra
do
  tools/godot.sh --headless --path . -s res://tests/runner.gd -- --only=test_filigree --quality="$tier" --nosave
  tools/godot.sh --headless --path . -s res://tests/runner.gd -- --only=test_tailoring --quality="$tier" --nosave
done
for suite in test_atelier test_canopy test_water test_wake test_fx test_world test_look \
    test_landforms test_magic test_player test_motion test_wand test_wall_pose test_sky test_weather test_marks test_smoke test_portrait test_physics
do
  tools/godot.sh --headless --path . -s res://tests/runner.gd -- --only="$suite" --nosave
done
tools/godot.sh --headless --path . -s res://tests/runner.gd -- --only=test_clip --file-timeout=900 --nosave
tools/godot.sh --headless --path . -s res://tests/runner.gd -- --only=test_wall_pose --quality=low --nosave
mkdir -p .tmp/filigree
tools/godot.sh --path . --fixed-fps 60 --disable-render-loop --disable-vsync --resolution 1x1 \
  --position -30000,-30000 -- --offscreen --size=1280x720 --nosave \
  --take=res://tools/audit/sweep/probe.gd --take-out=.tmp/filigree/stills \
  --probe-prefix=filigree_ --probe-setups=res://tools/look/filigree.json \
  --probe-only=sea_shore,river,hearth,harbour,gate,city_market,vfx_fire
for view in harbour market fire coat
do
  tools/godot.sh --path . --fixed-fps 60 --disable-render-loop --disable-vsync --resolution 1x1 \
    --position -30000,-30000 -- --offscreen --size=1280x720 --nosave \
    --take=res://tools/look/filigree_take.gd --take-out=".tmp/filigree/$view" --detail-view="$view"
done
tools/godot.sh --path . --resolution 1x1 --position -30000,-30000 -s res://tools/perf/probe.gd \
  -- --offscreen --size=1920x1080 --nosave --quality=high --perf-views=meadow,wood,city,water,close,bay \
  --perf-frames=45 --perf-bursts=3 --perf-own=0 --perf-out=res://.tmp/filigree/recheck.jsonl
```
