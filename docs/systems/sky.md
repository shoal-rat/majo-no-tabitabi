# sky

`systems/sky/sky.gd` with `render/sky.gdshader`. The sun, the day clock, light, fog, grades and the dome are described
in [look.md](look.md). This page covers the cloud colour through the day, the night Moon and the `--hour` capture flag.

## Cloud colour through the day

The dome's cloud trace (`render/sky.gdshader` `trace_cloud`, ported from web `cloudVolume.js` `traceCloud`) runs in
the half-res pass with a fixed step phase, no per-pixel jitter: the web resolves its half-res layer with a 4-tap box
that averages its jitter away, but Godot's full-res pass reads one half-res texel, so the jitter (even at .3) stayed
on screen as a diagonal stipple. Grazing rays toward the horizon take up to 3.2× the tier's `cloud_steps` instead of
2.4×, so their slices stay fine. It mixes two
colours per sample: `cloud_lit` on the crowns and `cloud_sh` on the bellies. At night the shader then dims the
clouds by `(.24, .31, .42)` (`NIGHT_DIM`, as on the web journey).

On the web those two colours come from the `atmo.js` palette rows `cloudLit` / `cloudSh`, keyed by the Veil value v:
0 sunlit, .38 early dusk, .72 deep dusk, 1 night. Web 2.1 parks the Veil far away, so v is always 0 and only the
sunlit column ever shows. The journey clock's night then dims daylit white by `NIGHT_DIM`, and the clouds stay
bright white-blue over a dark land. The client used the same numbers and had the same problem.

The client now picks the palette by the hour:

- **Day/dusk keys follow the sun's height** (`cloud_v`): v = 0 from sun height .30 up (~7.6 h to ~16.4 h, and
  the staged late-afternoon lake sun), .38 at .16 (~17.3 h, golden hour), .72 at 0 (18 h, sun on the horizon) and
  below. Within a segment the palette is smoothstepped, as in the web's `mvPalette`. The two dusk keys (web
  `0xffd6a8` / `0xffa08e` lit, `0x9d8cb5` / `0x5e4682` shade) count at `CLOUD_DUSK_K` = .5 over the sunlit key,
  because this sky stays bluer at dusk than the web's Veil dusk and the full keys came out candy-pink.
- **The night key comes in with `night`**, the same value that darkens the zenith and the horizon, so the clouds
  darken with the sky: before dawn and after sunset they keep some rose, and by deep night they are night clouds.
- **Night key:** lit `0x46556a` at gain 4.29, shade `0x151c29` at gain 11.06: a blue-grey in the web night key's
  hue at the luminance of the web 2.1 night clouds (its sunlit column × `NIGHT_DIM`: lit .379, shade .127 linear).
  The web's own night key (`0x34447e` / `0x0e1430`) was made for a sky about 10x darker than this one and showed
  here as vivid indigo blots. At gain 1 (round 8) the night sky came out about half the web's (sky top 62/90/120 vs
  124/147/173); since round 9 the night look follows the web: crowns over bellies, both over the night zenith. The
  stars show in the gaps and fade behind the clouds.
- At sun height ≥ .30 with `night` = 0 the colours are exactly the old ones: lit 1.25 white, shade `0x8faed1`.
- The shader still dims by night, so `cloud_lit` / `cloud_sh` go in divided by `mix(1, NIGHT_DIM, night)`. Neither
  shader changed. The weather system's cloud veil (`systems/weather/cloud_veil.gdshader`) copies the two uniforms
  and applies the same dim, so clouds in front of the land match the dome.
- Cost: the uniforms are set only when v or `night` changes. Steady day or night costs 0.08 µs per frame, against
  0.14 µs for the two unconditional sets before. During the dawn and dusk transitions it costs 0.84 µs per frame.
  GPU cost is unchanged.

Tests: `tests/test_sky.gd` (key positions, day unchanged, warm sunset, night blue-grey above and below the zenith).

## The Moon

The night sky has a Moon: a disc with soft maria and a halo, on its own path across the sky. By night it is the key
light, and the clouds take their light from its side.

- **Path.** `moon_dir` = `(cos a, MOON_ARC sin a, MOON_TILT)` normalised, with `a` = the sun's day angle + π +
  `MOON_LEAD` (.40). `MOON_ARC` .263 and `MOON_TILT` .42 give a low arc: it rises ~23° south of east, culminates ~32° up
  in the south-south-east and sets west-south-west. It runs 1.5 h ahead of the point opposite the sun, like a waxing
  gibbous: ~6° up at sunset, culminating at ~22.5 h, set by ~4.5 h. It follows the clock with the sun's smoothing, so
  `--hour` holds and `set_hour` move it too. At episode two's story night (angle 4.2, ~22 h) it stands exactly where
  the web's moon billboard stood (web mages-beats `MOON_DIR` (.22, .52, .83)), so the billboard is gone and the
  moonlit search plays under this Moon.
- **`moon_k`** (0..1, `info.moon`) = `night` × smoothstep(−.02, .10, its height), 0 in an eclipse. Shaders get the same
  from `mv_moon_k()` (`render/look.gdshaderinc`).
- **One Moon for both jobs.** `mv_moon.xyz` is its direction: the night path, or the eclipse position next to the sun
  while an eclipse runs (`set_eclipse`). `mv_moon.w` is still the eclipse's cover of the sun disc. The eclipse draws its
  dark disc and ring only by `w`, and the night disc only by `moon_k`, so the two never show together. When the
  eclipse ends, the Moon snaps back to its path in daylight, where nobody sees it.
- **Disc** (`render/sky.gdshader` `moon_disc`, full-res pass). Radius `MOON_R` .021 rad (~2.4° across; the real Moon
  is .5°, too small for this toon sky; the eclipse Moon is `RM` .0258). The disc is shaded as a sphere with fixed
  gibbous phase: the light is `MOON_PHASE` .8 rad off full, coming from the sun's side of the disc, so ~85 % is lit and
  the dark limb faces away from the sun. Seven maria (Imbrium, Serenitatis, Tranquillitatis, Crisium, Procellarum,
  Nubium, Fecunditatis) and Tycho are placed in disc coordinates, upright to the horizon. Each mare is a soft pool,
  darkest at its heart (albedo .6), and the pools merge. Their rims are broken up with two `noise4` scales. No texture
  is downloaded. Faint limb darkening. Peak radiance is 1.25: brighter turned the face white under the tone curve
  and bloom. The disc hides behind the clouds by their alpha.
- **Halo** (half-res pass). A wide glow (`exp(−a/.30)` × .035) sits behind the clouds. A tighter halo
  (`exp(−a/.022)` × .22 + `exp(−a/.09)` × .06, from the limb) shows through thin cloud (× 1 − .7 cloud alpha).
- **Stars** dim to 75 % under a Moon. Near the Moon they fade further, to 8 % at its limb (`exp(−a/.22)`).
- **Clouds** (`trace_cloud` here and in `systems/weather/cloud_veil.gdshader`). The crowns' light direction turns
  from the clamped sun to the Moon (held ≥ .18 up) by `moon_k`, so the crowns on the Moon's side are the lit ones.
  Lit crowns gain up to 25 % with `moon_k`. Thin cloud near the Moon glows silver: `pow(cos a, 900)` × 2.2 +
  `pow(60)` × .55 + `pow(8)` × .07, on thin parts only (1 − smoothstep(0, .7, density)), less under overcast.
- **No moonlight on the land (round 9).** `MOON_INTENSITY` is 0: the web 2.1 land has no night key (atmo.js moonKey
  row 0 at Veil 0), and with .2 the City of Magic at 22.5 h came out 2-3x brighter and bluer than the web (walls
  blue-white, trees glowing; city_night patches 1–9 off the web without the key, up to 41 with it, lamp pools on).
  The Moon lights its clouds only. The hand-over below is kept for a moonlit land.
- **Moonlight (hand-over, unused at 0).** The one `DirectionalLight3D` is the key light by day and by night. Moonlight is `MOON_TINT`
  `0x8ab0ff`, `MOON_INTENSITY` (was .2; the sun is 3.45), × `moon_k` × `night` (weak while the dusk is bright),
  × smoothstep(0, .35, its height) (weak low in the sky), × (1 − .7 overcast), × the look's key. The two
  hand over by weight: w = moon / (moon + sun). The key direction and colour blend by w, and the intensities add.
  The sun's below-horizon dusk light fades out as the Moon comes in, so the shadows swing over in the late dusk
  while both lights are weak. By day `moon_k` is 0 and the light is exactly the old sun. `mv_sun_col` carries the
  blended key, as the look's ambient fill expects (`LIGHT_COLOR` = `mv_sun_col`).
- **How bright.** At .42 the city at 22.5 h (s03) read like an overcast day: the keep's face came out near
  grey-white. At .2 with the bluer tint, the facades facing the Moon are a muted blue-grey (keep face luma 52 vs 45
  with no Moon, 62 at .42; whole frame 36.5 vs 32.4). Lit windows and lamps stay the brightest things on the walls,
  and walls facing away stay dark blue.
- **No shadow map by moonlight.** The sun's shadows fade out as the Moon takes the key (`shadow_opacity` = 1 − w) and
  switch off at w > .9. At ultra a night shadow pass multiplied the s03 night frame wall time by ~5 (4 splits, 360 m,
  8192, filter 4). One 80 m split cost ~3x, and a 50 m split with the low filter still cost +23 %. The budget was
  +5 %. The moonlight's only shadow is the drifting cloud deck: `mv_cloud_shadow` projects along the Moon while
  `mv_sun_dir` is under the horizon (by day it is unchanged). Side effect: street canyons and the ground under eaves
  facing the Moon are moonlit too.
- **Water** (`render/water.gdshader`): the Moon's glint and path on the water (`pow(R·moon, 900)` × 7 +
  `pow(90)` × .35, × `moon_k` × cloud transmission).
- **Cost.** Night frame, in-process A/B (the Moon off and on, alternating every 24 frames in one take, wall time
  per frame): s03 +0.8 % (median), `moon_cloud_deck` +0.3 %. No shadow pass. In the shaders, the disc is drawn
  only within 1.3 radii of the Moon. The halo, star fade, silver lining and moon glint cost a few ALU ops per pixel,
  and the cloud shadow adds two texture fetches per lit pixel at night.

Tests: `tests/test_sky.gd`: the Moon up at 1 h with the key from its side, cool and faint, no shadow map; at the
story night on the web's `MOON_DIR`; set by 5 h; none at noon (key = sun); the eclipse Moon by the sun with no night
Moon, and back on its path afterwards. `tests/test_story_ep2.gd` checks the search runs under it (`moon_k` > .5).

## Fog

- `fog_d` = web `fogDensity` (0.37 / km) × (.74 + overcast × 1.04 + rain × 1.45) × the look's fog, colour as the
  web's `mvFogCam` (overcast, dark and haze lerps). The environment's exponential fog is `fog_d` × 2.2 (the web's
  aerial perspective folded in). The look shaders draw the same fog with the web's near fade (`mv_fog` = key
  direction + `fog_d`; `render/look.gdshaderinc` `mv_air`, look.md "The air"): no haze in the first 15 m, the
  environment's curve again past 100 m. Every material that does not write `FOG` keeps the environment's fog.
- `mv_fog_clip` = the water mirror's clip height (`systems/water/mirror.gd` level − `CLIP_FOG_DEPTH`): a material
  that writes `FOG` skips the mirror environment's clip fog, so `mv_air` draws it there itself.

## `--hour=h`

`--hour=h` holds the journey clock at h for the whole run (captures, e.g.
`tools/shot.sh name 200 --nosave --hour=23 --at=-455,17,150 --cam-pitch=0.4`). Without the hold, the weather system
puts the save's clock (`playTime` + `journey_sun_offset`) back on its first frame and the flag did nothing.

## Missing

- ~~The night has no Moon in the sky~~: done (see "The Moon"). Still missing: the Moon has no phase cycle (a fixed
  gibbous), its face does not turn through the night, and the cloud shadows on the ground (`mv_cloud_shadow`) follow
  the sun only, so moonlight has none.
- The night sky itself (zenith, horizon) keeps its own tuning. It is not the web palette's night column.
