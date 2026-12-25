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
| `MvBox.new(skin, overrides)`, skins `paper` `paper_flat` `leaf` (a page as large as the window, its cut edge outside) `scrap` (torn all round) `strip` (torn at both ends) `entry` (cut at the left, torn off at the right: the title's menu) `slip` `tracker` `choice` `choice_sel` `tab` `parch_pill` `glass_chip` (small paper chip) `status` `coin` `medallion` (rounds of paper) `cover` `night` `plate` `keycap` `medal_key` `orb` (washes) `seal` `rod` `row_sel` `opt_on` | `ui/theme/mv_skin.gd` |
| shader parameters by hand: `edge` (how rough the cut is) `torn` (left, top, right, bottom) `wash` 0…1 + `wash_rim` (pigment pooled at the edge) `hand` (wobble of rings) `rule` + `rule_c` (pen frame) `pic` (a painting as the fill) | `ui/theme/mv_box.gdshader` |
| `D_.pen` line, `D_.stroke` line through points, `D_.sketch` a pen drawing through points (bends with them, breaks off at sharp turns), `D_.arc`, `D_.loop` a ring drawn round something in one go, `D_.hline` rule, `D_.pen_frame`, `D_.swash` flat brush stroke, `D_.lay` one stroke of any length whose two ends keep their shape, `D_.brush` a broad dry stroke pulled from left to right (`k` = how far it has come), `D_.dab` round dab, `D_.fill` a shape filled with the brush, `D_.paint` a picture from `assets/ui/` | `ui/widgets/mv_draw.gd` |
| for what moves every frame: `HK.brush` a stroke painted up to `k`, `HK.flick` one flick without arrays; `HK.on_paper` a colour of the picture as ink | `ui/screens/hud/hk.gd` |
| `K.scrap(parent, tape)` a taped slip that grows with its text | `ui/screens/menu/kit.gd` |
| one thing in the lower right corner of a detail page, as large as the words leave room for, else hidden: `K.corner(flow, art, full, least)` any drawing, `K.vignette` a painting, `K.pressed(flow, key)` a pressed flower (the same one per key), `K.writing` quill and inkpot, `K.ghost` a glyph laid in with a wet brush (`K.wash_material`) | `ui/screens/menu/kit.gd` |
| `K.el_dab(parent, el, d, known)` an element as a dab with its sign left white, pencilled while unknown | `ui/screens/menu/kit.gd` |
| a flat pictogram as she would paint it (outline wanders, pigment pools, sepia pen): the wares in the bag | `ui/screens/menu/painted.gdshader` |
| icons: `MvArt.icon`, tinted per size. `MvArt._cuts` keeps their inner lines: in an inked sign they show the paper, in a pale one they stay dark | `ui/theme/mv_art.gd` |
| pictures: `cover`, `tape_red/green/ochre/blue`, `press_corn/lavender/fern/cosmos`, `quill`, `inkpot`, `clip`, `witch`, `compass`, `sea_*`, `mark_*`, `page_*`, `blot_<element>`; masks to tint: `stroke0…3`, `dry0…2`, `dab0…2` | `assets/ui/`, cut by `tools/ui/cut.py` |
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
  differently. The named skins are in `mv_skin.gd`. `mv_blur.gdshader` blurs the game by 3u under a modal
  (`U.backdrop_blur`). Pictograms are SVG icons rasterised per size (`mv_art.gd`): the web's in `mv_icons.json`, the
  client's own in `mv_icons_client.json`.
- **Text.** Every player-visible string comes from a locale key through `G.t` (web text converted, plus
  `data/locales_client.json` for client-only keys). Bound labels (`U.tlabel`) re-read their key on `ui.relabel()`,
  which runs after rebinding or a language change.

## Layers, modals, modes

`root` (full rect under `G.ui_root`) holds, bottom to top: `vig` (vignette, hurt), `hud` (HUD, foes, reactions,
coach, stamina, a camp's goal), `stage` (toasts, place banner, foe banner, letterbox, fade, and the
[touch controls](android.md)), `dlg` (dialogue), `wheel`, `host` (title, loading, menu, shop, ceremonies, sheets and
the pages the story opens) and `fade`.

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
  at once and emits `settings:changed`. The save system stores them in a file of their own, apart from the journey
  (`set_setting`, `write_settings` in `systems/save/save.gd`); without one they live in memory.

## Dialogue (`ui/screens/dialogue.gd`)

Behaves like `src/ui/dialogue.js`. `say(who, text_key, opts)` and `line({name, text, choices, portrait, narration})` are
awaitable. They return the choice index, or -1 for a plain line.

- **Page.** A sheet of paper 820u wide, at least 142u tall, 38u from the bottom; it rises 14u as it comes. The portrait
  (`ui_portrait_<who>.webp`, 122×148u) is pasted in with a rim of paper, 32u from the side. `side: "right"` puts it at
  the other end and the answers at the left edge. The name (`story.name.<who>`) is pale on a stroke of indigo that lies
  16u over the top edge. The text is 20u.
- **Typing.** 34 characters a second (`ui.layout.typeSpeed`), with a .13 s pause after each of `ui.layout.pauseChars`.
- **Narration.** No name, no portrait: centred text on faint pencil lines, under a short pen rule with a crimson star.
- **Keys.** The first confirm (Space / Enter / E / click) completes the line; the second one advances. A crimson star
  bobs at the bottom right when the line is done. A click inside the page consumes its confirm edge once.
  When choices are up, clicking outside the replies leaves the choice pending.
- **Choices.** Opaque slips of paper (`choice` / `choice_sel`), 300 to 540u wide, each with its number in a pen ring; the
  chosen one is washed in ochre, its ring and number crimson. Their right edge is at 50% + 410u, the lowest ends 200u
  above the bottom (22u above a taller page), and they come in staggered by .06 s. Pick with ↑ ↓ + confirm, digits
  1–9 or the mouse.
- **Found pages.** `leaf` in opts lays a letter or a torn page beside the line (`ui/widgets/story_leaf.gd`).
- **Mode.** A conversation sets `G.mode` to "talk" and restores "play" when it ends.

## Panels: settings, controls, sheets, confirm (`ui/screens/panels.gd`, `panels/*.gd`)

Behave like `src/ui/panels.js`.

- **Settings form.** A fixed section index beside a scrolling page with 48u rows. Choose sound,
  view, picture (quality from `data/quality.json` with its note, look, display, vsync, shake, cinematic, hints),
  keys (every rebindable action plus reset), movement (sprint hold / toggle), camera casting on supported
  desktops and trackpad. Touchscreen builds omit both desktop gesture sections. Android replaces the
  keyboard groups with screen controls. The chosen section is washed in ochre and underlined in crimson, the chosen row
  has a brush stroke of ochre along its line and a small star, the chosen option of a row is ringed with the pen. A
  short page has her road in watercolour at its foot.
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
    capture: the key becomes an empty cap ringed in crimson.
  - The capture swallows the next key; Esc cancels it. Mouse buttons count only after .25 s, so the click that
    started the capture does not end it. A key that is taken asks through the confirm box (`ui.settings.keyTaken*`).
  - The pause grimoire embeds the same form (`embed_settings(host)`, `settings_input()`).
- **Controls table.** Four groups (move, fight, spell, misc) in two columns between pen rules. Live keycaps sit
  right-aligned in 132u with "/" between alternatives, so rebound keys show. Gamepad input swaps in button and stick
  hints. On touch, three groups of 39u rows fit the full guide, including the journal tap and look gesture.
- **Sheet.** `open_sheet("settings" | "controls")`, awaitable. A sheet of `paper` 1000u wide, at most 640u tall, under a
  radial veil (rgba(10,14,32,.42) → rgba(4,6,16,.8)) and the backdrop blur. It has a 30u seal, a 26u title over a pen
  rule, a close cross, the body, and a footer with the hint line and a back button. It fades in over .24 s, scales
  from .985 and settles 8u.
- **Confirm.** `confirm({title, text, yes, no, seal})` → bool. 520u of `paper` with the seal on its top edge; the safe
  answer is preselected.

## Title (`ui/screens/title.gd`)

Behaves like the web title screen (`src/ui/title.js`).

- **Backdrop.** A picture of the game itself covers the screen (60% / 45%) under two indigo washes, one from the left and
  one along the foot, and drifts 2.8 % nearer in 30 s, as slowly back, and so on. `ui/theme/mv_stills.gd` picks it by the
  hour at which the stored journey stands: `dawn` (4.8–8.6 h, the covered bridge at sunrise, also where no journey is
  stored), `day` (the cliffs of the blossom coast), `dusk` (16.6–19.4 h, the roofs of the City of Magic) and `night` (the
  northern lights over the ice). While the world still loads, it comes up on the paper of the loading page in .7 s. The
  four are captures of the running game: the views stand in `tools/look/title.json`, `slot gpu -- tools/look/title.sh`
  takes them (2560×1440, `.tmp/title/`), `tools/look/title.sh pack` writes `assets/title/*.webp`. Take them again when
  the land or her looks change.
- **Name.** 96u, pale with an indigo shadow. Above it a painted compass on a round of paper, under it a 430u pen rule and
  the tagline.
- **Menu.** Continue (with the save's place and play time), new journey, settings, controls: slips of paper (`entry`), at
  least 358×53u, each torn off at another length, with ink text and crimson icons. The chosen one slides out 10u, washed
  in ochre and underlined in crimson. The save caption shares the continue button's click area.
- **Footer and status.** The key hint line, the version with its edition (`client.title.edition`, `web.edition`,
  `android.title`), and the load line while the world streams in: the step over a 300u pencil line that is gone over in
  ochre. Until the world is ready only the ink of continue and new is pale. A pick made before that shows
  `client.title.queued`, 45 s without progress `client.title.stalled`.
- **API.** `show_title({has_save, save_info, ready})` returns "continue" | "new". It queues the pick until the world
  is ready (`set_ready()` / the `ready` signal). "New" over a save asks first (overwrite confirm with the 了 seal).
  The title fades out .55 s into a #07060e fade and emits `title_chosen`. In the browser and on Android it stays up with
  `client.title.entering` until `journey_ready()`.

## Loading (`ui/screens/loading.gd`)

One page of the sketchbook fills the window (`leaf`): the title 84u in ink, a pen rule, and the road ahead as 34 pencil
dashes from a cottage to a far tower. What has loaded is inked in crimson, and she flies on her broom at the end of it
(easing .25 s). Three sights on the way take their colour as she passes: a grove at .24, an arch at .50, a mill at .76.
Under the road stands the current step (`core.boot.*`); while bytes come in, the line reads `core.boot.bytes`
("38.4 / 83.0 MB") or `core.boot.retry`. All of it stands on a 1280×720 stage scaled to the window, because
`first_paint()` shows the page before ui has set the scale. Under the title screen only the paper stays. It fades out
over .8 s. `boot_progress({frac, text, got, total, retry})`, `show_loading(on)`.

## Coach card (`ui/screens/coach.gd`)

Behaves like `src/ui/coach.js`. One lesson at a time on a `slip` of paper, torn off at the right and crimson down its left
side, max 560u, centred 66u from the bottom on desktop. Ambient conversations set `subtitle` for a 16u
name and 18u line (18u and 21u on touch). On handhelds, the caption sits 25u above the bottom.
The layout reserves the joystick and the leftmost active lower button with its current radius,
including changes in control size and the extra actions while moving a craft part. It reflows
an existing message only on a change of that space. The interaction prompt asks for the same band
(`touch.prompt_band()`) and centres itself between the stick and the lowest button beside it, so a
long prompt never runs under a thumb button. See `tests/test_touch.gd`.

- **Content.** The speaker's name in crimson (display 700 12u), then the line (13.5u). Under it the task (15u) follows an
  ochre ✦, which turns into a green ✓ (#6a7d3a) when done. "n / of" sits in the corner, and the line keeps clear of it.
  `rhythm` adds a line of eight beats (`coach_beat.gd`).
- **When.** Shown only in play. It fades over .35 s. Ordinary travel lessons yield during a fight,
  lock, cast or guard and return after a quiet interval. Survival and immediate elemental help can use
  `compact` for a short task at the foot of the screen with no interaction prompt.
- **API.** `coach({who, line, task, n, of, dur})` shows it; `coach({done: true, hold})` ticks it off; `coach({})`
  hides it.

## Stage effects (`ui/screens/stage.gd`)

Toasts, place banner, foe banner, letterbox, fade, hurt vignette and saved mark.

- **Toasts.** Slips of paper at the left, at most 4 with the rest queued. Each has an optional 28u ink stamp that lands at
  −10°; it slides in .38 s and out .32 s. A toast that wraps grows its slip.
  Combat limits visibility to two slips. `urgent` replaces the last refusal, refreshing matching
  feedback in place. `reading` defers longer grant and discovery messages until .68 s of quiet play.
  Read one at a time in arrival order, pausing the timer on any interruption. A new game clears all queues.
- **Place card.** `banner(title, sub, opts)`, 4.6 s at 13 % of the height: 54u pale letters on a soft indigo wash and a pen
  rule drawn outwards from a star. `seal` presses the region's name in crimson beside it. A country she comes to
  for the first time ([the passport](travel_notes.md#passport), event `country:enter`) has its card with the episode over
  the name (`episode`) and its own stamp on a scrap of paper beside it (`country`: its row in `data/gen/episodes.json`).
  A card asked for while somebody speaks waits for the end of the talk, and one that is up fades as a talk begins: none
  lies over a face (`{"now": true}` shows it all the same).
- **Foe banner.** The same call with `foe: true`, 4.4 s at 17 %: the name 44u in white (`epithet` before it) on one broad
  crimson stroke that the brush pulls from left to right, `sub` on a strip of paper below.
- **Screen effects.** `fade(alpha, dur, color)`, `dip(on)` (dark in .35 s, back in .6 s), `letterbox(on)`, `hurt(k)`,
  `saved()`.

## API

All calls go through `G.sys("ui")` and are safe when the systems they read are absent.

| call | what |
|---|---|
| `toast(text, {icon, color, dur, urgent, reading})` | a slip at the left (stage) |
| `banner(title, sub, {foe, epithet, country, episode, seal})` / `card_on` | place card, or the foe banner with `foe: true`; true while one is up |
| `prompt(text)` / `prompt_action(action, verb_key, args)` | the interact prompt; "" hides; the action's live key label |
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

Shots go to `.tmp/shots/<prefix><scene>.png`. Before each scene the gallery calls `ui.rebuild()` and then waits 1.2 s
(`SETTLE` has the exceptions). macOS marks the parked 1×1 window occluded within a few frames, and Godot then stops
drawing (process frames go on, but `frame_post_draw` never fires again). So the batch drives
`RenderingServer.force_draw` itself, about 60 times a second while a scene settles and once more right before the
capture.

Scenes (`--ui-gallery=list` prints them): title, title-day, title-dusk, title-night, loading, hud, hud-boss, hud-duel,
hud-struggle, wheel, dialogue, dialogue-right, choices, narration, toasts, place, foe-banner, fade, menu, map, map-region,
map-town, map-late, journal, notes, wilds, spells, items, wardrobe, settings, reactions, controls, sheet-settings, rebind,
confirm, coach, learn, ending, credits, shop, shop-empty, foes, pot, knots, board, board-wrong, calendar, calendar-long,
newspaper.

## Tests

`tests/test_ui.gd` (about a hundred checks):

- the stretch and the screens;
- the faces: they hold every character of the game's text, and headings are darker than text;
- key caps as wide as their word;
- InputMap actions and web code round trips;
- every API call with the world systems absent;
- slips, combat marks and callouts in a fight;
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

Behaviour and timing follow the web `src/ui/hud.js`, `stamina.js` and `wheel.js`. All three are HUD-layer screens: ui.gd
calls `update(rdt)` every frame. Nodes are built once in `setup()`. Per frame the code reads ui.model and writes a value
only when it changed (a rounded number, a 1/20 step of a fade). Redraws happen only when the drawn value changes, and
nothing walks the tree. Property-name lists for `ui.model.prop` are consts, so no arrays are allocated per frame.
Transitions run on the real clock with `HK.tw` (linear `move_toward`), `HK.ease_back` (overshoot) and `HK.pulse`.
`hud/hk.gd` also places labels on their baseline: `HK.place` uses the font ascent and descent plus half-leading.

**Layout.** `hud.gd` owns the layout, the API, visibility and the idle timers. The pieces live in `ui/screens/hud/`:
`crest.gd` (life, mana, statuses) · `compass.gd` · `pins.gd` (world markers) · `aim.gd` (crosshair, charge ring, lock-on) ·
`bars.gd` (boss/duel/shade bar, 对波 struggle) · `dial.gd` (spell dial, food and bird chips) · `cues.gd` (combat marks round
the crosshair). The prompt, tracker, purse and hints live in hud.gd itself, a camp's goal in `ui/screens/goal.gd`.
Everything is anchored to the edges, so a wide window (size > 1280×720) keeps the corners in the corners.

**Visibility.** The whole HUD shows in play, talk and cutscene and fades in or out over .35 s. Outside play, the "cg"
group fades out over .3 s: crest, compass, purse, pins, crosshair, lock-on, hints and dial. The boss bar, objective card,
struggle and prompt stay. In a talk and under the letterbox (`stage.letterboxed`) the objective steps aside. While
the wheel is open, the crosshair, pins and prompt hide (.15 s). Marker names yield (.4 s) while stage's place card is
up (`stage.ban_t >= 0`). Idle timers:
- the crest rests after 4 s whole and out of a fight
- hints rest after 12 s (opacity .64) and disappear under the spell wheel
- the objective card folds after 14 s, or after 2.5 s in a fight; `keep_open` in the tracker's data prevents it
- the dial rests after 9 s without a swap, a charge or a fight (opacity .62 over .8 s)

**Crest (`crest.gd`).** At (22,16), a 96u round of paper with the night sky in its middle.
- Strokes: from .75π over 1.5π, each over a thin pencil line. Life is crimson, r 40, 6.6u wide; under 30 % it brightens
  and pulses (.7 s), and so does its number. Mana is blue, r 32, 4.8u. What was just lost stays a moment as a pale wash
  that catches up at max(.05, gap × 1.6)/s, in steps of 1/400.
- Sky: indigo, with the moon and her on the broom. A shade slides over the moon with the Veil: offset (1 − veil)·(27, −11).
- Numbers: on a strip of paper that comes out from under the crest, from x 104. Life 22u in ink with "/ max" 13u, mana 17u
  behind a dab of blue. The strip does not change its length with every digit.
- Chips in the row below, popping in over .25 s: a status (`status` skin, its rim in the element's wash, a 13u icon,
  core.status.* 12u), a brew (a ring that runs out) and a [knot](knots.md) at work (its cord, its name and a line as long
  as the time left).
- Rest: opacity .72, and the numbers fade and slide −6u over .6 s; not while a knot is at work.

**Compass (`compass.gd`).** A 476×40 strip of paper torn at both ends, at the top centre, with a 400u window.
- Scale: 2.4u per degree, ticks every 5° and 15°, a star every 45°, the letters ui.compass.n/e/s/w 17u with north in
  crimson. The outer 10 % fade in a shader. It is drawn once, from −90° to 450°, and then only moved.
- A pen mark stands over the middle. Heading: atan2(fwd.x, −fwd.z) of the camera, the same as three.js.
- Marker coins sit below the scale and yield to the boss bar. Coins closer than 22u share a bearing,
  prioritising a focused objective and then tracked markers. Clamp to ±78° with alpha .5 at the edge.

**Pins (`pins.gd`).** `set_markers(list, layer)` replaces one layer ("main" quests, "race" rings …).
- Entries: {id, pos (Vector3), kind, name, color, track, range, icon}. Missing ids get "layer:i".
- Each pin: a 30u round of paper with the rim and the 17u sign in its kind's ink, a quest's in crimson; a boss is painted
  over in crimson with a pale sign. The name 16u above and the steps 12.5u below are pale with a dark edge. Steps use
  ui.hud.dist, rounded to tens past 100 and refreshed every 8 frames. A quest's name hides within 21 m.
- Kinds use the web KIND_ICON / KIND_COLOR tables; a colour given by a system goes through `HK.on_paper`.
- Reuse the occupied positions each frame. Move overlapping off-screen arrows along the edge without changing
  the arrow angle. A world marker stays attached to its point and yields when a higher-priority marker covers it.
- Tracked pins (quest | boss | track) stay on screen:
  - Off screen: clamped inside the frame (|nx| < .9, −.72 < ny < .82) with a paper arrow 48u out.
  - Behind the camera: projected from the view direction, pushed below the centre.
- `aim_pin` marks something small to be hit: within 23 m the pin turns into four pen strokes pointing at it.
- Other pins show within `range` (70 m) and only while in view. All hide under 2.5 m; quest pins hide in a duel.
  Within 46u of the screen centre they dim to .4.
- A pin that would land on the objective card drops to 22u under it and hides its name.

**Crosshair, charge, lock-on (`aim.gd`).**
- Cross: a dot and four 6u touches of the pen, white over ink. When the aim is on a target (player.aim.target) they
  turn #ff7d62 and move 3u in (.12 s).
- Charge ring: r 23.76, 2.6u, from the top in the selected element's colour over ink. At full it pulses (.5 s). A shared
  key held down fills it in the colour of its second art.
- Lock-on (combat.lock_target / lockTarget):
  - Four warm red corners, 56u, turning TAU/7 per s, a star above and the target's life as a crimson stroke on a 54u
    strip of paper below. A sparring teacher has only a mark and the star.
  - Out of sight (`lock_obscured`): the corners turn faint, with an ochre ring struck through.
  - Anchor: projected at height·.55 over the target's pos.
  - Scale: clamp(radius·2.4·h / (depth·1.15·56), .7, 2.6).

**Boss / duel / shade bar and 对波 (`bars.gd`).**
- `boss_bar({name, sub, hp, max, kind, element|color})`. 500u wide at top 62, sliding in −8u over .4 s. The name (21u) and
  the sub line (12.5u) stand together on a strip of paper, at least 210u wide.
- Life is one loaded brush stroke in a 452×11u trough ruled with the pen, an ink diamond at each end: crimson for a boss,
  the element's wash in a duel, violet for a shade. What was lost trails as a pale wash (steps of 1/500). Ticks every
  tenth, a shiver under 10 % (.12 s steps), no numbers. `boss_on` is true while the bar shows.
- `struggle({value})`, at 61 % of the height: the title ui.hud.struggle 16u on a strip of paper, and a 464×13u trough
  with hers in ochre from the left against theirs in violet, damped at 14/s. Ticks every eighth plus a long centre line.
- Where the two meet: a white spark flickering .14 s and a star turning 90°/.9 s. A crack blinks there (.13 s) when
  her share is under 20 % or over 82 % (losing: the trough reddens and shivers).
- Mash hint: ui.hud.struggleHint with the attack key on a paper cap, sinking every .18 s.

**Spell dial (`dial.gd`).** Anchored by its bottom-right corner at (right 30u, bottom 24u).
- Middle: a 104u round of paper with the selected element as a 76u wash (`blot_<element>`) and its sign 40u in ink; both
  pale when out of mana. After a cast the wash is painted afresh, clockwise from the top, as long as the cooldown runs.
- Gauge: r 45.5, a 5u ochre stroke over a pencil ring. When it is full and kinkan is known it pulses (1.1 s), the badge
  turns ochre, and 「按住 G 聚光」 bobs above the coins.
- Coins: eight 22u rounds of paper on an arc from 162° over 124°, r 66. Unknown: a faint dot ×.36; known: 1; selected: 1.2,
  washed in its colour with an ink rim (.25 s).
- Swap: from scale .75, rotation −25° over .3 s.
- Caption: display 700 15u, pale with a dark edge, and the mana cost, or ui.hud.locked / ui.hud.noSpell dimmed.
- Food chip: a small paper chip left of the dial with the food the eat key would take now, its number and the key.
  Another food hops in.
- Bird chip: above it once she has the paper birds. An ochre ring runs down while they are out, then a pencil one while
  they rest.
- Slot data: `spell_slots()` is re-read every 12 frames, `vitals()` every frame.

**Prompt, tracker, purse, hints (hud.gd).**
- Prompt: `prompt("E  调查")`. Text matching `^(\S{1,6})\s{2,}(.+)$` splits into the key on a 32u dab of indigo and the
  text (15.5u ink) on a strip of paper. Placed at bottom 150u; it fades and rises 8u over .18 s. "" hides it.
- Tracker: `set_tracker({title, objective, progress})`, where progress is "a/b" | 0..1 | {n, max}.
  - A sheet of paper 310u wide at y 58, 22u from the right edge (123u on touch): a crimson star, the title 17u, the text
    16u, and the progress as an ochre stroke along a pencil line. The journal key reflects the live binding.
  - The card slides in 12u over .4 s. A changed objective draws an ochre wash under the title, which dries. It folds to
    the title in .5 s. Pins avoid its bounds. A tap inside the card opens the journal. Drags past 14u retain camera
    control.
- Purse: a 28u paper chip at the top right, the stardust sign on a dab of ochre, the number counting up, a 1.16 bump.
- Hints: 15u ink on a torn scrap at the bottom left, in two columns for four or more actions. Hints
  follow settings "hints" and the abilities the player has. There is also a ride chip (broom | wings + ui.hud.broom |
  glide). Key labels come from `ui.input.key_label` and are rebuilt in `relabel()`.

**Goal line (`goal.gd`).** What the camp in front of her is about (`combat.goals.line()`), on a strip of paper under the
compass: a dab of its colour, a few words, and a ring per part that is painted in when the part is done, or one stroke
along a pencil line for what fills steadily. It goes with the fight.

**Stamina ring (`stamina.gd`).**
- Look: 12 petals (40 → 34u) in ochre with a line of ink, turning crimson when winded (.3 s). Under 22 % (not winded)
  they pulse .5 s.
- Fill: petals fill in order; the last one shows the remaining fraction in 1/20 steps.
- Shown while frac < .999, show or draining; hides .9 s after full (.35 s fade). Hidden while not in play, dead or
  talking.
- Position: the player's shoulder (pos + 1.45 m, + .6 m swimming) projected, then 46u right.

**Spell wheel (`wheel.gd`).** Hold `wheel` (Tab) to open.
- Look:
  - A 512u round sheet of paper with pen ticks and rays, over a soft indigo veil. It opens from ×.86 and −10° (.26 s
    overshoot) and is smaller in a low window.
  - Slots: eight 78u rounds at r 182, each a wash of its element with the sign in ink, the number key and the name.
    Magic she lacks is a pencil circle with a pale sign and a lock. The one pointed at grows ×1.18 in .14 s, its wash
    full, its sign pale, a crimson pen ring round it; the equipped one has a ring of ink.
  - Middle: a crimson hand, the name 30u, and the forms with mana costs (or the locked text).
  - Hints follow the active device. With the D-pad held left, the right stick controls the hand and camera
    look pauses. B or Esc cancels and waits for release before reopening.
- Picking:
  - Mouse motion moves a virtual stick. When the mouse is captured, relative motion is integrated with a limit of
    150; otherwise the mouse is read from the centre.
  - Hover by angle once |v| > 34. Keys el1–el8 pick directly.
  - Releasing the key commits: `G.sys("spells").select(id)` when it exists, else the sample/state. It always emits
    G.emit("spell:select", {id}).
  - Events: wheel:open and wheel:close. Sfx: ui_open, ui_move, ui_select, ui_error.
- Slow motion: `Engine.time_scale` is .12 while it is open and 1 after, also when the UI is rebuilt under it
  (`_exit_tree`). The wheel keeps its own real clock (`Time.get_ticks_usec`). G.mode stays "play"; `ui.wheel_open` is
  true while it is up.

**Projection.** `Camera3D.unproject_position` returns coordinates in the viewport's visible rect, not in the UI's canvas
units. In a normal window the two are the same. In the off-screen capture harness (`--offscreen --size=WxH`) the visible
rect is the capture size while the HUD stays 1280×720. So pins, the lock-on and the stamina ring always normalise by
`get_viewport().get_visible_rect().size` and scale to the HUD Control's `size`. `hud.gallery("hud")` rewrites
`.tmp/ui/hud/xcheck.txt` with both on every run.

**Gallery.** `hud.gallery(scene)` stages "hud" (five markers, the interact prompt, a wet status), "hud-boss" (life 30, a
cooldown, boss bar, lock-on), "hud-duel" (wind charging .72, full gauge, duel bar, hot crosshair, lock-on) and
"hud-struggle" (shade bar, struggle .58) on ui.model.sample, with the Camera3D "HudGalleryCam" at (0,1.6,0), fov 70, when
the viewport has no camera.
`wheel.gallery("wheel")` opens the wheel held, with the stick on slot 2 (水).

### Combat overlays and ceremonies (ui/screens/foes.gd, reactions.gd, ceremony.gd, shop.gd)

Behaviour and timing follow the web `src/ui/foes.js`, `reactions.js` (its notes page is the menu's), `ceremony.js` and
`shop.js`. Nodes are built once (plates, callouts, status marks) or once per opening (ceremony, shop); the per-frame paths
only move nodes and set the values that changed. Animations are evaluated on the real clock with cubic-bezier curves
(`foes.gd` `bez` / `tw` / `kf` / `pulse`, shared by the other three). Lettering over the picture (`FX.gouache`) is white
body colour with an ink edge, a little tilted.

**Foe plates (`foes.gd`, HUD layer, `update(rdt)`).** Up to 6 engaged foes from `G.sys("combat")`: not dead, dormant,
hidden, `def.noBar` or a boss; aggro, hit in the last 4 s (`lastHitT` against combat `time`) or the lock target; within
48 m of the player; nearest first, the lock target before all. Each plate is 124u wide, anchored 1.05 m over the head
(`height + 1.05`), projected with the viewport's Camera3D (`unproject_position`, converted to canvas units; behind
the camera or past ±1.1 NDC → hidden; no camera → no plates), bottom-centred on that point and scaled
`clamp(1.25 − depth/60, .72, 1.1)` in 1/20 steps. From top to bottom:
- the name, 11u ink on a torn strip of paper (elite: an ochre strip with a crimson wax seal; lock target: crimson letters);
- life, a crimson stroke in a 112×8u trough ruled with the pen, orange and pulsing .8 s when rallied; what was lost trails
  as a wash that catches up at max(.05, gap × 1.6)/s;
- the stance, a 4u ochre stroke growing from the middle as it wears, pulsing past 80 % (.3 s) and while staggered
  (.35 s), fading in/out .25 s;
- the ward, its element's sign on a round of paper before a trough with quarter ticks, filled in the element's wash
  (`T.EL_WASH`). Under a quarter it flickers (.13 s steps); broken it shows its regrowth at .35 opacity;
- slips of paper: 破绽 while `exposedT > 0` (crimson, pulsing .5 s), up to two affixes (the first is in the name unless the
  foe is named), and 「要用X才破得开」 in the counter's colour.

Field names: the web's camelCase or their snake_case twins (`max_hp`, `last_hit_t`, `poise_max`, `stun_t`,
`_poise_lock_t`, `exposed_t`, `lock_target`, `ward.down_t`); dictionaries or objects; `pos` (Vector3) or a Node3D's
global position. The counter element: `combat.counter_of(el)` if it exists, else the web table
(`data/gen/combat.wards.json` COUNTER). Lift over floating labels: only when an fx system has
`text_top(e)` / `text_px(top, depth, focal)`; `lift_for(owner)` gives reactions.gd the same lift.

**Combo meter.** `combat.combo` {count, t, rank, rank_name(r)}: shown while count ≥ 3 and t < 3 (opacity .35 s), at
right 34u, top 46 %, tilted −5°: the count 50u, 连击 15u beside its foot, and the rank word 25u on a dry crimson stroke
(`combat.combo.ranks` when the combo has no rank_name), popping from 1.7× on rank-ups (.5 s, overshoot curve).

**Reactions (`reactions.gd`, HUD layer).** `element:combo` {id, pos, team: "player", mult, big, quiet} opens one of 7
callouts (the same reaction within 6 m and 0.9 s bumps the live one): the name in white (21u; fusions 30u with their kind
above) on a brush stroke that runs from one element's colour into the other's, the two signs on dabs of paper, ×mult
(> 1.01). Eight candidate positions around the projected effect keep the
player, HUD edges and other combinations clear. Retain the previous lane across small movements.
The callout plays rx-pop: 1.6 s (2.3 s big), in from .55× to 1.14× by 10 % while the stroke runs out, settles by 20 %,
rises to −90 % and fades after 72 %. Hidden beyond 70 m. Status marks: up to 10 foes within 40 m
(`G.sys("elements").active`, not hers), up to 4 marks each: a 22u round of paper with the status sign and a ring in the
element's wash draining clockwise from the top (t / full: burning 6 s, wet 12, frozen 6, shocked 1.4, muddy 5, chilled 4;
colours and icons from `data/gen/ui.reactions.json`), frozen over a pale dab, chilled dimmed; under the plate (+3u), scaled
`clamp(18/d, .62, 1.15)`. Statuses: `elements.statuses_of(r)` → [{id, t}] or the reactor's own `burning` … seconds.
`element:discovered` {id, total} → toast 「元素笔记 · 新的发现」 (3.6 s, the last element's icon and wash), the first
ever adds the journal hint, sfx ui_chime .5, fx slowmo(.45, .12, .3) if present. Granted magic: every .5 s the
save's `spells` levels of the six elements are compared; each rise emits `spell:learned`; thunder learned and a first
level-2 spell also have a toast 3.5 s later (the second 5 s when both come); an old save past Fran's last lesson gets the
oldSave toast once (`flags.elementsKit`). Shown in play and cutscene only; `game:start` and the title clear the callouts.

**Learn ceremony (`ceremony.learn_spell(o)`, host layer, awaitable, queued).** {id, name, desc, element, icon}; an id
that is not an element is an art (its own glyph and the 习得本事 kicker; tinted by its element unless sun). Menu mode
while up; `ceremony_active` counts reveals. Timeline (s): an indigo wash over the picture .45 · on a 320u round of paper
the element's wash spreads from .25× over 1.3, from .25 on · the pen draws a double ring with 48 ticks and four crimson
stars over 1.05, from .35 on · the sign, 120u in ink, at .7 · kicker 1 · name (60u) 1.15 · one stroke of the brush in the
element's colour, 340u, pulled from the left over .8, from 1.35 on · the line (16.5u, ≤ 620u) at 2 · the 「E 收下」 hint
after 1.6, pulsing 2 s. Dismiss after 1.6 s (E / Space / Enter / Esc) or a click after 1 s; it fades .5 s, leaves menu
mode, and the heroine prays then tries the element's gesture (`player.play_action` if present). sfx learn, ui_open .8;
`sky|env.flash(col, .4)` if present.

**Ending (`ceremony.show_ending(d)`, awaitable, leaves G.mode = "ending").** {lines | text, title, stats (true),
credits [extra lines], vertical (ui.layout.vertical)}. The painted night of the journal's cover fills the window, fading
in over 1.4 s. Lines: the first after .6 + .9 s, the next .7 s after each; each stays 4 s + .09 s per character or until
confirm / click after 1.2 s. Vertical: every clause (`ui.layout.clauseBreak`) a column, right to left, 27u, a column
every 64.8u, 29.7u a character, punctuation in its upright form — when ≤ 6 clauses of ≤ 16 characters; else the
horizontal 24u line (900u). Then the 「终」 seal (132u, −8°) pressed from 2.4× at .9 s between two pen rules (sfx stamp +
ui_select), fading 3.6 → 4.8 s; the roll from 4.6 s: rises 42u/s (260u/s while Space / E / Enter / the mouse is held;
Esc / Enter skips) until the thanks and the seal rest at 64 % of the screen; then Space / Esc closes (1 s fade). Roll: a
painted compass on a round of paper, the title 62u, 制作 (director, home, 协作 = ui.credits.aiLines,
同行者 = ui.credits.contributorLines), 这一程 (play time, kills, and the non-zero lantern / great / tear / note / dust
counts of the save), 绘卷 (+ d.credits), the borrowed work by kind (only when `G.data("credits")` exists), 笔墨
(`client.credits.toolsLines` when present, else the web's), the thanks, the 终 seal. Sections are 640u with 70u between
them, 22u under each header.
`roll_credits({at, hold, stats, title})` opens the roll alone (menu mode unless the ending is on), at = 0..1 of it.

**Shop (`shop.open_shop(o)`, host layer, awaitable).** {title, items: [row], currency: Callable, on_buy: Callable(id)
-> bool, refresh: Callable -> [row], remark, news: Callable, currency_icon}. A row: {id, name, desc, price, icon,
owned, max, level, next, gives, left, out, out_text}. What is sold and for how much is [the shops'](wilds.md#shops)
business. A sheet of paper 940 × 570u (rises 8u, .985 → 1 over .3 s; backdrop .24 s) under an indigo signboard (56u, ≥
320u, title 25u) that hangs on a string from a nail.
- List, 430u: the ware's own picture, its name, how many she has or its levels as pen rings filled with dabs, what is
  left of today's portions, the price now (too dear → thin crimson; sold out → pencil, struck through). The chosen row
  has a brush stroke of ochre and a crimson star. The keeper's word is on a taped slip under the list.
- Detail: the picture 52u on a 92u round of paper, name 25u, the same count or levels, what a bite of it gives, the
  description, what the next level gives in numbers, price 20u + 买下 on ochre (售罄 off), the message line in crimson. Her
  satchel is painted where the page is empty, and on bare shelves (`ui.shop.empty`).
- Foot: 「手头的旅费」 + purse 20u, the key hint with paper key caps, 告辞.

↑ ↓ choose, Enter / Space / E buy, Esc leaves; hover selects, a click selects (buying by mouse = the button). A buy checks
sold out / purse, calls on_buy; true → reads the rows again (prices, levels, portions), sfx buy + ui_select, toast
「买下了 X。」, the next level is painted in, the 购 seal pressed (2.2× at −14° → 1× at −8° by 30 %, gone at .9 s).
Too poor → the line says how much is missing and the purse shakes (.4 s). A second open_shop closes the first.

**Gallery scenes.** foes (three plates: a ward, a named elite with affixes and 破绽, a mage; combo 14 · 华丽), reactions
(two plates, their marks, a reaction and a fusion callout held at 30 % of the pop, the discovery toasts), learn (fire,
held once everything is drawn; dev `--learn-el=<element or art>`, `--learn-at=<s>`), ending (show_ending({}) at 2.5 s: the
终 seal; dev `--ending-lines` shows the epilogue's first line in columns), credits (the roll held with 「同行者」 at 42 %
of the height; dev `--roll-at=0..1`), shop (three wares, the first one chosen), shop-empty (bare shelves).

### Pause grimoire (ui/screens/menu.gd + menu/*.gd)

Her journal. It behaves like `src/ui/menu.js` and its pages. `menu.gd` is the shell. `menu/kit.gd` holds the shared parts:
rows, list navigation, the list | detail split with a pencil line between the two, chapter heads, what stands in the
corner of a page, and the empty state. Each page is a Control with `setup(ui, menu)`, `show_page()`, `render()`,
`keys(inp)` and `hints()`.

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
- Sheet: 1180×660u of `cover`, the painted night sky, with a pale pen frame.
- Open: rises 8u and scales from .985 over .3 s; close fades .24 s.
- The header contains the pause seal, location, elapsed time, six 48u tabs, controls guide and close button. The open tab
  is an index tab of paper with ink text, a crimson icon and a crimson underline. Every tab shows its digit.
- Body: Rect(34, 95, 1112, 498) of `paper_flat` with a pen frame. Panes fade .25 s and rise 6u.
- Ribbon: crimson, 18×36u at right 64, top −14.
- Resume and quit sit beside 13u hints. Tab or Y focuses these buttons. Esc or B closes the menu.
- Q / E, LB / RB and scrolling over a tab turn the page. Digits 1–6 select a tab directly. M / J / B still use
  the player's actual bindings. Consume the opening press once so the following frame accepts new input.
  F1, clicking the left stick or tapping the question mark opens the controls guide over the current page.
- On the map, keyboard panning displays a centre crosshair. F places a destination and X clears it. On a
  gamepad, use X and right-stick click respectively, triggers to zoom and A to return to the player.
- Quit: asks through the confirm box, saves, fades and returns to the title (`G.restart()`, which builds every system
  afresh).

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
print; one she lacks is its outline dashed in pencil, with the name. Names are balanced over two lines.

**Journal, notes, wilds.** A 400u list beside the detail.
- List: sub-tabs with counts (the open one underlined in crimson) and filter chips (all | active | done; the chosen one
  ringed with the pen). Chapters follow `episodes.json`, active first and main first. The chosen row has a wash of ochre
  and a crimson star; what is done is struck through with the pen. Objectives have a 16u pen ring, the current one in
  crimson, a done one a brown tick.
- 路边的事 (`menu/roadside.gd`): a chapter of the [byways](byways.md) and the errands under way, after the episode that
  is under way. Its page has who asked and where, their words, what is left, what came of it, and what she drew in the
  margin (`menu/margin_sketch.gd`: a prop of the quest rendered once and put on the paper as ink). Any quest under way can
  be followed (Enter, or the button; a pin marks its row, the page opens on it); a byway can also be set aside (X),
  taken up again or left, which asks first.
- Detail: the corner of the page tells what it is (`K.corner` and its kin): the painted journal for a main quest, quill and
  inkpot for the others, a pressed flower for lore, the bookmark and the addenda. A page longer than its paper scrolls
  (`K.det_flow`, the arts and the bag too): the wheel, a finger, PgUp / PgDn or the triggers, which the menu's foot names
  while there is more to read.
- Notes: the elements of a combination are dabs of their colours, and in the corner their washes run into one another. One
  she has not found is pencil rings and a question mark, its clue on a taped scrap.
- Wilds: in the corner a painting for each region (`SIGHTS`), the face of the wind for the ring courses, a star for the
  stray stars.

**Spells.** A 440u split. A four-column grid of the 8 elements, each a 54u round of paper with its wash, two pips for the
level and a seal (21u) on the held one, then the arts in five columns, 45u in pen rings. What she has not learned is in
pencil. The chosen one has a crimson pen ring and ochre under its name. In the detail the element's character stands as a
wash in the corner, and its small and great form are notes framed with the pen. Opening the page focuses the equipped
element. A button or confirm equips another learned element through `spells.select`. Locked elements and arts are for
inspection only. The nine arts have their names under the icon; one she does not have says where to look and how far she
is, one she has shows its keys and, until she has tried it, where it is wanted ([arts](arts.md)). A third row, 绳结, has
the ten [knots](knots.md) to read; they are tied at a fire only.

**Items.** A 400u split with four columns of torn scraps, each lying a little askew with its ware painted on it (44u,
`painted.gdshader`); the chosen one is held by red tape and washed in ochre. The detail has the picture 70u on a round of
paper, what a bite gives, and a mark on the food the eat key would take next. Her satchel is painted in the corner. Eat
calls `collect.use_item`. In both grids the selection stays put when the pointer crosses other tiles on its way to a
detail action.

**Wardrobe.** Her outfits as pictures (`ui_outfit_<id>.webp`) with a white rim, each under a strip of tape, with a 21u name
(.16em). Up to five share the width of the page; more than five, or more than three on touch screens and narrow pages,
make a strip that scrolls sideways with part of the next one showing. The worn one is stamped in crimson; the selected one
is washed in ochre, framed with the pen and lifts 3u; a locked one is only a dress in pencil with a lock, and shakes.
Wearing goes through `player.set_outfit` (a refusal shows a toast).

**Pages outside the grimoire.** Sheets of their own on the `host` layer, built when they are first asked for.
- The kettle (`ui/screens/pot.gd`, [campfire](campfire.md)) is a recipe card with two rounds for what goes in; the handle
  of the broom (`ui/screens/knots.gd`, [knots](knots.md)) has a loop for each knot it can carry. Both are low sheets, opened
  by a fire, closed with Esc or B, and played with keys, pad and mouse alike.
- `knot_card.gd` shows the knot she has just been given. It takes no key and stops nothing.
- The story opens three ([story](story.md)): the thinking board (`board.gd`, clues on scraps pinned to a page), the
  calendar card (`calendar.gd`, the days in pen boxes, today ringed in crimson) and the monthly paper (`newspaper.gd`, the
  one printed thing: serif, black ink, folds).

**Settings tab.** Reuses the embedded settings form when returning to the tab. While a key capture runs, every key goes
to it.

**Gaps.**
- The baked map is a still picture of the world at bake time: the trial lake and other changes made in play are not
  on it, and the bake has to be re-run after terrain edits. The fallback painter still reads the live world (call
  `map.gd` `repaint()` when it changes).
- With two episodes open, the second stamp row sits partly below the fold of the side panel. It scrolls.

## Still missing

- **Language.** There is one locale (zh-CN), so the settings have no language row. Bound labels already re-read on
  `relabel()`.
- **Credits.** The borrowed-work section of the roll needs a client asset list (`data/credits.json`, web
  manifest shape); without one the section is skipped.

## Combat readability

`hud/cues.gd` draws round the open reticle, each mark a flick of the brush over ink: cast arcs, diagonal strokes for a hit,
brackets for guard, parry and dodge, a crescent on the side a blow came from, and two claws that close in on the side an
unseen blow will come from, as long as it winds up. The five timers are independent and clear outside play. Aim assist
alone never draws a hit mark. A bar under the centre signals a refused cast, a ring struck through a target behind cover.
Ordinary slips queue after two during combat. Urgent spell errors can still use the remaining space. Quest pins fade near
the centre during a charge or fight while compass coins, race markers and edge arrows remain.

Combat text (`systems/combat/ctext.gd`) is white lettering with an ink edge, a little tilted, on a short dry stroke in the
label's colour. It fills the viewport and converts projected positions through the canvas transform.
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
The words stand on slips of paper; five stars under the score are inked in crimson as the chain grows.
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
