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
| `systems/combat/encounters.gd` | camps, named elites, roadside roamers, shore ring, air ambushes, the pickpocket, calm (`encounters.js`); where a foe may stand |
| `systems/combat/tricks.gd` | what foes do for one another: turns, one trick per kind (`data/foe_roles.json`) |
| `systems/combat/named.gd` | the move only this one has: the five named foes |
| `systems/combat/guardian_moves.gd` | the move only this one has: the six page guardians |
| `systems/combat/goals.gd` | camps that are about something, and what they are like afterwards (`data/camp_goals.json`) |
| `systems/combat/goal_props.gd`, `stock.gd`, `paper_wall.gd` | the things that stand in camps, the things the tricks make |
| `systems/combat/contacts.gd` | bodies against walls, trunks, one another and her |
| `ui/screens/goal.gd` | the line under the compass that says what a camp is about |
| `systems/combat/spawner.gd` | waves (`spawner.js` WAVES) |
| `systems/combat/trials.gd` | the clearing trial (`trials.js`) |
| `systems/combat/spar.gd` | Fran's spar bouts, story and recall (`fran-spar.js` + the duel engine parts it uses) |
| `systems/combat/guardians.gd` | page guardians: wake, banner, beam and volleys (`wilds-pages.js` spawnGuardian, `page-lessons.js` moves) |
| `systems/combat/ctext.gd` | floating combat text, web #47 look (`fx/text.js` kinds dmg / word / call) |
| `systems/combat/cfx.gd` | combat effects, fall dials, pulses, glow quads, starbursts, shells and flashes. Burst and shake recipes come from the fx system |
| `systems/combat/falls.gd` | how a defeated foe goes down: beasts as Jolt bodies, the golem into stones, paper into pages, mud into clods, rogues slide and fade |
| `systems/combat/wildlife.gd` | the world's animals: spots, wander / graze / rest, shying, scares (`wildlife.js`); never targets |
| `systems/combat/stage.gd` | staged off-screen captures (`--combat-stage`), never loaded in play |

## API — `G.sys("combat")`

Everything copes with absent systems (`G.sys(...)` null). Times are game seconds (`combat.time`, scaled by
`Engine.time_scale`; hit-stop freezes it).

### Read

- `enemies: Array[Foe]` live foes (not the dying). `time: float` combat clock.
- `lock_target` (Foe, a lock extra, or null): has `pos`, `height`, `radius`, `dead` — the player, camera and ui read it.
- `lock_extras: Array` non-foe lock targets (`{pos, height, radius, lock_range, dead}` objects; Fran in the spar).
- Keyboard, pad and finger lock require unobstructed paths from both the camera and the casting hand.
  `cycle_lock()` scores unvisited enemies so that turning the camera cannot cause an endless two-way cycle.
  Already locked enemies behind cover retain framing for 0.72 s. During this interval `lock_obscured` switches
  the HUD to a barred amber ring and suspends homing. Leaving cover recovers the same lock. Staying behind
  cover releases it without selecting a bystander. Free shots can still hit terrain and ignite wood.
  Run `test_target_cover` for shoulder parallax, target switching, reacquisition and expiry.
- `finger_target(uv, previous, velocity)` returns a visible lock candidate at a normalized viewport position
  and sets `finger_pick.mark` to its projected centre. It shares range and state checks with `cycle_lock()`.
  Offscreen, hidden and occluded bodies cannot win or cast doubt on an eligible neighbour.
  The shared `finger_pick.gd` scorer measures the distance to the projected body segment and centre.
  Padding tapers from 8.8% to 6% of viewport height as the projected radius grows from zero to 14%.
  A target already accumulating dwell gets another 1.6% and a small score advantage to absorb tremor.
  Motion above 0.16 viewport heights per second biases the score towards the direction of approach.
  Lead is capped at 2.6% of height and never extends the search area. Speeds above 1.2 allow preview
  only. A score gap below 0.012 pauses selection between distinct neighbours. A nudge resolves it.
  Targets within 1.8% of the same sight line can be separated by depth. A miss preserves the lock.
  The [gesture controller](player.md#camera-casting) calls `finger_lock(target)` only when the dwell
  completes. It sets the same lock used by the camera and spells, or releases a repeated target.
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
  `join(foe, other)`: a foe born of another (a blob's halves) or called by it (a wolf's howl) counts wherever that one
  counts (camp, band, roadside spot, wave, trial) and goes when that goes.
- `make_elite(foe, affixes)`, `cycle_lock()`, `nearest(pos, r, filter)`, `within(pos, r)`, `after(sec, fn, owner)`,
  `hitstop(sec)`, `text(pos, s, o)` (floating text: `kind` dmg | word | call, `target`, `color`, `size`, `dur`; the
  labels themselves are `ctext`), `clear()`, `stats()`.
- Switches: `camps_enabled`, `force_armed` (spawn camps before she left home), `story_calm`.
- Save: combat is a save-flow system. `start(loaded)` restores the web fields of the journey —
  `state.combat = {cleared: {camp: playTime}, elites: {id: playTime}, seen: {type: true, trick_*: times met, goal_*: true},
  trials: {best, clears}, goals: {camp: {t: playTime, n: times done, tea: playTime}}}` (a save without `goals` loads as `{}`),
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
bolts, combo, a pack, beams and the struggle, every type alive, a defeated wolf thrown as a body and pooled in 3 s, the
golem breaking into stones, the low tier's old dissolve) · `test_combat_rogues.gd` (rogues; the guild part of
web `guild-logic.mjs` 1:1, the costume never leaking into a pooled body) · `test_combat_journey.gd` (camps, elites,
sprinkles equal to the web's spots, waves, the trial, save round trip, the guild camps of `guild-logic.mjs`) ·
`test_combat_spar.gd` (movements, answers, break / yield / hold, the recall beam and 对波, stop) ·
`test_combat_guardians.gd` (all six sites: hp, wards, affixes, recede and re-wake, beam and volley timings, won) ·
`test_encounters.gd` (nobody in a wall, flyers against walls, elites by sight) · `test_combat_tricks.gd` (every trick played,
and every answer to it; turns; the cue from outside the picture) · `test_combat_own_moves.gd` (the five and the six) ·
`test_combat_breaks.gd` (each of those moves broken off by a scene, a fall, a load, an open menu) ·
`test_combat_feel.gd` (parry and dodge pay, nobody stands inside another, no gliding) · `test_camp_goals.gd` (every goal
played, the quiet, the save, the four new places) · `test_combat_wildlife.gd` (every kind's numbers, models and clips, scare radii, alert → flee, cows and dogs, the cap,
far animals asleep and pooled, never a target).

## Passing a patrol

Only groups tagged `roadside` use the extra senses. Persistent, named, elite, boss, wave, disguised and
anchored foes keep their encounter rules. Ordinary patrols pause and turn on a glimpse, using facing, height,
staggered obstruction checks and noise. A clear view takes 1.25 s to confirm, a boost 0.5 s. Close contact and
taking damage still draw immediate attention. Breaking contact for 1.65 s after the recent-hit window lets
the group return home without a kill, clear or loot. Wings of light make no sound: a gliding witch is heard at 0.45 of
the distance, and seen as ever. While `veiled` is set (the heron's [knot](knots.md)) nobody sees her at all; a foe that was
after her looks where she was last.

Cruising up to 2.45 m above open water cuts the effective sight range to 31% and blocks random air spawns.
Boosting breaks concealment. Eligible air rolls now have a 9% chance. A patrol ahead only signals an ambush
once someone actually engages. A missed [spell](magic.md) can draw idle patrols toward its sound for 4.8 s,
with an eight-second cooldown and a 26 m home leash. `test_patrol.gd` exercises both decisions and real casts.

## What foes do together

`tricks.gd`, wild foes only (`fair()`): the story's waves, lessons, spars, trials and guardians fight as they were
written.

- **Turns.** At most two strike at arm's length and two from afar at the same time (`foe_roles.json` TURNS). Whoever has
  no turn steps back to 6.8 m and circles; its blow stays ready and comes as soon as there is room. A howl, a thread, a
  raised slab is no blow and takes no turn. Because they do not strike all at once, each blow weighs more the more of them stand round her: a lone foe's as much as ever, `weight` times that in a band of
  `crowd`.
- **One trick per kind**, never two within 2.2 s. Each is announced by a shape on the ground or in the air, a sound and a
  light, by its name over the foe, and each has an answer. The second time she meets one, a line of advice comes up; the
  first time she finds an answer it is written over the foe.

| foe | trick | what it does | answers |
|---|---|---|---|
| paper | 纸墙 `wall` | three pages (two with other foes about) line up behind a wall of leaves that stops light bolts; after 5.4 s it bows and rushes her | fire burns it and them, wind tears it, a guard at the last moment, walking round |
| blob | 泥弹 `sling` | a lobbed ball leaves a pool that drags and conducts | step off the mark, turn it back, fire bakes the mud |
| wolf | 长嚎 `howl` | the pack runs a fifth faster for 7.5 s and goes for her back | wind or a heavy blow during the howl |
| moth | 洒粉 `dust` | a dusted ally sheds light bolts | fire: the dust goes up, with everyone near |
| wisp | 借火 `lend` | a fire ward of 120 on an ally | the light itself, or water on the ward |
| golem | 立盾 `brace` | a wall of slabs (90) before the weakest; after 6 s the slabs come flying | round them; thunder, earth, a heavy blow, before they fly |
| caster | 牵线 `link` | a thread that takes three quarters of an ally's harm | his own bolt turned back, hurt him, stand something between them |
| raider | 飞钩 `hook` | pulls her six metres | a step aside; a perfect guard pulls him off the broom |
| froststag | 冰栅 `fence` | five spikes behind her, then the charge | fire, a heavy blow; he can run into them himself |
| embersnake | 钻地 `burrow` | under the ground, up under her | leave the ring; water or ice on the smoke brings it out |

- **The five named ones** (`named.gd`) have one move nobody else has:

| who | hp × | move | answers |
|---|---|---|---|
| 灰鬃 greymane | 7.0 | 伏草: lies down in the tall grass, goes round her and comes out behind her; two eyes light up first | the grass shows where he goes, a road hides nobody; wind, fire or any hit finds him |
| 鸦羽 crowfeather | 2.2 | 夺咒: a feather takes the element she holds and he casts it for 20 s | a perfect guard, one of his bolts turned back, or knocking him off the broom gives it back |
| 赤喉 redthroat | 2.6 | 地火: three rings of heat, one after another (in its second phase also from the outside in) | step into the ring that has just burst; wet feet |
| 苔背 mossback | 2.8 | 苔衣: its moss mends 2.4 % every three seconds | burnt or frozen moss mends nothing for 15 s |
| 白冠 whitecrown | 5.5 | 极光: twice, a curtain of northern light that lets nothing through; lances on an even beat | two lances turned back break it; else it fades after 14 s |

- **The six page guardians** (`guardian_moves.gd`): first after 9 s, then every 14-18 s, beside the beam and the volley.

| site | move | answers |
|---|---|---|
| pg_wind | 拨弦: five strings of wind, plucked one after another | stand between two; a guard in time sends the note back |
| pg_thunder | 引雷: a ring trails her for 2.9 s, then the bolt falls into it | lead it to his own feet |
| pg_fire | 烛阵: five candles burn down in 5.2 s and go up in fire | water, ice or wind puts one out: stand there; all five out leave it dazed |
| pg_earth | 起碑: four steles come up under her steps and stay about 10 s | keep moving; they are cover; thunder or stone breaks one, and the shards hit him if he is near |
| pg_water | 藏莲: it sinks, three leaves lie on the grass, one breathes | strike that one |
| pg_ice | 冰脊: three ridges of ice run at her | between two; fire stops one; its own charge ends in them |

  The grass lies down inside a guardian's ring while it is up (`world.set_grass_zone`), so the marks on the ground can be
  read.
- **From outside the picture**: a blow that begins behind the camera lights a claw at the rim of the crosshair on that
  side and is heard (`combat:cue`, `ui/screens/hud/cues.gd`).
- **Broken off.** A scene that begins, or her fall, ends every one of these moves at once and gives back what it took
  (`CombatTricks.clear`); what a foe who has forgotten her still has in the air does her no harm (`CombatAttacks.spent`).
  Under an open menu a fight stands still altogether: clock, shots, blows.

## Camps that are about something

Twenty-one of the 27 camps have one thing to do in them besides beating whoever is there (`data/camp_goals.json`
GOALS; four of the camps are new: three in the west, one above the coast). The line under the compass says it in a few
words with pips or a thin bar; the first time a kind of goal comes up, a tip says how. Doing it ends the fight:
whoever is left runs, the goal pays stardust once. Beating everybody still works and still pays what it always did;
the goal then stays to be done. Camps with nests or bells begin with one foe less; the late one comes when the first
has fallen, and the camp does not count as beaten before (`goals.owes(id)`).

| goal | what stands there | how |
|---|---|---|
| 烧 `burn` | three nests of torn pages | fire takes them, and the fire runs through the grass from one to the next; a nest still standing when a page has fallen hatches one more. Burning trees go out with the last nest; half a minute later meadow and crowns are green again, the ash stays |
| 放 `free` | two cages, foxes or lambs | 2.2 s with both hands at the lock (a blow, a step, a guard breaks it off); ice and then any blow; 60 of heavy blows |
| 拿 `steal` | the dealers' crate | 1.1 s; with nobody the wiser it pays half as much again and nobody runs |
| 守 `hold` | five stones round a ring of 4 m | 22 s inside it while they come in waves; the runes light up in gold one stone after another; outside it sinks, a stone once lit stays lit; full, it throws them all down |
| 静 `silence` | three bells on posts, 5 m up | 40 of anything, a stone at once; while they ring they call one more moth |
| 推 `topple` | three cracked columns | they fall the way she strikes them: 60 % of the life of whoever stands there, hers too |
| 暖 `calm` | three cold braziers | once all three burn, the frost-mad stags are deer again; water puts one out |
| 放 `cub` | a cage with a cub | the pack goes home with it |

A camp is got ready while she is still far off: from 176 m on its bodies and the pieces that stand in it are loaded on
worker threads and set up one a frame (`encounters._make_ready`, `goals.prepare`, `foe_body.stock`), hidden until all of it is
there; at the distance where a camp comes it is only shown. Where she turns up at once (a save, a teleport) it is made on
the spot. A band whose time comes while she is within 48 m and looks that way waits until she looks away.

Afterwards (`state.combat.goals {id: {t, n}}`, absent in older saves): for three days of play the place is quiet.
What she did stays to be seen (ash with green in it, open cages, lit stones, a bell in the grass, the column where it
fell), the camp's own fire burns with a kettle on it, she can sit down there ([campfire](campfire.md)), and animals graze
near it. Then somebody moves in again, and in 17 of the camps the trouble is another one
(`then` in the row): the nests of the moor become a ring to hold, the cages at the brook become nests. Settled again
within a day of that it pays half. Inside a camp the grass is trodden down, and the things stand clear of field walls,
fences, bushes and crops (`world.loose`) and out from under the trees where there is room. Events `camp:goal {id, goal, how, pay, x, z}`, `camp:step {id, have, need}`; her map shows
the camps she has come near (`wilds.add_marker_source`), `C.goals.list()` gives them all.

Real things the props come from: the stork nests of Alsace (twigs laid round and round), wicker dovecotes (the cages), the
picture and boundary stones of Gotland (the ring), Japanese fire-watch bells on their posts, the columns of Paestum, the
vine-stock braziers of Provence.

## Where a foe may stand

- `encounters.spot_ok(x, z)` is about the ground (slope, water, roads, houses), `encounters.room(type, pos)` about the body:
  `world.fit(pos, radius, height)` plus an elbow of 0.3 m. `place(type, x, z)` looks round the wished spot until both
  hold. Camps, elites, escorts, the roadside, the shore ring, waves and every blink (`wards.blink_spot`) use it, so nobody
  is born inside a trunk or on top of a wall.
- What flies is swept against walls, roofs and trunks like what walks (`contacts.gd`) and climbs over what is low.
- Elites notice by sight: `can_see` with the segment test, no longer by distance through a hill or a wall.

## Feel and defeat

What a blow, a wind-up and a defeat look like on top of the web's rules. Look and physical response only: damage,
hp, poise, timings and outcomes are the web's, and the tests above still hold.

- Frame clock: `combat.rt` / `rdt` is each frame's delta with the time scale taken out. Hit-stop and the guardians'
  slow beat run on it (they were on the wall clock: a slow frame ate them and a fixed-step take never showed them).
  The camera's jolts run on it too, so they play through a stop.
- Her own hits: 3+ damage (not a burn tick) gives a 35-70 ms stop, a shake and a camera jolt along the blow.
- A blow read in time pays at once (`pacing.reward`): a parry gives 14 mana, a dodge through a blow 9, a bolt turned back 7,
  a bolt dodged 4.5, and the small spell in her hand is ready again (not in Fran's bout). A dodge at arm's length slows
  time to 0.34 for a breath, a bolt to 0.52 (`guardians.dodge_beat`, off with the cinematic setting).
- Effects: combat bursts go to the fx system's recipes of the same name (sparks, dust rings, Jolt chunks near the
  camera, motes). The shake uses its trauma noise (same peak). Rogue casters show a rune circle in front of the wand (facing her) and a sigil under a walker while they cast;
  rallied foes, elites and rogue mages carry a slow drift of motes in their colour while they fight.
- Body language (`foe_body.gd` posture): a damped spring leans each foe at its feet and squashes its body over the
  clips: crouch and rear through the wind-up, stretch and lunge on the release, recoil away from each blow with a
  shudder while the stop holds, lean with a knocked slide with dust where the feet scrape, squash and dust on landing,
  a slow wobble while staggered. Heavy foes and bosses answer at 40 %; humanoids lean but never squash. Beasts with left
  and right hit reactions play the side the blow came from.
- Wall slam: a knocked foe that hits a wall faster than 3 m/s bursts dust and stone chips off it, squashes and
  rebounds, and thuds; when her blow sent it, a short stop, a shake and a camera jolt into the wall.
- Camera (`systems/camera/camera.gd`): `kick(dir, k)` jolts the lens along a blow (her heavy hits, parries, her being
  hit, wall slams), `punch(k)` pushes the FOV in for an instant (kills, heavy and exposed hits, parries, reads),
  `angle(at)` is the guardian entrance's low three-quarter shot of her and the guardian. Lock-on frames a target
  overhead by craning up and back with its height (her whole figure low in the frame, the target high, the look never
  tilted more than `LOCK_TILT` 0.3 rad above level, so the frame always holds ground) and has a dead zone and a capped
  turn within 3 m. Trailer takes opt in with `cam.rig_fx = true`.
- Defeat (`falls.gd`, capped by `data/quality.json` `foe_falls`: low 0 = the old shrink, med 3, high 6, ultra 8): a beast
  becomes a Jolt rigid box of its size, thrown by the killing blow (mass-scaled like knockback) and spinning, kept
  upright while its death clip lays it down; it lands with dust, bounces, slides, stops against walls and props and
  knocks debris about, settles, then shrinks away into motes. The golem breaks into its stones (debris-pool bodies
  that tumble and rest), a paper sprite bursts into fluttering pages, mud slumps flat and throws clods, a wisp scatters
  embers. Defeated rogues slide on with the blow (or drop from broom height) and shrink to the ground in motes. A
  taken foe is not in `combat.dying`; its node is back in the pool within 3 s. Nothing gory: bodies fade into light.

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
| raider 黑帚强盗 | 640 | 130 | 1.3 s | 3.6 | 30 | on the broom: swoop 10 (knock 6); wind / thunder / heavy / a stagger knock him off (stun 2.2 s, open 3.5 s, back up after 8–11 s); on foot he casts ✓ |
| thief 扒手魔女 | 64 | 22 | — | 4.4 | — | sneaks at 6.6 m/s, grabs 22 % (6–45) or a dango, flees at 17.5 m/s; a catch gives it back +15, a fall into deep water too; when the story goes on first the purse is left as it was ✓ |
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
- Camps ✓: the web's 23 rows plus the four of `data/camp_goals.json`; spawn within 88 m on foot / 120 m on the broom, rest past 150 m, respawn per row in play seconds; named
  elites +20 m / +30 m; camp elites 18 % over six affixes; roadside sprinkles seeded mulberry32(2207) — the same 42
  spots and 5 shore spots as the web, within 0.05 m (the one 25 m from a wayside fire stays empty, `FIRE_CALM`); guild camps 2/2/2/3 foes (1/1/1/2 on phones and the low tier).
- Trial 星尘试炼 ✓: 5 rounds in a 10 m ring (spawns 0.25 s apart, hp ×0.9 + 0.05·round, no drops), breathers
  3 s / 2.2 s with +20 % hp and +30 % mana, fail at 1 hp, out of the ring past 34 m; reward 80 / 40 / 20 stardust and
  a dango on the first clear; best time to 0.1 s.
- Guardians ✓: hp = base hp × hpMul — wind 5280, thunder 2420 (the rogue caster), fire 4512, earth 6080, water 4320,
  ice 4160; wards 40 % of hp capped at 360; the beam 2.5 s after rising and again at phase 2; volleys of 3 bolts (fan
  0.5, 0.3 s apart, 8 damage) first at 6 s then every 10–13 s; recede when she is 60 m from the centre, blink back
  past arena + 14 m. Their own moves are not the web's (above).
- Fran's spar ✓: story 105 hp, movements at hp 70 / 30 or 6 / 12 casts, hold after 20 casts, budgets 13 / 14 / 16
  (+5 for an answer), her bolts ×0.6; recall 480 hp, movements at 380 / 240 / 110 or 5 / 16 / 30 casts, hold 90,
  budgets 10 / 11 / 12 / 10 (+3), bolts ×0.8, a beam every 4th spell from movement 2; reflect window 1.6 s.
- Combat text (web #47): chips 0.62 s, numbers 0.85 s, big 1.25 s; six rows per target, merge within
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
- Player: `take_damage` has no `on_damage_floor` callback (web `P.onDamageFloor`); the spar and the trial watch
  `player:damaged` / hp instead, so a bout begun with her hp already at the floor never yields.
- Look: web-only effects with no client twin yet — actor tints and Fran's distinct lance silhouette. Her non-ice bolts use the shared core. Beams use the fx system's shader beam when
  `G.sys("fx").beam` exists, else combat's cylinder.
- Pacing probes: the web's `tools/journey/fight-pacing.js` and `spar-pacing.js` (a bot that streams charms and weaves
  her spells, time to kill / hits taken per foe) can run now that magic is merged; they are not ported yet. The numbers they
  measure (hp, poise, wards, pacing, the spar's MODES) are checked directly in the tests above.
- Defeat: bodies are upright boxes under the death clip, not limb ragdolls; a raider's broom does not fall as a body.
- Untested live: the air ambush and the pickpocket spawning (only their gates are tested), shore and night spawns,
  the spar driven by the cast system's Fran.

## Creature movement, timing and effects

A circular fall uses one pooled dial (`fall_dial.gd`). At onset it samples the eight
compass points once and rejects extreme height differences between floors. The rim
stays at the hit radius through the whole windup. A moving front measures time,
and twelve short vanes protrude above vegetation. See `test_fall_dial.gd` for
shape, lifecycle and the lesson's manually driven countdown.

A windup owns its warning through `Foe.attack_id`. The reusable warning slots in `tells.gd` sample terrain
when the attack starts. The 24 slots are independent of cosmetic hits. Release follows firing, interruption,
replacement, dormancy or death. Timings come from the attack clock. A short blocked charge still gets a disc.

- A wolf commits to the position at the start of the tell. Time the 0.40 s crouch in the clip so it
  leaves the ground at release, and scale the aerial part by the drag-limited distance to the paws.
  Check the bite during flight, before the recovery consumes the frame. An interruption cancels it.
  The bat folds upward after its low pass. A wall interrupts the dive and only damage can drain mana.
- A horizontal capsule along the spine keeps galloping wolves and stags off the player. Its front
  clearance follows the pose, including the landing. The contact keeps the tangent, sweeps the creature
  against scenery and leaves the player and camera alone. A stag pulls up after a successful charge.
  To inspect actual skinned vertices with attached ornaments, use the take command below with
  `--take=res://tools/audit/melee_fit.gd` and `--battle-view=wolf`, `charge` or `moth`. The last frame
  reports overlaps inside a 29 cm radius, 3–168 cm above the feet. This checks the central body under
  controlled conditions. Loose sleeves, hats, moving players and other terrain need separate checks.
- The wolf and stag use the same rounded run in simulation and in the warning shader. The width
  is measured from the attack arc. The real terrain sweep cuts it off at an obstruction. The moving
  mark bends the meadow in discrete slices using the existing wake field. No extra scene pass.
  A circular stamp, two curved fangs or a moving set of three scratches distinguish the different
  forms without relying on colour.
- The snake faces its marked sector for a 0.75 s windup. Interrupting the snap removes the hit.
- The frost stag telegraphs a route using the same cylinder sweep as its charge. A head-on wall hit
  gives 0.82 s stun and at least 1.35 s exposure. Sidestep to lure it into masonry.
- Ground slams sample local elevation for the jump check. Their expanding edges tilt to the local terrain
  and emit a physical blast. Damage is evaluated on release. The trailing ice and stone have no extra hit.
- A projectile checks the solid segment before the guard, then clips its return launch against cover.
  The gold core identifies a perfect reflection. Beam expiration clears the owner's matching handle.

`regalia.gd` fits original geometry to the existing five rigs in rest space. Guardians sharing a rig also
share its mesh. The golem drops its mantle when the armour breaks. Other crests brighten on commitment
and dim on a broken ward. `patterns.gd` builds slash, wave, guard, wake, shattering shell and impact meshes. A broken shell opens from its actual radii using 110 moving panes (48 on low), all in a single slot. `impact.gd`
budgets 22 simultaneous accents (10 at low particle density). `spellhead.gd` supplies up to 48 faceted
cores (24 on low). Excess bolts keep their halo and their hit test.

The visual studies used [a wolf attack](https://game.xiaomi.com/viewpoint/1328564773_1612753980983_13)
for the open dodge lane, [a frost attack](https://www.hoyolab.com/article/167678) for the
spacing of the outer spikes and [a luminous arc](https://gamewith.jp/genshin/article/show/546114)
for the leading edge. [A spell in the anime](https://scarlet09libra.hatenablog.com/entry/2020/12/01/201909)
informed the contraction towards a small bright centre. These are still-frame references.
The meshes and shaders live in this project.

### Replay

Run `tests/test_battle_field.gd` with the regular headless runner. For a three-second directed view use
the following command with a fresh output directory. Modes are `stone`, `frost`, `wolf`, `charge`, `snake`,
`moth`, `reflect`, `break`, `time` and `crate`. The director sets positions and cues, enables invulnerability
and uses a fixed camera path. The reflection stages a bolt and a guard. The break uses a fire spell and
a scripted second fire hit through the damage API.

For a continuous seven-second run use `--battle-view=play`. It enables the default camera and HUD,
prepares fire and guard, then drives only standard controls after releasing the stag. It leaves damage,
AI, aim assist, cooldowns and mana consumption in play. The fixed step is for visual comparison.
It does not measure interactive frame rate.

```sh
tools/godot.sh --path . --fixed-fps 60 --disable-render-loop --disable-vsync \
  --resolution 1x1 --position -30000,-30000 -- --offscreen --size=1280x720 --nosave \
  --take=res://tools/look/battle_take.gd --take-out=.tmp/battle/charge --battle-view=charge
```

## Contact and defense feedback

`feedback.gd` belongs to combat. Damage resolves on the simulation tick. Every target still receives
its own damage, recoil, positional sound and text. For the player, the strongest accepted contact
in a frame wins in this order, from highest priority to lowest.

| Result | What the player sees or hears |
| --- | --- |
| Defeat | A gold star above a split hit mark and a high paired chime |
| Ward break or shatter | Split cyan strokes, a low impact and a chime |
| Exposed, amplified or fused | A gold split mark and a lighter chime |
| Heavy | A firmer elemental cross, bass and a bounded lens push |
| Light | A short cross and a dry impact |
| Ward still up | Four tangential strokes and a glass tick |

A stronger event can replace the current one immediately. Repeated confirmations wait 90 ms,
or 190 ms for a beam. Damage over time, field ticks, silent hits, immunity and hits from other
sources cannot confirm the player's attack. A charm dealing at least 8 gets a 16 ms stop.
The larger impact tiers still use 30, 60 and 90 ms, with a 35 ms minimum for exposed non-charm
hits. `--nohitstop` leaves the feedback active. The real-time clock advances the HUD through a stop.

A blocked front hit uses the guard cue. A hit behind the shield can still show its direction.
Parries, reflected projectiles and perfect dodges have separate responses. `combat:cue` carries
`kind`, `color`, `strength` and a world-space `direction`. No foe reference survives in the cue.
Sparring reports only health lost after the lesson floor and budget. The tutor's own shield
gives an outgoing ward cue. Ending a lesson never awards a kill or a combat combo.

`tests/test_feedback.gd` covers input, casting, confirmed contact, defense, projection, sound and
camera settings. For a second seven-second take, use `--battle-view=chain` with the command above.
It stages a 125 HP wolf at dusk, lets the AI choose and execute its attack and uses the standard
controls for water, ice and charged lightning. Both control takes use normal player health and mana.
