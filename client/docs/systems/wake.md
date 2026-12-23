# wake: the broom's wake memory

`systems/wake/wake.gd` (`G.sys("wake")`) ports what a low broom pass leaves behind on the web
(`src/world/flora/wake-field.js` MeadowWakeField, the cross sections of `src/world/broom-air-trail.js`, driven as
`src/world/flora/slipstream.js` drives them):

- over the meadow, the blades along her track are combed flat in the direction of travel and fan outward toward the
  edges, then rise again over 18-40 s; laid blades take the mown-stripe tone (`laidTone`);
- the meadow's flower sprays lose rays from the middle of the track (more on a faster pass, more on the outside of a
  turn) and grow them back over 70-120 s;
- over water, the track holds two things the water draws (`docs/systems/water.md`): how fresh the foam is, a churned core
  right under the brush and the surface torn where the vortex pair sweeps over it, fading as e^(-age / 9 s); and the
  print of the air she drags along, which breaks the mirror into fine ripples running out to both sides and is gone in
  2.6 to 5 s. Foam wants her within 2.4 m of the water, the print shows from the whole height of a pass.

Look only: nothing in gameplay reads it.

## Short impulses

`gust(at, radius, power, flow)` writes local pressure in this same field. The wolf's warning and
the stag's charge comb a strip in the direction of their committed runs. A ground slam bends it
outward. These short impulses rise again over 2.5 seconds, never lift petals or foam and never
overwrite the longer wake of a real flight. They skip water and distant ground below an air fight.

## The air trail and the stamp

Every physics tick of a pass under 6 m, `systems/player/broom.gd` emits `broom:wake`; the wake system reads her
position and velocity and records a cross section of the air her brush displaces (web `BroomAirTrail.record`): 0.8 m
behind her, every 1.2 + 1.1 drive m (or 0.16 s), while drive = `Broom.wake_drive(speed)` ≥ 0.025 and her height over
the ground or water ≤ 5 m; a jump of 14 m starts a new trail. A section over ground more than 1.8 m below her floor (a
roof, a bridge deck) is bare and stamps nothing; over water it is wet. Its strength gusts with
1 + 0.09 sin(7.3 t + 1.7 sin 2.9 t) + 0.05 sin(17.1 t); its turn is 0.45 × yaw rate / 1.05 + 0.55 × (−sin bank / 0.72).

Each new section stamps the stretch from the section before (when both are wet or both dry, < 0.4 s and < 9 m apart)
or from 1.4 m behind it (web `MeadowWakeField.sweep`, numbers unchanged):

| | |
|---|---|
| force | min(1.2, drive × (1 − smoothstep(0.8, 6.5, height)) × gust) |
| core half-width W | 1.45 + 3.3 force m; the pair shifted turn × (0.45 + 1.25 force) m to the outside |
| pressure | force × bank × (0.74 e^−q + 0.26 e^−q/5.3) × 1.3, q = (lateral / (0.62 W (1 + 0.25 outer)))², bank = 1 + 0.42 outer |
| laid | max(left of the old, 0.96 × pressure); lasts 18 + 22 force s (fades from 12 % of it) |
| lean | combed along the travel in the middle, fanned out to the sides (fan = lateral / 0.35 W) |
| petals | 1 − e^(−(force / 0.55)^1.6) × the bell (0.55 W) × tufts (`wakePatch`); back over 70 + 50 force s |
| foam (water) | max(core, torn) × (1 − smoothstep(1.25, 2.4, height)): core = (1 − smoothstep(0.2 r, r, lateral)) × min(1, 1.35 force), r = (0.9 + 1.7 force) × a wandering 0.36-1.08; torn = e^−ring² × 0.30 force × bank at 0.85 W |
| print (water) | laid = pressure, lean = half along the travel, whole outward (lateral / 0.5 W); lasts 2.6 + 2.4 min(1, force) s |

Each texel keeps the stronger of the stamps that reach it (max, not sum).

## Storage

As the web: world tiles of 8 × 8 texels (1 m; 1.5 m on low) from a fixed pool (640; 320 on low), ten floats a texel,
kept 125 s after their last stamp, so a track survives her flying off and coming back; the oldest tile gives way when
the pool is full. The GPU copy is a window of 256 texels (128 on low) round her last section, addressed toroidally
(texel = world texel mod N, sampled with repeat): moving the window only encodes the tiles that enter it.

The web re-encodes every live tile four times a second as it fades. In GDScript that would cost a frame's worth of main
thread per second, so the client writes each texel once, when it is stamped, with the time and length of its fade, and
the shaders work out what is left:

| global | |
|---|---|
| `mv_wake` | RGBA8, linear: r, g lean (signed, 128 = 0), b laid, a petals stripped (land) or foam (water), as stamped |
| `mv_wake_t` | RGBA8, nearest: r laid time, b petal / foam time (0.5 s steps, mod 128 s), g laid fade length (0.25 s steps), a petal fade length (0.5 s steps; 0 = the foam's law) |
| `mv_wake_rect` | window x0, z0 (m), span (m; 0 = nothing to read: the shaders skip the texture reads), texel (m) |
| `mv_wake_info` | x the wake clock mod 128 s, y the water's foam lattice (m) |

A window slot is cleared once every texel in it has faded (at most 120 s after its stamp), before any time code can
wrap. `render/wake.gdshaderinc`: `mv_wake_read(xz, foam)` (lean, laid, petals or foam), `mv_wake_foam(xz)` (the water's
read), `mv_wake_laid_tone(col, lay, from_eye)` (web `laidTone`).

## Who reads it

- **Grass** (`render/grass.gdshader`, web `gBend` / `vGCol`): bend += lean × 1.55, flat_k = max(flat_k, laid × 0.94);
  the blade colour mixes to `laidTone` by smoothstep(0.04, 0.6, laid): blades lying away from the eye lighter and
  silvered, toward it darker and greener, across the view in between.
- **Flower sprays** (the same shader's flower rings, web `meadowFlowers.js`): the same bend; height × (1 − 0.68 flat_k)
  (blasts flatten them too now, as on the web); each ray shrinks into the head when the petals taken pass its rank
  (0.045 + 0.91 fract(rank + 0.97 tile)), so the same rays come back first as the patch regrows.
- **Water** (`render/water.gdshader`): the print as `mv_wake_read` (lean and laid: ripples and a duller mirror), the foam's
  freshness as `mv_wake_foam`: the map read on a world lattice of 1.6 / 1.9 / 2.2 m (high / med / low) and blended between
  its points, so the churn comes and goes and her reflection under the brush stays clear. Water-only stamps reach the map
  every 0.06 s while the brush presses the water, else every 0.25 s.

## Cost

- CPU: a section every 0.08-0.16 s; its stamp visits the box round the stretch (≤ ~700 texels at a boost, most rejected
  by one dot product) and encodes the texels it changes; a window move encodes the entering tiles. No per-frame work
  while she walks; nothing at all with no memory left.
- Uploads: two 256² RGBA8 maps (256 KB each; 64 KB on low) at most 20 times a second while she stamps the meadow, 4-8
  times over water, nothing otherwise.
- GPU: with anything laid in the window, two texture reads per grass and flower vertex (one where nothing was laid)
  and five to ten per water pixel; none while `mv_wake_rect.z` is 0. Measured with the perf kit's `wake`
  part (a 40 m pass laid through the view, its clock held), 3 interleaved on/off pairs per view, own-process GPU ms:

  | tier | meadow on / off | water on / off |
  |---|---|---|
  | high | 20.54 / 20.88 | 28.56 / 28.76 |
  | low | 10.42 / 10.41 | 11.08 / 11.12 |

  All within the run's noise (pairs swing ±1.6 ms on high): no measurable cost.

## Verify

`tools/test.sh --only=test_wake`: a cruise lays the track (laid, combed, fanned, petals), nothing 12 m off it, the maps
decode to the memory (the shader's arithmetic in GDScript), the fades (20 s, 41 s, slots cleared), the window leaving
and coming back, nothing from 6 m up, foam on the sea (e^−1 after 9 s, gone after 45 s). Look: the sweep kit's
`fly_wake`, and a client-only meadow pass (`probe.sh … --probe-setups=…` with a `fly` row over the meadow, `--wake=off`
for the A/B frame).

## Not yet

- The flakes the wake tears loose (slipstream.js: petals and grass bits whirled up by the vortex pair, ≤ 800 on high).
- The laid swath ribbon on the ground (`wake-swath.js`): the terrain between the blades keeps its own tone.
- The survey is only "dry land above 0.55 m"; the grass shader keeps the blades off paths, banks and plots itself, but
  a stamp there still uses a tile.
- A wind cast lays nothing (as on the web: its gust bends the field for 3 s through the marks system's blasts).
