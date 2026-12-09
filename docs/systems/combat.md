# Combat

Round 2 port of the web combat (web main 2.1.0: `src/combat/*`, `src/story/fran-spar.js`, the guardian moves of
`src/gameplay/page-lessons.js`, the beam struggle of `src/spells/beams.js`, the floating labels of `src/fx/text.js`).
Numbers, brains and events are the web's; the three.js structure is not.

| file | what (web source) |
|---|---|
| `systems/combat/combat.gd` | the system `G.sys("combat")`: foes, damage, kill, lock-on, timers, hit-stop, the update loop (`combat.js`) |
| `systems/combat/foe.gd` | `Foe`: one enemy — body, statuses, movement, telegraphed attacks (`enemy.js`) |
| `systems/combat/foe_body.gd` | the bodies: creature GLBs + clips, procedural pages / mud / flame, humanoid `Actor`s (`creature.js`, `bodies.js`) |
| `systems/combat/types.gd` | the foe table (numbers) and movement helpers (`types.js` + the journey overrides) |
| `systems/combat/beasts.gd` | brains: paper, blob, wolf, moth, wisp, golem, froststag, embersnake (`beasts.js`) |
| `systems/combat/rogues.gd` | brains: caster, raider, thief (`rogues.js`) |
| `systems/combat/guild.gd` | the antiquarian guild, disguise and reveal (`antiquarians.js`) |
| `systems/combat/wards.gd` | wards, poise / stagger, elite affixes (`wards.js`) |
| `systems/combat/pacing.gd` | committed wind-ups, flinch, hit feedback, rally, phase 2, perfect dodge, parry, fling (`pacing.js`) |
| `systems/combat/attacks.gd` | telegraphs, melee arcs, shockwaves, sky falls, `hurt_player` (`attacks.js`) |
| `systems/combat/shots.gd` | foe projectiles: bolt, volley, lightning, rock barrage, star rain, seal, counter-cast (`patterns.js`) |
| `systems/combat/beams.gd` | beams of both sides, the guard catching a beam, the 对波 struggle (`beams.js`) |
| `systems/combat/combo.gd` | combo meter and fight rating (`combo.js`) |
| `systems/combat/encounters.gd` | camps, named elites, roadside roamers, shore ring, air ambushes, the pickpocket, calm (`encounters.js`) |
| `systems/combat/spawner.gd` | waves (`spawner.js` WAVES) |
| `systems/combat/trials.gd` | the clearing trial (`trials.js`) |
| `systems/combat/spar.gd` | Fran's spar bouts, story and recall (`fran-spar.js` + the duel engine parts it uses) |
| `systems/combat/guardians.gd` | page guardians: wake, banner, beam and volleys (`wilds-pages.js` spawnGuardian, `page-lessons.js` moves) |
| `systems/combat/ctext.gd` | floating combat text, web #47 look (`fx/text.js` kinds dmg / word / call) |
| `systems/combat/cfx.gd` | combat's own small effects: ground warnings, rings, bursts, starbursts, flashes |
| `systems/combat/wildlife.gd` | the world's animals: spots, wander / graze / rest, shying, scares (`wildlife.js`); never targets |
| `systems/combat/stage.gd` | staged off-screen captures (`--combat-stage`), never loaded in play |

## API — `G.sys("combat")`

Everything copes with absent systems (`G.sys(...)` null). Times are game seconds (`combat.time`, scaled by
`Engine.time_scale`; hit-stop freezes it).

### Read

- `enemies: Array[Foe]` live foes (not the dying). `time: float` combat clock.
- `lock_target` (Foe, a lock extra, or null): has `pos`, `height`, `radius`, `dead` — the player, camera and ui read it.
- `lock_extras: Array` non-foe lock targets (`{pos, height, radius, lock_range, dead}` objects; Fran in the spar).
- `in_combat: bool` (music, touch lock): a spar / guardian / trial runs, or an aggro foe within 30 m in the last 4 s.
- `calm: bool` (story scenes, dialogue, cutscene, eclipse: foes stand down, nothing new spawns). Set from the mode
  every frame plus `story_calm` (story sets it while it needs quiet).
- `combo` (`{count, style, rank, best, t, fight_style, kills}`, `rank_name(r)`), `encounters`, `trial`, `spar`,
  `struggle` (the live 对波 or null: `{v, t, mash}`), `shots` (live foe projectiles, see below).
- `TYPES` (the foe table), `counter_of(el) -> Array` (`[primary, secondary]` answer of a ward element).

### Damage in (magic, props, anything that hurts a foe)

`hit(target, info) -> float` — the web `combat.damage(e, amount, info)`; returns the HP damage dealt (0 when nothing
landed). `target` is a `Foe` (Fran in the spar is one too: type `fran_spar`, see Story).

`info` keys (all optional except `amount`):

| key | meaning |
|---|---|
| `amount` | base damage before the foe's multipliers |
| `element` | `fire water ice wind thunder earth sun moon` (sun = her charm stream / light) |
| `source` | who dealt it: the player node (`G.sys("player")`), a Foe, or null. Her hits must pass the player so combos, poise (charm ×0.6), hit-stop and the "her hit" rules work |
| `kind` | `charm` (the bullet stream), `spell` (default), `big` (charged form), `beam`, `melee`, `prop`, `fall` |
| `dir` | Vector3 push direction (else away from the source) |
| `heavy`, `shatter` | heavy blows / a shatter reaction (poise ×1.8 / ×2, golem shell, baked mud) |
| `reaction` | the reaction id that produced this hit (`steam`, `melt`, `conduct`, `freeze`, `shatter`, `mire` …): ward ×2 when it matches, poise ×1.6, combo +3, the pop rule of the text |
| `fusion` | a fusion (合咏): cracks any ward ×3 |
| `mult` | an extra multiplier the caller already applied (gold number when > 1) |
| `dot` | damage over time (no flinch, no text pop, no hit-stop) |
| `status` | `{id: seconds}` statuses to add (see Statuses) |
| `power` | element power (shock stun, status strength) |
| `silent_text`, `silent_hit`, `force` (skip type scaling and boss gates), `by` (kill cause) | |

Also `damage(foe, amount, info)` (same thing, web signature), `kill(foe, by, {silent, no_drop})`, `despawn(foe)`.

### Statuses (what magic reads for reactions)

`foe.status: Dictionary` — status id → seconds left: `burning`, `wet`, `frozen`, `shocked`, `muddy`, `chilled`,
`unbalanced`. Combat ticks them down and applies their effect: `burning` deals `def.burn_dps` (fire DoT through `hit`,
web 6 dps default; immune types skip it), `frozen` stops movement and animation and cancels the wind-up, `shocked` stuns
0.5 + 0.4·power s, `muddy` ×0.45 and `chilled` ×0.7 stride (web reactor speedMul). `wet`, `unbalanced` have no effect of
their own: magic reads them to pick reactions. Add with `add_status(foe, id, sec, power = 1)` (honours `def.immune`) or
`hit(..., {status: {...}})`; magic may also write `foe.status` directly. `foe.frozen` / `foe.burning` are the getters.
`statuses_of(foe) -> [{id, t}]` for the ui marks.

### Foe — `systems/combat/foe.gd`

Fields (snake_case of the web's; the ui accepts both): `id type def pos vel move home yaw hp max_hp radius height
material (shade|paper|stone|flesh) fly hover boss dead held stun_t iframes aggro dormant camp wave persistent data
ward ({el, hp, max, regen, down_t} or null) poise poise_max exposed_t elite affixes named rallied phase2 last_hit_t
atk (the telegraphed attack or null) status team ("enemy") lock_range node actor`.
Methods: `center() -> Vector3`, `stun(sec)`, `attack(name, windup, recover, fire, {tell, during, cancel, lock})`,
`stop_attack()`, `face(x, z, dt, rate)`, `play(state, opts)`.

### Foe projectiles — `combat.shots`

Foe bolts live in combat (not in magic): `shots` is an Array of dictionaries `{id, pos, vel, radius, el, team, alive,
damage, power, owner, data}`. They hit her through `player.take_damage`, are blocked by her guard from the front and
reflected when the guard was raised within 0.25 s (`spell:clash {result: "block"|"reflect", defender}`); a reflected
shot flies back as a player shot and damages foes through `hit`. Magic, to make her spells meet foe bolts mid-air:
iterate `combat.shots`, and on contact call `combat.clash_shot(shot, el, pos)` (combat releases the shot, draws the
clash and emits `spell:clash {result: "clash"}`); combat does the same from its side against `magic.projectiles` when
magic offers that list (objects or dictionaries with `pos`, `vel`, `el`, `team`, `alive`, `radius`) and calls
`magic.clash(proj, shot)` if magic has it. Counter-casts and the bandits' shields aim at `magic.projectiles` too.

### Beams and the 对波 struggle

`beam_start(cfg) -> Dictionary` (handle; `beam_stop(h)`): cfg `{caster, team, power, origin, dir, target, track,
duration, strength, color, el, free, len}`. Foe beams track her; her beam (magic's 天照 big form) aims where she aims.
Ticks: a foe beam damages her, hers damages foes (`hit`, element sun). Her raised guard facing a foe beam answers with
a free beam of light (`beam:guard`); two opposed beams lock into the struggle: `G.ui.struggle({value})`, mash the
attack action (combat reads `input.pressed("attack")`, or call `beam_mash()`); the loser's caster takes a 60-damage
blast. Events `beam:struggle {state: start|end, winner, loser, why}`.

### Guard, dodge, parry (read from the player)

Combat reads `player.guarding` (rising edge = guard raised; its age is the perfect window, 0.25 s) and the
`player:dodge` event (0.45 s window), so magic's guard spell only needs to call `player.play_action("guard")` /
`("guard_end")` as now. A melee or shockwave blow met by a fresh guard facing the attacker is parried (「弹开了！」,
exposed 2.2 s); one that finds her in dodge i-frames opens the attacker (「看破！」, 1.8 s), `enemy:read {enemy, parry}`.

### Story, activities, tests

- `spawn(type, pos, opts) -> Foe`: opts `{aggro, persistent, camp, wave, hp, hp_mul, dmg_mul, speed_mul, yaw,
  element, ward_el, def, snap = true, no_appear, node}` (`node`: wear a body someone else owns, never pooled or freed;
  `def.actor_path` names a humanoid's GLB outside `models/chars/`).
- `await spawn_wave(id | list, pos, opts) -> bool`: ids from `camps.WAVES`, or a list `["paper", ["wolf", 2]]`.
  `true` when every member is beaten; `false` when it is called off (`C.clear()`, a member despawned). An unknown id
  logs an error and resolves `true`.
- `await start_spar(opts) -> String` — Fran's bout, the fight engine of the web `fran-spar.js`. opts
  `{mode: "story" | "recall", fran (her story Actor, else combat builds her from journey/fran.glb), pos (the arena
  centre, anchor franTrial), log ({hits fired blocked reflected dodged taken attempts}, updated in place), lessons
  (spar_lessons object or null), hold (Callable → bool: she rests while true), duel (the story's bout: phase hp stage
  pattern are mirrored into it; found by itself when the story's spar called), test_win}` → `break | yield | hold`,
  `""` when stopped. `stop_spar()` ends it. Combat counts `hits fired taken`; while the story's spar runs the bout it
  counts `attempts dodged blocked reflected` itself, so combat leaves those four alone. Fran is a Foe (`fran_spar`):
  `hit` reaches her, her damage is taken in the def's filter (no numbers, combo, poise or knockback). Lessons hooks:
  `on_hit(open)`, `allows(phase)`, `min_hp(d)`, `holds`. Events `spar:phase {phase}`, `spar:broken {pattern}`,
  `spar:tumble`; the story emits `spar:end` and keeps franResult.
- `await start_trial({pos}) -> Dictionary` — 星尘试炼: `{result: "clear", time, best, clears, record, reward}` |
  `{result: "fail" | "left", time}` | `{}` (could not start). `trial` is the running one. Events `trial:start`,
  `trial:end {result, time, best}`.
- `wake_guardian(site, at = Vector3.INF, delay = 0.0) -> Foe` — a page guardian (site = a `wilds.PAGE_SITES` id or
  row; `at` INF = the web rise point by the seal; `delay` > 0 runs the waking first and returns null, the foe then
  comes with `wilds:guardian`). `guardian_recede(foe, quiet = false)` sinks it back (no death, no drop). Queries on
  `guardians`: `foe_of(id) phase_of(id) name_of(id) center_of(id) ring_lit(id) is_active()`. Events
  `wilds:guardian {id, el, enemy}`, `guardian:won {id, el, pos, enemy}`, `guardian:recede {id, el, quiet}`.
- `encounters`: `armed()` (camps spawn once quest "apprentice" is done, or `force_armed`, or `--foes=1`), `calm()`
  (story busy, the finale, dialogue, the spar, the eclipse crossing), `stats()`, `force_ambush()`, `force_thief()`.
  Events `combat:ambush {kind, count}`, `combat:firstMeet {type}`, `combat:elite {id}`, `combat:campCleared {id}`.
- `make_elite(foe, affixes)`, `cycle_lock()`, `nearest(pos, r, filter)`, `within(pos, r)`, `after(sec, fn, owner)`,
  `hitstop(sec)`, `text(pos, s, o)` (floating text: `kind` dmg | word | call, `target`, `color`, `size`, `dur`; the
  labels themselves are `ctext`), `clear()`, `stats()`.
- Switches: `camps_enabled`, `force_armed` (spawn camps before she left home), `story_calm`.
- Save: combat is a save-flow system. `start(loaded)` restores the web fields of the journey —
  `state.combat = {cleared: {camp: playTime}, elites: {id: playTime}, seen: {type: true}, trials: {best, clears}}`,
  `state.defeated`, `state.stats.kills` — and `save:collect` writes them back. Play time and her pouch (the thief,
  the trial's dango) come from the save (`state.playTime`, `item_count` / `add_item`).

Events (web names): `enemy:spawned {enemy}`, `enemy:aggro`, `enemy:hit {enemy, amount, element, pos, by, dot,
countered, exposed, reaction}`, `enemy:killed {enemy, type, pos, by}`, `enemy:ward {enemy, state, el}`,
`enemy:stagger {enemy, interrupted}`, `enemy:interrupt`, `enemy:read {enemy, parry}`, `enemy:rally`,
`enemy:phase {enemy, phase}`, `enemy:knocked {enemy}`, `enemy:thief {enemy, state}`, `combat:rank {rank}`,
`combat:rated {rank, style, kills, bonus}`, `spell:clash`, `beam:guard`, `beam:struggle`, `guild:reveal {enemy}`,
`encounter:revealed {faction, enemy}`, `encounter:trapResolved {faction, enemy, pos, hit}`.

Listens: `spell:cast {caster, spell, pos, team}` (guild reveal, the spar's answers), `player:dodge`, `player:damaged`,
`element:applied`, `save:collect`.

### Captures

`tools/godot.sh --path . --resolution 1x1 --position -30000,-30000 -- --offscreen --combat-stage=pack,clash,guardian`
stages a wolf pack, a beam struggle and a guardian waking at the web trailer's spots and saves
`.tmp/shots/combat_*.png` (`systems/combat/stage.gd`, loaded only with that flag).

### Tests

`tests/test_combat.gd` (core: numbers, the damage pipeline, wards and poise, rally and phase 2, parry and dodge, foe
bolts, combo, a pack, beams and the struggle, every type alive) · `test_combat_rogues.gd` (rogues; the guild part of
web `guild-logic.mjs` 1:1, the costume never leaking into a pooled body) · `test_combat_journey.gd` (camps, elites,
sprinkles equal to the web's spots, waves, the trial, save round trip, the guild camps of `guild-logic.mjs`) ·
`test_combat_spar.gd` (movements, answers, break / yield / hold, the recall beam and 对波, stop) ·
`test_combat_guardians.gd` (all six sites: hp, wards, affixes, recede and re-wake, beam and volley timings, won) ·
`test_combat_wildlife.gd` (every kind's numbers, models and clips, scare radii, alert → flee, cows and dogs, the cap,
far animals asleep and pooled, never a target).

## Numbers carried over

All from the web (main 2.1.0); the test files check the ones marked ✓.

| foe | hp | poise | stagger | speed | sight | notes |
|---|---|---|---|---|---|---|
| paper 流浪书页 | 110 | 40 | — | 3.8 | 12 | fire ×3, wind ×2, burns 30 dps for 2.5 s ✓ |
| blob 泥沼团 | 240 | 95 | — | 1.9 | 12 | earth ×1.3; splits into two blob_small (75 hp, poise 28) |
| wolf 荒原狼 | 240 | 100 | 1.2 s | 7.0 | 18 | packs flank; fire scares them (2.2 s, then 6 s brave) |
| moth 啄星蝠 | 220 | 70 | — | 7.0 | 22 | flies at 3.4 m, ranged, wind ×1.4, conducts |
| wisp 迷路的灯火 | 60 | 10 | — | 2.6 | 14 | immune to fire/burning, water ×4, wind ×2 |
| golem 隘口石卫 | 950 | 360 | 1.8 s | 2.0 | 16 | stone shell 320 (thunder / earth / heavy), wind ×0.4 ✓ |
| froststag 霜角鹿 | 520 | 210 | 1.6 s | 4.6 | 18 | ice ward 50 % of hp, regen 14/s, fire ×1.3 |
| embersnake 余烬蛇 | 470 | 185 | 1.5 s | 2.8 | 16 | fire ward 50 % of hp, regen 13/s, water ×1.3, ice ×1.2 |
| caster 拦路魔法使 | 440 | 175 | 1.3 s | 3.8 | 22 | volleys + six signature casts, counter-casts, shield, sidestep ✓ |
| raider 黑帚强盗 | 640 | 130 | 1.3 s | 3.6 | 30 | on the broom: swoop 10 (knock 6); wind / thunder / heavy / a stagger knock him off (stun 2.2 s, open 3.5 s, back up after 8–11 s) ✓ |
| thief 扒手魔女 | 64 | 22 | — | 4.4 | — | sneaks at 6.6 m/s, grabs 22 % (6–45) or a dango, flees at 17.5 m/s; a catch gives it back +15 ✓ |
| antiquarian 古玩商 (+ guard, lead) | 95 / 125 / 175 | | | 3.25 / 3.45 / 3.35 | | disguised; revealed by her outfit "elaina" within 10.2 m, a spell within 14 m or a hit; traps r 1.65 m after 0.7 s for 10 / 12 / 15; leash 18 m; height gate 2.8 m ✓ |

- Damage pipeline (`damage`): iframes → `damage_scale` → shade light → exposed ×1.5 → ward routing (the countering
  element ×2 into the ward, a matching reaction ×2, a fusion ×3, cap 360) → filters → knockback and flinch → statuses
  → rally / phase 2 → kill. Charm hits count ×0.6 on poise, heavy ×1.8, shatter ×2, a reaction ×1.6 ✓.
- Knockback is an impulse (docs/systems/physics.md): the web's Δv is for a wolf-sized foe (r .55, h 1); others get
  it × their mass ratio within .6–1.4. A knocked or leaping foe stops against walls and trunks (`wall_hit`: a ray
  from its waist along the tick's slide, bounce .25).
- Pacing ✓: rally at 40 % hp (elites 50 %, named 33 %), phase 2 at 66 %, perfect guard 0.25 s, dodge read 0.45 s,
  parry opens the attacker 2.2 s, a read 1.8 s. Camps hit at ×0.6 (`CAMP_K`).
- Foe bolts ✓: guard radius 1.45 m + the shot's radius, reflect within 0.25 s of raising the guard, else block.
- Beams ✓: 42 m long, ticks every 0.12 s, 22 damage per second; the struggle's loser takes a 60-damage blast (r 4.5 m).
- Combo ✓: ranks at 0 / 25 / 60 / 110 / 175 / 250 style, a 3 s window, the payout round(style × 0.09) stardust from
  rank 2.
- Streaming: foes beyond 62 m sleep; at most 24 active foes.
- Camps ✓: spawn within 88 m on foot / 120 m on the broom, rest past 150 m, respawn per row in play seconds; named
  elites +20 m / +30 m; camp elites 18 % over six affixes; roadside sprinkles seeded mulberry32(2207) — the same 42
  spots and 5 shore spots as the web, within 0.05 m; guild camps 2/2/2/3 foes (1/1/1/2 on phones and the low tier).
- Trial 星尘试炼 ✓: 5 rounds in a 10 m ring (spawns 0.25 s apart, hp ×0.9 + 0.05·round, no drops), breathers
  3 s / 2.2 s with +20 % hp and +30 % mana, fail at 1 hp, out of the ring past 34 m; reward 80 / 40 / 20 stardust and
  a dango on the first clear; best time to 0.1 s.
- Guardians ✓: hp = base hp × hpMul — wind 5280, thunder 2420 (the rogue caster), fire 4512, earth 6080, water 4320,
  ice 4160; wards 40 % of hp capped at 360; the beam 2.5 s after rising and again at phase 2; volleys of 3 bolts (fan
  0.5, 0.3 s apart, 8 damage) first at 6 s then every 10–13 s; recede when she is 60 m from the centre, blink back
  past arena + 14 m.
- Fran's spar ✓: story 105 hp, movements at hp 70 / 30 or 6 / 12 casts, hold after 20 casts, budgets 13 / 14 / 16
  (+5 for an answer), her bolts ×0.6; recall 480 hp, movements at 380 / 240 / 110 or 5 / 16 / 30 casts, hold 90,
  budgets 10 / 11 / 12 / 10 (+3), bolts ×0.8, a beam every 4th spell from movement 2; reflect window 1.6 s.
- Combat text (web #47): chips 0.62 s, numbers 0.85 s, big 1.25 s; lanes 0.5 m apart, up to 6 per target, merge within
  0.55 s; 48 pooled labels.
- Wildlife ✓: the 13 `camps.json` WILDLIFE spots, checked every 0.7 s — a spot fills when its edge is within 85 m of
  her and empties past 115 m, 22 animals at most; beyond 70 m they stand still. They roam within the spot's r + 18 m,
  off the water (koi only where the land is under -1.4 m). Each kind shies at its own distance, ×1.8 when she runs
  faster than 6 m/s or rides the broom: a 0.22–0.42 s freeze, then a 2.2 s zig-zag flight. Scares: her spells r 12 m
  (big forms 22 m) for 3.5 s, fire / thunder / earth on the ground r + 10 m for 4 s, a meteor 35 m for 6 s, a kill
  10 m; burning ground 2 m ahead. Hedgehogs curl, cows only mind her, dogs never shy and trot up to her.

## Not yet

- Out of scope (no story path reaches them in this game): the web's bosses (`bosses.js`: 胧牙, 灯喰蛾, 胧夜, 无明),
  rival duels (`duel.js`) and the witch trial (`witchTrial.js`).
- Wildlife: no collision against walls and trunks (the web's `world.resolveCollisions` has no client twin yet), no head
  turn toward her, no procedural reshaping of the herd animals, no pre-warmed pool (a kind's first spawn loads its
  model then). One deliberate change: a finished flight stops the animal instead of sliding on in its idle clip. Koi,
  foxes and stags have no spot in `camps.json`, so they appear only through `showcase()`.
- Magic (merged): her spells reach foes through `combat.hit`, foes see `magic.projectiles` (counter-casts, volley
  scans), mid-air clashes go through magic's projectiles → `combat.clash_shot`, her 天照 beam is combat's beam with
  `"mana": false`, and the wind caster's gust is a real `elements.apply`. Still waiting: the bandits' shield is
  `magic.cast("guard", "small", {caster: foe, team: "enemy", dir})` as in the web, but the client's spells keep one
  guard (hers) instead of the web's per-caster `guards` list, so combat only raises it once `spells.arts.guards`
  exists (until then the shield is null, as without magic). Fran keeps her own front shell.
- Waits on the wilds system: the seals and mechanisms call `wake_guardian(site, INF, 1.7)`, re-wake on return
  (`delay` 1.0) and do the page reward on `guardian:won`; the page-lessons coach beats.
- Camera: the guardian entrance asks `camera.angle(at, {dur})`, which the camera does not have yet (skipped).
- Player: `take_damage` has no `on_damage_floor` callback (web `P.onDamageFloor`); the spar and the trial watch
  `player:damaged` / hp instead, so a bout begun with her hp already at the floor never yields.
- UI: name plates should sit above the floating text (`combat.ctext.text_top(target)` / `text_px(top, depth, focal)`).
- Look: web-only effects with no client twin yet — the caster's aura emitter, rune circles, ground sigils, actor
  tints, Fran's lance-shaped bolts; they fall back to combat's plain bursts. Beams use the fx system's shader beam when
  `G.sys("fx").beam` exists, else combat's cylinder.
- Pacing probes: the web's `tools/journey/fight-pacing.js` and `spar-pacing.js` (a bot that streams charms and weaves
  her spells, time to kill / hits taken per foe) can run now that magic is merged; they are not ported yet. The numbers they
  measure (hp, poise, wards, pacing, the spar's MODES) are checked directly in the tests above.
- Untested live: the air ambush and the pickpocket spawning (only their gates are tested), shore and night spawns,
  the spar driven by the cast system's Fran.
