# Baseline: chapters 1–3 as they stand (human first-play estimate)

Round 4 part 3. The director wants chapters one to three of the client to take more than five hours of normal first
play on the main route, with no idling. This file is the starting point: how long the three chapters take today. The
plan to grow them is in [EXPANSION.md](EXPANSION.md).

**What is measured.** The content of web main `079f11a` (the episode 1–3 trial), which gd-story is porting into the
client in this round: chapter one `apprentice` (12 steps), chapter two `mages` (30 steps), chapter three `flowers`
(15 steps). The client's own ports of these steps follow the web step for step, so the web's text, anchors and step
checks are the baseline.

**H** means a normal human playing for the first time, following the main route, reading the dialogue, not idling and
not skipping. The numbers below are estimates built from the data, not timings. The final check is a human timing per
chapter with the client's play clock (see EXPANSION.md, "Checks"). Runs by bots and acceptance scripts are listed apart
at the end and are route acceptance only.

## Method

Each step's time is reading + travel + activity, in minutes, given as low / mid / high:

| part | low | mid | high | source |
|---|---|---|---|---|
| reading | 450 汉字/min + 0.6 s per line | 400 汉字/min + 1.0 s per line | 350 汉字/min + 1.5 s per line | Chinese characters counted in the web's story locale files (`story.dlg.main.js`, `story.dlg.flowers.js`, the spar lesson cards and the paper in `story.js`); one "line" = one advance press. The typewriter runs at 34 characters/s, faster than reading, so reading speed sets the pace. |
| travel | ×1.0 | ×1.25 | ×1.6 | straight-line distance between the step anchors in `src/data/journey-map.js` (`JOURNEY_ANCHORS`), at walk 5.5 m/s or broom cruise 15 m/s (`BROOM.CRUISE`); the factor covers turning, finding the marker and landing. Boost (26 m/s) is left out: it costs 12 mana/s and a first-time player uses it in bursts. |
| activity | judged | judged | judged | the step's own task: its check in `src/story/questdefs.js`, the web probes (the spar with lessons takes a scripted learner about 85 s; the eclipse peaks at 14 s and ends at 36 s), plus a first-timer's retries. |

Not counted: the credits roll, loading, the title screen, menus a player opens on their own, and all optional content
(stray stars, landmark puzzles, ring courses, errands, page trials, the shop, the wardrobe, the recollection spar). A
first-time player will spend real time on these; they are reported apart, because the director's target is the main
route.

## Per chapter

Minutes per step. The `onboarding` rows gather the coach cards a player meets during the chapter; their text is an
estimate (about 15 汉字 per card), not an exact count. Every other 汉字 figure is counted from the locale files.

### ep1

| step | 汉字 | lines | walk m | broom m | activity | low | mid | high |
|---|---:|---:|---:|---:|---|---:|---:|---:|
| book | 83 | 3 | 10 | 0 | open the book; first look around the room and yard | 0.5 | 0.9 | 1.4 |
| refusal | 52 | 2 | 26 | 0 | knock at the town witch | 0.2 | 0.4 | 0.5 |
| request | 55 | 3 | 157 | 0 | find the washing line path into the forest | 0.8 | 1.2 | 1.8 |
| chores | 47 | 2 | 30 | 0 | chores beat; star-thread woodpile lesson (first use) | 0.5 | 1.6 | 3.1 |
| invitation | 33 | 2 | 45 | 0 | walk to the clearing | 0.2 | 0.4 | 0.6 |
| storm | 0 | 0 | 28 | 0 | evade 2 of Fran's bolts (or take 3 hits) | 0.6 | 1.1 | 2.1 |
| honest | 104 | 7 | 0 | 0 | one dialogue choice | 0.4 | 0.6 | 0.8 |
| practice | 0 | 0 | 0 | 0 | hit 3 practice stars with the new spells | 0.6 | 1.1 | 1.9 |
| duel | 317 | 22 | 0 | 0 | spar: 10 coached lessons + free bout (probe 85 s), meteor cutscene ~12 s | 3.1 | 5.2 | 8.0 |
| invest | 247 | 8 | 0 | 0 | year card; naming; brooch | 0.7 | 1.0 | 1.2 |
| promise | 90 | 5 | 0 | 70 | fly to the farewell spot | 0.4 | 0.6 | 0.9 |
| onboarding | 120 | 8 | 0 | 0 | coach cards met in ep1: sprint, broom call/climb, boost, dive, land, wheel | 0.9 | 1.4 | 2.3 |
| **ep1 total** | 1148 | 62 | 296 | 70 | | **9** | **15** | **25** |

Split for ep1 (low / mid / high, minutes): reading 3.2 / 3.9 / 4.8 · travel 1.0 / 1.2 / 1.6 · activity 5.0 / 10.2 / 18.2.

### ep2

| step | 汉字 | lines | walk m | broom m | activity | low | mid | high |
|---|---:|---:|---:|---:|---|---:|---:|---:|
| lake | 0 | 0 | 0 | 458 | eclipse over the new lake: peak at 14 s, ends at 36 s | 1.1 | 1.4 | 1.9 |
| wilds | 0 | 0 | 0 | 1541 | long flight west; map/journal cards; road sights | 1.9 | 2.7 | 3.9 |
| gate | 0 | 0 | 0 | 2353 | fly under the 13 m arch (retries) | 2.9 | 3.9 | 5.4 |
| guard | 157 | 5 | 10 | 0 |  | 0.4 | 0.6 | 0.7 |
| signs | 134 | 4 | 10 | 0 | look at the two signs | 0.4 | 0.5 | 0.7 |
| roofs | 0 | 0 | 0 | 260 | find four roof plaques by flight | 0.9 | 1.5 | 2.5 |
| collision | 67 | 3 | 0 | 0 | crash cutscene | 0.3 | 0.4 | 0.6 |
| repair | 208 | 11 | 0 | 0 | back-light the roof tiles (first use) | 1.0 | 1.4 | 2.1 |
| heal | 110 | 5 | 0 | 0 |  | 0.4 | 0.5 | 0.6 |
| inquire | 98 | 4 | 40 | 0 |  | 0.4 | 0.5 | 0.7 |
| jeweller | 80 | 5 | 25 | 0 |  | 0.3 | 0.4 | 0.6 |
| grandInn | 81 | 4 | 60 | 0 | dusk fade | 0.5 | 0.6 | 0.8 |
| roofWindow | 54 | 2 | 0 | 86 | land on the inn roof, hatch, ladder slip | 0.4 | 0.6 | 0.9 |
| lodge | 376 | 25 | 6 | 0 | registration form, choices | 1.2 | 1.6 | 2.0 |
| search | 172 | 8 | 0 | 300 | night: four glints over the roofs | 1.6 | 2.5 | 3.8 |
| searchEnd | 76 | 4 | 0 | 60 |  | 0.3 | 0.4 | 0.5 |
| room | 557 | 31 | 70 | 0 |  | 1.8 | 2.2 | 2.8 |
| teach | 183 | 7 | 0 | 145 | morning fade | 0.7 | 0.9 | 1.2 |
| course | 103 | 3 | 0 | 400 | five rings | 1.0 | 1.5 | 2.3 |
| stopStart | 71 | 4 | 0 | 0 | stop dead in the coral ring twice | 0.6 | 1.0 | 1.8 |
| letGo | 0 | 0 | 0 | 0 | let go high up and call the broom back, twice | 0.4 | 0.9 | 1.8 |
| praise | 158 | 6 | 0 | 0 |  | 0.4 | 0.5 | 0.7 |
| bottle | 0 | 0 | 20 | 0 | wind at the bottle on the shed ridge | 0.3 | 0.5 | 0.9 |
| wrists | 145 | 9 | 0 | 0 |  | 0.4 | 0.6 | 0.7 |
| residents | 158 | 8 | 0 | 125 | afternoon fade; find and ask three people | 0.9 | 1.3 | 1.9 |
| clue | 188 | 12 | 35 | 0 | choices | 0.7 | 0.9 | 1.2 |
| return | 332 | 24 | 0 | 75 | night fade | 1.1 | 1.4 | 1.8 |
| hat | 159 | 9 | 0 | 0 | hat scene | 0.5 | 0.7 | 0.9 |
| lastNight | 180 | 9 | 0 | 0 | to dawn | 0.5 | 0.7 | 0.8 |
| depart | 80 | 4 | 0 | 70 | episode card | 0.3 | 0.5 | 0.7 |
| onboarding | 150 | 10 | 0 | 0 | coach cards met in ep2: map, journal, pages, empty mana, back-light, shop | 1.0 | 1.5 | 2.5 |
| **ep2 total** | 4077 | 216 | 276 | 5873 | | **25** | **35** | **50** |

Split for ep2 (low / mid / high, minutes): reading 11.2 / 13.8 / 17.0 · travel 7.4 / 9.2 / 11.8 · activity 6.0 / 11.6 / 20.8.

### ep3

| step | 汉字 | lines | walk m | broom m | activity | low | mid | high |
|---|---:|---:|---:|---:|---|---:|---:|---:|
| woods | 92 | 4 | 0 | 789 | choose the canopy, sink under it | 1.2 | 1.6 | 2.2 |
| canopy | 61 | 2 | 0 | 120 | four light shafts under an 11 m soft ceiling (slow flight) | 0.8 | 1.3 | 2.0 |
| snag | 102 | 5 | 0 | 0 | hat snag: back off | 0.5 | 0.7 | 1.0 |
| meadow | 122 | 4 | 0 | 200 | reveal camera over the sea | 0.7 | 0.9 | 1.3 |
| girl | 565 | 28 | 50 | 0 | choices | 1.7 | 2.2 | 2.8 |
| crown | 0 | 0 | 0 | 160 | north gate or over the wall | 0.3 | 0.4 | 0.7 |
| stopped | 258 | 17 | 0 | 0 |  | 0.7 | 1.0 | 1.3 |
| contraband | 395 | 19 | 0 | 0 | choice | 1.1 | 1.4 | 1.7 |
| tour | 144 | 5 | 150 | 0 | three staged stops | 1.1 | 1.5 | 2.2 |
| inn | 351 | 11 | 60 | 0 | bed, ceiling POV, to dawn | 1.2 | 1.5 | 1.9 |
| dawnGate | 181 | 11 | 70 | 0 |  | 0.7 | 1.0 | 1.2 |
| grey | 39 | 2 | 0 | 160 | grey arrival | 0.4 | 0.6 | 0.7 |
| field | 311 | 13 | 20 | 0 | look | 1.0 | 1.2 | 1.6 |
| rain | 115 | 4 | 0 | 338 | the walker in the downpour | 0.8 | 1.0 | 1.3 |
| paper | 377 | 23 | 10 | 0 | half-year cut; read the paper (story.paper) | 1.2 | 1.6 | 2.0 |
| epilogue | 60 | 4 | 0 | 0 | epilogue lines before the credits; the credits roll is not play time | 0.2 | 0.2 | 0.3 |
| **ep3 total** | 3173 | 152 | 360 | 1767 | | **14** | **18** | **24** |

Split for ep3 (low / mid / high, minutes): reading 8.6 / 10.5 / 12.9 · travel 3.1 / 3.8 / 4.9 · activity 1.9 / 3.6 / 6.4.


## Summary

| chapter | low | mid | high | where the time goes (mid) |
|---|---:|---:|---:|---|
| 1 「见习魔女伊蕾娜」 (apprentice) | 9 | 15 | 25 | two thirds activity: the spar with its ten lessons (~5 min), the storm, the practice stars, the star-thread lesson; only ~1,150 汉字 of text |
| 2 「魔法使之国」 (mages) | 25 | 35 | 50 | reading 14 min (~4,100 汉字, 216 lines), the 5.9 km flight west 9 min, the city lessons 12 min |
| 3 「如花般的少女」 (flowers) | 14 | 18 | 24 | reading 10.5 min (~3,200 汉字); little play beyond flying and three tour stops |
| **all three** | **47** | **68** | **98** | |

So the main route today is about **one hour** of normal first play (47–98 min). Reaching five hours at the mid
estimate needs **+232 minutes** of main-route content; the target with margin (330–360 min) needs **+260 to +290**,
about five times what is there. EXPANSION.md plans +274 (342 min in all).

What stands out:
- **Chapter one is thin.** The novel spends a whole chapter on the apprenticeship; the game spends one dialogue line on
  a month of chores and one title card on a year of training. Most of the chapter is the combat tutorial.
- **Chapter two is mostly dialogue and short lessons.** The city's systems (vertical streets, roofs, the inn, the
  market) carry only one-step tasks. The flight west is long but empty of story.
- **Chapter three is the shortest to play.** Nearly every step is "fly there, watch, talk". The wood, the flower sea
  and the town change between the two visits, but the player only looks at the change; nothing asks them to act in it.

## AI timings (route acceptance only, never H)

| run | what it shows | time |
|---|---|---|
| web `tools/journey/spar-lessons.js` | a scripted learner finishes Fran's first spar with all ten lessons | ~85 s, ~2 hp lost |
| web `tools/journey/spar-pacing.js` | a flawless duellist finishes the recollection spar (optional) | ~100 s |
| web `tools/acceptance/journey-story.mjs` | every step of chapters 1–3 driven by real inputs to the credits | chapter two's 30 steps about a minute on their own |
| client `docs/story/BASELINE-route.md` | gd-story's client route run per chapter, with the play clock | pending: gd-story writes it this round; read it next to this file when it lands |

A bot reads nothing, never looks around, flies straight lines at boost and never misses a ring, so its times say only
that the route can be finished. They are not evidence for the five hours.
