# fx

Port of the web spell effects (`src/fx/fx.js`, `recipes.js`, `particles.js`, `atlas.js`, `kit.js`, `shapes.js`,
`decals.js`, `circles.js`, `bolts.js`, `ribbons.js`, `lights.js`; the fire look of `src/elements/flames.js`). The
numbers come over from the web: recipe counts, sizes, speeds, lives, colours, intensities, the colour curve and the
additive / soft split. The structure is Godot's own. Files: `systems/fx/fx.gd` (API, burst player, emitters, shake),
`specs.gd` (particle specs), `recipes.gd` (bursts and emitters as step lists), `parts.gd` (GPUParticles3D pools),
`ground.gd` + `tex.gd` (decals and their generated textures), `ribbons.gd` (bolts, trails, beams), `shapes.gd`,
`flames.gd`, `hearth.gd` (placed fires), `lights.gd`, `circles.gd` (rune circles, the circles of a cast), the shaders
`fx_*.gdshader`, `demo.gd` (capture batch), `tests/test_fx.gd`.

## API (other systems)

`var F = G.sys("fx")`, null-safe like the web's `G.fx?.`. Colours are a `Color`, an int hex (`0xffa040`) or an
element name (`"fire"`, `"thunder"` …). Every handle stays safe to use after `remove()`.

- **`F.burst(name, at, o)`**, o: `scale`, `color`, `color2`, `dir`, `normal`, `power` (0.25–3), `radius`, `count`,
  `grounded`. Names: `explosion explosion_big crater hit_fire hit_water hit_ice hit_wind hit_thunder hit_earth hit_sun
  hit_moon hit_dark hit_charm splash wash damp crown steam shatter_ice shatter_rock charge_done summon find clash clash_big dust dust_ring spark
  leaves petals feathers purify ignite extinguish embers wood_break magic_circle debris smoke snow land jump dash
  pickup heal levelup sparkle_hang`. An unknown name makes a small puff and warns once.
- **`F.emitter(name, o)`** → handle `pos`, `rate`, `active`, `stop()` (live particles finish), `remove()`. o: `pos`,
  `radius`, `height`, `rate`, `color`, `el` (tornado: `fire thunder ice water`, else wind). Names: `charge flames smoke
  steam rain hail sparks drips frost tornado meteor_trail motes bubble embers`. Unknown names give an inert handle.
- **`F.flames(max)`** → `set_cell(i, pos, size, strength, layer = -1, aspect = 0)` (strength 0 hides the cell; with
  `layer` 0 back / 1 middle / 2 front and `aspect` = height / width it is the web's `tongue(w, h, heat, layer)`: width
  = size, height = size × aspect, heat = strength; without them the layer comes from the seed and the height from the
  strength), `set_loop(i, kind, pos, seed, heat, a, b, swirl)` (the web's looping cards, animated on the GPU: kind 10
  ember a = (spread, rise), 11 smoke a = (spread, rise, puff size), 12 glow a = (width, depth); b = (wind x, wind z,
  rate 1/s); a negative rate is the −phase of a card the CPU moves), `count`, `remove()`. Instances draw in slot order. A handle dies with `F.clear()`: holders check `removed` and take a new one.
- **Hearths** (`systems/fx/hearth.gd`, a Node3D, not an fx call): a placed fire for the story's props (camp fire, fire
  bowl, leaf pile, brazier, candles). `Hearth.new({size, heat, kind, light, range, color, smoke, embers, glow,
  ground})`, added under the prop at the fire's foot; it burns while visible in the tree, so the prop's own `visible` is
  its lit / unlit switch, and `heat` (0..1.2) shrinks and cools it (0 out). Options: `size` the flame height (m), `kind`
  `"fire"` or `"candle"` (two tongues on a wick, a small light), `light` the weight of its light ((8 + 20 x night) cd x
  it, as the ground fire's pickLights; 0 none), `range` (m), `smoke` / `glow` (x, 0 none), `embers` (count), `ground` (m
  from the foot down to the ground the firelight card lies on).
- **`F.ring(pos, o)`** radius, color, dur 0.5, delay, width. Width up to .09 uses the fine wavelet
  stamp, wider shocks use the broad stamp. `on_surface` respects a measured hit elevation, including steps.
  **`F.sigil(pos, o)`** → a circle handle (`pos`,
  `remove()`, `alive`; radius, color or `el`, dur, 0 = held, intensity, spin, delay, y): the web's sigil, the layered
  circle flat on the ground (circleOpts: 13 layers under r 1.2, else 15; draws on in .12-.4 s, fades out over the last
  30 % up to .45 s). Recipes' `sigil` steps draw the same circle (flat when grounded, else facing the burst normal).
- **`F.circle(pos, o)`** (web `fx.circle`, circles.js CIRCLE): a layered rune circle facing `normal` (or `dir`; default
  up). o: radius 1, color, intensity 1.4, spin .9, layers (mask 1 outer band, 2 star, 4 inner ring, 8 core; 15),
  dur .8, out_dur, out `flare | collapse | fade`, draw .22 (s to draw on), fill, delay, ground (flat on the ground
  below pos), handle (held: a handle with `pos`, `normal`, `radius`, `charge` 0..1 drawing its layers on,
  `release(style, dur)`, `kill()`, `alive`). Returns the handle, else true; null when every slot is held.
- **`F.gust(pos, dir, strength = 9, dur = .9, radius = 3.5)`** → `pos`, `dir`, `strength`, `remove()` (INF dur = until
  removed); **`F.gust_at(pos)`** → m/s; `F.gust_n` live gusts. Visual only (web fx.duel.gust): actors' spring chains lean
  into it, nothing is pushed.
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
  range, decay = 1.2)`** → `pos`, `energy`, `color`, `remove()` (12 held).
- **Flash budget** (web budgetCandela, `systems/fx/lights.gd`): I ≤ 30 cd stays, above it 30 + 25 ln(1 + (I − 30)/30);
  reach = min(range, 6 + 3.2 √I); decay 2; energy = budget / π. Recipe `light` steps are in web candela (explosion 160,
  crater 260, clash 90 …). Burst steps may carry flags after `@`: `g` grounded, `t` only for thermal bursts (no colour
  or the fire colour: the web's thermalBlast, no core / glow / star / fireball / dome), `n` only for the others.
  Before each draw, up to four live flashes share a local exposure budget. Compare their strengths at 2.5 m,
  weight neighbours out to 7 m and smoothly compress the sum above 2.2 energy at portrait distance. Past a
  half-frame span of 13 m the knee reaches 26. The original source energies still drive slot priority and lifetime.
  This preserves small sparks, colour, distant accents, held lamps and the rest of the frame through hit stop.
  The thermal explosions are the web's thermalBlast: a `bloom` step (closed tongues and their smoke, below; radius 1.42 ×
  scale, the big one × 2.1), a `trails` step (8 / 12 ballistic impact trails, below), `ex_embers` / `ex_sparks` (web exEmbers / exSparks, at the caller's scale, not the
  blast's), a dust ring, a 0.28 s shock ring and a scorch. Their ground fire is the caller's (spells: `elements.apply`
  fire r 7 + the 火环 ring of 12, as the web).
- **`F.sky_flash(color, k = 0.15)`** tints the sky (`sky.flash`) and the screen, short and coloured, never a wash: the
  sky and post flash carry at most 40 % of the colour for 0.1 + 0.5 k s, the screen tint at most 15 % (its additive
  rect starts black: its default white once flashed the whole first frame white). Near the camera a burst flares
  locally: glare sprites (`flash`, `glow`, `star`) stay under 0.35 × their distance to the lens, grown shapes (dome,
  fireball) under half of it, impact streaks under 0.12 ×, fire blooms under 0.18 ×, and ground rings and discs dim
  while they sweep under the lens (the meteor's dome and 14-20 m glare used to fill the frame for half a second).
  Sprites (`fx_sprite.gdshader`) are not drawn within 0.6 m of the lens and fade in by 2.2 m; once a quad is taller
  than about a third of the screen its soft (dust, smoke) share thins as well, so a puff beside the lens is a veil,
  never a sheet. (The meteor once also fired destruction's own `crater` burst at scale 9: a 70 m dome, 180 m rings
  and 45 m fire puffs turned the frame orange for a second; destruction now raises only a dust ring.)
  **`F.shake(amount, dur = 0.3)`**: trauma model on `G.sys("camera").shake`, scaled by the save setting `shake` (bool or 0..1).
- **`F.shape(o)`** kind `sphere dome cone column ring disc fireball`, pos, radius, height, color, alpha, life (0 =
  held), grow, spin → `pos`, `radius`, `height`, `alpha`, `color`, `node`, `remove(fade = 0.3)`.
- `F.element_color(el)`, `F.clear()`, `F.stats()` → `bursts emitters decals marks sigils rings lights shapes flames
  beams segments particles_live particle_nodes particle_busy particle_held particle_fires decal_nodes shake circles
  circles_spawned bodies gusts`.
- `F.step(dt)` advances everything (`_process` calls it; tests call it to run time forward).

## How it works

- **Particles.** One pool of `GPUParticles3D` per spec (6 one-shot nodes, 24 continuous). A burst takes an idle node
  (or the oldest), sets its transform (aim + scale), count (`amount_ratio`) and tint, and restarts it. Process shader
  `fx_particles.gdshader`: world-space particles, spawn shapes (ball, ring, disc, column, shell), cone, outward bias,
  gravity, drag, wind (`mv_wind`), turbulence, swirl, pull, spin, size growth, colour → end colour along age^cc,
  and the web's envelope: spec `fade` = [fade-in share of life, life fraction where the fade-out starts] (web
  particles.js `fadeIn` / `fadeOut`). Draw shader `fx_sprite.gdshader`: the web atlas's 22 sprites drawn analytically (no textures), soft against the
  ground, premultiplied. As in the web's `fxOut`, the additive share is light (tint × I, I above 2 soft-compressed,
  quads that fill much of the screen dimmed), and the soft share is the tint lit by the sky with I as its opacity.
  Smoke sprites (4) take the web atlas's volume shading: darker down the far side, a dark noise mottle.
  Counts scale with `G.quality` (flora_density, clamped 0.4–1.3) and with distance; bursts past 140 m × reach skip
  their particles, and emitters past that stop emitting.
- **Ground.** Forward+ projects Godot `Decal`s straight down, so rings, rune circles, puddles, lava and scorch drape over
  slopes, steps and grass. Textures are generated once per style (FastNoiseLite cells, ridges, fbm) with emission
  premultiplied by coverage, and fall to zero before the square's edge. Decals skip render layer 20 (`FX_LAYER`, every
  fx mesh is on it) and the rider's visual layer 15. This keeps ice off her dress and avoids lighting entire quads.
  Compatibility (web and Android) has no native decals. `ground_projector.gd` gives the same pool a unit box that
  reconstructs the nearest opaque surface from depth, keeps slope and grassy depth edges, fades near the actor and
  reads the same ink, emission, alpha and spin. These stamps share the 150–190 m fade and draw before the other
  transparent effects. Their pigment approximates lighting in the LDR pass. It cannot retint an occluded floor or
  perfectly exclude a moving creature on the footprint. The craft stand-ins use the same path.
- **Ribbons.** One MultiMesh of 1536 camera-facing capsule segments (bolts, arcs, trails); the web `bolts.js`
  zig-zag, branches and ground forks. Trails with `style: "comet"` (`color` head, `color2` tail) are the web's style 3
  comet: hot thin core, soft halo with beads running down it, head colour into tail colour, tapering; spell bullets
  stream one (`systems/spells/projectiles.gd`, web fx/magic.js comet and its palette; the fireball orb keeps its own).
  Impact trails (`ribbons.impact_trails`, web fireVolumes.js kind 10): hot streaks thrown out of a surface on a
  ballistic arc, the tail lagging on the same arc, spindle-thin at both ends, .28–.49 s; every `hit_*` within 65 m
  throws 4 of its colour, as the web's burst(). Beams are their own meshes with instance uniforms.
- **Shapes.** Additive meshes with a rising billow noise that erodes them over life: domes read as pushed air, the
  `fireball` kind is a painted hot core (gold heart, orange body, red rim) that burns out from the rim.
- **Flames.** The flame MultiMesh uses one closed, wind-driven tongue flanked by two smaller tongues per
  cell instance. The other primitives are a solid ember and a card for smoke or reflected light. Unused
  primitives collapse before rasterization. Open grass and explosion gases curl, stretch and tear with
  their own heat and phase. A domestic grate retains its sheltered envelope. The `ground_fire.gd` middle
  flame grows from 0.86 to 2.3 times cell scale between 8 and 32 m. A second foreground tongue grows
  from 0.52 to 1.6 times scale. Its range is 75 m, fading between 11 and 17 m on low. Each 6 m heat
  patch of 1.5+ (3+ low) within 160 m adds a dim backdrop, reaching 2.6–5.2 m in the distance. A heat
  patch of 0.6+ pools firelight on the ground (stronger at night), from 1.2+ within 170 m 1–3 looping smoke columns (grey lit like the ground, warm
  underneath, drifting downwind), and within 110 m 2–5 looping embers; the whole fire is one flames draw, smoke first.
  Four fire lights (web pickLights: 1 m from the 4 strongest heat patches or burning reactors within 90 m, 7 m apart,
  picked every .2 s, flickering, (8 + 20 × night) cd × heat, range 22, decay 2) light the ground round it.
- **Blooms** (`flames.gd bloom(pos, normal, R, big)`, web elements/flames.js burst + emitTimed): three fat tongues
  (R × 2.3 by 2.7, 1.75 by 2.3, 1.2 by 1.7; the third not on low) rise out of the blast and 8 (big) / 5 (3 low)
  tongues lick out round it, on their own 48-slot handle. Each rises on the web's decelerating curve (travel = D (1 −
  (1 − a)²) / 2, D = .72 big / .52), grows in the first 16 % of its life, shrinks to 28 % and cools 85 % over the second
  half; the longest lasts D × 1.45 (1.04 s big). Then the web's timed smoke cards roll off its top (2, 4 big, 1 low,
  none under R .5; R × 1.3–1.9 wide, from D × .45, 1.8–2.6 s, × 1.2 big), on 12 slots ahead of the tongues.
  The phase moves with the projectile tongue through slot swaps. A heavy impact sends a broken front
  across the support first, followed by cupped and forked hot jets, coloured by their own phase. The
  separate floor ring shares the actual damage radius (3 m for hostiles, 7 m for the player). An
  airborne hit keeps the pressure at impact height. Dust rolls around the low rim of the new crater.

- **Rune circles** (`circles.gd`, `fx_circle.gdshader`; web circles.js + magic.js onCast). One MultiMesh of quads
  (40 slots, 24 on low particles; held ones never stolen, else the oldest reused), each facing its own normal; the
  per-slot numbers sit in a 4 × slots float texture uploaded on a frame where one changed, and the node hides when
  nothing lives. The web paints its four layers into a 512 px canvas (white strokes and a 5 px blurred copy at half
  alpha); here the same strokes (rings, 96 ticks, 20 + 12 invented glyphs from the web's own hash, the {8/3} star with
  its knots and arcs, the hexagram, the star sparkle, spokes) are distance fields in that canvas's pixel units, sharp
  at any size, with the blur as a gaussian of the distance. The vertex stage is the web's: bloom from 45 % with an
  overshoot, a flare's spike and widening, a collapse, a fade, the layers' reveal by age (or charge) and their turns.
  Every `spell:cast` draws the web's cast circles: a small cast one circle at the wand (r .5, .38 s, flare), a big
  one a barrel of three down the line of the cast (r 1.15 / .8 / .52, layers 15 / 3 / 9, .8 − .08 i s, .05 s apart);
  a big or earth cast also the layered circle on the ground under her (r 2.3 big / 1.25, 1.35 / .8 s, fade; not for a
  caster 2.5 m above the ground), and a big one its release there: a shock ring (2.6 m, .45 s), a dust ring and a
  column of light (.5 s), soft towards its sides. A guard opens a small circle facing her front; a charm draws none; nothing
  past 90 m.

- **Hearths.** Every hearth takes a 12-slot block of one shared flames handle (24 blocks: all of them are one draw; a
  new handle after `F.clear()`, the hearths move to it on their next frame). A block: two smoke loops (one on low),
  the firelight card (4.5 x size + .8 m, on the ground under the foot), a dim back tongue (.72 x size wide, 1.35 tall /
  wide; from heat .5), two middle ones (.56 / .47 x size wide, 1.79: the ground fire's middle tongue), one or two hot
  front ones (.4 / .3 x size, 1.57; the second not on low nor under heat .5) at jittered spots round the foot, and
  2-4 embers rising 1.2 + 1.6 x size m. Smoke and embers drift with the breeze at the fire (elements weather, read
  twice a second). The light is its own OmniLight3D (no shadow, decay 2, flickering like the ground fire's lights),
  off while hidden. The cards animate on the GPU: a burning hearth writes nothing per frame unless it moves or its heat
  changes.

- **Cast beats** (round 15, web fx/magic.js onCast + charge): besides the circles, every cast within 90 m (not guard,
  charm) releases at the wand a shock ring facing the cast (r 1.1 big / .6, .35 / .22 s, a band .3 of the radius wide,
  growing from 25 %) and a flash (23 / 10 cd, .23 / .15 s, 7 / 4 m). Fire blooms a small puff of flame cards there
  (R .58 / .29), thunder throws 2 / 3 short arcs (.6-1.3 m, .12 s); wind and ice draw their air shapes in
  systems/marks. A big release under her also blows a visual gust up and back from her feet (strength 11, .9 s, r 3.2:
  hair and robe lift) and leaves the web's sparkle_hang in the air at the wand (18 gold twinkles, 26 motes, 1.5-3 s).
- **The charge** (the `charge` emitter drives it, web magic.js charge): a held circle grows at the wand facing her aim
  (r .42 → .9, .62-.8 m ahead, its layers drawing on with the charge over .9 s), on foot a ground circle under her from
  a third of the way (r 1.25 → 2.3), both brighter at full charge (1.85 / 1.15), and an updraft at her feet (r 2.6,
  strength 2 → 9) that lifts her hair. When the emitter stops the circles linger .45 s: a cast within 2.2 m (ground 3.5
  m) flares the wand circle (.42 / .26 s) and fades the ground one (.7 s) instead of drawing new ones; else they
  collapse (.22 s).
- **Gusts**: the web weather's gust field (strongest at the centre, a .6 s rise, flaring and fading over its life),
  sampled by actors at hip height (actors/actor.gd): each spring chain's gravity tilts by the web's air flow for its
  kind (hair .45, sleeves .9 x .6, skirt .38 x .45 with a quarter of the lift, tails .9, against their own weight).
- **Thermal blast shock** (recipe step `shock`, web thermalBlast K.shock): a thin ring (2.4 x scale, .28 s, band .055)
  facing the blast normal, drawn in the air too; the dust ring and chunks stay ground-only (web groundOnly, 0.8 m).
- **Projectile bodies** (`bodies.gd`, `fx_body.gdshader`, web magic.js projStart / projDraw / projEnd): fx watches the
  spells' live projectiles; a fireball trails the web's flight mantles (fireVolumes.js flight: a main lobe 1.17 x size
  wide, 3 x size long, 4 coiling layers (2 low), 3 hot fragments peeling off (none low)), an ice lance is a faceted frost
  prism (r .54 x size, 3.6 x size long, its foot 2.2 x size behind). One MultiMesh, live bodies packed in front; gone
  .06 s after the projectile.
- **Idle cost**: every fx mesh is hidden when it has nothing to draw (segments after the last one ends, a flames handle
  with no cell, circles, bodies, shapes): fx draws nothing while no effect lives.

## Notes for callers

- Burst `radius` widens ring-like steps (dust rings, crowns, ripples, runes). `dir` aims directional steps (wind
  streaks); `hit_*` bursts in the air face back along `dir`.
- Ground decals also tint her and the foes when they stand in them: the terrain shares layer 1 with everything. Once
  the world puts the terrain on its own layer, set `G.sys("fx").ground.decal_mask` to that layer.
- Captures: `tools/shot.sh fx 99999 -- --fx-demo --size=1280x720 --fx-at=48,-10 [--fx-only=a,b] [--fx-wait=s]`
  writes `.tmp/fx/<shot>.png` (day, then night at 22:00). 48,-10 from "home" is open grass east of the village.

- **Chunks as bodies.** Near the camera (≤ 70 m) a recipe's `chunks` step is thrown as Jolt debris bodies by
  `systems/physics` (same cone, size, colours; speeds rescaled to real gravity) that bounce, roll and lie a while;
  farther, or with no physics system, they stay sprites. `o.chunks = false` skips the step (thrown earth brings its
  own bodies). `stats().chunk_bodies` counts them.

## Spell releases and reactions

Water sheets, solar petals, lunar crescents, wind coils, arcs, facets, frost shards and flame tongues use
cached strip geometry and an animated material. A release lasts 0.52 s or 0.79 s. Nearby reactions pair two
colours from the participating schools. Steam uses independently scaled drifting lobes. Spell circles follow
the ground hit and normal. The actor samples atmospheric flow as well as local gusts.
See the [spell review](canopy.md) for reproduction and limits.

## Still missing

- `set_cell` flame cells have no embers or smoke of their own (ground fire and hearths add them with `set_loop`).
- A candle is a flame card: it fades out nearer than about a metre to the camera (the cards' near fade).
- A big cast does not shake the camera.
- Decal textures are generated on first use of a style (a small hitch the first time).
- No screen-space heat haze or distortion.
- The web's per-pool HDR soft clip for additive light (`uAddGain` / `uAddGamma`) runs through the global post curve
  here instead.

## Ground fire in combat

Ground fire marks its flame handle as grass before the first write. The CPU keeps layer indices 0, 1
and 2. Only the instance data uses tags 5 through 7. Near the camera the back and middle tongues
stay low and the tips become translucent, keeping guard and attack silhouettes readable. Middle and
front tongues grow between 8 and 32 m, rear tongues between 9 and 38 m. Grate flames, spell bursts,
fire spread, heat and damage retain their own settings. See `test_magic.gd` for the layer and light checks.

## Cast and contact silhouettes

[Spell-by-spell visual inventory](magic.md#施法与命中画面清单) covers the new cached meshes, the sustained guard, moving projectiles and quality limits. On low, the foreground fire layer fades between 11 and 17 metres. A nearby heavy blast can use the full bloom inside 24 metres while the shared buffers have room.
