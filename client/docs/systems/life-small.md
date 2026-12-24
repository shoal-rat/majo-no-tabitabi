# Life: small ambient life (module `small`)

Port of the web small life (web `src/world/life.js` manager, `src/world/life/kinds.js`, `src/world/life/meshes.js`;
web `docs/api/life.md` up to the map round). Birds, insects, frogs, fish shadows and jellies live in small groups that
spawn in a ring round her where the land suits them, scatter from her and from blasts, drift with the wind, settle
again and fade out when she leaves. Purely visual: no colliders, no save state, no events, no text.

| Script | What |
|---|---|
| `systems/life/small.gd` | the module `life` loads: spawn manager, buffer writing, `spawn` / `stats` / `clear`, shot scenes |
| `systems/life/small_kinds.gd` | species (web `KINDS`), group types (web `GROUPS`), land weights, the spot finders and their map data |
| `systems/life/small_brains.gd` | the behaviours (perch, circle, swoop, skein, insects, fish, jellies, frogs, murmuration, leapers) and the per-frame context (her, threats, ground, water, wind) |
| `systems/life/small_meshes.gd` | the bodies' geometry (three-compatible primitives, same parts and numbers as the web) and `Body` (one MultiMesh, written in place) |
| `systems/life/small_lit.gdshaderinc` | the look's toon light for the lit bodies + colour unpacking |
| `systems/life/small_bird.gdshader`, `small_insect.gdshader`, `small_frog.gdshader`, `small_fish.gdshader`, `small_jelly.gdshader` | wing / leg / neck / tail / bell motion from per-instance data |

## Local wildlife at the landmarks

`small_sites.gd` derives nine habitats from the same pools, stream
stations, summit, arch and waytree used by the world builder. On the
0.35 s population tick, at most one local group is requested. It shares
the five existing draw pools, tier caps, avoidance and fade behaviour.
The active radius is 39 m on the ground and 126 m for circling birds.
The more precise [field stops](wilds.md) only count when standing near
a particular feature.

| Habitat | Day | Evening and night |
| --- | --- | --- |
| Summit and arch | Eagles and gulls, respectively | Roost |
| Tarn | Dragonflies | Frogs |
| Frost bench | Butterflies | Rest |
| Island springs and tepui fork | Dragonflies | Glowmoths |
| Chalk divide | Butterflies | Glowmoths |
| Waytree | Bees | Glowmoths |

Day lasts from 6.4 to 18.4 world hours. Rain at 0.25 brings frogs out
on the tarn shore. Above 0.32 the local insects shelter and above 0.73
the resident birds leave. Frogs hop toward the shallows when startled.
The island springs supply a height floor for resting insects over the sea.
These are transient visible groups. They have no persistent population
or loot. `test_watersheds` exercises both shifts, rain and altitude.

## How it works

- **Manager** (web `manage` / `trySpawn`, every 0.35 s). Groups further than their `keep` distance start leaving;
  companions (`follows`: swallows, bats, geese) leave when the land at her spot matches them < 0.2. For every group
  type `want = round(max × max(tier, lowFloor (0.34)) × land match at her spot)`, `need = (want − have) / want`; the
  three neediest types try a spawn, and a type whose spot finder fails rests 3–6 s so it cannot starve the others.
  A try: up to 6 points in the ring `near…far` (60 % within ±1.2 rad of the camera's heading), land match ≥ 0.5 at
  the point, the type's spot finder, `spacing` from groups of its kind. Starlings and geese rest `interval` + 0–18 s
  after a spawn. Swallows leave when the weather says she is sheltered (`G.sys("weather").sheltered`, when it exists).
- **Fade**: every agent's scale eases toward its target (1, or 0 when hidden / leaving) at `fadeK` per s (1.2 by
  default; insects 1.5, fish 0.8, jellies 0.4, geese 0.35, frogs 2 / 8 when diving). A leaving group is removed once
  every agent is at scale 0, so nothing pops.
- **Reactions** (web `threatAt`): she is a threat of the species radius (sparrow 6.5 m, crow 9, gull 8, crane 12,
  finch 15, frog 3.6, fish 3.5, insects 2.2 / 1.4 round lanterns, jellies 3, circling flocks 14, the murmuration 26),
  × 1.6 when she sprints, glides, rides the broom or moves faster than 6 m/s; height differences count × 0.6.
  `L.threats` (the web life.js listeners in `life.gd`, 0.5 s each) reach `r + 0.4 × radius`, urgency
  `k × (1 − d / reach) + 0.5`. Perched flocks burst up (a ripple of 0–0.18 s through the flock), circle 7–13 s at
  8–14 m radius and 5–9 m up, then land again — somewhere 14–24 m further away when she is still within 2 × radius.
- **Wind**: `G.sys("elements").wind_at(pos)` once per group, refreshed every 0.25 s (web: every frame); insects drift
  with it (× 0.5 for butterflies / moths, × 0.15 others), jellies' anchors drift (× 0.15), circling birds' thermals
  drift (× 0.15), flocks circling after a scare lean into it (× 0.6). Without elements the wind is zero.
- **Water**: fish stay at `G.sys("water").level_at + 0.02`; a fish breaking the surface, a frog diving and a leaper
  leaving / entering the water put a foam point on the surface (`water.wake`, the client's nearest thing to the web
  `water.ripple`); a leaper's re-entry also bursts `fx.burst("splash", …, {scale 0.5})`.
- **Drawing**: five MultiMeshes under `life.root/small`, one per body; never culled (`custom_aabb` huge), no shadow
  casting. Per instance: TRANSFORM_3D (Euler YXZ: pitch, yaw, bank; uniform scale = size × fade) + COLOR + CUSTOM
  (20 floats), written in place into one `PackedFloat32Array` per body and uploaded with
  `RenderingServer.multimesh_set_buffer` (one call per live body per frame). Colours of the lit bodies are packed as
  8-bit sRGB in one float each (r + g·256 + b·65536, exact) and decoded in the shader; the layouts are in each
  shader's header. The meshes carry no vertex colour, so the shader's COLOR is exactly the instance data; the web's
  `color` attribute (toward colour B, painted shade, warm accent) + `aPart` ride in CUSTOM0.
- **Look**: bird, insect, frog use the look's toon light (`small_lit.gdshaderinc` = the sun term and the ambient block
  of `render/toon.gdshader`, web `userData.look` rim 0.55, wrap 0.55, shadowTint 0.8; insects add back-lit
  translucency 0.5; glow-moths emit `albedo × glow`). Fish (alpha decal, after the water: priority 0 > water −1) and
  jellies (additive, HDR) are unlit.
- **Leapers** (web map round, its own sixth `leaper` mesh) are drawn by the frog body: the frog mesh carries the frog
  parts (0, 1) and the leaper parts (2, 3); an instance's kind flag collapses the other's parts. Their caps stay
  separate (frog 10, leaper 6 on high), so the frog MultiMesh holds 16.
- **Allocation**: agents and groups are typed objects made when a group spawns; `update` and `_write` allocate nothing
  (ground and wind caches, typed loops, a reused need list, the spot finders write into fields instead of returning
  dictionaries). Spot finders run only inside the 0.35 s manager tick; the tree finder calls
  `craft.trees_near` (which returns a fresh array) and the lavender lookup reads a chunk's instance file once.
- **Randomness**: the module rolls its own `RandomNumberGenerator` (`Brains.rng`), never the global `randf()`; drawing
  from the global stream every frame shifted combat's and the spar's draws and broke the story rematch check.

## Numbers carried over (web)

- Species (web `KINDS`), sizes in m per unit body: sparrow 0.3, swallow 0.27, crow 0.48, goose 0.85, gull 0.56,
  eagle 1.35, crane 0.95, bat 0.3, finch 0.27, starling 0.25; butterfly 0.13, bee 0.05, dragonfly 0.13, glow-moth
  0.11, moth 0.16 (the web's `mothH`); frog 0.13. Flap Hz, amplitudes, glide chances, cruise speeds, leg / neck
  lengths, beak colour, scare radii and all colours as the web.
- Group types (web `GROUPS`): lands, `max`, `lowFloor`, ring `near…far`, `keep`, `spacing`, `follows`, `interval`,
  finder, behaviour, flock sizes — see `small_kinds.gd` `GROUPS`.
- Caps on high (web `CAPS`): bird 150, insect 110, frog 10, fish 24, jelly 12, leaper 6; `max(4, round(cap ×
  max(0.5, tier)))`. Flock sizes × `max(0.5, tier)` (circling birds and geese × max(0.6, tier), starlings ×
  max(0.35, tier)).
- Shapes: the sculpted songbird (lathe body, round head, two-part beak, eyes, a 7-feather tail fan, arm panel +
  5 secondaries + 5 primaries per wing; low tier 8 rings, 3 primaries, 5 tail feathers), the insect body with four
  wing quads (butterfly / moth / dragonfly / bee wing shapes and patterns cut in the fragment shader; a butterfly has a
  pointed fore wing, a scalloped hind wing, veins, a dark hem, two of five kinds a tail and an eye), the frog, the
  fish decal, the lantern-jelly (lathe bell, core, six tentacle ribbons), the leaper.

## Instance counts per tier

`tier` = quality row `life`: low 0.3, med 0.65, high 1, ultra 1.3.

| body | low | med | high | ultra |
|---|---|---|---|---|
| bird | 75 | 98 | 150 | 195 |
| insect | 55 | 72 | 110 | 143 |
| frog (+ leaper) | 5 + 4 | 7 + 4 | 10 + 6 | 13 + 8 |
| fish | 12 | 16 | 24 | 31 |
| jelly | 6 | 8 | 12 | 16 |

Groups wanted at once on the journey map (sun land), and agents per group:

| group | low | med | high | ultra | agents (high) |
|---|---|---|---|---|---|
| songbirds | 1 | 2 | 3 | 4 | 5–9 |
| treebirds | 1 | 2 | 3 | 4 | 5–9 |
| starlings | 1 | 1 | 1 | 1 | 30–44 (low 11–15) |
| swallows | 0 | 1 | 1 | 1 | 4–6 |
| geese | 1 | 1 | 1 | 1 | 7–11 (low 5–7) |
| crowsky | 1 | 1 | 1 | 1 | 3–5 |
| gulls / gullsky | 1 / 1 | 1 / 1 | 2 / 2 | 2 / 2 | 3–6 / 2–4 |
| eagles | 0 | 1 | 1 | 1 | 1–2 |
| cranes | 0 | 1 | 1 | 1 | 2–4 |
| butterflies | 1 | 3 | 4 | 5 | 4–7 |
| bees | 1 | 1 | 2 | 3 | 6–10 |
| dragonflies | 1 | 1 | 2 | 3 | 2–4 |
| fish | 1 | 2 | 3 | 4 | 3–6 |
| frogs | 1 | 1 | 2 | 2 | 2–4 |
| leapers | 1 | 1 | 2 | 3 | 1–3 |

Measured (high, the staged shots, 9–16 groups live after ~10 s): 30–90 birds, 17–40 insects, up to 14 fish, 4 frogs;
2–4 draws. Headless CPU (`tests/test_life_small.gd` bench, 19 groups / 113 agents, machine shared with other runs):
`update` 0.60 ms per frame, 5.3 µs per agent, of which writing the buffers 0.15 ms. The web measured 0.2–0.31 ms for
30–45 agents (about the same per agent).

## Which groups occur on the journey map

The client loads the web rule unchanged: the land at a spot is `landWeights(veilAt(x, z))` with the Veil from
`anchors.json` (`veil` at (100000, 100000), inner 300 m, outer 620 m). In 2.1.0 the Veil is far off the map, so every
spot is sun land (1, 0, 0) and only types with a sun weight ≥ 0.5 spawn:

- **Occur**: songbirds (only within 2.2 m of a road: the crossing road, the trial / mill tracks, the City of Magic
  lanes; never in the village, fox village, lantern town or shrine POIs), swallows, butterflies, bees (baked lavender
  fields, the flower valley (−450, 330) r 95 m, the bee garden (−1700, −180) r 11 m), leapers and fish (water ≥ 1 m
  deep: the sea, the lake, the brooks), treebirds (craft trees ≥ 6 m), starlings (open ground ≥ 1 m up, 20 m clear of
  reserved ground), dragonflies (≤ 1.5 m up, water within 4 m), gulls (rare: the steep 2.1.0 coast has about eight
  2 m cells that pass the beach rule, at (1692, 855) and (2059, −944)), gullsky (deep water near a shore), eagles
  (the mountain ellipse (−20, −540), 250 × 165 m, × 1.25), crowsky (anywhere: dusk-land crows wheel over the sun land
  too, as on the web), geese, frogs (banks 0.04–1.6 m up with water within 2.5 m), cranes (rare: lake shallows −0.65…
  −0.15 m are about 0.05 % of the map).
- **Never on the journey map** (land weight below 0.5 in sun land): crows on the ground, glow-moths, light-fish,
  bats, lantern-jellies. Their code, bodies and shaders are ported and `spawn(id, …)` draws them (tests).

## Shots

`tools/godot.sh --path . --resolution 1x1 --position -30000,-30000 -- --offscreen --size=1600x900
--life-shots=small_meadow,small_coast,small_flock` → `.tmp/shots/life_small_<name>.png`:
`small_meadow` (sparrows pecking on the crossing road through the wilds, butterflies, bees, swallows round her),
`small_coast` (gulls on the south-east beach, gulls wheeling over the sea), `small_flock` (the starling murmuration
over the east moor, crows wheeling, a geese skein, finches in a tree crown).

## Not yet / differences

- **Hero groups dropped**: the 2.1.0 map has no Sunward Shrine stone stairs (`hero_sparrows`), no Thousand Torii
  tunnel (`hero_crows`), no Mirror Lake pier water (`hero_heron`, `hero_koi`: the `lake_ferryman` anchor stands on
  22 m ground with no water within 46 m) and no lantern town lamps (`hero_moths`); `stoneLanterns` and
  `greatLanterns` are empty in `anchors.json`, so the lantern `moths` are dropped too. The `mothH` species and the
  orbit flight stay for when lanterns return.
- Poppy fields: the web bees also visit the countryside plan's poppy parcels; the plan is not ported, so the bees find
  the baked lavender, the flower valley and the bee garden only.
- `isReserved`: the City of Magic paving is its bounding box (web `bellPaving` uses the paving outline); the web's
  walkable-top `groundAt` is the terrain height (only the hero perches used platforms).
- Tree crowns: `craft.trees_near` has no crown radius, so every crown perch uses the web default (2 m → 2.6 m).
- `water.ripple` rings: the client water has foam points (`wake`) instead.
- Fish and jellies are HDR but go through the tonemapper (three's `toneMapped = false` has no per-material twin).
- Lit bodies receive sun shadows (Godot has no receive-shadow switch); the web set `receiveShadow = false`.
- Swallows leave for shelter only once the client weather exposes `sheltered` (the weather system is a placeholder).
- CPU grows with agents: 0.6 ms at 113 agents headless; with every high cap full (~300 agents) it would pass 1.5 ms.
  The web noted the same limit (its 0.5 ms budget holds at the default caps, not with all caps full).
- The packed per-instance data needs full-float MultiMesh colours and custom data (Forward+); the Compatibility
  renderer packs them as half floats.
- No sound (birdsong, wing flutter, frog chorus) — audio owner, as on the web.
