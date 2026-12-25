# sky

`systems/sky/sky.gd` with `render/sky.gdshader`: the sun, the day clock, the light, the dome, the clouds, the night. The
light on the land, the fog in the look shaders and the grades are described in [look.md](look.md); what decides the
weather, the shadows and beams of the clouds and the rain in [weather.md](weather.md).

## The day's colours

`systems/sky/day_keys.gd` holds one table: ten rows of colours (the dome's five, the clouds' five) and two of light (the
sun's and the shade's tint), each keyed by the height of the sun. `sky.gd` reads it every frame, so nothing depends on the
hour itself: morning and evening are the same colours in the other order.

| Sun height (sine) | .30 | .17 | .06 | −.03 | −.11 | −.19 |
| --- | --- | --- | --- | --- | --- | --- |
| Hour, evening / morning | 15.6 / 8.4 | 16.6 / 7.4 | 17.5 / 6.5 | 18.2 / 5.8 | 18.9 / 5.1 | 19.6 / 4.4 |
| | day | gold | sunset | afterglow | last light | night |

The colours were picked as display colours and turned into scene light through the game's own tone curve and the grade of
that hour. To change one, do the same: a linear value typed in by eye comes out another colour.

**The dome** (`mv_dome`, `render/look.gdshaderinc`) is a function, not a picture, so the land's far air, the water and the
haze on the clouds all ask it for the sky's colour in their direction. By day it runs from `mv_hor` at the skyline to
`mv_zen` overhead. As the sun sinks (`DayKeys.evening`, all of it from .17 down) a second dome takes over that spreads
from the place where the sun goes down: gold round it (`low_sun`), coral round that (`high_sun`), violet along the rest of
the skyline (`low_away`) under a rosy belt (`high_away`), azure overhead (`zen`). Those colours are blended as square
roots, which is near how the eye blends them: mixed as light, gold and violet turn muddy where they meet.

**The clouds** take `lit` on the crowns, `mid` on faces turned aside, `sh` in the shade, `belly` at the foot and `rim`
where the light shines through a thin edge. A grey deck drains them to slate (`GREY_CLOUD`, `SLATE`), rain darkens them
(`WET_CLOUD`), the eclipse dims them (`ECLIPSE_DIM`). No cloud is brighter than `CLOUD_WHITE` (5.9), just under the day's
bloom threshold (6.0): the sun, glints and lamps bloom, a white cloud never does.

**The light.** The key never falls flatter than `KEY_LOW` (.19): shadows five times as long as a thing is high. The `sun`
and `fill` rows turn it gold, then coral, over a violet shade.

## Clouds

Fair-weather cumulus: masses 1 to 3 km wide some 5 km apart, with small puffs between them and giants all round the
horizon. The layer's foot hangs at 320 m and its crowns reach up to 700 m over that; on a grey day it is a deck at 210 m,
150 m deep (`cloud_deck`, `cloud_depth`; globals `mv_cloud.y`, `mv_cloud_depth`). The broom's ceiling (1250 m) is over
both, and the high peaks stand in them.

### One solid

`systems/weather/cloud_density.gdshaderinc` is the only description of the clouds. The view, their shadows on the land and
the sunbeams all ask it, so a shadow lies where its cloud stands. `cloud_body(p)` is about how many metres `p` lies inside
a cloud, below 0 the way to the nearest one:

1. **The heads** (`cloud_solid.png`, a volume: 12 km a tile, 720 m high, 31 m fine). A tower is a pile of round heads: a
   broad trunk, a head on top, smaller ones going round it like a stair. The volume holds the distance to their surface,
   how much of the sky each place sees, and how large the lobes may grow there. The weather's threshold (`cloud_shape.x`) is
   an offset to that distance: a brighter sky wears every head away by some metres, a duller one lets them grow into one
   another.
2. **The deck** (`cloud_plan.png`, a height field). From cover .35 low lumps fill the gaps between the towers; by .8 they
   have closed to a sheet. An eye under a closed sheet sees nothing of the heads, and they are not read then
   (`cloud_piles`).
3. **The dry hollows** (`cloud_hollow`). No cloud forms over the City of Magic's plateau, snow or cool water while the
   weather is fair: cones of clear air that widen upward, so the clouds round them step down toward the gap. A wet front
   closes them.
4. **The foot** cuts all of it off flat and curves up toward a cloud's edge. Broad bags hang from it (`cloud_bag`): a lit
   flank toward the sun, a dark heart, a thin pale rim, so a cloud seen from below has a shape too.
5. **The cauliflower** (`cloud_billow.png`, 96³ over 740 m): lobes 148, 67 and 32 m across, the small ones on the crests of
   the greater, so the creases stay clean. A great head grows great lobes, a small one small, and none so large that it would
   cut the neck its head hangs on by. A crease cuts 22 m deep at most, for a head of 85 m: under it the head is whole. These
   two rules keep the sky free of crumbs that come loose. Within 3 km a second, finer set shows, down to 7 m.

Beyond 4.5 km the clouds lie lower the farther off they are (`cloud_low`), so the field ends in long flat banks over the
skyline instead of at a wall.

`tools/look/gen-clouds.py` makes the maps from one layout of masses; plan and solid must come from the same run.

### The picture

The clouds are not drawn by the dome but into a picture of their own at a share of the view's resolution
(`systems/weather/cloud_view.gd`), once a frame, ahead of the view. It holds light, sky, distance and cover instead of
colours (`cloud_trace.gdshaderinc`). The dome lays it over the open sky, `cloud_veil.gdshader` over whatever stands behind
the clouds; both turn it into colour at full resolution (`cloud_look.gdshaderinc`). So there is one march and no seam.

- **The walk.** The solid knows how far off its surface is, so a ray crosses open sky in a few long steps and shortens them
  as it comes near. The surface is found between two steps by root finding, not by adding up density. This is what keeps
  out the old faults: layer lines and dashes come from steps on common heights, a seam at eye level from two passes, popping
  from a step count that changes, stripes from a light sample that jumps between rows. A crown's edge is one pixel wide;
  the feet and a grey deck fray over some twenty metres, and a ray that only brushes them sees them half. A ray along the
  underside of a deck brushes it again and again: the deepest of these counts, and its light, or ragged lines show there.
  The distance must not jump anywhere, not even far outside the lobes' reach, or a thin ring shows round every cloud.
- **The light** has two parts, and the painter's ramp (`cloud_colour`: foot, shade, turn, crown, rim) works on both.
  *The sun:* the way the heads and their lobes face, how free the way to the sun is, and how deep in a crease the point lies.
  The farther off, the less the lobes count: a far tower is one lit side and one in shade, not a heap of beads. The way is
  felt with six taps that double their distance (16 to 512 m) and widen with it, so a great head throws one soft-edged shade
  on its neighbours and the shade itself stays calm. *The sky:* what the volume says of the place, less on the undersides
  and in creases. The foot sees the bright skyline instead, and a low sun glows in under the edge that is turned to it.
  Against the light, thin edges shine.
- **Over time** (`cloud_keep.gdshader`; off in Compatibility). A frame sends rays through one pixel of
  each 3 × 3 block and takes the other eight from the last picture, from where that piece of cloud stood in it: the
  distance is known, so the camera's way and the wind can be undone. The faster it moves on the screen, the closer the
  carried pixel must keep to the rays round it. Cloud within some 200 m changes with every metre flown: there the gaps are
  filled from this frame's rays alone. What comes into view, and all of it after a cut or a jump of the clock, is traced at
  once. A shader reads one picture while it writes the other; `mv_cloud_flow.z` says which is the newer.
- **Inside a cloud** the ray adds up mist instead: a white-out within some 45 m of the rim, thinner farther in, with wisps
  drifting through it, so that a rider soon sees the land below and the way out. Past some 400 m of cloud nothing shows. A
  wall closer than 90 m turns into that mist by degrees, so crossing it has no edge.

### Giants on the horizon

Real towers seen from afar need tens of kilometres. `cloud_banks.gd` draws the same kind of solid, with a volume and metres
of its own (`cloud_banks.png`), onto a cylinder round the island, a panorama. It is drawn whole once and after a jump of the
clock, else one of 96 strips a frame while the light or the weather moves. The dome shows it behind the clouds. A closed
deck hides it.

### Grey days

Under a deck the foot hangs in long rolls across the wind (`cloud_roll`): slate where they hang thick, pale along the
seams between them. The skyline under it is lighter than the deck (`GREY_HOR`), and the far deck melts into that. Showers
hang from its thick cores as grey curtains, down to the land where a front really rains. Rain closes the last gaps.

### Cost

The march is the one dear part. Its picture has half the view's width and height, and a frame sends rays through a ninth of
that: one ray for thirty-six pixels of the screen (blocks of 2 × 2 cost 0.5-0.9 ms more and look the same, also on the move). Everything is traced at once only after a cut or a jump of the clock, and in
Compatibility, which has no second picture to take from. An open sky is a few long steps; dearest is a view along the
underside of a grey deck. The dome and the veil read finished pictures, the giants' panorama draws one strip of 96 a frame.
`tools/perf/run.sh` compares two states of a view in pairs of frames.

## The night

By night the Moon is the key light, and the land has a lit side, a shaded side and shadows.

- **Path.** `moon_dir` = `(cos a, MOON_ARC sin a, MOON_TILT)` normalised, `a` = the sun's day angle + π + `MOON_LEAD`
  (.40): a low arc that culminates about 32° up in the south-south-east. It runs 1.5 h ahead of the point opposite the sun,
  like a waxing gibbous: about 6° up at sunset, highest near 22.5 h, set by 4.5 h. At episode two's story night (angle 4.2,
  about 22 h) it stands where the web's moon billboard stood. In an eclipse the same Moon stands by the sun instead
  (`set_eclipse`), and it jumps back to its path in daylight, where nobody sees it.
- **`moon_k`** (0..1, `info.moon`, `mv_moon_k()` in shaders) = `night` × how far it is over the horizon; 0 in an eclipse.
- **Moonlight.** The one `DirectionalLight3D` is the sun by day and the Moon by night. The two hand over by weight in the
  late dusk, while both are weak; the shadows fade out and in again as the key swings over. Full moonlight is
  `MOON_INTENSITY` (.55; the sun has 3.45) in a cool `MOON_TINT`, less low in the sky and under cloud.
- **Its shadows** come from one square map of 90 m (`MOON_SHADOW_M`), a sixth of what the day's four cost. Beyond that the
  clouds' shadows, surveyed along the moonlight, are what moves over the land.
- **The eye.** Out of doors dim things lose their hue and turn teal (`night_eye`, `render/post.gdshader`). In a lamplit
  room they keep it.
- **The sky.** Stars of three sizes with their own colours, a Milky Way over the dome, a halo round the Moon that puts out
  the stars near it. The disc is a fixed gibbous phase with its seas, 2.4° across.
- **Lamps** throw pools of warm light on the paving and up the walls (`render/lamps.gdshaderinc`,
  `systems/world/lamps.gd`).

## Fog

- `fog_d` = .37 / km × (.74 + overcast × .85 + rain × 1.23) × the look's fog × the land's own air (`R.breath.x` of
  `systems/regions`, 1 outside the regions; its `yzw` tint the haze colour, and a land with thicker air keeps more of its fog
  on a clear day: `mv_paint.x` × (1 − .9 × (`breath.x` − 1))). The environment's exponential fog is
  `fog_d` × 2.2; the look shaders draw the same fog with a near fade (`mv_fog` = key direction + `fog_d`,
  `mv_air` in `render/look.gdshaderinc`, look.md "The air"). Every material that does not write `FOG` keeps the
  environment's fog.
- `mv_fog_clip` = the water mirror's clip height (`systems/water/mirror.gd`): a material that writes `FOG` skips the mirror
  environment's clip fog, so `mv_air` draws it there itself.
- `mv_paint` = the clear painted air: x = the look's `paint` × (1 − overcast) × (1 − dark), yzw = the haze colour, the
  dome's skyline a little more saturated and darker (`PAINT_SAT`, `PAINT_V`).
- In the low sun the far land takes the dome's own colour in its direction and a breath of the violet across from the sun,
  so ridges part from one another and the last one meets the sky.

## `--hour=h`

`--hour=h` holds the journey clock at h for the whole run (captures, e.g.
`tools/shot.sh name 200 --nosave --hour=23 --at=-455,17,150 --cam-pitch=0.4`). Without the hold the weather system puts the
save's clock back on its first frame.

## Tests

`tests/test_sky.gd`: every row of the day has a colour for every key and no jump; the crowns, the shade and the bloom
threshold at noon, sunset and night; the layer's heights against the broom's ceiling; the picture's size, turns and way
back into the last one; the Moon's path, key and shadow map; the eclipse. `tests/test_weather.gd`: the survey and the veil.

## Missing

- The Moon has no phase cycle, and its face does not turn through the night.

## Covered views

The world viewport is suspended during boot, idle title and full-screen menus on every
platform. Confirming a journey schedules one covered world draw while the loading line
is still visible, so first-use shader preparation can happen before the fade. The journal keeps the last image behind its paper. The root UI and
training stage continue to draw independently. The rider and landscape reflections
and the water sky probe also stop while their host is suspended. Leaving the menu
restores the world on the same mode change, including a return to a conversation.

## Scene resolution on Web and Android

The shared scaler in `web_resolution.gd` measures wall time in 1.25 s windows during play and
dialogue. Discount the worst frame when there are at least eight samples. Two overloaded windows
step down only the 3D viewport. Recovery is slower and a failed climb backs off. A 30 Hz cap can
still recover. Picking Android's 60 Hz option changes the target without touching physics.

Touch devices check the response to a smaller scene. If two steps reduce the number of pixels
substantially and frame time stays within 4%, restore the old size. Wait for a different load before
testing again. This also handles a fixed refresh rate below the requested one. The browser canvas,
the Android window, HUD and pointer transforms keep their size. The native ceiling comes from
`Handheld.render_size`. The Web budget comes from the actual browser drawing buffer.

## Scene resolution on the desktop

`systems/sky/frame_governor.gd` gives up pixels of the 3D view before frames are lost; the HUD, the text and the pointer
keep the window's full resolution. It is fed with the time between two frames of play (the engine reads no GPU times on
Metal) and judges the mean of 0.6 s, without its longest frame.

- Two looks over 18.1 ms: one step down, as far as the time asks for (x 0.82 to 0.94 a side, never under 1280x720).
- 5 s at or under 17.3 ms: one step up (x 1.09). If that costs the frame rate it is taken back and the next try waits
  twice as long, 90 s at most.
- Two steps down that bring nothing (the processor or the display is the narrow place): the detail comes back and stays.
- A window larger than 1080p starts with 1080p's pixels and climbs from there. A stall, a menu, a scene or a window
  behind another one starts the count afresh.

`render/upscale.gdshader` brings the picture back to the window: a cubic over the twelve nearest pixels whose kernel lies
along the edge it finds there (the gradient tensor of the four nearest pixels), held within the four nearest pixels'
range. At full size it passes the picture through. `--view-scale=0.77` fixes a scale for captures and probes, which
otherwise always draw the size they ask for.

Settings (desktop, video page): `adaptive` switches the governor, `cap60` caps the frame rate at 60 or at a whole part of
the screen's own rate (`MvSettings.steady_rate`: 120 Hz 60, 144 Hz 72). `tests/test_web_resolution.gd` runs the governor
against machines of a given strength.

## Portrait camera

The HDR camera reuses eligible head positions on narrow lenses. Explicit camera attributes take precedence.
The [review](atelier.md) gives focus distances and quality gates.
