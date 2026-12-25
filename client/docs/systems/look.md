# Look: shading, sky, water, post, quality tiers

Round 1 ports the web edition's (2.1.0) soft painterly cel look to Godot 4.7 Forward+. The numbers come from the web
sources named in each file's header: `celmat.js`, `veilhook.js`, `atmo.js`, `world/sky.js`, `skydome.js`,
`cloudVolume.js`, `cloud-field.js`, `post.js`, `flora/grass.js`, `water/glsl.js`, `journey-weather.js`, `veil.js`.

## Colour in the shared Godot client

Both current builds use this project. References to web 2.1 below describe the earlier three.js source.
Compare the same weather, camera, quality and look. The default WebGL preset is low and the desktop default
is high. Saved desktop quality is applied before the sky and terrain are constructed. A settings change
updates the active look immediately. A capture's explicit `--look` takes precedence.

- Keep palette calculations, vertex paint and custom lighting in linear light. For colour textures and
  `source_color` inputs use `mv_colour_sample` or `mv_linear_input` from `render/colour_space.gdshaderinc`.
  Preserve masks, alpha, normal data and linear vertex paint. Apply `mv_surface_out` at the boundary where
  Compatibility expects sRGB for the sky, albedo and directly written emission. Forward+ keeps these values linear.
- On Compatibility, the shadowed directional light can be an additive pass. The engine converts this pass
  and the base pass to sRGB separately. Materials with a custom key light use `render/key_light.gdshaderinc`
  to carry linear emission, in-scattered light and transmittance from `fragment()` to `light()`. Composite
  them once on the directional light, including at night. This preserves the silhouettes of distant
  islands and the colours in a bright reflection. The transparent cloud veil approximates the difference
  of encoded colours over a distance-dependent background to keep the beams from washing out the sky.
- The Compatibility viewport stores 40% of scene exposure to keep the blue cloud undersides and bright crowns
  distinct. `scene_gain()` restores that scale in the AgX exposure. The screen sample is decoded first.
  The HDR view uses unity for both factors. UI composition follows the grade. WebGL limits still apply to
  highlight range, shadow filtering, ambient occlusion, bloom and water reflections.
- Sun, dusk and night use separate keys. Wet weather cools the fill. Keep the warm indirect light on faces,
  grazing highlights on silver hair and folded cloth, and the light under an arcade responsive to the sky.
  `mv_meadow` and `mv_woodland` tie the land under the blades to their roots. Low quality fills the first two
  grass rings at 0.66 density, retaining its original outer range. The dome and the clouds before
  the land share one picture and one set of colours (`systems/weather/cloud_look.gdshaderinc`, [sky.md](sky.md)).
- For a visual regression pass, compare the rainy apiary at (-1697, -184), the inn at (-2203, -502),
  the clear meadow at (-455, 230) and the water at (2440, -305). Check the same face and clothing in a
  shaded street and on a sunny day. Moving grass, clouds, NPCs and rain can differ between captures.
  Run the sky, look, water, weather, botany, life_ambient, save and ui suites.

## How it fits together

- **Lighting lives in the shaders.** The environment's ambient light is black and its reflections are off. Every
  look shader computes the web's full ambient (hemisphere, fill, shadow tint, ground bounce) in `light()` for the
  directional light, through `render/look.gdshaderinc` (`mv_ambient`). The sun light stays in the scene at night with
  energy 0 so that pass still runs. Sun energy = web intensity / π, so `LIGHT_COLOR` equals three's
  `directLight.color`. A Light3D colour (and the environment's fog colour) is sRGB to Godot, which converts it to
  linear itself: the sky writes `linear_to_srgb()` of its linear colours there (before round 7 the key came out warmer
  and more saturated, 1.08 / .90 / .75 read as 1.18 / .78 / .52). The sun's shadow blur is .75: at 1.5 the soft
  kernel reached past the near cascade's depth under her hat brim and dotted her face and hair with light. No PCSS
  (`light_angular_distance` 0, round 9): at .6° the penumbra search under an occluder 10+ m up (the arcade roofs, the
  City of Magic's tall houses) let ~65 % of the sun into the shade (market paving 138 vs the web's 25, both 180 lit).
  Baked flora casts as the web's packing does (round 11, `render/cast_gate.gdshaderinc`, docs/systems/world.md): trees
  in view to 170 m, rocks to 52 m (high), plants never; nothing behind the camera.
- **The surface shaders' ambient is `mv_ambient_at`** (toon, terrain, flora, flora cards): `mv_ambient` × the City
  of Magic's street canyon (`render/canyon.gdshaderinc` `mv_canyon`, web mvCanyonSky: the lower town's streets keep
  ~1/3 of the sky fill at street level, full again 26 m up, the five squares open; 1 everywhere else) + the night lamp
  pools (`render/lamps.gdshaderinc` `mv_lamp_pool`, web light r3, map baked by `systems/world/lamps.gd`: world.md).
  The cel shader (characters) takes it too since round 10, as every hooked web material does: on plain `mv_ambient`
  a face in a shaded City of Magic alley kept the open sky's fill, ~3x the web's, and paled under the tone curve
  (witch_close face 135,101,97 vs the web's 120,79,75; now 116,75,70). The crowd bodies (`systems/life`) still use
  plain `mv_ambient`. Round 11 checked Fran's face in open light (sweep `fran_close`) on matched features, as the
  framing differs: skin pixels 184,147,132 vs the web's 182,148,137, lower cheek 198,167,151 vs 200,171,158, the
  brim-shaded forehead 159,113,98 vs 148,111,107. The round 10 sweep's "pale cheek" (d 49) set the web's shaded
  forehead against a lit client box; no change was needed.
- **The air is the environment's fog with the web's near fade** (`mv_air` in `render/look.gdshaderinc`, web
  veilhook.js FOG), written to `FOG` by toon, terrain, flora, flora cards, grass, cel and the flower sea (heads, stems,
  loose petals; round 14: before, the sea took the environment's fog from 0 m, sea_grey left_mid d 34.8 → 30.9).
  Past 150 m it is the environment's exponential fog (`fog_d` x2.2 from `systems/sky`, 0.08 sun scatter toward the key; round 17
  thins the look shaders' air with height, below); nearer, the `fog_d` share fades in over 15-60 m and the other x1.2 over 50-150 m (round 17; 40-100 m before), where the web's fog and its aerial
  perspective start. Before round 10 the environment's fog began at 0 m and lit a near-black bark 20-45 m off 2-4 %
  toward the sky blue, which reads as navy (cottage_out oak 44,35,37 vs the web's 39,20,14; now 33,15,11), and
  turned the market's shaded trees teal. The web's own height-thinned curve was tried and dropped: it lost the far
  haze (crown_ring centre 97,93,87 → 90,70,54, web 132,113,94). That x1.2 aerial share stands in for the clear day's
  sunbeam haze, so it fades out with overcast (`mv_sky.z`, by day): under a grey or rainy sky the air is the web's
  base fog alone, and its colour is the web's hooked fog (veilhook `mvFc`: the camera's fog only 25 %, the day fog row
  0x77abc1 x1.05 75 %), bluer than the camera's grey fog. Round 13: rain_meadow centre 123,156,133 → 100,148,117 (web
  96,145,122), sea_grey top 126,137,143 → 117,130,133 (web 121,131,133); clear and night skies unchanged. The web's
  aerial perspective is a tint of the lit colour (value toward the fog, blue depth), which `FOG` cannot express; its
  height thinning (`exp(-0.0042 h)`, ~0.9 at 20-40 m camera heights) is left out. A material that writes `FOG` skips the environment's
  fog, so in the water mirror's pass (the only camera without render layers 18-20) `mv_air` returns the mirror's
  clip fog (`mv_fog_clip`, magenta x 8 under the plane). Materials that do not write `FOG` (outlines,
  water, crowd bodies, fx) keep the environment's fog.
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
- **Ambient units follow the web hook.** The hemisphere rows carry the hemisphere intensity. The scattered-sun fill
  (`MV_FILL_LIT` .045 + `MV_FILL_SHADE` .12 in the shade, .095 before round 17) and the ground bounce use the web's `mvSunLocal`: the sun
  palette colour `0xfff5eb` (linear, `MV_SUN_TINT`) times the hemisphere intensity. They are not multiplied by the
  sun's intensity (3.45), and they stay on at night, because web 2.1 always shows the sunlit Veil column. Before
  round 7 they used `mv_sun_col`, which made every shade 3.45× too full of sun by day and left the night with none.
- **Ambient occlusion share.** The web darkens its final colour with GTAO (post.js): everything built takes all of
  it, the saturated green leaf / grass and pink blossom colours a third, nothing past 60–160 m. Every world look
  shader writes that share to `AO_LIGHT_AFFECT` (`mv_ao_affect`), and the sky sets the environment's SSAO light
  affect to 0 and its channel affect to 1, so Godot multiplies each surface's light by `mix(1, ao, share)`. Before
  round 8 the SSAO did nothing: Godot reads the light affect only through the AO channel, which was left at 0.
  Intensity 2.0, radius 2.2, power 1.5 (round 13; intensity was 1.0). A web frame shot with its GTAO off showed
  that the whole gap on crown_street's shaded street front is the AO (web wall 50,45,37, without AO 68,60,47,
  client 70,61,47). Intensity 2 takes about a third of it (crown_street d 13.6 → 10.5, A/B); power 2.5 would take
  all of it (d 8.0) but turned grey_lane's birch trunks near black (right_mid d 3 → 32, web 70,72,72): Godot's
  SSAO over-occludes thin trunks in front of a dense wood where the web's GTAO (thickness 3) does not.
- **Colour path check (round 7):** unlit patches of linear 0.18, 0.214, 1.0, 2.0 grey and the meadow green, 3 m in
  front of the same camera on both editions, read within 1/255 of each other on screen. The post chain and the
  root's transfer match the web, so remaining differences come from albedo and light.
- **Captures:** `G.sys("debug").capture()` reads the root, which is sRGB. It would convert a linear HDR 2D read-back
  if the root ever had `use_hdr_2d` again.

## Round 17: clear air, a saturated grade, weathered surfaces

The owner's verdict on the round 15 picture: washed out (泛白), plastic and cheap-looking materials; the target is a
saturated, clear-air anime look (rich sky blue, vivid but believable greens, distant hills keeping their colour under a
soft blue tint, cool luminous shadows, soft highlights, bloom only on true brights). Matching the web's numbers is no
longer the goal for these parts. Measured on the parity kit's 13 views (`tools/audit/sweep`), luminance of the sRGB
frame (Rec.709), main → round 17: see the table in the round's report; the causes and the fixes:

- **Tone stage.** The web AgX put every sunlit surface on its shoulder (scene 1.0 → 206/255), lifted the mids (0.18 →
  135 with the grade's mid lift) and the highlight roll capped whites at 238; bright colours lost chroma on the
  shoulder. `render/post.gdshader` now applies an AgX *look power* (`tone_pow`, after the sigmoid, before the AgX
  saturation; the same place as the punchy AgX look): 1.2 by day, 1.12 at dusk, 1.04 by night (`pow` in each grade
  row of `systems/sky` GRADES, 1.0 on neutral and the vivid look). The soft look's exposure 1.05 → 1.12, log
  contrast 1.13 → 1.08, AgX saturation 1.03 → 1.12; soft_sun drops the mid lift (0.06 → 0), rolls highlights at 0.25
  (was 0.65), vibrance 0.7 over saturation 1.2 (skin keeps the grade's peach guard), contrast 1.04, a bluer shadow
  tint (0.93, 0.98, 1.12) and almost no lift. Grey ramp (day, exposure 0.96, linear → sRGB): 0.05 → 50 (was 67), 0.18 → 114 (135), 1.0 → 201 (206), 4 → 236 (233), 16 → 248 (238).
- **Air.** The soft look carried fog x1.3, a white haze mixed into the fog colour (0.26) and sunbeams x1.15 (clamped 1).
  Now fog x0.75, no white haze, the clear day's fog colour 30 % toward the sky's horizon blue (`blue` in LOOKS),
  sunbeams x0.65, sun scatter 0.12 → 0.08 (shader and environment). `mv_air` thins the air with height: its density
  × exp(-(mean height of the path − 10 m) / 260 m) (`MV_AIR_THIN`), so the upper slopes of a mountain and the view
  from a tower keep colour while the valleys stay airy. The environment's fog (water, outlines, crowd bodies) has no
  height thinning; at sea level the two agree within a few %.
- **Shadows.** The shade read grey to black (cottage wall in a tree's shadow 0.033 linear against 0.31 lit, ~9:1).
  The shade's sky fill is brighter and bluer: `SHADOW_TINT` (0.80, 0.98, 1.16) → (0.96, 1.18, 1.6), the soft look's
  fill 0.78 → 1.15, `MV_FILL_SHADE` 0.095 → 0.12. The cel shader shares `mv_ambient`, so characters in the shade
  follow. The terrain's grazing rim toward the sun (0.3, 35 % white) paled the ground seen at low angles: 0.12, 15 %
  white; the toon rim's white share 35 → 15 %. On a grey or rainy day (`overcast`, by day) the grade's vibrance
  halves and its saturation eases 40 % toward 1, so wet grass reads deep green rather than vivid. By night the shade tint eases back to the round 15 value
  (`SHADOW_TINT_NIGHT` 0.80, 0.98, 1.16) with `dark`, so a lamp-lit room keeps warm walls.
- **Material grain** (`render/tex/surfaces_rich.png`, `tools/look/gen-surfaces-rich.mjs`, procedural, tileable, same
  encoding as the web's library): paint = long brush strokes along the board + a faint wash + a fine tooth; plaster =
  trowel clouds (~0.5 m), sand grain, faint run-off streaks, rare hairlines; stone = fine granular grain with light and
  dark mineral flecks, small pits, low drift, rare cracks; metal = brushed streaks and patina patches. The web's paint
  and stone layers were broad soft blotches that read as smudges on plastic once the picture was sharper.
- **Weathering** (`render/toon.gdshader` `weather_k`, `ground_field`; `Look.WEATHER`, `Look._weather`): plaster and
  stone 1.0, paint 0.8, wood 0.7, earth and rock 0.6. The ground under a fragment comes from the bake's terrain data
  texture (r = ground height, 2 m cells), which `Look.terrain_material` keeps and hands to every weathered material
  (also those made before it). Plaster, stone, timber, tiles and thatch of the baked houses then go to the brush of
  "Painted walls" below; paint and metal keep a ragged splash at the foot and faint rain streaks from 0.8 m up.
  `data/quality.json` `weathering` (off on phones and touch browsers). Hand-built props (`Look.toon`) keep their plain look.
- **Window glass** (`render/toon.gdshader` `glass_k`, on the weathered "paint" materials): the bake merges every
  painted part of a building into one vertex-coloured material, so the panes are found by colour (blue / red ≥ 1.2-1.55,
  blue ≥ green, linear blue ≥ 0.06-0.14: not the near-black navy of iron lamp posts, which also leaves the cottage's
  dark arched panes as before) on upright faces. They take a dark interior (albedo × 0.3) and, as emission, what
  they face: the street (`mv_hemi_gnd` × 0.35) below the horizon, the horizon air (`mv_fog_col` × 1.15) to the deeper
  sky (`mv_hemi_sky` × (0.55, 0.7, 1)) above, by a soft Fresnel (0.2 + 0.8 (1 − n·v)⁴), plus a tight sun glint. A
  blue painted plank on an upright face reads as glass too (accepted: rare in the bake).

## Round 18: the bolder clear day

After round 17 the owner's frames still read close to the old picture at phone size: a white band over the sea's
horizon, milky far hills at the trial lake, clear skies mostly white cloud, a flat neon verge in crown_street's shade.
Round 18 pushes the clear day further and leaves grey and rainy days where round 17 put them:

- **Sky** (`systems/sky` `CLEAR_ZEN` (0.010, 0.150, 0.560), `CLEAR_HOR` (0.115, 0.500, 0.820) linear, LOOKS `sky`): the
  soft look's dome by day is a deeper zenith over a light cyan-blue horizon whose luminance is ~30 % under the web's
  pale 0x7bcde7 ×1.15, eased out with overcast and by night; the horizon haze band in `render/sky.gdshader` drops
  from 45 % to 25 % on a clear day. `_cloud_field`: below cover .55 the cover threshold rises by up to .07 (`fair`), so fair weather keeps more
  open sky; the fronts' grey and wet skies keep their cover.
- **Air**: the clear day's fog ×0.52 (×0.75 in round 17, the web's ×1.0), distance 50 % toward the horizon blue,
  sunbeams ×0.4. `GREY_FOG` 0.75 and `GREY_SAT` 1.12 hold a grey or wet day at round 17's air and AgX saturation; its
  grade eases harder too (vibrance × (1 − 0.63 grey), saturation 57 % toward 1).
- **Grade**: AgX saturation 1.2; soft_sun sat 1.28 / vibrance 0.95, soft_dusk 1.24 / 0.6. Vibrance carries most of
  it, so skin (the grade's peach guard) stays natural while greens, roofs and paint gain.
- **Shaded lawn** (`render/terrain_body.gdshaderinc` light(), `v_lawn` = the open-grass mask): out of the sun the lawn takes the
  sky's own blue on the blades (`mv_hemi_sky` × `mv_shadow_tint` × 0.08-0.15 as specular, since its albedo has no blue
  for the sky fill to tint) and a slow value drift (look_noise at ~11 m, ±20 %, the ambient 20 % lower). A verge in a
  wall's shadow reads as cool shaded grass; cloud shadows on a meadow turn a little cooler too.
- **Cost**: no new pass, draws / primitives / VRAM unchanged; a few ALU in the sky's half-res pass and one noise read in
  the terrain's light() where lawn lies in shade. The A/B runs against a58e457 (meadow, city; low and high) ran with
  three or four other Godot processes on the GPU and scattered 4-27 ms between repeats: to re-measure on a quiet GPU.
- Measured on the kit's 16 rows (main a58e457 → round 18): mean chroma 49.6 → 65.1, p50 101 → 97, p1 21 → 18, white
  clip 0 → 0; the clear-day sky (top 30 % of the frame, 10 rows with the flight view) 43.8 → 83.0. The rain meadow
  stays as it was (chroma 73.9 → 72.2).

## Round 19: clear painted air, broad ribbon blades

The owner's verdict on the round 18 picture: the grass and the whole frame lack the finish of a painted open-world
look. Studied against a set of local reference stills (not in the repo): a near meadow of broad flat ribbons with no
ground between them and a gentle light rise from root to tip, smooth bright lawns with sparse tiny flower specks, cool
lifted shade, white clouds with soft blue-grey shading, and above all clear painted air: past ~150 m the land melts
into a pale cyan haze and the horizon into the sky. Round 18's bold grade had pushed the greens to a neon lime (hue
~86-90°, blue near nothing on screen) and the far land stayed saturated olive. The changes:

- **Broad ribbon blades** (`render/grass.gdshader`): a meadow blade is `RIBBON_NEAR` 1.7× the web's width near the
  eye, easing to `RIBBON_FAR` 1.0× (the web's) by 24 m, where the ring's own width already makes it a stroke (rice,
  seed stems and flower stalks keep theirs); it leans less (0.08 + 0.26 lean + 0.3 cR, was 0.12 + 0.38 + 0.42), so
  it stands as a long straight taper. The two near rings hold about a quarter fewer blades (`Look.GRASS_RINGS` high
  76 / 58, med 70 / 54; were 104 / 80, 96 / 76): the wider blades close the field with fewer of them. A first try
  at 1.9× / 1.2× out to 40 m with a fifth fewer blades came out at 1.4-2.3× the grass's GPU time in one noisy run
  (about +52 % of the grass's screen fill by the rings' numbers; this one about +19 %): the cost is in the width.
- **One soft mass** (a sunny place, `land.x`): the blade's dome normal turns out a third as far (0.22, was 0.6), the
  light wraps round the blade (lit from n·l −0.32, the incidence (n·l + 0.35) / 1.35) and the rim is fainter (0.05, was
  0.12): no glitter. The painted lawn detail on the ground (strokes, cavity, flecks) runs at `LAWN_DETAIL` 0.55. The
  colours of root, blade and tip are the land's since ([lands.md](lands.md), §Grass).
- **Conifers** (`render/flora.gdshader`, the needle tiers: `season_kind` 1, painted): their tint goes 85 % toward a
  teal-green of its own value (`CONIFER_HUE` (0.8, 1.1, 0.5)) and × 2.8 (`CONIFER_LIFT`), so the canopy pigment's own
  split shows: a teal shade and a yellow-green lit side, as on the broadleaf crowns. The species' dark blue tint had
  read a near-black navy (R 0 on screen).
- **Grey and wet days** keep flatter roots and a cooler, lower meadow by the overcast (`mv_sky.z`). The flowers do not
  change with the weather.
- **Calm flowers** (`calm` = `land.x`; dusk and night places and the flower sea keep theirs): far heads 0.7×, growing
  0.85 cm per m away, drift heads × 1.25 far; stems in the grass's own green (no dark lines).
- **Clear painted air** (`mv_air`, global `mv_paint` from `systems/sky`): on a clear day and at dusk the land melts
  into the sky's horizon blue with distance, `PAINT_K` × (1 − exp(−((d − 600 m) / 1000 m)^2.2)), over the fog, from
  a hilltop as from the valley floor (no height thinning: round 17's thinning kept the far land saturated from every
  height). Nothing before 600 m, an eighth at 1 km, half at 1.5 km, 0.8 at 2 km, 0.9 by 2.5 km: the valley below a
  hill stays clear and saturated, the far ridges go pale blue. The haze colour is the dome's horizon × 1.3 saturation
  × 0.95 (`PAINT_SAT`, `PAINT_V`): a clear blue under the sky, not a white. On a clear day the ordinary air in front
  of it is 0.3 as thick (`MV_PAINT_THIN` 0.7) and takes that blue too, so near and mid shade stays dark. Earlier tries
  at (d − 90) / 340 ^1.35 and (d − 120) / 650 ^1.6 washed a hilltop's valley out to a milky grey-cyan. Eased out by
  overcast (a grey day keeps its own fog) and by night. The mirror takes 0.6 of it.
- **Sky** (`CLEAR_ZEN` (0.015, 0.2, 0.7), `CLEAR_HOR` (0.44, 0.9, 1.4) linear): an azure zenith and a luminous
  light sky-blue horizon for the land to melt into (its blue over 1, so it stays blue past the tone map's shoulder;
  round 18's (0.115, 0.5, 0.82) came out a grey-cyan). On a clear day the light horizon band is narrower
  (`render/sky.gdshader` gradient exponent 4.2, was 3.2), so the sky reaches its azure a little above the horizon.
- **Grade**: soft_sun 1.2 / vibrance 0.7 (1.28 / 0.95), soft_dusk 1.18 / 0.5 (1.24 / 0.6), AgX saturation 1.12 (1.2).
  A grey or wet day goes to round 18's own values (`GREY_GRADE` 1.12 / 0.35), so rain looks as before. Near-white,
  near-neutral pixels (luminance 0.62-0.85 up, chroma under 0.05-0.16: sunlit clouds, foam, snow, white cloth) take a
  faintly cool gain (`render/post.gdshader` `WHITE_GAIN` 0.995, 1, 1.02) in place of the warm one and skip most of
  the saturation: round 18's day clouds read cream.
- Measured (tools/audit/sweep, main → round 19, sRGB means; OKLCh lightness L, chroma C): eye-level near grass
  (meadow_eye) (106, 171, 42), hue 90°, C 0.171 → (107, 171, 66), 95°, C 0.154 (the reference stills' near meadow
  (124, 185, 77), C 0.155); the lower third of the frame L 0.672 → 0.675 there, 0.680 → 0.666 on the hill vista,
  0.631 → 0.620 in the broom view, the flower sea 0.628 → 0.630, the paddies 0.404 → 0.400 (no lighter than main). From
  the hilltop (hill_vista) the valley 300-800 m off C 0.124 → 0.109 with its light and shade kept (luminance p10-p90
  97-169 → 89-166); the broom view's valley C 0.153 → 0.135. The top of a level view's sky (49, 145, 213) → (86, 163,
  226), from the hilltop (48, 156, 221) → (106, 177, 230) (the stills' (90, 173, 223)). Sunlit cloud crowns cream (208,
  203, 196) → (203, 204, 210). The near conifer's darkest tenth luminance 22 → 54 (R 0 → teal-green). rain_meadow and
  city_night within 0.007 L.
- Cost: the grass rings draw 0.89 M primitives in the meadow view on high (1.07 M before); by the rings' numbers the
  blades' screen fill is about +19 %, and the grass was ~15 % of that frame's GPU time on main, so about +3 % of the
  frame. Measured runs (tools/perf, ABA) were noise: the desktop's own compositor held ~60 % of the GPU throughout
  (±30 ms on a 100-200 ms burst frame), so take that estimate, not a measured number.

## Painted walls

Every house wall, roof and street in the towns, villages and farms is painted by one hand, `render/wall.gdshaderinc`,
called by `render/toon` (the bake's houses), `render/ornament` (the districts and all fittings) and `render/facade` (the
City of Magic's fronts). It has no relief: what reads as age is large shapes of tone and hue, laid on in metres.

- **Lime plaster** (`mv_plaster`): light and dry above, warm and damp below; brush strokes nine and three metres long in
  tone and in hue (butter where the sun baked it, shell and lilac where it stayed cool); a second coat that ends in
  strokes; rain runs that start under the eave; mud and green damp at the foot; in a few places the finish has come off,
  back from the rough coat, back from the brick, ragged at the rim, with a shadow under the upper edge. Within a few steps
  the trowel's slanting strokes show, and hairline cracks. A house's own number picks its lime wash (`WASH`) and how
  badly it is worn.
- **Dressed stone** (`mv_ashlar`): uneven blocks, no two of one tone, chipped arrises and the mason's strokes within a
  few steps; a tall wall (a town gate, a tower) in washes 23 m long, honey where the sun baked it, slate where it stays
  cool. **Brick** (`mv_brick`), burnt headers among the reds. A joint thinner than a pixel pales instead of breaking up
  into dots (`mv_bond`).
- **Boards** (`mv_boards`): barns, doors, posts and beams outside the City of Magic: honey under the eave, silver where
  rain and sun reach, dark and green at the foot, each board its own. The City's painted beams and balconies (`mv_beam`)
  fade in patches and flake off the oak.
- **Roofs** (`mv_tiles`, `mv_thatch`; `mv_kiln` picks the clay or slate by the roof's number): every tile had its own
  place in the kiln, the rows under the ridge are bleached, the eave stays wet, moss sits along walls that rise from the
  roof and over old eaves; spires shed their rain and gilding grows nothing. The ridges of old roofs sag (`toon`,
  vertex stage).
- **Paving** (`mv_paving`): pale and polished where people walk, a wet gutter and mossy joints along the houses, here and
  there a stretch laid again in small setts: whole slabs are taken up for it, so its edge runs along the joints round them.
- **Heaps and leaves**: field stones in lime (`mv_rubble`, the feet of village houses), split firewood (`mv_logs`), haystacks
  in hanging tufts with loose stalks lying every way (`mv_hay`), climbing
  plants leaf by leaf (`mv_leaves`: ivy, a creeper turning red, wisteria, roses), which also dress the bake's hedges, tubs and
  flower beds: plain green lumps found by their pigment.
- **Shade** (`mv_eave`, `mv_shade`): what an eave, a balcony or an awning takes of the sky, by metres under it, and the
  dark foot of a wall. It works on the light, not on the pigment, so a lamp still brightens it.
- **The painted normal** of `render/toon` and `render/ornament` goes to `light()` as `v_bent`, not to `NORMAL`: whatever
  feeds `NORMAL` is worked out a second time in the pass the ambient occlusion reads ("The ground, near and far"), and here
  that was the whole wall. It is handed on at full length, as the engine does with `NORMAL`: between two corners of a round
  roof it is shorter, and the roof would shine in half the width. The occlusion goes by the mesh. Indirect light (`sdfgi`,
  `ssil`: ultra) would lose the relief for good, so there `Look.wall_brush` sets `PAINTED_DEPTH` and both write it.

**By night** a window's lamp fills its room, glows through the curtains and licks the reveal and the sill
(`render/rooms.gdshaderinc`, see [districts.md](districts.md) "Windows"); each lantern pools by its size
(`systems/world/lamps.gd`: a post's lamp makes a pool, one of a string a glimmer, the great orbs light a square in pale
blue) and on a wall its light stays a round pool.

What a wall cannot know by itself is baked on the CPU: `render/tex/wall_frames.png` (`tools/world/wall_frames.py`, 0.5 m
cells round 20 chunks with houses): the underside of the lowest cover and of the roof, the distance to the next house
wall, the house's number; in the lower half the roofs' eave height, rise, direction and the distance to whatever rises
over them. In the City of Magic, where the roofs touch, a cell goes to the house whose slope passes there, with its lips
and dormers: eave and rise pick the clay (`mv_kiln`), and a roof is of one clay. `data/wall_frames.json` holds the hash of each chunk it was made from and how far each cell along a village
house is from its wall (`systems/world/yard_ground.gd` treads the grass down there). Run the tool after every world bake.
`render/tex/wall.png` (`tools/look/gen-wall.py`) is the brush: tone, hue, rain runs, breaks, one tile of 512 px. Both are
read by texel, so the cost is two to four lookups a pixel.

Studied for it: limewashed lanes of Villefranche-sur-Mer and Burano (large patches, colour against neighbours),
Rothenburg and Quedlinburg (timber and worn infill), Bregenzerwald barns (honey under the eave, silver below), the
Cotswolds (moss and lichen on stone tiles).

## Files

| file | what |
|---|---|
| `render/look.gdshaderinc` | globals, `mv_fbm4`, the cloud macro field + cloud shadow on the ground (by day the sun-column survey, docs/systems/weather.md), `mv_ambient`, the GTAO share (`mv_ao_affect`), the surface detail (`mv_surface`) |
| `render/lands.gdshaderinc` | the island's lands: the map of them (`mv_land`) and the ground, tips, drifts and wind crests painted from it ([lands.md](lands.md)) |
| `render/wall.gdshaderinc` | the hand that paints walls, roofs and paving ("Painted walls") |
| `render/facade.gdshader` | the City of Magic's house fronts: materials, windows with a room behind them, shutters, bands, murals, ivy (`docs/systems/districts.md` "City fronts") |
| `render/rooms.gdshaderinc`, `render/window_room.gdshader` | the rooms behind the windows, for the fronts and for the panes of the baked houses (`docs/systems/districts.md` "Windows") |
| `render/tex/wall.png`, `wall_frames.png`, `signs.png` | the brush, the covers and roofs over every wall, the trade signs and posters (`tools/look/gen-wall.py`, `tools/world/wall_frames.py`, `tools/look/gen-signs.py`) |
| `render/canyon.gdshaderinc` | the City of Magic's street canyons (`mv_canyon`, web mvCanyonSky; constants from web data/bellcrown.js) |
| `render/lamps.gdshaderinc` | the night lamp pools (`mv_lamp_pool`, globals `mv_lamp_map` / `mv_lamp_box`) and `mv_ambient_at` |
| `render/toon.gdshader` | world / prop toon: band, wrap, rim, stylised spec, translucency, shadow tint, point lights |
| `render/cel.gdshader` | characters: kinds cloth/skin/face/hair/eye/line/fur; the web's sun key plane, ambient, garment post, face paint, silver hair; client surfaces (wool, felt, cotton, silk, leather, metal, glass), combed hair, the strand sheen band, the crisp rim (§Characters) |
| `render/tex/char_detail.png` | the characters' relief, 256² RGBA, each channel tiling with mean 0.5: r wool 3/1 twill, g plain weave with slubs, b leather pebble, a fibre fbm (`node tools/look/gen-char-detail.mjs`, procedural) |
| `render/tex/hair_strands.png` | the strands combed hair is cut from, 1024 × 512, eight locks side by side: r tone, g lines, b gloss, a outline with its points (`node tools/look/gen-hair.mjs sheet`, procedural) |
| `render/cel_paint.gdshaderinc` | the painted parts of the cel look: grain, the face key mask and edge light, the paint of combed hair, the lock planes of the models' own silver hair |
| `render/outline.gdshader` | inverted hull (next_pass), 1.35 px at a 900-line viewport, thinner past 4–20 m, ≤ 5.5 mm, gone by `outline_far`; HSL ink from a 64 px copy of the map; per-part weight |
| `render/prop_ink.gdshader` | the ink line of the story's handmade things (`systems/story/kit/handwork.gd`), their `material_overlay`: the piece again, a line wider and 3.5 mm behind; `CUSTOM0` xyz = which way is out, w 1 a solid piece (only its far side is drawn) or 0 a free edge (petal, page); width and reach as `outline.gdshader` |
| `systems/look/cel_head.gd` | per rig: the head bone's posed → bind frame on the face / hair / eye meshes (`head_x/y/z`) |
| `systems/look/char_ao.gd` | per model: the crease shade baked per vertex from the rest pose on the GPU (§Round 19: character render). `even()` evens the baked values along the cloth's edges before they are written, or a wide mesh shows dark squares |
| `systems/player/broom_mesh.gd` | her birch broom, the web's twig-by-twig mesh (`BroomMesh.mesh()`) |
| `render/terrain_body.gdshaderinc` | the ground: biome colour from the baked field (r height, g path m, b river m, a wall shade): grass with the web's lawn detail (blade strokes, clover, flower flecks, relief) and the cool shade between the roots near, paths (paved inside settlements), the web's settlement and farm ground (gravel rings, flagstones, dirt yards, plot beds), bank sand, tide line and shingle, painted rock on slopes, sea bed |
| `render/terrain.gdshader`, `render/terrain_far.gdshader`, `render/terrain_out.gdshader`, `systems/world/ground_skin.gd` | that body whole, the same without what has faded from afar, the same past the shadow maps with its own light, and who wears which; `terrain_gi`, `terrain_far_gi` for ultra (§The ground, near and far) |
| `render/rock.gdshaderinc`, `render/tex/rock_tiles.png` | the broken planes of every rock face and the two tiles they come from, imported as an array, `node tools/look/gen-facets.mjs` (§Rock) |
| `render/grass.gdshader` | grass blades on patch rings, to each land's measure, and in its flower mode the wild flower sprays of its drifts (below) |
| `render/flora_card.gdshader` | the bake's camera-facing foliage cards with the flora light |
| `render/flora.gdshader` | trees / bushes: height² bend, leaf flutter, translucency |
| `render/flower_head.gdshader`, `flower_stem.gdshader`, `flower_petal.gdshader`, `flower.gdshaderinc` | the flower sea's heads (clumps of life-size painted flowers and bunch cards), stems and loose petals (below) |
| `render/sky.gdshader` | dome gradient, halo, the night Moon's halo, the traced cumulus slab (half-res), haze, glare; sun disc, eclipse Moon + ring, the night Moon's disc, stars (full-res) |
| `render/water.gdshader` | every open water ([water.md](water.md)) |
| `render/post.gdshader` | web AgX + grade (above) |
| `render/tex/noise4.png` | the web's noise, exact bytes (`node tools/look/gen-noise.mjs <web repo>`) |
| `render/tex/surfaces_rich.png` | the client's surface library (round 17, `node tools/look/gen-surfaces-rich.mjs <web repo>`): the web's layers below with paint, plaster, stone and metal repainted with their material's grain; `Look.surfaces()` takes it when present |
| `render/tex/surfaces.png` | the web's surface library (render/surfaces.js: paint, wood, plaster, stone, rock, thatch, tile, cloth, paper, metal, earth, bark), 12 layers of 256², imported as a mip-mapped array, `node tools/look/gen-surfaces.mjs <web repo>` |
| `render/tex/fields.json` | the countryside's crop parcels from the web's own plan (countryside-plan.js `fields`: kind, centre, axis, half size, seed), `node tools/look/gen-fields.mjs <web repo>` (reads them from the running web game through its tools/play.mjs) |
| `render/tex/ground_grass*.png`, `ground_clover*.png`, `ground_turf*.png` | the web's lawn detail layers GRASS and CLOVER (terrain/detail.js, baked there at boot) and the client's TURF for lands with low grass, 512² tiles + normal / cavity / flower-head maps, from `node tools/look/gen-ground.mjs`; imported lossless with mipmaps, no alpha-border fix (it would overwrite the normals where no flower is); `Look.lawn_tiles()` stacks the four into one array |
| `systems/sky/sky.gd` | the HDR 3D view, day cycle, journey weather fronts, cloud field, sun / fog / environment, LOOKS soft / vivid, grades, cues, eclipse, flash |
| `render/tex/flower_heads*.png`, `flower_bed*.png`, `flower_petals.png` | the flower sea's painted heads (2048×1024: left 2×2 top-down tiles of 512 px, right the same four flowers as side-view bunches; + a tint / gloss / thinness / flower-id mask), its beds (1024², 2×2 tiles of 512 px: a 1 m patch of heads seen from above; + the same mask) and loose petals (4 tiles of 128 px), `node tools/look/gen-flowers.mjs` |
| `systems/look/look.gd` | `Look.apply`, material builders, grass rings, world hooks, viewport quality |
| `systems/look/flower_sea.gd` | the flower sea's head clump and stem meshes and materials, the petal card, `FlowerSea.petals(particles)` |
| `systems/look/seasons.gd` | the story season on the land round Fran's glade: the zone, the season map, the fade (§Seasons) |
| `systems/water/water.gd` | sea plane following the camera, lakes / pools, calm zones, `level_at`, wake and spray hooks |
| `systems/water/mirror.gd` | the planar mirror of the sea-level plane ([water.md](water.md)) |
| `data/quality.json` | tiers low / med / high / ultra |
| `scenes/look_test.*`, `tests/test_look.gd`, `tests/test_water.gd` | test scene, headless tests |

**Texture units.** In the web's renderer (Compatibility, Android's too) a material has 13: 16, of which the engine puts its
own, the sun's shadow first, on the last three. The ground and the grass each use all 13 (`tests/test_look.gd` counts them),
so what comes next takes a layer of an array (`rock_tiles`, `lawn_tiles`, `mv_land`) or a free channel, and a texture only one
kind of thing needs is declared in that thing's own include, never in `look.gdshaderinc`.

## API

```gdscript
# materials
Look.apply(node, asset_id = "", opts = {})   # glTF import -> look: characters (J_Bip_C_Head) get cel + outline,
                                             # skinned creatures cel "fur", tree_/plant_/bush_ ids flora, the rest toon
                                             # with the manifest `mats` knobs. opts: character, creature, flora, outline,
                                             # emissive_glow. Materials are converted once and shared.
Look.toon(color, {surface, look})            # a toon material from knobs (web toon())
Look.cel(src_material, kind, extra = {})     # one character material (extra: shadeK, head_c, head_rigid, hair_top, brim_y, uv_m);
Look.surf_of(part_name, finish = "")          # a cloth part's surface class (Look.SURF): wool felt cotton silk leather metal glass
                                             # Look.outline_for(cel_mat, kind, mesh_k = 1)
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
sky.info                                     # hour, night, eclipse, overcast, sunlight, exposure, phase, cover, rain, sun_dir,
                                             # moon_dir, moon (night Moon out 0..1), key (key light intensity)
sky.view                                     # the SubViewport the 3D and the post draw in (HDR 2D, root's pixel size)
# event: "sky:night" (bool) when night crosses 0.5

# water
var water = G.sys("water")
water.level_at(x, z); water.is_water(x, z, y)
water.add_body(x, z, y, w, d, calm = 1.0, round = false); water.remove_body(node)
water.add_sheet(x0, z0, y, cell, nx, wet)      # one height, many hollows: a byte a cell (the Lampwick Fen's pools)
water.wake(pos, strength)                    # foam ring under the broom / a swimmer (32 slots, 2.4 s)
water.spray(pos, amount, velocity)           # droplet burst
water.set_mirror_scale(s, every = 1, shadows = true)   # planar mirror: size per axis (0 = off), refresh, sun shadows
water.mirror_stats()                         # {on, scale, size, draws, objects, shadow_draws} of the mirror pass
# event: "water:bodies" (count) after add_body / remove_body
# render layers: 16 the mirror's own light, 17 the sun, 18 left out of the mirror (grass rings), 19 water, 20 fx
```

Materials expose `land` (vec3) on grass: the place's sun / dusk / night weights (the web's Veil zones). In
2.1.0 the Veil sits far off the map, so the default (1, 0, 0) is right everywhere.

## Foliage between the camera and the player

The chase camera sends the final view-space centre of the traveller in `mv_follow_focus` after
shoulder aim, bank and recoil. `sightline.gdshaderinc` feathers only foreground leaves and fine
sprays inside the resulting tapered ellipse. The solid trunk, its collision and the view beyond
her remain. It uses ordered coverage in the existing draw. The water reflection, free camera,
composed shots and cutscenes keep their foreground. For a useful test, face south at the low
fork around (1166.15, −229.57), then sidestep and aim through the branches in both renderers.

## Grass

The web blades as MultiMesh patches. Each instance is an S × S m cell of B curved blades. Each blade's vertices sit at
its root, and the shader grows the blade on the field's ground height, so one patch mesh fits any terrain. Cells sit
on world-fixed grids, and every cell turns or mirrors the patch by its own hash, so there are no rows. Rings per tier
(`Look.GRASS_RINGS`, from the web RINGS): high 0.8 m × 76 blades out to 4.5 m (the web's 104 until round 19, whose
broader blades need fewer), … 3.6 m × 26 blades out to 125 m.
Rings hand over in a dithered band; the last one shrinks into the terrain's painted grass. From the broom the rings
whose blades would be under a pixel wide are hidden (`Look.RING_TOP`: once the ground is farther below than 1.6 × the
ring's radius, 22 to 120 m); near the ground they are back. Every ring but the innermost is cut into 8 wedges, and each
wedge's box is as high as the ground under it (`Look.grass_follow` asks `World.ground_span`, which keeps the lowest and
highest ground by blocks of 16 m): the shader grows the blades, so the engine cannot know, and with a box as tall as the
mountains it drew every wedge whenever the view tipped up or down. A wedge over the sea's bed is hidden. Blades avoid water (ground < 0.3 m), footpaths, the floors
of rooms and open pool water (below).

What grows is the land's ([lands.md](lands.md)): its height, thickness, droop, share of dry stalks, tip colour and
flowers. A blade has three tones: the ground's own colour deep in the shade between the roots, the land's green on the
body (straw where the land is dry), and the light tip colour on its last third, deep in hollows and pale on crowns;
clumps of half a metre to two stand a little apart in value (`mv_tussock`). A short turf's tips stay closer to its ground's
colour, so a mown or grazed land reads as a lawn and not as a scatter of tufts. Dry seeding stalks with pale heads come up
as the land is dry. From 5 m out the blade turns into a stroke of the far field's colour (`mv_meadow_far`), all of it by
42 m. A blade keeps its vertex normal on its back face (the web sets `normal = vNormal`); Godot
turns the normal round on the back of a double-sided surface, which before round 8 left every blade seen from behind
in its own shade and the near meadow 25-40/255 darker than the web. Light: the web's sun on its `flora-grass` material (planes and
wrap .4 as every lit surface, rim .12, translucency .55) plus the blades' own back-lit glow (grass.js `vGTrans`) and,
seen against the sun, the light that has come through the leaf: its own colour squared and warmed (× (2.3, 2.1, 1)),
so a blade, a petal or a rice leaf glows clear yellow-green, its colour or gold, never grey (round 17); the
roots' darkness is in the colour only; the indirect is × 0.85 wherever the sun does not reach (web `mvLitK`: cast
and cloud shadow and the faces turned from the sun). A blade's normal starts from the ground's (web gGround `tn`),
rounded over its clump toward the tip, so a hillside's grass takes the same light as the painted terrain past the
rings (round 12; before, every blade shaded as on flat ground). The wind crosses a field in crests some 40 m apart that
come and go in gusts (`mv_wind_wave`): the blades lie over in them, limp grass farther, and turn their pale sides up.
Height: tussocks of long leaves over lower turf (0.52 to 1.16 of the land's own height, by the 23 and 57 m noises), trodden
short at a path's edge, uncut and a fifth taller just beyond it, where the verge leans over the path; a soft field
noise (1.9 m, × 0.82–1.18) varies it from clump to clump; and within 3 m
a blade that would reach the camera's height stops 0.3 m under it, never under a quarter of its length, so the lens
stays clear and a low camera still stands in grass (round 17; the web's `eyeLevel` cut such blades to a tenth, which
left a bare disc round a low camera with a hard wall of tall blades behind it). Clumps (round 17, `Look.grass_patch`): n × n clumps per
cell, 4 in 5 blades in a clump fanning out from its centre (1.12 − 0.3 × the distance from it, leaning out with it),
1 in 5 loose, some of them low basal leaves.
`grass_range` and `flora_density` in the tier cut rings and scale blades.

**Wild flowers.** The web's meadow sprays (flora/meadowFlowers.js, grass.js flowerRings) ride on the grass rings:
`Look.FLOWER_RINGS` per tier (high: one spray per 2.2 m cell out to 21 m, 3.4 m to 74 m; each ring grows in over the
previous ring's fade band; farther out a drift is the coloured tips of the blades, then paint on the ground), each ring split into 8 wedges (`FLOWER_SECTORS`) so the frustum drops
the ones behind the camera. `Look.flower_patch` is the web's spray: near, 4 stems with two leaves and 3 heads of 8
petals (3 tris each, a blunt tip) round a 5-tri centre (632 vertices); far, 3 stems with 2 heads of 5 wedge petals
round a 3-tri centre (138). The heads are shaped in the vertex shader by species, read from the petal colour
(`fl_kind`): daisy (white, 8 thin rays, flat, a domed yellow eye), cornflower (blue, 8 ragged rays, a flat funnel ring,
a dark tuft), buttercup (yellow, 5 broad petals, a deep cup), poppy (red, 4 round petals, a cup, a black eye),
bellflower (violet, 5 petals, a nodding bell); petals pressed into a cup and bent normals, so the light runs across a
head; a bud on one stem in eight. A head is life
size near the eye (2–4 cm of radius) and keeps about the same size on screen farther out (1.3 cm per m) until it
reaches the far rings' size at 12–24 m, so the meadow keeps its colour from the path and the broom; petals let the sun
through (translucency .9). Round 17; before, every head was a flat 6-ray pinwheel 30–40 cm across, the same size and
colour across a spray, the rays reading as slashes edge on. The grass shader's
flower mode plants it where the grass grows (the same zones, plots, wood and paths), off the path shoulder (3–5.5 m)
and the river banks (4–6.5 m), out of the flower sea, in the lands' drifts and along the shoulders of the paths, hardly
between them, taller with drooping spikes by the water and in the woods (nodding heads). **Drifts** (`mv_drift`,
[lands.md](lands.md)): bands of 8–30 m across where every cell blooms with one of the land's two flowers, one stem in ten
with the other, and both mingled where two such bands meet; the stems reach as high as the land's grass, so the heads stand over its tips. A share of the grass blades
in a drift (8 % from 3 m, 42 % from 40 m; none in a plot, a seed clump or a night place) stand 22 % taller as flower
stalks, thin below, their top third a spike in the drift's colour (no far stroke colour over it), so a drift reads as a
patch of colour at 20–120 m with no extra geometry; along the water (from 3 m out) a loose drift of violet spikes. Petals
turn red-orange in a dusk place and moon-blue with a glow in a night place.

**Meadow colour (`mv_meadow`, render/lands.gdshaderinc).** The terrain and the blades paint the same ground colour: the
land's two tones in swaths laid by the wind, then value, sun-dried crowns over cooler, deeper hollows
([lands.md](lands.md), "How the ground is painted").

**Magic's marks.** Burns, wet and frosted ground and the blasts' bend come from `systems/marks` through
`render/marks.gdshaderinc` (globals `mv_marks`, `mv_marks_rect`, `mv_blast_a/b`): the blades vanish on a burn and grow
back as it fades, darken on wet ground, whiten under frost and lie down in a blast; the terrain chars, darkens and
frosts. Numbers and cost: `docs/systems/marks.md`.

**Forest floor.** The bake's `terrain/woodland_r8.bin` (web scorch alpha: the floor under established crowns, same
grid as the data texture) is loaded once by `Look.woodland()`. Under the crowns, off the footpaths, the terrain lays
humus (`0x72634c` to `0x78825c`, × .82) and drops the lawn detail; the blades grow 65 % shorter and darker
(× `.75, .81, .72`), as the web's `woodFloor`.

**Baked flora (`Look.world_material`, web flora/material.js).** The foliage atlas is linear data (R shade, G tint
mask, A cover): a crown takes `mix(col2, tint, G)` times the broadleaf pigment (painted crowns, `mv_canopy_pigment`)
or `0.25 + R`. A "mul" part (a trunk, a stem) keeps its own vertex colours times the land multiplier, never the
leaves' tint: Godot multiplies the instance colour (the tint c0) into COLOR, so `Look._mesh_colours` hands the shader
the part's colours as a one-row float texture read by `VERTEX_ID` (round 11: the web's bark shading, 0.78 at the root
to 1.0, and the ring bands; before, their mean). The places' site trees (web decor.js procTree) come out of the
bake with no tint
(every instance colour 1), so the City of Magic's courtyards went lime green: `Look.site_tree_tints` gives them back
their leaf colour from the web's own placement (bellcrown.js courtyardTrees: tree i on its grid point, golden ginkgo
west of x −60, mauve maples north of z −120, pale birches at the inn's corner, olive elsewhere, `palette[i % 3]`;
journey-rooms.js the four yard trees by the hometown house). The world writes it into the instance custom data when
it loads an `im_siteTree_` block, so the bake and its checksum stay as they are. The foliage atlas carries the web's
coverage mips (atlas.js coverageMips: per 4 × 4 tile and level, alpha rescaled by binary search so the share over the
0.42 cut stays the level 0 one): `tools/look/gen-flora-mips.mjs` writes `render/tex/flora_atlas_mips.png` (the levels
stacked, 11 of them, 558 KB, +1.4 MB on the GPU), `Look.flora_atlas` builds the mipmapped texture from it. Without
them a far crown thinned to a lace of holes. A card takes its light and shadow at its centre, 0.45 m out along its crown
normal (`LIGHT_VERTEX`, web VERT_BILL_WP), so shadow-map edges do not run across it. Knobs as the web's `flora`
material: translucency .55 on every part (trunks too), bark rim .055, wrap .4. The painted crowns are the web's
(procgen.js broadTree with the broadleaf tile, and the conifers' tiers; not birch, willow, maple or ginkgo, which are
specimen trees). The conifers' tiers take the needle look (rim .04, wrap .57, trans .24, `Look.PAINTED_LOOK`). The
painted broadleaf take the web's LEAF_LOOK (.28 / .55 / .75) when the bake carries their clumps: crownPlane gives them
the web's darker cores (round 15: grey_lane's canopy d 29.6 → 7.3 against the needle look). With an older bake they
keep the needle look; LEAF_LOOK on the bake's own shade read 15–20 levels too light. The specimen crowns take
.13 / .55 / .48, the hawthorn its own,
other leaves .28 / .55 / .75 (`Look.LEAF_LOOKS`); fern, flower, reed and berry atlases their second colour
(`FLORA_COL2`). The site trees' rows are typed toon in the bake (named `flora`) and went through the toon path until
round 14, which read the birch's bark map (data: R shade, G 1) as a colour: yellow-green trunks. They take the flora
look now. The bark is a FLORA_TEX read like the atlas (`tex_mode` 2: the part's colour × (0.25 + R), from its own
repeating `bark_lin` sampler), solid (the site rows carry the atlas' alpha test all the same) and lit as bark.
Trunks, limbs, rocks and walls are `solid`: the web's tube builder winds a trunk inward, so its near side is a back
face and both editions light it on the turned normal, but Godot's SSAO reads that normal from the normal buffer and
buried the trunk in its own occlusion (the web's GTAO works from depth alone). The buffer takes the outward normal,
`light()` turns it back (`v_back`): the cottage birch 84,80,72 → 167,152,132 (web 162,146,128), grey_lane's
right_mid d 18.6 → 16.3.
The leaf cards take the web's crown volume (VERT_CROWN; round 14): each card corner the crown ellipsoid's normal there
(0.86, its own 0.14, up 0.1) and its tone. Centre and radii from protos.json (`crown`), the site trees' from their row
(`fCrown`, `fCrownR`). The unpainted crowns (the specimen trees, broad5, the bushes, the site birches, maples and
ginkgos) take the vertex colour's hue times a lit top, a shaded underside, a darker, cooler core (CORE_LEAF 0.8 / 0.88
/ 1.05) and each clump's own lit top (the corner's height over its clump centre). The painted broadleaf crowns take the
web's `crownPlane`: one flat value per clump by where its centre sits in the crown, lighter outside and on top, the
core cooler and darker. Every leaf part's clump drifts in hue (±14° about the grey axis) and value (0.92–1.08) by its
phase and the plant's (web `aFx.z`; here a hash of the instance's origin), so a crown is a range of neighbouring
greens. The clumps come from the bake (round 15, `tools/bake/page.js`: web `aLeaf` as CUSTOM0, the vertex colour's
green as CUSTOM1.x, so the shader can divide the vertex shade back out of COLOR, which carries the instance tint;
`Look._mesh_colours` sees CUSTOM0 and sets `has_leaf`). With an older bake the clump term enters at its mean (0.875),
the painted crowns keep their own shade and nothing drifts.

**Surface detail (web veilhook FRAG_DETAIL, `mv_surface`).** Trunks take the web's bark, boulders, cliffs and moss
rock, dry walls rock, fences wood, hay bales paint (`Look.SURFACES` kind → layer, metres per tile, amplitude, bump,
fine; `FLORA_SURFACE`): a macro drift from the noise (1/97 m), the layer read triplanar (planar faces by the normal's
screen derivative), a fine speckle within 22 m, albedo and normal bend from it, and its height shifts the cel band.
Past 85 m only the drift remains. The fine speckle is off on low.
The baked world's toon materials take it too (`Look.surface_of`, web surfaceOf): a row's own `userData.surface`
(stone, wood, plaster, tile, paint, …) picks the layer; untagged, untextured rows get the drift only; textured,
see-through, flora, terrain, water and grass rows none. So the cottage's planks and hearth stone, the plaza stains,
the city's walls and paving, the crown road and the lake rock read as painted surfaces, not flat colour. Cost: up to
three pattern reads, one drift and one fine read within 85 m, about 60 ALU; one drift read past it.

**Crop fields.** The bake merged the countryside's painted parcels into one mesh (material "flora-fields") and lost
the web's per-parcel field attribute, so they drew white. The toon shader paints them again from the web's own plan
(`render/tex/fields.json`): a 16 m grid of up to four parcels per cell, each parcel's lavender / wheat / barley / hay
/ poppy rows along its own axis (web flora/fields.js), ragged at the edge. A footpath goes through a parcel, not under it, and
close by poppies are single heads round a dark eye. The web's numbers are colours for the eye, so they
are darkened to light (`pow 1.75`), and a row of lavender is a file of cushions with dark between them, not a band.

**Banks and slopes (web grass.js gGround, terrain/shader.js).** No blades on steep ground (`1 − smoothstep(.17, .27,
slope ± .06 noise)`, the slope from two field reads 2 m out), on the river's gravel bank (`1 − smoothstep(8, 11.5 + 3
n2, river m)`), on the beach (`mv_sand`: sand in tongues up to 0.8–3.6 m over the sea, away from rivers) and below 0.25–0.5 m; the damp
strip beside the bank tints the blades `× .8, .9, .84`. The terrain paints the same bank with the web's river gravel
(`0xc9bda0` / `0xa39a86`, damp before it) with cobbles in bars, the sea's sand with a wet band, ripples and a
thread of weed and shell along the last high water, both in the land's own stone ([lands.md](lands.md)), and its steep
ground as rock (below). Cost: the blades +2 field reads.
While the trial lake is flooded (`World.set_flooded`) the rings read the bake's height patch (`Look.grass_flood`, a
327 × 227 RF texture) inside its rect: on the dry field the blades hung 12 m over the water.

**Where grass stays off.** The web's grass.js gGround decides it from the ground; `World.grass_clear_zones()`
lists the same places and `Look.grass_clear` hands the near ones to the shader:

| zone | from | grass |
|---|---|---|
| room floors | parts.json room shells grouped by transform, box rounded out to whole metres (home and Fran's house = the web's `homeEdge` / `cabinEdge` 9 × 9 m, the two inns 9 × 12 m) | none; back over 1 m outside |
| pools | systems/water bodies (the two rock pools, crater ponds), level from the body | none where the ground is below the level; 1 m band |
| settlements | web terrain/shader.js SETTLE at the bake's poi: hometown gravel 0.62 × 58 m, city flagstones 0.34 × 250 m, gate and practice dirt, inn dirt + leaves, bell keep, roof, trial | plaza bare (rim `smoothstep(pr − 1, pr + 2.5)`, ragged by the terrain noise); dirt yards keep grass islands toward the rim; inside the settlement blades × 0.92 × 0.88 shorter, paths 0.7 m wider, turf trimmed to half for 7 m round a plaza |
| the city | web bellcrown.js BELL: (−2157, −609), half 234 × 157 m | none, `smoothstep(−0.2, 1.2)` at the edge |
| crown country | web journey-map.js CROWN: (−1250, 455), r 40 m | none inside the ring wall (±1.5 m) |
| flower sea | poi flowersea, r 64 m | lower turf (× 0.62), from 12 m inside to 6 m outside |
| farm plots | web paddyLayout.js around the hometown (r + 6 to 170 m, flat, 1.4–22 m high, away from paths and rivers), 26 × 17 m plots on the rotated grid | young and ripe rice grow as plants to the tier's reach (60 m on high; below); tilled soil bare; vegetable beds grow low dark rows (0.34 m); the meadow thins toward the plots |

The rims, yard islands and vegetable tones read the bake's terrain noise (`terrain/noise_rgba8.bin`, the web's
gNoise; `Look.grass(…, ground_noise)`), not the look's noise4.png. A blade vertex loops over what its ring holds
(about 0.1 ms a frame per box / disc on high; the farm adds two field reads near the hometown), so `Look.grass_follow`
hands the rings only what lies within their reach + 16 m of the camera, again every 16 m she moves: nothing in the
open meadow; at home the home's floor, the hometown and its farm ring. `Look.grass_clear` sets them at load and on
`water:bodies`; nothing runs per frame. Up to 32 boxes / discs and 8 settlements at once. Baked flora needs no
clearing: no instance stands inside a room, and the tarn's 7 lilies and 26 reeds (6.2–7.2 m out, in the water) are
the web's own planting.

**What lies on the grass.** A thing that rests on the ground keeps the blades and flowers down under it:
`Look.grass_hold(node, half)` registers it (half = its box's half extents in its own frame; none: the box of its
meshes, taken the first time it is near). Registered today: every craft part (`CraftSystem.spawn`: the logs a felled
tree leaves, crates, barrels, planks, the camp's logs) and the wilds puzzles' chests. A rigid body counts only while
it rests (asleep or frozen, not held on the thread); anything counts only where its bottom lies within 0.6 m of the
ground (not up on a roof, a table or in her hands). `Look.grass_follow` looks every 0.25 s and hands the 16 nearest
within 60 m to the rings as oriented rectangles (its box's footprint: centre, long axis, half length and width, the
bottom's height; `press_*`), and sets them only when they changed: none under the footprint, short over 0.32 m round
it. Round 17; before, blades stood through a felled tree's logs and a chest's base. A static prop with its own
footprint in data (a story table, a fire ring) stays a `world_fixes.json` grass_clear entry.

**Rice.** The young and ripe plots grow the web's rice (terrain/paddies.js, ricePlant.js) from the grass blades
themselves: a hill every 0.46 m on rows 0.57 m apart (odd rows shifted 0.28), on the hills whose farm weight passes
the web's 0.33 + 0.29 (1 − hash) cover test; the blades near a hill gather on it as one plant. That weight is the
web's CPU farmWeight, whose shrine term keeps off Fran's forest glade (POI.forest, `Look.PADDY_SHRINE`), not the
hometown's as for the ground paint and the grass (plotGLSL). On the web that weight alone also planted rice on the
plots 64–125 m from the village, in the meadow's grass; the client takes the lower of the two weights (round 17), so
rice stands only where the ground is painted a plot, and a bed near the glade stays bare and painted. Detail levels per tier
(`Look.PADDY_LODS`, the web's paddies.js profiles): near / mid / reach m and the hills kept beyond near, high 7.2 / 21
/ 60 m, every hill, one in 2, one in 5; med 6.2 / 17 / 50 m, 1 / 3 / 7; low 5.2 / 13.5 / 38 m, 1 / 4 / 9. A plant has
near young 10 leaves, ripe 3 stems and 6 leaves (the web's); mid young 6, ripe 2 stems and 1 leaf (web 2); far young 2
(web 3), ripe one stalk card twice as wide as the web's two (frame cost, below). A row's hills go in groups of the
stride and one of them, by hash, takes the group's blades, so the far rings' few blades still make whole plants; the
patch's evenly scattered blades (1 in 5, `grass_patch`) go first and the clumps make up the rest, so every plant gets
about its count. Shapes and colours are ricePlant.js': a ripe stem (half-width 1.1 cm, mid 2.2, far 5.5) rises to its
peak at two thirds of its length, then its panicle arcs over and hangs the tip 0.2 m lower and 0.3 m out, golden over
the top third (grain shadow / grain / light across it); its leaves grow from 0.4 m up, widest halfway, the folded half
0x858547 and the sunny half 0xc8b459; young leaves 0x337247 / 0x89b85d; all × (.95, .965, .95), the tops lighter as a
gust runs over them (cropMaterial). Light is the web's crop material, not the grass look: a solid lit on the face
toward the eye, rounded across a stem and folded across a leaf, rim .3, and (round 17) a little of the grass's
back-light, so a field against the sun glows gold at its edges instead of standing as dark sticks (round 12 had none;
before it, up-facing blades with the grass's full translucency read as pale straw). A far ripe plant (one stalk for
the hill) takes its grain colour down to its middle, so a ripe plot reads golden from afar. The
plants thin out over the 8 m before the reach, where the terrain's far rice paint (green rows, golden tops; its
`paddy_reach`) takes over. Parity kit, isolated sweep against the web's frames: the ripe bed (`paddies_ripe`) d
41.7 before round 12, 21.9 after. Cost: below ("Frame cost").
`Look.PADDY_CROPS = false` turns the plants off (and the CPU mirror with them): the beds are then bare and painted.

**Ground paint.** Where the blades are gone the terrain carries the web's ground (terrain/shader.js), fed once at load
by `Look.terrain_ground` (the same settlement and farm rows, the bake's terrain noise): raked gravel rings round the
hometown (0xcfc6b3, ridges every 1.14 m that tilt the normal and catch the light, darker at the rim and the walls),
flagstone plazas (0xc2bcb0 / 0xa29c92, moss toward the rim, snow on the peak shrine), dirt yards (0xc6ab86 /
0xa58c6c: worn pale middle, damp patches, cart ruts, leaves along the walls), lanes inside a settlement 0.7 m wider
and paved, and the plots: flooded rice beds with the sky in them and darker hill spots, tilled furrows every 0.29 m,
stubble with golden tops from afar (web 0x80673d / 0xa29853 stubble, 0x9d994a / 0xceaf58 tops), vegetable rows,
grass dikes. The plot paint mixes in linearly with the farm weight, as on the web, so a plot's soft edge fades into the
meadow instead of a hard stripe; the ripe and young beds take their far look (golden tops, green rows) in full from
the rice's reach (`Look.paddy_reach`) on. The stone and soil details of the web (terrain/detail.js, baked at boot)
are procedural here: cell noise for flagstones (0.68 m) and pebbles (3.6 cm), mip-mapped noise for grain, each
blurred to its mean before it would alias. Open grass carries the web's lawn: tone drift (× 0.9 + 0.12 n3 + 0.08 n4),
then the GRASS detail tile (2.4 m, blade strokes) and, in patches, the CLOVER tile (1.5 m), both made by
`tools/look/gen-ground.mjs` from the web's detail.js and read in two tilings that swap by a noise (no visible repeat);
their flower flecks take the land's petal colours, their cavity darkens the gaps, their relief
tilts the normal (× 0.55, fading out from 20 to 38 m); since round 19 all of it at `LAWN_DETAIL` 0.55 of that. Near
the camera the ground takes the shade between the roots (`ROOT_SHADE`, less of it where a land's short tufts leave the
ground in the light), out by 32 m, and turns into the blades' tips from 8 m on.
So the crown country's lawns and a verge are painted grass, not a flat green. Cost against
main's terrain shader (high, 1920×1080, in-process passes in ABBA order, machine loaded): within the noise on the
crown lawn (−0.8 ms), a meadow (−0.4 ms) and the hometown street (+0.4 ms); round 3's gravel and plots cost +0.7–1.1
ms on an idle machine.

## The ground, near and far

The ground is one shader body (`render/terrain_body.gdshaderinc`) in three shaders. `render/terrain.gdshader` is all of it;
`render/terrain_far.gdshader` sets `TR_FAR`, which makes `close_by` and `det_k` constants, so everything that has faded by then is
compiled away: the lawn's strokes and clover, the paths' trodden grain, paving, setts and pebbles, furrows, puddles, tide marks,
the shade between the blades' roots, the rock's chips, fine breaks, near strokes and moss leaves, sparkles on snow.
`render/terrain_out.gdshader` is the far one `unshaded` (`TR_OUT`), for the ground past the end of the sun's shadow maps: no
shadow is to be looked up there, so the pixel asks for the key light itself (`ground_light`, the one function `light()` calls
too) and is spared the engine's loops over lamps, probes and splits. The picture is the same to a level or two of 255.

- **Who wears which** (`systems/world/ground_skin.gd`): a tile or a rock of the landforms wears the far one when the nearest point
  of its box is farther off than `reach()`: 190 m, where the lawn's detail ends (`DET_FAR`), or where a pixel covers 0.216 m
  (`step_k` 4), whichever is farther: 224 m on 1080 lines through the game's lens, 449 m on 2160, and a zoom moves it at once. It
  goes over 28 m behind that line and comes back 12 m behind it. Past the tier's `shadow_distance` (260 m on high) and 16 m
  more it wears the outer one; ultra has none, for its bounce light reaches that far. Ground that a wide lamp lights
  (`place.wide_lamp`: the crater's two wells, the glow over the lamp fen) stays in the far one, so that the light shows from
  afar. Places' own parts (`finish` "rock") keep the near one.
  `tests/test_ground_skin.gd` holds the constants to the shader's.
- **Its parameters** are set through `world.skin.put(name, value)`, never on a material, so all have them.
- **All are ready at once.** The engine builds a shader anew for every kind of mesh (its vertex format) and a frame that draws the
  first of its kind waits for it: 21 such builds when one first flew up to the bay's rocks. So `wear()` lets each kind meet every
  material on arrival, on a twin that is never shown.
- **A pixel pays for what it is.** A wall (`bare_rock`: rock whatever the brush says) reads no lawn, land, farm, path or shore,
  open ground no rock, and nothing asks for snow where none lies. Branches are only safe for texture reads that bring their own
  mip: `tr_mip` / `tr_noise` give it from the pixel's size (`px`, `face_px`, `aa`), measured before the first branch. A plain
  `texture()` of a mipmapped map belongs before the branches or not here at all.
- **The painted normal goes to `light()` as `v_n`**, not to `NORMAL`. The engine draws the ground twice, first for depth and the
  normals the ambient occlusion reads; whatever feeds `NORMAL` is worked out in that pass too, and here that was all of it. So the
  occlusion goes by the mesh. What it used to make of a painted plane that is turned away from its wall the shader says itself
  (`AO`, `facet_ao` 0.38 where the tier has `ssao`, thinning from 50 to 300 m like the engine's). Indirect light (`sdfgi`,
  `ssil`: ultra) goes by the same normals and would lose the planes for good, so there `Look.ground_shader()` picks
  `terrain_gi` and `terrain_far_gi` (`TR_NORMAL`), which write them and take no `facet_ao`.

## Rock

Every steep slope, crag, tower, arch and floating isle wears one painted rock (`render/rock.gdshaderinc`, the rock block of
`render/terrain_body.gdshaderinc`), made to read as big hewn stone from a kilometre down to 15 m.

- **Which way a wall faces** is asked of the whole wall. The world works it out from the heights once, when it loads
  (`wall_n`, a normal map of 8 m a texel smoothed over 16 m; `systems/world/world.gd`). The ground's 2 m grid climbs a
  cliff in flutes, and whatever is read from a flute stripes the wall like a bar code: its normal, its shadow, even the
  screen's derivatives. So a wall takes `wall_n` for its light and its planes, how fine a detail may be comes from the
  distance, and its shadow is looked up 3 m in front of it. The landforms' own meshes keep the planes they are cut in.
- **One relief runs through the whole wall.** Its buttresses (62 × 150 m) turn it to the light and away from it, blocks of
  20 × 30 m break them, chips of 7 × 10 m come in within ~150 m and a finer break of 2 × 3 m within ~70 m; blocks and
  buttresses are twice as big on the Frostwatch and the tepui, 1.6 times on the chalk coast (`ROCK_BIG`). Nothing starts
  anew at a bed: planes that end at every bed read as courses of masonry. `tools/look/gen-facets.mjs` cuts a slow relief
  into straight-edged blocks: every block takes the slope the relief has there, rounded to the few directions in which such
  rock breaks, so neighbours often lie in one plane and an edge is either proud (a worn light line) or an inner corner
  (shade). `rock_tiles.png` holds the blocks and, in its second layer, what has broken off them: turn, tip, tone, distance to
  the nearest open joint, all with mip-maps, so a far block fades and never glitters. A wall turns in steps of 40°, every
  buttress on its own side of them, so a mountain a kilometre off shows a few big planes instead of a mosaic.
- **Ledges** (on slopes too steep to walk up) stand 30 m or so apart (times `ROCK_BIG`) at uneven heights, each on its own stretch of 40–120 m, thin at both
  ends (`tr_ledge`; one in five runs on and on), and every buttress carries its own a little higher or lower than the
  next, so no line runs round a mountain. Turf or a lit lip on top, below it an undercut that runs out into the wall.
  Between them the stone is bedded, 3–8 m a bed, each a shade paler or deeper than the next, and gone here and there.
  Hewn meshes (landforms, the pillars of the great walls) have real ledges and get no painted ones.
- **One brush at every distance.** Every face carries a slow wash of its own and a few strokes laid the way it leans, more on
  one face, hardly any on the next. As on the fields the distance picks among the octaves of one noise, so from 50 m to a
  kilometre off a stroke is about as big on the canvas; nearer by it keeps its size, about a metre, and grows fainter. On
  open ground a stroke loses its hard edge between 90 and 300 m: with it a green hill wears camouflage. The
  same strokes tear the lip of a ledge, the rim of the moss and of the snow, the turf's edge and the tide line, so none of
  them is airbrushed. Near by the open joints thin out, because a net of cracks reads as plaster, and the planes part more
  clearly instead.
- **Light and shade as a painter lays them.** Whatever the hour, a plane turned to the sun's side of its wall is pale
  and warm, one turned from it deep and cool, so the planes read under a frontal sun and in the wall's own shade.
  Shaded rock takes a clear, cool sky light, dark stone more of it than pale (4.0 to 1.66 times, `light()`), and where
  shade, foot and stain meet the stone keeps 0.55 of its value and never less than 0.10: a gorge is dim, not black (0.10 and
  more on the screen, linear), cinder in the sun stays deep, and a shadow on chalk is no pane of blue glass. A plane the sun grazes stands in half light instead of flickering between the
  two, and every painted plane takes two fifths of its light by the way the wall or the hewn face under it stands (`v_face`): turned
  from the sun it is a tone in the wall, never a hole in it. Corners behind a pillar and cracks in it carry a painted shade
  (`v_col.a`), and no sun runs down inside a crack (`v_rock.w`), where it would be a bright string. Turf on a ledge is
  shaded as turf. The painted clay is one stuff, whether it lies as soil or stands as a wall, and the fire mountain's black
  soil takes the sky's light like its stone: else the torn rim between the two is a rash of black specks in every shadow.
- **Colour** is the land's own stone (`mv_land` layer 3), or the landform's `map_tint`, lifted where it is darker than a
  mid grey; tall warm and cool zones that lie like water stains down a wall, warmer at the foot and paler and colder from
  90 to 420 m up, a rusty cast on a buttress here and there. The region's style (`data/map/landforms.json` `tint[].style`,
  `map_tint_style`): x dark stains below the ledges where water seeps out, y a bed of dark flint just under a chalk
  ledge's height, z how deep the joints are, w how green the ledges.
- **What lies on it.** Grass and moss on ledges and flat tops up to the tree line, within ~50 m with the lawn's own leaves in
  it, within ~20 m torn by single tufts (in round cushions where one can stand; on a steep wall and from afar by the wall's own
  strokes, which run down it), its lip in the light and a little of its shade on the stone (the lawn's rim over
  bare rock likewise), here and there a garden hanging a few metres down from a ledge, loose stones of the same rock where it lies no steeper than they do (up to
  about 50°, drawn in the face's own plane; on a talus close together, in grit), a dark wet foot with weed where the sea stands within 9 m of the wall, a hand's breadth to a metre of wet stone where a wall stands in a river and moss in
  its joints above that, wet rock where a fall runs. On the fire mountain rain has cut gullies straight down the flanks and the
  last lava lies in dark tongues on some ribs between them (the same gullies as in `systems/world/dykes.gd`: trees hold
  there and nowhere else on the steep), and no joint opens in its cinder; its dykes and their blocks are black basalt in
  columns a pace wide, cracked across. The
  Frostwatch's snow lies on ledges, heads and
  gullies in drifts some 100 m long, and up the crown on ever steeper faces; the bare stone between is colder there, and
  nothing in the pattern is small enough to turn the wall to cloth from afar. A round hill turns to stone only from about
  38°, so it has one or two rock faces, not a rash of them. On a beach and on a
  brook's bank only a real step (from about 45°) is rock: sand and gravel run up to its foot.
- **Shapes.** The landforms are hewn too (`_hewn` in `systems/world/landforms.gd`: every face flat, its edges split),
  with real ledges and an uneven plan, and solid exactly where they are drawn ([map-design.md](map-design.md) §6); the
  turf on a tower is torn along its rim and hangs over it. Against the great walls of the ground itself stand hewn pillars,
  flakes and ribs with ledges of their own ([map-design.md](map-design.md) §7); lower cliffs have their ledges painted.

A rock pixel takes 8 to 12 reads for all of this: the wall's facing, four or five noises, two to four tiles, the land's
stone, the stains, the loose stones and the moss's leaves where they show. `wxz` and `aw` (which way a face looks) serve the snow block after it.

## The flower sea

Chapter three's clearing (web flower-lands.js: 36 000 heads in bands of red, blue and yellow with pale and violet ones
between, each on a 0.6–1.2 m stem, leaning to the sun). The bake draws a head as a 10-tri star 26–66 cm across on two
crossed 3.5 cm stem cards. The look (setup) swaps both through `world.set_source_look`, without shadows (as the web's):

- `flowerSea:heads` → `FlowerSea.head_mesh()` (105 tris): a clump of five heads, the main one on the stem and four on
  3 mm stalks that leave the stem 0.32 m under its top, plus one bunch card and one bed (below). The instance colour picks the flower
  (`render/flower.gdshaderinc` fl_species; the classes hold for the grey return's colours too): field poppy (10 cm, deep
  cup, black blotches, the seed box), cornflower (7.5 cm, a ring of toothed funnels round a violet tuft; the violet
  heads too), meadow buttercup (7.5 cm, a lacquered cup with a glint, its back yellow too), ox-eye daisy (7 cm, rays round a domed golden
  eye) for the pale ones: garden-grown, a little larger than wild ones (round 17; before 9 / 4.5 / 5 / 5.5 cm, so from
  the path the bed showed between the heads as flat pads). Each head is a cup shaped in the vertex shader per flower,
  painted from `flower_heads.png` (value-led: dark petal bases, lit rims, veins, overlap shadows; procedural,
  `tools/look/gen-flowers.mjs`), tinted by the band colour where `flower_heads_m.png` r says so, × 1.5 so the painted
  lit rim no longer rings every head with pale (the centres keep their colour and dull with the grey return). Across a
  band the petals run in light and deep patches (`mottle`: a 7 m noise, up to ± 30 % in value, a 16 m one drifting
  warm / cool by a few %, per clump), so a band reads as a field of flowers, not a painted plate.
- `flowerSea:stems` → `FlowerSea.stem_mesh()` (10 tris): a bowed strip 5 → 3 mm wide turned to the camera, with two
  lance leaves low on it, tinted by the instance colour (so the grey return reaches them).

Life size within 3.5 m of the camera. Farther, so the bands keep their colour mass across the sea, the heads grow (× 4
by 30 m, clump spacing × 1.5), tilt toward the camera (`face`: up to 0.35 rad from 12 m to 40 m; before round 17
0.75 rad from 6 m, so the mid heads faced the lens like stickers) and gain a little chroma against the haze (`far_sat`
.35, was .6: the far bands read neon), and
the bunch card (a 0.55 m card of painted side views crowded in its upper half, only its top 55 % drawn, × 1.8 far,
turned to the camera, on 40 % of the band clumps and 15 % of the pale ones) fills the gaps between them; its flowers
dissolve one by one as the eye comes within 3.5 m (none within 1.5 m).

Under them lies the bed, so that from the broom (5–30 m) a band reads as one dense colour, like the strip fields of
Shikisai-no-oka, with only a thin dark green between the heads: a 1.3 m tile (× 1.3 far) of life-size heads seen from
above over the band's own dark leaves, looser toward its ragged edge (`render/tex/flower_bed.png`, 2×2 tiles of 512 px
in the heads' order, + the same mask channels), lying flat 0.28 m under each band clump's stem top, turned by the clump's
jitter, never under the pale and violet heads strewn between the bands (no lone pads), nor under a band clump that
stands alone inside another band (about one in twenty: a yellow pad in the red; round 17). Those are found by
`render/tex/flower_sea_bands.png`, the band that clearly holds each 0.625 m spot of the sea (`tools/look/gen-sea-bands.py`
from the bake's heads; run it again after a bake that moves the sea). Seen from low it tips up toward
the eye (never flatter than 26°); seen level it is gone (a low eye sees the heads and bunches side on, never a wall of
faces), its heads coming one by one as the eye rises from 0.6° to 4° over it and as it is 3.5 to 8 m away (round 17;
before 2 to 5 m, so flat yellow pads floated round her legs and cut through them), so the close shot stays airy. The
bed's heads are shaded a little deeper in chroma (× 1.15 value, + .2 chroma; before × 1.2, + .35); a yellow bed is warmed toward gold (`bed_gold`:
the grade turns a yellow in the heads' shade olive). The story's turn of a clump (K5 below) moves its bed only 30 %.
What can't be seen costs nothing: far clumps thin from 25 to 45 m down to 60 % (the grown heads still close the sea),
a far head (> 5 m) is one fan, far stalks (> 16 m) go, the stems lose their leaves past 10 m and go past 30 m.
Alpha to coverage on MSAA tiers (scissor otherwise), mipmapped.
Light: the toon bands and rim plus the sun through thin petals and leaves from behind. A soft nod in the world wind.
Chapter three's moving heads (ep3_flowersea.gd) copy the head material and add their vertex block at the shader's
`// K5` line; the stalks are pinned back to the stem after it.
The grey return keeps the story's fade and lean; its heads are spent flowers.
Dullness from .35 to .75 closes the side flowers. The main flower's petals fall
over a raised shoulder and hang, sagging to the ground's side, five to a head:
worn, dry at the edge, each its own length and grey, round a dark heart. Near
the eye a head is 0.46 of the living one and grows to its full width at 18 m,
where the field has to close. The original stem-top pivot remains in effect for
the story shader. The bunch and bed disappear. The segment counts are 10, 6, 5,
5, 5 so the same 105 triangles per clump serve both states. Living petals get a small
pleat in the foreground. See the [island art guide](atlas.md).
Loose petals (the broom's wake in flowers_beats.gd, the wind whirl in ep3_flowersea.gd): `FlowerSea.petals(p)` turns a
CPUParticles3D into curved 4 cm cards (2.2–5 cm by scale) that tumble about their own axis and flutter, lit like the
heads, the petal picked by the particle's band colour from `flower_petals.png`; the wake takes the band under her.

## Seasons (the story's year round Fran's glade)

Chapter one spends a year at Fran's cottage, and the story kit's season (K7, `systems/story/kit/story_time.gd`:
`T.season`, event `story:season`, saved in `state.story.kit.season`) now shows on the land there. `systems/look/seasons.gd`
(`G.sys("look").seasons`) follows it while chapter one's quest `apprentice` is active (`refresh()` on story:season,
quest:started / updated / completed / skipped, story:free and game:start): winter and autumn fade in over 3 s when a
step sets them (a jump cut, a load or a take's story jump sets them at once: `snap()`); spring, summer, `""` (the
world's own), any other chapter, free travel and no quest are the look as it was. The saved season stays data: only
the look is gated (a saved winter after chapter one shows nothing).
Nothing new is drawn: the shaders change what they already draw, branching on the globals `mv_season` (x winter, y
autumn, w the roof code's base) and `mv_season_rect` + `mv_season_map` (`render/look.gdshaderinc` `mv_season_at`).

**The zone.** Centre = the box of the places of her year (`ZONE.anchors` in data/story/ep1/places.json: porch, line,
table, bath, greens, woodpile, trunk, drill, sit spot, the four seasons' places, the ring, the lean-to), r = the
farthest of them + 16 m (~56 m), then a 45 m fade whose edge wanders ±12 m with noise, so it never reads as a line.
The season map is 1 m texels over the zone and its fade (234² RGBA8, built once in ~30 ms when a season first needs
it): r = zone weight, g = fallen leaves round every broadleaf crown (crown radius × 1.5 + 1 m, instances.json), b = the
underside of a roof (parts.json room shells: nothing under Fran's roof takes snow).

| | winter | autumn |
|---|---|---|
| ground (terrain) | fresh snow (the story props' f3f6fa), patchy and ragged toward the edge, thin on steep rock, a touch of blue in hollows, trodden grey along the paths with earth in the ruts, a few glints in the sun within 26 m; no puddles or soak | the meadow dries toward olive and straw (68–100 % by patch, × (1.4, .86, .36), 20 % greyer); under the crowns a dull bed of old leaves with fresh red, orange, gold and brown leaves over it |
| grass blades | 93 % gone under the same ragged cover, the rest under half height and dry straw with pale tips | dried like the ground; up to 75 % fewer and shorter where the leaves lie, the rest leaf-brown in places |
| broadleaf crowns (cards) | bare once the zone weight passes 0.35 × the tree's hash (the edge of the fade mixes bare and green), 7 % of the leaves cling on dry brown (beech, oak) and shed the snow | by tree: the species' hue (birch, ginkgo gold; maple red; the others copper) shifted by the tree's hash through yellow-green, gold, orange, red, russet; the inside of the crown turns last |
| conifers | needles darker, snow thick on every tier's top | stay green |
| bushes, hedges | thinned 30 %, darker, snow on top | half go russet / gold |
| ferns, flowers, reeds, crops | under the snow (85 %, 97 %), the rest dead brown with a cap | bracken copper; 60 % of the flowers over |
| trunks, rocks, logs, walls, the baked buildings (toon `season_snow`) | snow on what faces the sky (roofs, rails, stones), never under a roof; trunks lose their summer green cast (grey bark; flora `season_kind` 4) | – |
| rain | falls as slow, swaying round flakes (weather: `u_snow`), and a heavy sky (cover > .68) lets a few down; it soaks nothing | – |

The world tags each instanced part with its kind (`World._season_of`: conifer, broadleaf, bush, trunk, fern, plant,
rock) and broadleaf crowns with an autumn hue; `Look._world_flora` turns them into the flora shaders' `season_kind` /
`season_hue`. Hand-built props (`Look.toon`, the story's own snow, the kit's `seasons` rows) are left alone.

Real places: Black Forest and Bregenzerwald farmsteads in winter (snow on the roof and the woodpile, dark firs loaded
with snow, bare beeches and maples, a few brown beech leaves clinging on, trodden lanes) and the same valleys in
October (maples red, beeches copper, birches gold, firs dark among them, leaves thick under the crowns).

Cost: no new draws, one texture read per vertex / fragment in the zone, only while a season stands (uniform branch).

## Characters (render/cel.gdshader)

The port follows the web's 2.1.0 cel path under its look hook (celmat.js + veilhook.js), term by term:

- **Sun key plane** (web `celSunPlane`): one broad flat key, `threshold (cel_p.x − 0.5) · 1.6`, width
  `max(0.043, fwidth · 1.3)`, a small turning value `0.56 + 0.37 · smoothstep(0.23, 0.79, N·L)` on the lit side and
  `0.045 ×` a shade colour on the other (skin `(1.09, 0.88, 0.87)`, the rest a cool mix with the material's shade
  tint). The cast shadow and the cloud shadow go into the key. The Moon is a band key mixed in by `mv_moon_k`. The old
  `RE_Direct_Toon` (shade side ≈ half the sun) is now used only by lamps and other point lights.
- **Ambient**: `mv_ambient` on the albedo pushed to saturation 1.12 (web `RE_IndirectDiffuse_Toon`), then the web's
  FRAG_POST: the inside of double-sided garments (shader variant with `cull_disabled`), the garment hem gradient,
  wardrobe cloth (`extras.shadeAmbient`) taking its own shade hue where the key does not reach, the sky rim.
- **Face** (`extras.authoredFaceNormals`): the painted key mask in the head's frame (`face_key_mask`), not the mesh's
  normals, with the edge light and the warm lift in the shade.
- **Hair**: the depth tint toward the nape; silver hair (`extras.hairStyle` "silver-witch") keeps the sky light
  neutral (no blue cast); black hair cools at night. **Combed hair** (`combed`, everybody on medium and above, meshes by
  `actors/groom.gd`, see [atelier.md](atelier.md#combed-hair)): `Look._cel_strands()` cuts the locks from the strand
  sheet with `alpha_to_coverage_and_one`: the thin points stay whole at a distance, and since nothing is blended the order
  of the locks does not matter (blended edges showed the skin behind as pale dashes). `combed_colour()` paints each lock with its
  own light: warm where it faces the key, lilac in its shade, deepest where it lies under others and at the inside of
  the curtain. Every lock has a value of its own, its strands stay close to it, dark grooves run into the gaps between
  its points, and one band of gloss goes round the crown, broken between the locks. Three families of colour: silver,
  black, and every other hair. Sun and sky keep most of the dye's own hue on all but the silver (brick red would turn
  orange, black hair blue). In the sun the grade presses light hair together, so there silver and light dyes take the
  locks' contrast twice. `wisps` draws the single hairs as threads that face the eye (see atelier.md), without the sheet's
  grooves (they read as scratches), and tones the pale glint dye down to the locks. The darkest dyes get a floor: painted
  black still shows its locks. The vertex colour says how
  deep a lock lies and how freely it hangs; loose ends stir a few millimetres in the wind. The models' own shells (low, the swim outfits, the street crowd)
  keep the painted lock planes for silver and the soft light-following band (`extras.hairBand`, else from the hair
  mesh's top) for the others.
- **Head frame**: the web reads the unskinned position. Godot skins before `vertex()`, so `systems/look/cel_head.gd`
  writes the head bone's posed → bind transform per frame into the instance uniforms `head_x/y/z` of the face, hair
  and eye meshes. `head_c` is the box centre of the Face surface.
- **Units**: the light goes into `SPECULAR_LIGHT` with the albedo applied once in the shader (the engine multiplies
  `DIFFUSE_LIGHT` by the albedo a second time).
- **Outline** (web buildOutlines): weight face 0.45, hair 0.85 (her hair mesh × 0.65), witch hat × 0.12,
  double-sided garments −0.85 (no pull toward the camera); none on blended or alpha-tested parts, eyes, face lines,
  combed or silver hair. The sky's HDR view has a negative `PROJECTION_MATRIX[1][1]`; the width takes its absolute value.
  With the sign kept, the hull turned inward and its back faces covered the hair and the hat brim in ink.
  On a face the hull is never thinner than about a pixel; what it lacks in width it gives up in darkness (`v_ink`), or a profile at
  two metres is a row of black dots.
- **Broom**: one vertex-coloured mesh of 57 curled twigs in six bark tones plus side twigs and six twine wraps
  (web journey-props.js), cel "cloth" like the web.

### Surfaces (client only, round 17)

The owner found the characters plastic: large flat areas all lit the same way, one broad fresnel glow on every edge,
a tan face under the hat. From round 17 the client no longer follows the web here; the anime base stays (the key plane,
the painted face, the outlines) and each surface takes light as what it is.

- **Surface class** (`Look.SURF`, shader `surf`, `surf_k` = detail repeats per UV unit, sheen, gloss, detail
  strength): `Look.surf_of(name, finish)` reads the web finish first (wool → wool, or felt on a hat; linen / voile /
  stretch → cotton; leather; brass → metal; glass), then the part's name (`SURF_NAMES`: metal, gem, leather / sole /
  boot / ankle / toe / book / satchel, ribbon / sash / accent → silk, hat → felt, coat / lining / turnback / edge →
  wool), cotton otherwise; wood (her broom and wand) and unnamed parts keep the plain cel cloth. Skin, face, hair,
  eyes and lines have no class.
- **Relief** (`render/tex/char_detail.png`): read on the garment's own UVs, so it does not slide as she moves.
  `Look._uv_metres` takes the median metres per UV unit over about 300 triangles of the surface, and the tile size
  in metres comes from `SURF`: wool twill 4.5 cm (yarn 2.8 mm), felt fibre 5 cm, cotton 2.8 cm (yarn 0.9 mm), silk
  2 cm, leather pebble 5 cm. Two reads: the fine pattern (r, g, b or a by class) and the a channel at 1/13.7 scale
  (broad mottling). The relief changes the albedo (± `surf_k.w`), moves the key's terminator (wool 0.45, cotton /
  silk / leather 0.35 of the relief; felt none, it made blotches) and lifts the sheen. It fades out from 4 to 14 m;
  the far mips average to 0.5, so it adds no tone at a distance.
- **Sheen** (wool 0.7, felt 0.35, cotton 0.3, silk 0.6): `(1 − N·V)^2.2` (silk ^4) on the lit side, in the cloth's
  own hue lifted 30 % toward white, × 0.25–0.5 by the cloth's lightness. Dark wool gets a coloured fabric glow at
  grazing angles; white cotton stays matte.
- **Leather**: a broad soft highlight `(N·H)^8–30` broken by the pebble grain, plus a soft sky sheen on its upper
  faces. **Metal**: diffuse × 0.45, the sky and the ground reflected (a bright upper band, a dark lower one, tinted by
  the metal's hue), a tight glint and a broad one. **Glass / gems**: the sky reflected with fresnel, a sharp glint,
  0.22 of the albedo as emission.
- **Shade**: cloth takes its own shade hue where the key does not reach, its chroma pushed × 1.6 (a clear violet or
  blue shade, not grey); other cloth mixes 60 % toward it. On the lit side cloth turns flatter than the web
  (`0.62 + 0.31 · smoothstep(0.15, 0.75, d)` instead of `0.56 + 0.37 · smoothstep(0.23, 0.79, d)`).
- **Skin**: the body's terminator is soft (width ≥ 0.1) with a warm band where it turns (light through the skin); the
  fill in the shade is even and a little rosy (a warm fill on a warm skin went orange). **Face** (shading only, the
  paint is untouched): the painted cut lighter and warmer `(0.43, 0.30, 0.29)` (was `(0.34, 0.245, 0.267)`), the cast
  shade (under the hat brim) `(0.26, 0.2, 0.2)` (was `(0.061, 0.053, 0.060)`): her face under the hat read tan
  (sRGB 160, 111, 96 at 10:30), now soft peach (191, 143, 128).
- **Hair sheen band**: a Kajiya-Kay highlight around the strand's run. The run goes from the crown whorl over the head
  and down its length (bind space → posed by the head frame → view, a vertex varying). Each lock shifts it by its
  own noise (`v_own.y`: the hair's painterly grain, vertical-stretched value noise in the head's frame, read again at no
  cost), so the band's edge breaks lock by lock.
  Full on the crown and fringe, 0.3 down the hanging lengths. It replaces the web's fixed ring; silver hair gets it too
  (× 1.3 its extras strength, under the painted lock planes); other hair × 0.8 of its band strength. Combed hair draws
  its own strokes instead.
- **Crisp rim**: a line about 2 px wide (at 900 lines) on every silhouette, of the sky (normals facing up) and of the
  key from the side or behind, in a mix of the surface's colour and hue (dimmed to 0.45 on near-black cloth, where a bright line read as neon).
  Its width comes from
  `(N·V) / fwidth(N·V)`, so it stays the same on a finger and on the hat brim. It replaces the broad sky fresnel.
  Lamps use the same edge, in the surface's hue (the white lamp rim also read as plastic).
  By night a lamp gives cloth and skin at most `LAMP_NIGHT` (1.5, against 5 by the sun; `render/cel.gdshader`): people at a
  table under a lamp keep the colour of their clothes and a face to read, by day nothing changes.
- **Cost**: classed cloth only, 2 texture reads more per fragment (the fine relief and the broad mottling); skin, hair
  and face add none. Hair: no new noise (the band's shift reuses the grain; the web ring drew one more value noise
  per light), the band's maths per light.

### Round 19: character render

The owner wanted the figures to read like a clean, bright anime game in motion: crisp two-tone cloth with clear shadow
shapes, coloured ink, a bright edge toward the light. This part is about skin and clothes (cel kinds 0 and 1: bodies,
garments, accessories, the props drawn with the cel shader, and every NPC's). Faces and hair: [atelier](atelier.md).

- **Shade ramp**: the key on skin and clothes is crisp (the weave moves the terminator a third as much as in round 17;
  width ≥ 0.05 on wool and felt, ≥ 0.06 on skin). The lit side is nearly flat with a faint turn
  (`0.80 → 0.96` over `d` 0.1–0.8). The shade side keeps `SHADE_K` 0.4 of the key in its own hue (dark
  cloth up to `SHADE_DARK` 0.58 below linear luminance 0.4, where the tone curve's toe would sink it; skin
  `SHADE_SKIN` 0.34), so a fold in the sun keeps about three quarters of its lit value instead of dropping to the sky
  fill: cloth turns cool lavender-blue
  (`CLOTH_RAMP` mixed 35 % with the cloth's own shade hue), skin warm peach-pink (`SKIN_RAMP`). Under a cast shadow
  that share drops to `CAST_K` 0.6 of it: a figure in a building's shade stays readable, and her own hat or arm
  shades her like a painted shadow, not a hole.
- **Crease shade**. `systems/look/char_ao.gd` voxelises the fitted rest mesh in a 1 cm grid on a
  local RenderingDevice. Each opaque cloth and skin vertex sends 40 cosine-weighted rays through
  the grid to a distance of 20 cm. A close hit darkens the sample more than a distant one.
  `render/cel.gdshader` uses a softened threshold at 0.62 to mask the key under the collar,
  belt and chin. The deepest folds also lose up to 26% of their fill.
  The fitted models now share the same [portable lighting data](#portable-character-lighting)
  across renderers. Existing mesh LODs, expressions and skin weights remain intact.
- **Height gradient**: the figure is lit from above, `0.84` at the feet to `1.03` at the head (bind-space height from
  the head centre), on both the key and the fill; it replaces the web's garment hem gradient on clothes.
- **White cloth**: the lit value of light cloth is held down by up to 13 % (lightness 0.5–0.85), so a white blouse
  keeps its turn and shade under the tone curve instead of blowing out flat.
- **Rim**: on skin and clothes the crisp rim of round 17 takes the key on the edges facing the light on screen (the
  normal's and the light's screen directions), 0.95 of the key, half toward a light tint of the surface; the sky's
  share drops to 0.7.
- **Metal and leather**: metal adds a painted highlight, a hard-edged shape round the key's reflection
  (`N·H` 0.84–0.88, × 1.4); leather's gloss is less broken by the pebble grain (`0.75 + 1.2 · relief`).
- **Ink** (`render/outline.gdshader` `ink_k`): skin and clothes take a coloured ink, a darker and more saturated
  version of their own colour (HSL `s·1.35 + 0.15`, `l·0.3 + 0.03` ≤ 0.24; the web's `s·1.15 + 0.08`, ≤ 0.2 read as
  grey-black on every part): cream cloth draws a deep warm brown, navy a deep navy, red a dark crimson. 1.18 × wider
  (`Look.BODY_INK`; the hat keeps its hairline). A garment may say where it wants none: the vertex colour's alpha is its share of
  the line (`actors/neckwear.gd` `_inked`: the pleats of a frill seen from the side, a ribbon in the split of a collar), where it
  broke into black specks. The face keeps its fine line. Silver locks use the surface contour below.
- **Strong colours in the shade**: the ramp's hue shift fades on saturated cloth (a yellow ribbon went brown under the
  lavender), and the shade side's share of the key takes the albedo pushed to saturation 1.25.
- **Measured** (sweep rows `tools/look/char_setups.json`, 1280×720, round 18 → 19, her pose held the same in both):
  shade / lit value (sRGB luminance, same albedo, lit and shade told apart by a debug render of the key) on her
  clothes 0.59 → 0.83 in the daylight close-up, 0.39 → 0.60 full length (the dark plum skirt 0.26 → 0.49: its shade
  is mostly the crease under the waist and her arms' cast shadow), Fran's clothes 0.27 → 0.69; skin 0.64 → 0.74 full
  length. The ink on her outline darkens the edge by 0.160 → 0.174 on average (median 0.089 → 0.108): about as dark
  as before, now in the part's own hue and a little wider. Face and hair, ΔE2000 of a crop round them: 0.08 (face
  0.27, hair 0.00, per pixel median 0); the NPCs' face crops 0.01–0.21. Cost in the close view
  (`tools/perf/probe.gd` view `close`, part `her` hides her): the same draws and primitives as before (her figure at
  high, shadows included, is 86 draws in the apprentice's dress, 91 in the nightdress, 118 in the travel outfit), one byte per vertex of crease texture, the bake once per model at load;
  on the low tier no bake, only the shader's few dozen more instructions on skin and clothes.

## Water

See [water.md](water.md): every open water, its mirror, the sky it reflects, and what they cost.

## Quality tiers (data/quality.json)

| | low | med | high | ultra |
|---|---|---|---|---|
| render scale (FSR2 below 1) | 0.75 | 0.85 | 1.0 | 1.0 |
| MSAA / FXAA | – / FXAA | 2× | 4× | 4× |
| shadows | 2048, 2 splits, 120 m | 2048, 4 splits, 180 m | 4096, 260 m, the splits not mixed where they meet | 4096, 360 m |
| flora shadow reach (rocks / trees, in view only) | 30 / 100 m | 42 / 150 m | 52 / 170 m | 52 / 170 m |
| cloud steps | 4 | 6 | 8 | 12 |
| SSAO / SSIL / SDFGI / volumetric fog | – | – | SSAO | all |
| outline fade | 10 m | 22 m | 38 m | 38 m |
| grass reach | 45 m | 100 m | 125 m | 125 m (1.3× density) |
| water mirror (size per axis, refresh, sun shadows) | off (analytic sky) | 0.5, every 2nd frame, no shadows | 0.6, every 2nd frame, shadows | 0.75, every frame, shadows |

There is no TAA (the web decided against it; outlines shimmer less without it). Desktop only.

**Frame cost** (`tools/perf/`, 1920×1080, Apple M5 under Metal, off-screen). Godot's GPU timers read 0 on Metal, so the
probe (`tools/perf/probe.gd`, run by `tools/perf/run.sh`, summed up by `tools/perf/report.py`) stands the heroine at fixed
views (meadow noon, deep wood, City of Magic street, the river with the mirror, the flower sea, the city at night, the look
test's wide view) and times **bursts**: back-to-back draws of the same frame, whose interval is the frame's GPU time. The same
frame takes up to 1.8 times as long on a warm Mac as on a cool one, and other programs take their share, so two runs, or two
measures a few minutes apart, say nothing about each other. `--perf-pairs=10` draws a view with a part and without it within a
second, ten times in turn; the median of the differences is what the part costs. The "own ms" of the older notes below were the
process's own GPU time as ioreg counted it. It later read 1-4 ms for frames of 60, so the probe no longer asks for it: take
those numbers for shares at most. CPU (systems' process pass + one physics step) is 2-7 ms on every tier.

- Look test wide view, own ms, before round 7 → after round 9: high 22.3 → 22.2, ultra 34.6 → 35.1 (low ~8 → ~10,
  med ~15 → ~16 from the 1 s ioreg samples). The old whole-frame numbers (low 10.0, med 16.7, high 28.3, ultra
  85.3 ms) were taken on-screen with that background load.
- Rounds 7-9 (paired burst runs, 3 each): tier means low +11 %, med +6 %, high −1 %, ultra −4 %. The foliage views got
  cheaper on med and up (flora mips, PCSS off, high's volumetric fog off); the city grew on every tier (+27..+34 %),
  the river on high +19 %, the meadow on low +18 %.
- What the parts cost on high (main, own ms and share of the frame): the water mirror 5.7-7.9 ms (19-23 %) where it
  is on, in the city too, where no water shows (281 draws, 4.8 M primitives; the column scan
  does not test what stands between the camera and the water); the grass rings 1.6-3.0 ms (7-12 %, burst 5-16 %); SSAO 0.7-4.4 ms; the flower rings 0.7-1.9 ms (2-7 %,
  burst 3-12 %); surface detail, lamp pools and the mark map stay within the noise (< 0.6 ms).
- Trimmed in round 10: grass rings and flower wedges wholly inside a bare box (the City of Magic, a room floor) are
  hidden (`_grass_hide_bare`) for as long as they stand there; the shader cleared every blade there but the vertices ran. City street: high burst
  58.4 → 52.1 ms (−11 %), low 25.1 → 19.9 ms (−21 %); the shots match outside the wind and the clouds.
- Rice to the web's reach (round 12; the parity kit's ripe-paddies view on high, own ms, the round's shader at 16 m
  and the new one alternating per sample of 32-64 draws, 6-8 pairs; the GPU was shared with three other probes and
  WindowServer at 100 %, single samples ran 2.7-17 ms): the web's levels to 60 m with the web's blade counts read
  +1.07 ms median pair difference (+19 %, minimum 3.65 → 4.21); with fewer mid and far blades (mid ripe 2 stems and
  1 leaf, far one stalk) the minimum is 2.74 → 2.76 ms (+1 %), median difference +0.4 within the noise (IQR
  −0.8..+1.3). The meadow view (no rice) as the control read −0.72 ms (noise). Low (38 m, before the cut): paddies
  +0.70 ms, the meadow control +0.70 too. Paired runs on a quiet GPU should confirm.
- Round 17 (clear air, grade, weathering, glass; main vs the round's build alternating, 2-4 runs each, meadow and
  City of Magic street, no other probe on the GPU): high own ms meadow 21.9 → 23.0 (+5 %), city 23.1 → 24.0 (+4 %),
  burst +2.5 %; with `weathering` off for the run the city reads 23.4, so the wall weathering and window glass cost
  ~0.6 ms where walls fill the view and nothing in the meadow; the grade's look power and the thinning air are a few
  ALU per pixel. Low (no weathering): meadow 11.6 → 12.1, city 14.1 → 14.4 (+1..4 %, within the run-to-run spread
  of ~3 %). Draws, primitives and VRAM unchanged (the rich surface library has the web library's size and format).
- Boxes as high as the ground for the wedges, and bare ones that stay hidden (high, five interleaved pairs in one process,
  frame ms before → after): city 30.1 → 26.7, bay 39.7 → 37.3, water 39.5 → 37.2, frost 57.5 → 56.3, the flower sea the
  same.
- What the overhaul's three rounds for speed won: the ground in two bodies ("The ground, near and far" above), the houses'
  far parts, shadow twins and painted normals (`districts.md`), the trees' cards, shades and outer light (`grove.md`, "What a
  crown costs"), the grass wedges. Everything old against everything new in turn (24 December, high, eight pairs a view in
  one process, frame ms, medians; won = the median of the pairs' differences):

  | view of `probe.gd` | before | now | won |
  |---|---|---|---|
  | frost: a slope of firs | 54.2 | 37.2 | 17.2 (32 %) |
  | bay: the pillars from the air | 31.4 | 24.2 | 6.9 (22 %) |
  | wood | 43.9 | 39.0 | 4.9 (11 %) |
  | flowers | 46.7 | 44.8 | 2.0 (4 %) |
  | cliffs | 25.3 | 23.6 | 1.6 (6 %) |
  | water | 26.5 | 25.6 | 0.8 (3 %) |
  | meadow | 28.1 | 27.2 | 0.6 (2 %, within the noise) |
  | city, by day | 24.2 | 19.8 | 4.4 (18 %) |
  | citynight | 22.1 | 18.5 | 3.4 (15 %) |
  | the town square at home | 21.7 | 19.5 | 2.3 (10 %) |
  | the market | 25.4 | 20.4 | 5.0 (20 %) |
  | over the city's roofs | 30.0 | 24.7 | 5.0 (17 %) |

  What is left to win is written down where it was measured: the wood pays for its triangles (the common crowns 16 ms), a
  slope of firs for the engine's light loops over leaf pixels inside the shadow maps (8-14 ms), every view for SSAO (2-4 ms,
  7-9 %; its quality makes no difference, half size is on).
- After that (25 December, high, five pairs a view in one process, ms won):

  | view | ground past the shadow maps lights itself | rays through a ninth of the clouds' picture | four shadow maps meet unmixed | trees outside the picture end early |
  |---|---|---|---|---|
  | frost | 2.6 (8 %) | 0.9 (3 %) | 1.9 (6 %) | 1.2 (3 %) |
  | bay | 0.8 (3 %) | 0.8 (3 %) | 0.5 (2 %) | 0.8 (3 %) |
  | cliffs | 1.2 (5 %) | | 0.8 (2 %) | noise |
  | over the city's roofs | 0.4 (2 %) | 0.9 (3 %) | 0.4 (1 %) | |
  | wood | none in view | 0.5 (1 %) | 0.5 (1 %) | 2.2 (5 %) |
  | flowers | none in view | 0.8 (2 %) | 1.4 (3 %) | 2.2 (4 %) |
  | the market | none in view | noise | 0.8 (4 %) | |
- Open: the mirror where buildings or hills hide all the water (an occlusion test in `water_columns`); ultra (SDFGI + SSIL +
  volumetric fog) stays meant for desktop GPUs. Cheap wins for a later round:
  fewer near-ring blades on med and high, ultra's SDFGI cascades.

## Verify

- `tools/test.sh --only=look`: systems registered, tiers, material conversion, world hook rows, the day clock,
  water levels, round pools, where grass stays off (home and cottage floors, the reed tarn, the hometown square
  and street, the city, the crown ring, the flower sea, a rice plot, tilled soil and a vegetable bed, an open meadow
  point, the rings' pick at home and in the meadow, a pond added and removed), the terrain's settlement and farm
  rows (`Look.terrain_ground`), the crown looks and surfaces of the baked flora, the crop fields' paint, the flower
  rings (wedges, flower mode, the sprays' sizes).
- Shots of the ground paint and the rice want the near terrain at full detail: give `tools/shot.sh` 400 frames (at
  200 the tile under a far start can still be a coarse level, and its hollows hide the short rice leaves).
- Frame cost per tier: `tools/perf/run.sh .tmp/perf/runs/<name>.jsonl high --perf-views=meadow,wood,city,water,flowers`
  (one tier per run). What a part costs: the same with `--perf-pairs=10 --perf-parts=ssao,shadows,n:Grove_,…` (the parts, and
  how to set one shader against another, are listed in the head of `probe.gd`), then
  `tools/perf/report.py .tmp/perf/runs/*.jsonl --pairs`. Check first that no other Godot or headless Chrome runs
  (`pgrep -fl "godot|Godot|chrome-headless"`).
- One off-screen run for every view plus the per-tier timing:
  `tools/godot.sh --path . --resolution 1x1 --position -30000,-30000 -- --offscreen --size=1920x1080 --look-test --look-shots=name:hour:view,… [--look-perf]`
  (views hero / wide / water / props). The test patch sits at the web capture spot (−455, 150). The world-space
  cloud field changes with place, so this lines the clouds up with the web captures from
  `node tools/play.mjs --params "pos=-455,150"` in the web repo.
- The parity sweep (`tools/audit/sweep/`): 26 setups in `setups.json` shot on both sides with the same camera, hour and
  weather. `probe.sh <prefix>` shoots the client and `web/shoot.sh <prefix>` the web edition into `.tmp/sweep/img/`, one
  Godot process or one `play.mjs` page per setup. `measure.py <web prefix> <client prefix>` prints the mean sRGB of each
  patch in `patches.json` and its distance d to the web; `sheet.sh` lays the frames side by side;
  `--probe-variants=pre:spec;…` adds A/B toggles inside a row (`noveil`, `nogate`, `noshadow` …, list in `probe.gd`
  `_variant`). Before round 12 one process ran every row, and a row inherited the sky clock, weather, story state and
  caches of the rows before it (home_square low_left d 163 in a round 10 full run, not alone). `--shared` still runs
  every row in one process, faster, but water ripples, wind, fidgets and fire follow that process's clock, so its rows
  are not independent. Each row holds the sky at its hour (`sky._hold_h`, the `--hour` hold; on the save's clock alone a
  story beat's hour won), clears elements and fx, and times a cast in game time like the web's `G.time.t`, so a hitstop
  doesn't shift the frame. NPC rows also write `<prefix><setup>.json`: a face box that follows the face (the
  `J_Adj_*_FaceEye` joints' midpoint 4.5 cm down, on both sides) and the eyes' height over the stand point. `measure.py`
  uses the box in place of the fixed rect, which landed on hats and hair whenever the framing moved (`--fixed` keeps the
  rects, for older sweeps). A setup shot alone and in a full run lands within d 0.6 per patch (round 12: cottage_out,
  home_square, city_night, witch_close). Web runs repeat within d 6, except the fire rows (flames step by wall-clock
  frames: d ~40 at 0.3 s, ~15 at 0.9 s between runs, though `capture_body.js` seeds `Math.random` from the cast), which
  round 12 measured against the mean of four web runs, and Fran's face, whose head pose varies between web runs. Water
  rows repeat on each side, but the two sides' ripple phases are unrelated.

## Not ported yet (round 1)

- Character detail: smoothed (welded) hull normals for the outline, the face's night bounce
  palette, the lantern split of the sky light (web celLastLum). Blended parts (eye highlights, face lines) draw as
  alpha-scissor cut-outs.
- Contact shadows, city mist, the Veil palettes (unused in 2.1.0). (Cloud light shafts: round 11, `docs/systems/weather.md`.)
  Volumetric fog is off on high since round 7: with no ambient injected it absorbed the distant land and the sky
  (sky_affect) into a dark grey veil, about 50/255 darker on the horizon than the web.
- Instanced flora: the bake's glow is not applied yet. The procedural trees' trunks (broad, pine, oak, beech,
  hawthorn, apple, ancient, dead) are wound against their normals in the bake, so their camera side takes the far
  wall's normal (as the web's front-side culling shows it; round 11 lit it with its own normal instead and the
  cottage trunk went orange where the web's is dark brown, so it stays). A meadow trunk in its crown's shade no
  longer turns navy (round 10: the web's near
  fog fade); a far one (~50 m) stays darker than the web's (cottage_out 22,19,21 vs 43,27,23). World texture
  `repeat` and `offset` are ignored. A tree group's crown shadow is see-through, dappled with lit gaps, where the
  web's lies nearly solid (round 13, the cottage from 70 m up at 10 h: same sun, same reach and direction), so the
  meadow in front of the cottage stays lit (cottage_out low_right 127,164,83 vs web 85,129,54); the cards' shadow
  coverage (alpha, card size or count in the shadow pass) is the suspect, not the sun.
- The web's aerial perspective as a tint of the lit colour (its value toward the fog's, blue depth by day): `FOG`
  blends toward one colour, so the clear-day air stands in with more fog (`mv_air`).
- Water: the rivers' flow layer and streaks, the broom's pressure waves and their foam, the web's sky hemisphere
  texture (the mirror's own sky stands in; off the mirror, the analytic sky, without the web's exact AgX).

## Close portraits and landscape

The [character and landscape review](atelier.md) records the extra hair and costume surfaces, close-shot focus,
secondary lighting, foliage culling, six-view measurements and repeatable camera rows. `Actor.create` fits the
shared head and its normalized blend targets before material conversion. The original vertex indices, UVs and rig
are preserved. `cel_head.gd` updates the head frame from the skeleton's final pose, including animation modifiers.
The expression reel and the four views in `tools/look/atelier_face.json` check both the surface and the paint.

## Portable character lighting

`systems/look/actor_light.gd` unpacks one 512-wide R8 texture per figure, on every tier (a few
kilobytes, one lookup per vertex). Each opaque skin or cloth surface addresses that texture with
`VERTEX_ID + ao_first`. The offset is zero for a runtime bake. The same small record supplies the
head centre and fabric scale. A lighter cut (currently the apprentice sleeves on Low) gets its own
measured layout without any occlusion samples (length 0 under `low` in the index: the story's
nine main figures, whose clothes are simpler on Low; townsfolk and guests wear their creases there too). A model switch does not require a new local
RenderingDevice. Instances of a figure reuse its texture.

The checked-in `data/actor_light.bin` has a 32-byte SHA-256 checksum, a four-byte little-endian
header size, a UTF-8 JSON directory and one byte per shaded vertex, without inter-surface padding.
It covers all four outfits, the travelling cast and nine adversary bodies. Keep the fitted geometry
in `Actor.fit_rest_mesh` shared between the export and the game. After changing a source model,
its fitted geometry, material classification or AO algorithm, regenerate on a desktop with compute
support. Run these from `client/` with the project assets imported.

```sh
tools/godot.sh --path . --resolution 1x1 --position -30000,-30000 --disable-render-loop \
  -s res://tools/look/bake_actor_light.gd -- --nosave --offscreen --size=640x360 --write-light
tools/godot.sh --headless --path . -s res://tools/look/bake_actor_light.gd -- --nosave --check-light
```

The headless check verifies ordered vertex, normal, UV and index bytes, including changes that
leave the bounds and vertex count unchanged. It also checks material eligibility, the fabric scale
and the head centre. At runtime, a checksum plus the ordered layout, names, bounds, surface counts
and vertex spans guard lookup without GPU readback. A missing or incompatible row takes the previous
path for that actor. That path computes the creases on a supported GPU and otherwise uses the
material's unoccluded default. `tests/test_actor_light.gd` exercises offsets on the real overrides,
the Low path, changed meshes and bad spans.

## Draw-time animation in GLES3

On WebGL 2 and Android, Godot's compatibility path runs transform feedback
separately for every moving mesh and its blend shapes. A conversation in a
crowded room can spend more CPU time preparing sleeves and lips than drawing
the whole room. A player, resident or traveller opts in to
`Actor.use_pose_palette()` after fitting and before entering the tree.

* Bind exactly one SkinReference per distinct skin, including the longer
  hem skin. Read the renderer's mapped bind matrices once in frame_pre_draw
  when dirty. Reading the ordinary animation pose after evaluation would
  lose spring and IK corrections. The first three rows of a private 256 × 4
  RGBAF texture store these transforms. The fourth row stores independent
  weights for the mouth, eyes, cloth and raised seams.
* The cel and inverted-hull passes use the original four bone indices and
  weights. Panels without morph targets share the original ArrayMesh.
  Corrective panels have a cached neutral mesh with a range per vertex in
  CUSTOM0.xy, indexing sparse pairs of half-float position and normal deltas.
  Sum these before skinning. Retain surface order for the crease atlas, the
  shader depth pass, head paint, dyes, distance limits and reflection layers.
  A conservative local box covers the moving limbs and seated poses.
* Use native skinning on all Forward+ actors, headless runs, ad hoc combat
  overlays, newly recut bench fabric, or incompatible or missing panel data.
  The ordinary editor and exported build use the same roles. A new actor
  with a custom material pass must explicitly opt in after that pass
  handles the same pose.

The 19 supplied models have 28 fitted panel layouts using 22 shared sheets.
`data/skin_shapes.bin` contains a SHA-256 protected bank of individually
compressed sheets. Runtime keys check the ordered targets, mesh and
material layout, vertex counts and bounds. Rebuild after shape changes,
including edits that leave topology intact. The second command below
derives the sparse data again and compares all entries at both quality
levels. `tests/test_draw_skin.gd` also reconstructs the individual targets,
checks the position and normal error, preserves UVs, skin and vertex order,
and exercises independent face and seat weights.

```sh
tools/godot.sh --headless --path . -s res://tools/look/bake_draw_skin.gd -- --nosave --write
tools/godot.sh --headless --path . -s res://tools/look/bake_draw_skin.gd -- --nosave --check
```

## Close portraits

All four travel outfits now use the same fitting field at the neck, jaw, eyelids and fringe.
The face and lashes retain their six source surfaces and thirteen facial targets. A wardrobe
change keeps the same eyes in rest pose. The hairstyle can still change around a hat. Combed
hair draws no hull: an extruded pass overlaps the neighbouring lock as the hair bends, and
its lines are on the strand sheet.

Both eyes reflect a single environment. Reverse one iris chart for the moving catchlight and
keep the small reflected facets inside the iris. The nose plane and lower lip are measured
from the fitted face centre. Under a brim the sky bounce turns cooler at night. Inspect with
`tools/look/atelier_face.json`, including a reverse profile with the wind lifting the locks.
`tests/test_portrait.gd` covers the winding of the forelocks, the wardrobe change and every
target's indices, seams, skin and normals.

## Meadow vertex work

Each blade and every stem in a spray has a common root, hash and density decision. The vertex
shader checks the distance band before sampling the field. For a centred perspective the side
planes can then reject a sphere around that root. The radius is 3 m for a flower and 5 m for
grass, with 8 m on farm tiles where rice gathers into offset rows. The surface and crop equations
still run before the last rejection. Nothing after that point can restore a fully cleared blade.
The flower growth threshold comes from the lower end of the coverage ramp. A rejected primitive
shares one output point. Its width, tips and centre ribs all vanish together.

For a pixel check, hold an imported field, season, camera, clock and transforms constant. Draw
four times with zero time advance, read the fourth image, then repeat with the previous shader
in the same scene. At 1280 × 720 high on Metal, meadow, wood, flowers, close, water and city had
identical RGBA8 colour channels in this check. On the Mac OpenGL compatibility renderer, low
at 960 × 540, meadow, wood, close and water also matched. These checks cover one frozen moment
per view. Verify visibility in motion and on mobile hardware separately.
