# Look: shading, sky, water, post, quality tiers

Round 1 ports the web edition's (2.1.0) soft painterly cel look to Godot 4.7 Forward+. The numbers come from the web
sources named in each file's header: `celmat.js`, `veilhook.js`, `atmo.js`, `world/sky.js`, `skydome.js`,
`cloudVolume.js`, `cloud-field.js`, `post.js`, `flora/grass.js`, `water/glsl.js`, `journey-weather.js`, `veil.js`.

## How it fits together

- **Lighting lives in the shaders.** The environment's ambient light is black and its reflections are off. Every
  look shader computes the web's full ambient (hemisphere, fill, shadow tint, ground bounce) in `light()` for the
  directional light, through `render/look.gdshaderinc` (`mv_ambient`). The sun light stays in the scene at night with
  energy 0 so that pass still runs. Sun energy = web intensity / π, so `LIGHT_COLOR` equals three's
  `directLight.color`.
- **Everything lit needs a look material.** With the environment's ambient black, a plain StandardMaterial3D or
  any shader without `mv_ambient` has nothing on its shadowed side and turns black against the sun. `Actor.create`
  applies `Look.apply` to every rig (heroine, cast, duelists), her broom and wand are `Look.cel(…, "cloth")`, and the
  baked flora goes through `Look.world_material`.
- **Global shader uniforms** `mv_*` (project.godot `[shader_globals]`) carry sun, hemisphere, shadow tint, bounce,
  fog colour, cloud field, wind, outline width and moon. `systems/sky` writes them every frame. Every shader reads the
  same values.
- **The 3D world renders in its own HDR view.** `sky.view` is a SubViewport with `use_hdr_2d` that shares the root's
  World3D and draws through a mirror camera, copied from the root's current camera right before each draw. The root
  shows the view's texture on CanvasLayer -100 and draws no 3D itself (`disable_3d`). The root's 2D stays sRGB, as on
  the web, so the UI blends in sRGB: with `use_hdr_2d` on the root, ink text on parchment turned pale and glass panels
  over the world lighter. The view renders at the root's pixel size (its render target, not the UI's 1280×720 canvas
  size), and the tier's scale, MSAA, FXAA and LOD go to the view.
- **Tone curve and grade** live in one canvas pass (`render/post.gdshader`, CanvasLayer -10 inside the view). Godot
  renders the HDR scene, adds glow (additive, like the web bloom) and passes it through untouched: the tonemapper is
  Linear and the view has `use_hdr_2d`. The pass then runs the web's own AgX (Rec.2020 log encoding, contrast around
  0.606, sigmoid, saturation back), then the web's GRADE_FRAG: sharpen, lift/gain, vibrance with a saturation knee,
  contrast, highlight roll-off, shadow tint, vignette, flash and dither. It writes display sRGB, which the root draws
  as it is. The sky system blends the look's sun, dusk and night grades by phase, as the web does. Godot's built-in
  AgX looked visibly greyer than the web, which is why it isn't used.
- **Captures:** `G.sys("debug").capture()` reads the root, which is sRGB. It would convert a linear HDR 2D read-back
  if the root ever had `use_hdr_2d` again.

## Files

| file | what |
|---|---|
| `render/look.gdshaderinc` | globals, `mv_fbm4`, the cloud macro field + cloud shadow on the ground, `mv_ambient` |
| `render/toon.gdshader` | world / prop toon: band, wrap, rim, stylised spec, translucency, shadow tint, point lights |
| `render/cel.gdshader` | characters: kinds cloth/skin/face/hair/eye/line/fur, presets, garment knee, finishes, rims, hair sheen |
| `render/outline.gdshader` | inverted hull (next_pass), 1.35 px at a 900-line viewport, thinner past 4–20 m, ≤ 5.5 mm, gone by `outline_far`; HSL ink |
| `render/terrain.gdshader` | biome colour from the baked field (r height, g path m, b river m, a wall shade): grass with the web's lawn detail (blade strokes, clover, flower flecks, relief) and the cool shade between the roots near, paths (paved inside settlements), the web's settlement and farm ground (gravel rings, flagstones, dirt yards, plot beds), bank sand, wet band, rock strata on slopes, sea bed |
| `render/grass.gdshader` | web grass blades on patch rings (below) |
| `render/flora_card.gdshader` | the bake's camera-facing foliage cards with the flora light |
| `render/flora.gdshader` | trees / bushes: height² bend, leaf flutter, translucency |
| `render/sky.gdshader` | dome gradient, halo, the traced cumulus slab (half-res), haze, glare; sun disc, eclipse Moon + ring, stars (full-res) |
| `render/water.gdshader` | depth colours, optical alpha, shore lip / swash / wake foam, analytic sky reflection, glint, refraction |
| `render/post.gdshader` | web AgX + grade (above) |
| `render/tex/noise4.png`, `cloud3d.png` | the web's noise and 48³ billow volume, exact bytes (`node tools/look/gen-noise.mjs <web repo>`) |
| `render/tex/ground_grass*.png`, `ground_clover*.png` | the web's lawn detail layers GRASS and CLOVER (terrain/detail.js, baked there at boot), 512² tiles + normal / cavity / flower-head maps, ported to `node tools/look/gen-ground.mjs`; imported lossless with mipmaps, no alpha-border fix (it would overwrite the normals where no flower is) |
| `systems/sky/sky.gd` | the HDR 3D view, day cycle, journey weather fronts, cloud field, sun / fog / environment, LOOKS soft / vivid, grades, cues, eclipse, flash |
| `systems/look/look.gd` | `Look.apply`, material builders, grass rings, world hooks, viewport quality |
| `systems/water/water.gd` | sea plane following the camera, lakes / pools, `level_at`, wake and spray hooks |
| `data/quality.json` | tiers low / med / high / ultra |
| `scenes/look_test.*`, `tests/test_look.gd` | test scene, headless tests |

## API

```gdscript
# materials
Look.apply(node, asset_id = "", opts = {})   # glTF import -> look: characters (J_Bip_C_Head) get cel + outline,
                                             # skinned creatures cel "fur", tree_/plant_/bush_ ids flora, the rest toon
                                             # with the manifest `mats` knobs. opts: character, creature, flora, outline,
                                             # emissive_glow. Materials are converted once and shared.
Look.toon(color, {surface, look})            # a toon material from knobs (web toon())
Look.cel(src_material, kind)                 # one character material; Look.outline_for(cel_mat, kind)
Look.flora_material(src, leaf, height)
Look.world_material(row)                     # the baked world's hook (set automatically when a `world` system exists:
                                             # world.material_factory = Look.world_material). null = keep the world's.
                                             # Instanced foliage cards -> render/flora_card.gdshader, other untyped
                                             # instanced flora -> render/flora.gdshader (leaf light if textured).
Look.terrain_material(field_tex, rect)       # the bake's data texture over rect (x0, z0, w, d)
Look.terrain_ground(terrain_mat, zones, ground_noise)   # its settlement / farm paint: the "settle" and "farm" zones
Look.grass(field_tex, rect, quality, ground_y = 0) -> Node3D   # grass rings; Look.grass_follow(node, camera_pos)
Look.grass_clear(grass_node, zones)          # where grass stays off or short: boxes / discs ({x, z, hx, hz} | {x, z, r},
                                             # y, band, inside), {kind "settle"} and {kind "farm"}; the world feeds it
Look.grass_clear_at(zones, x, z, ground, fld = {})   # the shader's factor on the CPU: 1 = grass as before, 0 = bare
Look.paddy_farm(p, h, slope, road, river, village, shrine);  Look.plot_at(x, z)   # web paddyLayout.js
G.sys("look").set_look("soft" | "vivid");   G.sys("look").apply_quality(tier_row)

# sky
var sky = G.sys("sky")
sky.set_hour(h); sky.hour()                  # 6 sunrise, 12 noon, 18 sunset (moves the clock offset, like the web)
sky.set_time(play_seconds)                   # the journey clock (web playTime)
sky.set_weather({cover, rain, rainAt, cloud})
sky.set_cue("testing" | "arrival" | … | fields, x, z, radius); sky.clear_cue()
sky.set_eclipse(age_or_null); sky.flash(color, dur); sky.set_grade(name)
sky.info                                     # hour, night, eclipse, overcast, sunlight, exposure, phase, cover, rain, sun_dir
sky.view                                     # the SubViewport the 3D and the post draw in (HDR 2D, root's pixel size)
# event: "sky:night" (bool) when night crosses 0.5

# water
var water = G.sys("water")
water.level_at(x, z); water.is_water(x, z, y)
water.add_body(x, z, y, w, d, calm = 1.0, round = false); water.remove_body(node)
water.wake(pos, strength)                    # foam ring under the broom / a swimmer (32 slots, 2.4 s)
water.spray(pos, amount, velocity)           # droplet burst
# event: "water:bodies" (count) after add_body / remove_body
```

Materials expose `land` (vec3) on water and grass: the place's sun / dusk / night weights (the web's Veil zones). In
2.1.0 the Veil sits far off the map, so the default (1, 0, 0) is right everywhere.

## Grass

The web blades as MultiMesh patches. Each instance is an S × S m cell of B curved blades. Each blade's vertices sit at
its root, and the shader grows the blade on the field's ground height, so one patch mesh fits any terrain. Cells sit
on world-fixed grids, and every cell turns or mirrors the patch by its own hash, so there are no rows. Rings per tier
(`Look.GRASS_RINGS`, from the web RINGS): high 0.8 m × 104 blades out to 4.5 m, … 3.6 m × 26 blades out to 125 m.
Rings hand over in a dithered band; the last one shrinks into the terrain's painted grass. Blades avoid water
(ground < 0.3 m), footpaths, the floors of rooms and open pool water (below). Colours: the terrain's grass at the root point, cool dark roots, light warm tips, near
tips borrowing the turf tone, GRASS_TOP far away. Wind gusts travel in bands about 140 m apart. `grass_range` and
`flora_density` in the tier cut rings and scale blades.

**Where grass stays off.** The web's grass.js gGround decides it from the ground; `World.grass_clear_zones()`
lists the same places and `Look.grass_clear` hands the near ones to the shader:

| zone | from | grass |
|---|---|---|
| room floors | parts.json room shells grouped by transform, box rounded out to whole metres (home and Fran's house = the web's `homeEdge` / `cabinEdge` 9 × 9 m, the two inns 9 × 12 m) | none; back over 1 m outside |
| pools | systems/water bodies (the two rock pools, crater ponds), level from the body | none where the ground is below the level; 1 m band |
| settlements | web terrain/shader.js SETTLE at the bake's poi: hometown gravel 0.62 × 58 m, city flagstones 0.34 × 250 m, gate and practice dirt, inn dirt + leaves, bell keep, roof, trial | plaza bare (rim `smoothstep(pr − 1, pr + 2.5)`, ragged by the terrain noise); dirt yards keep grass islands toward the rim; inside the settlement blades × 0.92 × 0.88 shorter, paths 0.7 m wider, turf trimmed to half for 7 m round a plaza |
| the city | web bellcrown.js BELL: (−2157, −609), half 234 × 157 m | none, `smoothstep(−0.2, 1.2)` at the edge |
| crown country | web journey-map.js CROWN: (−1250, 455), r 40 m | none inside the ring wall (±1.5 m) |
| flower sea | poi flowersea, r 64 m | low turf (× 0.42), from 12 m inside to 6 m outside |
| farm plots | web paddyLayout.js around the hometown (r + 6 to 170 m, flat, 1.4–22 m high, away from paths and rivers), 26 × 17 m plots on the rotated grid | young and ripe rice grow as hills within 16 m of the camera (below); tilled soil bare; vegetable beds grow low dark rows (0.34 m); the meadow thins toward the plots |

The rims, yard islands and vegetable tones read the bake's terrain noise (`terrain/noise_rgba8.bin`, the web's
gNoise; `Look.grass(…, ground_noise)`), not the look's noise4.png. A blade vertex loops over what its ring holds
(about 0.1 ms a frame per box / disc on high; the farm adds two field reads near the hometown), so `Look.grass_follow`
hands the rings only what lies within their reach + 16 m of the camera, again every 16 m she moves: nothing in the
open meadow; at home the home's floor, the hometown and its farm ring. `Look.grass_clear` sets them at load and on
`water:bodies`; nothing runs per frame. Up to 32 boxes / discs and 8 settlements at once. Baked flora needs no
clearing: no instance stands inside a room, and the tarn's 7 lilies and 26 reeds (6.2–7.2 m out, in the water) are
the web's own planting.

**Rice.** The young and ripe plots grow the web's rice (terrain/paddies.js, ricePlant.js) from the grass blades
themselves: a hill every 0.46 m on rows 0.57 m apart (odd rows shifted 0.28), and every blade near a hill stands on
it, so the hill is a tussock. Young: 0.3–0.4 m leaves fanning out (0x55934d); ripe: ~1 m stems (0xad993e) turning
golden over their top third (0xefc468 / 0xfade8c) and a few leaves. Leaves per hill follow the web's detail levels
(young 10 / 6 / 3, ripe 5 / 4 / 2 within 7.2 / 21 m and beyond; `blade_density` per ring), and only hills whose farm
weight passes the web's 0.33 + 0.29 (1 − hash) cover test grow. The web keeps hills to 60 m; here they fade out over
the 8 m before `Look.PADDY_REACH` (16 m), and from there the terrain's far rice paint (green rows, golden tops; its
`paddy_reach`) takes over. Cost at high with a screen of paddies (1920×1080, in-process on/off passes): +0.34 ms a
frame at 16 m, +0.88 ms at 24 m, +1.09 ms at 38 m; the budget is 0.5 ms. `Look.PADDY_CROPS = false` turns the hills
off (and the CPU mirror with them): the beds are then bare and painted.

**Ground paint.** Where the blades are gone the terrain carries the web's ground (terrain/shader.js), fed once at load
by `Look.terrain_ground` (the same settlement and farm rows, the bake's terrain noise): raked gravel rings round the
hometown (0xcfc6b3, ridges every 1.14 m that tilt the normal and catch the light, darker at the rim and the walls),
flagstone plazas (0xc2bcb0 / 0xa29c92, moss toward the rim, snow on the peak shrine), dirt yards (0xc6ab86 /
0xa58c6c: worn pale middle, damp patches, cart ruts, leaves along the walls), lanes inside a settlement 0.7 m wider
and paved, and the plots: flooded rice beds with the sky in them and darker hill spots, tilled furrows every 0.29 m,
stubble with golden tops from afar (web 0x80673d / 0xa29853 stubble, 0x9d994a / 0xceaf58 tops), vegetable rows,
grass dikes. The plot paint mixes in linearly with the farm weight, as on the web, so a plot's soft edge fades into the
meadow instead of a hard stripe; the ripe and young beds take their far look (golden tops, green rows) in full from
the rice hills' reach (`PADDY_REACH`) on. The stone and soil details of the web (terrain/detail.js, baked at boot)
are procedural here: cell noise for flagstones (0.68 m) and pebbles (3.6 cm), mip-mapped noise for grain, each
blurred to its mean before it would alias. Open grass carries the web's lawn: tone drift (× 0.9 + 0.12 n3 + 0.08 n4),
then the GRASS detail tile (2.4 m, blade strokes) and, in patches, the CLOVER tile (1.5 m), both made by
`tools/look/gen-ground.mjs` from the web's detail.js and read in two tilings that swap by a noise (no visible repeat);
their flower flecks take the region's petal colour (web meadowPattern.js), their cavity darkens the gaps, their relief
tilts the normal (× 0.55, fading out from 20 to 38 m). Near the camera the ground takes the cool shade between the
roots (web 0.6, 0.68, 0.74) and turns into the blade tops' colour from 3 to 32 m (× 0.6 of the web's GRASS_TOP, as
the client's blades). So the crown country's lawns and a verge are painted grass, not a flat green. Cost against
main's terrain shader (high, 1920×1080, in-process passes in ABBA order, machine loaded): within the noise on the
crown lawn (−0.8 ms), a meadow (−0.4 ms) and the hometown street (+0.4 ms); round 3's gravel and plots cost +0.7–1.1
ms on an idle machine.

## Quality tiers (data/quality.json)

| | low | med | high | ultra |
|---|---|---|---|---|
| render scale (FSR2 below 1) | 0.75 | 0.85 | 1.0 | 1.0 |
| MSAA / FXAA | – / FXAA | 2× | 4× | 4× |
| shadows | 2048, 2 splits, 120 m | 2048, 4 splits, 180 m | 4096, 260 m | 8192, 360 m |
| cloud steps | 4 | 6 | 8 | 12 |
| SSAO / SSIL / SDFGI / volumetric fog | – | – | SSAO, vol. fog | all |
| outline fade | 10 m | 22 m | 38 m | 38 m |
| grass reach | 45 m | 100 m | 125 m | 125 m (1.3× density) |

There is no TAA (the web decided against it; outlines shimmer less without it). Desktop only.

**Frame cost** (test scene, wide view, 1920×1080, vsync off, Apple M5 under Metal, every frame drawn): low 10.0 ms,
med 16.7 ms, high 28.3 ms, ultra 85.3 ms. Godot's per-viewport GPU timer reads 0 on Metal, so these are whole frame
times. Ultra (SDFGI + SSIL + volumetric fog + 8192 shadows) is meant for desktop discrete GPUs, not this Mac. On high,
the main costs are the grass rings (about 1.5 M blade vertices), the traced cloud slab and the 4096 shadow cascades.
Cheap wins for a later round: the cloud trace at quarter resolution with temporal reuse, fewer near-ring blades on
med and high, a smaller sky radiance cubemap (it is never sampled), and ultra's SDFGI cascades.

## Verify

- `tools/test.sh --only=look`: systems registered, tiers, material conversion, world hook rows, the day clock,
  water levels, round pools, where grass stays off (home and cottage floors, the reed tarn, the hometown square
  and street, the city, the crown ring, the flower sea, a rice plot, tilled soil and a vegetable bed, an open meadow
  point, the rings' pick at home and in the meadow, a pond added and removed), the terrain's settlement and farm
  rows (`Look.terrain_ground`).
- Shots of the ground paint and the rice want the near terrain at full detail: give `tools/shot.sh` 400 frames (at
  200 the tile under a far start can still be a coarse level, and its hollows hide the short rice leaves).
- One off-screen run for every view plus the per-tier timing:
  `tools/godot.sh --path . --resolution 1x1 --position -30000,-30000 -- --offscreen --size=1920x1080 --look-test --look-shots=name:hour:view,… [--look-perf]`
  (views hero / wide / water / props). The test patch sits at the web capture spot (−455, 150). The world-space
  cloud field changes with place, so this lines the clouds up with the web captures from
  `node tools/play.mjs --params "pos=-455,150"` in the web repo.

## Not ported yet (round 1)

- Character detail: surface detail layers, face sphere normals, smoothed hull normals for the outline. Blended parts
  (eye highlights, face lines) draw as alpha-scissor cut-outs.
- Lamp pools on the ground, contact shadows, the hair band, city mist, cloud light shafts (volumetric fog on high
  stands in), the Veil palettes (unused in 2.1.0).
- Instanced flora: the bake's land multiplier (`INSTANCE_CUSTOM`) and glow are not applied yet, and every untyped
  part that is not a card or textured gets the bark light (the factory row doesn't say which parts are crowns). World
  texture `repeat` and `offset` are ignored.
- Exact web AgX for the sky reflection in water (the water uses the analytic sky colours).
