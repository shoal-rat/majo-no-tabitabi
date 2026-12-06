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
| `render/terrain.gdshader` | biome colour from the baked field (r height, g path m, b river m, a wall shade): grass, paths, bank sand, wet band, rock strata on slopes, sea bed |
| `render/grass.gdshader` | web grass blades on patch rings (below) |
| `render/flora_card.gdshader` | the bake's camera-facing foliage cards with the flora light |
| `render/flora.gdshader` | trees / bushes: height² bend, leaf flutter, translucency |
| `render/sky.gdshader` | dome gradient, halo, the traced cumulus slab (half-res), haze, glare; sun disc, eclipse Moon + ring, stars (full-res) |
| `render/water.gdshader` | depth colours, optical alpha, shore lip / swash / wake foam, analytic sky reflection, glint, refraction |
| `render/post.gdshader` | web AgX + grade (above) |
| `render/tex/noise4.png`, `cloud3d.png` | the web's noise and 48³ billow volume, exact bytes (`node tools/look/gen-noise.mjs <web repo>`) |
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
Look.grass(field_tex, rect, quality, ground_y = 0) -> Node3D   # grass rings; Look.grass_follow(node, camera_pos)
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
```

Materials expose `land` (vec3) on water and grass: the place's sun / dusk / night weights (the web's Veil zones). In
2.1.0 the Veil sits far off the map, so the default (1, 0, 0) is right everywhere.

## Grass

The web blades as MultiMesh patches. Each instance is an S × S m cell of B curved blades. Each blade's vertices sit at
its root, and the shader grows the blade on the field's ground height, so one patch mesh fits any terrain. Cells sit
on world-fixed grids, and every cell turns or mirrors the patch by its own hash, so there are no rows. Rings per tier
(`Look.GRASS_RINGS`, from the web RINGS): high 0.8 m × 104 blades out to 4.5 m, … 3.6 m × 26 blades out to 125 m.
Rings hand over in a dithered band; the last one shrinks into the terrain's painted grass. Blades avoid water
(ground < 0.3 m) and footpaths. Colours: the terrain's grass at the root point, cool dark roots, light warm tips, near
tips borrowing the turf tone, GRASS_TOP far away. Wind gusts travel in bands about 140 m apart. `grass_range` and
`flora_density` in the tier cut rings and scale blades.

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
  water levels, round pools.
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
