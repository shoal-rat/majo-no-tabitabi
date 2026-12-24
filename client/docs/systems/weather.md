# weather

`systems/weather/weather.gd` (system `weather`, loaded before `sky`): what the weather is at a place, the rain, the
clouds before the land, their shadows and the sunbeams through their gaps. The clouds themselves are described in
[sky.md](sky.md#clouds); `systems/weather/cloud_*` holds their solid, their picture and the pass that lays them over the
land (`cloud_veil.gdshader`). Fronts, cues, rain, the eclipse's clock and the beams follow the web's `journey-weather.js`,
`elements/weather.js` and `cloud-shafts.js`.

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
- **A passing cell.** `cell(fields, x, z, r)` puts a storm of its own over one place through the same cue (blend as above);
  `cell(null)` takes it away and the story's cue comes back with the next check. The [winds](winds.md) use it for the one
  cloud that crosses her way.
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
- **Wet ground and puddles** (`mv_weather.y`, `render/terrain_body.gdshaderinc`). The ground soaks in ~40 s of rain and dries in about
  2.5 min. It darkens ×(.74, .75, .79). Puddles use the web's dusk-wood formula: noise / 7 + .83, sites in flat
  hollows and the ruts of paths, threshold .64–.69, colour ×(.34, .31, .36), the sky in the emission. They show within
  140 m of the camera.
- **The air of a wood** (`mv_weather.z`, `render/look.gdshaderinc` `mv_air`). Every quarter second the camera's place is looked up
  in the forest floor (`woods.gd` `floor_image`), 0 in the open and above the crowns, 1 deep under them. There the air between
  the trunks is moist and holds the light that falls in: from 16 m on the far trunks stand as clear shapes before a pale green.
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
- **The dry pockets.** While the weather is fair no cloud forms over the City of Magic's plateau (780 × 650 m), the snow and
  the cool water: the pictures of the city keep their sun. `mv_cloud_pocket` holds the city's, drifting some 30 m to and fro
  with a strength of (.22 + .05·growing)·dry, dry = 1 − smoothstep(.46, .80, max(cover, rain)); `mv_map_dry_a/b` the other
  two. `cloud_hollow` cuts them out of the clouds' solid as cones that widen upward and shrink as the front comes in, so the
  clouds, their shadows and the beams share them.
- **The clouds over the world** (`cloud_veil.gdshader`, one full-screen pass over the land, premultiplied). It reads the
  picture the dome shows, takes each pixel's cloud where it stands before the land, and colours it the same way. From above,
  the gate, the towers and the peaks sink into a bank and come back in its gaps.
- **Their shadows** (the survey, `cloud_column.gdshader`). A square of 3840 m (low) or 5120 m round the place where the
  light through the camera meets the clouds' foot, 192 / 288 / 384 texels on low / med / high: for each, how much of the
  light comes through the same solid the sky draws, in 5 / 7 / 9 steps that crowd toward the foot. r is the whole square, g
  its middle quarter at four times the resolution, b and a the rims of the openings in both. By night the light is the
  Moon's. It is drawn again when the camera's cell, the clouds (.18 s of drift), the cover (.009) or the light (.003) has
  moved, a few times a second. `mv_cloud_shadow` (`render/look.gdshaderinc`) lays it on every lit surface: a fair-weather
  shadow is several hundred metres broad, its edge some ten, and it fades out with the survey's border.
- **Sunbeams.** Broken cloud and a low sun, roughly 6 to 9 h and 15 to 18 h: a higher sun's beams could not be told from
  none and cost 2 ms. shaftK = look.shafts × day × (1 − .91·overcast) × under the deck × the sun's height (in from .025 to
  .14, out from .28 to .38) × (1 + .19·warmth).
  - Each pixel's ray takes 6 / 12 / 16 / 20 steps (low → ultra) to the land, the clouds' foot or 820 m. A step reads the
    survey where the sun's ray through it meets the clouds: light × (.17 × the contrast with the shade round it + 1.5 × the
    opening's rim). The vapour round a clear opening scatters most, so an evenly clear or evenly grey sky adds nothing. A
    step whose foot sweeps more than 18 to 110 m of the survey takes the blurred mean (`cloud_column_blur.gdshader`).
  - Beams show toward the sun and against the land. Over open sky they are half as strong and only the low sun has them.
  - Air in a cast shadow scatters nothing: within 75 m a step marches 2 / 3 / 4 taps toward the sun through the scene's
    depth, at most 3 / 4 / 5 / 6 tests a pixel. Otherwise a shaded street fills with a warm veil. What stands off the screen
    or behind something nearer cannot be seen this way.
- **Rain from afar.** Two sheets of falling streaks 18 and 50 m off stand behind the drops round the camera. Showers hang
  from the thick cores of a grey deck as curtains (`rain_curtains`, `cloud_rays.gdshaderinc`), down to the land where
  `front()` or the story's cue rains, thinning out on the way elsewhere.
- **The rainbow.** While the land still drips (`wet`), the rain has passed and the sun stands over the skyline, a double bow
  42° and 52° round the point opposite the sun: paler air inside the first, darker between the two, red outside on the first
  and inside on the second. The dome and the veil draw it, so it stands before the far hills.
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

`_process` costs about .05 ms and allocates nothing per frame (stage and cue lookups run four times a second). It draws one
mesh of rain while it rains and one full-screen quad. The clouds' own cost stands in [sky.md](sky.md#cost).

## Still missing

- A fine shaft in the air between the shadows of trees: a Godot shader cannot read the shadow map at a point of its choosing.
- Over the trial lake flooded at runtime, the world's grass and some flora keep the pre-flood heights (world/look).
  The eclipse capture hides the grass.
