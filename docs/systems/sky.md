# sky

`systems/sky/sky.gd` with `render/sky.gdshader`. The sun, the day clock, light, fog, grades and the dome are described
in [look.md](look.md). This page covers the cloud colour through the day and the `--hour` capture flag.

## Cloud colour through the day

The dome's cloud trace (`render/sky.gdshader` `trace_cloud`, ported from web `cloudVolume.js` `traceCloud`) mixes two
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
- **Night key:** lit `0x46556a`, shade `0x151c29`, both at gain 1. These are a blue-grey in the web night key's hue.
  The web's own night key (`0x34447e` / `0x0e1430`) was made for a sky about 10x darker than this one and showed
  here as vivid indigo blots. With these values the moonlit crowns sit a little above the night zenith's luminance
  and the bellies below it. The stars show in the gaps and fade behind the clouds.
- At sun height ≥ .30 with `night` = 0 the colours are exactly the old ones: lit 1.25 white, shade `0x8faed1`.
- The shader still dims by night, so `cloud_lit` / `cloud_sh` go in divided by `mix(1, NIGHT_DIM, night)`. Neither
  shader changed. The weather system's cloud veil (`systems/weather/cloud_veil.gdshader`) copies the two uniforms
  and applies the same dim, so clouds in front of the land match the dome.
- Cost: the uniforms are set only when v or `night` changes. Steady day or night costs 0.08 µs per frame, against
  0.14 µs for the two unconditional sets before. During the dawn and dusk transitions it costs 0.84 µs per frame.
  GPU cost is unchanged.

Tests: `tests/test_sky.gd` (key positions, day unchanged, warm sunset, night blue-grey above and below the zenith).

## `--hour=h`

`--hour=h` holds the journey clock at h for the whole run (captures, e.g.
`tools/shot.sh name 200 --nosave --hour=23 --at=-455,17,150 --cam-pitch=0.4`). Without the hold, the weather system
puts the save's clock (`playTime` + `journey_sun_offset`) back on its first frame and the flag did nothing.

## Missing

- The night has no Moon in the sky. The crowns take their light from the sun's direction, clamped above the horizon.
  A Moon disc and moon-side rims would be the next step.
- The night sky itself (zenith, horizon) keeps its own tuning. It is not the web palette's night column.
