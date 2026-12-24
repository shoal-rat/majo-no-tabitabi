# audio

The client keeps the web sound names, mixer layout and positional cues. Its original score,
[寄往明天的信](score.md), lives in `assets/score`. The written parts and offline renderer are in
`tools/score`. Playback uses `systems/audio/audio.gd`, `director.gd`, `score.gd`, `synth.gd`
and `default_bus_layout.tres`. Coverage lives in `tests/test_audio.gd` and `tests/test_score.gd`.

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
- **`A.music(mood | null, {fade = 2})`** plays a [score ID](score.md) or a `bgm_*` file ID.
  `null` fades to silence. `"auto"` returns to automatic selection.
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
`boss:defeated`, `boss:phase {phase}`, `duel:start {id}`, `duel:end {won}`, `spar:end`, `player:damaged {from}`, `enemy:hit`,
`enemy:spawned {enemy{pos}}`, `greatlantern:lit`, `spell:learned` and `quest:completed`, and to `G.mode_changed`.

The engine voices some events itself (`prop:broken`, `physics:impact`, `enemy:killed`, `item:collected`). Those sounds
wait one frame and are dropped if the emitting system already played a positional sound within 2.5 m and 0.15 s
(`debug().stats.deduped`). Systems that voice those moments themselves get no double sound.

## Inputs the director reads

Inputs are optional. Without a world, music can still run from the menu and manual API.

| reads | from | for |
|---|---|---|
| `pos`, `on_broom`, `speed`, `vel`, `boosting`, `hp`, `max_hp` | player | flight, steps, wind and intensity |
| `weather.night`, `hour()` | sky | sunrise, sunset and night |
| `state.rain_here`, `state.sheltered`, `state.eclipse_age` | weather | local rain and the eclipse clock |
| `seasons.snow_at` | look | winter at the cottage |
| `height_at`, `water_level_at`, `districts`, `world.POI` and `world.MOUNTAIN` from data | world | ground, terrain and settlements |
| `level_at`, `flow_at` | water | shore and current |
| `in_combat`, `enemies`, `spar.stats.phase` | combat | fight and movement |
| `spar.active`, `spar.memory`, `flowers.fade` | story | bouts and the flower field |
| `pages.sites`, `rings_running`, `state.wilds.pages`, `state.flags` | trials, save | unread pages, racing and eclipse recovery |
| `is_raining_at`, `fire_count`, `is_burning_at`, `nearest_burning` | elements | rain and fire beds |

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

**Files.** The client reads all background music and six event voices from `assets/score`.
The two export presets exclude the superseded files. Sound effects and ambient beds still come from
`tools/sync-web-assets.sh`, which converts web Opus to MP3 under `assets/web/audio`. Ambience loops
from zero. These earlier codec measurements used Godot's `AudioStreamPlayback.mix_audio` against PCM.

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
layered `also` sounds. The audio tests check ID coverage. The score test checks that the new paths win for all replaced IDs.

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
`kite_cry`, `goose_low` and `goose_high` are made there too: birds that circle in a column of air, and the geese's line
([winds](winds.md)).

**Music decks.** Each mood uses an AudioStreamPlayer on Music. Ten scores use AudioStreamSynchronized
with two streams sharing a start time and repeat point. A mismatch of 20 ms or more disables the extra part.
The two sides of a crossfade start together once the requested streams are ready. The current deck
keeps playing if the next stem is still loading. Fades follow sin(level × π/2). A fading deck can return without restarting. The 17 exploration
pieces resume within 150 s, wrapping at the score loop point. Each deck computes its own gain while fading.
`set_intensity` overrides the layer gain for tests. See [score.md](score.md) for the musical decisions and clocks.

**Music under a short scene.** `phrase(stream)` plays one non-looping
line on Music while existing decks continue to advance at 7.5% gain.
They recover over a short fade. Menus hold the line. Music overrides,
a restart and an explicit `end_phrase(stream)` release it. The glade
calls the latter on an aborted takeoff. There is no timer gating play.

**Ambience.** The director samples context about four times a second. The same snapshot drives the score
and beds. Mountain and settlement weights subtract from the ground beds as they rise. At altitude birds and
insects fade over 12–64 m. Two rings at 16 and 38 m sample
water against ground height. The flow map adds river detail. Spells can add immediate rain independently
of the weather track. Fire follows nearby burning cells and props. A bed eases in about 1.1 s and is released
after 12 s of silence. The title reduces the ground beds by 20%. The two parlours share the same room test as the fire light.
They soften outdoor beds and bring up a quiet fire. The inn rooms soften the street without an extra fire. Rain quiets the field chorus. During a fight
field birds and insects fall to 29%, while rain, the wider city and the mountains keep 68% of their level.

**Flying by ear.** The broom mix uses separate distances to ground and water. At 1.4–10 m above the local water
level the wash fades out, even along a high cliff. Birds recede earlier on a fast pass at 2–28 m, leaving
space for nearby leaves. From 35 to 105 m above the surface the score, broom and ground
beds fall away to a thin wind at 0.16. During ordinary flight the wind still follows airspeed. Every 95 ms the
director sweeps the path through nearby standing crowns from the craft index. A pass plays one short, synthesized
mono rustle in 3D on the ambience bus, offset from the listener on the passing side. Teleports reset the sweep.

At the trial lake [weather](weather.md) also drives a rest spanning totality. Both music decks keep their playback
positions moving. Manual overrides and urgent combat cues take priority. Neither rule alters saved volumes, UI or
combat effects. Check `test_flight_sound.gd` and run `test_audio.gd` on a real-time clock.

**Capture.** `tools/godot.sh --headless --path . -- --audio-record=<name> [--audio-record-s=20]` records the master output
(after the compressor) to `.tmp/audio/<name>.wav`, prints `debug()` and quits. The headless dummy driver mixes in real
time, so captures and the tests need no window or sound card.

## Verification

Run `tools/test.sh --only=test_audio.gd` for buses, names, asset IDs, loops, intensity,
voice limits, positional falloff, settings and ducking. Its two unknown-name warnings are deliberate.
Run `tools/test.sh --only=test_score.gd` for the arrangements, geography, weather and story clock.
See [score.md](score.md) for checking decoded audio and recording a controlled route.

## Client details

The master compressor uses a hard knee and a maximum 2 ms attack. Positional one-shots follow the
listener. A manual music call keeps its requested fade until automatic selection resumes. The desktop
client has no browser unlock step. Web ambience and effects must still be synced before export.

## Wand and contact sounds

The client adds nine short combat sounds in `Synth.ACCENTS`. They use the existing Sfx
bus, synth cache and voice budget with up to two voices per name. `wand_lift` follows charge,
`wand_snap` follows the actual release and `wand_empty` answers a refusal. The pitch follows
the element and cycles with the three charm gestures. Combat uses `strike` for light contact,
`resonance` for heavy contact, `ward_tick` for shield contact and `crystal_pair` for openings,
finishes and parries. A break scatters glass harmonics. A perfect dodge sweeps air into two light notes.
`accents.gd` bakes these cues once on the synthesis worker. The first transient and low modes are
centred for mono playback. Short staggered returns widen the higher modes. The separate 480 ms
`canopy` pass remains mono so its world position can move across the listener. Each has a short cooldown. The local sound joins the
positional sound at the target. Run `test_audio` on the real audio clock and `test_feedback`
for the rendered samples.

Places of the client bring their own voices, rendered the same way: `stone_song_1` to `stone_song_4` (`stone_song.gd`, a line of
a tune each, blown like an ocarina; rendered whole because the voices' cooldown counts from the call, so notes cannot be queued one
by one), `logan_knock` (granite set down on granite, given back twice by the hills) and the frogs of the fen (`frog_song.gd`:
`frog_low`, `frog_mid`, `frog_high` one call each, `frog_burp`, and `frog_choir`, the stones' whole tune in three voices, 9 s),
and `jar_song_1` to `jar_song_4` (`jar_song.gd`: drops ringing in a jar under the ground, the stones' four lines two octaves up),
the pipes of the Organ Shore (`sea_organ.gd`: `sea_organ_1` to `sea_organ_5`, one note of a row each, and `sea_organ_song_1` to
`sea_organ_song_4`, a line of the tune an octave under the stones; two pipes to a note a hair apart, so that it beats),
`slab_ring` (a hanging splinter of basalt; its caller sets the note by `pitch`) and `bone_whistle`.
They have a table of their own,
`Synth.PLACES`: they last as long as they need to and begin and end in silence (`test_audio`), while `Synth.ACCENTS` holds the
short cues of play whose transients and stereo field `test_feedback` checks.

## The book lane

The 348 ms mono `martin` call is a positional ambience cue. The first two
strokes are separated by 61 ms and the third follows at 221 ms. A little
breath noise rides a descending, fluttering chirrup. The [Naturalis species
account](https://bris.linnaeus.naturalis.nl/linnaeus_ng/app/views/species/taxon.php?id=112460)
describes the dry contact sound. No field recording is bundled.
The source is the ledge above the book lane. It calls once when approaching
with the timber and answers quietly on landing or on a deliberate visit.
The 19 m falloff keeps it inside the block.
