# Physics: debris, felled trees, impulses, knockback

The client has always run Jolt Physics (`project.godot` `[physics]`: Jolt, 60 ticks). What looked fake was not the
engine but what moved without it: rock chunks were sprites on a ballistic arc that fell through the ground and faded,
a felled tree was a scripted rotation that ignored the slope, blasts pushed props through their centre so nothing ever
tipped over, and a knocked-back foe slid through walls. `systems/physics/` holds the shared pieces that moved these
onto Jolt. Game rules (damage, puzzle outcomes, craft results, the timings the tests check) are unchanged.

| file | what |
|---|---|
| `systems/physics/physics.gd` | the system: debris pool owner, `chunks` / `throw_earth` / `rocks` / `splinters` spawners, `blast` on debris, `impulse` with torque, `foe_mass` / `knock_dv`, stats |
| `systems/physics/debris.gd` | the pool: PhysicsServer3D rigid bodies (no nodes), convex hulls, MultiMesh draw, water, rest / linger / sink |

## Audit (before → after)

| thing | before | after |
|---|---|---|
| fx `chunks` (hit_earth, shatter_rock, debris, earth, explosions) | GPU sprites, ballistic g 18, through the ground, gone in .8–1.4 s | near the camera (≤ 70 m): Jolt bodies that bounce, roll, settle, sleep, lie 3.5–6.5 s, sink; far: sprites as before |
| destruction `throw_earth` (blast rims, craters, meteors) | the same sprites; the web's stones / sods / soil mix ignored | the web's mix as bodies: grey stones bounce, soil clods and green sods thud and stay |
| felled trees (`craft/trees.gd`) | scripted ease to 81°, through slopes and neighbours, shrink, logs pop at fixed spots | rigid body hinged at the stump; crown strike, hinge tears, bounce; logs laid along the trunk where it lies, with its motion |
| broken craft parts (`rewind.debris`) | drawn splinters on a script arc, through the ground, 1 s | splinter bodies (wood or stone) |
| crumbling pillar / meteor rocks (`spells/entities.debris`) | a new RigidBody3D + sphere per piece (rolled forever), freed at 2.5–3.5 s | pooled convex bodies |
| blast pushes (`elements.push` / `push_cone`) | `apply_central_impulse`: props slide, never tip | impulse on the face toward the blast, above the centre of mass: crates topple, barrels spin; loose debris is blown too |
| sun bullet on a prop (`spells/forms`) | central impulse | impulse at the struck point |
| hurled thing (月 `arts.hurl`) | 34 m/s, no spin, no CCD, passed through the foe it hit | tumbles, continuous collision while thrown, rebounds off the foe by the two masses (restitution .3) |
| foe knockback (`combat`, `wards`) | the same Δv for every foe; slid through walls and trunks | one impulse over the foe's mass (tuned on a wolf, .6×–1.4×); stops against walls (waist ray, slam bounce .25) |
| craft parts (logs, rafts, crates, barrels) | already Jolt: cell buoyancy, water drag, wind, rolling resistance | unchanged (they now also feel debris and falling trunks) |
| wilds drift chest, sky lantern, wind wheel; floes; dug ponds | scripted puzzle motion; static platforms she stands on | unchanged: puzzle rules and walkable platforms |

## How it works

- **Debris pool.** Up to `debris_bodies` bodies (data/quality.json: low 12, med 28, high 48, ultra 64), made lazily
  with `PhysicsServer3D.body_create` on layer 3 (value 4: never blocks her, never caught by her rays or the camera),
  mask world | debris | craft parts. Four hull kinds of ≤ 12 points (rock, slab, clod: jittered squashed icosahedra;
  splinter: a jittered box), one shape per kind and size bucket (radii .04–.6 m), shared by every body. Mass =
  density × hull volume × 100 (craft's MASS_SCALE). Gravity ×22/9.8 (the game's 22 m/s²). Continuous collision on.
- **Materials** (density water 1, friction, restitution, linear / angular damp): stone 2.6 .8 .3 .05 .9 · slate 2.6 .8
  .22 · earth 1.5 .95 .04 · sod 1.2 .95 .03 · wood .55 .62 .35 · ice .9 .05 .25.
- **Life of a piece.** Rest = Jolt asleep, or under .3 m/s and 1.2 rad/s. After 3.5–6.5 s at rest it leaves the
  simulation and the draw sinks and shrinks it over .8 s; any piece is gone by 16 s or below −80 m. A full pool takes
  a sinking piece, else the one resting longest, else the oldest.
- **Water.** Each piece reads `world.water_level_at` every 8–11 ticks; under the surface it gets buoyancy
  (mass / density × g × submerged share), linear drag 2.6/s and spin drag 3/s; a fall in at > 2.6 m/s sprays
  (`water.spray`, ≤ one per .06 s). Wood floats and drifts, stone sinks.
- **Impacts.** A velocity change over 5.5 m/s in a tick is an impact: `hit_stone` / `hit_wood` / `thud` within 30 m,
  ≤ one per .07 s, quiet.
- **Draw.** One MultiMesh per hull kind with a colour per piece, the toon shader (`Look.toon`, vertex colour on); the
  transform interpolates between the last two physics states (`Engine.get_physics_interpolation_fraction`).
- **Sprite → body numbers.** The sprite shader scales gravity with the burst; real gravity does not. Launch speeds are
  × √(scale × 22 / 18), so a piece reaches the height the sprite did. Radius = .36 × sprite size × scale; the spec's
  cone and colours (`col` / `col2`) are kept.
- **Felled trees.** Capsule trunk from .75 m to 80 % of the height, a crown sphere (r .15 h) at 70 %, mass from the
  trunk's wood, centre of mass 42 % up, inertia of a rod with a spread crown; a `HingeJoint3D` at the stump's top joins
  it to the world. The start spin is solved (bisection on the pivot-fall integral) so the fall reaches 1.42 rad in the
  web's 1.1 + .06 h s on flat ground; it starts turning about the hinge (its centre moving with ω × lever), else the
  joint would take most of the spin on its first step. The crown's first contact past 34° (or 86°, or a hang-up past the time) tears the
  hinge; .4 s later the trunk becomes 1–2 logs along its axis with its velocity and spin, and the drawn tree shrinks
  into them. The rewind raises it from where it lay. Layer: craft parts (logs feel it, she does not).
- **Impulses.** `impulse(body, J, from)`: J lands at the body's centre of mass + half its radius toward `from` +
  .35 radius up. `blast(pos, r, dv, up, dir, ca)` pushes live debris with elements.push's falloff.
- **Knockback.** `foe_mass(r, h) = 100 π r² h × .6`; `knock_dv(kb, r, h) = kb × clamp(m(.55, 1) / m(r, h), .6, 1.4)`.
  Combat's `wall_hit(from, step)` casts her world mask from the foe's waist along the tick's slide; a wall (normal
  under 60° from horizontal) takes the velocity into it and bounces .25 back.

## Numbers (indicative)

- test_physics on the M-series dev Mac, headless: 10 pieces settling, script step .02 ms; 48 live bodies .1–.25 ms;
  the engine's whole physics frame 1–3 ms with the game booted.
- A fire blast (explosion_big) throws ~42 chunk bodies at high, 12 at low.

## Tests

`tests/test_physics.gd`: no piece passes through the ground, they rest and sleep, they sink away, a stone bounces and
a clod thuds, wood floats and stone sinks (stand-in water), the cap holds and steals, fx chunks and thrown earth go to
the pool, a blast impulse turns a crate over (a central push does not), knockback over mass, a knocked wolf stops
at a wall. `tests/test_craft.gd`: the trunk is a rigid body, half way it leans the way it was felled, the logs lie out
along the fall.

## Still missing

- Foes stay scripted points (no rigid ragdolls); only their knockback is physical.
- The player is a CharacterBody3D: debris and falling trunks do not push her (by design: they never block her).
- Pebbles, dust and tornado debris stay sprites.
- The drift chest, sky lantern and wind wheel keep their scripted puzzle motion; ice floes do not tip under weight.
