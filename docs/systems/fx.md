# fx

Port of the web spell effects (`src/fx/fx.js`, `recipes.js`, `particles.js`, `atlas.js`, `kit.js`, `shapes.js`,
`decals.js`, `circles.js`, `bolts.js`, `ribbons.js`, `lights.js`; the fire look of `src/elements/flames.js`). The
numbers come over from the web: recipe counts, sizes, speeds, lives, colours, intensities, the colour curve and the
additive / soft split. The structure is Godot's own. Files: `systems/fx/fx.gd` (API, burst player, emitters, shake),
`specs.gd` (particle specs), `recipes.gd` (bursts and emitters as step lists), `parts.gd` (GPUParticles3D pools),
`ground.gd` + `tex.gd` (decals and their generated textures), `ribbons.gd` (bolts, trails, beams), `shapes.gd`,
`flames.gd`, `lights.gd`, the shaders `fx_*.gdshader`, `demo.gd` (capture batch), `tests/test_fx.gd`.

## API (other systems)

`var F = G.sys("fx")`, null-safe like the web's `G.fx?.`. Colours are a `Color`, an int hex (`0xffa040`) or an
element name (`"fire"`, `"thunder"` …). Every handle stays safe to use after `remove()`.

- **`F.burst(name, at, o)`**, o: `scale`, `color`, `color2`, `dir`, `normal`, `power` (0.25–3), `radius`, `count`,
  `grounded`. Names: `explosion explosion_big crater hit_fire hit_water hit_ice hit_wind hit_thunder hit_earth hit_sun
  hit_moon hit_dark splash crown steam shatter_ice shatter_rock charge_done summon clash clash_big dust dust_ring spark
  leaves petals feathers purify ignite extinguish embers wood_break magic_circle debris smoke snow land jump dash
  pickup heal levelup`. An unknown name makes a small puff and warns once.
- **`F.emitter(name, o)`** → handle `pos`, `rate`, `active`, `stop()` (live particles finish), `remove()`. o: `pos`,
  `radius`, `height`, `rate`, `color`, `el` (tornado: `fire thunder ice water`, else wind). Names: `charge flames smoke
  steam rain hail sparks drips frost tornado meteor_trail motes bubble embers`. Unknown names give an inert handle.
- **`F.flames(max)`** → `set_cell(i, pos, size, strength, layer = -1, aspect = 0)` (strength 0 hides the cell; with
  `layer` 0 back / 1 middle / 2 front and `aspect` = height / width it is the web's `tongue(w, h, heat, layer)`: width
  = size, height = size × aspect, heat = strength; without them the layer comes from the seed and the height from the
  strength), `count`, `remove()`. A handle dies with `F.clear()`: holders check `removed` and take a new one.
- **`F.ring(pos, o)`** radius, color, dur 0.5, delay, width. **`F.sigil(pos, o)`** → `pos`, `remove()` (radius,
  color or `el`, dur, 0 = held).
- **`F.decal(o)`** → `pos`, `radius`, `alpha`, `color` settable, `remove(fade = 0.4)`. o: pos, radius, color,
  color2, alpha, fade_in, style `puddle charged icesheet frost mud lava steam scorch char disc`.
- **`F.mark(x, z, r, kind, s = 1)`** / **`F.unmark(x, z, r)`**: pooled ground marks (`scorch char frost mud wet
  crack`), capped at clamp(96 × flora_density, 40, 128), oldest recycled; a new mark closer than half
  a radius to an old one of the same kind merges into it. The lasting burn / wet / frost of the land (fire's scorched
  grass, destruction's scorch stars, wet and frosted ground) no longer comes here: it is the mark map of
  `systems/marks` (`docs/systems/marks.md`), which also draws the web's frost bloom and wind wake shapes (fx layer 20).
  Bursts' short-lived marks (`mark@g` steps) stay decals.
- **`F.bolt(from, to, o)`** color, width, dur 0.25, branches, `ground_radius` (forks crawling over the ground),
  `impact` (false: no flash / sparks / light at the end).
- **`F.beam(o)`** → `set_ends(a, b)`, `width`, `color`, `intensity`, `remove()`. **`F.trail(o)`** → `push(p)`,
  `stop()`, `remove()`.
- **`F.flash(pos, color, energy = 4, dur = 0.25, range = 12)`** (Godot energy) and **`F.flash_cd(pos, color,
  candela = 40, dur = 0.25, range = 12)`** (web candela: the web's flash budget, below) share 4 live flashes (web
  MAX_FLASH): a new one takes the dimmest, and is dropped if all four are brighter. **`F.light(pos, color, energy,
  range)`** → `pos`, `energy`, `color`, `remove()` (12 held, decay 1.2).
- **Flash budget** (web budgetCandela, `systems/fx/lights.gd`): I ≤ 30 cd stays, above it 30 + 25 ln(1 + (I − 30)/30);
  reach = min(range, 6 + 3.2 √I); decay 2; energy = budget / π. Recipe `light` steps are in web candela (explosion 160,
  crater 260, clash 90 …). Burst steps may carry flags after `@`: `g` grounded, `t` only for thermal bursts (no colour
  or the fire colour: the web's thermalBlast, no core / glow / star / fireball / dome), `n` only for the others.
  The thermal explosions are the web's thermalBlast: a `bloom` step (flame cards, below; radius 1.42 × scale, the big
  one × 2.1), its smoke fired by `later` at the web's delay (`bloom_smoke`: 2 puffs, 4 for the big one, born 0.9 R up,
  rising 1.4–2 R/s to a stop), `ex_embers` / `ex_sparks` (web exEmbers / exSparks, at the caller's scale, not the
  blast's), a dust ring, a 0.28 s shock ring and a scorch. Their ground fire is the caller's (spells: `elements.apply`
  fire r 7 + the 火环 ring of 12, as the web).
- **`F.sky_flash(color, k = 0.15)`** tints the sky (`sky.flash`) and the screen. **`F.shake(amount, dur = 0.3)`**:
  trauma model on `G.sys("camera").shake`, scaled by the save setting `shake` (bool or 0..1).
- **`F.shape(o)`** kind `sphere dome cone column ring disc fireball`, pos, radius, height, color, alpha, life (0 =
  held), grow, spin → `pos`, `radius`, `height`, `alpha`, `color`, `node`, `remove(fade = 0.3)`.
- `F.element_color(el)`, `F.clear()`, `F.stats()` → `bursts emitters decals marks sigils rings lights shapes flames
  beams segments particles_live particle_nodes particle_busy particle_held particle_fires decal_nodes shake`.
- `F.step(dt)` advances everything (`_process` calls it; tests call it to run time forward).

## How it works

- **Particles.** One pool of `GPUParticles3D` per spec (6 one-shot nodes, 24 continuous). A burst takes an idle node
  (or the oldest), sets its transform (aim + scale), count (`amount_ratio`) and tint, and restarts it. Process shader
  `fx_particles.gdshader`: world-space particles, spawn shapes (ball, ring, disc, column, shell), cone, outward bias,
  gravity, drag, wind (`mv_wind`), turbulence, swirl, pull, spin, size growth, colour → end colour along age^cc.
  Draw shader `fx_sprite.gdshader`: the web atlas's 22 sprites drawn analytically (no textures), soft against the
  ground, premultiplied. As in the web's `fxOut`, the additive share is light (tint × I, I above 2 soft-compressed,
  quads that fill much of the screen dimmed), and the soft share is the tint lit by the sky with I as its opacity.
  Counts scale with `G.quality` (flora_density, clamped 0.4–1.3) and with distance; bursts past 140 m × reach skip
  their particles, and emitters past that stop emitting.
- **Ground.** Godot `Decal`s projected straight down, so rings, rune circles, puddles, lava and scorch drape over
  slopes, steps and grass. Textures are generated once per style (FastNoiseLite cells, ridges, fbm) with emission
  premultiplied by coverage, and fall to zero before the square's edge. Decals skip render layer 20 (`FX_LAYER`, every
  fx mesh is on it): a decal on a premultiplied particle quad would light the whole quad.
- **Ribbons.** One MultiMesh of 1536 camera-facing capsule segments (bolts, arcs, trails); the web `bolts.js`
  zig-zag, branches and ground forks. Beams are their own meshes with instance uniforms.
- **Shapes.** Additive meshes with a rising billow noise that erodes them over life: domes read as pushed air, the
  `fireball` kind is a painted hot core (gold heart, orange body, red rim) that burns out from the rim.
- **Flames.** One MultiMesh card per tongue, the web's anime fire: a teardrop eaten by two octaves of rising noise into
  two or three tips, dark-red edge, orange body, golden heart under the bloom threshold, three depth layers (by seed,
  or set per tongue), tips leaning downwind. Ground fire (`systems/elements/ground_fire.gd`) draws the web's
  emitGround tongues: per cell a middle tongue (2.3 × the cell size tall, .56 as wide; 2.6 far or low) and, within 75 m
  (45 low), a hot front one (1.05 × 1.65), both at jittered spots in the cell; per 6 m heat patch of 1.5+ (3+ low)
  within 160 m a dim back tongue 2.6–5.2 m tall. Still missing from the web's ground fire: the patch's firelight glow
  card, its looping smoke columns and embers.
- **Blooms** (`flames.gd bloom(pos, normal, R, big)`, web elements/flames.js burst + emitTimed): three fat tongues
  (R × 2.3 by 2.7, 1.75 by 2.3, 1.2 by 1.7; the third not on low) rise out of the blast and 8 (big) / 5 (3 low)
  tongues lick out round it, on their own 48-slot handle. Each rises on the web's decelerating curve (travel = D (1 −
  (1 − a)²) / 2, D = .72 big / .52), grows in the first 16 % of its life, shrinks to 28 % and cools 85 % over the second
  half; the longest lasts D × 1.45 (1.04 s big). The web's impact trails (ballistic fire streaks, .28–.49 s) are not
  ported.

## Notes for callers

- Burst `radius` widens ring-like steps (dust rings, crowns, ripples, runes). `dir` aims directional steps (wind
  streaks); `hit_*` bursts in the air face back along `dir`.
- Ground decals also tint her and the foes when they stand in them: the terrain shares layer 1 with everything. Once
  the world puts the terrain on its own layer, set `G.sys("fx").ground.decal_mask` to that layer.
- Captures: `tools/shot.sh fx 99999 -- --fx-demo --size=1280x720 --fx-at=48,-10 [--fx-only=a,b] [--fx-wait=s]`
  writes `.tmp/fx/<shot>.png` (day, then night at 22:00). 48,-10 from "home" is open grass east of the village.

## Still missing

- Flame cells have no embers or smoke of their own (use the `embers` / `smoke` emitters over a fire).
- Decal textures are generated on first use of a style (a small hitch the first time).
- No screen-space heat haze or distortion.
- The web's per-pool HDR soft clip for additive light (`uAddGain` / `uAddGamma`) runs through the global post curve
  here instead.
