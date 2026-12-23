# weather

`systems/weather/weather.gd` (system `weather`, loaded before `sky`), with `rain.gdshader`, `cloud_veil.gdshader` and the
sun-column survey under the deck (`cloud_column.gdshader`, `cloud_column_blur.gdshader`, `cloud_density.gdshaderinc`).
Port of web 2.1.0 `src/world/journey-weather.js`, the travelling rain of `src/elements/weather.js`, the cloud depth
composite and cloud-gap beams of `src/render/post.js` / `cloud-shafts.js`, rain rings and the eclipse ring of
`src/world/water/glsl.js`, and the City of Magic's dry pocket of `src/render/cloud-field.js`.

The sky (`systems/sky`) already moves the fronts, blends a cue and draws the look. This system decides what the sky
is told: the story's cue, the lake scene and its clearing, the eclipse's clock, and the sky clock itself. It also
answers whether it is raining at a point.

## How it works

- **Fronts.** `front(x, z, t)` is the web's three-sine field. Rain is `smoothstep(.5, .88, front)`. Cover is
  `.13 + .6·span^COVER_POW` (sky.gd, 2.1). Measured over the road (x −2300..2300, z −700..300, t 0..40000 s): 47 %
  clear, 33.5 % fair cumulus, 12 % cloudy, 7.7 % showers, so about 80 % of the time is sunny or partly sunny (owner's
  call, 2026-12). The web's exponent 1.5 gave 29.5 / 38.5 / 24 / 7.6 % (its comment says ~30 / 40 / 20 / 10); rain
  is unchanged.
- **Saved time.** With `follow_save`, the sky clock is the save's `playTime` every frame. It advances only in play
  (web boot.js), so the sun and the clouds stand still in menus. The clock offset is `flags.journey_sun_offset`. On a
  load or a jump of more than 5 s, `sky.set_time()` snaps the sun and the weather, so the same saved time shows the
  same sky (test: replay within .01 cover).
- **Story cues** (web `prepare`, checked 4× a second):
  - book / refusal → home, promise → farewell, at (2210, 10), r 330 m
  - storm → testing, honest → light, invest / practice → farewell, at (2080, −65), r 205 m
  - gate / collision / repair → arrival, hat / depart → farewell, at (−2160, −510), r 290 m

  The presets are `sky.CUES`. The blend is `1 − smoothstep(.6r, r, d)`.
- **Rain at a point.** `rain_at(p)` = mix(front rain, cue rain, cue weight) × (1 − lake clearing).
  `is_raining_at(x, z)` = `rain_at ≥ .34` and no roof (a physics ray up from 1 m over the ground). The elements'
  `is_raining_at` (spell rain first) asks it. That covers the wet status, fires going out and the audio rain bed.
  The climb's slick rock (`P.rain_at > .48` → stamina × 1.5) goes through `player.rain_at`.
- **Sheltered.** A ray from 1.3 m to 28 m above her, 4× a second, only while it rains. Under a roof the travelling
  rain stops.
- **Travelling rain** (`rain.gdshader`, one draw): 3200 streak quads (1600 on low) in a 15 m disc round the camera,
  from 13 m above to the ground (or 13 m below). Speed 17·jitter, length .32 + .24·jitter, wind = −breeze. Fades at
  the disc edge, at the ends of the fall, and 1.8–5.8 m from the lens. Shown while `rain × cloudRain > .035`, where
  `cloudRain = 1 − smoothstep(base + 8, top − 5, camera y)` (no rain above the deck). Alpha is rain × .58 × .75. The
  colour is web 0xc8d8ea, dimmed by the hour's light.
- **Snow in the story's winter** (`systems/look/seasons.gd`, docs/systems/look.md §Seasons): where the look's
  `snow_at(camera) > .5` the same drops fall as slow (1–1.6 m/s), swaying round flakes 2–4 cm across (`u_snow`), and a
  heavy sky (cover .68 → .9) lets a few down even without rain (× .35). Rain that falls as snow soaks nothing.
- **Wet ground and puddles** (`mv_weather.y`, terrain.gdshader). The ground soaks in ~40 s of rain and dries in about
  2.5 min. It darkens ×(.74, .75, .79). Puddles use the web's dusk-wood formula: noise / 7 + .83, sites in flat
  hollows and the ruts of paths, threshold .64–.69, colour ×(.34, .31, .36), the sky in the emission. They show within
  140 m of the camera.
- **Rain rings on water** (`mv_weather.x`, water.gdshader). The web's `wRainRings`: two staggered 0.85 m cells,
  within 50 m. The level follows "raining at the camera" at a rate of dt × 0.8. Off on the low tier.
- **The lake clearing.** While the step is `lake` or the eclipse runs (and the trial lake exists), a window opens
  310–530 m round the lake: cover → min(cover, .31), rain × (1 − k), warmth → .74 (`sky.clearing`). The sky shows the
  staged late-afternoon sun (`sky.lake_scene`, angle 2.69), unless `day_runs` is set: away from the lake a
  [byway](byways.md) may need its evening.
- **The eclipse** (moved from `story/eclipse.gd`, which is now the fallback). It begins when she flies over the lake on
  the broom during `lake` (< 266 m) or when the quest calls `story.begin_eclipse()`. The age runs 0 → 36 s in
  `flags.journey_eclipse_age` (saved; it advances in play, talk and cutscene). At 14 s: `journey_eclipse_peak` (the
  step's goal). At 36 s: `journey_eclipse_seen`, and `journey_sun_offset = (2.69 − .85)·1440/2π − playTime`, so the
  staged sun becomes the journey sun. Each change writes the save. The sky draws the Moon. The water mirrors the
  golden ring (radius = sun × 1.02, `ringK = smoothstep(.86, .995, cover)`), and the lunar disc dims the mirrored sky
  by 87 %.
- **The City of Magic's dry pocket.** In sky.gd's cloud field, `mv_cloud_pocket` is centre (CITY + 23 sin(t/83 + .42)
  + 11 sin(t/151), CITY + 17 sin(t/101 − .62) + 9 sin(t/49)), loss (.22 + .05·growing)·dry, width 1.04 − .12·growing,
  with dry = 1 − smoothstep(.46, .80, max(cover, rain)). `mv_cloud_macro` subtracts it over a 146 × 111 m plateau with
  a noisy edge, so the sky's clouds and the cloud shadows share the pocket.
- **The deck over the world** (`cloud_veil.gdshader`, one full-screen pass, premultiplied):
  1. Along each pixel's ray, up to the scene depth (or sea level for open downward rays), it marches the same density
     as the sky dome (`cloud_density.gdshaderinc` = render/sky.gdshader `cloud_density`; keep the two in step). From
     above the deck, the gate, towers and walls sink into a dense bank and come back in the openings (web
     journey-city-clouds). It is on when the camera is within 160 m of the deck or above it. The [sky review](sky.md#clouds-on-long-saves)
     covers radial sampling, bounded shear and the shared band around the horizon.
  2. Sunbeams (web `cloud-shafts.js`, round 11): `shaftK = look.shafts × sun × day × (1 − .91·overcast) × under the
     deck × sun above the horizon × (1 + .19·warmth)` on every tier, colour (1, .93 − .1w, .82 − .24w).
     - The sun-column survey (`cloud_column.gdshader`, a SubViewport of 192 / 288 / 384 texels on low / med / high
       over 3840 / 5120 / 5120 m round the camera's sun foot on the cloud base, snapped to 4 texels): per texel the
       sun's transmittance through the deck's own density (`cloud_density.gdshaderinc`, 5 / 7 / 9 steps through the
       66 m slab, exp(−.079 × optical depth)); r for the whole square, g for its centre quarter at 4× the
       resolution; b / a = the rim of each, smoothstep(.010, .048) of the transmittance's change per metre (the
       vapour round a clear opening). It is drawn again only when the cell moves, the cloud time moves .18 s, the
       cover .009 or the sun height .003 (web updateMap). A 48 × 48 pass (`cloud_column_blur.gdshader`) keeps the
       shade round each column (the web's mips 3.1 / 4.8; viewport textures have no mips) and the mean rim light.
     - The land's cloud shadows read the same survey (round 12, web `mvCloudSunAt`): `render/look.gdshaderinc`
       `mv_cloud_shadow` projects the point along the sun to the cloud base, takes the near survey's transmittance
       (the broad one past the centre quarter), `smoothstep(.12, .82, tr)` for a firm edge, faded at the survey's
       border and inside the slab, × the shadow strength .84. So a cloud's shadow on the land is the 3D billow the
       sky draws and the beams read, not the coarse moisture field (city_roofs terrace 198,179,152 → 147,130,105,
       web 137,120,98). The survey (globals `mv_cloud_sun_map` / `mv_cloud_sun_box`) is drawn whenever the sun is
       up and the tier has cloud shadows, beams or not (web sky.js `updateMap` every frame); its own pass defines
       `MV_NO_CLOUD_SUN`, as it draws into that map. By night (sun under 1.4°) and without the weather system the
       land keeps the moisture field, projected along the Moon.
     - The march (`cloud_veil.gdshader`): 6 / 12 / 16 / 20 steps (low → ultra) along each pixel's ray to the scene,
       the cloud base + 2.5 m or 820 m. Each step reads the survey at its sun foot: windows = light × (.17 × the
       contrast with the shade round it + 1.5 × rim) × smoothstep(.035, .52, light), × exp(−.0048 t) ×
       smoothstep(.45, 7, t) × the step's length. A step whose sun foot sweeps 18-110 m or more of the survey takes
       the blurred mean instead of one point (the web averages its 29 jittered steps with a resolve blur). The sum is
       × .014 × phase (.14 + .86 cos^2.4 to the sun), capped at .85, faded in over the first 10 m.
     - Air in a cast shadow scatters nothing (round 12, web `nearbyOcclusion`): where the web reads its first sun
       cascade (a box ±15 / 18 / 24 m wide on high / med / low in the sun's light space round her, pushed 0.3 half
       widths along the view, edge faded over 7.5 %; `weather.gd _air_box`), a step closer than 75 m marches 2 / 3 / 4
       taps (low / med / high and up) from its point toward the sun, 0.6 to 26.6 m out, through the scene's depth; a tap
       that lands 0.25-9 m behind the surface seen there is inside a house, a wall or a crown, so the step adds nothing.
       Taps off the screen or into the open sky tell nothing. One test serves the steps up to half as far again (at
       least 2 m; the near steps lie a few dm apart), at most 3 / 4 / 5 / 6 tests a pixel (low → ultra; the steps past
       the last keep its answer), and the taps run in view space. The near air is where a beam's rim usually sits
       (crown_street: the survey's rim is ~1 at 5-12 m along the street, ~.1 past 20 m), so a shaded street no longer
       fills with a warm veil while the sky over it keeps its beams (crown_street centre 119,104,90 → 80,67,58, web
       72,59,52; the web with its local test off: 113,99,85). Cost with the land's survey shadows, own (interleaved
       pairs): high city ±0 ms (−1.1..+0.9), meadow +0.1 ms (1 %); low city ±0, meadow −0.1 ms; burst high −0.7 / −0.6,
       low +0.7 / +0.5 ms (3 % / 2 %). With 6 taps and a test per 40 % of the distance it was ~1.2 ms (6 %) on high; 3
       taps at every step on low +0.6 (6 %). Uniformly clear or uniformly grey sky has no rims, so it adds nothing;
       broken cumulus lays the warm haze and beams of the web over the land (city_market left_mid 18,25,23 → 69,66,57,
       web 69,66,56).
- **Breeze.** The elements' breeze × `state.wind` (web).

## API

`state` · `rain_at(p | x, z)` · `is_raining_at(x, z)` · `begin_eclipse()` · `lake_clearing(x, z)` ·
`weather_name()` (`world.weather.*`) · `force(fields | null)` (pin the weather within 6 km of the focus, for
captures and tests) · `follow_save` · `set_enabled(on)` · `stats()` · `shots()` (rain, city_clouds, night, eclipse for
`--life-shots`).

### The rest at totality

`eclipse_hush(x, z)` follows the existing eclipse age, including after a reload. Over the lake it eases in from
five to two seconds before peak, holds through three seconds after peak and releases over four seconds.
The influence fades from 266 to 330 m from the lake centre. The [audio director](audio.md) applies it to
music and land ambience. There is no separate timer to restart on re-entry.

## Cost

`_process` costs about 0.05 ms and allocates nothing per frame (the stage and cue lookups run 4× a second). It draws
one rain mesh while it rains and one veil quad while near the deck or with beams.

The beams (round 11, own GPU ms at 1920×1080 on the M5, `tools/perf` views at noon, cover .3; the veil pass drawn
10× against 1× in alternating bursts, as the shared GPU swung the plain part-off pairs by several ms): high city
0.54 ms per veil pass (the round 10 pass 0.37) of a 24.3 ms frame, meadow 0.16 (0.10) of 23.0 ms; low city 0.24 ms of
12.3 ms (+2 %, low had no beams before), meadow 0.31 of 10.1 ms (+3 %). The survey is redrawn a few times a second
at most (384² × 2 columns × 9 density steps on high) and its blur once after it.

## Still missing / differences

- The web's local beams (`nearbyOcclusion`): the air's own shadow is ported through the scene's depth (round 12,
  above), so an occluder off the screen (behind the camera, above the frame) or hidden behind a nearer surface does
  not shade the air. The fine shaft a lit point between shadows adds (× 2.7, the streaks through the trees by the
  river) is still missing: a Godot shader cannot read the shadow map at a point of its choosing. Round 11 tried the
  one shadow per pixel that LIGHT_VERTEX gives (the air in front of the surface seen): it took the haze off the City
  of Magic's shaded facades across the sunlit square (city_market left_mid d 1 → 35), so it was dropped.
- The beams march every pixel with no jitter and no resolve (fewer steps than the web's 29 at a quarter of the
  resolution); long steps read the survey's blurred mean, so far beams are softer than the web's.
- By night the Moon's cloud shadows on the land still follow the coarse moisture field (the survey is drawn for the
  sun only, as on the web, which casts no cloud shadows by night).
- The web traces the cloud layer at low resolution with a tent resolve. Here the veil runs at full resolution with no
  per-pixel jitter (round 9: with no resolve after it, the jitter stayed on screen as a dither of dots over the
  mountains); grazing rays take up to 3.2x the steps instead, which keeps the banding down.
- `combat/encounters.gd` reads `G.sys("journey_weather").state.eclipse`. That name does not exist here; it should
  read `G.sys("weather").state.eclipse`.
- Over the trial lake flooded at runtime, the world's grass and some flora keep the pre-flood heights (world/look).
  The eclipse capture hides the grass.
