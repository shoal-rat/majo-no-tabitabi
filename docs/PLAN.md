# Plan: client edition 0.x (full parity with web 2.1.0)

The maintainer (the coordinating session) owns this file, merges branches and runs the checks between rounds. Work
runs in rounds of at most 4–5 parallel sessions. Each session owns the files of its milestone, keeps `PROGRESS.md`
in `.tmp/<name>/` and reports back.

## Round 0: foundation (maintainer)
- Godot 4.7.2 installed; project skeleton (`G`, `systems.json`, boot scene, events, data/text access).
- `tools/test.sh` (headless runner) and `tools/shot.sh` (off-screen GPU capture).
- `docs/ARCHITECTURE.md`, `AGENTS.md`, this plan.

## Round 1: content pipeline, look, player (4 sessions)
| session | owns | done when |
|---|---|---|
| **data** | `tools/convert-data.mjs`, `tools/sync-web-assets.sh`, `data/gen/*`, `docs/PARITY.md` | every web data/locale/story/quest/foe/spell definition converted to JSON; assets synced and importing cleanly; PARITY.md lists every web feature (from JOURNEY.md, the api docs and the acceptance tests) with status "todo" and the owning round |
| **bake** | `tools/bake/` (+ a bake script run through the web `tools/play.mjs`), `assets/world/`, `systems/world/` | the whole island (both episodes' states) exports as streamed chunks: terrain mesh + splat, static structures (the City of Magic, hometown, landmarks), MultiMesh instance lists, colliders, water bodies, anchors; `systems/world` streams it around the camera; a fly-through screenshot set |
| **look** | `render/` shaders, `systems/sky/`, `systems/water/`, flora shading, `data/quality.json`, post | cel toon shader matching the web look (bands, rim, outlines, the manifest's `mats`), sky + sun + clouds + day cycle + weather hooks, water, wind on flora, bloom/AO/fog; side-by-side screenshots against web captures of the same views; then the client upgrades on the high tier |
| **player** | `systems/player/`, `systems/camera/`, character import + animation retargeting | the heroine (all outfits) with the web animation set; walk/run/sprint/jump/air-jump/glide; climb with stamina; swim; broom flight (CRUISE 15 / BOOST 26 / CLIMB 9, dive boost, wake hooks); the third-person camera; input map with rebinding (as web #49) |

## Carried into round 2 (open requests from round 1)
- core: `G.restart()` (save and return to the title; the ui menu reloads the scene until it exists).
- world → ui map: `height_at / veil_at / river_dist / road_dist / region_at / sea_level / trial_lake_active()`, plus a
  `map.repaint()` call when the world changes under the map.
- player/camera: ignore look, attack, cast and dodge while `ui.wheel_open`.

## Round 2: story, saves (ui and audio landed in round 1) (3–4 sessions)
- **ui**: title, HUD (vitals, compass, prompts, stamina ring), dialogue box + painted portraits, menus, settings (the
  web settings + key rebinding), journal, map, wardrobe, spellbook, ceremony/credits (with 「同行者」).
- **story**: quest engine, dialogue scripts, episode flow 1 → 2, cutscene staging, NPC cast placement, the
  onboarding coach, Fran spar + tutorials, the save system (user://).
- **audio**: music cues and layers (the rendered score files), ambience beds by area and time, SFX, 3D positional audio.

## Round 3: combat and magic (3–4 sessions)
- **combat**: foes, AI, pacing and phases, rallies, bosses and page guardians, wards, beam clash, parry, perfect dodge,
  the combat text (web #47 look), the boss and duel bars.
- **spells**: the 8 elements, tier 1/2, cast and wheel, reactions (fire tornado, storm …), element fields (puddles,
  frost, mud), destruction (craters, felling).
- **craft**: 牵星线 / 结星 / sails / 溯光 rewind, rafts, the craft data rows.

## Carried into round 4 (found in round 3)
- ~~world scatter: grass and reeds grow through the reed_tarn pool water~~ fixed in r4-grassfix (the blades clear over
  pool water; the reeds at the rim are the web's own planting).
- ~~`tests/test_story.gd` "the other branch: yield" flaky~~ fixed in r4-story (colliders rebuilding after the drain;
  bolts tunnelling at 3×).
- ~~`systems/spells/spells.gd` reads `P.yaw` / `P.dead` on `tests/test_audio.gd`'s stub player~~ fixed in round 4: the
  stub players carry the fields and the weather pauses while the stub sky stands in.
- grass and flora over the runtime-flooded trial lake keep their pre-flood heights (the eclipse shot hides it).
- city market stall keepers are not exported yet (PARITY market = wip); the city body bake hitches ~1.3–1.75 s on the
  first approach (move it off the frame or pre-bake).
- ~~`default_bus_layout.tres` rewritten by every `--import`~~ fixed in r4-ci (fixed uid; a fresh import leaves the tree
  clean).
- Look: the client's meadows carry fewer wildflowers than the web's (round-3 sheets); match the web density first.
- Found in round 4: ~~grass grows through the family house floor in chapter 1~~ fixed in r4-grassfix (room floors and
  pool water stay bare) · the web also clears grass on settlement plazas (grass.js gSettle), the city's bell box, the
  crown ring and farm plots; the client does not yet (the hometown street shows knee-high grass) · four route
  teleports the AI route still needs (mages/search eaves glint, mages/depart prompt, flowers/inn has no doorway in
  data, flowers/dawnGate follows from it; `docs/story/BASELINE-route.md`) · episode two's pictograms not yet checked by
  eye · `tests/test_wilds_puzzles.gd` reported intermittent once (not seen in the final runs).

## Round 4: CI, candidate packages, chapters 1–3 past five hours (director, 2026-12-06)
Activities, life and weather moved into round 3. Round 4 is CI and packaging first, with the story work alongside.
- **web-ci** (web repo, own PR, the director merges): the actual-rendering guild soak (#66) stops on its 8 s stall
  watchdog under SwiftShader. Find the cause, then make the long soak its own manual / scheduled workflow with real
  rendering, logs and explicit timeouts. The short regression check stays the PR gate.
- **gd-ci**: push / PR tests for the client on the public work branch `godot-client-ci` (then `godot-client`). Clean
  checkout, Godot 4.7.2 and the web source pinned, generated assets rebuilt, headless tests. Export and launch
  acceptance run as separate jobs. Candidates: macOS (Apple Silicon first) and Windows x86_64 with version, licences and
  SHA256. Acceptance kinds stay apart: CI archive, this Mac, real devices. No public release, no web download link
  (until the director's call of 2026-12-09: a Windows preview went out as the GitHub pre-release `client-v0.1.0-preview`,
  built and launch-checked by client CI; the web edition's download entries point to its page; macOS stays internal).
- **gd-story**: port episode two in full, episode three and the post-game free travel from web main (079f11a, no
  trial card). Add a client-owned story layer (`data/story/`) for the expansion, a per-chapter active play clock, and
  tests for three-chapter progress, saves, old saves, completion and key resources.
- **gd-plan**: a human first-play baseline for today's three chapters. Then the expansion design (original scenes,
  quests and dialogue that carry the source's plot lines; the flower sea, the forest and the town change through
  play), per-chapter budgets totalling more than five hours, and playable milestones.
- **Expansion (from 2026-12-06 evening)**: four sessions on the story layer, each in its own worktree and branch.
  **gd-kit** builds the shared pieces of `docs/story/EXPANSION.md` §3 (K1 step kinds, K2 precision prop, K3 thinking
  board, K4 broom companion, K6 choice ledger, K7 story time), contract first. **gd-ep1** builds M1–M2 (ep1-01…08),
  **gd-ep2** M3–M4 (ep2-01…18), **gd-ep3** M5–M6 (ep3-01…12) and K5, the flower-sea states. Each chapter owns
  `data/story/epN/`, `data/locales_client/story_epN.json` (both merged by the loader), `systems/story/client/epN_*`,
  `docs/story/scripts/epN-*` and its own tests. Shared files (`systems/story/story.gd`, `layer.gd`, save defaults,
  `data/story/chapters.json`) change only through gd-kit or the maintainer. Merged per milestone. Human checkpoints
  wait for the director's testers (Q2); every slice gets an AI route test, reported as route timing. Then rebuild
  the candidates with the accepted story.
- **Time is judged by people.** AI playthroughs prove the route only. The five-hour check is a normal first play
  without idling, timed per chapter with the play clock.
- **Open for the director** (kept as they are until decided): faces; the serif font (the current fallback stays);
  signing identities (Apple Developer ID + notarization, Windows code signing); who plays the timed first run; merging
  the web CI PR.

## Direction (2026-12-06)
- The client is the main edition. The web edition becomes a trial: episodes 1–3, then it stops growing. The full story and the
  polish live here.
- Story source: episode 2 told in full (30 steps) and the new episode 3 shipped on web main in PR #67 (079f11a, the
  ep1–3 trial). Re-run `tools/convert-data.mjs` against web main and port the new steps, scenes, places and portraits
  (story work after round 3).
- No save import promise between web and client in player-facing text.

## Look and performance budget (director, 2026-12-06)
The client may use what native rendering offers and need not copy the web picture. Every upgrade is judged against a budget:
the same GPU frame time and memory for a finer picture, or the same picture for less.
- **Budgets per quality tier**: a GPU frame-time target and a VRAM / RAM ceiling for each tier, measured with
  `RenderingServer.viewport_get_measured_render_time_gpu`, `Performance` (video memory, texture memory, draw calls,
  primitives) on three fixed camera paths: a City of Magic street canyon at noon, the flower meadow and Fran's forest
  (dense flora), Starscar Lake at dusk (water, reflections). Each change gets a before/after table on the same paths.
- **Spend detail close up**: better models for Elaina first, then the key NPCs (Fran, Saya, the episode-two and
  episode-three cast) and the landmarks seen up close (the City gate and cathedral, Fran's cottage, the hometown). Finer
  bodies, hair, clothing, props and materials; faces stay as shipped (the standing rule) unless the director lifts it.
- **Save it far away**: generated mesh LODs, visibility ranges / HLOD for distant structures, MultiMesh instancing for
  every repeated piece, baked occlusion culling (the City first), VRAM-compressed textures with mipmaps, and MetalFX /
  FSR2 upscaling on tiers that need it.
- **Light to try**: cascaded soft shadows, reflection probes and SSR around water and glass, baked lightmaps
  (LightmapGI) for static interiors and the City's canyons, and SDFGI / VoxelGI where they keep the cel bands readable.
- **Hardware ray tracing is a candidate, not a default.** Probed 2026-12-06 with Godot 4.7.2: RT exists only as a
  low-level `RenderingDevice` API (acceleration structures, ray-tracing pipelines, `SUPPORTS_RAY_QUERY` /
  `SUPPORTS_RAYTRACING_PIPELINE`); no built-in renderer feature (shadows, GI, reflections) uses it, so it means writing our
  own passes. On this Mac (Apple M5, Metal 4.0, Forward+) both RT features report **false**; MetalFX spatial / temporal and
  HDR output report true. Adopt RT only if: a target GPU and backend report the features, a representative scene shows a
  real gain at the same picture or the same budget, and it ships as an optional high tier with the non-RT path kept.
  Re-probe when a Windows RTX / RDNA2+ machine is available or a Godot update exposes RT on Metal.
- **Where it lands**: round 4's release session owns the budgets, the measuring paths, LOD / culling / compression and
  the tiers; round 5 owns the model upgrades and the light experiments. Round 3 is not changed by this.

## Between rounds (maintainer)
Merge branches, run `tools/test.sh` plus a screenshot tour, update PARITY.md, send the director a progress picture
set, and only then start the next round.

## Round 5: what the web edition could not do (after parity)
Each item names the web limit it lifts. Faces stay as shipped; Elaina's and the key NPCs' models may be rebuilt finer
within the budget above (director, 2026-12-06).
- **Shadows and light**: cascaded shadow maps (the web had one ±70 m map; DESIGN asked for cascades), SDFGI/SSIL bounce
  light, true volumetric fog and light shafts (the web's low-res shaft pass showed a checkerboard, PR #53), real volumetric
  clouds and their shadows.
- **Distance and density**: GPU-instanced grass and flowers everywhere (the web drew dense blades only near her),
  visibility ranges/HLOD so the whole island reads from the broom, full-res textures (phones capped them at 512–1024).
- **Water**: screen-space reflections/refraction, caustics, real buoyancy for rafts (the web raft capsized under one gust
  and needed drag hacks), wakes that displace the surface.
- **Characters**: spring-bone hair, skirt and cape (`SpringBoneSimulator3D`) instead of the web's hand-rolled springs; IK
  foot planting on slopes and stairs; AnimationTree blend spaces for smoother turns and broom banking.
- **Magic and effects**: GPU particles with collision and attractors for spells, fire spread and weather; screen-space
  distortion for 溯光 rewind and beam clashes.
- **Living world**: things the web left out, such as lanterns that rise, pigeons that take off, cats in the streets, global rain
  beyond spell clouds, and larger City crowds and broom traffic.
- **Platform**: no loading over the network and no tab memory limit; 120 Hz+, ultrawide, gamepad with rumble, FSR2 /
  MetalFX upscaling; mods as PCK packs (the web's empty mod hook, `docs/MODS.md`).
