# Character, landscape and motion review

This pass was developed on `codex/atelier-flight` from `cffcdbb` in a separate worktree.
The branch uses the existing offline models, expression clips, map and input bindings. It uses the existing rest-mesh fitting recipe at export or on first use.
All added geometry is built in the client from the local source meshes. The patch contains no captured artwork.

## Shipping fitted meshes

The optional editor exporter in `addons/actor_export` runs `actors/rest_fit.gd` on the four outfits,
Fran, Saya, the two parents, the examiner and the innkeeper at package time. It replaces each selected GLB with a single compressed PackedScene under the original public
resource path via Godot's export remap. Material and animation dependencies keep their own paths. The local
source import is unchanged. The development build, a missing plugin and a failed replacement all retain the
same live recipe. Sleeve complexity stays tied to runtime quality. The city crowd uses this recipe too.
Stable scene and mesh subresource IDs keep otherwise identical packages reproducible for the desktop
updater. When changing the export, compare two Web packs and a Windows pack from the same import cache
with `shasum -a 256`. All three should match.

Run from client/ with an existing PCK at `.tmp/pack/game.pck`. A clean result prints the same twenty `[rig]`
lines in both runs. These cover material identities, mesh arrays, skin, expressions, the assembled rig,
and compatibility with the [light](look.md) and [hand clearance](player.md) data.

```sh
tools/godot.sh --headless --path . -s res://tools/ci/actor_pack.gd -- --nosave
tools/godot.sh --headless --path .tmp/pack --main-pack "$PWD/.tmp/pack/game.pck" -s "$PWD/tools/ci/actor_pack.gd" -- --nosave --packed
```

The apprentice’s knit and boot are complete overlapping meshes. The live and crowd fits tuck the inner
toe and ankle inside the boot and ease the upper overlap below the welt. This preserves the source coverage,
UVs and weights over the whole leg, including when the knee bends on the broom.

## What to compare

The [gliding screenshot](https://www.vpm.org/npr-news/2020-11-26/genshin-impact-is-free-to-play-fun-if-you-can-resist-opening-your-wallet)
and [dialogue screenshot](https://www.hoyolab.com/article/6166553) from Genshin Impact served as visual targets.
The useful cues are a legible silhouette at travel distance, distance between foreground greens and blue hills,
and facial planes readable in shade. The reference was published gameplay imagery. No reference game was run or extracted.

For hair construction, the [anime modelling curriculum, lessons 24–29](https://blender-secrets-school.teachable.com/p/anime-character-modeling-in-blender)
organises locks by volume and secondary splits. The [Blender to Godot character guide](https://codernunk.com/tutorials/complete-3d-character-guide/)
discusses swept profiles. The hair here follows the first: volumes, then locks, then points (see [Combed hair](#combed-hair)).

| Baseline observation | Change | Inspect |
|---|---|---|
| Shoulders pinched in the hand-held pose. The root seam came through the collar. | Resample both sleeves from 7 to 25 cross sections with quadratic weights. Ease the root into the bodice and bake the existing crease shade against the revised geometry. | Apprentice from front and side, arm lifts and seated poses |
| Specular bands merged in the silver hair. Thin features and dark eyes disappeared under the hat. | Comb the hair from separate locks, break the shine into strokes, shade the upper iris and retain catchlights. Warm the cheeks and lift bounced light in shadow. | Grass portrait, dusk back view, night close-up |
| Hat and bow read as flat sheets. | Sweep a cord along the actual outer UV loop. Add two enamel leaves, a raised pin and a pendant. Reuse skin bindings and cache per costume. | Turn the camera to check brim curl, hair tips and sleeve openings |
| Strong yellow greens and high-contrast foliage competed with the actor. | Cool and group grass colours, separate middle distances with a weather-dependent veil, warm cloud lips and lift bark in shade. Soften sharpening on strong edges. | Meadow, wood, city and aerial bay |
| The waterline appeared as a continuous white strip. | Break the foam with the existing wave field, add a light trace to the moving river, graduate gravel on banks and moderate the town's raked ridges. | River bend, low crossing and town |
| Landing squash varied with render time. Boots ignored the slope. | Solve the damped spring at the frame interval and feed two physics contacts into the animation modifier. | A long frame during landing and the arena slope |
| Flying across a high pool used ocean height. A glancing wall contact retained inward speed. | Use the live water plane in flight, swimming, teleport and splash logic. Project wall velocity onto its tangent and preserve vertical momentum. | Temporary lake and flight along a wall |
| Part immersion was linear at all angles. Floating props ignored the river's motion. | Integrate tilted box and cylinder cells and apply drag to velocity relative to the local flow. Share the dry-ground test with debris. | A tipped crate, a log, a raft and a removed pool |

## Face and expression pass

The [face modelling demonstration and chapter notes](https://www.youtube.com/watch?v=wvxmC9e8ql0)
link the eye, cheek, mouth and chin contours through proportional edits. The three supplied heads have coincident
surfaces with separate UVs. A common deformation field in `actors/portrait_mesh.gd` moves all six surfaces
and the 13 absolute expression targets together. It rounds the centre of each iris, tapers the outer cheek,
softens the nose, lifts the jaw tip by up to 4.5 mm and widens the smile. The fringe the silver-haired models carry
themselves (low and the swim outfits still show it) is swept off the pupil and its cheek curls are drawn back.

The transform is evaluated at the bind point and its three axis offsets. Normals use the inverse transpose of
that local derivative. Tangents are reprojected onto the new surface. UVs, indices, binding weights and blend
names keep their original order. The source GLBs are unchanged and each source mesh caches its derived mesh.
The expression tests inspect all vertices of all targets and the neutral head in both outfits and on Fran.
The modelling work changes proportions within the original topology. It keeps the authored rig and dialogue tracks.

The family supper uses the same camera distance as the main cast. In the father's source, a hard cheek
offset and a separate eye scale opened the socket under both eyelids. `actors/household_face.gd` reconstructs
the bind space before adding each of the thirteen original deltas. The new jaw, brow, eye opening and lashes
deform together and the displacement tapers to zero at the rear neck seam. `test_family_portrait.gd` checks
each target and rest with 288 frontal rays through skin and sclera. In the original rest pose 32 missed both.

`actors/household_tailor.gd` adjusts the fit of sleeves, waistcoat, hair and apron. Both parents and the innkeeper
keep this cut at all distances and qualities. Each has one extra near batch at medium and above, with waist and shoulder
weights taken from the actual garments. This is applied after baking the contact and lighting data.
The fitted sailor collars and piping follow the shoulder weights. The apprentice's blouse continues up to
the neck, and roots and ribbons are fitted to the actual crowns. `tests/test_cast_seams.gd` checks skin
weights, the open neck and scalp edges through every expression, the shirt front, hat and collar trim.
Rebuild the skin, clearance, ambient light and people caches when the rest meshes change.

`cel_head.gd` reads the final head from `skeleton_updated`. An earlier sample during `_process` saw the unmodified
animation. This offset the cheek and lip shading when the pose modifier tilted the head. A smaller idle tilt, a
cooler lower iris arc, sclera bounce, cheek hatching and a softer shadow cut under the hat help the eyes read
across rotations. A small lift of the outer lash is shared with the closing lid. The iris holds a navy perimeter,
a broken cold reflection and a lower fleck. A warm nose plane, angled cheek strokes and the separation between
teeth and tongue use the moving head frame or the original moving mouth. The expression reel cycles the full set at
0.4 seconds per key, with a neutral frame at each end.

## Combed hair

The models carry their hair as smooth shells with sawn-off ends. On medium and above `actors/groom.gd` puts combed hair
in their place: some sixty to a hundred ribbon locks per head, cut from a sheet of painted locks. As in the portraits a
lock is one soft mass that ends in a few pointed tips of different length, with dark grooves running into the gaps
between them. Neighbouring locks differ in value, the strands inside one hardly do: many equal thin stripes read as
combed nylon from a dialogue's distance.

- `tools/look/gen-hair.mjs` writes everything, always the same for the same input: `render/tex/hair_strands.png` (eight
  tiles: broad, slim and long locks, a wisp, one strand; r a strand's tone, 1 = a single light hair, g the grooves and
  the shaded flanks, b how it takes the gloss, a the lock's outline, whole down to where its points part) and
  `data/hair/<style>.bin` (points, normals, UVs, colours, bone names, weights). A style is a page of code: from the
  whorl or the parting a lock's spine runs over the fitted skull at a height given in millimetres, leaves it and falls.
  What would run into the head, the hat, the collar or the shoulder is pushed out of it, and `tuck()` draws back under a
  hat what would come through it (a ray per point). `tuft()` lays several locks along one flow that part toward their
  points: the fringes. `mirror()` changes the side of the parting.
- The generator reads the fitted figures from `.tmp/hair_forms`. **When a head, a hat or a collar changes its shape**
  (`actors/rest_fit.gd` and what it calls) run `tools/godot.sh --headless --path . -s res://tools/look/hair_forms.gd -- --nosave`
  and then `node tools/look/gen-hair.mjs`, or the hair keeps the old distance.
- Rules that hold for every style: a dark layer closes what lies on top of it, or skin shows between the locks; no edge
  of a lock dips under the cap (`capped`), or a dark tear shows on the crown; short strands cross the whorl of a bare head
  (`whorl()`), where all locks begin; a lock that starts under others stays under them until they end, or it cuts
  through them in a ragged edge; the outline
  belongs to the top locks, whose tips differ in length by centimetres. Her back is nine broad tresses that each narrow
  to one point, over two shorter dark layers. A tress hangs on one chain; the dark layers follow the two chains they lie
  between, so no slit opens when two tresses swing apart.
- `render/face_shape.gdshaderinc` moves a grown face in the shader, where the generator cannot see it: the forehead stands
  off the skull by some two millimetres on a woman and by eight on an older man, most of all just below the hairline. What
  lies on it therefore keeps off by eight to ten (the cap, the locks at a parting), and roots that must be seen start on
  the raised skin (`skin()`: the combed-back cut, the father's parting), or the skin cuts them off bluntly. A face that
  grows by another measure needs another look here.
- A parting between two locks that arch away is a valley with the dark layer at its bottom, from the front a bald patch:
  strands combed back along it fill it to just below its two sides (`short()`).
- As painted, a few slim points leave the outline of a short cut (`flicks()`). They run with the locks and begin inside
  them; across the flow, or with their root in the open, they read as twigs laid on top.
- Styles follow the portraits. `Groom.WORN` says what a model wears: `her` (apprentice, gown), `her_hat` (travelling, low
  under the crown), `fran`, `saya` (with the plait and its band; the flower girl wears it too), `bob` (the mother, the
  innkeeper), `bob_hat` (the examiner), `short` (the father: parted on his right, swept up and over to the left).
  `Groom.OWN` gives a person on a shared model a cut of his own, by cast id: `points` (the clerk), `bun` (the old witch),
  `knot` (a low knot with a swept fringe: one resident, the bookseller), and for the men `short_left`, `senior` (the same
  with grey temples: there the "shade" part is the second colour), `crop` (a thick fringe down to the brow), `spikes`
  (short, rough, grey) and `back` (combed back from a peaked hairline). The men share one base, `man()`: three rows of
  broad locks down to the nape, short sides, a barbed temple edge.
- The parts keep the models' own nodes and material names: the locks on `*_hair`, what lies under them on
  `*_hairShade`, the single hairs on `*_hairGlint` (near only), so `data/cast_colours.json` dyes them as before. The
  dyes are measured on the portraits. A minor person needs a row too: the web's tint multiplies the model's own brown,
  which comes out black. Her single hairs are a surface of the near detail batch.
- A single hair is a thread, not a ribbon: the mesh stores its middle line twice, the normal is its run and the vertex
  colour's g its half width in millimetres. The cel shader turns it to the eye and never draws it thinner than a pixel
  and a half; what it draws too wide it takes back in coverage, so threads fade with distance by themselves, and go out
  before they would break up into dots or where one runs straight at the eye.
- Her long hair hangs on the same five back chains and two side chains as the model's own, with the same shares of head,
  chest and spine by height, so the springs and the contacts of `actors/actor_pose.gd` work unchanged. The cast has no
  chains: there the hair hands over from the head to the chest below the jaw, and the shader stirs loose ends in the wind.
- The paint is `combed_colour()` in `render/cel_paint.gdshaderinc` (see [look.md](look.md)).
- `tests/test_groom.gd` checks the skins, that the irises stay free (Fran's left one stays hidden), that nothing leaves
  the hats, and the triangles.

## Wall and ledge pass

The [published climbing view](https://www.4gamers.co.th/news/detail/3143/genshin-impact-review)
was a reference for reading a pose from behind. The timings and contacts here are specific to the client's rig.
In the old side capture the wrists at 1.6 s reached only 0.24–0.27 m forward while the wall was 0.47 m away.
Both arms reached overhead even when stopped. The wall take uses a real 6 m collider in the test arena, drawn with
a fixed grid for judging slip. It drives the controller through the approach, ascent, pause, traverse and mantle.

- `actors/climb_pose.gd` drives diagonal pairs from actual travel. A full stride is 0.67 m vertically and
  0.56 m sideways. An anchor stays fixed through the support half. The recovery half sweeps to a point on the next
  support, lifting palm and boot clear of the surface. A stationary body lets the swing settle. During a jump the
  limbs make one launch and catch. The physics tick owns the rays. Hands use 28 mm and boots 167 mm offsets from
  the wall, measured at the wrist and ankle joints. A missing hit uses the wall's local tangent plane.
- The modifier sets a load-bearing pelvis, torso lean and opposite shoulder rotation. Analytic two-link chains use
  separate knee and elbow poles, fixed rest lengths and a small bend at full extension. Orient the palms and relax
  the fingers. Stow a visible wand during the grip and restore it on release. Leave dialogue targets alone.
- For a mantle record both the release edge and the final floor. Raise the body before moving across, brace on the
  lip, lift one knee and blend into the original step. The pleats transition to the same chest and spine weights as
  the waistband. The wall jump integrates the final fraction of its 0.36 s launch to reach its configured 2 m.
  On a wet grab start 0.24 m below the local surface, above the 0.30 m re-entry threshold.
- The travelling outfit has an additional normalized fold key on the outer shell, facing and hem. It gathers the
  lower panels by up to 152 mm while climbing and fades during the step up. The authored riding key stays intact.
  A city replay starts at (-2155.202, 30, -540) and uses the street's own wall colliders.
- In one high-tier run the worst difference between requested and solved joint positions was 0.5 mm over 750
  planted wrist and ankle samples during ascent, pause, traverse and descent. This measures joint targets on the
  planar fixture. It does not measure fingertip penetration on arbitrary terrain. The test also exercises a ladder
  at right angles, a jump, ledge support, teleport, a pre-hidden prop and taking hold from deep water.

## Rendering and geometry limits

- The two sleeves go from 864 to 3,456 triangles. Keep UVs, material and skin and reject an unexpected layout
  or a mesh containing shape keys. Additional close detail contributes 3,502 triangles to the apprentice,
  3,706 to the travelling outfit and 1,174 to Fran. Each batch has one or two surfaces and casts no shadow.
  It disappears beyond 8 m on medium and 14 m on high and ultra. Low keeps the original sleeves and omits the batch.
- Reuse the existing head transform for focus on high and ultra. A centred head must be between 0.35 and
  3.3 m away and the field of view below 45 degrees. Blur starts 0.62 m behind it with a 3.4 m transition.
  The follow camera starts at 60 degrees. Explicit story camera attributes always have priority.
- Split each outer grass ring into eight sectors for frustum culling. The two inner rings are still whole.
  Preserve blade counts, stable cell placement, clear zones and the mirror exclusion. There are extra draws
  and the primitive savings depend on the camera.
- Keep the existing flight speed and vertical limits. Two rays are sampled on the physics tick with 0.29 m
  above and 0.24 m below the boot. Drop the hips at most 0.105 m, fade contact between 3.7 and 6.5 m/s
  and release on jumps, rides, slides and warps. Explicit foot targets bypass the solve.
- Actual movement and sheltered wind feed the existing hair and clothing springs. The filtered component is
  capped at 6 m/s. The total including authored gusts keeps the original 14 m/s cap.
- `Immersion.box` evaluates the cumulative volume of three projected uniform intervals. `Immersion.cylinder`
  integrates a circular segment along a tilted axis. The existing sphere cap and per-cell force positions remain.
  Flow is sampled once per part update, scaled by bank coverage and ignored at elevated pools.

The `cliff_test` probe deliberately drives at a fixed height through the edge of a rock mass in Pillar Bay.
A downward hit at (1187.44, 99.42, -681.79) had a normal with vertical component 0.0644. The old landing
gate interpreted the drop in forward speed at this wall as a landing. It now requires a surface within
the player body's walkable angle, total horizontal speed below 5 m/s and clearance error between
-0.10 and 0.12 m. A replay ended mounted. Use this forced path as a collision regression only.

## Measurements

Godot 4.7.2 Forward+, Metal on Apple M5. Same six 1920 × 1080 high-quality views, 45 sampled frames and
three bursts per view. The probe estimates GPU cost from back-to-back draws, as Metal GPU timestamps are
unavailable on this build. Background load, changing ambient animation and world streaming affect the result.
Each column reports one run per revision. The second run preceded the final wall-only coat fold. Small differences can be run-to-run noise. The numbers do not measure
interactive frame rate. In particular the narrow-angle portrait effect is outside the normal gameplay views.

| View | GPU before, ms | GPU after, ms | Change | Draw calls | Primitives, M | VRAM, MB |
|---|---:|---:|---:|---:|---:|---:|
| meadow | 60.43 | 59.86 | -1.0% | 1187 → 1204 | 16.11 → 16.08 | 861.4 → 857.8 |
| wood | 63.85 | 63.11 | -1.1% | 1659 → 1674 | 24.68 → 24.58 | 1019.5 → 1024.5 |
| city | 33.05 | 30.98 | -6.3% | 1222 → 1232 | 15.80 → 15.80 | 1017.0 → 1021.7 |
| water | 52.76 | 52.44 | -0.6% | 2118 → 2137 | 25.90 → 25.83 | 898.6 → 911.7 |
| close | 44.29 | 44.42 | +0.3% | 2542 → 2565 | 16.11 → 16.17 | 886.3 → 899.0 |
| bay | 39.23 | 39.49 | +0.7% | 1082 → 1103 | 12.57 → 12.57 | 887.0 → 899.4 |

The forest remains the heaviest view. The close and bay views cost slightly more in this sample. Before further
increases in vegetation density, isolate the cost of shadows and reflections. Both benchmark runs printed
Godot teardown warnings about resources and RIDs, with 18 resources still in use at exit in each run.

## Reproduce

Use an asset-populated checkout. The groups of shots run in separate commands because the probe holds
story and weather state within a batch. Run captures one at a time as they share a scratch output directory.

```sh
tools/godot.sh --headless --path . --import
tools/audit/sweep/probe.sh face_ --shared --nosave --probe-setups=res://tools/look/atelier_face.json
tools/godot.sh --path . --fixed-fps 60 --disable-render-loop --disable-vsync --resolution 1x1 --position -30000,-30000 -- --offscreen --size=720x720 --take=res://tools/look/climb_take.gd --take-out=.tmp/atelier/wall --nosave
tools/godot.sh --path . --fixed-fps 60 --disable-render-loop --disable-vsync --resolution 1x1 --position -30000,-30000 -- --offscreen --size=960x960 --take=res://tools/look/expression_take.gd --take-out=.tmp/atelier/face --nosave
tools/audit/sweep/probe.sh portrait_ --shared --nosave --probe-setups=res://tools/look/atelier.json --probe-only=tailor,travel,dusk,night
tools/audit/sweep/probe.sh ride_ --shared --nosave --probe-setups=res://tools/look/atelier.json --probe-only=bay_flight,sea_skim,ridge_flight,cliff_test
tools/audit/sweep/probe.sh cast_ --shared --nosave --probe-setups=res://tools/look/char_setups.json --probe-only=fran_close,her_day,her_close,her_gold
tools/godot.sh --path . --resolution 1x1 --position -30000,-30000 -s res://tools/perf/probe.gd -- --offscreen --size=1920x1080 --nosave --quality=high --perf-views=meadow,wood,city,water,close,bay --perf-frames=45 --perf-bursts=3 --perf-own=0 --perf-out=res://.tmp/atelier-bench.jsonl --perf-shots
```

The take recorder emits 60 Hz RGB24 frames. For the travelling outfit, append `--climb-coat=1` to the wall
command and select a fresh output directory. The same command with `--climb-site=city --climb-coat=1`
and `--size=1280x720` follows a real facade instead of the grid. The facade continues above the end of the shot. Neither take writes a save.

The fourteen focused headless suites passed 833 checks on the default high tier. These cover
wall_pose (21), portrait (18), atelier (45),
look (224), sky (37), player (62), clip (28), physics (37), craft (92), water (90), wake (30), weather (58),
world (59) and smoke (32). The atelier suite also passed on low (35), medium (45) and ultra (45).

```sh
for suite in wall_pose portrait atelier look sky player clip physics craft water wake weather world smoke
do
  tools/godot.sh --headless --path . -s res://tests/runner.gd -- --only="$suite" --nosave
done
for tier in low med ultra
do
  tools/godot.sh --headless --path . -s res://tests/runner.gd -- --only=atelier --quality="$tier" --nosave
done
```

## Remaining review

Large-scale facial retopology, bespoke animation for every NPC, new building kits and a replacement
landscape bake remain outside this pass.
Subtle intersections are still possible on uncommon pose combinations. Compare the ordinary follow camera
as well as portrait shots. These tests cover a subset of the client on one machine. Other renderers and a full
campaign playthrough remain unverified. Changes on the parallel character, flora, sky and water worktrees
overlap several shaders and look settings. Recheck those changes with the same views before combining them.
