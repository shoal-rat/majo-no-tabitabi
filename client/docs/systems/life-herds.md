# life: herds

Roe deer with a stag, foxes, wild rabbits and sheep flocks out in the countryside. Port of the web's map round
(2026-11-22) `src/world/life/herds.js` and `src/world/life/rabbit.js` as the life module `herds`
(`systems/life/herds.gd`, `systems/life/herds_rabbit.gd`, `systems/life/herds_sheep.gd`). Purely visual: no colliders, no gameplay events, no save
state, no player-visible text. Reach it as `G.sys("life").modules.herds`; its stats are in `G.sys("life").stats().herds`.

## How it works

- **Bodies.** At life setup every species is baked once with instanced skinning (`systems/life/vat.gd`): deer, stag
  and fox from their rigs (`assets/web/models/refined/ani_<kind>.glb`, clips below), the rabbit from the
  hand-built body in `herds_rabbit.gd` (ellipsoid body, head, long ears, tail; procedural clips idle sniffing /
  grazing / alert / hop, as web `rabbit.js`), the sheep from `herds_sheep.gd` (a barrel of wool in 58 curls, dark face,
  ears and legs after the black-nosed sheep of the high Valais; clips chewing, a four-beat walk, a bounding run,
  grazing). Each species is one `Vat.Pool`, so one MultiMesh draw, under
  `life.root` (`herd_deer`, `herd_stag`, `herd_fox`, `herd_rabbit`, `herd_sheep`).
- **Sites.** `data/life_herds.json`: the web's herd sites (deer 230, fox 105, rabbit 131, sheep 12). The web computes
  them at runtime from the countryside plan (two points on the rim of every copse, wood edges by `standEllipse`,
  zone weights for the moor and the heath, half the hay fields; dry, gentle, unreserved ground away from the city and
  the story places), so `tools/life/export-herds.mjs` runs the web build headless and writes them out:

  ```
  node tools/life/export-herds.mjs [--web ../majo-no-tabitabi-public] [--out data/life_herds.json]
  ```

  Run it again when the web's countryside plan or terrain changes. Sites within r + 30 m of a combat wildlife spot
  (`camps.json` WILDLIFE, owned by `systems/combat/wildlife.gd`) are skipped so the two never stand on the same spot
  (none fall there with the 2.1.0 data).
- **Streaming** (every 0.5 s). Herds more than 330 m from her are marked leaving; they shrink to nothing (scale, 1.2
  per s) and free their site. Each site kind short of its group count starts one herd per pass at the free site
  55–260 m from her with the best score (distance + random 0–80 m). Group size is a random pick in the species'
  range (× 0.7 on the low tier); 70 % of deer herds bring a stag. Animals start within 5 m of the site (sheep 7 m)
  and grow in from scale 0.
- **Behaviour** (every frame). Graze (45 %, 5–12 s), stand and look up (25 %, 2–5 s) or wander 2–7 m (sheep 9 m) round
  the herd centre (30 %, 3–7 s). Ground: a step is refused (the animal turns, 3 rad/s) when the ground 1.5 m ahead is
  under 0.6 m (water), changes by more than 1.1 m, or lies past |x| 2400 m. Body pitch follows the slope (two
  samples ± 0.7 m along the heading, smoothed). Resting animals sample the ground once a second, moving ones every
  frame.
- **Bolting.** One member that sees a threat alarms the whole herd for 4.5–6.5 s; they run straight away from the
  source (turn rate 5/s, accelerate to run speed at 3/s); rabbits zig-zag (± 0.9 rad every 0.35–0.8 s); then they
  stand for 1.5–3 s and the herd centre moves to where they stopped. Threats:
  - her on foot within `shy` m when she runs (sprint, glide, broom or > 6 m/s), within `shy` × 0.62 when she walks;
  - her on the broom within `broom` × (1 − max(0, alt − 6) / 42) m while she is under 42 m above the ground;
  - every life threat (`life.threats`: her landing over 8 m/s, spells, element hits and reactions, impacts over 4 m/s,
    kills, broken props, meteors) within threat r × 1.8 + 6 m.
- **Animation.** Clip per mode: graze → eat, stand → idle, wander → walk, bolt → run (rabbit: walk and run → hop;
  idle in the 2 s after an alarm → alert). Walk / run / hop play at speed / clip speed (hop at least 0.6×); clip
  changes cross-fade over 0.25 s (row A of the old clip → row A of the new one).
- **Drawing.** Every animal within 340 m with scale > 0 goes into its species' pool (up to the pool's cap), with
  its own scale and one of the species' tints. A species casts shadows only while one of its animals is within 75 m
  (set on change); an empty pool is hidden and not uploaded.
- **Cost.** No allocation per frame (agents and groups are pooled; transforms are value types); the site list is
  scanned only for a species short of herds, every 0.5 s. Measured: update 0.2–0.45 ms for about 60 animals; the
  bake at setup 0.06 s headless, 0.15–1.0 s in a rendered run (first load of the four models).

## Numbers carried over (web `SPECIES`)

| kind | clips (fps) | walk / clip m/s | run / clip m/s | shy m | broom m | group | groups at tier 1 | cap at tier 1 | scale |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| deer | Idle 12, Walk 24, Gallop 30, Eating 10 | 1.15 / 1.2 | 8.5 / 8 | 26 | 36 | 3–5 | 4 | 22 | 0.9–1.05 |
| stag | Idle 12, Walk 24, Gallop 30, Eating 8 | 1.15 / 1.2 | 8.5 / 8 | 30 | 40 | with 70 % of deer herds | – | 6 | 0.95–1.05 |
| fox | Idle 12, Walk 24, Gallop 30, Eating 10 | 1.3 / 1.3 | 7.5 / 7 | 17 | 26 | 1–2 | 3 | 8 | 1.1–1.25 |
| rabbit | idle 2.4 s, eat 1.6 s, alert 1 s, hop 0.42 s | 0.9 / 1.3 | 6.2 / 4.5 | 11 | 18 | 3–7 | 6 | 40 | 0.9–1.15 |
| sheep | idle 3.2 s, walk 1 s, run 0.52 s, eat 2 s | 0.7 / 0.62 | 3.8 / 3.4 | 8 | 14 | 6–11 | 3 | 34 | 0.9–1.05 |

Group sizes are round(random(a, b + 0.99)). Streaming 55–260 m, recycle 330 m, draw 340 m, shadows 75 m, manage every
0.5 s, fade 1.2 / s, alarm 4.5–6.5 s, threat reach r × 1.8 + 6 m.

## Instance counts per tier

`life.tier` (quality row `life`): low 0.3, med 0.65, high 1, ultra 1.3. Herds kept round her = max(1, round(groups ×
tier)); pool cap = max(4, round(cap × max(0.45, tier))). "Animals" is the typical count when every site kind has
sites in reach (sheep only near their 12 sites, so most places have none).

| tier | herds deer / fox / rabbit / sheep | caps deer / stag / fox / rabbit / sheep (sum) | animals (typical) | draws |
| --- | --- | --- | --- | --- |
| low 0.3 | 1 / 1 / 2 / 1 | 10 / 4 / 4 / 18 / 15 (51, 46 % of high) | ~19 | ≤ 5 |
| med 0.65 | 3 / 2 / 4 / 2 | 14 / 4 / 5 / 26 / 22 (71) | ~60 | ≤ 5 |
| high 1 | 4 / 3 / 6 / 3 | 22 / 6 / 8 / 40 / 34 (110) | ~87 | ≤ 5 |
| ultra 1.3 | 5 / 4 / 8 / 4 | 29 / 8 / 10 / 52 / 44 (143) | ~114 | ≤ 5 |

Draws: one per species with an animal in view range (at most 5), plus a shadow pass only for species within 75 m.
Measured on high: 12–13 herds, 58–64 animals, 4–5 draws, 96–113k triangles (per body about 2.1k deer, 3.7k stag,
1.8k fox, 3k sheep, 1.2k rabbit).

## API

- `spawn_at(kind, x, z)` → group: a herd of deer | fox | rabbit | sheep at (x, z) now (tests, shots); null otherwise.
- `lead(kind, points)` → group: a flock somebody leads (the byways' fold), one animal at each point, drawn before the
  wild ones. It takes no alarm and wanders nowhere by itself; the leader sets each animal's aim (`gx`, `gz`), pace
  (`want`, m/s; 0 = it grazes), `lift` (m off the ground, over a hurdle) and `away` (not here just now). `let_go(group)`
  fades it out.
- `clear()`: every herd fades out and frees its site.
- `stats()` → `{groups, by {kind: n}, drawn {kind: n}, tris, alarms, sites {kind: n}, draws, shadows, kinds, ms,
  bake_ms}`.
- `kinds`, `groups`, `sites`, `cap_for(kind, tier)`, `want_for(kind, tier)`; `shots()` → `herds_meadow` (a deer herd
  with its stag and a flock grazing close up) and `herds_bolt` (deer and rabbits a moment after a blast).

## Tests and shots

- `tools/test.sh --only=life_herds`: bodies and clips, caps and group counts per tier, one draw per species, the
  sites, streaming in (55–260 m) and out (330 m, sites freed), bolting from her (walking vs running at 22 m, walking
  up to a fox), from the broom (60 m up: no; 10 m up at 25 m: yes) and from a threat (30 m: no; 4 m: yes, away from
  it), shadows by distance, clear(). The life system's own update is paused and `herds.update` is driven by hand.
- `tools/godot.sh --path . --resolution 1x1 --position -30000,-30000 -- --offscreen --size=1600x900
  --life-shots=herds_meadow,herds_bolt` → `.tmp/shots/life_herds_*.png`.

## Missing / differences

- The sites are a snapshot of web 2.1.0's countryside plan (re-export with `tools/life/export-herds.mjs`).
- Water is "ground under 0.6 m" as on the web; inland pools above that level do not stop an animal.
- Meadow grass is about as tall as a sheep and hides much of a flock and most rabbits from eye level (the world's
  grass, not this module).
- The bake runs inside life setup (boot): up to ~1 s on a cold start. It could move to a deferred first frame.
- Like the web: no head turning toward her, no collisions with trees, rocks or walls, nothing at night that differs
  from day.
