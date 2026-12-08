# weather

`systems/weather/weather.gd` (system `weather`, loaded before `sky`), with `rain.gdshader` and `cloud_veil.gdshader`.
Port of web 2.1.0 `src/world/journey-weather.js`, the travelling rain of `src/elements/weather.js`, the cloud depth
composite and cloud-gap beams of `src/render/post.js` / `cloud-shafts.js`, rain rings and the eclipse ring of
`src/world/water/glsl.js`, and the City of Magic's dry pocket of `src/render/cloud-field.js`.

The sky (`systems/sky`) already moves the fronts, blends a cue and draws the look. This system decides what the sky
is told: the story's cue, the lake scene and its clearing, the eclipse's clock, and the sky clock itself. It also
answers whether it is raining at a point.

## How it works

- **Fronts.** `front(x, z, t)` is the web's three-sine field. Rain is `smoothstep(.5, .88, front)`. Cover is
  `.13 + .6·span^1.5` (sky.gd). Measured over the road (x −2300..2300, z −700..300, t 0..40000 s): 29.5 % clear,
  38.5 % fair cumulus, 24 % cloudy, 7.6 % showers. The web comment says ~30 / 40 / 20 / 10.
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
  staged late-afternoon sun (`sky.lake_scene`, angle 2.69).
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
     as the sky dome (render/sky.gdshader `cloud_density`; keep the two in step). From above the deck, the gate, towers
     and walls sink into a dense bank and come back in the openings (web journey-city-clouds). It is on when the
     camera is within 160 m of the deck or above it.
  2. Sunbeams: web `shaftK = look.shafts × sun × day × (1 − .91·overcast) × under the deck × sun above the horizon
     × (1 + .19·warmth)`, colour (1, .93 − .1w, .82 − .24w). Under the deck it marches the air (6 / 8 / 10 steps on
     med / high / ultra; off on low) up to 820 m. A point adds light where its sun foot is an opening brighter than
     the shade around it (two broad mips), so uniformly clear weather adds nothing. The result is ×.014 × phase,
     capped at .85.
- **Breeze.** The elements' breeze × `state.wind` (web).

## API

`state` · `rain_at(p | x, z)` · `is_raining_at(x, z)` · `begin_eclipse()` · `lake_clearing(x, z)` ·
`weather_name()` (`world.weather.*`) · `force(fields | null)` (pin the weather within 6 km of the focus, for
captures and tests) · `follow_save` · `set_enabled(on)` · `stats()` · `shots()` (rain, city_clouds, night, eclipse for
`--life-shots`).

## Cost

`_process` costs about 0.05 ms and allocates nothing per frame (the stage and cue lookups run 4× a second). It draws
one rain mesh while it rains and one veil quad while near the deck or with beams.

## Still missing / differences

- The web's sun-column map (a 4× finer survey near the camera, `nearbyOcclusion`) is replaced by two broad mips of
  the cloud field, so narrow crepuscular rays are softer.
- The web traces the cloud layer at low resolution with a tent resolve. Here the veil runs at full resolution with no
  per-pixel jitter (round 9: with no resolve after it, the jitter stayed on screen as a dither of dots over the
  mountains); grazing rays take up to 3.2x the steps instead, which keeps the banding down.
- `combat/encounters.gd` reads `G.sys("journey_weather").state.eclipse`. That name does not exist here; it should
  read `G.sys("weather").state.eclipse`.
- Over the trial lake flooded at runtime, the world's grass and some flora keep the pre-flood heights (world/look).
  The eclipse capture hides the grass.
