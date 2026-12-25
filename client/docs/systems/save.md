# Save and the boot flow

Round 2 port of the web save (`src/core/save.js`) and boot flow (`src/core/boot.js` title → start), web main 2.1.0.

| System | Script | What |
|---|---|---|
| `save` | `systems/save/save.gd` | the journey state (web `G.state`), the settings (web `G.settings`), files, autosave, play time |
| — | `systems/save/flow.gd` | the boot flow, a child of the save system: title → new / continue → every system's `start(loaded)` → play |

`save` is the FIRST row of `systems.json`: input, audio and ui read settings in their own `setup()`.

## Files

`user://majo_no_tabitabi_episodes_save_v1.json` (the journey, the web's localStorage key) and
`user://majo_no_tabitabi_settings_v1.json` (settings). Written whole to `<file>.tmp`, then renamed; a file that came out
shorter than the text (a full disk) is not renamed. The journey before the last write stays as `<file>.bak`.
A journey file that cannot be read (empty, cut off, not a journey) does not end the journey: `peek()` takes the `.tmp`
that was to follow, else the `.bak`, sets `older`, and she is told so once she is back in play. The next write moves the
unreadable file to `<file>.broken`, never over the good copy. While nothing can be written she is told at most every
five minutes.
Nothing is written while `disabled`: headless runs, `--offscreen` captures, `--autostart`, `--nosave`
(`--save` turns writing back on for a headless run). `--save-dir=<dir>` points both files elsewhere (tests use
`user://test_save/`, `user://test_story/`, `user://test_onboarding/`; tests never touch the player's save).

## State

`default_state()` is the web `defaultState()` (from `data/gen/core.save.json`, with a built-in copy as fallback);
`default_settings()` the web `defaultSettings()` plus the desktop fields `display` ("window" | "fullscreen"),
`vsync` and `vibration` (enabled by default). A stored journey is merged with `sanitize_merge(default_state(), stored)` exactly like the web: a field of
the wrong type falls back to its default, fields a system added itself (`state.story` …) are kept as stored, nullable
fields (`selectedSpell`, `player.y`) take a string / number / null. In the tables of `ROWS` (quests, spells, inventory,
upgrades, abilities, stamps) a row of the wrong kind is left out; a quest needs its `state`, and without a `step` it is at
its first. Stored settings go through the same merge. Old saves load unchanged.

Fields the client adds beside the web's, all optional: `state.shop` (what was sold today, what other systems put on the
counters, what the pedlar has said: [shops](wilds.md#shops)) and `state.arts` (where each extra art came from and which
places have been answered: [arts](arts.md)). `state.stats.distance` and `state.stats.deaths` are counted by the player.

## API — `G.sys("save")`

- `state: Dictionary` — the journey (web `G.state`). `settings: Dictionary`.
- `started` (a journey is running: systems tick), `loaded` (it came from the save), `disabled`, `dir`, `writes`.
- `flags()`, `flag(k) -> bool`, `set_flag(k, v = true)` (emits `flag:set {name, value}`),
  `get_value(k, fallback)`, `set_value(k, v)`, `upgrade(id) -> int`, `ability(id) -> bool`,
  `add_item(id, n) -> int` (emits `inventory:changed {id, count, delta}`), `item_count(id)`.
- `write(silent = false) -> bool` — emits `save:collect` (state) first so systems stash live values (the save system
  itself collects her place, yaw, hp, mana and outfit), then `save:done` unless silent. Autosave every 45 s of play.
  The window closing mid-journey writes too. Her place is `player.rest_place()`: always firm ground or the water she
  swims in, never the air. Saved while she lies there after a lost fight, she has the health she would have got up with.
  `player.safe` = [x, y, z], the bank the water puts her back on.
- `exists()`, `peek()` (the stored journey without loading it), `save_info() -> {play_time, player: Vector3, hour}` (title),
  `reset()`, `load_save() -> bool`, `erase()`, `import_web(path) -> bool` (a web save: the JSON of `G.state`, or a
  localStorage dump `{"majo_no_tabitabi_episodes_save_v1": "<json>"}`), `restore_player()` (through `player.put`: a
  place that has become a wall, lies under the land or hangs in the air gives way to free ground near or below it).
- Settings: `setting(k, fallback)`, `set_setting(k, v)`, `write_settings()` (emits `settings:changed`), `load_settings()`.

## Boot flow (`save.flow`)

1. The title (`ui.show_title({has_save, save_info, ready: G.booted})`) comes up as soon as ui is built, while the
   world still streams in; a pick made early is carried out once `G.booted`.
2. continue → `load_save()` (sanitised; the trial lake follows `majo_trial_lake`), new → `reset()`.
3. `save.start(loaded)` (her place and vitals, the camera behind her), then `start(loaded)` (or `start()`) of every
   other system in `systems.json` order — the web's `s.start(G)`.
4. `G.mode = "play"`, event `game:start {loaded}`, signal `flow.journey_started(loaded)`.

Command line: `--continue` (straight into the save), `--autostart` / `--play` (a new journey, nothing written),
`--offscreen` (captures: a new journey unless `--title` / `--continue`), `--title` (show the title even headless),
`--import-save=<file>` (import a web save, then continue), `--ui-gallery` (no journey). Plain headless runs (the test
runner) start nothing; a test calls `await G.sys("save").flow.start_journey("new" | "continue")`.

`G.restart()` (`core/game.gd`, the menu's 回到标题) writes the journey, frees every system and reloads the main scene,
so the flow shows the title again.

## Tests

`tests/test_save.gd`: the defaults equal the web's `defaultState()` / `defaultSettings()`, the sanitize cases (wrong
types, unknown fields kept, quest progress kept, nullable fields), a write / load round trip, a web save import (a
localStorage dump, with the flooded lake), and `G.restart()` back to the title where Enter continues the journey.

## Not yet

- Phones' resume (`clear_resume()` is a no-op on the desktop).
- Cloud / multiple slots: the web has one journey; so does the client.
