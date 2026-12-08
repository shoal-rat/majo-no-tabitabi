# Water: the mirror, the reflected sky, the rivers' current

The water's look (waves, colour, foam, glints, caustics, refraction) and the quality tiers are in
[look.md §Water](look.md#water). This page covers what round 11 changed: when the planar mirror runs, what it draws,
where the water's sky comes from, and the rivers' flow layer. Web sources: `src/world/water.js`,
`src/world/water/{reflect,glsl,maps}.js`, `src/render/skydome.js` (waterEnvironment).

## Files

| file | what |
|---|---|
| `systems/water/water.gd` | surfaces, levels, wake / spray hooks, the flow map (`flow_image`, `flow_at`), owns the mirror and the sky probe |
| `systems/water/mirror.gd` | the planar mirror: the scan (`water_columns`, `hidden`), the crop, the reflected camera |
| `systems/water/sky_probe.gd` | the sky along the reflected rays (web waterEnvironment) |
| `render/water.gdshader` | the surface; the reflection block reads the probe, the view's own sky and the mirror |
| `tests/test_water.gd` | tiers, layers, pose and clip maths, the scan's occlusion, the probe, the flow map |

## When the mirror runs

Only while the camera is above the plane and sees water that nothing hides. A scan of 16 × 8 rays below the horizon
line (again every 7 frames, after 6 m or a 3° turn) finds where rays meet the plane over ground below sea level, each
column from the horizon down to its first visible water. A water point counts only if nothing stands between it and
the eye:

- within 120 m of the camera, one physics ray against the world's solid colliders (layer 1: buildings, walls, rocks,
  trunks, the near ground's height tiles); the world streams them ~160-190 m round her, so this runs only with the
  camera within 40 m of her;
- further out (or everywhere, with the camera far from her), the height field, sampled every 40 m (2-12 samples).

No column with visible water: the mirror is not drawn (a City of Magic street: the moat lies behind the houses). The
crop is the visible columns plus one column each side, from the bottom of the screen to one row above the highest
visible water ray, plus 0.08 NDC for the ripples' bend. The scan costs 0.1-0.2 ms of main thread per run.

The web has no occlusion test (`waterOnScreen` weighs 9 × 7 rays by distance) and draws its mirror whenever any ray
lands on water; the client is stricter because its mirror pass costs more (a second scene pass with its own shadow
cascades).

## What the mirror draws, and the sky

The mirror draws no sky (web `reflect.js`: `scene.background = null`): its environment's background is a transparent
colour and the SubViewport clears to alpha 0, so the mirror's alpha says where land, trees and people stand. The
water divides the colour by the alpha (blended parts are premultiplied into the clear) and uses the alpha as the
cover; the clip fog's magenta marker (geometry under the plane) still takes cover away.

The mirror is lit by its own copy of the sun (render layer 16, which the 3D view never draws). With shadows (high,
ultra) it gets two cascades out to 120 m: the banks and trees the water shows nearby. Round 10 drew the sun's own
four cascades a second time for it (353-400 shadow draws on high, as many as the view's own shadow pass); the web
reuses its view's shadow map. `mirror.sun_shadows = true` brings the old way back. Without shadows (med) the light
casts none.

The sky in the water comes along each pixel's own reflected ray `R` (bent by the waves), as on the web, where it gives
the open water its contrast (the zenith's deep blue in the wave faces that tilt toward the camera, clouds and the
horizon's white in the others). Before round 11 the client sampled the sky the mirror had drawn at the flat plane's
reflection point, so every pixel showed the sky just above the horizon (fly_wake low_left 121,142,164 vs the web's
70,115,152). Three sources, each laid over the one before:

1. the analytic dome (`zen_col` / `hor_col` + fog at the horizon), as before;
2. the **sky probe** (`systems/water/sky_probe.gd`, web `skydome.js` waterEnvironment, a 256 × 64 hemisphere with the
   clouds): a 192 × 96 SubViewport that draws only the sky (camera cull mask 0, the sky environment without fog,
   glow, SSAO) from the main camera's position, looking along its heading tilted up 40° through a 100° lens (aspect 2:
   134° across). That covers every reflected ray the view can show. Refreshed every 0.3 s, after 6 m or an 8° turn
   (web: 0.3 s of sky time, 6 m). The shader projects `R` through `sky_vp`; the dome stays outside its frame;
3. the view's own sky where `R` is on screen (web `wSkyLow`): `R` projected into the screen, the clamped sample's
   direction within ~14° of `R` (weight `smoothstep(0.82, 0.97, dot)`) and above the horizon, and the depth buffer there
   the sky or land past 200 m (320 m full).

## The rivers' current (web `maps.js` flowTexture, `glsl.js` wFlow)

`water.flow_image()` builds the web's flow map once after the world's setup: 640² RGBA8 texels of 8 m over
[-2560, 2560]² (web `DATA_HALF`), RG = 0.5 + v / 6 (m/s) along the nearest river line of `data/gen/world.json`
RIVERS, B = river weight (1 within 12 m of the line, 0 at 34 m, faded inside the lake: 0 within 120 m of its centre,
full at 160 m), A = speed / 3, speed = clamp(4 / (depth + 1.2), 0.7, 2.8) m/s × weight (depth under the line). Only
texels within 36 m of a segment's box are visited. `flow_at(x, z)` reads it back bilinearly (web `flowAt`).

In the shader: a fourth wave layer at 6.5 m carried along the current (two phases 0.5 apart, period 2.5 s,
cross-faded) takes over 85 % of the 14 m layer on the rivers; the waves there are × (1 − 0.4 × weight); current
streaks `smoothstep(0.5, 0.85, crest) × weight × smoothstep(0.9, 2.2, speed)` join the foam at 0.75. The shallow inlet
into the flooded trial basin (web: x 1505 + 2-105 m, along z = −80 + 0.39 x' + 2.2 sin(0.1 x')) gets a fixed
current: 0.42, 0.18 m/s, weight 0.57, speed 0.48 m/s.

## The broom's trail foam (web `glsl.js` trail)

The trail's freshness still comes from the 32 wake points (`water.wake`, 2.4 s); it is drawn as the web draws its
trail: fresh churn, lace (a web of value-noise lines) and flecks, settling into a mean cover past 18-70 m, gone by
260 m, at 0.55 of the points' strength (the web's trail map holds lace and flecks behind the brush and churn only
right under it; the client's points all start near full). The foam adds 0.62 × its colour over the reflection, so it
reads against a bright mirror. Once every point has faded the shader gets a wake count of 0 and skips its 32-point
loop (before, the loop ran on every water pixel for the rest of the session after the first broom pass).

## Cost

See [look.md §Frame cost](look.md#quality-tiers-dataqualityjson) for the probe. One run per tier, 1920 × 1080
off-screen, the variants interleaved in rotating order (14 rounds of 24 frames per view; the water view's refresh
variants: 8 rounds). A = round 10 water (the sky drawn in the mirror, no occlusion
test, the sun's four cascades, the old shader), B = this round at the round 10 tier settings, B2 = B with the mirror
every 2nd frame (high now), B25 = B2 at 0.5 size. The GPU was shared with WindowServer (~93 %) and other probes, so
own GPU ms is trusted only in the rounds where the probe had the GPU (A near its round 10 value); wall time is the
paired ratio over all rounds.

| high | A | B | B2 (high now) |
|---|---|---|---|
| city street | mirror 230 × 339, 1586 draws, 15.3 M prims | mirror off, 1291 draws, 9.7 M prims, wall −21 % | (off) |
| river / water view | mirror 691 × 390 (484 draws), 2323 draws, 4.80 M prims, own 33.3-34.5 ms | 2117 draws, 4.46 M prims, own 30.9-34.3 ms (≈ −3 %), wall ±2 % | wall −14 %, own −21 % (noisy); B25: wall −17 % |
| meadow (no water) | mirror off, own 22.9 ms | own 22.4 ms (=), wall +1 % | (off) |

Low (no mirror; A and B differ by the shader's flow layer, the trail lace and the probe): wall water +1.0 %, city
+0.9 %, meadow +0.4 %, within the noise. The 0.5 size (B25) did not beat B2 clearly and softens the reflection, so
high keeps 0.6 and refreshes every 2nd frame; ultra stays every frame. The scan: 90-250 µs of main thread per run.

Look (tools/audit/sweep, mean sRGB distance to the web per patch, round 10 → round 11): fly_wake low_left 58.9 → 38.2,
left_mid 37.4 → 26.1, center 32.6 → 18.7, right_mid 9.5 → 7.0, low_right 17.7 → 22.1; river low_left 69.3 → 48.7,
center 20.6 → 9.2, low_right 116.5 (the bank's grass, not the water); trial_lake low_left 10.8 → 17.1; sea_shore
center 31.6 → 70.1, low_right 20.3 → 75.4: the water now shows the sky along its reflected rays, and the client's sky
is much bluer than the web's hazy one there (the sky patch itself: d 55).

## Not ported yet

- The broom's pressure waves (web `pressure-field.js`: a 112-136² CPU wave field round the broom, its bow waves,
  facets and breaking froth) and the spray (`wake-spray.js`). Near her on the broom the web's water is rougher and
  darker (fly_wake low_left: web 70,115,152, client now 98,138,164).
- Ripple and wake rings (web `wRing`: 12 ripples, 24 wakes).
- Haze on the reflection: in the mirror pass `mv_air` (render/look.gdshaderinc) returns only the clip marker, so
  reflected banks and trees miss the air of their reflected path (the web's mirror draws its fog), which keeps them
  darker than the web's (river low_left 46,122,113 vs 84,136,140).
- The web's small-object skip in the mirror (far props under 1-1.5 % of the view, people beyond 18-42 m, grass, ferns
  and flowers): the client leaves out the grass rings and the wild flower wedges (layer 18, `systems/look`) and fx
  (layer 20); far props and people are still drawn.
