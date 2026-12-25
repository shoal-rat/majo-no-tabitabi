# ui

The whole interface as Godot Controls: title, loading, HUD, dialogue, pause menu, settings, ceremonies, combat
overlays. It is drawn as her travel sketchbook (next section). It began as a port of `src/ui/*` of the web edition
(2.1.0): behaviour, numbers, layout and wording follow the web; the look does not, and the code does not follow its DOM.

`systems/ui/ui.gd` builds the layers, owns the modal stack, menu mode, hotkeys and key input, and forwards the API.
Every screen is a script in `ui/screens/`. Widgets live in `ui/widgets/`, the theme (tokens, fonts, skins, icons,
shaders) in `ui/theme/`, and the capture gallery in `ui/gallery/`.

## Sketchbook: the look

Everything on the screen is something she could have in her satchel: paper, watercolour, ink. Nothing is glass, metal,
a gradient bar or a glowing frame. The map is the measure (`## Field chart`); any other piece should look as if it had
been cut out of the same book.

- **Paper** carries text, always in ink (`T.INK`, `T.INK2`, quiet `T.INK3`, headings and marks in crimson `T.WINE`).
  Its edge is cut or torn by hand, its frame is ruled with a pen, small things are held by washi tape.
- **Wash**: indigo watercolour (`T.NIGHT0…3`) where the page needs depth: the cover, name plates, keys. On it, and on
  the open picture, text is pale (`T.STAR`), with the soft dark halo when it stands on the game (`halo = true`).
- **Ink**: every line is one stroke of the pen (it thins at its ends, wobbles a little). Crimson is for what matters
  now: the choice, the goal, the route, a seal. Never two crimson things of equal weight side by side.
- **Colour** comes in washes, not in rims: an element, a rank or a warning is a dab or a brush stroke in its colour
  (`T.EL_WASH` on paper, `T.EL` on the open picture).
- **Hand**: headings, names and buttons (`"display"`) are the kai face pressed harder, text (`"body"`) is the kai face.
  The serif (`"print"`) is only for what is printed in the story (newspaper, stamps).
- Small and few: one tape, one pressed flower or one picture a page. In play the pieces stay small and the picture
  free; they are paper slips, not panels.

What to use (all lengths in u):

| piece | where |
| --- | --- |
| `MvBox.new(skin, overrides)`, skins `paper` `paper_flat` `scrap` (torn all round) `strip` (torn at both ends) `slip` `tracker` `choice` `choice_sel` `tab` `parch_pill` `glass_chip` (small paper chip) `status` `coin` `medallion` (rounds of paper) `cover` `night` `plate` `keycap` `medal_key` `orb` (washes) `seal` `rod` `row_sel` `opt_on` | `ui/theme/mv_skin.gd` |
| shader parameters by hand: `edge` (how rough the cut is) `torn` (left, top, right, bottom) `wash` 0…1 + `wash_rim` (pigment pooled at the edge) `hand` (wobble of rings) `rule` + `rule_c` (pen frame) `pic` (a painting as the fill) | `ui/theme/mv_box.gdshader` |
| `D_.pen` line, `D_.stroke` line through points, `D_.arc`, `D_.hline` rule, `D_.pen_frame`, `D_.swash` flat brush stroke, `D_.dab` round dab, `D_.paint` a picture from `assets/ui/` | `ui/widgets/mv_draw.gd` |
| `K.scrap(parent, tape)` a taped slip that grows with its text | `ui/screens/menu/kit.gd` |
| pictures: `tape_red/green/ochre/blue`, `press_corn/lavender/fern/cosmos`, `postmark`, `quill`, `inkpot`, `clip`, `witch`, `compass`, `sea_*`, `mark_*`, `page_*`, `blot_<element>`; masks to tint: `stroke0…3`, `dry0…2`, `dab0…2` | `assets/ui/`, cut by `tools/ui/cut.py` |
| the tiles under all of it: `pigment.png`, `paper.png`, `ink.png` | `tools/ui/paint.py` |

## Units, scaling, fonts

- **Design units.** Every size is in web design units (u). The canvas stretches from a 1280×720 reference
  (`canvas_items`, aspect `expand`), so 1u is 1.5 px at 1080p, 2 px at 1440p and 3 px at 4K. Text is rasterised at
  the window's resolution, so it stays crisp. A wider window keeps the corners in the corners, because screens anchor
  to the edges the way the web CSS does.
- **Off-screen runs.** With `-- --offscreen --size=WxH`, core switches the root to `viewport` scaling at the capture
  size. In that mode ui leaves the root alone: it scales its own CanvasLayer by k = min(W/1280, H/720) and sizes the
  root to W/k × H/k (`_fit_offscreen`). Captures at 1920×1080 and 2560×1440 then lay out exactly like a window of
  that size.
- **Fonts.** Four zh-CN faces: WenKai (display and body), MV Serif (print), Brush and Running, all but the serif from
  `assets/web/fonts/zh-CN/`. The serif is the client's own cut, `assets/fonts/NotoSerifSC-Client.woff2`: the web's subset lacked 610
  characters of the client's text, and headings borrowed them from the kai face. The cut holds GB 2312 whole besides
  the text, so new text seldom needs another; `tests/test_ui.gd` fails when one does (`tools/fonts/serif.py`, whose
  source is not in the repository).
  `ui/theme/mv_fonts.gd` hands out FontVariations per role, weight, letter spacing and size. Labels use
  `U.label` / `U.tlabel` (`ui/widgets/mv_ui.gd`). Line height follows the web's `line-height` via `line_spacing`.
- **Look.** `mv_tok.gd` holds the colours. `mv_box.gdshader` and `mv_box.gd` draw a sheet: radius per corner, fills,
  rings, shadows, and what makes it paper or paint (cut and torn edges, washes, pen frames); each box is cut
  differently. The named skins are in `mv_skin.gd`. `mv_grad.gdshader` fills text
  with a gradient plus the 100deg sheen (title name, credits title). `mv_blur.gdshader` is the desktop
  `backdrop-filter: blur(3px)` under modals (`U.backdrop_blur`). Pictograms are the web SVG icons rasterised per
  size (`mv_art.gd`, `mv_icons.json`).
- **Text.** Every player-visible string comes from a locale key through `G.t` (web text converted, plus
  `data/locales_client.json` for client-only keys). Bound labels (`U.tlabel`) re-read their key on `ui.relabel()`,
  which runs after rebinding or a language change.

## Layers, modals, modes

`root` (full rect under `G.ui_root`) holds, bottom to top: `vig` (vignette, hurt), `hud` (HUD, foes, reactions,
coach, stamina), `stage` (toasts, place banner, foe banner, letterbox, fade), `dlg` (dialogue), `wheel`, `host`
(title, loading, menu, shop, ceremonies, sheets) and `fade`.

The modal stack takes the input: `push_modal({node, update, relabel})` / `pop_modal(m)`. While a modal is up only
its `update(rdt)` runs the keys, and the game hotkeys (map M, journal J, spellbook B, pause Esc/P, wheel Tab) are
off. `enter_menu_mode()` / `leave_menu_mode()` count nested menus. While any is open, `G.mode` is "menu" and the
tree pauses (`core/game.gd`); a hit-stop or slow beat it cuts into ends. The whole layer under `G.ui_root` runs on
(`PROCESS_MODE_ALWAYS`), except combat's floating words. The veil of a story cut waits with the world and does not
cover the page (`stage.fade`); a talk asked for under a page starts when the page is closed. `test_menu_pause` opens
the menu in the air, on the broom, in the water and in a fight, and every page over it.

ui runs on the real clock (`dt / Engine.time_scale`), so the wheel's .12 slow motion never slows menus or toasts.
It updates after the player and camera (`process_priority` 1000), so pins and lock-on project this frame's view, as
the web's `late()` does. While playing with no modal open, it gives the map painter 9 ms a frame
(`menu.idle_paint`), so the pause grimoire opens on a finished map.

## Input and settings

- **Bindings.** `systems/ui/mv_input.gd` keeps the web's key codes (`KeyW`, `Space`, `ShiftLeft`, `Mouse0` …) as
  the bindings. It mirrors them into the InputMap under the web action names (forward, back, left, right, jump,
  descend, sprint, dodge, broom, attack, guard, lock, heal, cast, wheel, summon, ultimate, interact, map, journal,
  spellbook, pause, el1–el8).
- **Rebinding.** `rebind(action, code)` gives the key to the action and swaps it with its previous owner. It returns
  that owner, or "same" when nothing changed. `reset_keys()` restores the web defaults. Key labels (`key_label`,
  `key_labels`, `code_label`) come from `core.key.*`.
- **Gamepad.** UI edges and held states live separately from keyboard capture. They share the keyboard repeat
  timer (360 ms delay, 85 ms repeat). The left stick crosses a .58 threshold to engage and .36 to release.
  Resolve its dominant axis once per frame to avoid changing a slider during diagonal navigation. Only the
  physical left D-pad button opens the spell wheel. Device changes refresh prompts without reconstructing the
  modal. On focus loss or pad disconnection, discard stale input and cancel an active wheel.
- **Trackpad.** A horizontal or vertical swipe on the tab strip advances one page. On the chart, pan moves
  both axes and pinch keeps the world position under the pointer. Both gestures cancel a pending click and any
  stamp animation. The nearest scrollable panel under the pointer owns list scrolling. See the input profile
  and checks in [Player](player.md#trackpad-on-macos).
- **Settings.** `mv_settings.gd` holds every web setting with its default: master / music / sfx, sens, invertY,
  quality, look, display, vsync, shake, cinematic, hints, sprintMode, keys. `set_value` applies window mode and vsync
  at once. Values live in memory until a save system stores them (`settings.data`).

## Dialogue (`ui/screens/dialogue.gd`)

Port of `src/ui/dialogue.js`. `say(who, text_key, opts)` and `line({name, text, choices, portrait, narration})` are
awaitable. They return the choice index, or -1 for a plain line.

- **Box.** 820u wide, 38u from the bottom. The cameo portrait is 122×148u in an arch-clipped frame
  (`ui_portrait_<who>.webp`, the web's painted portraits). The name plate carries `story.name.<who>`.
- **Typing.** 34 characters a second (`ui.layout.typeSpeed`), with a .13 s pause after 。！？，…
- **Narration.** No portrait, ruled lines and a flourish.
- **Keys.** The first confirm (Space / Enter / E / click) completes the line; the second one advances. A star bobs
  at the bottom right when the line is done. A click inside the text card consumes its confirm edge once.
  When choices are up, clicking outside the replies leaves the choice pending.
- **Choices.** Pills with the `choice` / `choice_sel` skins and a coin number. They are right-aligned at 50% + 410u,
  200u from the bottom, and come in staggered by .06 s. Pick with ↑ ↓ + confirm, digits 1–9 or the mouse.
- **Mode.** A conversation sets `G.mode` to "talk" and restores "play" when it ends.

## Panels: settings, controls, sheets, confirm (`ui/screens/panels.gd`, `panels/*.gd`)

Port of `src/ui/panels.js`.

- **Settings form.** A fixed section index beside a scrolling panel with 48u rows. Choose sound,
  view, picture (quality from `data/quality.json` with its note, look, display, vsync, shake, cinematic, hints),
  keys (every rebindable action plus reset), movement (sprint hold / toggle), camera casting on supported
  desktops and trackpad. Touchscreen builds omit both desktop gesture sections. Android replaces the
  keyboard groups with screen controls.
  - The camera row uses an explicit session switch outside persistent settings. The diagrams in
    `ui/widgets/hand_guide.gd` show five hand shapes, the live lock binding, privacy and framing tips.
    A small card below the objective shows capture status, the next action and current tilt. Map pins
    avoid both cards. Gold corner marks indicate where to raise the right hand until it is tracked.
    The star follows the mirrored fingertip. A mint arc fills over the current wheel slot or target.
    A short line links an offset star to its predicted target. Two gold brackets ask the player to
    nudge towards one of two equally plausible choices. The preview dims if it covers the pointer
    or a candidate. A pointer can close only the wheel it opened.
    The mirror can be hidden, unfiltered, natural (default) or soft. The shader flips
    only the small preview, smooths similar colours within the face oval, lifts the midtones and narrows
    the lower cheeks. A missing face box leaves the image unchanged. Hiding the preview also disables
    its generation. See [camera casting](player.md#camera-casting) and [spell practice](#spell-practice).
  - Click the index, use Page Up / Down or press LT / RT. Moving past the end of a section also changes groups.
    The embedded form preserves its position across page switches. Raw key capture precedes all menu shortcuts.
  - Sliders step .05 (sensitivity .1 in .2–3). The keys are ↑ ↓ to move and ← → to adjust; Enter starts a key
    capture.
  - The capture swallows the next key; Esc cancels it. Mouse buttons count only after .25 s, so the click that
    started the capture does not end it. A key that is taken asks through the confirm box (`ui.settings.keyTaken*`).
  - The pause grimoire embeds the same form (`embed_settings(host)`, `settings_input()`).
- **Controls table.** Four groups (move, fight, spell, misc) in two columns. Live keycaps sit right-aligned in 132u
  with "/" between alternatives, so rebound keys show. Gamepad input swaps in button and stick hints.
  On touch, three groups of 39u rows fit the full guide, including the journal tap and look gesture.
- **Sheet.** `open_sheet("settings" | "controls")`, awaitable. A 1000u parchment card at most 640u tall, under a
  radial veil (rgba(10,14,32,.42) → rgba(4,6,16,.8)) and the backdrop blur. It has a seal, a 26u title, an ink rule,
  a close cross, the body, and a footer with the hint line and a back button. It fades in over .24 s, scales from
  .985 and settles 8u.
- **Confirm.** `confirm({title, text, yes, no, seal})` → bool. A 520u card; the safe answer is preselected.

## Title (`ui/screens/title.gd`)

Port of the web title screen (`index.template.html` #title + `src/ui/title.js`).

- **Backdrop.** A picture of the game itself covers the screen (60% / 45%) under the web's three washes and drifts 2.8 %
  nearer in 30 s, as slowly back, and so on. `ui/theme/mv_stills.gd` picks it by the hour at which the stored journey
  stands: `dawn` (4.8–8.6 h, the covered bridge at sunrise, also where no journey is stored), `day` (the cliffs of the blossom coast),
  `dusk` (16.6–19.4 h, the roofs of the City of Magic) and `night` (the northern lights over the ice). While the world
  still loads, the first picture of the loading page turns into it in .9 s. The four are captures of the running game:
  the views stand in `tools/look/title.json`, `slot gpu -- tools/look/title.sh` takes them (2560×1440, `.tmp/title/`),
  `tools/look/title.sh pack` writes `assets/title/*.webp`. Take them again when the land or her looks change.
- **Name.** 92u with a gradient fill and a shadow copy. The sheen runs every 9 s. Under it: the 430×22u gradient
  flourish and the tagline with a 44u rule.
- **Menu.** Continue (with the save's place and play time), new journey, settings, controls. Items are left
  aligned, 358×53u minimum. A star and a teal wash mark the current choice. The save caption shares the
  continue button's click area. A compass rose above the title echoes the chart.
- **Footer and status.** The key hint line, the version plus `client.title.edition`, and the load line (text plus a
  300×2u bar) while the world streams in.
- **API.** `show_title({has_save, save_info, ready})` returns "continue" | "new". It queues the pick until the world
  is ready (`set_ready()` / the `ready` signal). "New" over a save asks first (overwrite confirm with the 了 seal).
  The title fades out .55 s into a #07060e fade and emits `title_chosen`.

## Loading (`ui/screens/loading.gd`)

Port of the boot cover (#boot + `core/boot.js`). The title's first picture (`dawn`) sits on #172a3e under a blue wash
(#172a3ed9 → #20374678). On top: the title spaced .5em, a 173×2u gold bar (#ffd98a, easing .25 s) and the current step
(`core.boot.*`). While bytes come in, the line reads `core.boot.bytes` ("38.4 / 83.0 MB") or `core.boot.retry`.
Under the title screen only the backdrop stays. It fades out over .8 s.
`boot_progress({frac, text, got, total, retry})`, `show_loading(on)`.

## Coach card (`ui/screens/coach.gd`)

Port of `src/ui/coach.js`. One lesson at a time on a parchment pill: radius 4/18/18/4, a 3u wine bar on the left,
max 560u, centred 66u from the bottom on desktop. Ambient conversations set `subtitle` for a 16u
name and 18u line (18u and 21u on touch). On handhelds, the caption sits 25u above the bottom.
The layout reserves the joystick and the leftmost active lower button with its current radius,
including changes in control size and the extra actions while moving a craft part. It reflows
an existing message only on a change of that space. The interaction prompt asks for the same band
(`touch.prompt_band()`) and centres itself between the stick and the lowest button beside it, so a
long prompt never runs under a thumb button. See `tests/test_touch.gd`.

- **Content.** The speaker's name in wine (display 700 12u), then the line (13.5u). Under it the task follows a
  brass ✦, which turns into a green ✓ (#6a7d3a) when done. "n / of" sits in the corner, and the line keeps clear
  of it.
- **When.** Shown only in play. It fades over .35 s. Ordinary travel lessons yield during a fight,
  lock, cast or guard and return after a quiet interval. Survival and immediate elemental help can use
  `compact` for a short task at the foot of the screen with no interaction prompt.
- **API.** `coach({who, line, task, n, of, dur})` shows it; `coach({done: true, hold})` ticks it off; `coach({})`
  hides it.

## Stage effects (`ui/screens/stage.gd`)

Port of the web's toasts, place banner, foe banner, letterbox, fade, hurt vignette and saved mark.

- **Toasts.** Slips at the left, at most 4 with the rest queued. Each has an optional ink stamp that lands at −10°;
  it slides in .38 s and out .32 s. A toast that wraps grows its slip.
  Combat limits visibility to two slips. `urgent` replaces the last refusal, refreshing matching
  feedback in place. `reading` defers longer grant and discovery messages until .68 s of quiet play.
  Read one at a time in arrival order, pausing the timer on any interruption. A new game clears all queues.
- **Banners.** `banner(title, sub, opts)` shows the place card, or the foe banner with `foe: true`. A country she comes to
  for the first time ([the passport](travel_notes.md#passport), event `country:enter`) has its card with the episode over
  the name (`episode`) and its own stamp on a slip of parchment beside it (`country`: its row in `data/gen/episodes.json`).
  A card asked for while somebody speaks waits for the end of the talk, and one that is up fades as a talk begins: none
  lies over a face (`{"now": true}` shows it all the same).
- **Screen effects.** `fade(alpha, dur, color)`, `letterbox(on)`, `hurt(k)`, `saved()`.

## API

All calls go through `G.sys("ui")` and are safe when the systems they read are absent.

| call | what |
|---|---|
| `toast(text, {icon, color, dur, urgent, reading})` | a slip at the left (stage) |
| `banner(title, sub, {foe, epithet, country, episode, seal})` / `card_on` | place card, or the foe banner with `foe: true`; true while one is up |
| `prompt(text)` / `prompt_action(action, verb_key, args)` | interact pill; "" hides; the action's live key label |
| `set_tracker({title, objective, progress})` / `set_markers(list, layer)` | quest card / world pins |
| `boss_bar({name, sub, hp, max, kind, element})` / `duel_bars(d)` / `struggle({value})` | combat bars; {} hides |
| `coach({...})` | lesson card |
| `fade(a, dur, color)` · `letterbox(on)` · `hurt(k)` · `saved()` | stage effects |
| `await say(who, text_key, opts)` → int | one line with portrait and name; returns choice or -1 |
| `await line({name, text, choices, portrait, narration})` → int | raw line |
| `cancel_dialogue()` · `speaker_name(who)` · `portrait_of(who)` | |
| `await show_title({has_save, save_info, ready})` → "continue" \| "new" | title screen |
| `open_menu(tab)` / `close_menu()` | pause grimoire on a tab (map journal notes wilds spells items wardrobe settings) |
| `await open_shop({...})` | shop sheet |
| `await learn_spell({id, name, desc, element, icon})` | learning ceremony, queued |
| `await show_ending({lines, title, stats, vertical})` · `await roll_credits({at, hold})` | ending and credits |
| `boot_progress({frac, text, got, total, retry})` · `show_loading(on)` | loading cover |
| `await open_sheet(kind)` · `await confirm({...})` → bool | settings / controls sheet, confirm box |
| `is_open` · `talking` · `menu_open` · `wheel_open` · `ceremony_active` | state |
| `relabel()` · `rebuild()` | re-read every bound text · rebuild all screens (gallery) |
| `providers.{journal, map_markers, items, lore, spells, outfits}` | Callables other systems set for the grimoire pages |

Events: `ui.title_chosen`, `wheel:open`, `wheel:close`, `ui:page {id}` (a page of the grimoire is turned up), `spell:select {id}`,
`spell:learned`.

## Gallery and captures

`ui/gallery/gallery.gd` opens any screen with sample data: `-- --ui-gallery=<scene>`. With a list
(`--ui-gallery=a,b,c` or `all`) and `--ui-shots=<prefix>`, it captures every scene in one run and quits:

    tools/godot.sh --path . --resolution 1x1 --position -30000,-30000 -- --offscreen --size=1920x1080 \
      --ui-gallery=all --ui-shots=ui-1080-

Shots go to `.tmp/shots/<prefix><scene>.png`. Before each scene the gallery calls `ui.rebuild()`. macOS marks the
parked 1×1 window occluded within a few frames, and Godot then stops drawing (process frames go on, but
`frame_post_draw` never fires again). So the batch drives `RenderingServer.force_draw` itself, about 60 times a
second while a scene settles and once more right before the capture.

Scenes: title, loading, hud, hud-boss, hud-duel, hud-struggle, wheel, dialogue, dialogue-right, choices, narration,
toasts, place, foe-banner, fade, menu, map, journal, notes, wilds, spells, items, wardrobe, settings, reactions,
controls, sheet-settings, rebind, confirm, coach, learn, ending, credits, shop, foes.

## Tests

`tests/test_ui.gd` (60 checks):

- the stretch and the screens;
- InputMap actions and web code round trips;
- every API call with the world systems absent;
- dialogue: types, completes, advances, mode talk → play;
- choices by arrows and digits;
- rebind swap / same / reset;
- settings key capture and slider step;
- sheet and confirm by keys;
- the pause grimoire opening and closing;
- the title resolving "new".

Run the input regression from the client directory with
`tools/godot.sh --headless --fixed-fps 60 --path . -s res://tests/runner.gd -- --nosave --only=test_travel_ui`.
The desktop run feeds key, mouse and synthetic controller events. It checks immediate tab changes, guide
return, key capture, joystick hysteresis, map control, equipment, wheel cancellation, disconnect, dialogue and
overlapping markers. Append `--android-preview` for the touch path, including a drag starting over the objective.
For teardown checks, capture controls, settings, confirm and shop back to back in one gallery batch.
The UI discards modal callbacks on rebuild and exit without triggering any pending choice.

## HUD, combat overlays, ceremonies, pause grimoire

### In-play HUD, stamina ring and spell wheel (ui/screens/hud.gd + hud/*.gd, stamina.gd, wheel.gd)

Ports of the web `src/ui/hud.js`, `stamina.js` and `wheel.js` (desktop only; the touch layer is not ported). All three
are HUD-layer screens: ui.gd calls `update(rdt)` every frame. Nodes are built once in `setup()`. Per frame the code
reads ui.model and writes a value only when it changed (a rounded number, a 1/20 step of a fade). Redraws happen only
when the drawn value changes, and nothing walks the tree. Property-name lists for `ui.model.prop` are consts, so no
arrays are allocated per frame. Transitions are the web CSS ones, run on the real clock with `HK.tw` (linear
`move_toward` over the web duration), `HK.ease_back` (the web's overshoot) and `HK.pulse` (the web's alternate
keyframes). `hud/hk.gd` also places labels on the web baseline: `HK.place` uses the font ascent and descent plus
half-leading, so a 15.5u line sits where the browser draws it.

**Layout.** `hud.gd` owns the layout, the API, visibility and the idle timers. The pieces live in `ui/screens/hud/`:
`crest.gd` (vitals) · `compass.gd` · `pins.gd` (world markers) · `aim.gd` (crosshair, charge ring, lock-on) ·
`bars.gd` (boss/duel/shade bar, 对波 struggle) · `dial.gd` (spell dial, bread chip). The prompt, tracker, purse and
hints live in hud.gd itself. Everything is anchored to the edges like the web CSS, so a wide window (size > 1280×720)
keeps the corners in the corners.

**Visibility (web .mv-hud).** The whole HUD shows in play, talk and cutscene and fades in or out over .35 s. Outside
play, the "cg" group fades out over .3 s: crest, compass, purse, pins, crosshair, lock-on, hints and dial. The boss bar,
objective card, struggle and prompt stay. Under the letterbox (`stage.letterboxed`) the objective steps aside. While
the wheel is open, the crosshair, pins and prompt hide (.15 s). Marker names yield (.4 s) while stage's place card is
up (`stage.ban_t >= 0`, web --mv-yield). Idle timers:
- vitals rest after 4 s whole and out of a fight
- hints rest after 12 s (opacity .64) and disappear under the spell wheel
- the objective card folds after 14 s, or after 2.5 s in a fight
- the dial rests after 9 s without a swap, a charge or a fight (opacity .62 over .8 s)

**Vitals crest (`crest.gd`).** A 96u crest at (22,16). It has a 66u brass astrolabe behind it.
- Arcs: centre (48,48), from .75π over 1.5π.
  - Life: r 43.2, track 7.2u rgba(6,10,24,.62), fill 4.8u in LIFE with a .55 glow.
  - Mana: r 36, track 4.42u, fill 2.69u in MANA.
  - Each arc has the web's ghost: a pale trail that holds a drop and then catches up, rounded to 1/400. Under 30 %
    life the fill pulses (.7 s) and the number turns #ffb0a6.
- Orb and sky: the orb MvBox (54u) holds a clipped sky. The moon slides over the sun by veil: offset k·(21,−9) with
  k = 1 − veil.
- Numbers at x 104: hp display 700 22u #fff4ef, with "/ max" 600 13u brass on the same baseline. Mana: a 7u star
  and 600 16u #cfe3ff. A fading night wash behind the figures protects contrast over sky.
- Status chips: at y 48, using the `status` skin with the element's ring colour, a 13u icon and core.status.* 600
  11.5u .08em. They pop in over .25 s. A [knot](knots.md) that is at work has a chip in the same row, its own drawing in it.
- Rest: opacity .72, and the numbers fade and slide −6u over .6 s.

**Compass (`compass.gd`).** A 476×40 nine-sliced ribbon at the top centre with a 400u window.
- Scale: 2.4u per degree, a tick every 15°, a star every 45°.
- Cardinals: ui.compass.n/e/s/w, display 700 15.5u; north is #ffa597. The edges fade over 10 %.
- Needle: a 12u star at the top and an 8×6u caret below.
- Heading: atan2(fwd.x, −fwd.z) of the camera, the same as three.js.
- Marker coins sit below the scale and yield to the boss bar. Coins closer than 22u share a bearing,
  prioritising a focused objective and then tracked markers. Clamp to ±78° with alpha .5 at the edge.

**Pins (`pins.gd`).** `set_markers(list, layer)` replaces one layer ("main" quests, "race" rings …).
- Entries: {id, pos (Vector3), kind, name, color, track, range, icon}. Missing ids get "layer:i".
- Each pin: a 30u glass coin with a rim and glow in the kind's colour, the kind icon 16u, the name 600 16u .06em
  above, and the steps below. Steps use ui.hud.dist, rounded to tens past 100 and refreshed every 8 frames.
- Kinds use the web KIND_ICON / KIND_COLOR tables.
- Reuse the occupied positions each frame. Move overlapping off-screen arrows along the edge without changing
  the arrow angle. A world marker stays attached to its point and yields when a higher-priority marker covers it.
- Tracked pins (quest | boss | track) stay on screen:
  - Off screen: clamped inside the frame (|nx| < .9, −.72 < ny < .82) with a 48u edge arrow.
  - Behind the camera: projected from the view direction, pushed below the centre.
- Other pins show within `range` (70 m) and only while in view. All hide under 2.5 m; quest pins hide in a duel.
  Within 46u of the screen centre they dim to .4.
- A pin that would land on the objective card drops to 22u under it and hides its name.

**Crosshair, charge, lock-on (`aim.gd`).**
- Cross: a dot with a dark ring and four 1.2×6u ticks at 8u. When the aim is on a target (player.aim.target) it warms
  to #ffa597 and the ticks move 3u in (.12 s).
- Charge ring: r 23.76, 1.62u, from the top in the selected element's colour, on a rgba(8,10,22,.45) track. At full it
  pulses (.5 s).
- Lock-on (combat.lock_target / lockTarget):
  - 56u brackets turning TAU/7 per s, a #ffb4a8 star above and a 52×4u hp bar below.
  - Anchor: projected at height·.55 over the target's pos.
  - Scale: clamp(radius·2.4·h / (depth·1.15·56), .7, 2.6).

**Boss / duel / shade bar and 对波 (`bars.gd`, #47 look).**
- `boss_bar({name, sub, hp, max, kind, element|color})`. Layout: 500u wide at top 62, sliding in −8u over .4 s. The
  name is on a ribbon (display 700 20u .2em, min 220u) and the sub line brass 600 11.5u .3em.
- Rod: 452×6u. Fills:
  - boss: #ffc2b2 → #e05848 → #9c2a26
  - duel: #fff2cc → the element colour → #8c6a22
  - shade: #ddc8ff → #8a5fd8 → #4b2c93
- Rod details: a ghost (rounded to 1/500), ticks every tenth, 12u diamond caps, a gleam on the leading edge, and a
  shiver under 10 % (.12 s steps). No numbers, as on the web. `boss_on` is true while the bar shows.
- `struggle({value})`. Layout: at 61 % of the height, the title ui.hud.struggle 700 15u .6em between hairlines.
- Struggle track: 464×5u, her gold (#fffdf0 → #ffd98a → #d8922e) from the left against violet (#c3adff → #7650e0 →
  #3b2089), damped at 14/s. Ticks every eighth plus a long centre line.
- Where the beams meet: a gleam flickering .14 s and an 18u star turning 90°/.9 s. A crack blinks there (.13 s) when
  her share is under 20 % or over 82 % (losing: hers reddens and the rod shivers).
- Mash hint: ui.hud.struggleHint with the attack key in a medal keycap pulsing .18 s.

**Spell dial (`dial.gd`).** Anchored by its bottom-right corner at (right 30u, bottom 24u).
- Medallion: 84u, the selected element's icon 40u with the web's double glow (.4 when out of mana).
- Cooldown: a dark pie, rgba(6,8,18,.72).
- Gauge ring: r 47, 3.2u brass. When the gauge is full and kinkan is known it pulses (1.1 s), the badge turns gold, and
  「按住 G 聚光」 bobs above the pips.
- Pips: eight on an arc from 162° over 124°, r 66, 22u coins.
  - unknown: a faint brass dot ×.36
  - known: 1
  - selected: 1.2 with a ring and glow in its colour (.25 s)
- Swap: from scale .75, rotation −25° over .3 s.
- Caption: display 700 14u .1em with the mana cost (spirit icon #a9cfff), or ui.hud.locked / ui.hud.noSpell dimmed.
- Food chip: glass chip left of the dial with the food the eat key would take now, its number and the key. Another food
  hops in.
- Bird chip: above it once she has the paper birds. A gold ring runs down while they are out, then a thin one while they
  rest.
- A shared key held down fills the ring at the reticle in the colour of its second art.
- Slot data: `spell_slots()` is re-read every 12 frames, `vitals()` every frame.

**Prompt, tracker, purse, hints (hud.gd).**
- Prompt: `prompt("E  调查")`. Text matching `^(\S{1,6})\s{2,}(.+)$` splits into a 32u medal keycap and the text
  (parch pill, 700 15.5u .06em ink). Placed at bottom 150u; it fades and rises 8u over .18 s. "" hides it.
- Tracker: `set_tracker({title, objective, progress})`, where progress is "a/b" | 0..1 | {n, max}, as the web.
  - A 310u panel at y 58, 22u from the right edge (123u on touch). A gold 17u heading and ivory 16u body
    sit above a mint progress bar. The journal key reflects the live binding.
  - The card slides in 12u over .4 s. A changed objective flashes the rim. It folds to the title in .5 s.
    Pins avoid its bounds. A tap inside the card opens the journal. Drags past 14u retain camera control.
- Purse: a 28u glass chip at the top right, with a 20u coin, the stardust number counting up, and a 1.16 bump.
- Hints: the bottom-left night panel uses 15u text and switches to two columns for four or more actions. Hints
  follow settings "hints" and the abilities the player has. There is also a ride chip (broom | wings + ui.hud.broom |
  glide). Key labels come from `ui.input.key_label` and are rebuilt in `relabel()`.

**Stamina ring (`stamina.gd`).**
- Look: 12 leaf petals (the web SVG path, 40 → 34u) on a rgba(20,16,30,.42) back. Front #ffe7a6, turning rose
  #f2a0ae when winded (.3 s). Under 22 % (not winded) they pulse .5 s.
- Fill: petals fill in order; the last one shows the remaining fraction in 1/20 steps.
- Shown while frac < .999, show or draining; hides .9 s after full (.35 s fade). Hidden while not in play, dead or
  talking.
- Position: the player's shoulder (pos + 1.45 m, + .6 m swimming) projected, then 46u right.

**Spell wheel (`wheel.gd`).** Hold `wheel` (Tab) to open.
- Look:
  - Background: radial dim.
  - Disc: opens from ×.86 and −10° (.26 s overshoot). Band from r 143 to 256 in night glass, brass rims, and the
    560u astrolabe.
  - Slots: eight 78u medallions at r 182 with number keycaps, names, and lock badges for unknown magic. The hovered
    slot grows ×1.18 in .14 s with its element's ring.
  - Needle: an 18u star at r 117.
  - Middle: a faint 140u glyph, the name 600 30u .12em, and the forms with mana costs (or the locked text).
  - Hints follow the active device. With the D-pad held left, the right stick controls the needle and camera
    look pauses. B or Esc cancels and waits for release before reopening.
- Picking:
  - Mouse motion moves a virtual stick. When the mouse is captured, relative motion is integrated with a limit of
    150; otherwise the mouse is read from the centre.
  - Hover by angle once |v| > 34. Keys el1–el8 pick directly.
  - Releasing the key commits: `G.sys("spells").select(id)` when it exists, else the sample/state. It always emits
    G.emit("spell:select", {id}).
  - Events: wheel:open and wheel:close. Sfx: ui_open, ui_move, ui_select, ui_error.
- Slow motion: `G.sys("time").scale` if a time system exists, else `Engine.time_scale = min(prev, .12)`, restored on
  close and in `_exit_tree`.
- Clock: the wheel keeps its own real clock (`Time.get_ticks_usec`) because ui.gd's dt is scaled. G.mode stays "play";
  `ui.wheel_open` is true while it is up.

**Projection: Camera3D.unproject_position vs canvas units (checked).**
`unproject_position` returns coordinates in the viewport's visible rect, not in the UI's canvas units.
- In a normal window (canvas_items stretch from 1280×720, aspect expand), visible_rect equals the HUD Control's size,
  so the two units are the same (ahead → (640,360), top edge → y 0).
- In the off-screen capture harness (`--offscreen --size=WxH`, content scale "viewport"), visible_rect is the capture
  size (1920×1080 / 2560×1440) while the HUD stays 1280×720. A run printed: ahead → (960,540) / (1280,720), top
  edge → y 0.
- So pins, the lock-on and the stamina ring always normalise by `get_viewport().get_visible_rect().size` and scale to
  the HUD Control's `size`. This is correct in both modes and in wide windows.
- `hud.gallery("hud")` rewrites `.tmp/ui/hud/xcheck.txt` with these numbers on every run.

**Gallery.** `hud.gallery(scene)` stages the scene from ui.model.sample plus extra fields.
- Common to all HUD scenes:
  - Sample extras: stardust 1280, dango 3, a wet status.
  - Tracker: story.quests.apprentice title/step, 2/5.
  - Camera: Camera3D "HudGalleryCam" at (0,1.6,0), fov 70, created under G.world_root when the viewport has no
    camera. A real camera, once there is one, wins.
- Scenes:
  - "hud": five markers (quest, npc, lantern, boss, save) and the interact prompt.
  - "hud-boss": hp 30 (low pulse), cooldown, boss bar 灰鬃狼王 + sub, lock-on.
  - "hud-duel": wind charging .72, full gauge, duel bar 芙兰, hot crosshair, lock-on.
  - "hud-struggle": sun, shade bar 胧夜, struggle .58.
- `wheel.gallery("wheel")` opens it held with the stick on slot 2 (水).

**Gaps.**
- ui.gd passes Engine-scaled dt: while the wheel slows the world, every UI animation runs at .12 speed (the wheel
  itself is exempt; see requests-hud.md).
- Pins and lock-on update in the HUD's frame, before the camera may move: possibly 1 frame of lag. The web projects in
  `late()`, after the camera.
- No touch layout.
- The wheel gallery shows the purse at 0: the sample has no stardust there.

### Combat overlays and ceremonies (ui/screens/foes.gd, reactions.gd, ceremony.gd, shop.gd)

Ports of the web `src/ui/foes.js`, `reactions.js` (not its notes page: that is the menu's), `ceremony.js` and `shop.js`.
Nodes are built once (plates, callouts, status marks) or once per opening (ceremony, shop); the per-frame paths only
move nodes and set the values that changed. Animations are the web transitions and keyframes, evaluated on the real
clock with the same cubic-bezier curves (`foes.gd` `bez` / `tw` / `kf` / `pulse`, shared by the other three).

**Foe plates (`foes.gd`, HUD layer, `update(rdt)`).** Up to 6 engaged foes from `G.sys("combat")`: not dead, dormant,
`def.noBar` or a boss; aggro, hit in the last 4 s (`lastHitT` against combat `time`) or the lock target; within 48 m of
the player; nearest first, the lock target before all. Each plate is 124u wide, anchored 1.05 m over the head
(`height + 1.05`), projected with the viewport's Camera3D (`unproject_position`, converted to canvas units; behind
the camera or past ±1.1 NDC → hidden; no camera → no plates), bottom-centred on that point and scaled
`clamp(1.25 − depth/60, .72, 1.1)` in 1/20 steps. Rows: the name on a night ribbon with swallowtail ends (display 600
11u; elite: bronze ribbon, brass 700 name, a 13u brass star crest 13u above; lock target #fff3d6) · the hp capsule
(7u, radius 4u, brass hairline; fill #ffb7a6 → life → life2, elite gold, rallied orange and pulsing .8 s) with a
trailing ghost that catches up at max(.05, gap × 1.6)/s · the posture line (96u × 3u) growing from the middle as the
stance wears, pulsing past 80 % (.3 s) and while staggered (.35 s), fading in/out .25 s · the ward rod (3u) between
diamond caps with quarter ticks, in the ward element's colour, with that element's icon and 「要用X才破得开」 in the
counter's colour; under a quarter it flickers (.13 s steps); broken it shows its regrowth at .25 opacity · chips:
破绽 while `exposedT > 0` (pulsing .5 s) and up to two affixes (the first is in the name unless the foe is named).
Field names: the web's camelCase or their snake_case twins (`max_hp`, `last_hit_t`, `poise_max`, `stun_t`,
`_poise_lock_t`, `exposed_t`, `lock_target`, `ward.down_t`); dictionaries or objects; `pos` (Vector3) or a Node3D's
global position. The counter element: `combat.counter_of(el)` if it exists, else the web table
(`data/gen/combat.wards.json` COUNTER). Lift over floating labels (web `liftOver`): only when an fx system has
`text_top(e)` / `text_px(top, depth, focal)`; `lift_for(owner)` gives reactions.gd the same lift.

**Combo meter.** `combat.combo` {count, t, rank, rank_name(r)}: shown while count ≥ 3 and t < 3 (opacity .35 s), at
right 34u, top 46 %: the count (display 700 40u, soft brass glow), 连击 (11.5u, .32em), the rank word (17u, .2em;
`combat.combo.ranks` when the combo has no rank_name) popping from 1.7× on rank-ups (.5 s, overshoot curve).

**Reactions (`reactions.gd`, HUD layer).** `element:combo` {id, pos, team: "player", mult, big, quiet} opens one of 7
callouts (the same reaction within 6 m and 0.9 s bumps the live one): a two-colour glass pill (each end = the element
colour mixed 46 % into night glass), the element pictograms, the name (display 600 21u; fusions 30u with their kind
over the pill), ×mult (> 1.01). Eight candidate positions around the projected effect keep the
player, HUD edges and other combinations clear. Retain the previous lane across small movements.
The pill plays rx-pop: 1.6 s (2.3 s big), in from .55× to 1.14× by 10 %, settles by 20 %, rises to
−90 % and fades after 72 %. Hidden beyond 70 m. Status marks: up to 10 foes within 40 m (`G.sys("elements").active`,
not hers), up to 4 marks each: a 22u glass coin with the status pictogram and a ring draining clockwise from the top
(t / full: burning 6 s, wet 12, frozen 6, shocked 1.4, muddy 5, chilled 4; colours and icons from
`data/gen/ui.reactions.json`), frozen with an icy glow, chilled dimmed; under the plate (+3u), scaled
`clamp(18/d, .62, 1.15)`. Statuses: `elements.statuses_of(r)` → [{id, t}] or the reactor's own `burning` … seconds.
`element:discovered` {id, total} → toast 「元素笔记 · 新的发现」 (3.6 s, the last element's icon and colour), the first
ever adds the journal hint (6 s), sfx ui_chime .5, fx slowmo(.45, .12, .3) if present. Granted magic: every .5 s the
save's `spells` levels of the six elements are compared; thunder learned / a first level-2 spell → `spell:learned`
events and the grant toasts 3.5 s / 5 s later; an old save past Fran's last lesson gets the oldSave toast once
(`flags.elementsKit`). Hidden outside play / cutscene; `game:start` and the title clear the callouts.

**Learn ceremony (`ceremony.learn_spell(o)`, host layer, awaitable, queued).** {id, name, desc, element, icon}; an id
that is not an element is an art (its own glyph and the 习得本事 kicker; tinted by its element unless sun). Menu mode
while up; `ceremony_active` counts reveals (web G.ui.ceremonyActive). Timeline (s): backdrop .45 · rays (24 × 3°,
brass .15, fading 18 → 68 % of 636u, one turn per 60 s) .3 + 1.5 · ring (240u, dark core, element band with a white
line, halo) scale .2 → 1 from .15 over 1 s (overshoot) · astrolabe (350u, brass .75) from −90° and .8× from .3 over
1.6 s · icon 84u from 1.6× at .7 · the 500u glyph to .06 over 2 s · kicker 1 s · name (56u, .16em) 1.15 s · the
flourish opens from the centre at 1.7 s (.7 s) · the line (16.5u/1.9, ≤ 620u) at 2 s · the 「E 收下」 hint after
1.6 s, pulsing 2 s. Dismiss after 1.6 s (E / Space / Enter / Esc) or a click after 1 s; it fades .5 s, leaves menu
mode, and the heroine prays then tries the element's gesture (`player.play_action` if present). sfx learn, ui_open .8;
`sky|env.flash(col, .4)` if present.

**Ending (`ceremony.show_ending(d)`, awaitable, leaves G.mode = "ending").** {lines | text, title, stats (true),
credits [extra lines], vertical (ui.layout.vertical)}. Night radial backdrop + stars (.8), fade-in 1.4 s. Lines: the
first after .6 + .9 s, the next .7 s after each; each stays 4 s + .09 s per character or until confirm / click after
1.2 s. Vertical: every clause (`ui.layout.clauseBreak`) a column, right to left, 27u, a column every 64.8u, 29.7u a
character, punctuation in its upright form — when ≤ 6 clauses of ≤ 16 characters; else the horizontal 24u line
(900u). Then the 「终」 seal (132u, 60u, −8°) pressed from 2.4× at .9 s (sfx stamp + ui_select), fading 3.6 → 4.8 s;
the roll from 4.6 s: rises 42u/s (260u/s while Space / E / Enter / the mouse is held; Esc / Enter skips) until the
thanks and the seal rest at 64 % of the screen; then Space / Esc closes (1 s fade). Roll: the astrolabe ring, the title
in a gradient (#fffbf2 → #f2dfac → #cfa961, shader on the label), 制作 (director, home, 协作 = ui.credits.aiLines,
同行者 = ui.credits.contributorLines), 这一程 (play time, kills, and the non-zero lantern / great / tear / note / dust
counts of the save), 绘卷 (+ d.credits), the borrowed work by kind (only when `G.data("credits")` exists — the client
has no asset manifest yet), 笔墨 (`client.credits.toolsLines` when present, else the web's), the thanks, the 终 seal.
Sections are 640u with 70u between them, 22u under each header; flex-column margins as the web.
`roll_credits({at, hold, stats, title})` opens the roll alone (menu mode unless the ending is on), at = 0..1 of it.

**Shop (`shop.open_shop(o)`, host layer, awaitable).** {title, items: [row], currency: Callable, on_buy: Callable(id)
-> bool, refresh: Callable -> [row], remark, news: Callable, currency_icon}. A row: {id, name, desc, price, icon,
owned, max, level, next, gives, left, out, out_text}. What is sold and for how much is [the shops'](wilds.md#shops)
business. A 940 × 570u parchment sheet (rises 8u, .985 → 1 over .3 s; backdrop .24 s) under a night plaque (56u, ≥
340u, brass frame rings, stars, two 18u chains) with the title between two stars (24u, .3em). List 430u, seven rows
without a scroll: the ware's own picture, its name, how many she has or a row of level pips, what is left of today's
portions, the price now (too dear → wine red, sold out → .45 and struck); the selected row has a brass wash, a
hairline ring and a star. The keeper's word stands under the list. Detail: the ivory disc (92u, 52u icon, brass and
cream rings), name 25u, the same count or pips, what a bite of it gives, the description, what the next level gives in
numbers, price 20u + the red 买下 (售罄 off), the message line. Foot: 「手头的旅费」 + purse 20u, the key hint with paper key
caps, 告辞. ↑ ↓ choose, Enter / Space / E buy, Esc leaves; hover selects, a click selects (buying by mouse = the
button). A buy checks sold out / purse, calls on_buy; true → reads the rows again (prices, levels, portions), sfx buy
+ ui_select, toast 「买下了 X。」, the next pip lights, the 购 seal pressed (2.2× at −14° → 1× at −8° by 30 %, gone at .9 s).
Too poor → the line says how much is missing and the purse shakes (.4 s). A second open_shop closes the first.

**Gallery scenes.** foes (three plates: a ward, a named elite with affixes and 破绽, a mage; combo 14 · 华丽), reactions
(two plates, their marks, a reaction and a fusion callout held at 30 % of the pop, the discovery toasts), learn (fire,
held at 1.6 s), ending (show_ending({}) at 2.5 s: the 终 seal), credits (the roll held with 「同行者」 at 42 % of the
height; dev `--roll-at=0..1`), shop (dango 12 · sun_tea 18 · moon_mochi 30 owned 1/3, purse 40). Dev `--ending-lines`
shows the epilogue's first line in columns.

**Gaps.** No blur: the web un-blurs the learn name (10u) and the ending lines (6u); here they only fade. Text glows
(css text-shadow / drop-shadow) are soft radial washes or a faint label shadow. The shop backdrop has no 3px backdrop
blur. The borrowed-work credits wait for a client asset list (`G.data("credits")`). No touch / compact layouts (desktop
only). Vertical punctuation uses Unicode presentation forms; a face without them falls back to the kai face.

### Pause grimoire (ui/screens/menu.gd + menu/*.gd)

Port of `src/ui/menu.js` and its pages (`map.js`, `journal.js`, `spells.js`, `items.js`, `wardrobe.js`, the notes and
wilds pages of `reactions.js`). `menu.gd` is the shell. `menu/kit.gd` holds the shared parts: rows, list
navigation, the list | detail split, chapter heads, the ghost glyph, the arch shader and the empty state. Each page
is a Control with `setup(ui, menu)`, `show_page()`, `render()`, `keys(inp)` and `hints()`.

**API.** `menu.open(tab)` takes "" (the last page, the map at first), map, journal, notes, wilds, spells, items,
wardrobe or settings; notes and wilds open the journal in that mode. The menu also has `close()`, `is_open`,
`select(id)`, `step(±1)`, `refresh()`, `relabel()` and `gallery(scene)`. Opening enters menu mode and pushes a
modal. Closing pops it and resumes play immediately while the sheet fades.

**Data.** Pages read `ui.providers.<journal|map_markers|items|lore|spells|outfits>` (a Callable or an Array). Without
one they read the save state and `G.data`; the gallery uses `ui.model.sample`.
The journal's sights add what `winds.journal()` gives: a page for the warm air and one for each thing that crossed her way.
In a journal from before the land grew they begin with 补记 (`menu/addenda.gd`; when it shows: `docs/systems/story.md`).

**Shell.**
- Backdrop: the backdrop blur, then the radial veil (a click on it closes the menu).
- Sheet: a 1180×660 night sheet with the night filigree (inset 4, 16u).
- Open: rises 8u and scales from .985 over .3 s; close fades .24 s.
- The header contains the pause seal, location, elapsed time, six 48u tabs, controls guide and close button.
  The selected tab has a pale gold face and ink text. Keyboard shortcuts appear on each tab.
- Body: Rect(34, 95, 1112, 498) on flat paper with the paper filigree (inset 5, 22u). Panes fade .25 s and
  rise 6u.
- Ribbon: 18×36u at right 64, top −14.
- Resume and quit sit beside 13u hints. Tab or Y focuses these buttons. Esc or B closes the menu.
- Q / E, LB / RB and scrolling over a tab turn the page. Digits 1–6 select a tab directly. M / J / B still use
  the player's actual bindings. Consume the opening press once so the following frame accepts new input.
  F1, clicking the left stick or tapping the question mark opens the controls guide over the current page.
- On the map, keyboard panning displays a centre crosshair. F places a destination and X clears it. On a
  gamepad, use X and right-stick click respectively, triggers to zoom and A to return to the player.
- Quit: asks through the confirm box, saves, fades and returns to the title (`G.restart()` when core has it, else
  the scene reloads).

**Map (`menu/map.gd`).** A sheet of her sketchbook. Under it lies the island seen from straight above as the bake paints
it (relief, forests in clumps, water by depth, roads, the towns' roofs and walls); that picture is painted over, every
time the view moves, in thin watercolour and ink. Where she has not been the sheet is still bare: she paints the map
by travelling. Names, sights, pins and routes are drawn on top in ink.
- Two viewports of the window's size, drawn only when the view changes (`_easel`): `raw` holds the baked tiles in view,
  `art` paints them over with `menu/map_sheet.gdshader`; the page shows `art`, which costs one picture a frame.
- The shader, in order: the calmest quarter round each point (a wide brush), the hue of the baked painting laid thinly
  on paper with blooms and grain, a sea wash that thins away from the shore, sepia outlines where the brightness jumps,
  pen hatching on slopes turned from the light, the coast and two depth lines from the height texture, a pencil grid
  (500, 200 or 100 m), folds, and the margin with the ground measured off in grid halves. Line widths and grain stay the
  same size at every zoom, but lie on the map. On phones (`fine` off) without the brush, the hatching and the wide sea wash.
- Small pictures stand in the open sea at the scale of the whole island (`SEA_ART`) and fade out at zoom 3.6 to 5.
- Bake (`tools/map/bake.sh`, writes the gitignored `assets/map/`). It reads `assets/world/`: the height and path
  fields, the woodland mask, every tree and ground-cover instance, and the static chunks and parts. It renders
  those straight down, tile by tile, and paints each tile with `tools/map/paint.gdshader`. Re-run it whenever the
  terrain or the town changes: `tools/map/bake.sh` takes about 25 s (10 s of it inside Godot) and writes 81 files,
  28 MB. Use `--levels=2048 --preview=<png>` for a quick look, `--crop=x,z,size,px --out=<png>` for a close-up.
- Levels: BC1 images with mipmaps over the 5120 m square: level 0 is one 2048² image; levels 1 and 2 are 4096 and
  8192 px, cut into 1024² tiles. `map.json` lists them, with the sea colour and the land cells of the explored-map
  grid.
- Loading (`menu/map_bake.gd`). Level 0 loads on a worker thread at the first idle frame of play, so the page opens
  on a finished map. Finer tiles for the part in view load threaded when the zoom asks for them, at most one upload
  a frame. 36 tiles are kept.
- Fallback: without `assets/map/`, the page paints its older relief map (a 512² hillshade with contours, in 9 ms
  slices while playing, from `G.sys("world")` height_at or a stand-in field from `data/gen/world.json`) with vector
  roads and rivers.

Explored map (`menu/map_fog.gd`, the `closed` texture of the sheet's shader):
- Cells: an 80 × 80 grid of 64 m cells. A cell opens when she passes within 190 m of it; her position is checked
  four times a second.
- Veil: only land cells and two cells around them can be closed, so the open sea is always painted. Closed cells are
  bare paper with a pencil coast, the land a tone darker than the water; the paint ends in a torn, darker edge.
- Save: `state.mapFog` holds the 6400-bit bitset as base64 (800 bytes, 1068 characters). It is set through the save
  system's `set_value` whenever a cell opens, and the save's merge keeps it as stored, so no format change.
- Old saves: a journey saved without the field is seeded from what it has seen: home, the forest, the trial and
  farewell spots, where she stands, the places it discovered, the waysides it recorded and the countries it stamped.
  A new journey starts closed.
- Regions: each cell belongs to the nearest of six regions (hometown, eastmoor, wilds, deepwood, highpass,
  bellcrown). A region's name carries its explored share (`ui.map.explored`, "探索度 n%").

On the base:
- Names by zoom, in ink with the paper left bare round the letters. Regions are 19u with the explored line, shown up to
  zoom 5. Places are 15u, from zoom 1.35. The city's districts are 12.5u, from zoom 3.7. A name whose spot is on the
  sheet stays inside the margin. Where text overlaps, quest labels
  win, then regions, places, districts. A name blocked by a badge or her arrow moves just above or below it (at most
  70 px), else it hides. While playing, the names are shaped one per frame ahead of time, so the first opening does
  not pay for the glyphs.
- The country (`menu/chart_names.gd`): the lands of `lands.json`, the shaped regions, the towns, the coves and isles, the
  wayside huts and the travel notes' places, five tiers that come in one after the other as she zooms in. A name is there
  as soon as her eyes have been where it stands (`MapFog.seen_at`, which does not take open sea for seen), so nothing
  that lies under the veil is told. None overlaps another; the smaller tier gives way. Lands (brown) are 15u, small
  places and huts 13.5u.
- The footpaths (`data/map/trails.json`) are dotted from zoom 1.35 on, piece by piece where the veil has gone.
- Badges (`menu/chart_ink.gd`): a sight is a little picture of itself, one she has only read about a question mark in a
  ring. Quests (crimson), places (blue) and races (green) are pins cut out of paper, quests with their name on a paper
  label below. Loose finds (ochre) are small diamonds. The pins bob gently.
- A marker with `area` (m) means "somewhere in here": a thin wash and a pencil line gone round one and a half times,
  never smaller than its badge. With `quiet` it is weather on its way: a wash with slanted strokes and its name, no
  badge. The byways use both.
- Her arrow is a crimson wedge on a rim of paper inside a ring that breathes. The line to a marked spot is dashed in
  crimson and swings out a little, as one draws it.
- Zoom .8–12: the wheel steps ×1.2, + / − step ×1.3, drag pans. Enter flies to her: 560 ms ease-out, log zoom,
  zoom ≥ 1.6.

The side panel (232u) shows where she is, the 旅路 stamps (two columns; [travel_notes](travel_notes.md#passport) gives them)
and the legend. A stamp with an anchor flies the map there and rings it for 1.9 s. The legend shows her arrow, the two pin colours and the veil.

**Stamps (`menu/stamps.gd`).** An exact port of the web's `stampArt`: the same seeds give the same stamp. Each is
drawn as SVG into an Image, printed with a speckle shader and a 1.8u wobble. A stamp she has is a tilted ink
print; one she lacks is a dashed outline with the name in ink3. Names are balanced over two lines.

**Journal, notes, wilds.** A 400u list beside the detail.
- List: sub-tabs with counts and filter chips (all | active | done). Chapters follow `episodes.json`, active first
  and main first. Each has a seal and a strike-through when done. Objectives get 16u ring / tick marks.
- 路边的事 (`menu/roadside.gd`): a chapter of the [byways](byways.md) and the errands under way, after the episode that
  is under way. Its page has who asked and where, their words, what is left, what came of it. Any quest under way can
  be followed (Enter, or the button; a pin marks its row, the page opens on it); a byway can also be set aside (X),
  taken up again or left, which asks first.
- Detail: a 280u ghost glyph at 7 %. A page longer than its paper scrolls (`K.det_flow`, the arts and the bag too): the
  wheel, a finger, PgUp / PgDn or the triggers, which the menu's foot names while there is more to read.
- Notes and wilds: rows and details as on the web.

**Spells.** A 440u split. A four-column grid of the 8 element orbs plus a seven-column arts row. Levels show as
pips with the held seal (20u). Opening the page focuses the equipped element. A button or confirm equips
another learned element through `spells.select`. Locked elements and arts are for inspection only. The nine arts have
their names under the icon; one she does not have says where to look and how far she is, one she has shows its keys and,
until she has tried it, where it is wanted ([arts](arts.md)). A third row, 绳结, has the ten [knots](knots.md) to read; they are
tied at a fire only.

**Items.** A 400u split with four columns of square tiles (radial ivory, 36u icons). The detail has a 96u coin, what a
bite gives, and a mark on the food the eat key would take next. Eat calls `collect.use_item`. In both grids the
selection stays put when the pointer crosses other tiles on its way to a detail action.

**Wardrobe.** Four arched cards, (W − 20 − 54) / 4 wide, or / 4.35 when there are more than four. Each has its
painted `ui_outfit_<id>.webp` and a 21u name (.16em). The worn one gets a badge; the selected one lifts 3u; a
locked card shakes. Wearing goes through `player.set_outfit` (a refusal shows a toast).

**Two pages outside the grimoire.** The kettle (`ui/screens/pot.gd`, [campfire](campfire.md)) and the handle of the broom
(`ui/screens/knots.gd`, with `knot_card.gd` for the knot she has just been given) are panels of their own: opened by a fire,
closed with Esc or B, played with keys, pad and mouse alike.

**Settings tab.** Reuses the embedded settings form when returning to the tab. While a key capture runs, every key goes
to it.

**Gaps.**
- The baked map is a still picture of the world at bake time: the trial lake and other changes made in play are not
  on it, and the bake has to be re-run after terrain edits. The fallback painter still reads the live world (call
  `map.gd` `repaint()` when it changes).
- With two episodes open, the second stamp row sits partly below the fold of the side panel. It scrolls, as on the
  web.

## Still missing

- **Language.** There is one locale (zh-CN), so the settings have no language row. Bound labels already re-read on
  `relabel()`.
- **Settings persistence.** Settings and key bindings live in memory (`ui.settings.data`) until a save system
  stores them.
- **Touch.** The touch layout (web `.touch`, compact HUD) is not ported. This is a desktop client.
- **Credits.** The borrowed-work section of the roll needs a client asset manifest (`data/credits.json`, web
  manifest shape); without one the section is skipped.
- **Blur.** The CSS `filter: blur()` on the learn name, the ending lines and the shop backdrop is approximated with
  fades.
- **Map base.** It is a stand-in until `G.sys("world")` exposes height / veil / river / road / region fields.
- **Quitting to the title.** `G.restart()` does not exist yet; the menu reloads the scene instead.
- **Overwrite confirm.** The web has no capture of its overwrite confirm to compare against. Foes and reactions have
  no web captures either; they were checked against the web numbers only.

## Combat readability

`hud/cues.gd` draws cast arcs, hit marks, guard brackets and a direction arc around the open
reticle. The four timers are independent and clear outside play. Aim assist alone never draws a
hit mark. A red bar under the centre signals a refused cast. Ordinary slips queue after two
during combat. Urgent spell errors can still use the remaining space. Quest pins fade near the
centre during a charge or fight while compass coins, race markers and edge arrows remain.

Combat text fills the viewport and converts projected positions through the canvas transform.
Two stacks of three rows flank the foe plate. Large numbers reserve two rows and centre within
them. Merged hits extend their reservation. Overflow retires the first span due to expire so
new damage remains legible. The controller vibration toggle is independent of camera shake.

## Journal bookmark

Opening the journal directly returns to the first leaf of All. Other shortcuts retain their destination.
`ui/screens/menu/bookmark.gd` reads the current tracked step, the most recent active promise and objects
still carried. Consecutive story beats share the preceding scene's first-person entry. The key prefix is
`client.book.leaf.`. On older saves missing encounter times, data order resolves ties. A lamp in hand takes
precedence. Picking it up before meeting its owner gives a clue without her name or a task marker.

Ink sketches use the menu canvas. The two optional buttons pan the existing chart to live targets without
replacing the player's pin. The opening flight keeps its bearing until the stone arch is discovered. The
bookmark is outside quest totals, filters and completion. `test_bookmark.gd` reads each step of the three
chapters, round-trips the save and checks the chart focus. Also run `test_touch.gd` in Android preview.

## Field chart

[Island routes and chart controls](wayfinding.md) describes the height contours, ink trails, sighting emblems, cursor zoom and saved destination. The destination uses its own HUD layer and hides during a duel.

## Spell practice

Open the last camera casting row to enter the floating range. Desktops without a camera adapter
expose the keyboard range under movement. The camera is optional. With it off, use left and right
to turn and hold Space to charge. Release Space to shoot. R resets practice and Esc returns to
the same settings page. On touch devices the range is also available without camera access.
Tap a target to fire, or hold and release to charge. A mouse can do the same with gestures off.
Loss of focus or a cancelled contact cancels a hold.

`hand_range.gd` runs above settings in the modal stack. `hand_stage.gd` owns a separate 3D world,
a stationary copy of the active outfit, a camera and nine bearings across a 72° arc. Five disks
rise in a staggered opening. Hits immediately remove a disk from aiming and scoring, clear its
lock and scatter fourteen reusable fragments. Fingertip acquisition considers the surrounding
sigil out to 1.82 disk radii before the usual near-miss padding. Target ranking, direct selection,
unlock and hit scoring still use the solid disk. Switching from a charged fist to a sustained V
discards the charge before the first normal shot. A new disk rises after 0.78–0.94 seconds, using
another bearing when one is clear. Shots belong to the generation visible on release. The
backdrop renders once per viewport size, with a separate pass for stars and meteors.
The player stays at the original location. Practice never invokes live spell dispatch, changes
mana, writes a score to the save or advances a quest. The guide moves to the lower right.

The range wheel lets the player try all eight elements, including those still locked in the story.
Its private selection changes the practice particles and casting pose. It emits no gameplay wheel
events and leaves world time alone. The projected radius of each floating disk feeds the same
[assistance rules](combat.md#read) as live enemies. Point at a disk to hold its azimuth, point at another
to switch, or lower and point at the same disk again to release. Manual turns also clear the lock.

When aiming freely, only height is assisted. Each release projects the chosen heading onto the nearest target plane.
The projectile travels at 39 units per second and checks the moving disk on arrival. A centre hit
scores 100 and an outer hit scores 50. A 0.9 s charge extends the valid radius by 25% and adds 40.
Successive hits add 5 per step up to a 50-point bonus. Misses break the chain. Hold a V to repeat
every 340 ms. See `tests/test_handcast.gd` for score, suspension and isolation checks.
