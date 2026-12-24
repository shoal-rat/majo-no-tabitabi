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
| `systems/spells/arts.gd` | guard, moon magic (lift, carry, throw), the pillar of the gathered light 聚光 (`arts.js`) |
| `systems/spells/paper_birds.gd` | 纸鸟 (shikigami): two birds that fight, fetch and rest |
| `systems/spells/sources.gd`, `moments.gd`, `tryouts/` | where the five extra arts come from and what asks for them: [arts](arts.md) |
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
  (0 frozen, .45 muddy, .7 chilled; the player scales voluntary stride with `elements.speed_mul(elements.player_r)`).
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
  Deforming terrain resamples both jittered roots in each affected burning cell and refreshes the 6 m heat
  grid on the next tick. Eligibility includes neighbouring samples for the slope. Large restore rectangles
  invalidate the sparse cache directly instead of erasing a key for every square of the map.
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
- `hold_back(id, sec)` takes an element out of her hands (Crowfeather's theft), `give_back(id)` ends that early;
  `ready_again(id, form)` only ends the cooldown (a narrow dodge), a stolen element stays stolen.
- `try_cast(id, form := "small", silent := false)` — her cast with all the web tryCast rules (knows, level 2 for big,
  cooldown, mana, gauge, the gesture); returns the handle or null.
- `cast(id, form := "small", o := {}) -> Dictionary` — the raw effect, no checks; the same path for foes. `o`:
  `{caster ("player" | a foe node), origin, dir, target, point, team, power, duration, strength}`.
- `shoot(o)` — a custom bolt for other systems (no sound, mana, gesture): `{el = moon, origin | pos, dir | vel |
  target | point, speed = 13, size = .45, radius, color, team = enemy, owner | caster, damage = 10, power = 1, life = 4,
  turn, gravity, pierce, shape, impact, expire, splash = 1.2, burst, ground, trail, emitter, spell, form, data}`.
  Returns the `Proj` or null. It flies, homes, clashes and is guarded / reflected like any spell.
- `free_gust` (a wind spell for which her next cast pays nothing), `lent`, `lent_n` (the element her next charms carry) and
  `charm_k` (the pause between two of them, times this): set by [her knots](knots.md), used up by the cast.
- `clash(a, b)` two projectiles; `clash_shot(proj, shot)` one of hers against a combat shot (combat calls it, or
  projectiles finds the pair itself in `combat.shots`); `guard_check(proj, a, b) -> bool`.
- `beam_start(c) -> {alive, stop: Callable}` — 天照: `combat.beam_start(cfg)` when combat has it (cfg `"mana": false`:
  spells drains her 22 mana / s itself while `cast` is held), else a local beam (fx.beam + an apply every .12 s).
  Both variants own a serial until expiry or stop. A delayed second release cannot interrupt a new beam.
  Structure reactions resolve an active pillar or ice dais by its reactor ID. No reaction callback retains
  its own structure dictionary across shutdown.
- The two solid spell platforms advance on physics ticks at priority 6, after walk and floor snap. The support
  node sleeps when the last one is gone. At cast time 19 upward samples find overhangs, leaving 2.01 m for the
  rider. A body sweep also protects a moving rider between samples. A restricted pillar skips terrain heave
  without changing its damage or status effects. Neither lift overshoots, and the visuals interpolate between
  the same two heights as the player. A shortened thaw preserves the current ice height and radius.
  Both visible platforms use `terraces.gd` (one cached, indexed surface per type). The upper tread ends
  1.2–1.3% inside the collider with a bevel out to the edge. Side flutes and the buried skirt follow
  the same transform. The pillar has a 2.16 m walkable radius inside the 2.4 m reaction volume. Its
  inlay conducts lightning. The icy tread is opaque for depth sorting, with a parallax fault plane
  below the fixed six-armed frost. Neither surface reads back a depth or colour buffer.
- `add_gauge(k, team)`, `auto_target(origin, dir, team, rng := 38, cone := .9)`, `stats()`, `clear()`.

Input (her, while `G.mode == "play"`, control on, not dead or climbing): `attack` charm stream (every .33 s while held),
`cast` tap = small, hold .9 s = big (charge ring, bell at full; the 天照 beam runs while held), `el1`..`el8` select,
mouse wheel cycles known elements, `guard` hold, `summon` paper birds, `ultimate` kinkan (gauge ≥ 1). The last two share their
keys with the craft arts: [shared keys](craft.md#shared-keys). With the moon holding something, `cast` throws it and `attack`
sets it down.

Aim: `spells.aim = {point: Vector3, dir: Vector3, target, body}` every frame from the camera centre ray (terrain march
when the ray misses; target = combat lock target, else the foe under the crosshair, else the best foe in a cone,
range 38, cos .9). The player shares this dictionary with spells so a held beam follows the live aiming point.

Her casts leave a smear: on her own `spell:cast` a short fx trail in the spell's colour follows her wand hand
(`hand_pos()`) through the follow-through, 0.18 s (big 0.24 s); a new cast cuts the last one off (not for guard, and
the moon and sun only on their big forms).

Events: `spell:cast {caster: "player" | foe, spell, form: "small" | "big", pos, dir, team}` (craft shoves sails on
wind), `spell:learned {id, level}`, `spell:select {id}`, `spell:clash {pos, a, b, result: clash | deflect | reflect |
block, defender, attacker}`, `spell:meteor {pos, crater: bool, team}`. Charge and gauge are read, not sent (`charge`,
`charging`, `gauge`). Spells listens to `element:reaction` and `element:combo` (gauge) and `player:died`.

## `G.sys("magic")` (the name combat and craft use)

`projectiles`, `clash(proj, shot)`, `wind_at(pos)`, `burns`, `unburn(x, z, r, level)`, `scars()`, `uncarve(x, z, r,
k)`, `field_at(pos, kind)`, `apply(...)`, `cast(...)`, `shoot(o)`: forwards to elements / spells (null-safe when one is
missing).

### Environmental sounds

The player's small wind spell emits `spell:rustle` at the far leaves of the gust (up to 12 m away, heard
within 14 m). A small water shot emits it at its actual impact (heard within 17 m). The event carries
`pos`, `source` and `radius`. Soft targeting leaves idle patrols alone for a water shot aimed beside them.
Direct hits and explicit locks still work. An explicit direction without a point takes precedence over a stale
reticle location. See [patrols](combat.md#passing-a-patrol) and `test_patrol.gd`.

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

## Contact order

See the [spell review](canopy.md) for continuous core sweeps, the finite funnel test, ordered piercing
and live water entry. The player now uses the elemental stride multiplier in her locomotion controller.

## Not yet

- **look**: grass still floats over craters (the grass shader should sink blades with `destruction.scar_feed`);
  baked flora and props are not reseated on a deformed tile. (Scorch, wet and frost now reach the grass and the
  terrain through `systems/marks`; destruction's scorch stars paint there instead of fx decals.)
- **world**: rocks and ruins have no wreck / chip API, so earth and meteor only crumble spell pillars and daises.
- **combat**: beam mana is a contract: spells drains her 22 mana / s and passes `"mana": false`; combat's beams must
  honour it. Combat's guard map (who may be reflected) is built from `anchors.json` there, not here.
- Spell visuals depend on `systems/fx` (bursts, emitters, beams); without fx every call is a no-op and spells still
  work.

## Casting response

An ordinary charm uses a 205 ms source clip window with a short fade. It can chain at the original rate of three per second. A held element follows actual charge progress. Strong gestures use a larger shoulder wind-up and wrist recoil after the release mark. An unguarded hit or a dodge interrupts the pose, beam, channel and any pending release. A spell still waiting for its release frame, cut like this or by a talk or a scene, returns its reserved mana, cooldown and any committed gauge. The held beam ends with whatever takes her hands: a wall, the thread, the light turned back. Projectiles already launched continue. A press during a dodge can carry into recovery and still respects the gameplay cooldown. Damage over time and guarded hits leave the gesture alone.

A press and release within one physics tick can fire a charm or quick spell. A charm tap or
an elemental release within 120 ms of recovery can wait once. It spends mana and starts the
cooldown only when accepted. The wand samples live aim on release. Changing elements, guarding,
losing control or leaving play clears stale requests. A re-press during the 150 ms shield cooldown
only raises the shield if still held at recovery. The perfect guard window starts on the raise.

The `spell:gesture` event carries `phase`, `id`, `form`, `color`, `dir` and `beat`. Charge starts with
`draw`, rises at 62 percent and signals `ready` once at 0.9 s. A buffered action reports `queued`.
A delayed cast reports `windup`. Charged elemental clips enter at most 185 ms before the authored
release mark. Quick casts keep their own release marks. The held sun beam starts automatically.
Successful gestures send `release`. A refusal or failed grab sends `denied`. Raw effects still
send the gameplay event `spell:cast` independently of these local cues.

For a selected projectile target under the reticle or locked on, charms, fire and quick water
or ice casts aim at the target centre. Terrain placement and explicitly directed casts retain
their original point. Camera shake and recoil are removed from the aiming ray.

## 施法与命中画面清单

覆盖 `book.gd` 中的 20 种施法形态。出手、飞行、命中、持续和消散分别由原有的战斗事件驱动。伤害、碰撞范围、法力和冷却沿用原值。参考[实机中电弧与草地的对比](https://genshin.hoyoverse.com/zh-tw/game)，用有色外缘和亮脊在明亮背景上保持清晰。轮廓用程序生成的曲面、棱晶、折纸面和轨道构成。

| 法术 | 轻施法 | 重施法 |
|---|---|---|
| 火 | 火舌旋起，水面命中保留蒸汽反馈 | 九道火舌卷起，落点留下有明暗变化的灰烬 |
| 水 | 双股水线跟随抛物线，着地翻出水冠 | 落雨区生成时，水滴沿雨幕下坠 |
| 冰 | 按穿刺方向或落点法线绽开六枝冰晶 | 着地后向外展开有侧枝的冰棱 |
| 风 | 三道卷刃沿实际阵风方向前行 | 交错螺旋沿风柱上升，随后由持续风场接管 |
| 雷 | 命中时在落点分叉 | 逐次落雷与终击对应各自的碎电和范围 |
| 土 | 地层随岩柱升起，导雷时嵌线由金转紫 | 陨石落地后岩片和裂纹随撞击向外翻起 |
| 日 | 净化花瓣，一颗小太阳挂在半空：球面有光斑游走，八道斜焰和十六根细芒反向缓转，日轮随它同升同落 | 双股亮丝和菱形光节沿光束前进，对波时跟随两端 |
| 月 | 抓取、牵引、投掷、碰撞各有反馈，抓空保留原有小提示 | 时缓穹顶展开时出现偏心月轨和刻度 |

| 单形态术式 | 可见反馈 |
|---|---|
| 普攻 | 左右回旋，第三发收印。超过 1.05 秒重新起拍。立体纸燕有翼脊、尾羽和双色螺旋，实碰才出星芒 |
| 防御 | 盾纹跟随朝向与格挡中心，在 0.25 秒完美格挡窗口内高亮。反射的交叉弧比普通格挡更大 |
| 式神 | 双轨托出两只[纸鸟](arts.md#paper-birds)，俯冲触及目标时撕开星形亮点 |
| 金环 | 起式后按实际生效时间展开交叠日轨，每次后续脉冲绽开一层花瓣 |

额外覆盖魔法丝线的抓取、连接和剪断，光翼展开、召唤和收起扫帚、加速以及时间倒流。光翼展开时翻起的气流跟着她走（`fx.flourish` 的末项是速度），留在原地就会从身后的镜头前扫过。倒流的刻度逆转并随物件半径收拢，在恢复事件处点亮。元素反应与弹体相碰读取双方颜色，连续反应以 0.22 秒为间隔，静默状态跳动不重复播放。

`systems/fx/spell_lines.gd` 负责造型，`spellwork.gd` 复用网格、材质和实例。短时效果上限为 32 个，粒子预算低于 0.8 时为 16 个。格挡用独立实例保证在队列满时仍可读。粒子、音效、火场和原有技能实体沿用各自生命周期。低画质的近景火舌在 11 至 17 米间淡出，24 米内单次大爆炸在现有粒子槽有余量时保留完整外形。

### Contact and readability

Charm strokes alternate for 0.22 s, then finish the phrase in 0.26 s, leaving space before the next 0.33 s input beat.
The small hit uses its own paper spark recipe. A high airborne water hit throws spray along the deflected normal.
An additional crown requires water, walkable ground, or a supported surface within 1.95 m below the contact.
Its six-row sheet, broken crest and attached jets share a mesh. The crest rises and folds while the ring keeps
widening. Secondary bodies get droplets on first wetting. Soaking the caster still enables reactions.
The active camera bounds the decorative contact radius for quill, water, ice, fire and bolts. Spell reach,
area rings, cost, damage and collision are independent of this presentation limit.

自动检查见 `tests/test_spellwork.gd`、`tests/test_magic.gd` 和 `tests/test_fx.gd`。离屏实机用 `tools/look/folio_take.gd` 搭配 `--folio=0` 到 `--folio=4`。五组依次是对敌连射、岩柱与陨石、风暴与月穹、防御与日轮、月术和木箱修复。拍摄时会安排出手时机、敌人和镜头。命中和伤害仍由游戏结算。
