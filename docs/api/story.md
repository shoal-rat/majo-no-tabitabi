# story — as built

## Summary
The story system is finished: the stub is replaced with the NPCs, the companion 团子 (Dango), the dialogue runtime, the quest engine, main quests m0–m6 with the ending and free roam after it, eleven side quests, skippable cutscenes and the test hooks. The acceptance test (tools/devkit/story/playthrough.js) passed twice in a row. Each run starts from a new game, reaches the ending and continues into free roam, with ALL PASSED and T.errors() empty both times. The full build and node tools/check-i18n.mjs are both green.

What exists:
- **NPCs**: all 11 named characters from §1.3 stand at their anchors. 磐翁 (Banou) has no model in the catalogue, so he uses char_villager_c. 胧夜 (Oboroyo) only appears after the ending. There are 14 unnamed folk: villagers, fox folk and town folk. Every NPC is built with createActor and has idle behaviours, turns to face the heroine, has a talk prompt from the locale, changes expression while speaking, and has barks that change with story stage. NPCs stream in and out by distance, at most about 10 alive. 阿汐 (Ushio) stands at the village well. The 团子屋 (dango shop) keeper and the town shopkeeper open G.gameplay.openShop. The four rivals can be challenged to a spar after their story duel.
- **团子**: an ani_fox creature with a soft glow sprite. It floats at the heroine's shoulder and sits on the broom tail in flight. It shows first-time key hints, and after idle time it gives direction or spell hints through its own speech bubbles (src/story/bubbles.js). Hints respect G.settings.hints.
- **Dialogue** (src/story/dialogue.js): scripts are data in the locale files. Each one runs through G.ui.say with a two-shot G.cam.cinematic camera and speaker expressions. Hooks are called by id: learn, big, give, flag, start, result and others.
- **Quests** (src/story/quests.js + questdefs.js): steps have on/check/talk conditions, objective text and marker targets. State lives in G.state.quests. The quest events are emitted, the tracker and markers stay in sync (re-pushed after race:finish), the journal provider is fed, and the game autosaves on progress.
- **Big (charged) forms**: each element's big form comes from its teacher after a side favour, or from a spar win against the rival who taught it.
  - 日辉 (Sun Gleam) from 婆婆 (Granny) after 10 ema.
  - Fire, wind, ice and thunder after beating the rival who taught it in a spar.
  - Water from the kite quest (阿汐).
  - Earth after the twelve stone lanterns (磐翁).
  - 月引 (Moon Pull) after 8 moon tears (镜姬, Kagami).
  - 金环 (Golden Ring) is granted before the final battle.

Fixes made this session:
- **Broom chest**: the interaction radius was 2.4 m, but the heroine stops 2.5 m from the chest, so the open prompt never appeared. It is now 3.2 m.
- **Learning 唤帚 (Broom Call) / 光翼 (Light Wings)**: the 'learn' hook did nothing for 唤帚 and 光翼, because G.spells.learn returns false for ids missing from the spell book. The hook now stores the ability itself, emits 'spell:learned' and shows the learning ceremony with the ui.spells.art names.
- **Tracker**: side quests that open on their own (葛叶的谢礼 "Kuzunoha's Thanks", 六花 "Rikka") took over the HUD tracker from the main quest. Now only side quests accepted from an offer are tracked automatically; the others go to the journal.
- **Busy flag**: the cutscene runner now restores the previous S.busy instead of clearing it. runEnding stays busy until the epilogue ends, so nothing can slip in between the ending and the epilogue.
- **Debug**: S.lastDuel is now recorded and shown in G.story.debug().

What the test drives and asserts: the opening plays and is skipped with Esc; dialogues advance with real E presses. It then goes through every story event from 婆婆's lessons to the 月灯 (Moon Lamp), each against the real system:
- The training wave, the duels (with { testWin }), the real broom chest, the six-ring race flown ring by ring, and the village fire put out with water.
- The glide lesson, the three 影巢 (shade nests) burned, and every boss (胧牙 Oboroga, 灯喰蛾 Tomoshigui, 胧夜, 无明 Mumyo).
- Great lanterns lit through E at each lantern, fireflies and lotus lamps through gameplay debug helpers, and the crystal puzzle solved with rotatePedestal.
- The barrier falling, 金环 granted, then the ending wave, showEnding and free roam with the postgame flag.

Quest state is checked after every step, and all spells and abilities are checked at the end. The save / reload is done twice (after m1 and after m4): G.save.write, then the live state is wiped and G.story.debugReload(json) re-runs every system's start(). Quests, spells, abilities and lanterns came back identical both times. A second play.mjs run with continue=1 was not tried, because play.mjs always starts with saving disabled.

In one run the 鸣 (Naru) duel was lost even with testWin. The in-game retry path (talk to her again → 'retry' dialogue → new duel) recovered it, and the test now allows up to 3 tries per duel.

Screenshots I looked at: the opening (婆婆 telling the legend over the shrine), the day two-shot with 婆婆, the night two-shot with 鸣 in the town, the tracker plus compass marker, the 暮灯 (Dusk Lamp) lighting, the first sight of the ring, the ending wave and the ending card. They look right. Run with --params "story=1&from=N" the test starts at chapter N through debugSkipTo, for faster iteration.

## Public API
**G.dialogue**
- ★ play(id | lines, { vars, skippable }) -> Promise<{ result, skipped }>
- hook(name, fn(arg, ctx)) registers a hook; lines call it as 'name:arg'.
- Current hooks: learn, big, give, flag, start (starts and tracks a side quest), result (sets the result field returned by play, e.g. 'duel'), and others.
- cond, skip(), facePartner, current, active.
- Line format: { who, text, expr?, choices?: [{ text, do?, goto? }], do?, if?, goto? }, plus labels.
- Runs through G.ui.say in mode 'talk' with a G.cam.cinematic two-shot.

**G.quests**
- ★ start(id, { silent, track }), advance(id), isDone(id), isActive(id), active(), tracker() -> { title, objective, progress } | null.
- at(id, stepId), stepId(id), stepIndex(id), targets(id), trackedId(), journal() (feeds G.ui.providers.journal), refresh(), restoreAll(), complete(id), defs.
- ★ debugSkipTo(questId[, step index | step id]) grants everything earlier quests would have given.
- Events: 'quest:started' / 'quest:updated' / 'quest:completed' { id }.
- State: G.state.quests[id] = { state, step, vars }.

**G.npcs**
- get(id), actor(id), posOf(id), list(), roster, alive(), isPresent(id), bark(id, text, dur), gesture(id, name), speaking(id, on), beginTalk / endTalk, place, rehome().

**G.story**
- talk(id), dlg(id | lines, opts), duel(rivalId) -> Promise<won>, boss(id, introDlg), grant({ spells, abilities, flags, items, lit, collected }).
- flag(k), setFlag(k), track(questId), chapter(), stage(), hint(id, opts), runEnding().
- busy, fights, lastDuel, testWin (test-only: runs story duels and bosses with { testWin: true }).
- cut: opening, lantern(id), bossIntro, ring, townLit, barrier, ending, skip(); all skippable with the cancel action.
- companion: say(text), hint(id, { repeat, delay, force }), emote(kind), pos.
- fire: the m1 hay-stack fire (slots(), onWater).
- debug() -> a state snapshot; debugReload(json) re-runs every system's start() from a saved state.

**Persistent state**: G.state.story = { hints, spars, fireDoused, tracked }. The rest uses G.state.flags, spells, abilities, defeated, greatLanterns and collected. Flags include opening_seen, duel_<rival>, town_lit, town_shop_open, ring_seen, ending_done and postgame.

**Quest ids**: main m0_shrine, m1_village, m2_dusk, m3_town, m4_mirror, m5_crystal, m6_moon. Side quests s_kits, s_races, s_lanterns, s_kite, s_cook, s_painter, s_ema, s_tears, s_rikka, s_kuzunoha (式神, shikigami), plus a lamp quest.

## Tests
node build.mjs --check src/story/*.js src/locales/zh-CN/story*.js: OK. node build.mjs: green. node tools/check-i18n.mjs: i18n OK.

play.mjs story-smoke: opening plays and is skipped, 婆婆 talk two-shot, 日辉 learned, errors [].

play.mjs story-pt with --params story=1 --timeout 1500, script tools/devkit/story/playthrough.js: the full new game → m0…m6 → ending → free roam passed twice in a row with ALL PASSED and errors []. Both save/reload checks (after m1 and after m4) restored quests, spells, abilities and lit lanterns identically.

The test asserts:
- every main-quest step,
- spells sun, fire, water, wind, thunder, moon and earth, and abilities guard, broom, wings and kinkan,
- the barrier is down after the three lanterns,
- 金环 is held before 胧夜,
- G.mode is 'play' after showEnding with the postgame flag set.

Running with from=N starts at chapter N (one run from=3 passed through m3–m6). The test stops after 3 failures and prints G.story.debug() with each failure.

## Known issues
- Story duels with { testWin: true } can still lose. The 鸣 duel lost once in testing. The in-game retry dialogue recovers it, but combat should check why testWin can fail.
- Reload was only tested in the same run through G.story.debugReload(json), which wipes G.state and re-runs every system's start(). A second play.mjs run with continue=1 was not tried, because play.mjs always starts with saving disabled.
- Every boss and great-lantern fight was finished through testWin or by applying damage directly; none was won with real player input.
- 磐翁 has no character model in the catalogue, so he uses char_villager_c.
- The HUD tracker stays visible during letterboxed cutscenes (seen in the ending). This is UI-side: should it hide while the letterbox is up?
- The test burns the brambles with very large fire hits, which leaves big grass fires in the 暮灯 screenshot. Normal play does not do this.
- The opening only plays on its own in autostart runs when ?story=1 is set, so other engineers' tests are not interrupted. A real new game from the title screen does play it.
- After the ending, the tracker falls back to the first active side quest. The UI has no way to choose which quest is tracked; G.story.track(id) exists for that.

## Play-test, final round (first half: title → m0 … m3)
**How.** One new game from the real title screen in a persistent profile (`.tmp/profiles/fp1`), driven only by keys, mouse look and mouse buttons through tools/play.mjs scripts (helpers in `tools/devkit/final-play1/lib.js`: walk / fly the broom by steering the camera, talk with E, fight with talismans + spells, guard on a rival's release, dodge big forms, eat 团子 (dango, the food) when low). Eighteen short runs, each one "继续" (Continue) from the title, so every run was also a save / load check. No debug kills, no teleports in the real save. Two recoveries were needed because the bot walks in straight lines: it wedged against a house in the town and flew over it (a player walks round). The menus were opened on the way: map, journal, spell wheel, spell book, the town shop, pause → 「记下并回到标题」 (Save and Return to Title) → 「继续」.

**What happened, in order.** The opening plays and skips with Esc. 婆婆 teaches 日辉, the training wave is easy (no damage taken), and 阳葵 (Himawari) was lost 5 of 5 times (see below). After the fix she was won on the second try with 45 hp left. Then the broom chest and the six-ring flight (17 s). In m1 the bot flew to the village, beat the paper sprites, met 阿汐 and doused 2 of the 3 stacks; the third was a soft block (below), and after the fix it was doused. In m2 the bot flew over the 暮桥 (Dusk Bridge) to 葛叶 (Kuzunoha), beat 九重 (Kokonoe) on the first try (32 hp left), glided by stepping off the broom high up, and burned the three 影巢 with 狐火, Foxfire (about 17 s each, hp 100 → 43). 胧牙 killed her once: she walked in at 43 hp while a screenshot froze the bot. On the second go she won in 43 s with two 团子. 暮灯 lit with E. In m3 the 轮 (ring) scene played in flight, then 烛 (Shoku), three 萤火 (firefly lights), the tower lit, and 鸣 lost twice: unwinnable, then no way to retry (below). After the fixes 鸣 was won on the second try with 14 hp left, and m4 was tracked. Save to title → continue restored the place, the quests and the spells exactly.

**Fixed (my files).**
- *Duel beam trap* (story.js `duel()`). At 55 % hp every rival casts the beam set piece, and its toast says to answer with 天照 (Heaven's Light). 天照 is the big 日辉 form, which comes only from the 绘马 (ema) side quest, so on the main path the beam was an unanswerable 60-hp hit, and 阳葵 (the first duel) could not be won. Story duels now pass `beamAt: -1` while `spells.sun < 2`. Once she holds 天照, the set piece comes back.
- *Spar starts hurt* (story.js). A duel now refills hp and mana; she had walked into a duel at 75 hp after a load.
- *鸣 deals ~10× the others* (story.js `SPAR_HURT = { naru: 0.35 }`, which scales the damage that reaches her during that spar only). Measured: 8 thunder strikes = 99 hp in 6 s while guarding, against ~2 hp/s from 阳葵 / 九重. A combat-side retune is requested; the wrapper should go once it lands.
- *No talk prompt at 鸣* (npcs.js). Her taiko set stopped the heroine about 3 m out, past the 2.9 m talk radius, so after a loss she could not re-challenge from the ring side (a soft-lock). NPCs with a work set now take 3.8 m.
- *m1 fire under the eaves* (story.js `computeSlots`). Village hay stands 2–3 m from the house walls. One stack burned under a thatched roof on the far side of a house: the flame was hidden, the marker sat on the roof, and her water broke on the wall. Each slot now steps out until it is 4.4 m clear of the nearest wall collider, and the burning hay is matched within 1.6 m.
- *Opening* (cutscenes.js). The first line typed under the fade-in; it now waits 1.4 s.
- *HUD* (hud.js). Quest pins hide during a duel, since the rival is the goal. A pin that would sit on the tracker text drops just below it with its label tucked (the race ring pin printed over the race tracker). "G 金环已满" (G: Golden Ring full) no longer shows before she owns 金环 (it showed in m2).
- *Spell book* (menu.js). The 日 (sun) cell was labelled 「灵符」 (Charm), because the lookup matched 灵符 (element 'sun') before 日辉. The exact id now wins.
- *Map* (map.js). Names around the shrine and the village were printed on top of each other. Overlapping text is now hidden in priority order: quest labels, then place names, then the rest.
- *Lantern hint mid-fight* (lanterns.js). 「镇灯沉睡着」 (The warding lantern sleeps) toasted during the 胧牙 fight when spells hit the lantern; it is now silent while a boss or duel runs.
- *Dialogue framing* (dialogue.js, companion.js). In over-the-shoulder shots the heroine's head hid a shorter speaker (烛), so the shoulder offset went from 0.75 to 1.1 m. 团子 floated on the camera's side and filled a third of the frame; in talks it now floats on her far side.

**Checked and left alone.** Both characters' yaws are correct during dialogue (probe). Shots where they seemed to face away were taken mid camera blend. The pause confirm defaults to 「再走走」 (Walk on a while), the safe choice, and "leave" reloads to the title.

**Reported to others** (see the round report): the duel retune for 鸣 (duel.js); oversized star / flame effects in front of the camera at the race finish and around the nests (fx / elements); a transient shader compile error in src/fx/bolts.js (`'add' : redefinition`) seen once while that file was being edited.

**Tests.** `node build.mjs --check` on every changed file: OK. `node tools/check-i18n.mjs`: OK. Story acceptance (`accept1`): ALL PASSED, errors []. Screenshots: `.tmp/play/fp1_r1` … `fp1_r18`, notes in `.tmp/final-play1/PROGRESS.md`.

**Known gaps.** The bot cannot path round buildings; a human may still find the town alleys awkward. The 胧牙 arena can be entered at low hp straight from the nests, but death respawns her at full hp nearby. Several fights were lost while screenshots froze the bot, so the win rates above are pessimistic.

## Play-test, final round (second half: m4 … m6, ending, side content, settings)
Played from a mid-game state (`debugSkipTo` m4 / m5 / m6 steps) with real input through tools/play.mjs: walking, the broom, E at every prompt, charms with lock-on, 天照 against beams, Q dodges, 团子 with X, 金环 with G. Teleports were used only as a stand-in for flying between regions and to step round a megalith the bot cannot path round. Scripts and notes: `.tmp/final-play2/` (bot.js + s1…s6, PROGRESS.md). Screenshots: `.tmp/play/fp2_*`.

**What a player meets, and what changed**
- **m4 lotus lamps could not be lit.** The broom cruises about 4 m above the lake, and the prompt needs |dy| ≤ 3.2. It also glides on after W is let go, past the 2.8 m radius. The bot got 0/3 lamps while hovering right over them. Fix (collect.js): the lamp prompt follows her height, up to 6 m above the lamp, and the radius is 3.6 m. A fly-over at cruise height now works: 3/3 lamps in about 5 s.
- **灯喰蛾 fell in 16 s** (1200 hp) to held charms, before it ever tried to eat a lamp, so neither the eating nor the grounding showed. Fix (bosses.js): 2200 hp, and the first eating at 8 s instead of 14.
- **Great-lantern prompt out of reach.** At 晶灯 (Crystal Lamp) and 月灯 the stepped plinth stops her about 4.6 m out, but the prompt radius was 3.2. Fix (lanterns.js): 4.8.
- **m5** plays cleanly. The crystal wave takes 30–40 s. The puzzle reads well, because each correct pedestal lights the next beam (16 presses with E). The barrier scene and the two learning ceremonies take about 12 s.
- **胧夜 one-shot.** Her earth big form hit for 99 at full hp, and small casts hit for 31. Spell entities take damage from the spell book and ignore the caster's `power`, so her `power 0.65` / big-form 0.45 never applied. Fix (duel.js): while the boss duel runs, her hits on the heroine are scaled by `cfg.power`, and anything above 35 is softened further (meteor 99 → ~44, lost struggle 60 → ~36). This uses the same `d.restore.orig` hook that cleanup() already restores. After the fix the bot won on its 2nd try, about 60 s for the fight itself.
- **Beam struggle.** It reads well: the 对波 (beam clash) bar shows "连点 左键" (Mash Left Click), and the beamTell toast names the key. The win needs about 3.5 presses a second. The bot, mashing at about 3 a second at 20 fps, won about half of its struggles. A person at 6–8 a second wins easily. A lost struggle costs about 36 hp, after which she can retry when the next beam comes.
- **无明 knocked her off the palace.** The hand slam (knock 12, impulse 16) threw her over the edge. She landed 200 m below, alive, with the boss bar still up and no way for the fight to end. Fixes (bosses.js): the knock is now 7 and the impulse 9. Being more than r+45 m from the arena (or 25 m below 无明's floor) for 4 s calls the fight off, with the toast combat.boss.left, and the normal retry follows.
- **无明 began as she landed.** The fight started with the great ring gate between her and the hearts, about 78 m away, so every charm hit the gate. Fix (questdefs.js): the trigger pad is now 2 instead of 40, so the fight starts once she is through the gate. Its shade bonus in the dark made the hand hit for 39–54, two hits from full hp. Fix: dmgMul 0.7. After these fixes the bot won on its first try in 64 s, with 金环 three times and the breath struggle won. Every phase showed.
- **The ending lands.** Each line stays on screen 4.8–5.9 s, which is readable. After that come the 终 seal and the roll, then the epilogue, and free roam with `postgame`. **The credits printed raw manifest provenance**, including build paths (`.tmp/costume generator`, `tools/devkit/protagonist/props.mjs`), long processing notes, and the game's own generated work listed as "borrowed". Fix (ceremony.js `creditName`): the roll shows only the maker. Notes after `;` or ` — ` are cut, and processing parentheses are dropped (the font names in brackets are kept). Own work is left out, and duplicate sources are merged. Fonts now have their own group, 「字迹」 (Lettering; the three OFL faces), instead of 「其他」 (Other). CREDITS.md already lists the fonts.
- **Settings: key rebinding did not exist** (the controls page only showed the keys). Added: a 「按键」 (Keys) section in the settings form, used on both the title sheet and the pause scroll. It covers 21 actions and 「按键还原如初」 (Restore Default Keys). Choose a row and press Enter or click it, then press the new key or mouse button; Esc cancels and does not close the menu. A key that already belongs to another action is swapped over to it. The default alternates (the arrow keys, middle mouse) stay bound unless they are taken. Changes are saved as `G.settings.keys` and applied at UI start (ui.js). Every hint updates through 'input:rebound'. Tested: jump → V jumps with V, interact → F swaps 唤帚 to E, the HUD hint shows the new key, Esc cancels, keyboard-only rebinding works, and reset restores the defaults. The quality tiers switch and show the "next time" note. The other rows work.
- **Side content** checked with real input: the town shop (buy with Enter: 团子 +1, stardust −12, Esc leaves), a spar with 鸣 (won in 14 s; the thunder big form was granted afterwards), and reading an ema by E. Not checked this round: the broom races beyond ring 1 (the first play-tester covered starting a race), the ten side quests end to end, and collecting moon tears by walking.

**Requests to other owners**
- **camera / fx:** during the 胧夜 struggle, the clash ball hides the heroine completely in the side-on framing (`.tmp/play/fp2_m6/oboroyo_struggle_1.png`).
- **spells:** spell entities (meteor, small earth, and others) take `damageOf()` and ignore the caster's `power`. Enemy casters using the player's book therefore always hit at full player strength. If this is fixed in spells, remove the boss-duel wrap in duel.js (search "final-play2"), or the scaling applies twice.
- **ceremony / UI style:** the roll's "按住 空格 快些" (Hold Space to hurry) hint sits over the scrolling credits at the bottom centre.

**Tests.** `node build.mjs --check` on every changed file: OK. `node tools/check-i18n.mjs`: OK. Real-input runs: fp2_m4, fp2_m5, fp2_m6 / fp2_ob, fp2_mu, fp2_end, fp2_side, fp2_set. T.errors() was [] in all of them. Story acceptance `accept2` (after all changes): ALL PASSED, errors [].

## Draw-call pass (2026-11-14, see docs/api/actors-look.md "Draw-call pass")
- npcs.js creates cast / folk actors with `animLod: true` (pose every 2nd frame beyond 60 m, every 4th beyond 100 m).
- The folk tone edits (`toneOf`: Onepice / Shoes / Hair / Body / Face) and the hidden Kanzashi work on the slots of the
  merged character parts (`celSlotsOf`, `hideCelParts`); separate materials (`?castmerge=0`) keep the old path.

## Episode two at the light novel's depth (2026-12, as built)
The director asked for episode two (`mages`, 「第二话 魔法使之国」) to carry the plot, places, dialogue and staging of the
light novel's first chapter instead of the short version. Every line is written fresh for the game (names and terms
only are shared); `tools/acceptance` and a phrase-overlap check guard that.
- **Steps** (`src/story/questdefs.js`, 30 now, ids of the old 14 kept): lake · wilds · gate · guard (the gate guard and
  his welcome) · signs (two signs inside the gate: fly freely / mind the roofs) · roofs (four shop plaques on the roofs,
  counted) · collision · repair · heal (time turned back on Saya's scrapes) · inquire (the diner) · jeweller · grandInn
  (dusk, turned away) · roofWindow (the cheap inn is entered through its roof hatch: ladder slip cutscene) · lodge (the
  registration form, a choice of nights and the witch half-price box; the brooch is found missing) · search (night: four
  glints over the roofs, Saya's lantern) · searchEnd · room (keys, cheeks, the kneeling plea, the sister from 东国) ·
  teach · course (five-ring arc) · stopStart (stop dead inside the coral ring, kick off again, twice) · letGo (let go of
  the broom high up and call it back before the ground, twice) · praise · bottle (wind at a bottle on the shed ridge) ·
  wrists · residents (three people at the market, afternoon) · clue (the old witch wants a gold coin) · return · hat
  (the matching spare hat; the brooch comes back) · lastNight (to dawn) · depart. Nothing was taken out: the crash, the
  tile repair and the ring course stay.
- **Saves**: `G.state.quests[id]` gains `sid` (the step id). `quests.restoreAll` remaps a stored index by `sid` when the
  list changes; `story.migrateSteps` moves a pre-2026-12 `mages` index through the frozen old id list once
  (`G.state.story.novelEdition`). Old saves resume at the same step id; no new save keys.
- **Beats** (`src/story/mages-beats.js`, `S.beats`): the props built once near the city (signs, roof plaques with
  pictograms, roof hatches, the inn ladder, the field shed and bottle, the stop ring, glints, a lantern, the moon, a coin),
  multi-target markers (`targets(c)`), the playable lessons (stop ring, let-go, wind at the bottle), the market questions,
  the ladder and heal scenes, and the story clock: steps with `hour` (dusk, night, morning, afternoon, dawn) move
  `flags.journey_sun_offset` under a short fade and snap the sky (`G.journeyWeather.snapSky()`); night steps use the
  `moonlit` weather cue.
- **Cast** (`src/data/journey-cast.js`): gate guard, jeweller, grand-inn clerk, old witch, three residents and a roof
  neighbour reuse journey bodies recoloured per cel slot (`CAST_TINT`, `paintActor`; `CAST_HAIR` sets a hair colour
  outright). `CAST_FLYERS` get a broom. Saya sits on the bed in the room scenes and gets down to the floor to kneel; the
  hat scene puts the spare hat on her mid-scene (`G.npcs.sayaHat()`).
- **Test**: `journey-story.mjs` walks every new step with real inputs (plaques by flight, the night search, the ring
  lesson by braking and kicking off, the let-go by dismounting mid-air, the bottle with a wind cast, the residents by
  talking) and checks the old-index migration for four legacy steps. About a minute.

## Episode three 「第三话　如花般的少女」 (2026-12, as built)
From the light novel's second chapter, written fresh for the game like episode two (names and terms only are shared;
the phrase-overlap check guards the locale). It starts the moment episode two ends and closes the web edition, which is
a trial of episodes one to three: the credits roll once, after it (see "Trial edition" below).
- **Steps** (`src/story/questdefs.js` `flowers`, 15): woods (fly to the deep wood's west edge; her thought, then she
  sinks under the canopy at the lane's mouth) · canopy (four light shafts along the lane, counted; a soft ceiling 11 m
  over the floor keeps her under the leaves) · snag (a low side branch hooks her hat: forward is held, she backs off with
  {back}) · meadow (out into the clearing: the camera swings out beside her over the wood's open edge and climbs, so the colour
  bands open out ahead of her; never behind her, where the crowns close in; petals stirred up behind the broom) · girl (talk; she picks the bouquet and wraps it in her shawl) · crown (fly to 塔冠之国's north gate, or over
  the wall) · stopped (the young guard snatches the bouquet, Elaina draws her wand, the senior guard steps in, the young
  one walks off through the gate) · contraband (the senior guard explains the flowers; a two-way lie; the bouquet is
  handed over) · tour (well on the plaza, beside the belfry, the south wall walk; each a staged shot) · inn (night: on the
  bed, looking at the ceiling boards, the Nicole book memory; to dawn) · dawnGate (the senior guard; she leaves north and
  turns back behind the first hill) · grey (lead sky; the field faded) · field (the girl as she now is, the young guard
  out of uniform beside her) · rain (a walker on the plain, carrying a bouquet) · paper (half a year on: a bookstall, the
  魔法统合协会 monthly paper for one copper coin, Saya's entry). Then the epilogue, the credits, free travel.
- **Beats** (`src/story/flowers-beats.js`, `S.flowers`): props (the bouquet held against the chest of whoever has it,
  the branch, light shafts, a petal pool sized by quality tier, the bookstall), multi-target markers (`targets(c)`),
  the staged scenes (wood entry, snag, reveal, tour stops, inn POV, grey arrival, walker, the half-year cut with a
  teleport to the stall), `play(step)` for the talk / look steps (`story.js interact` hands them over), dialogue hooks
  `pick give snatch wand senior leave return handover paperCoin`, and `dress(n, recolor)` called by the cast on spawn:
  in the grey steps the girl gets pale green-grey skin (`Face`/`Body` slots), vines on chest, neck, arms and thighs,
  faint spots, a huge red bloom round her waist (on the hips bone), no blinking, no head turn, and her animation stops
  once the pose has settled; her brother's legs get vines. Nothing graphic: no wound, no blood. `fade` (0 / 1) drives
  `places.flowerSea.setFade`: bright on the first visit, faded and drooping from `grey` on and after the episode; only
  the bloom keeps its red. On the grey, field and rain steps a grade of its own (`storyGrey` through `G.post.setGrade`,
  `S.flowers.grey` 0..1) drains the colour from everything near the field, eased in over a few seconds and out with
  distance (full within ~150 m of the field's centre, gone past ~340 m), then handed back to the sky's grade.
- **Hours and weather** (`hour` on steps, `src/world/journey-weather.js` cues): a bright still day (`bloom`) for the wood,
  the sea and the town; `moonlit` at the inn; `heavy` cloud the morning she leaves; `lead` (cover .93) over the field on
  the return; `downpour` (rain .85) over the plain; clear at the bookstall.
- **Cast** (`src/data/journey-cast.js`): flowerGirl (Saya's body; `CAST_TINT` `'.'` gives her her own materials, then
  `CAST_SET` / `CAST_HAIR` set her pale dress and light-brown hair outright), youngGuard / seniorGuard (black uniforms),
  brother (the young guard out of uniform), walker (grey, `carry` walk), bookseller. The senior guard and the bookstall
  stay after the episode. Saya stays at her city's gate during episode three.
- **Places** (`src/world/flora/deepwood.js`, `src/world/builders/flower-lands.js`, anchors and `DEEPWOOD` / `FLOWER_SEA` /
  `CROWN` in `src/data/journey-map.js`; `FLATTEN` for the hilltop in `src/data/world.js`). What each borrows from a real
  place, and why:

| place in the game | real place | what is borrowed | why |
|---|---|---|---|
| the deep wood, west half | Hallerbos (Belgium) | one storey of evenly aged beech whose crowns meet over a shaded, nearly bare floor; bluebells only where light gets in | the novel's wood with no sky: flying under a closed roof of leaves |
| the deep wood, east half | Białowieża (Poland) | big oaks over a shade-tolerant middle storey (hornbeam, lime), mossy fallen trunks, low side branches | old, crowded growth with branches low enough to catch a hat |
| the wood's edge into the sea | Valley of Flowers (India) | forest opening straight onto a wild, self-sown meadow; grey mist and rain on the return | a meadow nobody planted, and the weather of the second visit |
| the sea seen from the broom | Castelluccio di Norcia (Italy) | ONLY the red / blue / yellow bands seen from above | the colour, read from the air |
| 塔冠之国 | Monteriggioni (Italy) | a round hilltop wall with square towers and two gates, north and south, a small town inside | the small country beside the flower sea, walked round in an afternoon |

  Sources (read = opened; summary = search result summary only, not opened):
  - Hallerbos: felled in the First World War and replanted 1930–1950, so the beech is close to one age class; the spring
    flowers come in sequence with bluebells peaking at the end of April (read: Agentschap Natuur en Bos folder,
    https://natuurenbos.be/sites/default/files/2023-07/Folder_Hallerbos.pdf). Little deadwood in the Hallerbos-Jansheide
    plot compared with the old Kersselaerspleyn reserve (read: Vandekerkhove et al. 2009, "When nature takes over from
    man", Forest Ecology and Management). In the game: tall, evenly sized beech, a bare floor, bluebells in gaps, few logs.
  - Białowieża: broadleaf stands of oak, lime, hornbeam and maple, with hornbeam and lime increasing (read: Miścicki 2012,
    Forestry 85:473, doi:10.1093/forestry/cps044); shade-tolerant hornbeam and lime dominate under the big oaks (summary:
    doi:10.1007/s13595-018-0767-x); virgin oak forests carry much deadwood (read, as cited in Vandekerkhove 2009). In the
    game: oaks over a lower middle storey kept off the lane, mossy logs where trees are missing.
  - Valley of Flowers: subalpine forest gives way to alpine meadow through a transition band; the bloom comes with the
    monsoon, when fog and rain are usual (summary: IUCN 2005 World Heritage evaluation; Uttarakhand tourism page).
  - Castelluccio: mustard yellow first, then poppy red and cornflower blue, the flowers growing in separately sown lentil
    fields (summary: Il Post 2023, Sky TG24). The bands from the air are our inference from the separate plots.
  - Monteriggioni: built by Siena 1213–1219; a round wall of about 570 m with 14 square towers and two gates, north and
    south (read: https://brunelleschi.imss.fi.it/itineraries/place/WallsOfMonteriggioni.html). In the game: 14 towers, two
    gates, a ring of radius 40 m (about 250 m round: scaled down).
  - Wood edges in general: a shrub mantle, then a fringe of tall herbs and grasses toward open land (summary: EUNIS
    habitat E5.2, https://eunis.eea.europa.eu/habitats/129; Swiss National Forest Inventory, "shrub belt",
    https://lfi.ch/api/data-catalog/var/1088). In the game: closed interior → shrub belt → herb fringe → meadow.
  - Not found: tree spacing, heights and layer densities for these forests. Spacing and sizes in `deepwood.js` are
    RELATIVE (denser, taller, sparser), set from photos and the terrain; no figure above sets a number in the game.
- **Saves**: no new keys. Episode three lives in `G.state.quests.flowers` (vars `glints`, `freed`, `seen`, `spots`,
  `arrived`, `passed`, `moved`) and flags `majo_bouquet`, `majo_crown`, `majo_paper` (journal notes). `majo_finished`
  stays at episode two's end (the wardrobe rule), but the story picks her clothes again while `flowers` is active
  (`storyOutfit`). A save that finished episode two before this round has no `flowers` state: on load the quest starts
  silently at `woods` and a toast says it is in the journal; nothing is replayed.
- **Trial edition**: `mages` no longer rolls the credits (a title card 「第二话　完」); `flowers.onComplete` shows the
  epilogue and the credits with `download: true`, which adds the trial message and the 「下载客户端」 button to the last
  card. The title screen's first two entries are 「浏览器试玩」 (start or continue) and 「客户端下载」. Both read
  `src/data/client-download.js` (`CLIENT_DOWNLOAD_URL`, https only): empty → not-yet state (the title row stays full
  size and legible at reduced emphasis with a 「制作中」 tag; the card's button reads 「客户端制作中」; disabled, no link).
  On phones settings and controls share the menu's last row so both entries (and a save's restart) fit above the
  footer. The title's subtitle names all three episodes. No text promises that saves carry over to a client.
- **Lesson toasts wait for the story**: the spell-kit toasts (`ui/reactions.js`: thunder learned, advanced forms, the
  first element note) and the craft art's description (`craft/lessons.js`) wait while a dialogue, a story beat or (for
  the kit toasts) a staged story step is on, like the onboarding coach. A test jump (`G.quests.debugSkipTo`, event
  `quest:skipped`) does not announce the lessons it grants (it used to: an episode-one thunder toast in an episode-three
  capture).
- **Test**: `journey-story.mjs` checks the title entries, then flies and talks through every step of episode three with
  real inputs (the soft ceiling by climbing, the snag by pushing forward and backing off, the tour by flight), checks the
  bouquet's hands, the faded field, the credits with the download button's not-yet state, and a save without
  `flowers` loading into the offer.
