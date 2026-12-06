# audio

Port of the web `G.audio` (`src/audio/audio.js`, `names.js`, `synth.js`, `director.js`; web `docs/api/audio.md`
through the ambience cleanup round). Files: `systems/audio/audio.gd` (engine), `systems/audio/director.gd` (music and
ambience director), `systems/audio/synth.gd` (procedural fallbacks), `default_bus_layout.tres`,
`tests/test_audio.gd`.

## API (other systems)

`var A = G.sys("audio")`. Cope with null, like the web's `G.audio?.`.

- **`A.sfx(name, {pos, vol = 1, pitch = 1, delay = 0})`** returns a voice or null. Use the web names unchanged
  (`"splash"`, `"player_broom_boost"`, `"cast_fire"` …). `pos` can be a `Vector3`, `{x, y, z}` or a `Node3D`. It
  returns null when the name is unknown (one warning per name, listed in `debug().missing_names`), when the name is
  cooling down, when the sound is out of range or near silent, or when the voice cap drops it. Positional sounds play
  at full volume within 4 m and fall to silence at the entry's range (60 m by default, up to 75 m).
- **`A.loop(name, {vol = 1, pos})`** returns an `AudioLoop` handle with `set_vol(v)`, `set_pos(p | null)`,
  `stop(fade = 0.4)` and `playing`. `name` is a loop entry (`fire_loop`, `beam_hum`, `swirl_loop` …) or a raw asset id
  (`amb_fire`). Unknown names return a dummy handle. The level glides to vol × entry vol × distance falloff.
- **`A.music(mood | null, {fade = 2})`** plays one of the moods `title home sun dusk night town pages flight battle
  duel boss final ending`, or a `bgm_*` id, and overrides the director. `null` fades to silence, and `"auto"` hands
  the music back to the director.
- `A.set_volumes(over = {})` re-reads master / music / sfx from `G.sys("save").setting(key, default)` and the mute
  flag. It also runs on the `settings:changed` event. `over` previews values without saving them, for example while
  a slider moves.
- `A.has(name)`, `A.names` (the resolved table), `A.preload_names([...])`, `A.stop_all()`,
  `A.set_intensity(x | null)` (tests hold the fight layer), `A.debug({meter})`, `A.meter()`.
- Mute: `G.params.mute` (any value except `0` / `false`), checked every frame. While muted, everything still runs
  with the master bus silent.

Events it listens to (the web's names, with dictionary payloads): `settings:changed`, `player:step {surface, speed}`,
`player:healed {amount}`, `player:died`, `player:respawn`, `item:collected {kind|id, pos}`, `enemy:killed {pos|enemy}`,
`spell:clash {pos, result|big}`, `physics:impact {pos, body{material, mass}, rel_speed}`, `prop:broken {type, pos}`,
`race:start`, `race:finish {aborted}`, `checkpoint`. The director also listens to `boss:start {id}`,
`boss:defeated`, `boss:phase {phase}`, `duel:start {id}`, `duel:end {won}`, `player:damaged {from}`, `enemy:hit`,
`enemy:spawned {enemy{pos}}`, `greatlantern:lit`, `spell:learned` and `quest:completed`, and to `G.mode_changed`.

The engine voices some events itself (`prop:broken`, `physics:impact`, `enemy:killed`, `item:collected`). Those sounds
wait one frame and are dropped if the emitting system already played a positional sound within 2.5 m and 0.15 s
(`debug().stats.deduped`). Systems that voice those moments themselves get no double sound.

## Inputs the director reads

All of these are optional. Missing ones read as the web's quiet defaults: day, no fight, on foot. A system that
provides one should use these names.

| reads | from | for |
|---|---|---|
| `pos` (or `global_position`), `on_broom`, `speed`, `velocity`, `hp`, `max_hp` | `G.sys("player")` | focus, flight mood, broom and wind beds, low-health intensity |
| `night` (0 day … 1 night) | `G.sys("sky")` | sun / dusk / night music and beds (see "Differences") |
| `region` or `region_at(x, z)`; `height_at`, `sea_level`, `is_water`, `river_dist`, `mountain_mask` | `G.sys("world")` | town / home moods, altitude, lake / sea / river / mountain beds, the under-water low-pass |
| `in_combat`, `enemies[] {pos, aggro, dormant, dead, named, elite, rallied, phase2}` | `G.sys("combat")` | battle / boss and the intensity layer |
| `spar {active, memory, stats{phase}}` | `G.sys("story")` | duel / final and their layers |
| `pages.sites[] {def{id, x, z, arena}}`; `state.wilds.pages[id]` | `G.sys("wilds")`, `G.sys("save")` | the pages mood |
| `is_raining_at`, `fire_count`, `is_burning_at`, `nearest_burning(pos, r)` | `G.sys("elements")` | rain and fire beds |

## How it works

**Buses** (`default_bus_layout.tres`, the same table as `BUSES` in `audio.gd`; the system builds it if the file is
missing):

```
Master  settings.master (0 when muted)          [Compressor −14 dB, 3:1, 2 ms attack, 250 ms release, +2.2 dB]
├ Music     settings.music × music duck
├ Stinger   music·0.6 + sfx·0.4                   short jingles over the ducked music
├ World     world duck                            [LowPassFilter, Q 0.5: 20 kHz, menus 900 Hz, under water 550 Hz]
│  ├ Sfx       settings.sfx
│  ├ Ambience  settings.sfx·0.85
│  └ Voice     settings.sfx                       voice_* names (the web routes them through sfx at the same level)
└ UI      settings.sfx·0.9                        never filtered
```

The defaults are master 0.8, music 0.6 and sfx 0.85. Ducking: menus lower the music to 0.45 and the world to 0.45
with the 900 Hz low-pass. Dialogue (`talk`) lowers the music to 0.72 and the world to 0.85. A stinger lowers the music
to 0.3 while it plays. With the camera under water the world bus gets a 550 Hz low-pass and × 0.8. All of these glide
with a rate of 5/s, as in the web. The project mixes at 48 kHz (`audio/driver/mix_rate`), the files' rate.

**Files.** The web ships Ogg Opus. Godot 4.7 imports only Ogg Vorbis, and every web file failed to import. So
`tools/sync-web-assets.sh` (data session) transcodes them to MP3 V0 under `assets/web/audio/{music,ambience,sfx}/<id>.mp3`
and writes the loop points into the `.import` files: music loops from the web `MUSIC_LOOP` start (a hot layer uses its
track's), ambience from 0. Measured in Godot (decoded offline with `AudioStreamPlayback.mix_audio`, against the same
audio imported as PCM):

| format | SNR | SNR in quiet passages | note |
|---|---|---|---|
| MP3 (LAME) | 36.8 dB | 50.1 dB | gapless (Godot reads the LAME delay/padding tag; length exact), loop seam as exact as PCM |
| WAV + QOA | 36.3 dB | 46.3 dB | unshaped noise, 5× the source size on disk |
| ffmpeg's built-in Vorbis | 23.4 dB | 22.4 dB | rejected (libvorbis is not in Homebrew ffmpeg) |

Streams are loaded on a worker thread (`ResourceLoader.load_threaded_request`). MP3 stays compressed in memory, at
about 2–4 MB per track. At most 6 music streams stay loaded; sound effects stay loaded once used. The common effects,
plus the stingers and fanfares (so a busy disk never drops one as late), are preloaded 1.5 s after start.

**Name table.** The table is `data/gen/audio.names.json` (converted from web `names.js` by `tools/convert-data.mjs`).
It has 217 names, and the web's alias rules apply: an alias shares its target's cooldown key and can override fields.
Each entry has a volume, pitch jitter, rate, per-name voice cap (`poly`), cooldown, range, bus, priority and optional
layered `also` sounds. Every asset id resolves to a file, and every synced file is used (the test checks both ways).

**One-shots.** There is a pool of 40 `AudioStreamPlayer` and 40 `AudioStreamPlayer3D`, with a global cap of 40
voices. At a name's cap its oldest voice is stolen. At the global cap the oldest voice of equal or lower priority is
stolen, with a 30 ms fade. Files are picked at random, never the same one twice in a row. Delays are supported. A
sound whose stream is still loading starts only within 0.25 s of its call; after that it is counted late and dropped.
Positional sounds play on the 3D pool with `ATTENUATION_DISABLED`: the web falloff curve k²(0.35 + 0.65k) sets the
volume, and Godot pans relative to the camera (panning strength 1.6 × the project's 0.5 = 0.8, the web's widest pan).
There is no doppler and no distance filter. Without a camera, positional sounds play unpanned at full volume, as in
the web.

**Loops** use their own player and start at a random point. Positional loops use a 3D player that follows `set_pos`.
A one-shot file used as a loop (`sfx_broom_whoosh_loop`, `sfx_steam_sizzle`) gets a looping copy of its stream.

**Synth fallbacks** (`synth.gd`) are the web formulas with the same seeded mulberry32: tick, snow, sand, hum, wind,
rumble, sparkle, chime and thud. They are rendered once on a worker thread into 16-bit `AudioStreamWAV`s; hum and wind
loop. They voice the names that have no file (snow and sand steps, the dialogue tick, the beam hum, quake) and stand in
when a file fails to load.

**Music decks.** Each mood is a deck: one `AudioStreamPlayer` on the Music bus. A fight track and its `_hot` layer
(battle, boss, duel, final) play as one `AudioStreamSynchronized`, so they start on the same mix tick and offset. The
layer's volume follows the intensity, rising over about 2 s and ebbing over about 6 s. The layer is left out if its
length differs by more than 20 ms. Crossfades are equal-power, sin(level·π/2), with a linear level ramp of 1/fade. A
track that is fading out comes back without restarting. When a deck falls silent, its playhead is stored. An
exploring mood (sun dusk night home pages town flight) resumes from there within 150 s, and the position has already
wrapped into the loop region.

**Director.** Every 0.25 s it picks a mood: ending and title by mode (`boot` counts as title); Fran's spar gives duel,
or final for the recollection bout; a boss gives boss, or final when the id matches `oboroyo|mumy|mumei|final|tsukuyomi`;
a duel gives duel; a fight, or a threat in the last 7 s, gives boss if a named or elite foe is within 45 m and battle
otherwise. Out of a fight, a City of Magic region gives town; flight (on the broom, more than 22 m up or faster than
19 m/s for 2 s, ending 4 s after) gives flight; being beside an unread page trial (within its arena + 40 m) gives
pages; hometown or farewell by day gives home; anything else gives sun, dusk or night. A new mood must stay wanted for
0.3 s if it is urgent, 1.5 s when leaving an urgent mood and 2.5 s between exploring moods, and an exploring track
plays at least 8 s. Fades are 1.2 s into a fight, 2.5 s out of the title, 3 s out of other urgent moods and 4 s
otherwise. Intensity is 1 while any of these holds, and for 8 s after: three or more foes on her, a foe that rallied
or reached its second phase, health under 35 %, a boss in phase 2+, or Fran in her second movement (story bout) or
third (recollection).

**Ambience** is driven by the same 0.25 s tick. The bed weights follow the web's formulas: meadow (sun), dusk woods
and night by time of day, all scaled by keep = (1 − mount·0.85)(1 − town·0.7)·low; mountain; town murmur near the
City of Magic (205, −125), fading from 55 to 95 m; river; lake and sea from a two-ring water sample; rain; fire from
a 5×5 burning-cell grid plus a burning object within 14 m; wind with altitude (20–150 m) plus broom speed; and the
broom rush at 0.12 + smoothstep(4, 30, speed)·0.88 while on the broom. Birds and crickets fade from 18 to 90 m up. The
title quiets the beds × 0.8. A bed glides to its level with a time constant of about 1.1 s, and silent beds are freed
after 12 s.

**Capture.** `tools/godot.sh --headless --path . -- --audio-record=<name> [--audio-record-s=20]` records the master output
(after the compressor) to `.tmp/audio/<name>.wav`, prints `debug()` and quits. The headless dummy driver mixes in real
time, so captures and the tests need no window or sound card.

## Verified

- `tools/test.sh --only=audio` passes 193 checks (they wait on conditions, not fixed times, so a loaded machine does not
  break them): the bus layout and compressor; the name table (aliases and layers),
  with every file present and used; loop points against the web `MUSIC_LOOP`; the cooldown, the voice caps and
  stealing, synth names, the bus routing, the falloff curve, culling and the 3D pool; loops, including a one-shot file
  looped; music crossfades, the intensity layer rising and ebbing, the remembered playhead, `music(null)` and
  `"auto"`; the ambience beds for the title, a night sky and the broom; the settings, mute and the bus levels; menu
  and stinger ducking; the step, prop and dedupe event hooks. No load errors, and no leaks at exit.
- The title cue was rendered through the buses headless (`.tmp/audio/title_godot.wav`) and compared with the web
  capture (`tools/play.mjs --title --audio`), on the same 28.2 s of the track (envelope correlation 0.974):

  | | integrated | LRA | true peak | RMS |
  |---|---|---|---|---|
  | web 2.1.0 | −25.1 LUFS | 3.4 LU | −6.8 dBFS | −28.66 dB |
  | Godot | −25.2 LUFS | 4.3 LU | −6.9 dBFS | −28.68 dB |

  Before calibration, every octave band from below 150 Hz to above 10 kHz was 1.4–2.0 dB louder: a plain gain
  offset, with the same tonal balance. The compressor gain (it stands in for Chrome's automatic makeup gain) was then
  set to +2.2 dB. The LRA difference comes from the meadow bed, which starts at a random point in each run, and from
  Godot's harder-knee compressor.

## Differences from the web

- MP3 V0 instead of Ogg Opus. Godot cannot read Opus; see "Files".
- Godot's compressor has a hard knee and at most 2 ms attack, where the web uses a 10 dB knee and 6 ms attack. The
  makeup gain was set by measurement.
- The web reads time of day from its Veil, which sits far off the map (`VEIL` at 100000), so on the web the director
  always reads `sun`: the dusk and night music and beds never play. The client takes the sky system's `night` factor
  with the same thresholds (night > 0.82 → night, > 0.1 → dusk). With no sky system the client behaves like the web.
- Positional one-shots follow the listener while they play; the web set their level and pan once at the start. Godot
  pans them in 3D.
- A manual `music()` call is adopted by the director as its current track. On the web, the director re-issued the
  same mood 0.3 s later with its own 3–4 s fade, which overrode the fade the caller asked for.
- Phone paths (`LRU_MOBILE`, `trim()`, `decodedBytes()`) and `unlock()` are not ported: the client is desktop only,
  and Godot has no autoplay lock.

## Missing / next

- Settings UI (ui session): write `master` / `music` / `sfx` through the save system and emit `settings:changed`.
  Until a save system exists, the defaults apply.
- The director's inputs (table above) arrive with the player, sky, world, combat, story, wilds and elements systems.
  Each one starts to matter as soon as it exists.
- Carried over unchanged from the web: the old koto and festival stingers (`sfx_koto_stinger_*`,
  `sfx_jingle_festival`, `sfx_learn_fanfare`) still have their old Japanese colour, a known follow-up from the
  original-score round.
- Client upgrades for later: distance air absorption, reverb zones (City of Magic canyons, caves), HRTF.
- Export: `assets/web/` is gitignored and regenerated, so the release build has to run `tools/sync-web-assets.sh`
  first, which needs ffmpeg with libmp3lame.
