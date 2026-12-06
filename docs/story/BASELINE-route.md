# Route baseline: chapters 1–3 (route acceptance, not human play time)

**What this is.** The time an AI route takes to play each chapter from its first step to its end, in game seconds at
normal speed. It proves that every chapter can be played start to finish by travelling there (flown and walked by an
autopilot at cruise speed, no boost, no teleport where the route allows) and pressing through every beat.

**What this is not.** It is not how long a person plays. The AI reads every dialogue line in three frames, never looks
around, never gets lost, never fails a lesson, never stops at a shop, a trial, a page or a view, and takes the
straight line between steps. Human first-play time is measured by the play clock (`state.story.clock`, see
`docs/systems/story.md` "Play clock") in real play sessions; the round-4 goal (chapters 1–3 past 5 h of normal first
play) is judged by that, never by this table.

## How it is measured

```
tools/godot.sh --headless --fixed-fps 60 --path . -s res://tests/runner.gd -- --only=story_route --story_route
```

- `tests/test_story_route.gd` with `--story_route`: a new journey, then `tests/story/route_ep1.gd` … `route_ep3.gd`
  with the route helper in route mode (`tests/story/route.gd`, `fly = true`).
- `--fixed-fps 60`: every frame is 1/60 s of game time, so the seconds below are game seconds. The spar of chapter one
  runs at time scale 1 in route mode (the CI test runs it at 3×).
- Each chapter's time is the sum of frame times while its quest is the tracked one (dialogue and cutscenes included;
  the 11 s with no quest tracked, before the first and in the credits after the third, count to no chapter). The
  play clock's active seconds are given next to it.
- Every save point of the chapter test (save → continue from the title) is part of the route.
- Raw numbers per step: `.tmp/gd-story/route-baseline.json` (not committed).

## Result

Run of 2026-12-06 on `r4-story` (Godot 4.7.2 headless, `--fixed-fps 60`, world baked from web 079f11a).

| chapter | quest | steps | route time (game s) | play clock (active s) | teleports |
|---|---|---|---|---|---|
| 1 | `apprentice` | 11 | 84 s (1.4 min) | 85 s | 0 |
| 2 | `mages` | 30 | 673 s (11.2 min) | 673 s | 2 |
| 3 | `flowers` | 15 | 318 s (5.3 min) | 317 s | 2 |
| all | | 56 | 1076 s (17.9 min) | 1075 s | 4 |

Longest steps per chapter (game s):

- apprentice: duel 31 s, request 15 s, promise 9 s, chores 7 s
- mages: gate 168 s, wilds 119 s, search 87 s, residents 30 s
- flowers: inn 54 s, woods 52 s, dawnGate 44 s, rain 24 s

The four teleports (each leg first spends up to ~50 game s stuck before the route gives up, so those steps read long):

- `mages/search`: the eaves glint sits under a roof edge; the broom stalls 8 m short and the route is placed there.
- `mages/depart`: the talk prompt at the gate is not up when the route arrives on foot; placed beside Saya, it is.
  Not found yet (a beat that still holds the step, or Saya's arrival). A player would wait or walk round.
- `flowers/inn`: the bed (`crownBed`) is indoors; the route walks into the wall 5 m short. The data names no
  doorway for the flower city's inn, so the route has no way in.
- `flowers/dawnGate`: follows from the inn: placed at the bed, she has to leave the room by a door the route does not
  know, and stalls under the ceiling.

What the autopilot does (`tests/story/route.gd` `_autopilot`): steers the way a player does (the camera's heading),
cruise speed only, a height over the ground and roofs of the next 60 m, no descent over ground whose colliders are not
streamed in, climbs then steps round what blocks it, gets back on the broom if knocked off, hands over the moment a
beat takes her (most beats start when she comes near) and gives up after 40 game s without gaining ground. A route
step that needs a placement is logged and counted above; `tests/test_story_route.gd` (CI, without `--story_route`)
checks that one 148 m leg is flown with 0 teleports at no more than cruise speed.

The play clock counts in route mode because the route's simulated input is input; its active seconds track the
route time (dialogue and cutscenes included, as the clock includes them).
