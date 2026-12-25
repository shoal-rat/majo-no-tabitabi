# Water: the sea, the shores, the rivers, the lakes and the pools

One shader, `render/water.gdshader`, draws every open water. One grid round the camera is the sea, and with it the
rivers and the big lakes, which all lie on the sea's plane (y = 0); pools that rock holds higher up are discs at their
own level. A pixel goes: how deep it is here and what lies behind it → the waves' slope → the body (the bed seen
through the water, the water's own colour) → foam → reflection by angle (sky, mirror, rider) → sun and Moon.

The look changes no fact of the game. Heights, swimming, rafts, ice and the elements ask `level_at`, `is_water`,
`flow_at` and the ground.

## Places it learnt from

| place | what the water took from it |
|---|---|
| Shoal Bay, Anguilla; the sand banks of the Maldives | the walk of colour out from a beach: sand, aqua, turquoise, teal, blue within two or three hundred metres, reaching further out here than there |
| Navagio, Zakynthos | milky green to ink within a few metres under pale cliffs: the Pillar Bay |
| Haukland, Lofoten | lace in two or three lines, wet sand dark behind each |
| the Soča, Slovenia | green rivers that show their stones close by and mirror the bank farther off |
| Five Flower Lake, Jiuzhaigou | a lake clear underfoot and a mirror at its far side |
| Yuanyang, Yunnan; Tegallalang, Bali | flooded rice in steps, each holding its piece of sky |

## Files

| file | what |
|---|---|
| `systems/water/water.gd` | the surfaces, levels and hooks (its head lists the calls), the flow map, the calm waters, the rings; owns the mirror, the sky probe and the broom's water |
| `systems/water/mirror.gd` | the planar mirror and the rider's portrait |
| `systems/water/sky_probe.gd` | the sky along the reflected rays |
| `systems/water/pressure.gd`, `render/water_pressure.gdshader` | the wave field under a skimming broom |
| `systems/water/{air_trail,drops,plume}.gd`, `render/{water_plume,water_drop}.gdshader`, `render/water_light.gdshaderinc` | the air behind her, the drops, the spray and the light on them |
| `render/shore.gdshaderinc` | the surf, the lace of the foam, wet sand, flooded rice beds: shared with `render/terrain_body.gdshaderinc` |
| `render/fountain_stream.gdshader` | the hometown's fountain (`systems/story/client/fountain.gd`) |
| `systems/water/sea_tiles.png` ← `tools/water/sea_tiles.py` | two tileable maps: slopes, height, caustics · foam lace, froth, patches, threads |
| `systems/water/shelf.png` ← `tools/water/shelf.py` | metres off the coast, and which waters land closes in |

## Depth and colour

Depth is the ground's own height under the pixel (the terrain's data texture), not the length of the eye's ray, so a
shallow is turquoise from every angle. Things standing in the water count through the depth buffer.

- **Body.** Aqua over sand, turquoise from 2.6 m, teal from 9 m, blue from 21 m, the deep from 44 m. The bed falls off
  within 30 m of the beach, too fast for that walk of colour, so the depth counted also goes by the metres off the coast
  (`shelf.png`): a pale shelf for 12 m, full depth from 240 m, the deep from 680 m, each bent by noise into banks and
  tongues, with weed and sand between them.
- **Bed.** What the screen holds behind the water, bent by the waves, softened with the way through and robbed of its red
  first. Caustics lie on it down to 1.6 m and fade out by 5 m, and with a low sun, whose light hardly gets into the water.
  They stop on steep rock, where a pixel would hold more than one of their threads, and where the bed lies nearly edge on
  to the eye: there they only made scratches.
- **Fresh water** (rivers, lakes, waters closed in by land) is greener and darkens to a deep lake colour.
- **Horizon.** The last two degrees take the light of the air above them, so the sea ends in the sky's own colour. Clouds on
  the skyline colour this last strip only; the far sea below it, as one sees it from the broom, takes the clear air. At
  dusk and under cloud half of that stays the sea's own mirror, or the bright band would lift far islands off the water.

## Waves

One baked wind sea (`sea_tiles.png` layer 0) is laid at crossing angles in sizes that never line up: 59 and 43 m, close
by also 14.3 and 4.7 m, from 45 m on 251 and 173 m. The two middle ones stop where a pixel is longer than their waves.
A slow noise bends the crests, breezes cross the water in patches 600 m wide, and shallows, bays and rivers lie
flatter. A lake is a mirror between two breezes and ripples a little where one crosses it. Five trains of swell
(`w_swell_h`, on the CPU `swell_at`) lift the mesh within 380 m, are shaded farther out and carry floats and drops.
Close by, the tilt toward the eye settles into a few tones with soft edges, like brush strokes. From wind 1.2 up, gusts
far from the coast break the highest crests into white lips.

The sea's grid has 128² cells (96² on low), 2 m apart in the middle and 4500 m out at the rim. While the broom presses the
water a finer one takes its place (176², 152², 120² cells, 0.48 to 0.65 m apart in the middle).

The surface runs on its own clock (`w_time`, wrapped at 3600 s). `--water-clock=S` holds it for a still, and
`--water-debug=N` shows one part of the shader (`debug_view`).

## Light

- **By angle.** Looked down on, water shows its bed and body; flat, it shows the sky and the banks. A rough sea never
  closes to a mirror: its slopes too fine to draw widen the glitter and dull the reflection.
- **Glitter only where the sun stands.** A point sparkles when the slope a facet would need to mirror the sun is one the
  sea has (`w_glints`): dashes a pixel or two high that flare and go, a star now and then, a cool sheen between them.
  Near the eye, a face that mirrors the disc itself flashes. By night the Moon draws its own path in the same way.
- **The sky's clouds** come to the open sea along a calmer ray, spread upward over three taps, with a third of the open
  sky's light in them. With each wave's true ray the sea cut the clouds into grain; whole, they stood on it as white posts.
- **The eclipse** lies in a calmer copy of the surface: the dark Moon and its golden ring.

## Shore

Water and ground ask the same function for the same place (`mv_surf`), so foam runs from the sea onto the sand and back
without a seam. Every 7 s a wave starts 15 m out, comes in over 1.75 periods, runs up as a clear sheet to 0.4 m above still
water and slides back over 1.15. Three are under way at once, and each stretch of beach has them at its own time. The front
comes in rounded tongues with sharp cusps between them (`mv_tongues`), its lip torn into bubbles, with a little shade on
the water before it. The tongues stay shallower than they are wide: seen along the beach a deeper one turns into a hook.

Foam is a net of bubbles whose holes close as it thickens (`mv_lace`), drawn wider farther off so its holes keep their size
on the screen. Thick foam has tones of its own, white heaps over pale aqua hollows (`mv_foam_tone`). The sand stays dark to
a hand above where the highest waves turn. On rock only threads are left.

Round everything that breaks the surface (rocks, piers, hulls) foam gathers in a ring found from the depth buffer, within
300 m of the eye and 110 m of the coast. Low feels for nothing: there a strip round each cliff's foot carries the same ring
(`landforms.gd` `_foot_foam`, `render/falls.gdshader` mode 4).

Rivers, lakes, closed bays and the sheltered rounds have no surf. Fresh water laps at its bank in a thin broken line. The
rounds are the lake, every region with a `calm: [x, z, r]` row in `data/map/regions.json` (a tidal flat), four at most, and
the trial basin while it is flooded (`calm_at`).

## Rivers

`water.flow_image()` lays the current over the world once after its setup, 640² texels of 8 m: velocity along the river's
line (4 / (depth + 1.2) m/s, 0.7 to 2.8), river weight (1 between the banks, 0 at 22 m past them, 0 inside the lake),
metres off the coast. Lines, widths and the lake come from `data/map/regions.json` where the ground was cut anew, else
from the world's own data. `flow_at(x, z)` reads it back for rafts and debris.

The shader draws running water in patches of 5 m that each keep one heading and slide with it: ripples drawn out along
the current, and threads of foam that bend round what lies on the bed. Behind a stone the threads gather into a tail.

## Mirror

`systems/water/mirror.gd` draws the world above the plane from the reflected camera, for all water on the sea's plane, or, while she is
near a lake that lies higher (`water.plane_near`: at least 18 m across, within 150 m of its edge, not behind her), for that
lake: the plane moves there and its picture fades in within half a second. One plane at a time.
Pools higher up, the GL renderers and Low, which has no mirror, walk the reflected ray through the picture on the screen
instead (`w_walk`): 15 steps, on Low 10 wider ones, on a phone on Low none.

- It draws no sky, no water, no grass rings and no fx, is lit by its own sun without shadows, and clears to alpha 0: its
  alpha says where something stands, and the water shows the sky everywhere else. Things under the plane are fogged with a
  marker colour that the water takes out again.
- The reflected camera stands below the bed and looks up through it. The ground's back faces let it out, but a shelf before
  the far bank is a front face and would hide that bank's whole picture. So the ground's shader drops the drowned ground by
  60 m for this camera (`render/terrain_body.gdshaderinc` `vertex()`).
- **What stands only in the water** is on `BELOW_LAYER`, which the mirror draws and the view does not (`sky.gd`); what the water
  must not show is on `SKIP_LAYER`. The Tree Below lives on the two (docs/systems/regions.md).
- **Glowing cards** outside the fx layer end in `MV_ADD` (`render/additive.gdshaderinc`), which writes their brightness into alpha:
  one that leaves alpha at 1 stands in the water as a black square.
- 0.6 of the view per axis on high, every second frame, 2x MSAA, 6 % wider than the screen so bent rays find something.
  Five taps drawn upward blur it with distance and roughness. Sideways a wave hardly moves the picture, or trunks and
  masts turn to zigzags.
- It runs only while water nothing hides is on the screen: 16 × 8 rays, again every 7 frames, after 6 m or a 3° turn,
  tested against the colliders within 120 m and the height field beyond. The picture covers those columns only.

**The rider** has a small picture of her own, drawn every frame while her reflection is in view and she flies under 16 m.
The water reads it along the plain reflected ray with a little ripple, so she stays readable on moving water.

**The sky** comes from `sky_probe.gd`: 384 × 192 px from the eye's mirrored place under the plane, along the camera's heading, tilted up 40° through a 100° lens, drawn
again every 0.3 s, after 6 m or an 8° turn, and at once when the sun jumps or the sky clouds over in one step (a cut, a
saved game). Where the clouds are a picture traced for the main camera, the probe has one of
its own. The flooded rice beds read the probe too. It is the only sky fresh water mirrors: pieces of the screen's own sky
laid over it left outlines at dusk.

## Hours and weather

| | |
|---|---|
| dusk | the body darkens to violet and gives way to the sky, the far sea takes the evening's colours, the sun's path burns |
| night | dark body, the Moon's path |
| closed sky | steel: body and bed lose their colour, faces differ less, no glitter |
| rain | three fields of drops, each at a new place every time: one or two thin rings that shine on their far side, large and small, thicker and thinner in patches that drift with the wind, drawn wider with distance out to 85 m; the mirror dulls |

## Broom

With the bristles within 1.9 m of the water (`_brush`), by her speed against the current:

- **Pressure** (`pressure.gd`): 136² nodes 0.54 m apart on high (112² of 0.64 m on med, 88² of 0.78 m on low), stepped at 40 Hz
  on the GPU. The brush presses a trough and a shoulder each side, the waves run on at 6.7 m/s and leave a V, and every
  sharp crest breaks white. The field stops 5 s after her last touch and the water skips it.
- **Foam and air** (`systems/wake`, [wake.md](wake.md)): white along the crest that breaks this instant, lace behind it, threads
  for some ten seconds more, and under them water pale with the air beaten into it. From a little higher only the air's
  print shows: fine ripples that run out to both sides and break the mirror for two to five seconds.
- **Spray** (`plume.gd`, one draw, at most 720 sprites on high): beads in two sheets; scraps of those sheets, streaked along
  their flight, that open and break up as they age, a few drops beside each; spindrift wound into the air's two
  vortices; mist. **Drops** (`drops.gd`, one draw, at most 152) fly under gravity and ring the water where they fall. Both
  take the hour's light, glow against the sun, and one bead in eight flares.
- Foam holds no reflection of her.

Swimming, wading, landings, spells and creatures ring the water: 12 ripples and 24 wake rings (`ripple`, `wake`, `spray`).
Their white line fades out between 26 and 66 m from the eye; farther off a ring only bends the light.

## Pools, rice beds, fountains

- `add_body` lays a pool that counts as water (a disc or a rectangle at its level). `dress(mesh, y)` gives scenery the same look
  without making it water: the pool in episode two's gorge.
- **Rice beds** are ground (`render/terrain_body.gdshaderinc` calls `mv_paddy`): level water in steps of 0.34 m held by earth
  bunds, jade over mud from above, sky at a flat angle, cat's paws of wind wandering over it.
- **The fountain** traces its bent ray through its own bowl: stone floor, glazed band, caustics, four jets with their
  froth and drops, one opaque draw.
- Water closed in by land lies in shade: less of the sun's light passes through it than through the open sea, so gorges
  and plunge pools stay dim.

## After a change of the ground

1. `python3 tools/water/shelf.py` (numpy, scipy, pillow) reads the heights with the landform patch over them and writes
   `systems/water/shelf.png`. `tests/test_water.gd` compares it with the running world and fails when it is old.
2. Rivers, the lake and the calm rounds need nothing: `waters()` reads them from `data/map/regions.json`.
3. New pools: a row in the landforms' `pools`, or `add_body`.

`tools/water/sea_tiles.py` bakes the wave and foam maps; import them again after a change.

## Tiers

| | low, web | med | high | ultra |
|---|---|---|---|---|
| mirror (share of the view per axis, every n-th frame) | none | 0.5, 2 | 0.6, 2 | 0.75, 1 |
| rider's picture (px) | 224 | 384 | 384 | 512 |
| rings round rocks (taps) | strips at the cliffs' feet | 5 | 6 | 6 |
| bed seen through the water | bent (phones and touch browsers: by alpha) | bent | bent | bent |

GL (web, Android) drops the scenery mirror, the ground's foam map and the probe in the rice beds: its texture units are
spoken for.

## Cost
