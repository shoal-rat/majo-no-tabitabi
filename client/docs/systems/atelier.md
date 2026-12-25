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

The game's own paintings (`assets/web/ui`: portraits and outfit plates) are the target for people and clothes.
The cues to keep are a legible silhouette at travel distance, distance between foreground greens and blue hills,
and facial planes readable in shade.

For hair construction, the [anime modelling curriculum, lessons 24–29](https://blender-secrets-school.teachable.com/p/anime-character-modeling-in-blender)
organises locks by volume and secondary splits. The [Blender to Godot character guide](https://codernunk.com/tutorials/complete-3d-character-guide/)
discusses swept profiles. The hair here follows the first: volumes, then locks, then points (see [Combed hair](#combed-hair)).

| Baseline observation | Change | Inspect |
|---|---|---|
| Shoulders pinched in the hand-held pose. The root seam came through the collar. | Resample both sleeves from 7 to 25 cross sections with quadratic weights. Ease the root into the bodice and bake the existing crease shade against the revised geometry. | Apprentice from front and side, arm lifts and seated poses |
| Specular bands merged in the silver hair. Thin features and dark eyes disappeared under the hat. | Comb the hair from separate locks, break the shine into strokes, shade the upper iris and retain catchlights. Warm the cheeks and lift bounced light in shadow. | Grass portrait, dusk back view, night close-up |
| Hat, collar, sleeves and coat read as flat sheets and hard cones. | Cut them anew after the paintings, see Clothes below. | Turn the camera to check brim curl, hair tips and sleeve openings |
| Strong yellow greens and high-contrast foliage competed with the actor. | Cool and group grass colours, separate middle distances with a weather-dependent veil, warm cloud lips and lift bark in shade. Soften sharpening on strong edges. | Meadow, wood, city and aerial bay |
| The waterline appeared as a continuous white strip. | Break the foam with the existing wave field, add a light trace to the moving river, graduate gravel on banks and moderate the town's raked ridges. | River bend, low crossing and town |
| Landing squash varied with render time. Boots ignored the slope. | Solve the damped spring at the frame interval and feed two physics contacts into the animation modifier. | A long frame during landing and the arena slope |
| Flying across a high pool used ocean height. A glancing wall contact retained inward speed. | Use the live water plane in flight, swimming, teleport and splash logic. Project wall velocity onto its tangent and preserve vertical momentum. | Temporary lake and flight along a wall |
| Part immersion was linear at all angles. Floating props ignored the river's motion. | Integrate tilted box and cylinder cells and apply drag to velocity relative to the local flow. Share the dry-ground test with debris. | A tipped crate, a log, a raft and a removed pool |

## Clothes

Clothes are cut when a model loads, in the rig's bind space (arms level), from the supplied meshes, and kept on the mesh, so a
second person of the same model costs nothing. The painting of each person is the pattern. No draw is added: a new piece stands in
the surface of an old one (the shawl in the row of beads, the linen collar in the blouse), only the two near batches come on top.
The two swim outfits take no part in any of this.

| file | what it cuts |
|---|---|
| `actors/hat_fit.gd` | the travel hat: a brim 62 cm wide that dips in front and rises at her left with a thin edge, a lining that closes over the hair, two rose bands laid on the crown, a few soft creases. `tools/look/dye.gd` paints the crown's cloth into the lowest quarter of `render/tex/witch_hat.webp` |
| `actors/garment_fit.gd` | the travel sleeves, slim to the elbow and then a bell of 15-17 cm whose folds open at the hem, with a paler lining that shows and its lower half on the sleeve chains; long folds down the coat's cape and skirt. Shell, facing and hem band and both shape keys take the same step, so the layers never cross. The cap of the sleeve goes with the chest, like the collar and the strap over it. The jacket gives way under the satchel, the cloak's left front edge lies on the skirt, and its top edge goes in under the jacket's waist, 2 cm deeper behind, where the jacket leans with her spine in a sprint. The satchel's strap crosses the turned collar on top of it, leather and brass come in one draw each, not 14, both sleeves together in one, not 8: a strip that gets a cord sewn on lies a whole sheet or two higher in the chart (`_shelve`), where needlework.gd finds it. Her pleated skirt, 10 cm longer than the model's (`_longer`). The nightdress: its own folds up to 3 times as deep towards the hem and the hem 3.4 cm wider all round, every layer by the same field (`_full_gown`) |
| `actors/fine_cut.gd` | low: the neck of her blouse closed on her throat (`plain`), or one looks past her skin into black ink · every tier but low: the folded linen collar, the silk bow with two loops and two tails, the finer coat with the hood's rose collar turned out over the shoulders to a point above the bow, and the round cords down its fronts; the coat with its trims and its brooch in two draws, not 16; the small plain parts (boots, their soles and rose cuffs, book, stitches; and all that is gold) in two draws, not nine, their colours in the points (`_small`), and the stones on her boots turned into gold buttons |
| `actors/cloth_folds.gd` | the cast: bell sleeves for Fran, Saya and the examiner, gathered ones for the mother and the innkeeper, a shirt for the father (`CUTS`, one row per person), long uneven folds down coats, skirts and aprons, the valleys deeper in colour. An apron is woven as fine as the skirt under it, or a knee comes through in a stride. The small stars of the witches' coats are turned onto the cloth |
| `actors/neckwear.gd` | the wrapped shawl and the gathered yoke, closed all round the neck, of the mother, the innkeeper and the townswomen on their models, the long knotted silk tie of Fran and the examiner, the examiner's jabot, the stand collars of both, Saya's shirt collar, cravat and waistcoat (yoke, tie, jabot and shawl on every tier, the rest on all but low), the men's open shirt collar with two points: its inside goes over to the neck (`_at_neck`), its leaf (`LEAF`) lies over the waistcoat all round. The shawl is laid out on the standing figure and taken back to the bind pose with the weights it will hang from; its ink lies 12 mm deeper than other cloth's (`outline.deep`), or it shows through the hem in single dots |
| `actors/cast_hat.gd` | the witches' hats: the crown grows out of the brim in one line, the brim's two sheets meet along the rim, and the silk bands lie on the crown, Fran's two wound aslant |
| `actors/household_tailor.gd` | which piece of the cast gets which cut, and its colour. Two weaves are kept on each mesh: the model's own for low and the crowd, a finer one for every other tier |
| `actors/waistcoat.gd` | the men, every tier but low: two armholes in the waistcoat (what lies in an ellipsoid round each shoulder is cut out, the last threads go out to its edge) with a cord along them; the strap over the shoulder takes its weights from the shirt under it (`_follow`), so it goes down with the arm instead of standing in the air, and round the neck it lies down on the shirt, under the collar (`_lie`); a man's shoulders under the sleeves are 9 mm slimmer (`slim`), or the skin comes out at their point; trousers woven finer so that they bend softly at the knee |
| `actors/bench_cloth.gd` | cloth of the cast in a seat: two shape keys, `bench` and `meadow`, fitted once to the sitting clips and laid on by `systems/cast/cast.gd`. Fran's and the mother's long clothes roll over the edge of the bench. The short skirt of Saya and the flower girl lies over the lap and is tucked in round the shins on a chair (`SHORT_BENCH`, `LAP_BENCH`). In the grass she sits on her heels ([motion.md](motion.md)) and it is spread round her like a bell (`SPREAD`), with the tails of the jacket, their piping and the ends of the belt lying out on it (`OVER`, `TAILS`) |
| `actors/garment_fit.gd` `_tights` | whoever wears that short skirt (Saya, the flower girl, children, riders over the city): the knit of the stockings goes up over the thighs and short trousers of the same knit close them above. No skin is drawn below the belt, so no pose and no camera can show any |
| `actors/cloth_grid.gd` | a panel read as rows and columns whatever order the importer gave the vertices, woven finer through its own threads and written back with fresh normals |
| `actors/costume_detail.gd`, `actors/needlework.gd`, `actors/household_details.gd` | the near batches: the cord round the brim, pipings, seams, linen inner cuffs, the men's silk scarf (one gathered sheet from the split of the collar into the waistcoat, `SCARF`; it goes with the breast above and the waist below), the shawl's rolled hems, the innkeeper's key |

- A fold is a field over the place: a point's step depends on where it is and on nothing else. So a coat, its lining and its trims
  keep their distances without knowing of each other. A band or a stitched star lies 3 mm out on its cloth, because its coarser
  thread would cut through the curve.
- A shallow fold only shows near the edge of the cel light, so the valleys also carry a tint in the vertex colour (`VALLEY`).
- The cast's coats, skirts and aprons hang from the ten skirt chains with the share their hips and thighs carried
  (`Actor._drape_long_cloth`, [player.md](player.md)), so they swing in a walk instead of turning with the pelvis.
- To change a cut, change the tables at the top of these files; `tests/test_atelier`, `test_tailoring`, `test_pleats`,
  `test_filigree`, `test_cast_seams` and `test_clip` hold the seams, weights and clearances, `test_hems` and `test_short_lap` that nobody
  looks under a hem.

## Faces

All the people wear one head: one mesh, six surfaces (skin, white, iris, lights, lashes and brows, mouth), 13 dialogue
shapes. A person is a row in `data/faces.json`. `actors/faces.gd` puts the row on an actor and
`render/cel.gdshader` draws it. No mesh is copied, so the shapes, the seam at the neck, the skinning cache and the
light bakes are the same for everybody.

| File | What it holds |
|---|---|
| `data/faces.json` | `faces`: a row per person, completed from `base` · `folk`: people of single scenes, a face between two others (`of`) with their own eyes, brows and age · `rigs`: the person a model stands for on its own · `smiles`: per rig, how far a laugh opens and where the lips meet · `lids`: per rig, how high the upper lid lies over the middle of the iris, and half the iris' height |
| `actors/faces.gd` | `wear(root, who)`, `row(who)`, `passer(rig, name)`: one set of materials per person, shared by every copy |
| `render/face_shape.gdshaderinc` | moves the head's points in bind space: lids, eye height, iris, nose, lips, jaw. Read by the cel shader and by the ink hull |
| `render/face_paint.gdshaderinc` | lashes and brows as inked shapes, the painted iris, the white, the skin with its few lines, the shade of the hair on it, the inside of the mouth |
| `render/tex/face_lines.png` | the lines on the skin, painted by `tools/look/face_map.py` (r ink, g rose, b a grown face, a an old one) |

A row: `eye` taller, wider, outer corner up, whole eye up · `lid` upper lid lowered, lower lid raised, iris size, eyes
apart · `mid` nose up, nose forward, mouth wider, mouth up · `jaw` chin down, jaw wider, cheeks wider, brow ridge · `lip`
corners up, one corner less, hollow cheek with the corner of the jaw, brows behind the fringe · `lash` weight, points, wing, lower lid · `brow`
weight, arch, inner end up, whole brow up · `skin` blush, grown lines, old lines, lips · `more` beard, pupil, lights ·
`grow` a grown head: features up, jaw drawn in to a narrow chin, chin longer, a man's bones (a ridge on the nose, a broad chin) ·
`head` size of the head on its bone, neck longer · `tan` what the weather took off the skin, on face, neck and hands alike · the
colours of the iris (`deep`, `clear`, `pool`), of lashes, brows and skin (`tone`). Lengths are metres in the rest pose, the rest
shares.

- Grown men: the source head is a girl's. `grow` lifts eyes, nose and brows by up to 20 mm over a longer jaw that runs from the
  ear straight to a broad chin (a corner in it reads as a hexagon, a full curve as an egg), and `head` makes the whole head 8 to
  12 % smaller for the body. Thin washes paint the bones: the hollow under the cheek, the corner between brow and nose, the ball
  of the chin. Under the jaw the shade is a band of even width along the bone, from the chin to the ear. Grown women have a little of both:
  features up by 3 to 6 mm (the old witch 9), a head 4 to 6 % smaller. It is a scale on the bone, so hair, hats and the skin of
  the neck follow. The clips only turn bones, nothing writes it back. The shaders divide the shape by that scale.
- Men's ears (`face_ear`, from a `grow` with more than half a man's bones): the head has an ear, but in one flat tone it is a
  flap. Shell, rim and lobe are drawn on it in head coordinates; hair must leave it free from the eye line down.
- The colours are what goes into the tone curve (`render/post.gdshader`), and it deepens dark blues and violets: a muted
  `#5f62a0` in the row is the violet blue of the painting on the screen. Lashes and brows of the bareheaded stand in the sun, those
  under a hat or a fringe in the shade, at a fourth of its light: judge a colour on the person who wears it.
- Between closed lids the white and the rim of the lids take the colour of the lashes (`face_mood` y and z, how far each eye is
  closed): no thread of white shows in a blink.
- The shape fades out at z 24 mm: the ring of 228 points where head and body meet is behind it (`test_faces.gd`).
- A lowered lid is a share of its height over the other one. A blink therefore still closes on the line, whoever blinks.
- Lashes and brows are the ribbons of the model. The upper lash and the brow are painted on their ribbon, which only makes room
  for them: `face_lash` is the distance in mm to a line that swells toward the outer corner (`face_lash_line`) and to the three broad
  points that leave it there. On women and girls the line is as heavy as in the portraits, a sixth of the iris' height (`lash`
  1.3 to 1.7; men 1 or less): thinner, the lit skin eats it from a metre on. `face_brow` the distance to one stroke, widest at a third and running out into a point. They are cut like the locks
  of the hair, over the samples of a pixel (`Look._cel_strands`), so they stay drawn lines at 0.7 m; points modelled in the ribbon
  came out as steps. The lower lid is pushed into shape in the vertex stage. All that is drawn on a face, the eyes too, takes the
  light and the bounce of that face, not of its own normals: under a brim lashes went black, brows navy, the white of the eye grey.
- The lit skin is no single tone: toward the cheeks and the jaw it turns to rose, more on the side away from the light, as in the
  paintings.
- The ink round a face (`render/outline.gdshader`) is thinner than a pixel from two metres on, and a line like that breaks into
  black dots, most of all down a profile. There it is drawn a pixel wide and as much paler (`v_ink`).
- The hair throws its shade on the skin (`face_fringe`). For every style `tools/look/gen-hair.mjs` writes what hangs before the face as
  seen from the front, 128 × 128 over 19.2 cm. The shader looks it up a centimetre toward the key light, so the shade has the shape
  of the locks and wanders with the sun. The map sits in the skin's unused `strand_tex` and is found through the `cut` that
  `groom.gd` leaves on the head. Without combed hair (low) the forehead keeps an even rose shade.
- Brows are drawn over the fringe: they move 4 cm along the line of sight. Hats, hands and the far side of the forehead still cover them.
- The iris is painted in its own chart, as in the paintings: nearly black under the lid, deep round the pupil, clear flanks, a pool
  of light at the foot, dark sides, a soft upright pupil, two lights just under the lid. `Faces.row` works out where the lid
  crosses the iris (`lids`, less the person's lowered lid) and hands it over as the fourth number of `more`: lights and shade
  hang from that line, so a father with half-lowered lids has his lights too. The shade sinks with the lid (`face_mood`), and
  the pool gives a little light of its own, or an eye under a hat goes dull. The lights surface of the model draws nothing
  any more, so they close with the lids. A painted iris stands upright, three quarters as wide as high, and hides its foot behind the
  lid: `face_shape` part 3 makes the disc narrower than tall, and the `lid` rows are shaped until no white shows under it (white all
  round is a startled face). White is left at the outer side alone; toward the nose it runs out into skin (`face_white`), and the edge
  of the lower lid is skin, not a pale rim (`face_skin`).
- Most eyes hide the foot of the iris' disc, so its dark rim follows the lower lid there (`face_over_lid`); without it the pool of
  light runs into the white. A thin soft line lies under every eye. While a smile closes the lids, the shade on the strip of iris
  between them gets lighter and its lights go out: under the full shade it is a black bar with two white dots.
- The hair's shade on a man's forehead is averaged over five taps (`cropped`): the many small tips of a short hairline threw a
  row of teeth. A row of teeth in a laugh ends in shade before the corner of the lips (`face_mouth`, `aside`).
- The band of light on combed hair lies round the crown; under a hat it lies below the brim (`combed_colour`, `hat`). Neighbouring
  locks stay close in value, the thin lines part them: further apart they read as stripes.
- A lock that ends in a hem uses the strand sheet above its split points (`v` to 0.60) and keeps its width down to the last fifth.
- Lashes, skin (`tan`) and iris colours are measured on the painted portraits (`textures/ui/ui_portrait_*.webp`), solved back through the tone
  curve. A new person with a portrait gets the same treatment, not a guess.
- The rim where the lids turn inward carries on the white, so an eye seen from the side has no dark wall.
- A beaming mouth (`face_smile`): the dialogue shape parts the lips by 4 mm, as much as the teeth fill. With joy above a third the lower
  lip sinks 5 mm further, the tongue comes up behind it, and the teeth are a band under the upper lip. `smiles` holds the line
  between the lips of each rig (heads are fitted differently): what lies below it moves. Another fit of a mouth means new numbers there.
- The hollow of the mouth comes up to the corners of the lips in every shape, so from the side nobody looks past it. An open
  mouth takes the light of its face, not of its own hollow (`light()` in `cel.gdshader`): under a brim it was nearly black. The line of the
  lips is drawn on the skin and parts with them.
- Under a hat the fringe and the top of the forehead lie in a soft shade that ends 6 cm below the brim (`Look._brim` measures its
  height in front, `brim_y` in `cel.gdshader`), whatever the sun does: the real shadow edge would cut across the eyes.
- The Compatibility renderer carries 16 varyings at most and `cel.gdshader` is that full: lashes and brows borrow the hair's
  `v_strand`. One too many and every person is grey on the web and on Android, with no word on the desktop
  (`test_shader_names.gd` counts them).
- `cel_head.gd` hands the actor's joy to the shader (`face_mood`): closed eyes arch upward, the cheeks warm and take their
  strokes. Without joy the cheeks have a soft wash and no strokes.
- Passers-by of the errands get a face between two people of their rig (`Faces.passer`), always the same for the same name.

A new person in the cast needs a row (`test_faces.gd` names whoever has none): a `folk` line for a scene, a row of its own for
somebody one meets again. Copy the nearest one, change the numbers, look at blink, joy, sorrow, surprise and speech at 0.7, 2
and 5 m. The mesh fit below stays the base for everybody on that rig.

### The fitted head

`actors/portrait_mesh.gd` moves all six surfaces and the 13 absolute expression targets of her head and Fran's through one field.
It rounds the centre of each iris, tapers the outer cheek, softens the nose, lifts the jaw tip by up to 4.5 mm and
widens the smile. The transform is evaluated at the bind point and its three axis offsets. Normals use the inverse
transpose of that local derivative. Tangents are reprojected onto the new surface. UVs, indices, binding weights and
blend names keep their original order. The source GLBs are unchanged and each source mesh caches its derived mesh. The
expression tests inspect all vertices of all targets and the neutral head in every outfit and on Fran.

The fringe the silver-haired models carry themselves (low and the swim outfits still show it) is swept off the pupil and its
cheek curls are drawn back.

The men's rig: in the source a hard cheek offset and a separate eye scale opened the socket under both eyelids.
`actors/household_face.gd` reconstructs the bind space before adding each of the thirteen original deltas. The displacement
tapers to zero at the rear neck seam. `test_family_portrait.gd` checks each target and rest with 288 frontal rays through skin and
sclera. In the original rest pose 32 missed both.

`actors/household_tailor.gd` adjusts the fit of sleeves, waistcoat, hair and apron. Both parents and the innkeeper
keep this cut at all distances and qualities. Each has one extra near batch at medium and above, with waist and shoulder
weights taken from the actual garments.
The fitted sailor collars and piping follow the shoulder weights. The apprentice's blouse continues up to
the neck, and roots and ribbons are fitted to the actual crowns. `tests/test_cast_seams.gd` checks skin
weights, the open neck and scalp edges through every expression, the shirt front, hat and collar trim.
Rebuild the skin, clearance, ambient light and people caches when the rest meshes change.

`cel_head.gd` reads the final head from `skeleton_updated`. An earlier sample during `_process` saw the unmodified
animation, which offset the paint of the cheeks when the pose modifier tilted the head. The expression reel cycles the full set at
0.4 seconds per key, with a neutral frame at each end.

## Combed hair

The models carry their hair as smooth shells with sawn-off ends. On medium and above `actors/groom.gd` puts combed hair
in their place: some sixty to a hundred ribbon locks per head, cut from a sheet of painted locks. As in the portraits a
lock is one soft mass that ends in a few pointed tips of different length, with dark grooves running into the gaps
between them. Neighbouring locks differ in value, the strands inside one hardly do: many equal thin stripes read as
combed nylon from a dialogue's distance. In a fringe and at a hem most locks take only the upper part of the sheet (`WHOLE`)
and close to one point, like a brush: several equal points side by side read as the teeth of a saw. Such a lock keeps its width
to just before the end and closes like a leaf; eased at the tip it ran out into a wire.

- `tools/look/gen-hair.mjs` writes everything, always the same for the same input: `render/tex/hair_strands.png` (eight
  tiles: broad, slim and long locks, a wisp, one strand; r a strand's tone, 1 = a single light hair, g the grooves and
  the shaded flanks, b how it takes the gloss, a the lock's outline, whole down to where its points part) and
  `data/hair/<style>.bin` (points, normals, UVs, colours, bone names, weights). A style is a page of code: from the
  whorl or the parting a lock's spine runs over the fitted skull at a height given in millimetres, leaves it and falls.
  What would run into the head, the hat, the collar or the shoulder is pushed out of it, and `tuck()` draws back under a
  hat what would come through it (a ray per point), but never into the skull: from behind and below one sees her crown under the brim, up to 65 mm over the head's centre. Above that the hat's lining is the limit. `bang()` is one crescent from the crown over the forehead, `tuft()` lays
  several locks along one flow that part toward their points. `mirror()` changes the side of the parting. `fringe()` draws the
  map of what hangs before the face.
- The generator reads the fitted figures from `.tmp/hair_forms`. **When a head, a hat or a collar changes its shape**
  (`actors/rest_fit.gd` and what it calls) run `tools/godot.sh --headless --path . -s res://tools/look/hair_forms.gd -- --nosave`
  and then `node tools/look/gen-hair.mjs`, or the hair keeps the old distance.
- Rules that hold for every style: a dark layer closes what lies on top of it, or skin shows between the locks; no edge
  of a lock dips under the cap (`capped`), or a dark tear shows on the crown; short strands cross the whorl of a bare head
  (`whorl()`), where all locks begin; a lock that starts under others stays under them until they end, or it cuts
  through them in a ragged edge; the outline
  belongs to the top locks, whose tips differ in length by centimetres; on the back of a bob they are of unequal width and lean
  in runs of a few (`roundCut()`), or it is ribbed like a pumpkin. Her back falls to the hips: thirteen broad tresses,
  each with a slimmer one beside it, run in one slow wave and roll up at the end, over two shorter dark layers; two slim ones a
  side leave the mass behind the shoulder and swing out. When she bows or runs the long hair swings away from her head: four broad
  locks behind each ear follow both by halves (`hold` 0.75 down to 0.22) and close the seam, and the dark layers are nearly as light as
  the rest above the shoulder (`bared`), or a dark patch opens there. A tress hangs on one chain; the dark layers follow the two chains they
  lie between, so no slit opens when two tresses swing apart. The short locks beside them lift less (`hold`) and end close to the
  mass, or their ends stand out of it like thorns in a run. Fran's back is built the same way, straighter.
- `render/face_shape.gdshaderinc` moves a grown face in the shader, where the generator cannot see it: the forehead stands
  off the skull by some two millimetres on a woman and by eight on an older man, most of all just below the hairline. What
  lies on it therefore keeps off by eight to ten (the cap, the locks at a parting), and roots that must be seen start on
  the raised skin (`skin()`: the combed-back cut, the father's parting), or the skin cuts them off bluntly. A face that
  grows by another measure needs another look here.
- A parting between two locks that arch away is a valley with the dark layer at its bottom, from the front a bald patch:
  strands combed back along it, as light as its two sides, fill it to just below them (`short()`, `parted()`). Both sides of a parting begin at the hairline
  (`parted()`): begun on the crown they leave the temple bald. Where a parting ends, and on the whorl of the mop, all roots meet in a dark
  knot: three strands rise from its floor and run over it. Short barbs before the ear begin in a point and in the colour of the sides
  (`man()`); a blunt dark root is a fleck on the temple.
- As painted, a few slim points leave the outline of a short cut (`flicks()`). They run with the locks and begin inside
  them; across the flow, or with their root in the open, they read as twigs laid on top.
- Styles follow the portraits. `Groom.WORN` says what a model wears: `her` (apprentice, gown), `her_hat` (travelling, low
  under the crown), `fran`, `saya` (straight pointed strands over the brow in six loose tufts, the forehead between them; the plait and its band; the flower girl
  wears it too), `bob` (the mother, the
  innkeeper), `bob_hat` (the examiner: the sweep down past the outer corner of the eye, the hem on her cape's collar, which would push
  longer hair outward), `short` (the father: parted on his right, swept up and over
  to the left).
  `Groom.OWN` gives a person on a shared model a cut of his own, by cast id: `points` (the clerk: the bob, longer, the sweep
  down to the eye), `bun` (the old witch), `knot` (a low knot, waves let go beside the face: one resident, the bookseller), and
  for the men `short_left`, `senior` (the same with grey temples: there the "shade" part is the second colour), `crop` (a young
  man's mop, from the crown to every side, down to the brow), `spikes`
  (short, rough, grey) and `back` (combed back from a peaked hairline). The men share one base, `man()`: three rows of
  broad locks down to the nape, short sides, a barbed temple edge. `back` and `spikes` are laid with `brushed()`: rows of locks
  from the hairline over the head, each row starting under the one before it.
- The parts keep the models' own nodes and material names: the locks on `*_hair`, what lies under them on
  `*_hairShade`, the single hairs on `*_hairGlint` (near only), so `data/cast_colours.json` dyes them as before. A cut without
  one of them takes that node away, or the model's own strands stand in the new hair like needles. `gone` takes other parts off a
  model: the older hair of the apprentice, the stars under Fran's brim (white specks at any distance; her portrait has a plain brim). The
  dyes are measured on the portraits. A minor person needs a row too: the web's tint multiplies the model's own brown,
  which comes out black. Her single hairs are a surface of the near detail batch.
- Loose single hairs are few, half a millimetre wide or more, and leave the hair below the jaw, never across a fringe or a sweep, where
  they read as scratches: many thin ones share a pixel's
  samples and come out as dotted lines or a pale veil, on a crown they read as wire.
- A single hair is a thread, not a ribbon: the mesh stores its middle line twice, the normal is its run and the vertex
  colour's g its half width in millimetres. The cel shader turns it to the eye and never draws it thinner than a pixel
  and a half; what it draws too wide it takes back in coverage, so threads fade with distance by themselves, and go out
  before they would break up into dots or where one runs straight at the eye.
- Her long hair hangs on the same five back chains and two side chains as the model's own, with the same shares of head,
  chest and spine by height, so the springs and the contacts of `actors/actor_pose.gd` work unchanged. The plait and the lock before
  her shoulders are a kind of their own in the springs (`actor.gd`, kind 4): they lie in the lee of her chest, feel three tenths of the
  way she goes (`LEE`) and rest on a bar before the shoulders (`BREAST`). Out in the wind they swung through the sleeve and came out of the
  hair behind her as thorns. The cast has no
  chains: there the hair hands over from the head to the chest below the jaw, and the shader stirs loose ends in the wind.
- The paint is `combed_colour()` in `render/cel_paint.gdshaderinc` (see [look.md](look.md)).
- `tests/test_groom.gd` checks the skins, that the irises stay free (Fran's left one stays hidden), that nothing leaves
  the hats, and the triangles.

## Wall and ledge pass

The timings and contacts here are specific to the client's rig.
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
- What a cut wants of its ink line it writes on its material as `outline` (a dictionary of the outline shader's knobs, read by
  `Look.apply`): `deep` sets the hull that many metres behind the cloth, so the gown gets one line round it and none along each fold.
- Over a bent leg the nightdress is drawn straight from the belt to the knee and falls plumb from there (`voile_drape._plumb`); a low
  stance otherwise stands round her like a barrel.
- The nightdress has no such key. On a wall `actors/voile_drape.gd` lays its rows over the raised thigh as over a lap, rolls each
  row with the higher knee and turns its long side along the line between both knees. In a run each row is held outside
  both legs instead, rounded over the knee but never inside the row's own extent (`tests/test_clip._running_hem` samples a run on
  the flat and the climb).
- Flat trim (`FLAT` in `actors/actor.gd`: cords, stitches, welts, soles, gems, hat bands) throws no shadow of its own. It lies on
  cloth that does, and every piece of it cost a draw in each shadow split.
- In one high-tier run the worst difference between requested and solved joint positions was 0.5 mm over 750
  planted wrist and ankle samples during ascent, pause, traverse and descent. This measures joint targets on the
  planar fixture. It does not measure fingertip penetration on arbitrary terrain. The test also exercises a ladder
  at right angles, a jump, ledge support, teleport, a pre-hidden prop and taking hold from deep water.

## Rendering and geometry limits

- The two sleeves go from 864 to 3,456 triangles. Keep UVs, material and skin and reject an unexpected layout
  or a mesh containing shape keys. Additional close detail contributes 2,130 triangles to the apprentice,
  1,884 to the travelling outfit and 1,174 to Fran. Each batch has one or two surfaces and casts no shadow.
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
