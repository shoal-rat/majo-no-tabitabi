# Story: quests, dialogue, cast, scenes, spar, onboarding

Round 2 port of the web journey's two episodes (web main 2.1.0: `src/story/*`, `src/core/interact.js`,
`src/gameplay/onboarding.js`, the eclipse clock of `src/world/journey-weather.js`). Same steps, guards, numbers and
locale text as the web; `tests/test_story.gd` plays both episodes through (port of
`tools/acceptance/journey-story.mjs`).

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
  `chapter()` → 0 (episode one) | 1 (episode two) | 2 (free travel); `debug()`.
- `anchor(id) -> Vector3`, `near(p, r)` (horizontal), `ground(x, z, y_top?)` (the surface she would stand on),
  `target(step)` (stars / hoops / the NPC's spot / the anchor), `grant({spells, abilities, flags})` (never lowers a
  spell), `save()` (writes when a journey runs), `state()`, `flags()`, `story_state()` (`state.story`).
- `busy` (a beat is playing), `session` (bumped by each `start()`; awaits from an older journey bail out).
- `sync_outfit()` — until `majo_finished` the story picks her clothes (`Wardrobe.story_outfit`): on load, at her
  naming and before every beat. `--outfit=` wins. After the journey a loaded save wears her own choice.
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

## Interact — `G.sys("interact")`

`add({get_pos: Callable(out) -> Vector3 | null, pos, radius = 2.6, priority = 0, broom = false, enabled: Callable,
prompt: String | Callable, on_interact: Callable}) -> handle` (`handle.remove()`), `remove(h)`, `current`, `trigger()`.
The nearest enabled hotspot within its radius (|dy| ≤ 3.2) wins, minus `priority × 100` m²; only in play, not dead,
not from the broom unless `broom`. The HUD prompt reads `"<key>  <verb>"`. Runs at physics priority 50.

## Cast — `G.sys("cast")`

`get_npc(id)` → `{id, pos, anchor, air, yaw, actor, holder, broom}`, `actor(id)`, `is_present(id)` (loaded),
`pos_of(id)`, `name_of(id)` (roadside travellers via `errands`), `stage(force)`, `air_pose(id, pos, yaw, airborne)`,
`stand_point(id, anchor)`, `gesture(id, state)`, `accessories()`, `homes(step)`; static `set_accessory(actor,
joint, on)` / `accessory_scale(actor, joint)`. Ids: father, mother, exam, fran, saya, innkeeper (models
`assets/web/models/journey/*.glb`). Loads threaded within 140 m of her, freed beyond 165 m, faces her within 7 m.
Accessories are joints of the models: `Journey_Brooch` (hers, flag `majo_brooch`), `Journey_ApprenticeHat` (Saya's,
flag `majo_saya_hat`), scaled to 1 or 1e-5.

## Quests — `G.sys("quests")`

`start(id, {silent, track})`, `advance(id, to)`, `complete(id, opts, skipped)`, `is_done`, `is_active`, `active()`,
`step_id`, `step_index`, `passed`, `at`, `tracked_id()`, `tracker()`, `targets(id)`, `journal()`, `refresh()`,
`restore_all()`, `debug_skip_to(id, step)`, `defs`. State: `state.quests[id] = {state, step, vars}`.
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

- `tests/test_story.gd` — both episodes through (the web acceptance's checkpoints: outfits, the trial with its storm,
  stars, spar and lessons, the meteor making the lake once, the small forms, the eclipse, the crash and the repair, a
  save at the lodge continued, the course, brooch and hat, the credits back to play, the recollection rematch, the
  yield → investHeld branch). Saves in `user://test_story/`; leaves the lake and her place as it found them.
- `tests/test_interact.gd` — reach, priority, height, enabled, prompt text, the key fires once, removal, play only.
- `tests/test_onboarding.gd` — a journey of its own (`user://test_onboarding/`, nothing written headless): when a card
  shows, busy hides it, done / skip / known, the gap between cards, `after`, `hints = false`. Resets the save state after.
- `tests/test_save.gd` — see `docs/systems/save.md`.

## Not yet

- Fran's spar visuals beyond the chalk ring and the stand-in bolts (combat's).
- The accident roof's own repaired mesh (`structures` in the web): the tiles gather, the roof does not change.
- Lip sync and look-at of the cast while talking (the client Actor has no `say` / `look_at` yet).
