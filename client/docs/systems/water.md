# Water: the mirror, the reflected sky, the rivers' current

The water's look (waves, colour, foam, glints, caustics, refraction) and the quality tiers are in
[look.md §Water](look.md#water). This page covers what round 11 changed: when the planar mirror runs, what it draws,
where the water's sky comes from, and the rivers' flow layer. Web sources: `src/world/water.js`,
`src/world/water/{reflect,glsl,maps}.js`, `src/render/skydome.js` (waterEnvironment).

## Exposure of the reflected views

The sky probe and rider camera inherit the exposure of the main sky. Water restores scene light with
`w_view_light` before combining the reflected sky, refracted bed and rider with the wave shading.
The rider tile stores premultiplied colours. Compatibility removes alpha before decoding the colour
and reapplies it to keep a soft silhouette. These conversions leave Forward+ samples unchanged.
WebGL uses the sky probe and rider tile without a full landscape mirror.

## Files

| file | what |
|---|---|
| `systems/water/water.gd` | surfaces, levels, wake / spray hooks, the flow map (`flow_image`, `flow_at`), owns the mirror and the sky probe |
| `systems/water/mirror.gd` | the planar mirror: the scan (`water_columns`, `hidden`), the crop, the reflected camera |
| `systems/water/sky_probe.gd` | the sky along the reflected rays (web waterEnvironment) |
| `systems/water/pressure.gd` | the broom's pressure waves: a wave field round the brush, stepped on the GPU |
| `render/water_pressure.gdshader` | one 40 Hz step of that field (the brush's press + the wave equation) |
| `systems/water/air_trail.gd` | the air her brush displaces: world-fixed sections with a vortex pair (web `broom-air-trail.js`) |
| `systems/water/drops.gd` | the drops torn off the shoulders: flight, landing rings, one instanced draw |
| `systems/water/plume.gd` | the skimming spray plume (web `wake-spray.js`), drawn by `render/water_plume.gdshader` |
| `render/water.gdshader` | the surface; the reflection block reads the probe, the view's own sky and the mirror |
| `tests/test_water.gd` | tiers, layers, pose and clip maths, the scan's occlusion, the probe, the flow map |

## Broom flight

The player and the broom use visual layer 15. The main view includes that layer as usual. While the
reflected rider is in view over water, a cropped transparent camera renders the same meshes each frame.
Its origin is the eye reflected across the local water height. Its lens tracks the mounted rig.
The water projects a reflected view direction through that lens, avoiding both wave-height parallax
and loss of precision far from the world origin. Ripple, foam and rain modulate the premultiplied image.
When the tile is active the scenery pass omits the rider and refreshes on transitions to avoid a second
silhouette. Changing outfits tags the new meshes when they join the player.

The lens covers a 1.95 m radius. The tile is 512 px square on ultra, 384 with a smaller scenery mirror and
224 with scenery disabled, including Web and Android. The image fades between heights of 5 and 16 m.
On land, on foot, above that range or with the reflection outside the view the tile stops updating.
On GL, the water shader drops the scenery sampler and unused land lighting maps to stay clear of the
depth and screen texture units. The small camera sees only the rider and light, so an obstacle between
the water and the rider is not present in the tile. The normal scene depth still hides covered water.

## When the scenery mirror runs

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

The mirror is lit by its own copy of the sun (render layer 16, which the 3D view never draws), without shadows on
every tier since round 14 (`data/quality.json` water_mirror_shadows). The web's mirror reuses its view's shadow map,
yet its picture is the same with the renderer's shadows off (round 14: mean 65.6 vs 65.5 over the river's mirror):
the crowns it shows from below glow pale in their back light (flora translucency, `dot(-V, L)` near 1 from under the
water). With the client's two cascades out to 120 m (high, ultra until round 13) the same crowns sat in their own
shade, dark green where the web's are pale (river low_left d 49 → 9). With shadows the light still gets two cascades;
`mirror.sun_shadows = true` draws the sun's own four instead (round 10).

The cloud veil (`systems/weather/cloud_veil.gdshader`: the clouds over the geometry, and the sunbeams) is the
view's own pass, as the web's post passes (`post.js`, `cloud-shafts.js`) never reach its mirror. Until round 14 it
also drew in the mirror: from under the plane the reflected camera looks up through the deck, so it covered the
mirror's sky with alpha (the water then showed the veil's grey instead of the sky along `R`) and laid its haze over
the reflected banks. It skips any camera without render layers 18-20 (only the mirror: `MV_MIRROR_LAYERS`).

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

## The sea's grid and its lift (round 15; web `water.js` waterGeometry, `glsl.js` VERT_MAIN)

The sea is the web's grid round the camera: 128 × 128 cells (96 on low) on the axis f(s) = sign(s) (a|s| + (4500 − a)
|s|⁴), a = 2 × 64: ~2 m apart at the centre, 4500 m out at the rim, moved in 4 m steps. While the pressure waves run
it swaps to the web's fine grid (120 / 152 / 176 cells, 0.65 / 0.54 / 0.48 m at the centre, exponent 12, 0.5 m steps).
Its vertices rise with the open sea's swell × smoothstep(4, 10, depth) × (1 − calm) × (1 − smoothstep(140, 380 m from
the camera)), the bed's depth from the terrain's data texture (`world._data_tex` r = height, the web's wData), and
with the pressure waves' height (masked by that depth: smoothstep(0.04, 0.8)). Pools and dug ponds stay flat (`lift`
0). The mirror is read at the plane point at the pressure height, not the swell's (web: `wP.x, vPressure.x, wP.z`), so a
swell crest shows the reflection a little higher up the screen: at fly_wake (0.14 m of swell under her reflection) her
reflected boots and skirt sit ~30 px higher, where the web shows them. The waves' offset of the mirror read runs up the
screen as the web's does (the client's mirror v runs down: its sign was the web's mirror image until round 15), the
pressure slopes bend the reflected ray (`bentRay` × 0.023), and the view's own sky along R weighs 0.82, fading as the
camera climbs 12-55 m (web `wSkyLow`).

## The surface's clock

The waves, the current's phases, the foam's noise and the rain rings run on the water's own clock `w_time`
(`water.gd` `_wtime`), as the web's on `wTime`: += dt from the water's creation (wrapped at 3600 s). Until round 14
they ran on Godot's `TIME`. A sweep still is taken 3-9 s into the client's run and 15-20 s into the web's, so the near
water compared two different moments of the same waves: fly_wake low_left d 103 (the web's own frames differ there
by d 33 from run to run, 19.6 vs 20.0 s). `--water-clock=S` holds the clock at S s, e.g. a web frame's `wTime`, for
stills of the same moment (round 15: the sweep kit logs each web frame's `wTime` and a setups.json row's `wtime` holds
the client's clock there; a fly row's `end` lands her flight where the web's ended); `--water-debug=N` shows a debug view (`debug_view`, render/water.gdshader). Positions
still differ a little (fly_wake: the client's flight ends 0.7 m further on; the web's swell lifts its surface), so a
held clock brings the near patches close, not equal (fly_wake vs a web frame at 19.632 s: low_left 86 → 44, low_right
47 → 11).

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

Round 13: the broom's trail freshness comes from the wake map (`docs/systems/wake.md`, web `wake-field.js`): a
churned core right under the brush and the surface torn on either side where the vortex pair sweeps over it, fading
as e^(-age / 9 s) over 45 s. The water reads it as the web's water reads its copy: on a world lattice of 1.6 / 1.9 /
2.2 m (high / med / low; web `pressure-field.js` foamCell, paintFoam), refreshed every 0.12 s while the brush presses
the water (0.25 s otherwise), so the churn comes and goes between lattice points and shows a beat behind her: her
reflection under the brush stays clear (round 12: the 32 points laid a creamy band over it). The broom's own calls to
`water.wake` are skipped while the wake system runs (`trail_by_wake`); swimming and the creatures still add points
(2.4 s, at 0.55 of their strength). It is drawn as the web draws its trail: fresh churn, lace (a web of value-noise
lines) and flecks, settling into a mean cover past 18-70 m, gone by 260 m. The foam adds 0.62 × its colour over the
reflection, so it reads against a bright mirror. With no point alive the shader skips the 32-point loop, and with no
foam in the wake map it skips the map.

## The broom's pressure waves (web `pressure-field.js`, `flight-wake.js`)

While the broom's bristles skim the water, they press it down (web FlightWake): the brush is the broom holder's
(0, -0.09, -0.96), the lower outer end of the twigs. It presses while it is within 1.65 m of the surface at over 1 m/s
relative to the current, with drive = wakeDrive(speed) × (1 − smoothstep(0.12, 1.65, clearance)) × smoothstep(0.065,
0.83, depth) above 0.012 (`water.wake_src`, `wake_strength`).

`systems/water/pressure.gd` keeps the web's wave field: n × n nodes on a fixed world grid (88 / 112 / 136 nodes 0.78 /
0.64 / 0.54 m apart on low / med / high and ultra), centred 10 m behind the brush (22 m at planing speed, eased when
slowing), recentred by whole cells once it is 5 cells off, so the waves stay where they were made. Each 40 Hz step
(`render/water_pressure.gdshader`, two n² RGBA16F SubViewports in ping-pong: height, the height a step before, froth)
adds the brush's press (a trough under it, a shoulder 1.44 widths out each side, a rebound shoulder at planing speed
past 28 m/s, banked to the outside of a turn, froth where a shoulder is pushed hard and whitewater right behind the
bristles), then runs the wave equation (6.7 m/s, energy loss exp(−1.05 t), froth fading at exp(−2.8 t), an absorbing
outer band 5 cells wide). At most one step per frame: under 40 fps the waves slow down instead of running two passes.
With no brush for 5 s the field stops and the water skips it.

The water reads the field (`press_tex`, `press_rect`) as the web's shaders do: its height lifts the sea's vertices (see
the sea's grid below), and per pixel the height, its
slopes (central differences) and the froth, masked by the water's own depth (smoothstep(0.04, 0.8)). The slopes join
the waves' normal; the steep shoulder gets a sky-facing lip and a darker opposite face, capillary ripples over the
lip, the body a touch darker in the troughs and lighter on the crests, the fresnel held under 0.68 on the disturbed
water (more body colour), and breaking foam (filaments and specks) on the crests. The froth × 0.85 joins the trail's
freshness, so the whitewater behind the brush comes before the trail foam.

Not ported: the field's wet mask (the web's shore loss and the press stopping at a tongue of land; the water masks the
field by depth instead, so a wave may pass under a thin spit).

## The drops, the plume and the air behind her (round 15; web `flight-wake.js`, `wake-spray.js`, `broom-air-trail.js`)

**The air trail** (`systems/water/air_trail.gd`): while she rides within 5 m of the ground or water, a cross section of
the displaced air every 1.2 + 1.1 × drive m (or 0.16 s), 0.8 m behind her, 48 in a ring, each living 2.5 s. A section
opens (1 − e^(−3.2 t)) and sinks; its two cores (width 0.48 + open × (0.6 + 1.15 drive) + the deck's spread, core
0.30 + 0.30 open + 0.14 t, circulation (0.85 + 5.8 drive) × fade × gust) spin opposite ways, with an image pair under
the surface: downwash between the cores, lift outside, an outward sweep along the water, and a forward pull while young.
`sample(pos, time, hint)` finds the nearest live section; with a hint it looks at the newest two and the five round
the hint (the web: four and eleven).

**Drops** (`systems/water/drops.gd`): (26 + 102 × speedK) × spray per second (spray = speedK × (1 − smoothstep(0.30,
1.36, clearance)) × shore; × 0.61 / 0.84 / 1 by tier), torn off the shoulders aft and outboard of the brush, a loaded
outside bank throwing the longer, higher sheet, each on water at least 5.5 cm deep with no dry land between it and the
bristles (every 0.55 m). They fly under gravity with drag e^(−1.05 t) across, ride the air trail for their first 0.55 s
(response (1 − e^(−1.7 dt)) × (1 − age / 0.55)), and are drawn as white low-poly spheres (5 × 3 segments, 0xe3f4ff at
0.82) stretched along their speed (× 1.2 + 0.32 |v|, at most 3.6), growing to full size in 0.03 s: one MultiMesh of
60 / 100 / 152 by tier, its buffer written once a frame. Falling within 1.6 m of the water they look up the surface
(`surface_at`: the level plus the swell); one that reaches it rings the water (ripple 0.1 + 3 × radius, at most 0.39,
one ring per 0.085 s), on dry ground or after 2.35 s it is gone. The pressure waves' height stays on the GPU, so a drop
lands on the swell's surface, not on a shoulder.

**The plume** (`systems/water/plume.gd`, `render/water_plume.gdshader`): with k = spray × (0.55 + 0.65 speedK) × 0.6 /
0.8 / 1 by tier, per second 1100 k beads in the rooster tail (two sheets fanned up and out, a V), 220 k dense clumps
where the sheets leave the water, 260 k spindrift beads wound into the vortices and 28 k mist puffs over the track,
each kind with the web's sizes, lives, gravity, drag, stretch and share of the air trail (0.25 / 0 / 1 / 0.2; the
spindrift samples it every other frame, beads and mist every sixth). 400 / 600 / 720 sprites by tier, one draw: soft
lobed discs drawn out along their speed relative to the camera, thinned within 1.2-3.6 m of the lens, white on top and
pale blue below (web DAY_TOP / DAY_LOW). Both live on the fx layer (the mirror leaves them out).

## Rings (web `glsl.js` wRing; round 15)

12 ripples (2.4 m/s, 2.6 s, 0.12 m wide) and, on med and up, 24 wake rings (1.5 m/s, 2.6 s, 0.09 m, × 0.8): a crest
`exp(−x²)` at radius 0.2 + age × speed, widening 0.09 m/s, strength × (1 − age / life)^1.4, bending the normal
radially (× 0.22) and adding foam (× 0.55) within 160 m; at night the crests glow (0x8ff6ff × 1.2). Rain rings join that
foam at 0.6. Sources: `ripple(x, z, k)` (landing drops, `spray()` splashes, wading: off the broom in the water at over
0.6 m/s or swimming, 0.7 / 0.3 strong every 0.4 / 0.7 s, as the web's water.update), `wake(pos, k)` (swimming and the
creatures, one ring per 0.14 s within 1.5 m of the last; the broom's own calls still lay foam points or nothing). The
rings run on their own clock (`_rclock`), so a sweep's held surface clock does not freeze them; with no ring alive the
shader skips both loops (`ring_time` −99).

At the sweep's fly_wake setup (0.95 m up at 14 m/s) the brush is 1.24 m above the water: drive 0.066, heights ±0.03 m,
nothing to see, as in the web's frame. Low and fast (0.45 m, 24 m/s: drive 0.55) the field shows the web's V of two
shoulders spreading at the Mach angle, heights −0.38 … +0.26 m, froth up to 0.78.

## Haze on the reflection

The mirror's pass takes the same air as the view (`mv_air`, `render/look.gdshaderinc`), measured from the reflected
camera: its distance to a bank or tree is the reflected ray's whole path, eye → water → surface, as the web's mirror
draws its fog. Under the plane the clip marker still takes over (mixed over the air by the clip fog's own factor).
Round 14: in the mirror the aerial share (40-100 m ramp) counts at the web's own weight, 0.48 (veilhook.js FOG `mvAer *
0.48`); the view keeps the full share, which also stands in for the web's light shafts, and those never reach the
web's mirror. The reflected island at fly_wake was a teal haze (right_mid d 20.7 → 16.8; river center 10.0 → 8.5).

## The river banks

Not water, but they meet it: the terrain's beach sand (0.9-2.7 m above the water, web `terrain/shader.js`) now fades
in only 30-60 m from a river line, as on the web (`awayRiver`), so a river's banks are the web's grey gravel and grass
down to the water instead of a sand strip (`render/terrain.gdshader`).

## Sweep, round 12

tools/audit/sweep (a process per setup, the web frames re-shot alone), mean sRGB distance to the web per patch, main
before this round → after. river: left_mid 80.1 → 51.7, center 31.1 → 27.3, low_left 7.3 → 3.7, low_right 55.8 → 20.7
(the bank's grass and gravel); with the cloud veil off (`noveil`): left_mid 43.8 → 9.4, low_right 56.5 → 22.1, center
5.2 → 16.2, low_left 80.5 → 71.4 (without the veil's wash the client's near river is darker and more saturated than
the web's: 42,119,118 vs 104,145,142). trial_lake low_left 13.5 → 10.8, the rest equal; sea_shore equal (every patch ≤
20.6). fly_wake equal but right_mid 16.2 → 30.6: the reflected island now carries the air of its path, and the client's
air past 60 m is stronger than the web's; the brush is 1.24 m above the water there, so no waves show. Mean over the
four setups' 24 patches 23.0 → 20.6 (veil off, three setups: 34.0 → 30.0).

## Sweep, round 14

tools/audit/sweep, a process per setup, mean sRGB distance per patch to the web frames (`wf_`), main before this round
→ after. river 23.7 → 22.0: center 22.6 → 8.5 (the far reflection no longer under the veil's wash), low_left 3.7 → 9.1
(the near reflection now shows the web's pale crowns and clear sky where the veil's grey wash happened to meet the
web's mean: 104,145,142 web, 103,146,133 now); top, left_mid, right_mid and low_right are the bank's grass, the view's
own veil and a trunk (50.0, 31.3, 18.1, 15.0). fly_wake 33.6 → 32.6: right_mid 22.0 → 16.8 (the reflected island);
low_left 102 and low_right 40 are the waves' phase (the surface's clock above). sea_shore 7.5 = 7.5, trial_lake 7.5 →
7.7 (low_left 12.1 → 13.5).

With the clock held at the web frame's own `wTime` (web frames re-shot alone, `w2_`: fly_wake 19.632 s, river 15.232
s; their `wf_` patches differ from these by d 6.3 on average, low_left 33 and 12 at most): fly_wake 32.8 → 18.0
(low_left 86 → 44, low_right 47 → 11, center 30 → 19), river 26.8 → 23.6.

## Sweep, round 15

The kit now compares the same moment of the waves: the web capture logs its water clock at the shot, the four water
rows carry it (`wtime`: fly_wake 18.966 s, river 15.299, sea_shore 12.033, trial_lake 16.283; their `wf_` frames
re-shot alone with it) and the probe holds the client's clock there; fly_wake also carries the web's end of flight
(`fly.end`, 2445.8, −277.2), which the client's fixed steps missed by 0.6 m, so the near patches frame the same water.
Mean sRGB distance per patch to `wf_`, round 14's water → round 15, both with the clock held: fly_wake 12.6 → 12.9
(low_left 16.4 → 6.4: her reflection now sits where the web's does; low_right 7.3 → 10.6, right_mid 23.5 → 26.5: the
lift and the mirror offset's direction move the reflected island's wobble, its teal haze is unchanged; center 25.8 →
27.2 is mostly her pose), river 20.9 → 20.8, sea_shore 9.0 → 9.0, trial_lake 7.2 → 6.9; city_market 6.8 = 6.8 and
paddies 2.5 = 2.5 (rows without `wtime`). With the clock running (round 14's sweep) fly_wake read 33.4 against the
same web frame.

Skimming (a scratch row, not in setups.json: fly_wake's flight at 0.45 m and 24 m/s for 1.2 s, its web frame at
17.781 s): 23.6 → 20.1, low_right 32.1 → 12.8 (the plume), low_left 51 → 50: the web's water left of her track shows
darker wave troughs where the client's stays pale (not traced yet).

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

Round 12: away from a skimming broom nothing new draws (the pressure SubViewports stay disabled, the water skips the
field on a uniform branch); the mirror's pass adds the air's few ALU per pixel. While the brush presses: two 136² (high)
canvas passes per 40 Hz step and five texture reads per water pixel inside the field's window. One A/B pass (main's
files vs this round, tools/perf/run.sh, water and city views, high and low) ran with another agent's perf probe on the
GPU at the same time (gpu_ms 65-1005 ms a frame, the sampler may follow the other probe's process): own ms high water
4.6 → 6.1, city 28.2 → 10.8, low water 2.2 → 2.4, city 3.0 → 5.8, i.e. noise; a quiet re-run is still owed.

Round 14 (high, water view, one run, 3 interleaved pairs of 120 frames: this round against the veil drawn in the
mirror and the mirror's own two cascades): 1634 draws and 19.7 M prims a frame against 1686 and 21.1 M (the mirror's
shadow pass gone), and the veil's march (7 deck steps + beams over the mirror's 691 × 390) no longer runs in the
mirror. The GPU was shared with three other probes and the two GPU numbers disagreed (bursts −22 % / −39 % in the
settled pairs, own ms 11.5-26.3 against 4.7-12.3, the first measure of each pair always this round's): no clean
number; nothing this round adds runs per pixel or per draw. Low draws no mirror, and its water's only change is
`w_time` in place of `TIME`.

Round 15: the sea's grid is 128² cells (33 k triangles; 96² = 18 k on low) instead of a 16² plane, 176² (62 k) while
the pressure waves run; still one draw, and the mirror never draws it. The rings add no draw (two loops in the water
shader, skipped with no ring alive). The drops replace the broom's GPU particles with one MultiMesh draw (152 on high),
the plume adds one (720 sprites on high), both only while something is alive. fly_wake 2.20 M prims / 320 draws, the
skimming row 2.04 M / 321 before → 2.00 M / 320 (the GPU shared with three other agents: indicative). Main thread
(a headless bench, CPU shared): the plume's step with ~600 live sprites 0.76 ms, 0.29 ms of it without the air trail.

## Not ported yet

- The pressure field's wet mask (the client masks it by the bed's depth). The drops land on the swell's surface, not
  on the pressure waves' (their height stays on the GPU).
- `water.impact` (web: a ring of drops and a ripple where something hits the water); the client's `spray()` keeps its
  own particles and now rings the water.
- The web's small-object skip in the mirror (far props under 1-1.5 % of the view, people beyond 18-42 m, grass, ferns
  and flowers): the client leaves out the grass rings and the wild flower wedges (layer 18, `systems/look`) and fx
  (layer 20); far props and people are still drawn.

## Bank and current

Moving streaks pick up the river's flow texture and the foam lip breaks with local wave cover. The same
coverage now scales drag on debris and craft. See the [motion review](atelier.md) for the waterline checks.
