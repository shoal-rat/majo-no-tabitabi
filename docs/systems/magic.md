# Magic: spells, elements, fields, destruction

Round 2 port of the web magic (web main 2.1.0): `src/spells/*` (book, spells, forms, projectiles, entities, fusions,
arts, beams, dummy), `src/elements/*` (elements, reactor, consts, catalog, fields, fire, weather, floes, flames) and
the spell side of `src/world/destruction*.js` / `ground.js deform`. Numbers and rules are the web's.

| file | what (web source) |
|---|---|
| `systems/elements/elements.gd` | `G.sys("elements")`: reactors, `apply()`, statuses, reactions, combos, wind, light (`elements.js`, `reactor.js`) |
| `systems/elements/consts.gd` | statuses, materials, timings, multipliers, the 29 combos (`consts.js`, `catalog.js`) |
| `systems/elements/ground_fire.gd` | the 2 m grass-fire automaton, heat grid, scorch list (`fire.js`); its look is the web's emitGround (tongues, firelight, smoke, embers, four fire lights: `docs/systems/fx.md` Flames) |
| `systems/elements/weather.gd` | breeze, spell rain zones, wind fields (`weather.js`) |
| `systems/elements/fields.gd` | puddle, charged, icesheet, steam, mud, frost, lava (`fields.js`) |
| `systems/elements/floes.gd` | ice floes on water (`floes.js`) |
| `systems/elements/destruction.gd` | craters / heaps (world deform), crater ponds, scars, burns (`destruction*.js`) |
| `systems/spells/spells.gd` | `G.sys("spells")`: book, input, aim, charge, cast, cooldowns, mana, gauge, learn (`spells.js`, `book.js`) |
| `systems/spells/projectiles.gd` | the bolt pool, homing, sweeps, clashes (`projectiles.js`) |
| `systems/spells/forms.gd` | small and big form of each element (`forms.js`) |
| `systems/spells/entities.gd` | strike, pillar, dais, tornado, meteor, light orb, moon bubble (`entities.js`) |
| `systems/spells/fusions.gd` | 合咏: whirls, rain fusions, lightning rod, steam blast, tidal, fan (`fusions.js`) |
| `systems/spells/arts.gd` | grab and hurl, shikigami cranes, 金环 kinkan (`arts.js`) |
| `systems/magic/magic.gd` | `G.sys("magic")`: the one name combat and craft call (forwards to the two above) |
| `systems/fx/fx.gd` | `G.sys("fx")`: bursts, emitters, rings, sigils, bolts, flashes, marks (see `docs/systems/fx.md`) |

Order in `systems.json`: `fx`, `elements`, `spells`, `magic` after `world` / `player` / `camera` (combat may sit
anywhere: every call is null-safe).

## Who owns what (round 2 contracts)

- **combat** (`docs/systems/combat.md`) owns the foes, their statuses (`foe.status`), foe projectiles (`combat.shots`),
  all beams and the 对波 struggle, the guard catch / reflect / parry, hit-stop and the floating text. Magic hurts a foe
  only through `combat.hit(foe, info)`, adds foe statuses with `combat.add_status`, meets foe bolts with
  `combat.clash_shot(shot, el, pos)`, and starts her 天照 beam with `combat.beam_start(cfg)`.
- **craft** owns trees (felling, stumps, logs), physics parts, the rewind. Magic calls `craft.tree_hit(...)` when an
  element meets a trunk and offers craft the burns / scars lists below.
- **player** owns her body, hp, mana, guard flag. Magic reads `player.pos`, `vel`, `yaw`, `mana`, calls
  `spend_mana`, `add_mana`, `take_damage`, `play_action`.
- **ui** reads `spells.list`, `selected`, `cooldown(id, form)`, `charge`, `gauge`, `select(id)` (already wired in
  `systems/ui/mv_model.gd`) and `player.aim.target` for the warm crosshair (magic sets `player.aim`, see Aim).

## `G.sys("elements")`

Reactor — anything elemental (her, foes, props, trees, lanterns, pillars, daises, dummies). A Dictionary:
`{kind, material, team, pos: Vector3 (base), radius, height, statuses: {id: seconds}, node, alive, on: {hit, burn,
burnout, shock, freeze, shatter, ...}, data}`. `statuses` of a foe IS `foe.status` (combat ticks it).

- `register(r: Dictionary) -> Dictionary` / `unregister(r)`; `register_node(node, kind, material, opts)` (pos read
  from the node each tick). Foes are not registered: elements reads `combat.enemies` on every apply.
- `apply(element, pos, radius, power := 1.0, info := {}) -> Dictionary` — THE entry for every spell, field tick and
  fusion. `info`: `team` ("player" | "enemy" | "neutral"), `damage`, `source` (node or "player"), `kind` (charm |
  spell | big | beam | fusion | field), `dir`, `half_angle`, `impulse`, `heavy`, `no_ground`, `fusion`, `field`,
  `quiet`, `friendly_fire`, `combo_pos`, `split`. Returns `{hits, reactions: [id...], combos: [id...]}`.
- `blast(pos, radius, o)` — physics push (bodies, craft parts, her) without an element. Pushes (`push`, `push_cone`)
  land on the body's face toward the blast above its centre of mass, so props tip and spin, and blow loose debris too.
- `status(r_or_foe, id) -> float`, `add_status(r_or_foe, id, sec)`, `clear_status(r_or_foe, id)`,
  `statuses_of(r) -> Array` (`[{id, t}]`, order frozen burning shocked wet muddy chilled), `speed_mul(r) -> float`
  (0 frozen, .45 muddy, .7 chilled; the player should multiply her stride by `elements.speed_mul(elements.player_r)`).
- `player_r` — her reactor (flesh, r .45, h 1.6, team player; burn 4 dps, 2 dps under her own fire within 14 s / 16 m;
  shock stun .45 s; elemental hits by other teams → `player.take_damage(damage × mult, {element, knock})`).
- `wind_at(pos) -> Vector3` — breeze + wind fields + fire updraft. `breeze() -> Vector3`.
- `light_at(pos) -> float` — lit status, light orbs and fire heat (shade foes, lanterns).
- `field_at(pos, kind := "") -> Dictionary` — the field covering pos (`{kind, pos, r, t, life, power, team}`) or {}.
  `fields_near(pos, r) -> Array`. `concealed_at(pos) -> bool` (inside steam).
- `add_field(kind, pos, r, o := {}) -> Dictionary` — puddle charged icesheet steam mud frost lava.
- `rain_at(x, z) -> Dictionary` (a spell rain zone or {}), `add_rain(x, z, r, duration, o) -> Dictionary`,
  `add_wind(o) -> Dictionary` (`{kind: updraft | gust, pos, dir, radius, height, strength, duration, swirl}`).
- `ignite_ground(pos, r, power)`, `extinguish_ground(pos, r)`, `wet_ground(pos, r, sec)`, `burning_at(pos) -> bool`,
  `is_burning_at(x, z) -> bool`, `heat_at(pos) -> float`, `fire_count` (burning ground cells),
  `nearest_burning(pos, r)` (a burning reactor's pos, else a burning ground cell, else null).
- `active: Array` — registered reactors with a status plus foe wrappers whose `foe.status` is not empty, rebuilt every
  .1 s (for the hud / debug; never walk `reactors` per frame). `query_all(pos, rad, out := [])` reactors and foe
  wrappers in a disc (fills `out`, no allocation).
- `add_floe(pos, r, life)`, `floe_at(pos) -> Dictionary`, `freeze_water(pos, r, life)`.
- `on_water(pos) -> bool`, `water_y(x, z) -> float`.
- Destruction (`elements.destruction`, `systems/elements/destruction.gd`; elements forwards the common calls):
  `deform(x, z, r, amount, o)` (crater < 0, heap > 0; goes through world's deform hook), `carve(x, z, r, amount, rim,
  cap)` (capped, quantised stamps), `scars() -> Array` of `[x, z, r, depth]` (depth > 0 crater, < 0 heap),
  `uncarve(x, z, r, k)` (k is how much of each scar stays: 1 = as dug, 0 = gone, ground restored), `burns: Array` of
  `{x, z, r, s}`, `unburn(x, z, r, level)`, `ponds` (crater ponds `{x, z, level, frozen}`). On the child only:
  `pond_at(x, z)`, `fill_pond(x, z, power)`, `freeze_pond(x, z)`, `thaw(...)`, `blast(...)`, `can_carve(x, z)`,
  `scar_feed(cx, cz, out)` (scars near a tile for the grass shader), `throw_earth(...)` (near the camera the web's
  stones / sods / soil mix as Jolt debris bodies, docs/systems/physics.md), `river_dist(x, z)`.
  Destruction listens to `element:applied`, `spell:meteor`, `physics:impact`, `terrain:deformed`, `terrain:scorch`
  (it notes a burn for every scorch, whoever sent it).
- `save_state() -> Dictionary` / `load_state(d)` — scars, burns, ponds (the save system calls these; terrain is
  re-deformed on load).
- `notes: Dictionary` — discovered combos (`state.elementNotes`).
- `stats() -> Dictionary`, `clear()`.

Events (web names):

| event | payload |
|---|---|
| `element:applied` | `{element, pos, radius, power, team, source, info}` (sent before the hits are worked out) |
| `element:reaction` | `{type, pos, element, r}` once per reaction type per apply (conduct steam freeze melt shatter overload fan mire split ignite extinguish purify thaw) |
| `element:combo` | `{id, pos, mult, big, team, quiet}` per combo (`consts.COMBOS`) — gauge, ui labels |
| `element:discovered` | `{id}` first time a combo happens (notes) |
| `element:ignite` | `{reactor}` a reactor caught fire |
| `element:burnout` | `{r, reactor, pos}` a burnt-out non-living reactor (charred) |
| `terrain:scorch` | `{x, z, r, s, kind, source}` a ground fire / blast scorch, wet or frosted ground (destruction notes burns; `systems/marks` paints burn / wet / frost into the land's mark map, `restore` drains it: `docs/systems/marks.md`) |
| `terrain:deformed` | `{x, z, r, amount, x0, x1, z0, z1}` (world rebuilt the tiles) |
| `field:added` / `field:removed` | `{field}` |

## `G.sys("spells")`

- Read: `list` (ui rows `{id, level, name, desc, small, big, cost: {small, big}, cd: {small, big}, color}`, refreshed
  every .5 s), `selected: String`, `charge` 0..1, `gauge` 0..1 (契, kinkan at 1; settable), `charging: bool`,
  `projectiles` (live bolts: `Proj` objects of `projectiles.gd` with `alive, id, pos, prev, vel, el, shape, radius,
  power, team, owner, damage, spell, form, big, deflected, reflected, data`), `holding` (the grabbed body or null),
  `guarding`, `beaming`, `aim` (below), `state()`.
- `knows(id) -> bool`, `level(id) -> int` (0 | 1 | 2), `learn(id, level := 1, silent := false)`, `learn_all()`
  (`--allspells`), `select(id)`, `cycle(step)`, `cooldown(id, form := "small") -> float`.
- `try_cast(id, form := "small", silent := false)` — her cast with all the web tryCast rules (knows, level 2 for big,
  cooldown, mana, gauge, the gesture); returns the handle or null.
- `cast(id, form := "small", o := {}) -> Dictionary` — the raw effect, no checks; the same path for foes. `o`:
  `{caster ("player" | a foe node), origin, dir, target, point, team, power, duration, strength}`.
- `shoot(o)` — a custom bolt for other systems (no sound, mana, gesture): `{el = moon, origin | pos, dir | vel |
  target | point, speed = 13, size = .45, radius, color, team = enemy, owner | caster, damage = 10, power = 1, life = 4,
  turn, gravity, pierce, shape, impact, expire, splash = 1.2, burst, ground, trail, emitter, spell, form, data}`.
  Returns the `Proj` or null. It flies, homes, clashes and is guarded / reflected like any spell.
- `clash(a, b)` two projectiles; `clash_shot(proj, shot)` one of hers against a combat shot (combat calls it, or
  projectiles finds the pair itself in `combat.shots`); `guard_check(proj, a, b) -> bool`.
- `beam_start(c) -> {alive, stop: Callable}` — 天照: `combat.beam_start(cfg)` when combat has it (cfg `"mana": false`:
  spells drains her 22 mana / s itself while `cast` is held), else a local beam (fx.beam + an apply every .12 s).
- `add_gauge(k, team)`, `auto_target(origin, dir, team, rng := 38, cone := .9)`, `stats()`, `clear()`.

Input (her, while `G.mode == "play"`, control on, not dead or climbing): `attack` charm stream (every .33 s while held),
`cast` tap = small, hold .9 s = big (charge ring, bell at full; the 天照 beam runs while held), `el1`..`el8` select,
mouse wheel cycles known elements, `guard` hold, `summon` cranes, `ultimate` kinkan (gauge ≥ 1).

Aim: `spells.aim = {point: Vector3, dir: Vector3, target, body}` every frame from the camera centre ray (terrain march
when the ray misses; target = combat lock target, else the foe under the crosshair, else the best foe in a cone,
range 38, cos .9) and copied to `player.aim` only when the player has that property (`"aim" in player`), so the hud
crosshair warms on a target. The player has no `aim` yet (see Not yet).

Events: `spell:cast {caster: "player" | foe, spell, form: "small" | "big", pos, dir, team}` (craft shoves sails on
wind), `spell:learned {id, level}`, `spell:select {id}`, `spell:clash {pos, a, b, result: clash | deflect | reflect |
block, defender, attacker}`, `spell:meteor {pos, crater: bool, team}`. Charge and gauge are read, not sent (`charge`,
`charging`, `gauge`). Spells listens to `element:reaction` and `element:combo` (gauge) and `player:died`.

## `G.sys("magic")` (the name combat and craft use)

`projectiles`, `clash(proj, shot)`, `wind_at(pos)`, `burns`, `unburn(x, z, r, level)`, `scars()`, `uncarve(x, z, r,
k)`, `field_at(pos, kind)`, `apply(...)`, `cast(...)`, `shoot(o)`: forwards to elements / spells (null-safe when one is
missing).

## Damage contract

- A foe inside an `apply()` disc: elements works out the reaction from `foe.status` and the element (the web table),
  sets / clears statuses (`combat.add_status`, erase on extinguish / thaw / shatter), then
  `combat.hit(foe, {amount: damage × mult, mult, element, source: player node, kind, reaction, fusion, power, dir,
  heavy, shatter})`. Same team is spared except water and sun (unless `friendly_fire`).
- Her: elements hits by another team → `player.take_damage(damage × mult, {element, knock, from})`. Burning on her
  ticks 4 dps (2 dps under her own fire).
- Trees: `craft.tree_hit(pos, element, power, {team, dir, blast, split, heavy})` for trunks in the disc (craft's
  `trees_near`). Craft parts: `part.damage(amount, info)`, fire → `part.ignite()`, blasts → impulses.
- Props and other reactors: their `on.hit(r, element, power, hinfo)` Callable.

## Craft hooks (felling and the 溯光 rewind)

- Felling: thunder split / power ≥ .6, earth ≥ .9, heavy, fire ≥ 2.2, wind ≥ 1.6 fell at once (craft decides, from
  `tree_hit`); the meteor topples trees within 17 m (≤ 30 m tall), big fire blasts within 3.2 m, the tornado swirls
  them down (`craft.fell_tree(pos, dir)`). A tree burnt out by ground fire → `craft.char_tree(pos)`.
- Rewind: `scars()` / `uncarve(x, z, r, k)` craters and heaps; `burns` / `unburn(x, z, r, level)` scorch;
  `fields_near(pos, r)` + `remove_field(f)` puddles / ice / lava; `ponds` thaw / drain with their crater.

## Story hooks (until combat runs Fran's bout)

- `spell:cast {caster: "player", ...}` for every cast: the practice stars, attempts. With `spells` registered the
  story's stand-ins (`systems/story/stubs.gd`) switch off their input.
- Fran's stand-in spar (`systems/story/spar.gd`, no combat bout): `spells.spar_on` / `spar_fran` are refreshed every
  frame; her bolts (nearest point of each step's segment) and her player-team `apply()` discs (not field ticks) call
  `story.spar.try_hit_fran`, whose .22 s hit lock keeps a bolt and its splash from counting twice. Her aim leans onto
  Fran within 30 m and 40° (the stand-in had the same soft aim).
- Her guard is spells' (`arts.gd`, `player.play_action("guard")`); `spells.guard_age` (seconds since it went up, INF
  when down) gives the stand-in bolts the web's .25 s perfect-guard reflect.
- Save: `save:collect` → `state.magicTerrain`; `elements.start(loaded)`.

## Numbers (web)

See `systems/elements/consts.gd` and `systems/spells/book.gd` (costs, cooldowns, damage = `round(max(6, cost) × 2.2)`
unless set). Charge .9 s; charm 12 dmg every .33 s; fire 12 mana / .42 s, big 30 / 2.4 s; water 10 / .38, 28 / 8;
ice 12 / .5, 30 / 3.2; wind 8 / .45, 26 / 6; thunder 16 / .7, 36 / 4.5; earth 14 / .9, 45 / 8; sun 20 / 2.5, beam
22 / s; moon 6 + 4 / s, 34 / 8; cranes 35 / 12; kinkan gauge.

## Tests

`tools/test.sh --only=magic` runs `tests/test_magic.gd` (reactions from the right pairs, ground fire spread and
extinguish, fields spread and decay, every element's small and big cast, the fusions, clashes, mana / cooldown /
gauge rules, a meteor crater dug and uncarved) and `tests/test_magic_dig.gd` (deform, carve caps, slump, crater
ponds fill / freeze / thaw, burns, save and load). Time is simulated by calling `_process(step)`.

## Not yet

- **player**: no `aim` property (the hud reads `player.aim.target`; spells copies its aim there only if it exists);
  the player does not multiply her stride by `elements.speed_mul(elements.player_r)` (muddy .45, chilled .7, frozen 0).
- **look**: grass still floats over craters (the grass shader should sink blades with `destruction.scar_feed`);
  baked flora and props are not reseated on a deformed tile. (Scorch, wet and frost now reach the grass and the
  terrain through `systems/marks`; destruction's scorch stars paint there instead of fx decals.)
- **world**: rocks and ruins have no wreck / chip API, so earth and meteor only crumble spell pillars and daises.
- **combat**: beam mana is a contract: spells drains her 22 mana / s and passes `"mana": false`; combat's beams must
  honour it. Combat's guard map (who may be reflected) is built from `anchors.json` there, not here.
- Spell visuals depend on `systems/fx` (bursts, emitters, beams); without fx every call is a no-op and spells still
  work.
