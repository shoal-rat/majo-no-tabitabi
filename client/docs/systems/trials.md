# Trials: ring courses, races, page trials, tier-2 lessons

Round 3 port of the web's trials of the open country (web `src/gameplay/wilds-rings.js`, `wilds-pages.js`,
`page-lessons.js`; data `src/data/wilds.js` → `data/gen/wilds.json` RINGS / RING_PAY / PAGE_SITES / PAGE_SIGHT /
PAGE_LEAVE / PAGE_DUST; words `gameplay.wilds.*`). Same rules and numbers as web 2.1.0. On the web these live inside
`G.wilds`; here they are a system of their own, `G.sys("trials")`, and talk to the wilds system (stars, landmarks,
puzzles; r3-wilds) only through `G.sys("wilds")` with local fallbacks.

| Script | What |
|---|---|
| `systems/trials/trials.gd` | `G.sys("trials")`: builds, ticks and starts the three parts; shared helpers; providers |
| `systems/trials/rings.gd` | `TrialRings`: the three ring courses, the run, medals, best times, pay |
| `systems/trials/ring_company.gd` | what a course has for someone with a medal on it: the ghost, the night, the letter carrier (`data/ring_variants.json`) |
| `systems/trials/pages.gd` | `TrialPages`: the six page sites (marker stone, mechanism, glint, page), sighting → read |
| `systems/trials/page_lessons.gd` | `TrialLessons`: 残页之课, the tier-2 lessons at the first page trial |
| `systems/trials/sculpt.gd` | `TrialSculpt`: sculpted activity props (LOD plan, toon look, glow surfaces) — errands use it too |
| `glow*.gdshader`, `glint.gdshader`, `spring_sheet.gdshader` | ring glow (instance strength), far glints, the spring's sheet |

## Ring courses and races

| course | rings | medals gold / silver / bronze (s) |
|---|---|---|
| `rc_coast` 海岬风环 | 11 | 94 / 111 / 144 |
| `rc_heart` 古树环线 | 10 | 48 / 57 / 74 |
| `rc_vale` 南谷环线 | 10 | 63 / 74 / 96 |

- The first ring of every course always hangs as an invitation; flying through it **on the broom** starts the clock
  (`race:start {id}`). The next ring glows, the rest dim to 0.15; a compass marker (layer `race`) points to it, the HUD
  tracker shows the time every 0.1 s.
- Crossing = the segment of her last → this position passes the ring's plane inside its radius.
- Given up: off the broom > 4 s, > 320 m from the next ring, > 300 s (`race:finish {aborted: true}`). Re-armed 3 s after
  a finish.
- Finish: `state.wilds.rings[id] = {best, medal}` (medal 0 gold … 3 none); a better medal pays the difference of
  RING_PAY (gold 100 / silver 60 / bronze 35 stardust) through `wilds.grant` or straight into the inventory.
- Once she has a medal on a course by day there is more to it. The plain run, its times, medals and pay stay as they are:
  - **Her own ghost**: the best run is kept as at most 120 points (`trace`, `dt` in the record) and flies beside the next one as a
    pale rider. A slower run does not replace it. Not on the mobile tier.
  - **By night** (19:30–5:00) the last ring lights up blue; through it the course goes backwards, times × 1.12, record `<id>:night`.
  - **The letter carrier** waits by the first ring from 7:00 to 17:30. Asked to, she flies the next run along, 3 s behind, at 15.5
    (`rc_heart`), 17 (`rc_coast`) or 18.5 m/s (`rc_vale`); who is through the last ring first has won. Record `<id>:rival`.
    Her line runs from ring to ring; over a hill, a rock or a roof that stands on it she keeps 3 m.
  - Both are paid as day work (`byways.md`): 40 the first time, 10 after that, at most 60 a game day together with the boards.
    `race:start` and `race:finish` carry `kind` (`""`, `night`, `rival`). Test: `tests/test_ring_company.gd`.
- **Races**: the web's `races.js` (RACES in placements.js) is never created in the journey; the ring courses are the
  races. `race_running` (the course id, `""` when none) is the web's `G.gameplay.raceRunning`: quests keep their tracker
  off while it runs, errands do not talk.

## Page trials (残页试炼)

One site per discovery region, east → west: `pg_wind` (harp), `pg_thunder` (rod), `pg_fire` (five candles),
`pg_earth` (lectern), `pg_water` (bud), `pg_ice` (spring). Each is one loop on the element rules:

1. **sighted** within PAGE_SIGHT 85 m (|dy| < 140, scan every 0.4 s) → `seen`: toast, map pin, journal note. Unread
   sites show a far glint (one MultiMesh, constant pixel size, 30–1300 m).
2. **seal**: the mechanism answers its element from her team only. Before `majo_named` the sigil only stirs. Named →
   `open` (saved), the mechanism's reaction, the guardian wakes (`combat.wake_guardian(id, INF, 1.7)`).
3. **fight**: combat keeps the arena; leaving it (60 m) recedes the guardian, state stays `open`; back within
   arena − 6 m (or a look at the stone) wakes it after 1 s. Guardian hp / affixes stay as the web (combat's data).
4. **page**: `guardian:won` → `won`; the page flutters to the stone; touching it (2.3 m) or the stone's prompt → `read`:
   `spells.learn(el, 2)` (the learn ceremony) or PAGE_DUST 160 when level 2 is known.

Events: `wilds:seal {id}`, `wilds:pageWon {id, el}`, `wilds:page {id, el, knew}`. State `state.wilds.pages[id]` =
seen | open | won | read; wake / fight / half-lit candles are not saved (a reload recedes a live guardian quietly).

The third page won or read teaches the gathered light, whichever page it is (`docs/systems/arts.md`).

## Tier-2 lessons (残页之课)

At the guardian: **clash** (beam struggle won, 35 s), **parry** (a reflected volley, 30 s). After the page: **charge**
(a charged cast of that element, 45 s), **fusion** (`element:combo` fusion, 60 s; a thunder page: a 10 s pointer).
Coach card per beat, {interact} skips all; done or skipped → `flags.tier2_lessons`; `page:lesson {all, how}`.
`-- --lessons=0` turns them off. The onboarding's tips wait while a beat is up: both use the same card.

## API

```gdscript
var T = G.sys("trials")
T.race_running            # "" | course id
T.rings_running           # bool
T.ring_near(m)            # a course's first ring within m (onboarding's ring tip)
T.markers()               # map pins (story) — [] once the wilds system draws them (add_marker_source)
T.all_markers()           # every pin of this system (tests)
T.rings_journal()         # → wilds.ring_journal
T.page_places(region)     # → wilds.page_places
T.page_notes()            # story's lore provider
T.page_counts() · T.stats()
T.rings / T.pages / T.lessons
```

Shared hooks (own small commits on r3-trials): quests' tracker checks `trials.race_running`; story's map asks `trials`,
its lore lists `trials.page_notes()`; onboarding's ring tip and the audio director's page quiet read trials first.

Tests: `tests/test_trials.gd` (77 checks): three courses, a gold run, medal tiers, pay, re-arm, aborts, map pins; six
sites, sighting, asleep, foe magic ignored, seal → guardian → kill → page → read → level 2, known → dust, candles 4 vs
5, recede and re-wake, lectern immunity, save round trip; lessons clash → parry, charge → fusion, skip, thunder pointer.
