# Parity with web 2.1.0 — the definition of done for client 0.x

One row per player-visible feature, system and content piece of the web edition. A row is **done** when the client does
what the web does (same numbers, same text keys) and the row's check passes. The maintainer updates the status column
between rounds.

- **Sources**: `docs/JOURNEY.md`, `docs/api/*.md` and `tools/acceptance/*` of the web repo (sibling folder
  `../majo-no-tabitabi-public`); content lists come from the converted tables (`data/gen/`, `tools/convert-data.mjs`),
  so names and counts match the shipped data.
- **Owner round**: as in `docs/PLAN.md` — R1 data / bake / look / player, R2 ui / story / audio, R3 combat / spells /
  craft, R4 activities / life / weather / release. `—` = not ported (web-only or engine leftovers), status `n/a`.
- **Status**: todo · wip · done · n/a.

Rows: 401 — R1 56 · R2 140 · R3 124 · R4 76 · — 5.

Status (2026-12-06, after round 3, main fe7cd9c): done 193 · wip 198 · todo 5 · n/a 5

## Content pipeline

Everything else reads these. Owner: R1 data.

| feature | web source | round | status | how verified |
|---|---|---|---|---|
| Web tables converted (161 tables, quests, index) | `tools/convert-data.mjs` ← `src/**` | R1 | done | `tests/test_data.gd`: every table in index.json loads through `G.data`, key counts match the summary |
| zh-CN text (1716 keys, 20 namespaces) + client keys | `src/locales/zh-CN/*`, `data/locales_client.json` | R1 | done | `tests/test_data.gd`: zh_CN key count matches the summary; known strings resolve through `G.t`, groups through `G.raw` |
| Web assets synced and imported (570 GLB, 195 audio as MP3 from the web Opus, fonts, textures, lettering) | `assets/` → `tools/sync-web-assets.sh` | R1 | done | data PROGRESS.md: Godot 4.7.2 import 0 errors 0 warnings; `tests/test_audio.gd`: every synced audio file is used and present |
| Fonts: the four zh-CN faces (WenKai, MaShanZheng, ZhiMangXing, Noto Serif SC) + painted lettering | `core.meta.fonts`, `assets/fonts/zh-CN`, `assets/lettering` | R2 | wip | gallery `title` / `dialogue` captures (ui.md); `tests/test_ui.gd`: the serif and the kai face have every character of the text |

## World (baked from the web build)

R1 bake exports static geometry; interactive pieces come from data + their system. Landmarks: JOURNEY.md says 47, `LANDMARKS` holds 45 (grouped by `regionOf`); the data wins.

| feature | web source | round | status | how verified |
|---|---|---|---|---|
| Terrain: ±2450 m island, height + splat, sea at y=0 | `src/world/terrain*`, `docs/api/terrain.md` | R1 | done | `tests/test_world.gd`: heights vs 300 web samples, p95 < 0.1 m, max < 1.5 m |
| Hometown (伊蕾娜的故乡) and the farewell road | `src/world/builders/*`, `src/data/bellcrown.js`, `world.place.hometown` | R1 | wip | bake `contact_sheet.jpg` (8 web vs Godot views, before the look round); gap: per-place views unverified |
| Fran's forest, cottage, lesson meadow and trial ground | `src/world/builders/*`, `src/data/bellcrown.js`, `world.place.forest` | R1 | wip | bake `contact_sheet.jpg` (8 web vs Godot views, before the look round); gap: per-place views unverified |
| Starscar Lake (eclipse crossing) and its shore | `src/world/builders/*`, `src/data/bellcrown.js`, `world.place.trialLake` | R1 | wip | bake `contact_sheet.jpg` (8 web vs Godot views, before the look round); gap: per-place views unverified |
| East grassland | `src/world/builders/*`, `src/data/bellcrown.js`, `world.place.eastmoor` | R1 | wip | bake `contact_sheet.jpg` (8 web vs Godot views, before the look round); gap: per-place views unverified |
| Western wilds | `src/world/builders/*`, `src/data/bellcrown.js`, `world.place.wilds` | R1 | wip | bake `contact_sheet.jpg` (8 web vs Godot views, before the look round); gap: per-place views unverified |
| High pass | `src/world/builders/*`, `src/data/bellcrown.js`, `world.place.highpass` | R1 | wip | bake `contact_sheet.jpg` (8 web vs Godot views, before the look round); gap: per-place views unverified |
| City of Magic: walls, 22.5 m gate arch, 92 m gate towers, raised inner city, cathedral with rose window | `src/world/builders/*`, `src/data/bellcrown.js`, `world.place.bellcrown` | R1 | wip | bake `contact_sheet.jpg` (8 web vs Godot views, before the look round); gap: per-place views unverified |
| City of Magic: the inn (desk, room, shop counter), the accident roof, the practice field | `src/world/builders/*`, `src/data/bellcrown.js`, `world.place.inn` | R1 | wip | bake `contact_sheet.jpg` (8 web vs Godot views, before the look round); gap: per-place views unverified |
| City of Magic: ~1000 landable balconies, rooftop pads and footbridges (`G.world.addPlatform`) | `src/world/builders/mage-city.js`, `CITY_LIFE` | R1 | wip | platforms baked with the colliders; gap: count and landing untested |
| Street-canyon light (≈1/3 skylight low in the streets, full at balcony height) | `veilhook mvCanyonSky`, `world/sky.js` | R1 | wip | unverified: no street vs balcony capture named |
| Landmarks, region coast (7): windmill_hill, cape_lighthouse, old_quarry, sea_pier, cairn_southeast, bench_seaview, farm_well | `src/data/landmarks.js`, `structures.md` "Map round" | R1 | wip | `tests/test_world.gd` resolves anchors; gap: per-landmark geometry untested |
| Landmarks, region crags (8): crag_falls, hermit_cottage, farm_far_north, chapel_ruin, shepherd_hut, shrine_westroad, shrine_passroad, pass_rockfall | `src/data/landmarks.js`, `structures.md` "Map round" | R1 | wip | `tests/test_world.gd` resolves anchors; gap: per-landmark geometry untested |
| Landmarks, region heart (9): ancient_tree, north_watchtower, brook_bridge, tor_north, tor_south, cairn_southhill, shrine_wildsroad, bench_northwood, fallen_giant | `src/data/landmarks.js`, `structures.md` "Map round" | R1 | wip | `tests/test_world.gd` resolves anchors; gap: per-landmark geometry untested |
| Landmarks, region moor (8): farm_north, farm_south, moor_circle, charcoal_camp, swing_oak, cairn_brookhill, shrine_moorroad, moor_snags | `src/data/landmarks.js`, `structures.md` "Map round" | R1 | wip | `tests/test_world.gd` resolves anchors; gap: per-landmark geometry untested |
| Landmarks, region vale (6): stone_crown, south_aqueduct, tor_west, reed_tarn, flower_valley, south_cove | `src/data/landmarks.js`, `structures.md` "Map round" | R1 | wip | `tests/test_world.gd` resolves anchors; gap: per-landmark geometry untested |
| Landmarks, region west (7): beacon_keep, farm_west, west_dolmen, bee_garden, cairn_westcoast, cairn_farwest, shrine_cityroad | `src/data/landmarks.js`, `structures.md` "Map round" | R1 | wip | `tests/test_world.gd` resolves anchors; gap: per-landmark geometry untested |
| Story anchors (18) and the main road ROAD_ACROSS | `src/data/journey-map.js` | R1 | done | `tests/test_world.gd`: every web anchor resolves; home and gate equal the web value |
| Rivers (2), lakes, the sea; water bodies with surface heights | `src/data/world.js RIVERS`, `src/world/water*` | R1 | wip | `tests/test_world.gd`: lake level, sea, reed tarn pool; gap: rivers untested |
| Roads, bridges, the practice-meadow ring track | `ROADS`, `PRACTICE_TRACK`, `world/builders/practice-field.js` | R1 | wip | bake contact sheet shows the roads; gap: bridges and practice ring unverified |
| Flora: 87 species, composed countryside zones, meadow colours (instanced) | `src/world/flora/*`, `flora.md` "Map round" | R1 | wip | bake: 321k flora in chunks; gap: no per-zone count test, far flora impostors missing |
| Rocks and landform set pieces | `src/world/landforms*`, `landforms.md` "Map round" | R1 | done | bake `contact_sheet.jpg` views 07 (windmill island) and 06; rock pools in `tests/test_world.gd` |
| Colliders for terrain, buildings, rocks (climbable walls ≥ 0.9 m) | `src/physics/*`, `player.md` "Climb" | R1 | wip | `tests/test_world.gd`: baked boxes and heightfield stop a ray; gap: not compared with web |
| Destructible props (57 kinds: barrels, crates, pots …) placed in towns | `src/props/*`, `props.md` | R4 | todo | no props system yet (round 4 world life owns it); test: break each kind with a spell; debris + sfx |

## Look

R1 look: Godot shaders in `render/`; the soft look is the default (web F look).

| feature | web source | round | status | how verified |
|---|---|---|---|---|
| Cel toon shading: bands, rim, outlines, per-material `look` knobs and the manifest `mats` | `src/core/mats.js`, `look.md` §1–2, `assets/manifest.json` | R1 | done | `tests/test_look.gd` (toon / cel conversion, world rows) + `look-contact-sheet.jpg` (look PROGRESS) |
| Character shading: face shading, hair shading, garment cel (faces, hair and clothes are the client's own since the overhaul: `docs/systems/atelier.md`) | `src/actors/celmat.js`, `face-shading.js`, `hair-shading.js`, `actors-look.md` | R1 | wip | `.tmp/lookfix2/lookfix2-before-after.jpg`; gap: face normals, detail layers not ported |
| Surfaces painted not printed (stone, thatch, plaster …) | `src/render/surfaces.js`, `look.md` "Look round — surfaces" | R1 | wip | gap: world texture repeat and offset ignored; no capture named |
| Sky dome, sun and moon path (noon ≈ 50°, `DAY_ARC`), day–night cycle | `src/world/veil.js`, `src/world/sky.js`, `sky.md` | R1 | done | `tests/test_look.gd`: day clock, sun up at noon, night at midnight; look captures per hour |
| Volumetric cumulus (330 m billow noise), grey-blue bases, cloud shadows | `src/render/cloudVolume.js`, `cloud-shafts.js` | R1 | done | its own look now: one solid for the view, the land's veil and the shadows (sky.md "Clouds"); `tests/test_sky.gd`, `tests/test_weather.gd` |
| Cloud-gap light shafts, capped so backlight never whites out | `cloud-shafts.js`, `LOOKS.soft.shafts` | R1 | done | `systems/weather/cloud_veil.gdshader`: beams through the survey of the gaps (weather.md); `tests/test_weather.gd` |
| Aerial perspective / fog, light-blue distance | `src/render/atmo.js` | R1 | done | look captures (`--look-shots`, look.md); fog and aerial perspective in `systems/sky` |
| Water: lake, river and sea shading, reflections, ripples, wakes | `src/world/water/*`, `terrain.md` "Water" | R1 | wip | `tests/test_look.gd`: water levels, wake; gap: analytic sky reflection, no capture |
| Wind on grass and foliage; grass parts in the broom wake | `src/world/flora/*`, `flora.md` "broom wake rework" | R1 | wip | grass and flora wind shaders; gap: broom-wake parting unverified |
| Broom wake on water and air trail | `src/world/broom-wake.js`, `broom-air-trail.js` | R1 | wip | `tests/test_look.gd`: wake accepted; gap: air trail unverified |
| Post chain: AO, bloom, sun shafts, grading (`GRADES` / `LOOKS`) | `src/render/post.js`, `look.md` §5 | R1 | wip | `tests/test_look.gd`: post runs in the HDR view; gap: per-setting toggles untested |
| Look setting: soft (default) / vivid | `settings.look`, `LOOKS` | R1 | wip | soft is the default (`tests/test_data.gd`); gap: vivid capture not named |

## Heroine, movement and flight

R1 player.

| feature | web source | round | status | how verified |
|---|---|---|---|---|
| Outfit apprentice (日常服) model, hair and cloth | `src/data/outfits.js`, `heroine.md` "Wardrobe (journey)" | R1 | wip | unverified: only player-strips contact sheet named; no per-outfit capture |
| Outfit elaina (魔女服) model, hair and cloth | `src/data/outfits.js`, `heroine.md` "Wardrobe (journey)" | R1 | wip | unverified: only player-strips contact sheet named; no per-outfit capture |
| Outfit swim_a (潮祭水着) model, hair and cloth | `src/data/outfits.js`, `heroine.md` "Wardrobe (journey)" | R1 | wip | unverified: only player-strips contact sheet named; no per-outfit capture |
| Outfit swim_b (暮海水着) model, hair and cloth | `src/data/outfits.js`, `heroine.md` "Wardrobe (journey)" | R1 | wip | unverified: only player-strips contact sheet named; no per-outfit capture |
| Animation set: locomotion, air, cast clips, dialogue acting tags | `src/actors/clips.js` CLIPS, `animation.md` | R1 | wip | gap: no CLIPS-resolve test; foot planting and look-at missing (player.md) |
| Walk / run / sprint (stamina), turn, slopes | `src/player/player.js` MOVE | R1 | done | `tests/test_player.gd`: walk 5.5, sprint 8.5 m/s, stick walk, sprint costs stamina |
| Jump, air jump, glide | `player.js`, `player.md` | R1 | done | `tests/test_player.gd`: jump 1.22 m, tap hop, air jump 2.24 m, glide sink ~2.3 m/s |
| Vault onto ledges ≤ 2.1 m, slide on steep slopes, slide on purpose ({descend} > 17°) | `player.md` "Climb, swim and stamina" | R1 | wip | `tests/test_player.gd` dodge and wall climb; gap: vault and slide untested |
| Climbing any collider ≥ 0.9 m: speeds 1.5 / 1.8 / 2.4 m/s, climb jump, mantle, hang at eaves, ladders free | `src/player/climb.js` CLIMB | R1 | wip | `tests/test_player.gd`: 6 m wall climb and mantle; gap: stamina drain untested |
| Stamina 「气力」: 100 (+20 per level), costs per action, refill 32/s after 0.6 s, winded state, rain ×1.5 on rock | `src/player/stamina.js` STAMINA | R1 | done | `tests/test_player.gd`: STAMINA numbers equal web, base 100, +20 per level |
| Swimming: slow, fast (stamina), stroke burst, bank mantle ≤ 1.2 m, sinking when winded → back to the bank (8 dmg) | `player.md` "Climb, swim and stamina" | R1 | wip | `tests/test_player.gd`: swim 3.3 / 5.0 m/s; gap: bank mantle, sinking untested |
| Broom: call, mount, cruise 15 / boost 26 (mana) / climb 9, dive boost (height for speed), landing | `src/player/broom.js` BROOM, `player.md` | R1 | wip | `tests/test_player.gd`: cruise 15, boost 26, mana drain, MAX_Y; gap: dive, climb untested |
| Broom from water; {broom} over deep water drops her into a dive | `player.md` | R1 | wip | unverified: no test for broom from water |
| Flight VFX: splash, petals and grass at speed, gold light only while boosting | `src/fx/*`, broom wake | R1 | wip | unverified: no flight VFX capture named |
| Pushing loose physics objects | `player.js` PUSH | R1 | wip | unverified: no test for pushing loose objects |
| Third-person camera, collision, lock-on framing, broom camera | `src/player/camera.js` | R1 | wip | camera system registered (`tests/test_player.gd`); gap: lock-on framing unverified |
| Input map (43 bindings) and key rebinding (web #49) | `src/core/input.js` BINDINGS, `src/ui/panels.js` REBIND, `tools/acceptance/keybinds.mjs` | R1 | done | `tests/test_player.gd` + `tests/test_ui.gd`: rebinding swap, reset, Escape refused, InputMap follows |
| Fall damage, out-of-world catch, death and respawn at the checkpoint | `player.js` respawn, `G.state.checkpoint` | R1 | wip | unverified: no fall damage or respawn test |

## Interface

R2 ui (grimoire / travel-journal look, `ui.md` "Grimoire round").

| feature | web source | round | status | how verified |
|---|---|---|---|---|
| Boot / loading progress with the waking lines | `core.boot.*` | R2 | done | gallery `loading` capture (`--ui-gallery=loading`, ui.md; contact sheets in the ui hand-over) |
| Title screen: start, continue (place + time), settings, controls, overwrite confirm, version | `src/ui/title.js`, `ui.title.*` | R2 | wip | gallery `title`; `tests/test_ui.gd` pick "new", `tests/test_save.gd` continue; gap: no web capture of overwrite confirm |
| HUD: hp / mana vitals, compass, objective bar, interact prompts | `src/ui/hud.js`, `ui.md` "Bold round" | R2 | done | gallery `hud` capture (`--ui-gallery=hud`, ui.md; contact sheets in the ui hand-over) |
| Stamina petal ring (12 petals, rose when winded) | `src/ui/stamina.js` | R2 | done | gallery `hud` capture (`--ui-gallery=hud`, ui.md; contact sheets in the ui hand-over), stamina ring in hud.gd |
| Dialogue box: typewriter (34 cps, pauses), speaker names, painted portraits, acting tags | `src/ui/dialogue.js`, `ui.md` "Dialogue portraits" | R2 | done | gallery `dialogue`; `tests/test_ui.gd` types / advances; `tests/test_story.gd` plays the scripts of both episodes |
| Banners, seals (旅 诀 终 …), place-name title cards, toasts | `src/ui/stage.js`, `ui.seal.*` | R2 | done | gallery `toasts`, `place`, `foe-banner`, `fade` |
| Coach card (task with key placeholders) | `src/ui/coach.js` | R2 | done | gallery `coach`; `tests/test_onboarding.gd`: card shows a filled task |
| Menu: map tab (pins, regions, travel stamps) | `src/ui/map.js`, `src/ui/stamps.js` | R2 | wip | gallery `map`; gap: map base is a stand-in (ui.md) |
| Menu: journal tab (chapters by episode, Element Notes, Travel Sights, errands, page trials) | `src/ui/menu.js`, `ui.md` "Journal round" | R2 | done | gallery `journal`, `notes`, `wilds` |
| Menu: spellbook tab | `src/ui/menu.js`, `spells.book.*` | R2 | done | gallery `spells` capture (`--ui-gallery=spells`, ui.md; contact sheets in the ui hand-over) |
| Menu: items tab (food use, key items) | `src/ui/menu.js` | R2 | done | `tests/test_eating.gd`: the key and the page's button eat, heal, refuse; gallery `items` |
| Menu: wardrobe tab 「衣装」 with painted cards | `src/ui/wardrobe.js` | R2 | done | gallery `wardrobe`; `tests/test_player.gd`: swimsuits locked until majo_finished |
| Menu: settings tab | `src/ui/panels.js` | R2 | done | gallery `settings`; `tests/test_ui.gd`: key rows, capture, slider step |
| Shop at the inn counter (`SHOPS.city_shop`, opens after the tiles are mended) | `src/ui/shop.js`, `src/data/items.js` | R2 | done | `tests/test_shop.gd`: opened at the counter, food and levels bought, price and pips move; gallery `shop` |
| Learn ceremony (new spell / art), stamps | `src/ui/ceremony.js` | R2 | done | gallery `learn` capture (`--ui-gallery=learn`, ui.md; contact sheets in the ui hand-over) |
| Ending: epilogue lines, credits roll with 「制作」 verbatim and 「同行者」 | `src/ui/ceremony.js`, `ui.credits.*` | R2 | wip | gallery `ending`, `credits`; `tests/test_story.gd` credits roll; gap: borrowed-work section skipped |
| Element-status pips and reaction call-outs | `src/ui/reactions.js` | R2 | wip | gallery `reactions`; gap: no web capture to compare |
| Episode registry drives journal chapters, map stamps, country cards (12-episode ready) | `src/data/episodes.js`, `ui.md` "Adding an episode" | R2 | wip | `tests/test_data.gd` episodes; `tests/test_travel_notes.gd` stamps and country cards; gap: third-episode-as-data test missing |
| Touch controls, phone layout | `src/ui/touch.js` | Android | preview | `ui/screens/touch.gd` and `tests/test_touch.gd` cover native multi-touch, the wheel, map and lifecycle. Hardware testing remains. |

## Settings

R2 ui (panel) unless noted; defaults from `defaultSettings()` (data/gen `core.save`).

| feature | web source | round | status | how verified |
|---|---|---|---|---|
| Master volume (`master`, default 0.8) | `src/core/save.js` defaultSettings | R2 | wip | `tests/test_audio.gd`: default and bus levels follow the setting; gap: persistence across restart untested |
| Music volume (`music`, default 0.6) | `src/core/save.js` defaultSettings | R2 | wip | `tests/test_audio.gd`: default and bus levels follow the setting; gap: persistence across restart untested |
| SFX volume (`sfx`, default 0.85) | `src/core/save.js` defaultSettings | R2 | wip | `tests/test_audio.gd`: default and bus levels follow the setting; gap: persistence across restart untested |
| Look sensitivity (`sens`, default 1) | `src/core/save.js` defaultSettings | R2 | wip | default in `tests/test_save.gd`; gap: persistence across restart untested, effect unchecked |
| Invert Y (`invertY`, default false) | `src/core/save.js` defaultSettings | R2 | wip | default in `tests/test_save.gd`; gap: persistence across restart untested, effect unchecked |
| Quality tier (`quality`, default "high") | `src/core/save.js` defaultSettings | R4 | wip | tiers in `tests/test_look.gd`; gap: setting row, persistence untested |
| Camera shake (`shake`, default true) | `src/core/save.js` defaultSettings | R2 | wip | default in `tests/test_save.gd`; gap: persistence across restart untested, effect unchecked |
| Hints (`hints`, default true) | `src/core/save.js` defaultSettings | R2 | wip | default in `tests/test_save.gd`; gap: persistence across restart untested, effect unchecked |
| Language (zh-CN only) (`lang`, default "zh-CN") | `src/core/save.js` defaultSettings | R2 | done | `tests/test_save.gd`: every web defaultSettings field present; zh-CN only |
| Ambient occlusion (`postAO`, default true) | `src/core/save.js` defaultSettings | R2 | wip | default in `tests/test_save.gd`; gap: persistence across restart untested, effect unchecked |
| Bloom (`postBloom`, default true) | `src/core/save.js` defaultSettings | R2 | wip | default in `tests/test_save.gd`; gap: persistence across restart untested, effect unchecked |
| Light shafts (`postShafts`, default true) | `src/core/save.js` defaultSettings | R2 | wip | default in `tests/test_save.gd`; gap: persistence across restart untested, effect unchecked |
| Look soft / vivid (`look`, default "soft") | `src/core/save.js` defaultSettings | R2 | wip | default in `tests/test_save.gd`; gap: persistence across restart untested, effect unchecked |
| Cinematic camera (slow motion, cuts, flashes) (`cinematic`, default true) | `src/core/save.js` defaultSettings | R2 | wip | default in `tests/test_save.gd`; gap: persistence across restart untested, effect unchecked |
| Key rebinding (`keys`, default {}) | `src/core/save.js` defaultSettings | R2 | wip | default in `tests/test_save.gd`; gap: persistence across restart untested, effect unchecked |
| Sprint hold / toggle (`sprintMode`, default "hold") | `src/core/save.js` defaultSettings | R2 | wip | default in `tests/test_save.gd`; gap: persistence across restart untested, effect unchecked |
| Touch settings (touch, touchSize, touchAlpha, touchSens) and keep1080 | `defaultSettings` | Android | partial | Native touch is always available. Size, opacity and sensitivity are adjustable. Quality controls the 3D cap, including 1080 on high. |
| Desktop display settings: window mode, resolution, vsync, render scale | client only | R4 | wip | `tests/test_save.gd`: display, vsync defaults only; gap: modes untested |

## Story: both episodes

R2 story. Steps from `src/story/questdefs.js` (data/gen `quests`); text `story.quests.*`, dialogue `story.dlg.*`.

| feature | web source | round | status | how verified |
|---|---|---|---|---|
| Quest engine: tracking, step targets, progress counters, grants (spells, abilities, flags), chapter | `src/story/quests.js`, `story.js` S | R2 | done | `tests/test_story.gd` (port of journey-story.mjs) + `tests/test_data.gd` step counts |
| Episodes ep1, ep2 and countries hometown, forest, wilds, bellcrown | `src/data/episodes.js` | R2 | wip | `tests/test_data.gd`: ep1 11 steps, ep2 14; gap: journal / map registry untested |
| Ep. 1 step apprentice.book: 在家中书桌翻开《妮可的冒险谭》 | `questdefs.js`, @book | R2 | done | `tests/test_story.gd`: scripted walk, step advances (fails if stuck) |
| Ep. 1 step apprentice.refusal: 带着候补资格去拜访镇上的魔女 | `questdefs.js`, talk exam @townWitch | R2 | done | `tests/test_story.gd`: scripted walk, step advances (fails if stuck) |
| Ep. 1 step apprentice.request: 去森林小屋拜访星屑魔女芙兰 | `questdefs.js`, talk fran @franDoor | R2 | done | `tests/test_story.gd`: scripted walk, step advances (fails if stuck) |
| Ep. 1 step apprentice.chores: 到小屋旁的草地收拾衣篮 | `questdefs.js`, @franLesson | R2 | done | `tests/test_story.gd`: scripted walk, step advances (fails if stuck) |
| Ep. 1 step apprentice.invitation: 问芙兰什么时候可以开始学魔法 | `questdefs.js`, talk fran @franLesson | R2 | done | `tests/test_story.gd`: scripted walk, step advances (fails if stuck) |
| Ep. 1 step apprentice.storm: 去林间空地。走出两次星光落点，或按住 … 撑起防护罩 | `questdefs.js`, @franTrial | R2 | done | `tests/test_story.gd`: scripted walk, step advances (fails if stuck) |
| Ep. 1 step apprentice.honest: 向芙兰说出真正的感受 | `questdefs.js`, talk fran @franTrial | R2 | done | `tests/test_story.gd`: scripted walk, step advances (fails if stuck) |
| Ep. 1 step apprentice.practice: 一年后。在空地上瞄准芙兰的三颗星，依次用风魔法（…）击中 | `questdefs.js`, @franTrial | R2 | done | `tests/test_story.gd`: scripted walk, step advances (fails if stuck) |
| Ep. 1 step apprentice.duel: 与芙兰对练。观察杖尖的蓄光，… 闪避、… 防护；在她收杖… | `questdefs.js`, @franTrial | R2 | done | `tests/test_story.gd`: scripted walk, step advances (fails if stuck) |
| Ep. 1 step apprentice.invest: 回到芙兰身边，接受魔女的名字和胸针 | `questdefs.js`, talk fran @franTrial | R2 | done | `tests/test_story.gd`: scripted walk, step advances (fails if stuck) |
| Ep. 1 step apprentice.promise: 在西路口向母亲道别 | `questdefs.js`, talk mother @farewell | R2 | done | `tests/test_story.gd`: scripted walk, step advances (fails if stuck) |
| Ep. 2 step mages.lake: 骑扫帚到西方新湖上空，看看日食中的湖面和天空 | `questdefs.js`, @lakeCrossing | R2 | done | `tests/test_story.gd`: scripted walk, step advances (fails if stuck) |
| Ep. 2 step mages.wilds: 按 … 骑上扫帚，朝西飞过旷野驿路 | `questdefs.js`, @wilds | R2 | done | `tests/test_story.gd`: scripted walk, step advances (fails if stuck) |
| Ep. 2 step mages.gate: 继续向西，降低高度，骑扫帚穿过魔法使之国的南门拱洞 | `questdefs.js`, @gate | R2 | done | `tests/test_story.gd`: scripted walk, step advances (fails if stuck) |
| Ep. 2 step mages.collision: 越过城门，升到南街的陶瓦屋脊上方 | `questdefs.js`, @roof | R2 | done | `tests/test_story.gd`: scripted walk, step advances (fails if stuck) |
| Ep. 2 step mages.repair: 在屋顶对准破损的瓦片，靠近按 … 施展修复魔法 | `questdefs.js`, @repair | R2 | done | `tests/test_story.gd`: scripted walk, step advances (fails if stuck) |
| Ep. 2 step mages.inquire: 去商街打听投宿的事 | `questdefs.js`, talk innkeeper @shop | R2 | done | `tests/test_story.gd`: scripted walk, step advances (fails if stuck) |
| Ep. 2 step mages.lodge: 去巷尾旅馆，在前台找沙耶 | `questdefs.js`, talk saya @innDesk | R2 | done | `tests/test_story.gd`: scripted walk, step advances (fails if stuck) |
| Ep. 2 step mages.teach: 到南门外的训练草地，和沙耶一起练习 | `questdefs.js`, talk saya @practice | R2 | done | `tests/test_story.gd`: scripted walk, step advances (fails if stuck) |
| Ep. 2 step mages.course: 骑上扫帚，向沙耶示范穿过三道练习环；… 上升，… 下降 | `questdefs.js`, @practice | R2 | done | `tests/test_story.gd`: scripted walk, step advances (fails if stuck) |
| Ep. 2 step mages.praise: 降落后，帮沙耶找回平衡 | `questdefs.js`, talk saya @practice | R2 | done | `tests/test_story.gd`: scripted walk, step advances (fails if stuck) |
| Ep. 2 step mages.clue: 回街市询问事故时的目击者 | `questdefs.js`, talk innkeeper @shop | R2 | done | `tests/test_story.gd`: scripted walk, step advances (fails if stuck) |
| Ep. 2 step mages.return: 去旅馆客房，和沙耶谈谈失踪的胸针 | `questdefs.js`, talk saya @innRoom | R2 | done | `tests/test_story.gd`: scripted walk, step advances (fails if stuck) |
| Ep. 2 step mages.hat: 在旅馆客房把备用帽子送给沙耶 | `questdefs.js`, talk saya @innRoom | R2 | done | `tests/test_story.gd`: scripted walk, step advances (fails if stuck) |
| Ep. 2 step mages.depart: 在南城门与沙耶道别，继续旅行 | `questdefs.js`, talk saya @gate | R2 | done | `tests/test_story.gd`: scripted walk, step advances (fails if stuck) |
| Dialogue scripts (22) with speakers and acting | `src/locales/zh-CN/story.dlg.*` | R2 | wip | `tests/test_data.gd` scripts load; gap: not every script played |
| Story cast placement per step (father, mother, exam witch, Fran, Saya, innkeeper) | `src/story/episode-cast.js` homes(), `src/data/journey-cast.js` | R2 | done | `tests/test_story.gd`: talk steps offer interact at the cast anchor |
| Outfit follows the story while an episode is active, player choice after | `src/data/outfits.js` storyOutfit | R2 | done | `tests/test_player.gd` + `tests/test_story.gd`: outfit per step and after credits |
| Set pieces: Fran's practice stars, Saya's practice hoops, the chores basket, the signal ring | `src/story/episode-scenes.js` | R2 | wip | `tests/test_story.gd`: practice stars, hoop course, chores; gap: signal and basket unverified |
| Fran's meteor set piece | `src/story/fran-meteor.js` | R2 | done | `tests/test_story.gd`: meteor falls once, makes the trial lake |
| Rooftop collision and the tile mending (repair) | `story.js` crash, `mages.collision/repair` | R2 | wip | `tests/test_story.gd`: crash, brooch lost, repair; gap: repaired roof mesh missing |
| Epilogue then credits then free travel; banner with the journal key | `questdefs.js` onComplete | R2 | done | `tests/test_story.gd`: credits roll to play, chapter 2 free travel |
| Journal notes keyed by story flags | `story.js` journalNotes | R2 | wip | unverified: no journal-notes test |
| Fran's spar, story bout (3 movements, outcomes break / yield / hold) | `src/story/fran-spar.js` MODES.story, `combat.md` "Fran's spar" | R2 | done | `tests/test_combat_spar.gd`: movements, break / yield / hold; `tests/test_story.gd` bouts |
| Spar lesson lock: 按 … 锁定芙兰 | `src/story/spar-lessons.js` | R2 | wip | `tests/test_story.gd`: lessons skip with interact; gap: lesson checks untested |
| Spar lesson dodge: 光弹飞来时按 … 闪身——贴着它闪开，时间会慢下来 | `src/story/spar-lessons.js` | R2 | wip | `tests/test_story.gd`: lessons skip with interact; gap: lesson checks untested |
| Spar lesson guard: 按住 … 撑起结界；等光弹快到时再举起，能把它弹回去 | `src/story/spar-lessons.js` | R2 | wip | `tests/test_story.gd`: lessons skip with interact; gap: lesson checks untested |
| Spar lesson counter: 在她收杖时用魔力弹 … 回击 | `src/story/spar-lessons.js` | R2 | wip | `tests/test_story.gd`: lessons skip with interact; gap: lesson checks untested |
| Spar lesson answer: 她画阵时用 … 放出克制的元素：风吹散星尘，火化开冰… | `src/story/spar-lessons.js` | R2 | wip | `tests/test_story.gd`: lessons skip with interact; gap: lesson checks untested |
| Spar lesson weave: 交替使用不同的元素打它——金线涨满，它就会失衡 | `src/story/spar-lessons.js` | R2 | wip | `tests/test_story.gd`: lessons skip with interact; gap: lesson checks untested |
| Spar lesson read: 在它扑到的一瞬间按 …，或刚好撑起 …，就能看破它的… | `src/story/spar-lessons.js` | R2 | wip | `tests/test_story.gd`: lessons skip with interact; gap: lesson checks untested |
| Spar lesson rally: 打倒星尘狼 | `src/story/spar-lessons.js` | R2 | wip | `tests/test_story.gd`: lessons skip with interact; gap: lesson checks untested |
| Spar lesson air: 她在空中时，用风魔法把她吹下扫帚 | `src/story/spar-lessons.js` | R2 | wip | `tests/test_story.gd`: lessons skip with interact; gap: lesson checks untested |
| Spar lesson free: 自由比试：打破芙兰的结界，或撑到她收手 | `src/story/spar-lessons.js` | R2 | wip | `tests/test_story.gd`: lessons skip with interact; gap: lesson checks untested |
| Fran's recollection (re-challenge): 4th movement, beams, reflects, fusions | `fran-spar.js` MODES.recall | R2 | wip | `tests/test_combat_spar.gd`: recall 480 hp, movement 3, beam, 对波; gap: pacing, fusions untested |

## Onboarding and tutorials

R2 story (taught in context on the journal notes / coach card).

| feature | web source | round | status | how verified |
|---|---|---|---|---|
| Onboarding beat sprint: 按住 … 疾跑 | `src/gameplay/onboarding.js` BEATS | R2 | wip | beat queued (`tests/test_onboarding.gd` generic flow); gap: per-beat trigger untested |
| Onboarding beat broom_call: 按 … 唤出扫帚，骑上去 | `src/gameplay/onboarding.js` BEATS | R2 | wip | beat queued (`tests/test_onboarding.gd` generic flow); gap: per-beat trigger untested |
| Onboarding beat broom_climb: … 上升，… 下降 | `src/gameplay/onboarding.js` BEATS | R2 | wip | beat queued (`tests/test_onboarding.gd` generic flow); gap: per-beat trigger untested |
| Onboarding beat boost: 按住 … 疾飞；疾飞要花魔力 | `src/gameplay/onboarding.js` BEATS | R2 | wip | beat queued (`tests/test_onboarding.gd` generic flow); gap: per-beat trigger untested |
| Onboarding beat empty: 魔力用尽时扫帚会慢慢落下。落地歇一歇，魔力会回来，白天和灯火… | `src/gameplay/onboarding.js` BEATS | R2 | wip | beat queued (`tests/test_onboarding.gd` generic flow); gap: per-beat trigger untested |
| Onboarding beat dive: 压低视角向下冲，拿高度换速度，再拉起来 | `src/gameplay/onboarding.js` BEATS | R2 | wip | beat queued (`tests/test_onboarding.gd` generic flow); gap: per-beat trigger untested |
| Onboarding beat land: 按 … 收起扫帚落地 | `src/gameplay/onboarding.js` BEATS | R2 | wip | beat queued (`tests/test_onboarding.gd` generic flow); gap: per-beat trigger untested |
| Onboarding beat heal: 按 … 吃一块面包，回复体力 | `src/gameplay/onboarding.js` BEATS | R2 | wip | beat queued (`tests/test_onboarding.gd` generic flow); gap: per-beat trigger untested |
| Onboarding beat respawn: 倒下后会在最近的歇脚处醒来；旅途会自动记下 | `src/gameplay/onboarding.js` BEATS | R2 | wip | beat queued (`tests/test_onboarding.gd` generic flow); gap: per-beat trigger untested |
| Onboarding beat wheel: 按住 … 打开魔法轮盘，朝想用的元素一拨，松开定下 | `src/gameplay/onboarding.js` BEATS | R2 | wip | beat queued (`tests/test_onboarding.gd` generic flow); gap: per-beat trigger untested |
| Onboarding beat grassfire: 火会顺着干草蔓延，也会烧到你自己。烧焦的地方，过一阵会重新长… | `src/gameplay/onboarding.js` BEATS | R2 | wip | beat queued (`tests/test_onboarding.gd` generic flow); gap: per-beat trigger untested |
| Onboarding beat fanfire: 对着火放风魔法，火会被扇大 | `src/gameplay/onboarding.js` BEATS | R2 | wip | beat queued (`tests/test_onboarding.gd` generic flow); gap: per-beat trigger untested |
| Onboarding beat freeze: 对水面放冰魔法，冻住的水可以踩上去 | `src/gameplay/onboarding.js` BEATS | R2 | wip | beat queued (`tests/test_onboarding.gd` generic flow); gap: per-beat trigger untested |
| Onboarding beat conduct: 雷会顺着水传开：先弄湿，再放雷 | `src/gameplay/onboarding.js` BEATS | R2 | wip | beat queued (`tests/test_onboarding.gd` generic flow); gap: per-beat trigger untested |
| Onboarding beat earthwall: 土魔法能立起石壁，挡在你和敌人之间 | `src/gameplay/onboarding.js` BEATS | R2 | wip | beat queued (`tests/test_onboarding.gd` generic flow); gap: per-beat trigger untested |
| Onboarding beat map: 按 … 打开地图：地标、迷星和石碑都会记在上面 | `src/gameplay/onboarding.js` BEATS | R2 | wip | beat queued (`tests/test_onboarding.gd` generic flow); gap: per-beat trigger untested |
| Onboarding beat journal: 按 … 打开手记：目标、旅途见闻、元素笔记都在里面 | `src/gameplay/onboarding.js` BEATS | R2 | wip | beat queued (`tests/test_onboarding.gd` generic flow); gap: per-beat trigger untested |
| Onboarding beat pages: 原野上刻着元素纹章的旧石碑守着二阶的书页，路上留意它们的微光 | `src/gameplay/onboarding.js` BEATS | R2 | wip | beat queued (generic flow); gap: trigger needs R4 activities |
| Onboarding beat rings: 骑着扫帚穿过光环就开始计时，按时飞完能拿奖牌 | `src/gameplay/onboarding.js` BEATS | R2 | wip | beat queued (generic flow); gap: trigger needs R4 activities |
| Onboarding beat shop: 魔法使之国旅店的柜台，能用星屑换来成长：体力、魔力、扫帚、魔… | `src/gameplay/onboarding.js` BEATS | R2 | wip | beat queued (generic flow); gap: per-beat trigger untested |
| Onboarding beat wardrobe: 打开手记（…），在「衣装」一页挑选 | `src/gameplay/onboarding.js` BEATS | R2 | wip | beat queued (generic flow); gap: per-beat trigger untested |
| Onboarding beat touch_look: 在屏幕右半边拖动转动视角，左下的摇杆移动 | `src/gameplay/onboarding.js` BEATS | Android | done | Counts camera drags and aimed attacks independently of menu gestures. `tests/test_touch.gd` checks the 180-unit threshold. |
| Movement hint climb: 往上推着攀上去；… 向上一跃，… 松手 | `src/player/move-hints.js` | R2 | wip | unverified: movement hints have no test |
| Movement hint winded: 在平地上歇一歇，等花环满了再跑、再攀 | `src/player/move-hints.js` | R2 | wip | unverified: movement hints have no test |
| Movement hint swim: 按住 … 快游一段 | `src/player/move-hints.js` | R2 | wip | unverified: movement hints have no test |
| Movement hint water_dive: 贴水面飞行时按住 … | `src/player/move-hints.js` | R2 | wip | unverified: movement hints have no test |
| Movement hint slide: 顺着坡跑时按住 …，左右拐弯 | `src/player/move-hints.js` | R2 | wip | unverified: movement hints have no test |
| Movement hint eave: 屋顶还是骑扫帚上去吧：… | `src/player/move-hints.js` | R2 | wip | unverified: movement hints have no test |

## Saves

R2 story.

| feature | web source | round | status | how verified |
|---|---|---|---|---|
| Save state: 29 top-level fields (version, playTime, player, checkpoint, upgrades, inventory, spells, selectedSpell, abilities, gauge, flags, spellScars, destruction, quests, lanterns, greatLanterns, collected, discovered, stamps, defeated, races, lore, elementNotes, stats, combat, outfit, wilds, errands, craft) | `src/core/save.js` defaultState | R2 | done | `tests/test_save.gd`: every web field present, sanitize, write / load round trip |
| Save slot in user://, autosave (45 s), continue / overwrite, settings saved apart | `save.js` | R2 | wip | `tests/test_save.gd`: continue, write; gap: autosave 45 s, overwrite untested |
| Old-save backfill on load (story progress, craft LEARN, outfit) | `story.js start()`, `craft LEARN` | R2 | done | `tests/test_story.gd`: save at lodge continues, small forms kept; `tests/test_save.gd` sanitize |
| Import of a web save (localStorage JSON) into the client | client only | R2 | done | `tests/test_save.gd`: web localStorage dump imports with flags, quests, lake |

## Spells and elements

R3 spells. Names from `spells.book.*`, combos from `elements.combo.*`.

| feature | web source | round | status | how verified |
|---|---|---|---|---|
| Spell charm, small form 「魔力弹」 | `src/spells/book.js` BOOK, `forms.js` | R3 | wip | `tests/test_magic.gd`: every small and big form casts; gap: cost, damage vs BOOK only for fire small |
| Spell fire, small form 「火球」 | `src/spells/book.js` BOOK, `forms.js` | R3 | wip | `tests/test_magic.gd`: every small and big form casts; gap: cost, damage vs BOOK only for fire small |
| Spell fire, charged form 「爆炎」 (tier 2) | `book.js`, `spells.md` "Spell tiers" | R3 | wip | `tests/test_magic.gd`: every small and big form casts; gap: cost, damage vs BOOK only for fire small |
| Spell water, small form 「水弹」 | `src/spells/book.js` BOOK, `forms.js` | R3 | wip | `tests/test_magic.gd`: every small and big form casts; gap: cost, damage vs BOOK only for fire small |
| Spell water, charged form 「雨云」 (tier 2) | `book.js`, `spells.md` "Spell tiers" | R3 | wip | `tests/test_magic.gd`: every small and big form casts; gap: cost, damage vs BOOK only for fire small |
| Spell ice, small form 「冰枪」 | `src/spells/book.js` BOOK, `forms.js` | R3 | wip | `tests/test_magic.gd`: every small and big form casts; gap: cost, damage vs BOOK only for fire small |
| Spell ice, charged form 「冰台」 (tier 2) | `book.js`, `spells.md` "Spell tiers" | R3 | wip | `tests/test_magic.gd`: every small and big form casts; gap: cost, damage vs BOOK only for fire small |
| Spell wind, small form 「风刃」 | `src/spells/book.js` BOOK, `forms.js` | R3 | wip | `tests/test_magic.gd`: every small and big form casts; gap: cost, damage vs BOOK only for fire small |
| Spell wind, charged form 「上升气流」 (tier 2) | `book.js`, `spells.md` "Spell tiers" | R3 | wip | `tests/test_magic.gd`: every small and big form casts; gap: cost, damage vs BOOK only for fire small |
| Spell thunder, small form 「落雷」 | `src/spells/book.js` BOOK, `forms.js` | R3 | wip | `tests/test_magic.gd`: every small and big form casts; gap: cost, damage vs BOOK only for fire small |
| Spell thunder, charged form 「雷暴」 (tier 2) | `book.js`, `spells.md` "Spell tiers" | R3 | wip | `tests/test_magic.gd`: every small and big form casts; gap: cost, damage vs BOOK only for fire small |
| Spell earth, small form 「石柱」 | `src/spells/book.js` BOOK, `forms.js` | R3 | wip | `tests/test_magic.gd`: every small and big form casts; gap: cost, damage vs BOOK only for fire small |
| Spell earth, charged form 「落石」 (tier 2) | `book.js`, `spells.md` "Spell tiers" | R3 | wip | `tests/test_magic.gd`: every small and big form casts; gap: cost, damage vs BOOK only for fire small |
| Spell sun, small form 「光球」 | `src/spells/book.js` BOOK, `forms.js` | R3 | wip | `tests/test_magic.gd`: every small and big form casts; gap: cost, damage vs BOOK only for fire small |
| Spell sun, charged form 「光束」 (tier 2) | `book.js`, `spells.md` "Spell tiers" | R3 | wip | `tests/test_magic.gd`: every small and big form casts; gap: cost, damage vs BOOK only for fire small |
| Spell moon, small form 「悬浮」 | `src/spells/book.js` BOOK, `forms.js` | R3 | wip | `tests/test_magic.gd`: every small and big form casts; gap: cost, damage vs BOOK only for fire small |
| Spell moon, charged form 「缓速领域」 (tier 2) | `book.js`, `spells.md` "Spell tiers" | R3 | wip | `tests/test_magic.gd`: every small and big form casts; gap: cost, damage vs BOOK only for fire small |
| Spell guard, small form 「防护罩」 | `src/spells/book.js` BOOK, `forms.js` | R3 | wip | `tests/test_magic.gd`: learned with every art; gap: cast, cost untested |
| Spell shikigami, small form 「飞鸟」 (here 「纸鸟」) | `src/spells/book.js` BOOK, `forms.js` | R3 | done | `tests/test_tryouts.gd`: called with the key, fetch, fight; `tests/test_key_split.gd` |
| Spell kinkan, small form 「聚光」 | `src/spells/book.js` BOOK, `forms.js` | R3 | done | `tests/test_tryouts.gd`: the pillar strikes and takes the gauge; `tests/test_key_split.gd` |
| Casting: aim, auto-aim, hold to charge, cast from the broom (inherits 80 % velocity) | `src/spells/spells.js` | R3 | wip | gap: aim, charge and broom-inherit untested |
| Spell wheel and the selected spell | `src/ui/wheel.js` | R3 | wip | gallery `wheel` capture; gap: selection untested |
| Guard: honeycomb shield, perfect guard reflect (弹反), beam clash (对波, mash attack) | `spells/beams.js`, `combat/pacing.js` | R3 | done | `tests/test_combat.gd`: perfect guard reflects, 对波 mash; `tests/test_combat_spar.gd` beam clash |
| Statuses (burning, wet, frozen, shocked, lit, muddy, chilled) and multipliers | `src/elements/consts.js`, `elements.md` "Element weaving" | R3 | wip | `tests/test_magic.gd`: burning, wet, frozen, muddy; gap: shocked, lit, chilled, timings |
| Ground fields (puddle, charged, icesheet, steam, mud, frost, lava) with lifetimes | `src/elements/fields.js` | R3 | wip | `tests/test_magic.gd`: puddle, charged, steam lifetimes; gap: other fields untested |
| Combo conduct (reaction) 「导电」 | `src/elements/catalog.js` COMBOS | R3 | wip | `tests/test_magic.gd` accepts conduct or split; gap: exact reaction unchecked |
| Combo steam (reaction) 「蒸腾」 | `src/elements/catalog.js` COMBOS | R3 | done | `tests/test_magic.gd`: reaction fires; discovery note unchecked |
| Combo freeze (reaction) 「冻结」 | `src/elements/catalog.js` COMBOS | R3 | done | `tests/test_magic.gd`: reaction fires; discovery note unchecked |
| Combo melt (reaction) 「融冰」 | `src/elements/catalog.js` COMBOS | R3 | done | `tests/test_magic.gd`: reaction fires; discovery note unchecked |
| Combo shatter (reaction) 「碎冰」 | `src/elements/catalog.js` COMBOS | R3 | done | `tests/test_magic.gd`: reaction fires; discovery note unchecked |
| Combo overload (reaction) 「爆燃」 | `src/elements/catalog.js` COMBOS | R3 | wip | recipe in `consts.gd`; gap: no test triggers it |
| Combo fan (reaction) 「风助火势」 | `src/elements/catalog.js` COMBOS | R3 | done | `tests/test_magic.gd`: reaction fires; discovery note unchecked |
| Combo mire (reaction) 「泥泞」 | `src/elements/catalog.js` COMBOS | R3 | wip | `tests/test_magic.gd` accepts muddy or mire; gap: exact reaction unchecked |
| Combo charged (field) 「电光水洼」 | `src/elements/catalog.js` COMBOS | R3 | done | `tests/test_magic.gd`: reaction fires; discovery note unchecked |
| Combo icesheet (field) 「冰封水洼」 | `src/elements/catalog.js` COMBOS | R3 | wip | recipe in `consts.gd`; gap: no test triggers it |
| Combo steamcloud (field) 「蒸汽云」 | `src/elements/catalog.js` COMBOS | R3 | done | `tests/test_magic.gd`: reaction fires; discovery note unchecked |
| Combo mud (field) 「泥沼」 | `src/elements/catalog.js` COMBOS | R3 | wip | recipe in `consts.gd`; gap: no test triggers it |
| Combo lava (field) 「熔岩」 | `src/elements/catalog.js` COMBOS | R3 | wip | recipe in `consts.gd`; gap: no test triggers it |
| Combo thawground (field) 「融霜」 | `src/elements/catalog.js` COMBOS | R3 | wip | recipe in `consts.gd`; gap: no test triggers it |
| Combo quench (field) 「淬石」 | `src/elements/catalog.js` COMBOS | R3 | wip | recipe in `consts.gd`; gap: no test triggers it |
| Combo rime (field) 「凝霜」 | `src/elements/catalog.js` COMBOS | R3 | wip | recipe in `consts.gd`; gap: no test triggers it |
| Combo chargedfog (field) 「雷雾」 | `src/elements/catalog.js` COMBOS | R3 | wip | recipe in `consts.gd`; gap: no test triggers it |
| Combo firewhirl (fusion) 「炎旋」 | `src/elements/catalog.js` COMBOS | R3 | done | `tests/test_magic.gd`: reaction fires; discovery note unchecked |
| Combo thunderwhirl (fusion) 「雷旋」 | `src/elements/catalog.js` COMBOS | R3 | wip | recipe in `consts.gd`; gap: no test triggers it |
| Combo frostwhirl (fusion) 「冰旋」 | `src/elements/catalog.js` COMBOS | R3 | wip | recipe in `consts.gd`; gap: no test triggers it |
| Combo waterspout (fusion) 「水龙卷」 | `src/elements/catalog.js` COMBOS | R3 | done | `tests/test_magic.gd`: reaction fires; discovery note unchecked |
| Combo thunderstorm (fusion) 「雷雨云」 | `src/elements/catalog.js` COMBOS | R3 | done | `tests/test_magic.gd`: reaction fires; discovery note unchecked |
| Combo hailstorm (fusion) 「冰雹」 | `src/elements/catalog.js` COMBOS | R3 | wip | recipe in `consts.gd`; gap: no test triggers it |
| Combo squall (fusion) 「骤雨」 | `src/elements/catalog.js` COMBOS | R3 | wip | recipe in `consts.gd`; gap: no test triggers it |
| Combo warmfog (fusion) 「暖雾」 | `src/elements/catalog.js` COMBOS | R3 | wip | recipe in `consts.gd`; gap: no test triggers it |
| Combo fanfire (fusion) 「风火」 | `src/elements/catalog.js` COMBOS | R3 | wip | recipe in `consts.gd`; gap: no test triggers it |
| Combo lightningrod (fusion) 「引雷石柱」 | `src/elements/catalog.js` COMBOS | R3 | done | `tests/test_magic.gd`: reaction fires; discovery note unchecked |
| Combo steamblast (fusion) 「蒸爆」 | `src/elements/catalog.js` COMBOS | R3 | done | `tests/test_magic.gd`: reaction fires; discovery note unchecked |
| Combo tidal (fusion) 「巨浪」 | `src/elements/catalog.js` COMBOS | R3 | wip | recipe in `consts.gd`; gap: no test triggers it |
| Element chemistry in the world: grass fires, burning wood, rain wets, water douses, ice freezes water | `src/elements/*`, `fire.js`, `flames.js` | R3 | done | `tests/test_magic.gd`: grass fire spreads, water extinguishes, wet ground; `tests/test_craft.gd` charred tree |
| Fire look: flame cards, embers, smoke | `src/elements/flames.js`, `elements.md` "Fire look" | R3 | wip | fx flame cards (fx.md); gap: flame cells have no embers or smoke |
| Magic VFX: circles, comet trails, starbursts, slow-motion beats, duel framing | `src/fx/*`, `fx.md` | R3 | wip | `tests/test_fx.gd` + `--fx-demo` captures; gap: no heat haze, distortion |
| Terrain destruction: craters, uplifts, felled trees, rubble, broken walls; carveGuard protection | `src/world/destruction.js`, `terrain.md` "Destruction round" | R3 | wip | `tests/test_magic_dig.gd`: crater save round trip; gap: rocks, ruins have no wreck API |
| Recovery over playTime: scorch 4 min, grass 2.5–6 min, burned trees 8+4 min, saplings 20/30 min | `terrain.md` "Recovery" | R3 | wip | unverified: no recovery-over-time test |

## Combat

R3 combat. Names from `combat.enemy.*`; bestiary `combat.md` "Journey bestiary".

| feature | web source | round | status | how verified |
|---|---|---|---|---|
| Foe paper 「流浪书页」 | `src/combat/types.js`, `beasts.js`, `rogues.js` | R3 | done | `tests/test_combat.gd`: hp and poise equal web, every type alive; fight-pacing port not done |
| Foe blob 「泥沼团」 | `src/combat/types.js`, `beasts.js`, `rogues.js` | R3 | done | `tests/test_combat.gd`: hp and poise equal web, every type alive; fight-pacing port not done |
| Foe blob_small 「小泥团」 | `src/combat/types.js`, `beasts.js`, `rogues.js` | R3 | done | `tests/test_combat.gd`: hp and poise equal web, every type alive; fight-pacing port not done |
| Foe wolf 「荒原狼」 | `src/combat/types.js`, `beasts.js`, `rogues.js` | R3 | done | `tests/test_combat.gd`: hp and poise equal web, every type alive; fight-pacing port not done |
| Foe moth 「啄星蝠」 | `src/combat/types.js`, `beasts.js`, `rogues.js` | R3 | done | `tests/test_combat.gd`: hp and poise equal web, every type alive; fight-pacing port not done |
| Foe wisp 「迷路的灯火」 | `src/combat/types.js`, `beasts.js`, `rogues.js` | R3 | done | `tests/test_combat.gd`: hp and poise equal web, every type alive; fight-pacing port not done |
| Foe golem 「隘口石卫」 | `src/combat/types.js`, `beasts.js`, `rogues.js` | R3 | done | `tests/test_combat.gd`: hp and poise equal web, every type alive; fight-pacing port not done |
| Foe froststag 「霜角鹿」 | `src/combat/types.js`, `beasts.js`, `rogues.js` | R3 | done | `tests/test_combat.gd`: hp and poise equal web, every type alive; fight-pacing port not done |
| Foe embersnake 「余烬蛇」 | `src/combat/types.js`, `beasts.js`, `rogues.js` | R3 | done | `tests/test_combat.gd`: hp and poise equal web, every type alive; fight-pacing port not done |
| Foe caster 「拦路魔法使」 | `src/combat/types.js`, `beasts.js`, `rogues.js` | R3 | done | `tests/test_combat.gd`: hp and poise equal web, every type alive; fight-pacing port not done |
| Foe raider 「黑帚强盗」 | `src/combat/types.js`, `beasts.js`, `rogues.js` | R3 | done | `tests/test_combat.gd`: hp and poise equal web, every type alive; fight-pacing port not done |
| Foe thief 「扒手魔女」 | `src/combat/types.js`, `beasts.js`, `rogues.js` | R3 | done | `tests/test_combat.gd`: hp and poise equal web, every type alive; fight-pacing port not done |
| Camp moor_pages | `src/data/camps.js` CAMPS | R3 | done | `tests/test_combat_journey.gd`: camp centre and ring on valid ground, 23 camps, spawn / rest / respawn / save |
| Camp moor_bog | `src/data/camps.js` CAMPS | R3 | done | `tests/test_combat_journey.gd`: camp centre and ring on valid ground, 23 camps, spawn / rest / respawn / save |
| Camp moor_wolves | `src/data/camps.js` CAMPS | R3 | done | `tests/test_combat_journey.gd`: camp centre and ring on valid ground, 23 camps, spawn / rest / respawn / save |
| Camp moor_west | `src/data/camps.js` CAMPS | R3 | done | `tests/test_combat_journey.gd`: camp centre and ring on valid ground, 23 camps, spawn / rest / respawn / save |
| Camp brook_bats | `src/data/camps.js` CAMPS | R3 | done | `tests/test_combat_journey.gd`: camp centre and ring on valid ground, 23 camps, spawn / rest / respawn / save |
| Camp brook_mage | `src/data/camps.js` CAMPS | R3 | done | `tests/test_combat_journey.gd`: camp centre and ring on valid ground, 23 camps, spawn / rest / respawn / save |
| Camp wilds_pack | `src/data/camps.js` CAMPS | R3 | done | `tests/test_combat_journey.gd`: camp centre and ring on valid ground, 23 camps, spawn / rest / respawn / save |
| Camp wilds_bandits | `src/data/camps.js` CAMPS | R3 | done | `tests/test_combat_journey.gd`: camp centre and ring on valid ground, 23 camps, spawn / rest / respawn / save |
| Camp wilds_den | `src/data/camps.js` CAMPS | R3 | done | `tests/test_combat_journey.gd`: camp centre and ring on valid ground, 23 camps, spawn / rest / respawn / save |
| Camp wilds_bog | `src/data/camps.js` CAMPS | R3 | done | `tests/test_combat_journey.gd`: camp centre and ring on valid ground, 23 camps, spawn / rest / respawn / save |
| Camp wilds_roost | `src/data/camps.js` CAMPS | R3 | done | `tests/test_combat_journey.gd`: camp centre and ring on valid ground, 23 camps, spawn / rest / respawn / save |
| Camp road_mages | `src/data/camps.js` CAMPS | R3 | done | `tests/test_combat_journey.gd`: camp centre and ring on valid ground, 23 camps, spawn / rest / respawn / save |
| Camp road_snakes | `src/data/camps.js` CAMPS | R3 | done | `tests/test_combat_journey.gd`: camp centre and ring on valid ground, 23 camps, spawn / rest / respawn / save |
| Camp road_pack | `src/data/camps.js` CAMPS | R3 | done | `tests/test_combat_journey.gd`: camp centre and ring on valid ground, 23 camps, spawn / rest / respawn / save |
| Camp pass_ruin_n | `src/data/camps.js` CAMPS | R3 | done | `tests/test_combat_journey.gd`: camp centre and ring on valid ground, 23 camps, spawn / rest / respawn / save |
| Camp pass_ruin_s | `src/data/camps.js` CAMPS | R3 | done | `tests/test_combat_journey.gd`: camp centre and ring on valid ground, 23 camps, spawn / rest / respawn / save |
| Camp pass_stags | `src/data/camps.js` CAMPS | R3 | done | `tests/test_combat_journey.gd`: camp centre and ring on valid ground, 23 camps, spawn / rest / respawn / save |
| Camp pass_post | `src/data/camps.js` CAMPS | R3 | done | `tests/test_combat_journey.gd`: camp centre and ring on valid ground, 23 camps, spawn / rest / respawn / save |
| Camp pass_roost | `src/data/camps.js` CAMPS | R3 | done | `tests/test_combat_journey.gd`: camp centre and ring on valid ground, 23 camps, spawn / rest / respawn / save |
| Named elite greymane 「灰鬃」 | `camps.js` ELITES | R3 | done | `tests/test_combat_journey.gd`: named elite out, hp, escorts, remembered |
| Named elite crowfeather 「鸦羽」 | `camps.js` ELITES | R3 | done | `tests/test_combat_journey.gd`: named elite out, hp, escorts, remembered |
| Named elite redthroat 「赤喉」 | `camps.js` ELITES | R3 | done | `tests/test_combat_journey.gd`: named elite out, hp, escorts, remembered |
| Named elite mossback 「苔背」 | `camps.js` ELITES | R3 | done | `tests/test_combat_journey.gd`: named elite out, hp, escorts, remembered |
| Named elite whitecrown 「白冠」 | `camps.js` ELITES | R3 | done | `tests/test_combat_journey.gd`: named elite out, hp, escorts, remembered |
| Foe antiquarian 「古玩商」 (Antiquarian Guild, 95 hp; disguised merchant) | `src/combat/antiquarians.js`, web #64 | R4 | done | `tests/test_combat_rogues.gd`: hp, toss damage, speed, disguise, poise 30, body on disk |
| Foe antiquarian_guard 「古玩商护卫」 (Antiquarian Guild, 125 hp; disguised merchant) | `src/combat/antiquarians.js`, web #64 | R4 | done | `tests/test_combat_rogues.gd`: hp, toss damage, speed, disguise, poise 30, body on disk |
| Foe antiquarian_lead 「古玩商首领」 (Antiquarian Guild, 175 hp; disguised merchant) | `src/combat/antiquarians.js`, web #64 | R4 | done | `tests/test_combat_rogues.gd`: hp, toss damage, speed, disguise, poise 30, body on disk |
| Guild reveal: elaina robe within 10.2 m, a cast within 14 m or a hit; toast 「古玩商出手了，小心脚下。」 | `antiquarians.js` `expose` | R4 | done | `tests/test_combat_rogues.gd`: cast 22 m vs 4 m, outfit and 2.8 m height gate, `encounter:revealed` once |
| Guild dust trap: telegraphed 1.65 m ring after 0.7 s, step or jump out, calm cancels, 18 m leash | `antiquarians.js` `toss` | R4 | done | `tests/test_combat_rogues.gd`: stepped-out trap misses, standing hit for 10, calm, leash |
| Guild costumes on pooled village rigs (no leak into the next encounter) | `antiquarians.js` `setVisible`, `guild-play.js` | R4 | done | `tests/test_combat_rogues.gd`: pooled body takes no costume, hat or broom across |
| Camp antique_stall (Antiquarian Guild, plain, mobileKinds on phones / low) | `src/data/camps.js`, web #64 | R4 | done | `tests/test_combat_journey.gd`: four guild camps, ring on valid ground, kinds per tier |
| Camp antique_den (Antiquarian Guild, plain, mobileKinds on phones / low) | `src/data/camps.js`, web #64 | R4 | done | `tests/test_combat_journey.gd`: four guild camps, ring on valid ground, kinds per tier |
| Camp antique_grove (Antiquarian Guild, plain, mobileKinds on phones / low) | `src/data/camps.js`, web #64 | R4 | done | `tests/test_combat_journey.gd`: four guild camps, ring on valid ground, kinds per tier |
| Camp antique_quarry (Antiquarian Guild, plain, mobileKinds on phones / low) | `src/data/camps.js`, web #64 | R4 | done | `tests/test_combat_journey.gd`: four guild camps, ring on valid ground, kinds per tier |
| Guild rewards: stardust 5–9, heart 35 % per merchant | `antiquarians.js` types `drops` | R4 | wip | drops table in `combat` types; gap: payout untested |
| Disguised merchants stay out of aim assist and lock-on; exposed ones are labelled | web commit ec8abad | R4 | wip | code in `combat.gd`, `spells.gd`; gap: untested |
| Roadside roamers (42 spots, ≤ 8 alive, respawn 150–210 s) | `camps.js` SPRINKLE | R3 | wip | `tests/test_combat_journey.gd`: 42 spots equal web; gap: ≤ 8 alive untested |
| Lake-shore ring after the eclipse | `camps.js` SHORE | R3 | wip | `tests/test_combat_journey.gd`: 5 shore spots; gap: live shore spawn untested |
| Air ambushes (bats, raiders) over the wilds and pass | `encounters.js` | R3 | wip | gap: only gates tested, ambush spawn untested live |
| The pickpocket witch | `rogues.js` | R3 | wip | `tests/test_combat_rogues.gd`: grab, flee, catch; gap: spawn untested live |
| No foes in NO_FOES, before leaving home, near anchors; calm during story | `camps.js` NO_FOES, `encounters.js` calm | R3 | done | `tests/test_combat_journey.gd`: NO_FOES, anchor radius, calm, camps_enabled |
| Wards (counter element ×3), break, reform | `src/combat/wards.js` | R3 | done | `tests/test_combat.gd`: ward cap, counter ×3, break, chip |
| Poise, stagger, interrupt, exposed ×1.5 | `wards.js` | R3 | done | `tests/test_combat.gd`: poise, stagger, exposed ×1.5 |
| Elite affixes (frenzy, warded, bulwark, blink, leech, volatile, pack) | `wards.js` AFFIXES | R3 | wip | `tests/test_combat_journey.gd`: six affixes roll; gap: affix effects untested |
| Longer fights: committed attacks, rally at 40 % (elite 50 %, named 33 %), phase 2 | `src/combat/pacing.js` | R3 | done | `tests/test_combat.gd`: rally at 40 %, named second phase |
| Perfect dodge and reading a pounce | `pacing.js` | R3 | done | `tests/test_combat.gd`: perfect dodge 看破, parry |
| Lock-on (also on the broom) | `combat.js` | R3 | wip | `tests/test_combat_wildlife.gd`: lock never takes animals; gap: cycling untested |
| Combo meter and fight rating (5 ranks, stardust payout) | `src/combat/combo.js` | R3 | wip | `tests/test_combat.gd`: ranks, chain +3; gap: stardust payout untested |
| Foe plates: name, hp with ghost, ward bar, affix chips, 「破绽」 | `src/ui/foes.js` | R3 | wip | gallery `foes`; gap: no web capture to compare |
| Floating combat text (web #47 look) | `src/fx/text.js`, `fx.md` "Combat type round" | R3 | wip | `tests/test_combat.gd`: label shows; gap: plates over text |
| Drops: stardust, hearts, mana, food (magnetised pickups) | `src/data/items.js` PICKUPS / LOOT, `gameplay/pickups.js` | R3 | wip | `tests/test_combat_rogues.gd`: drops tables; gap: pickup payout untested |
| Clearing trial: 5 rounds of stardust phantoms, timed, best time | `src/combat/trials.js` ROUNDS | R3 | done | `tests/test_combat_journey.gd`: five rounds, clear, best time, 80 stardust, fail |
| Wildlife reactions to fights (flee) | `src/combat/wildlife.js` | R3 | done | `tests/test_combat_wildlife.gd`: alert, flee, scare radii |
| Moonveil duels and bosses (RIVALS, ARENAS, DUEL_RINGS) | `src/combat/duel.js`, `bosses.js` | — | n/a | engine leftovers, not in the journey |

## Craft (movement and creation layer)

R3 craft, `craft.md`.

| feature | web source | round | status | how verified |
|---|---|---|---|---|
| Felling trees into physics logs (attack magic, small thunder / earth) | `src/craft/craft.js`, destruction | R3 | done | `tests/test_craft.gd`: birch felled to logs, stump, rewind stands it again |
| 牵星线 star thread: catch (< 600 mass), carry along aim, pull / push, turn | `craft.js` THREAD | R3 | done | `tests/test_craft.gd`: catch, lift, swing, carry speed, release |
| 结星 star knots: tie parts with fixed joints, snip with {cast} | `src/craft/knots.js` KNOT | R3 | done | `tests/test_craft.gd`: magnet, mana, tie, carry assembly, snip |
| Assemblies float; sails catch wind (rafts) | `craft.js` SAIL, PARTS | R3 | done | `tests/test_craft.gd`: logs float, raft with sail runs one gust upright |
| Caps by quality (parts per assembly, tied bodies) | `craft.js` CAPS | R3 | wip | gap: caps by quality untested |
| 溯光 restoration: trees, rock shards, scorch, craters, bridges, props; mana 20 + size | `src/craft/rewind.js` REWIND | R3 | wip | `tests/test_craft.gd`: tree, scorch, crater, crate, post; gap: rock shards, ponds, fields |
| Learning thread after apprentice.chores | `src/data/craft.js` LEARN | R3 | wip | `C.learn` in `tests/test_craft.gd`; gap: quest-step catch-up untested |
| Learning rewind after mages.repair | `src/data/craft.js` LEARN | R3 | wip | `C.learn` in `tests/test_craft.gd`; gap: quest-step catch-up untested |
| Craft site fran_woodpile (woodpile) | `src/data/craft.js` SITES | R3 | wip | gap: woodpile site untested |
| Craft site mend_lake_road (mend, lantern_post) | `src/data/craft.js` SITES | R3 | done | `tests/test_craft.gd`: broken post, rewind, mended, 40 stardust, stamina level |
| Craft site mend_moor_road (mend, lantern_post) | `src/data/craft.js` SITES | R3 | wip | gap: only the lake-road site exercised |
| Craft site mend_wilds_road (mend, lantern_post) | `src/data/craft.js` SITES | R3 | wip | gap: only the lake-road site exercised |

## Open-country activities

R4 activities. Port of `tools/acceptance/journey-activities.mjs` and `journey-errands.mjs`.

| feature | web source | round | status | how verified |
|---|---|---|---|---|
| Stray stars: 39 on landmarks + 9 on peaks, far glint, touch to collect (also from the broom) | `src/data/wilds.js` STARS / PEAK_STARS, `gameplay/wilds.js` | R4 | done | `tests/test_wilds.gd`: 48 stars (39 + 9), touch on foot and from the broom, +3, n/48 toast, saved (round trip) |
| Star rewards every 6 stars (8 rows) and the 「漏星魔女的手记」 lines; growth levels at 12/24/36/48 | `wilds.js` STAR_REWARDS | R4 | done | `tests/test_wilds.gd`: all 8 rows over a full collection (380), note lines, broom / charm / mana / hp at 12 / 24 / 36 / 48 |
| Landmark discovery: name pop-up / banner, map pin, Travel Sights tally across 6 regions | `gameplay/wilds.js` | R4 | done | `tests/test_wilds.gd`: toast / banner, +5, map pin, journal of 6 regions × 45 landmarks, stars and chests per region |
| Cairns (5): 「添一块石头」 | `wilds.js` CAIRNS | R4 | done | `tests/test_wilds.gd`: all 5 through the interact key, +10 each, stars within 700 m sighted, one stone each |
| High points (4) mark nearby stars on the map | `wilds.js` PERCHES | R4 | done | `tests/test_wilds.gd`: all 4 perches mark the stars in reach |
| Puzzle pz_beacon_keep (beacon) at 「烽火古堡」 | `wilds.js` PUZZLES, `gameplay/wilds-puzzles.js` | R4 | done | `tests/test_wilds_puzzles.gd`: fire on the basket lights it (real spells.cast) → solved, chest opened via the interact key, loot paid, saved and loaded |
| Puzzle pz_lighthouse (beacon) at 「海岬灯塔」 | `wilds.js` PUZZLES, `gameplay/wilds-puzzles.js` | R4 | done | `tests/test_wilds_puzzles.gd`: fire on the lamp lights it (real spells.cast) → solved, chest opened via the interact key, loot paid, saved and loaded |
| Puzzle pz_hermit_briar (bramble) at 「隐者小屋」 | `wilds.js` PUZZLES, `gameplay/wilds-puzzles.js` | R4 | done | `tests/test_wilds_puzzles.gd`: fire burns the thicket away (real spells.cast) → solved, chest opened via the interact key, loot paid, saved and loaded |
| Puzzle pz_chapel_briar (bramble) at 「废弃礼拜堂」 | `wilds.js` PUZZLES, `gameplay/wilds-puzzles.js` | R4 | done | `tests/test_wilds_puzzles.gd`: fire burns the thicket away (real spells.cast) → solved, chest opened via the interact key, loot paid, saved and loaded |
| Puzzle pz_farm_briar (bramble) at 「远北农庄」 | `wilds.js` PUZZLES, `gameplay/wilds-puzzles.js` | R4 | done | `tests/test_wilds_puzzles.gd`: fire burns the thicket away (real spells.cast) → solved, chest opened via the interact key, loot paid, saved and loaded |
| Puzzle pz_pass_rubble (rubble) at 「隘口落石」 | `wilds.js` PUZZLES, `gameplay/wilds-puzzles.js` | R4 | done | `tests/test_wilds_puzzles.gd`: thunder shatters the heap (real spells.cast) → solved, chest opened via the interact key, loot paid, saved and loaded |
| Puzzle pz_quarry_rubble (rubble) at 「旧采石场」 | `wilds.js` PUZZLES, `gameplay/wilds-puzzles.js` | R4 | done | `tests/test_wilds_puzzles.gd`: thunder shatters the heap (real spells.cast) → solved, chest opened via the interact key, loot paid, saved and loaded |
| Puzzle pz_aqueduct_rubble (rubble) at 「南方旧水道桥」 | `wilds.js` PUZZLES, `gameplay/wilds-puzzles.js` | R4 | done | `tests/test_wilds_puzzles.gd`: thunder shatters the heap (real spells.cast) → solved, chest opened via the interact key, loot paid, saved and loaded |
| Puzzle pz_tarn_drift (drift) at 「芦苇池」 | `wilds.js` PUZZLES, `gameplay/wilds-puzzles.js` | R4 | done | `tests/test_wilds_puzzles.gd`: big ice freezes the pool (the chest slips first) (real spells.cast) → solved, chest opened via the interact key, loot paid, saved and loaded |
| Puzzle pz_falls_drift (drift) at 「断崖瀑布」 | `wilds.js` PUZZLES, `gameplay/wilds-puzzles.js` | R4 | done | `tests/test_wilds_puzzles.gd`: big ice freezes the pool (the chest slips first) (real spells.cast) → solved, chest opened via the interact key, loot paid, saved and loaded |
| Puzzle pz_charcoal_ember (ember) at 「烧炭人营地」 | `wilds.js` PUZZLES, `gameplay/wilds-puzzles.js` | R4 | done | `tests/test_wilds_puzzles.gd`: water quenches the coals (real spells.cast) → solved, chest opened via the interact key, loot paid, saved and loaded |
| Puzzle pz_moor_circle (circle) at 「草原石环」 | `wilds.js` PUZZLES, `gameplay/wilds-puzzles.js` | R4 | done | `tests/test_wilds_puzzles.gd`: big water wets the stones, thunder charges all 13 (dry: no charge) (real spells.cast) → solved, chest opened via the interact key, loot paid, saved and loaded |
| Puzzle pz_mill_wheel (wheel) at 「风车丘」 | `wilds.js` PUZZLES, `gameplay/wilds-puzzles.js` | R4 | done | `tests/test_wilds_puzzles.gd`: three wind gusts spin it (real spells.cast) → solved, chest opened via the interact key, loot paid, saved and loaded |
| Puzzle pz_crown_wheel (wheel) at 「石冠环」 | `wilds.js` PUZZLES, `gameplay/wilds-puzzles.js` | R4 | done | `tests/test_wilds_puzzles.gd`: three wind gusts spin it (real spells.cast) → solved, chest opened via the interact key, loot paid, saved and loaded |
| Puzzle pz_tor_north_lantern (lantern) at 「北岩丘」 | `wilds.js` PUZZLES, `gameplay/wilds-puzzles.js` | R4 | done | `tests/test_wilds_puzzles.gd`: fire warms it, it rises on the wind, caught (real spells.cast) → solved, chest opened via the interact key, loot paid, saved and loaded |
| Puzzle pz_tor_west_lantern (lantern) at 「西岩丘」 | `wilds.js` PUZZLES, `gameplay/wilds-puzzles.js` | R4 | done | `tests/test_wilds_puzzles.gd`: fire warms it, it rises on the wind, caught (real spells.cast) → solved, chest opened via the interact key, loot paid, saved and loaded |
| Puzzle pz_tor_south_lantern (lantern) at 「南岩丘」 | `wilds.js` PUZZLES, `gameplay/wilds-puzzles.js` | R4 | done | `tests/test_wilds_puzzles.gd`: fire warms it, it rises on the wind, caught (real spells.cast) → solved, chest opened via the interact key, loot paid, saved and loaded |
| Ring course rc_coast 「海岬风环」: timer, medals, best | `wilds.js` RINGS, `wilds-rings.js` | R4 | done | `tests/test_trials.gd`: flown ring by ring on the broom (each course; crossing each ring's plane), race:start / race:finish, next ring bright, gold / silver / bronze / none tiers, best + medal saved, RING_PAY difference, re-arm 3 s, given up (off broom 4 s, 320 m, 300 s), journal row, map pin; the courses are the races (`trials.race_running`) |
| Ring course rc_heart 「古树环线」: timer, medals, best | `wilds.js` RINGS, `wilds-rings.js` | R4 | done | `tests/test_trials.gd`: flown ring by ring on the broom (each course; crossing each ring's plane), race:start / race:finish, next ring bright, gold / silver / bronze / none tiers, best + medal saved, RING_PAY difference, re-arm 3 s, given up (off broom 4 s, 320 m, 300 s), journal row, map pin; the courses are the races (`trials.race_running`) |
| Ring course rc_vale 「南谷环线」: timer, medals, best | `wilds.js` RINGS, `wilds-rings.js` | R4 | done | `tests/test_trials.gd`: flown ring by ring on the broom (each course; crossing each ring's plane), race:start / race:finish, next ring bright, gold / silver / bronze / none tiers, best + medal saved, RING_PAY difference, re-arm 3 s, given up (off broom 4 s, 320 m, 300 s), journal row, map pin; the courses are the races (`trials.race_running`) |
| Page trial pg_wind (wind, harp): sighting, seal, guardian 「卷页守灵」, page → tier 2 | `wilds.js` PAGE_SITES, `wilds-pages.js` | R4 | done | `tests/test_trials.gd`: sighting 85 m (pin, journal note), asleep before majo_named, foe magic ignored, its element opens the seal (all six; wrong element nothing), guardian wakes → fight → kill → page → read → tier 2 learned (pg_wind; known → 160 dust), five candles, lectern immune to thunder, recede on leaving + re-wake, save round trip; guardian itself `tests/test_combat_guardians.gd` |
| Page trial pg_thunder (thunder, rod): sighting, seal, guardian 「引雷幻影」, page → tier 2 | `wilds.js` PAGE_SITES, `wilds-pages.js` | R4 | done | `tests/test_trials.gd`: sighting 85 m (pin, journal note), asleep before majo_named, foe magic ignored, its element opens the seal (all six; wrong element nothing), guardian wakes → fight → kill → page → read → tier 2 learned (pg_wind; known → 160 dust), five candles, lectern immune to thunder, recede on leaving + re-wake, save round trip; guardian itself `tests/test_combat_guardians.gd` |
| Page trial pg_fire (fire, candles): sighting, seal, guardian 「烛焰蛇」, page → tier 2 | `wilds.js` PAGE_SITES, `wilds-pages.js` | R4 | done | `tests/test_trials.gd`: sighting 85 m (pin, journal note), asleep before majo_named, foe magic ignored, its element opens the seal (all six; wrong element nothing), guardian wakes → fight → kill → page → read → tier 2 learned (pg_wind; known → 160 dust), five candles, lectern immune to thunder, recede on leaving + re-wake, save round trip; guardian itself `tests/test_combat_guardians.gd` |
| Page trial pg_earth (earth, lectern): sighting, seal, guardian 「沉碑石卫」, page → tier 2 | `wilds.js` PAGE_SITES, `wilds-pages.js` | R4 | done | `tests/test_trials.gd`: sighting 85 m (pin, journal note), asleep before majo_named, foe magic ignored, its element opens the seal (all six; wrong element nothing), guardian wakes → fight → kill → page → read → tier 2 learned (pg_wind; known → 160 dust), five candles, lectern immune to thunder, recede on leaving + re-wake, save round trip; guardian itself `tests/test_combat_guardians.gd` |
| Page trial pg_water (water, bud): sighting, seal, guardian 「睡莲泥灵」, page → tier 2 | `wilds.js` PAGE_SITES, `wilds-pages.js` | R4 | done | `tests/test_trials.gd`: sighting 85 m (pin, journal note), asleep before majo_named, foe magic ignored, its element opens the seal (all six; wrong element nothing), guardian wakes → fight → kill → page → read → tier 2 learned (pg_wind; known → 160 dust), five candles, lectern immune to thunder, recede on leaving + re-wake, save round trip; guardian itself `tests/test_combat_guardians.gd` |
| Page trial pg_ice (ice, spring): sighting, seal, guardian 「止泉霜鹿」, page → tier 2 | `wilds.js` PAGE_SITES, `wilds-pages.js` | R4 | done | `tests/test_trials.gd`: sighting 85 m (pin, journal note), asleep before majo_named, foe magic ignored, its element opens the seal (all six; wrong element nothing), guardian wakes → fight → kill → page → read → tier 2 learned (pg_wind; known → 160 dust), five candles, lectern immune to thunder, recede on leaving + re-wake, save round trip; guardian itself `tests/test_combat_guardians.gd` |
| Tier-2 lessons at the first page trial: clash, parry, charge, fusion | `src/gameplay/page-lessons.js` | R4 | done | `tests/test_trials.gd`: at the guardian clash (beam:struggle won) → parry (reflect), after the page charge (her element only) → fusion → flags.tier2_lessons, skip with interact, thunder fusion pointer times out at 10 s |
| Exploration economy (~2400 stardust, 6 free growth levels); growth levels (hp, mana, broom, charm, stamina) | `src/data/items.js` UPGRADES | R4 | done | `tests/test_wilds.gd`: every source over a scripted full exploration = 2189 (+ rings 300 at gold = 2489), 6 free levels, levels capped at 5 |
| Errand er_letter (giver marta, moor): 北原农庄的玛尔塔和西原农庄的葛丽塔是一对姐妹，为… | `src/data/errands.js`, `gameplay/errands.js` | R4 | done | `tests/test_errands.gd`: offer through the real dialogue → deliver to greta → reply → done, 90 dust + 2 dango, keepsake recipe |
| Errand er_hat (giver otto, moor): 秋千橡树下的画家，帽子被荒原上的风卷走了。 | `src/data/errands.js`, `gameplay/errands.js` | R4 | done | `tests/test_errands.gd`: offer gust (dialogue hook) launches it, wind spell line catches it, caught → return → done, back on his head; reload mid-chase → snag at moor_snags |
| Errand er_stove (giver hanna, crags): 岩岭上的牧羊人石屋，炉子在昨夜的雨里熄了。 | `src/data/errands.js`, `gameplay/errands.js` | R4 | done | `tests/test_errands.gd`: without fire only the trouble, with fire accepted, fire lights the lantern reactor → warm → done; already burning → warm at once |
| Errand er_ford (giver tomas, heart): 溪上的桥塌了，浅滩的水又涨了。一车南瓜过不了河。 | `src/data/errands.js`, `gameplay/errands.js` | R4 | done | `tests/test_errands.gd`: ice on the brook: sheet + walkable slab, the carter pushes the cart across, step moves on, ice melts; reload keeps him across |
| Errand er_stars (giver ilse, west): 进城的路边祠旁，一位魔女在等一个不会再来的人。 | `src/data/errands.js`, `gameplay/errands.js` | R4 | done | `tests/test_errands.gd`: out only after majo_named, 5 stars not yet, 6 → tell (wilds:star), objective counts |
| Travellers (6) along the road; give way to the main quest within 220 m | `errands.js` ERRAND_NPCS, `errands-npc.js` | R4 | done | `tests/test_errands.gd`: homes at their landmarks (carter on the ford's bank), out only with the broom, load within 140 m recoloured, face her within 7 m, let go beyond 165 m, cast / dialogue find them; a new offer steps aside within 220 m of the story's target, a running errand keeps hers (head look-at: the Actor has none for any NPC) |
| Travel notes at the waysides (9) | `src/data/waysides.js`, `gameplay/travel-notes.js` | R4 | done | `tests/test_travel_notes.gd`: nine spots, record once (flag, toast, journal), westFold heals every time, discovery within 32 m → map pin, wind at the mill records it |
| Collectables in the journey: stray stars, puzzle chests and their loot, foe drops, food items | `items.js` ITEMS / LOOT | R4 | done | `tests/test_wilds_puzzles.gd`: 17 chests pay their stardust and all 12 food kinds; `tests/test_wilds.gd`: stars, foe drops (combat:drop), hearts, every food pickup, eating. The other ITEMS ids are Moonveil leftovers (row below) |
| Lanterns in the journey: beacon baskets and sky-lantern puzzles (above), the mended lantern posts (craft sites) | `wilds.js` PUZZLES, `craft.js` SITES | R4 | done | `tests/test_wilds_puzzles.gd`: both beacons lit, 3 sky lanterns caught; `tests/test_wilds_lanterns.gd`: the 3 road lantern posts mended (stamina + 40 each) |
| Moonveil collectables (moon tears, ema, fox kits, kite, fireflies, lotus), stone / great lanterns, rest posts, races, barrier | `src/gameplay/collect.js`, `lanterns.js`, `races.js`, `mechanics.js` | — | n/a | engine leftovers: imported but never created in the journey |

## World life

R4 life, `life.md`.

| feature | web source | round | status | how verified |
|---|---|---|---|---|
| City of Magic flyers: witches on brooms along sky lanes | `src/world/life/city-flyers*.js` | R4 | done | `tests/test_life_city.gd` (lanes, give-way, tiers); capture `life_city_flyers`; flyers 28 / 76 / 116 / 150 (low / med / high / ultra) |
| City crowds: townsfolk on streets and plazas | `src/world/life/city-crowds.js` | R4 | done | `tests/test_life_city.gd`; capture `life_city_street`; townsfolk 17 / 52 / 80 / 104 + residents 7 / 8 / 10 / 10 |
| Market and trades (6 stalls), balcony life, chimney smoke | `world/builders/city-trades.js`, `city-dressing.js` | R4 | wip | `tests/test_life_city.gd`, `tests/test_life_ambient.gd`; captures `life_city_market`, `life_ambient_roofs`; smoke 147 / 584 / 876; gap: stall keepers (web vendors) not in `data/life_city.json` |
| City ambient lights and mist | `world/life/city-ambient.js`, `world/city-mist.js` | R4 | done | `tests/test_life_ambient.gd`; captures `life_ambient_dusk`, `life_ambient_mist`; lanterns 0 / 72 / 72, windows 0 / 5982 / 5982, mist 35 / 53 / 70, 34 book carts |
| Wildlife (fox, deer, stag, chicken, cow, dog, sheep, koi, frog, raccoon, cat, hedgehog) | `src/combat/wildlife.js`, `camps.js` WILDLIFE | R4 | wip | `tests/test_combat_wildlife.gd`: 12 kinds, 13 spots, flee; gap: koi, foxes, stags unspotted |
| Herds, tree birds, starlings | `world/life/herds.js`, `life.md` "Map round" | R4 | done | `tests/test_life_herds.gd` (sites, bolt, tiers), `tests/test_life_small.gd` (treebirds, starlings); captures `life_herds_meadow`, `life_herds_bolt`, `life_small_flock` |
| Small life: sparrow, swallow, crow, goose, gull, eagle, crane, bat, butterfly, bee, dragonfly, moth, glowmoth, frog, sparrowH, crowH, heron, mothH, finch, starling | `world/life/kinds.js` | R4 | done | `tests/test_life_small.gd` (spawns, caps, reactions, recycling, draws); captures `life_small_meadow`, `life_small_coast`, `life_small_flock`; caps bird / insect 75·55 / 98·72 / 150·110 / 195·143; hero groups and moths absent from 2.1.0 data |
| Hometown folk | `life.md` | R4 | done | `tests/test_life_city.gd` (folk); capture `life_folk_hometown`; 5 / 8 / 12 / 12 (client-only: the web has none) |

## Weather and time

R4 weather (sky, sun and clouds themselves are R1 look).

| feature | web source | round | status | how verified |
|---|---|---|---|---|
| Weather by place and story (light, home, testing, arrival, farewell): 30 % clear / 40 % cumulus / 20 % cloudy / 10 % showers | `src/world/journey-weather.js` | R4 | done | `tests/test_weather.gd`: shares 29.5 / 38.5 / 24 / 7.6 %, story cues by step and place, clear vs thick > .22 |
| Showers: rain, wet status, slick rock, puddles | `src/elements/weather.js` | R4 | done | `tests/test_weather.gd`: rain at a point, none under a roof, elements wet via weather, slick rock via `player.rain_at`, sheltered, travelling rain, soak; capture `life_rain` |
| The eclipse over Starscar Lake (mages.lake), reflections on the water | `journey-weather.js` beginEclipse | R4 | done | `tests/test_weather.gd` (begin, peak 14 s, end 36 s, sun offset), `tests/test_story.gd`; capture `life_eclipse` (golden ring and lunar disc mirrored on the lake) |
| City walls hidden by cloud and reappearing; cloud-gap light | `journey-city-clouds.mjs` | R4 | done | captures `life_city_clouds` / `life_city_clouds_b` (same view 2 min apart: open pocket, then the bank over the walls), `life_beams`; city dry pocket in `mv_cloud_macro`; beams use two broad mips instead of the web's fine sun-column map |
| Weather reproduced from the saved time | `journey-cloud-weather.mjs` | R4 | done | `tests/test_weather.gd`: sky clock = playTime + journey_sun_offset, replay of the same time gives the same weather |

## Audio

R2 audio. Music is the original score (rendered files); data/gen `audio.names`.

| feature | web source | round | status | how verified |
|---|---|---|---|---|
| Music title: bgm_title, loop from 22.325583 s | `src/audio/names.js` MUSIC, `director.js` | R2 | done | `tests/test_audio.gd`: loop point, title picked at boot |
| Music home: bgm_home, loop from 4 s | `src/audio/names.js` MUSIC, `director.js` | R2 | wip | `tests/test_audio.gd`: loop seam; gap: director pick untested |
| Music sun: bgm_sun, loop from 4.137937 s | `src/audio/names.js` MUSIC, `director.js` | R2 | wip | `tests/test_audio.gd`: loop seam; gap: director pick untested |
| Music dusk: bgm_dusk, loop from 5.869562 s | `src/audio/names.js` MUSIC, `director.js` | R2 | wip | `tests/test_audio.gd`: loop seam; gap: director pick untested |
| Music night: bgm_night, loop from 10.909083 s | `src/audio/names.js` MUSIC, `director.js` | R2 | wip | `tests/test_audio.gd`: loop seam; gap: director pick untested |
| Music town: bgm_town, loop from 4.090917 s | `src/audio/names.js` MUSIC, `director.js` | R2 | wip | `tests/test_audio.gd`: loop seam; gap: director pick untested |
| Music pages: bgm_pages, loop from 10.909083 s | `src/audio/names.js` MUSIC, `director.js` | R2 | wip | `tests/test_audio.gd`: loop seam; gap: director pick untested |
| Music flight: bgm_flight, loop from 3.478271 s | `src/audio/names.js` MUSIC, `director.js` | R2 | wip | `tests/test_audio.gd`: loop seam; gap: director pick untested |
| Music battle: bgm_battle + intensity layer bgm_battle_hot, loop from 3.24325 s | `src/audio/names.js` MUSIC, `director.js` | R2 | done | `tests/test_audio.gd`: battle plays with hot layer swell and ebb, loop seam |
| Music duel: bgm_duel + intensity layer bgm_duel_hot, loop from 3.157896 s | `src/audio/names.js` MUSIC, `director.js` | R2 | wip | `tests/test_audio.gd`: loop seam; gap: director pick untested |
| Music boss: bgm_boss + intensity layer bgm_boss_hot, loop from 4.285708 s | `src/audio/names.js` MUSIC, `director.js` | R2 | wip | `tests/test_audio.gd`: loop seam; gap: director pick untested |
| Music final: bgm_final + intensity layer bgm_final_hot, loop from 3 s | `src/audio/names.js` MUSIC, `director.js` | R2 | wip | `tests/test_audio.gd`: loop seam; gap: director pick untested |
| Music ending: bgm_ending, loop from 18.260875 s | `src/audio/names.js` MUSIC, `director.js` | R2 | wip | `tests/test_audio.gd`: loop seam; gap: director pick untested |
| Ambience meadow: amb_meadow | `names.js` AMB | R2 | done | `tests/test_audio.gd`: bed by title, night sky, broom speed |
| Ambience dusk: amb_forest_dusk | `names.js` AMB | R2 | wip | gap: bed by area untested |
| Ambience night: amb_night | `names.js` AMB | R2 | done | `tests/test_audio.gd`: bed by title, night sky, broom speed |
| Ambience mountain: amb_mountain | `names.js` AMB | R2 | wip | gap: bed by area untested |
| Ambience town: amb_town | `names.js` AMB | R2 | wip | gap: bed by area untested |
| Ambience river: amb_river | `names.js` AMB | R2 | wip | gap: bed by area untested |
| Ambience lake: amb_lake | `names.js` AMB | R2 | wip | gap: bed by area untested |
| Ambience rain: amb_rain | `names.js` AMB | R2 | wip | gap: bed by area untested |
| Ambience fire: amb_fire | `names.js` AMB | R2 | wip | gap: bed by area untested |
| Ambience wind: amb_wind_high (synth) | `names.js` AMB | R2 | done | `tests/test_audio.gd`: wind rises with broom speed |
| Ambience broom: sfx_broom_whoosh_loop | `names.js` AMB | R2 | done | `tests/test_audio.gd`: bed by title, night sky, broom speed |
| SFX: 217 ids with volume, pitch, polyphony, cooldown, range | `names.js` SFX | R2 | done | `tests/test_audio.gd`: ~217 names resolve, every file present |
| Footsteps by surface | `names.js` STEP | R2 | done | `tests/test_audio.gd`: player:step plays the surface step |
| Music director: moods by place, time and fights; crossfades; hot layer in fights | `src/audio/director.js` | R2 | wip | `tests/test_audio.gd`: crossfades, hot layer; gap: mood by place, time untested |
| 3D positional audio, voice caps, dedupe | `src/audio/audio.js` | R2 | done | `tests/test_audio.gd`: falloff, culling, voice caps, stealing, dedupe |

## Release

R4 release.

| feature | web source | round | status | how verified |
|---|---|---|---|---|
| Quality tiers (low, med, high, highfast) with counts scaled per tier | `src/core/boot.js` QUALITY, `data/quality.json` | R4 | wip | `data/quality.json` tiers; gap: counts per tier mostly unscaled |
| Dynamic resolution / perf budget per tier | `src/render/dynres.js`, `perf.md` | R4 | wip | render scale per tier; desktop: `systems/sky/frame_governor.gd` |
| Export presets: Windows x86_64, macOS universal; icon | client only | R4 | todo | release checklist |
| README (zh default, en link), credits, licences of third-party assets | `CREDITS.md`, `assets/licenses` | R4 | todo | release checklist |
| Parity pass: every row of this file checked by a test or a capture | this file | R4 | todo | release checklist |
| Local mod hook (empty list of trusted local systems; the official build ships no mods) | `src/mods/local.js`, `docs/MODS.md` | R4 | todo | PLAN round 5 "mods as PCK packs" |

