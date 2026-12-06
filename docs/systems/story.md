# Story: quests, dialogue, cast, scenes, spar, onboarding

Port of the web journey's three chapters (round 2: episodes one and two at web 2.1.0; round 4: episode two retold
in 30 steps, episode three 「如花般的少女」 and free travel, web 079f11a: `src/story/*`, `src/core/interact.js`,
`src/gameplay/onboarding.js`, the eclipse clock of `src/world/journey-weather.js`). Same steps, guards, numbers and
locale text as the web; the web stays a three-chapter trial, the client is the full game: it has no trial end card
and no download entries, and the story goes on in the client's own story layer (below). `tests/test_story.gd` plays
the three chapters through to free travel.

| System | Script | What |
|---|---|---|
| `interact` | `systems/interact/interact.gd` | the "press E" registry (web `core/interact.js`): nearest hotspot in reach, HUD prompt, fires on interact |
| `cast` | `systems/cast/cast.gd` | the story people (web `episode-cast.js`): homes per step, streaming, facing, brooms, accessories |
| `quests` | `systems/quests/quests.gd` | the quest engine (web `quests.js`); step logic in `questdefs.gd` |
| `story` | `systems/story/story.gd` | the episodes (web `story.js`, the S): beats, outfits, providers, hotspots, update order |
| `onboarding` | `systems/onboarding/onboarding.gd` | the journal's notes: first-use coach cards (web `gameplay/onboarding.js`) |

Story helpers (children of the story node): `dialogue.gd` (web `dialogue.js`), `scenes.gd` (`episode-scenes.js`),
`spar.gd` + `spar_lessons.gd` (`fran-spar.js`, `spar-lessons.js`), `meteor.gd` (`fran-meteor.js`), `eclipse.gd`
(the eclipse clock), `stubs.gd` (stand-ins for combat and magic, see below).

Quest data (step ids, npc, anchor, action, prompt, grant) is the web's, converted: `data/gen/quests.json`. Text:
`story.*` keys of `data/gen/locales/zh_CN.json`.

## Update order

The story system's `_process` (only while `save.started`): `cast.tick` → `scenes.tick` → `spar.tick` →
`finale.tick` → `eclipse.tick` → `quests.tick` (the web's story update). Quest checks poll 4× a second in play.

## API — `G.sys("story")` (the web's S)

- `current()` → the tracked quest's step (Dictionary) or null; `current_id()`; `vars()` → its counters (saved);
  `chapter()` → 0 | 1 | 2 (the first chapter quest not done, `data/story/chapters.json` order) | 3 (free travel, with
  three chapters); `debug()`.
- `beats` (episode two, `mages_beats.gd`), `flowers` (episode three, `flowers_beats.gd`), `layer` (client story
  layer, `layer.gd`), `clock` (play clock, `play_clock.gd`).
- `finish_journey(skipped)` — the last chapter is over: 1.2 s later the epilogue and the credits (`run_epilogue`),
  then the banner and `free_travel()` (flag `story_free`, event `story:free`, saved). `skipped` (a test jump): no credits.
- `anchor(id) -> Vector3`, `near(p, r)` (horizontal), `ground(x, z, y_top?)` (the surface she would stand on),
  `target(step)` (stars / hoops / the NPC's spot / the anchor), `grant({spells, abilities, flags})` (never lowers a
  spell), `save()` (writes when a journey runs), `state()`, `flags()`, `story_state()` (`state.story`).
- `busy` (a beat is playing), `session` (bumped by each `start()`; awaits from an older journey bail out).
- `story_outfit()` / `sync_outfit()` — until `majo_finished` the story picks her clothes (`Wardrobe.story_outfit`): on
  load, at her naming and before every beat. While episode three runs it is `elaina` again (web `storyOutfit`); her
  own choice waits in `state.story.ownOutfit` and is worn again on `quest:completed flowers`
  (`restore_own_outfit()`). `--outfit=` wins. After the journey a loaded save wears her own choice.
- `begin_eclipse()` — the weather system's when it exists (`begin_eclipse()`), else `eclipse.gd`.
- `dialogue.play(id | lines, {npc, vars, cam, keep_cam, skippable, skip_all})` → awaitable `{id, result, choice,
  skipped}`. Scripts are locale arrays `story.dlg.main.<id>` / `story.dlg.side.<id>` of `{who, text, expr?, act?,
  choices?, do?, if?, goto?, label?}`; `dialogue.hook(id, fn(arg, ctx))`, `dialogue.cond(id, fn(arg, ctx) -> bool)`.
  Mode `talk` while it runs (back to `play` after), the camera frames a two-shot / over-the-shoulder.
  Events `dialogue:start {id}`, `dialogue:end {id, result}`.
- `scenes.star_pos(i)`, `scenes.hoop_pos(i)`, `scenes.burst(pos, color, scale)`, `scenes.shake(amp, dur)`.
- `spar.active`, `spar.memory` (the recollection), `spar.stats`, `spar.last`, `spar.lessons` (`.active`, `.state`),
  `spar.start(story: bool)`. `finale.active`, `finale.time`.
- `ui.providers` set by `start()`: `journal` (quests), `map_markers` (quest targets + `travel_notes` / `wilds` /
  `errands` `markers()` when those systems exist), `lore` (the journal notes of `JOURNAL_NOTES` flags).

Hotspots (interact): the current talk / object step (radius 3.5, priority 8, also from the broom), the recollection
at the trial ground once the journey is done (radius 4, priority 5), idle talks with mother / Fran / Saya after it.

## Chapters and free travel

`data/story/chapters.json` lists the chapter quests in order (today `apprentice`, `mages`, `flowers`); `layer.merge`
links each to the next (`next` / `prev`), so finishing one starts the next. Episode two's end grants `majo_finished`
and shows the ep2 banner; episode three's end grants `majo_paper` and, while it is the last listed chapter, runs
`finish_journey()`: the credits, then free travel. In free travel nothing is gated on an unfinished chapter (trials,
encounters and pages opened earlier stay open), the journal leads with the free-travel entry (`layer.journal_extra()`,
text `story.quests.free.*`) and the note `story.notes.story_free.*`. A later chapter added to `chapters.json` moves
the credits to its end: the quest before it then ends with the `story.ui.end` / `story.ui.road` banner instead.

## Client story layer — `S.layer` (`systems/story/layer.gd`, data in `data/story/`)

How the client adds its own story without the web repo: whole chapters, steps between the web's steps, places, people,
weather cues and journal notes, as data, with the text in `data/locales_client.json`. All files are optional.

| file | shape | what |
|---|---|---|
| `chapters.json` | `{chapters: [{n, quest}]}` | chapter order; the last one ends in the credits and free travel |
| `quests.json` | `{<quest>: {main, chapter, prev, next?, steps: [step]}}` | whole client chapters or side quests |
| `steps.json` | `{inserts: [{quest, after \| before, requires?, steps: [step]}]}` | client steps between web steps |
| `places.json` | `{<id>: {x, z, y?, face?}}` | anchors the bake does not have (`y` absent = the ground) |
| `cast.json` | `{<id>: {asset, tint?, hair?, set?, flyer?, homes: {"quest.step" \| "quest" \| "*": anchor}}}` | client people |
| `cues.json` | `{<step id>: [cue name \| {cover, rain, warmth, wind}, x, z, radius]}` | the story's weather by step |
| `notes.json` | `{notes: [flag]}` | journal notes (`story.notes.<flag>.title/.text`) |

A step: `{id, kind, anchor?, npc?, prompt?, dlg?, scene?, r?, broom?, points?, flag?, hour?, travel?, grant?}`.
Kinds: `talk` (interact by `npc` at `anchor` → dialogue `story.dlg.client.<dlg | id>` or `scene`), `object` (interact
at `anchor`, prompt `story.prompt.<prompt>`), `reach` (within `r` m, default 12; `broom: true` = on the broom), `visit`
(within `r` m of each of `points`, counted), `flag` (a save flag set elsewhere). `scene`: `res://…gd` or a name under
`res://systems/story/client/`, a script with `static func play(S, step, ok) -> void`. `requires`: `param:<name>`
(`--<name>` on the command line, or `layer.force[name] = true` in tests) or `flag:<name>`. Client step ids start with
`c_` (never a web id); the objective is `story.quests.<quest>.steps.<id>`.

API: `L.handles(step)` · `await L.play(step, ok)` · `L.anchor(id)` (INF when unknown) · `L.face(id)` ·
`L.weather_cue(step_id)` (the weather system asks it before its own table) · `L.chapter_index()` · `L.is_last(q)` ·
`L.next_quest(q)` · `L.notes()` · `L.journal_extra()` · `static L.force` · `static Layer.merge(defs, order, logic)`
(called at the end of `quests._build()`). `quests.rebuild()` rebuilds the definitions (after a switch changes).

Saves keep the step id (`state.quests[q].sid`) next to its index. On load the index is found again by id
(`quests.remap_steps()`); a saved step that no longer exists (a client step switched off, removed or renamed)
resumes at the step its insert row named (`after` → the step after it, `before` → that step).

Sample (the layer's proof): `c_sampleRest`, an `object` step after episode three's `meadow` — a rest on a stone at
the flower sea's edge (place `c_sampleStone`, prompt `story.prompt.c_sit`, two lines `story.dlg.client.c_sampleRest`).
It is off unless `--story_sample` is given; `tests/test_story_layer.gd` switches it on.

## Play clock — `S.clock` (`systems/story/play_clock.gd`)

Active play time per chapter in the save: `state.story.clock = {<chapter quest> | "free": seconds}`. It counts only
while a journey is played (mode `play` / `talk` / `cutscene`, tree not paused) with an input in the last 60 s (keys,
mouse beyond 2 px, pad, touch, the input system's virtual presses and stick). Title, boot, menus, the credits, a
paused tree and a minute without input are not counted. The time is frame time (time scale 1 in play).
At each chapter's end: one log line `[clock] chapter <n> <quest>: <s> s active`, and `state.story.clockEnd[quest]`.
Debug: F8 prints every chapter's time; `--playclock` also prints it every minute and shows it as a toast on F8 (text
`story.clock.debug`). Nothing shows a number to the player otherwise.
API: `K.seconds(q)` · `K.table()` · `K.key()` (the chapter counting now) · `K.active` · `K.poke()` · `K.report()` ·
`K.idle_limit` (60 s).

## Old saves

Saves from before the round-4 port (episode two in its old 14 steps, no step ids) are moved once
(`state.story.novelEdition`): `migrate_steps()` maps the old index through the old list (`OLD_MAGES`, web
`story.js`) to the same step id in today's 30 steps, keeping the counters. A save with episode two done is offered
episode three on load (journal + toast `story.ui.ep3`); nothing is replayed. Fixtures written by `main`'s own code:
`tests/fixtures/story/` (see its README).

## Episode two — `S.beats` (`systems/story/mages_beats.gd`, web `mages-beats.js`)

Quest `mages`, 30 steps (lake, wilds, gate, guard, signs, roofs, collision, repair, heal, inquire, jeweller, grandInn,
roofWindow, lodge, search, searchEnd, room, teach, course, stopStart, letGo, praise, bottle, wrists, residents, clue,
return, hat, lastNight, depart). `build()` puts up the city's props once, within 700 m of `CITY`: the two signs inside
the gate, shop plaques on the roofs, roof hatches, the cheap inn's hatch and ladder, the field shed with its bottle, the
night's glints, Saya's lantern, the moon (one billboard on the sky, as on the web) and the old witch's coin. The lessons
are played, not shown: stop dead inside the ring and kick off again (`STOP_RING`), let go of the broom at least
`LETGO_MIN` m up and call it back before the ground (twice), and the wind spell at the bottle. Progress goes into the
step's vars (`signs{id}`, `spots{id}`, `asked{id}`, `stops`, `drops`, `rattled`); the quest engine advances on its
checks (`questdefs.gd` `mages.*`). The flight course is the five rings from data (`scenes.gd`).

API: `reset(id, restore)` · `tick(dt)` · `targets(c)` → points or null · `count(map)` · `await heal()` · `await
ladder()` · `hour(name, fade)` → false when it is that hour already (dusk, night, morning, afternoon, dawn; sets the
flag `journey_sun_offset` and `sky.clock_offset`) · `stop_ring()` · `bottle()` · `built` · `plaques` · `glints` ·
`lesson`. Dialogue hooks: `coin`, `glow:who`, `pose:who=clip`. Numbers come from `data/gen/story.mages-beats.json`
(`ROOF_SIGNS`, `SEARCH_SPOTS`, `RESIDENTS`, `STOP_RING`, `LETGO_MIN`, `HOURS`), with the web's values as fallback.
The ladder ends 1.2 m below the hatch, so she climbs out instead of into the roof (the web clips).

## Episode three — `S.flowers` (`systems/story/flowers_beats.gd`, web `flowers-beats.js`)

Quest `flowers`, 15 steps (woods, canopy, snag, meadow, girl, crown, stopped, contraband, tour, inn, dawnGate, grey,
field, rain, paper). The deep wood flown under its canopy (light shafts to follow, a soft ceiling at 11 m, the branch
that hooks her hat), the flower sea opening out (a wake of petals behind the broom), the girl and her bouquet, the
guards of 塔冠之国 (the bouquet snatched, handed back, given up), the walk round the walls, the night at the inn, the
grey field half a day later, the walker in the rain, and half a year on the bookstall and the 魔法统合协会 paper
(`ui.show_newspaper()`, `ui/screens/newspaper.gd`). Progress goes into the step's vars; the quest engine advances on
its checks (`questdefs.gd` `flowers.*`). The story dresses her in the witch's clothes for the episode and gives her own
choice back after it (`story_outfit` / `ownOutfit`).

API: `PLAYED` (the talk / look steps `play()` handles) · `guard_left` · `grey` (0..1, the grey grade) · `fade` (-1
unset, 0 bright, 1 faded) · `glints` · `tour` · `snag` · `wake` · `reset(id, restore)` · `tick(dt)` · `targets(c)` ·
`handles(id)` · `await play(step, ok)` · `enter_wood()` · `dress(npc, recolor)` (the cast calls it per spawn) ·
`bouquet()` (who holds it) · dialogue hooks `pick`, `give`, `snatch`, `wand`, `senior`, `leave`, `return`, `handover`,
`paperCoin`.
World and sky hooks it added: `world.set_fade(source, k, how)` / `fade_of(source)` (the baked flower-sea heads and
stems dulled and drooped, rewritten once per change and on chunk load, never per frame) and `sky.set_custom_grade(grade,
k)` (the web's storyGrey eased over the day grade; a forced `set_grade` still wins). The weather per step comes from
`data/story/cues.json` (the layer), not from the beats. As on the web, the flower sea stays faded after the episode.

## Interact — `G.sys("interact")`

`add({get_pos: Callable(out) -> Vector3 | null, pos, radius = 2.6, priority = 0, broom = false, enabled: Callable,
prompt: String | Callable, on_interact: Callable}) -> handle` (`handle.remove()`), `remove(h)`, `current`, `trigger()`.
The nearest enabled hotspot within its radius (|dy| ≤ 3.2) wins, minus `priority × 100` m²; only in play, not dead,
not from the broom unless `broom`. The HUD prompt reads `"<key>  <verb>"`. Runs at physics priority 50.

## Cast — `G.sys("cast")`

`get_npc(id)` → `{id, pos, anchor, air, yaw, actor, holder, broom}`, `actor(id)`, `is_present(id)` (loaded),
`pos_of(id)`, `name_of(id)` (roadside travellers via `errands`), `stage(force)`, `air_pose(id, pos, yaw, airborne)`,
`stand_point(id, anchor)`, `gesture(id, state)`, `accessories()`, `homes(step)`; static `set_accessory(actor,
joint, on)` / `accessory_scale(actor, joint)`; round 4: `walk_pose(id, pos, yaw)` (moved by a beat, faces where it
walks), `set_pose(id, pose)` (a full-body loop: sit, sit_ground, carry, kneel …), `respawn(id)`, `saya_hat()`,
`end_talk()`, static `set_colour(actor, material_regex, hex)` (per-actor material copies). The roster is the web's
`journey-cast` (CAST_ASSETS, CAST_TINT multiply, CAST_HAIR / CAST_SET set outright, CAST_FLYERS on brooms) plus
`data/story/cast.json`: episode one's family, Fran and the examiner; episode two's Saya, the guards, the clerk, the
jeweller, the old witch, three residents; episode three's flower girl, her brother, the crown town's guards and the
bookseller (models `assets/web/models/journey/*.glb`). Homes per step follow the web (`homes(step)`), with client
rows keyed `quest.step` | `quest` | `*`. Loads threaded within 140 m of her, freed beyond 165 m, faces her within 7 m.
Accessories are joints of the models: `Journey_Brooch` (hers, flag `majo_brooch`), `Journey_ApprenticeHat` (Saya's,
flag `majo_saya_hat`), scaled to 1 or 1e-5.

## Quests — `G.sys("quests")`

`start(id, {silent, track})`, `advance(id, to)`, `complete(id, opts, skipped)`, `is_done`, `is_active`, `active()`,
`step_id`, `step_index`, `passed`, `at`, `tracked_id()`, `tracker()`, `targets(id)`, `journal()`, `refresh()`,
`restore_all()`, `debug_skip_to(id, step)`, `defs`, `rebuild()`, `index_of(id, step_id)`, `remap_steps()`.
State: `state.quests[id] = {state, step, sid, vars}` (`sid` = the step's id, round 4; saves without it load).
Events `quest:started`, `quest:updated`, `quest:completed`. A step's logic (questdefs.gd) may have `check(c)`,
`progress(c) -> [n, max]`, `target(c)`, `done(c)`, `enter(c)`, `exit(c)`, `after()`, `on {event: fn(payload, c)}`.

## Onboarding — `G.sys("onboarding")`

The web's beats (sprint, broom call / climb / boost / dive / land, heal, respawn, wheel, element tips, map, journal,
pages, rings, shop, wardrobe, touch look), one card at a time, ≥ 20 s apart (`--tipGap=`), never while busy (story
beat, dialogue, menu, lessons, duel). Done flags `tip_<id>`. Other systems queue their own:
`add({id, ctx(s), check?(s), ev?: "name" | ["name", filter], max, after?, shown_only?, calm?, key?, flag?})`.
Event `onboarding:tip {id, how}`. The settings key `hints = false` turns them off.

## Events the story emits / listens to

Emits: `journey:trial-impact {x, z}`, `spar:phase {phase}`, `spar:broken {pattern}`, `spar:tumble`, `spar:end
{result, story, phase}`, `spar:lesson {id, how}`, `flag:set`, `dialogue:start/end`, `quest:*`, `spell:cast` (stand-in).
Listens: `spell:cast {caster: "player", spell, pos, dir}` (the practice stars, attempts), `spell:clash {result:
"block" | "reflect", defender, pos}`, `player:dodge`, `player:outfit`, `enemy:stagger/read/killed` (lessons).

## What the story needs from combat and magic (until then: `stubs.gd`)

`systems/story/stubs.gd` switches itself off when the real system is registered:
- no `magic` / `spells`: {attack} throws a small charm bolt, {cast} the selected spell, el1–el6 pick an element, both
  emit `spell:cast {caster: "player", spell, pos, dir, form: ""}`; {guard} held raises her guard.
- no `combat`: Fran's spar runs on `spar.gd`'s own movement engine (the web's phases, windups, openings, budgets,
  answers, tumble, outcomes) with stand-in bolts and ground marks; her raised guard blocks / reflects them and emits
  `spell:clash`. No counter-casts, shields, beams, 对波, fusions; the wolf lessons are skipped.

When combat lands, `spar.gd` calls `await combat.start_spar({mode: "story" | "recall", fran: Actor, pos, log,
lessons, hold})` and keeps only the outcome (franResult / practiceBouts / toast), the lessons and the boss-bar-free
bookkeeping. Combat's spar should, for the lessons (`spar_lessons.gd`): call `lessons.on_hit(open)` on her hits on
Fran, ask `lessons.allows(phase)` before a new movement, clamp Fran's hp to `lessons.min_hp(duel)` (duel = `{phase,
M: {last, phaseAt}}`), keep Fran in her rest while `lessons.holds`; expose `lock_extras` / `lock_target` (lock
lesson), `spawn("wolf", …)`, `despawn(foe)` and the `enemy:*` events; offer `stop_spar()`; NOT write franResult.
Magic: `spell:cast {caster: "player", spell, pos, dir}` for every cast, the guard via `player.play_action("guard")`.
Weather: `begin_eclipse()` and the `journey_eclipse_*` flags (then `eclipse.gd` only forwards).

## Tests

- `tests/test_story.gd` — the three chapters through to free travel, one journey: chapter routes
  `tests/story/route_ep1.gd` … `route_ep3.gd` on the helpers of `tests/story/route.gd`; each chapter saves and
  continues from the title at three points or more; the credits, free travel kept by a save; then the recollection
  rematch and the yield → investHeld branch. Saves in `user://test_story/`; leaves the lake and her place as it found them.
- `tests/test_story_ep2.gd`, `tests/test_story_ep3.gd` — each chapter on its own, from its first step.
- `tests/test_story_old.gd` — the old-save fixtures continue (step ids, counters, episode three offered, her own
  outfit back after it, an old save in episode two played on to its end).
- `tests/test_story_layer.gd` — chapters and links, the sample step (place, prompt, text, a save on it, its removal),
  weather cues, the free-travel journal entry and note.
- `tests/test_story_clock.gd` — counts in play, not idle / menus / credits / paused / title; chapter ends; saved.
- `tests/test_story_assets.gd` — every speaker's portrait and name, cast models, `do` hooks, gestures, step places,
  client places, weather cues, sound ids and scene scripts named by the story resolve.
- `tests/test_story_route.gd` — the route mode's autopilot (one flown leg in CI); with `--story_route` the route
  baseline of the three chapters (`docs/story/BASELINE-route.md`).
- `tests/test_interact.gd` — reach, priority, height, enabled, prompt text, the key fires once, removal, play only.
- `tests/test_onboarding.gd` — a journey of its own (`user://test_onboarding/`, nothing written headless): when a card
  shows, busy hides it, done / skip / known, the gap between cards, `after`, `hints = false`. Resets the save state after.
- `tests/test_save.gd` — see `docs/systems/save.md`.

## Not yet

- Fran's spar visuals beyond the chalk ring and the stand-in bolts (combat's).
- The accident roof's own repaired mesh (`structures` in the web): the tiles gather, the roof does not change.
- Lip sync and look-at of the cast while talking (the client Actor has no `say` / `look_at` yet).
