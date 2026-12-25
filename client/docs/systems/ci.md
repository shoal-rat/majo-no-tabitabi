# CI, candidate packages and acceptance

Round 4 (parts 1 and 2). The client is tested, exported and launched by `.github/workflows/client-ci.yml` on the
public repository's work branches. Candidates are internal: CI artifacts and local files, never a GitHub Release, and
the web edition links to none of them.

## Where it runs

- **Triggers**: push to `godot-client` and `godot-client-*`, pull requests into `godot-client`, manual dispatch.
- **Permissions**: `contents: read` for the whole workflow; no job asks for more. No secrets are used, so fork pull
  requests run the same way. Every action is pinned to a full commit SHA (the tag in a comment).
- **Runners**: GitHub-hosted, free for public repositories: `ubuntu-24.04` (test, export), `macos-latest` (Apple
  Silicon) and `windows-latest` (launch). Every job has `timeout-minutes`; logs are uploaded with `if: always()`.
- **Never touched**: the web edition's `main`, its Pages deployment, releases, tags and repository settings.

## Pins

| File | What | Who changes it |
|---|---|---|
| `tools/ci/web.lock` | `sha=` the web commit the generated content is built from | the orchestrator (maintainer session), in the same change as a data re-conversion, with a green run |
| `tools/ci/world.sha256` | the SHA-256 of every file the world bake writes from the pinned web commit (`web=` line, then one line per file) | whoever moves the web pin or changes `tools/bake/**`, in the same change: `tools/ci/world-check.sh --record` after a bake |
| `tools/ci/godot.lock` | Godot 4.7.2-stable: the Linux editor and export-template archives (SHA-512 from the release's `SHA512-SUMS.txt`) and the SHA-256 of the three template entries the candidates use | whoever moves the engine |

`tests/test_smoke.gd` fails when the engine running the tests is not the pinned version.

The web pin is **079f11a** (Dec 6, the episode 1–3 trial: episode two in full, episode three), moved with the story
port that re-converted `data/gen`, re-synced the portraits and re-baked the changed world chunks. Before it the pin was
**1e5a60f** (Dec 5); the results below were measured on that pin: a rebuild from a pin gives the same `data/gen` byte
for byte; the world bake is deterministic since Dec 6 (below).

## Jobs

0. **world** — the world bake (`tools/bake/bake.mjs`: the web game in headless Chrome, here on SwiftShader with no
   GPU, so it takes far longer than on a laptop: on this Mac, forcing SwiftShader, the game boots in about 200 s
   against a few seconds on Metal). Two things keep it bearable without changing the output: the job bakes in a
   192×108 window, and the bake script lets the game draw only while it waits for the game to settle (the bake reads
   the scene, not the picture; on SwiftShader here the bake itself went from 200 s to 64 s). It runs only when no cache
   exists for
   `world-<web sha>-<hash of tools/bake/**, world-check.sh, world.sha256>`, has its own long timeout (240 min) and
   saves the cache when it finishes, so a slow cold bake is paid once and never lost to another job's timeout. Before
   saving, `tools/ci/world-check.sh` compares the fresh bake with `tools/ci/world.sha256` file by file; any difference
   fails the job and names the files. The summary carries the bake time and the world's aggregate SHA-256; the log
   artifact carries the textures.
1. **test** — clean checkout of the client and of the web repository at the pin → `npm ci` (web) → ffmpeg
   (libmp3lame) → the Linux editor (`tools/ci/fetch-godot.sh editor`, SHA-512 checked, cached) → the world from the
   world job's cache (a miss fails the job) → `tools/ci/prepare.sh --skip-bake` (`tools/convert-data.mjs`, then
   `tools/sync-web-assets.sh`) → `tools/ci/manifest.sh` (SHA-256 of every generated file, aggregate in the job
   summary) → `godot --headless --import` → **the tree must be clean** (`tools/ci/clean-tree.sh`) → `tools/test.sh`
   (every `tests/test_*.gd`) → the tree must still be clean.
2. **export** (after test, also when a test failed, so packaging is reported on its own) — same preparation (the
   caches the test job saved make it fast), then the official export templates (`fetch-godot.sh templates`: the
   1.3 GB archive is checked against its SHA-512, only `version.txt`, `macos.zip` and `windows_release_x86_64.exe`
   are extracted and checked against their SHA-256), the engine notices (`tools/ci/notices.gd`), both exports, and
   `tools/ci/package.py`. Artifacts: the two candidate zips uploaded as they are (`archive: false`, so the artifact is
   byte-identical to the listed SHA-256), plus `export-logs` (export logs, `SHA256SUMS`, notices).
3. **launch** (macOS and Windows, after a successful export) — download the candidate as the zip it is
   (`skip-decompress`), check that its SHA-256 equals the one the export job computed, unpack,
   report the signature (`codesign --verify`, `spctl --assess`; `Get-AuthenticodeSignature`), then
   `tools/ci/smoke.py` (below). The job summary carries the smoke table.

**The painted map** (`assets/map/`, gitignored, `tools/map/bake.sh`) ships in both exports. The test job bakes it after
the import and before the tests (`tests/test_map.gd` runs 52 checks with it, 43 without); the export job restores it (or
bakes it, when the test job did not) before its import, and `tools/ci/package.py` reads the directory of each exported
`.pck` and fails unless `assets/map/map.json` and every tile it lists are inside (the Package step prints `pck …: N
files; painted map: map.json + 81 tiles`). The runners have no GPU, so `tools/ci/map-bake.sh` installs Xvfb and Mesa's
lavapipe (Vulkan on the CPU), logs the Vulkan device and Godot's renderer line, and bakes in a 1280×720 virtual screen
with Forward+, then with the Mobile renderer if Forward+ fails; a run that did not start on Vulkan (Godot falling back
to OpenGL) does not count, and the step fails unless `map.json` and all its tiles are there. Cache: `map-<world
key>-<hash of tools/map/**, data/map/**, systems/world/map_patch.gd and landforms.gd, render/**, map-bake.sh, godot.lock>`, exact
only, saved by whichever job baked first (normally test); on a hit the script only checks the files. The bake takes about 4 s on this Mac's
GPU and far longer on the CPU, hence the test (150 min) and export (120 min) timeouts; on a Mac the script runs
`tools/map/bake.sh` as it is.

### Caches (an honest cold path)

| Cache | Key | Effect |
|---|---|---|
| `godot-editor-*` | `godot.lock` | the editor zip; re-checked against its SHA-512 on every run |
| `godot-templates-*` | `godot.lock` | the three template entries; re-checked against their SHA-256 on every run |
| `world-<web sha>-<hash of tools/bake/**, world-check.sh, world.sha256>` | exact only | written by the world job; test and export restore it (a miss fails them) |
| `import-<godot>-<web sha>-<hash of tools, project.godot, *.import>` | restore-keys fall back to older imports | `.godot/` and `assets/web/` (with Godot's `.import` files); Godot re-checks every source by MD5, so a stale restore only costs re-imports |

A cold run (no cache: a new web pin, changed bake tools, or a pull request's first run, which cannot read the work
branch's caches) does everything from scratch inside the same timeouts. The job summary says which path ran.

### Determinism

`tools/ci/manifest.sh` prints the SHA-256 of every generated file (`data/gen`, `assets/world`, without Godot's
`.import` files and the bake's `bake-summary.json`) and an aggregate hash; each test job puts the aggregate in its
summary.

- `data/gen` (164 files): byte-identical between client main's Dec 5 build and a fresh tree on Dec 6.
- `assets/world` (583 files at web 079f11a) is byte-identical from one bake to the next, on any GPU or none, at any
  window size, on macOS arm64 and Linux x86_64. `bake-summary.json` is the run's log (times, durations) and is left
  out of every comparison. `tools/ci/world.sha256` records the files; the world job compares every fresh bake with it.

How the bake gets there (`tools/bake/bake.mjs`, `tools/bake/page.js`):

- **Frozen clock.** Before the game's first script runs, every `requestAnimationFrame` callback receives the same
  timestamp, so the game loop's frame time is 0 from the first frame: no game time passes. Windmills, the swing,
  the chickens, the sun and every other moving thing are captured in their authored starting state instead of
  wherever they had got to when the bake reached them. Settling (streaming, the flooded trial lake) does not depend
  on game time, and the static world is unchanged by this (same chunks, instances, colliders and terrain).
- **No run-specific fields.** `world.json` has no bake time and names the web commit (`web.commit`); three.js's random
  `uuid`s are left out of `materials.json`; chunks reused by an incremental bake keep their size in the indexes.
- **Canvases drawn by CanvasKit.** The game paints several textures on 2D canvases (among them the flora atlas and
  the shop sign's lettering) and reads some of them back. Chrome's own canvas rasteriser is not the same on
  every machine: on Linux x86_64 its blending rounds a few texels of the flora atlas one or two levels away from
  macOS arm64 (Skia's SIMD paths divide by 255 differently), and its text goes through CoreText on macOS and FreeType
  on Linux, so the sign's glyph edges differ. `tools/bake/canvas2d.js` therefore mirrors every 2D canvas of the page
  on CanvasKit, Skia compiled to WebAssembly (`canvaskit-wasm` 0.42.0, pinned in `tools/bake/package-lock.json`, used
  by the bake only). That build has no SIMD and brings its own FreeType, which reads the game's WOFF2 fonts, so it
  draws the same bytes everywhere. The game still draws on its real canvases; `getImageData`, `measureText` and the
  textures the bake writes take the mirror's pixels. The bake holds `game.js` back until CanvasKit has loaded, so no
  canvas is missed. Images reach the mirror as their decoded bytes, read back through a WebGL texture (a copy, no
  arithmetic). An `ImageBitmap` is accepted when it is a plain decode or a copy of a mirrored canvas. Anything the
  mirror cannot reproduce (a CSS filter other than `blur()`, a pattern, an `ImageBitmap` resized by the browser) is
  reported, and the bake then fails instead of writing a texture that would differ between machines.
- **Textures from pixels.** Each texture goes to the bake's receiver as raw RGBA; the receiver writes the PNG with
  uncompressed deflate, so the file depends on the pixels alone. This also keeps the colour under transparent texels:
  the earlier path through a premultiplied canvas dropped it, which threw away the flora atlas's edge dilation.

Checked on Dec 6 at web 079f11a with Chrome 158.0.8127.88. Before the mirror, two Metal bakes at 960×540 and a
SwiftShader bake at 192×108 on this Mac already matched each other, but the CI bake on Linux (run 47659371801)
differed in two files: `textures/t5.png` (the flora atlas: 432 texels, red channel, ±1–2) and `textures/t4.png` (the
shop sign: 9,900 texels along the glyph edges). With the mirror, the same three local bakes give 583 identical files
(aggregate `bb1efdbd…`). Against the Chrome-drawn bake only six of the seven canvas textures changed, by a few
levels, and nothing else in the world did; the sign and the atlas look the same as before. Against the last bake
made before Dec 6, the other differences are the ones the measures above make: the timestamp and uuid, the moving
objects (`anchors.json`, `placements.json`, `parts.json`, `flooded/flooded.json` and the animated part GLBs) and the
textures. The world job's comparison is the check against Linux. When a CanvasKit, font or web change moves a
texture, re-record in that change.

## The test runner

`tools/test.sh` (one process) and `tools/test_shards.sh n` (every n-th file in each of n processes) run
`tests/runner.gd` with `--fixed-fps 60`: a frame is 1/60 s of game time on any machine and under any load, so a test
that counts frames always waits the same time. Started by hand it needs the same option.

- A test file that fails to parse is a failure, and so is any script error in the game while a file runs: Godot leaves
  the function it happens in and goes on, so the checks behind it would be missing without a word.
- A run whose log has no `tests:` line has failed: Godot exits with 0 even when the script does not load.
- `await t.boot()` gives each file the game as it is after a boot. If the file before it began a journey or changed a
  setting, the game is built anew (about 8 s); else only the switches go back (keys held, pad, time scale, page, camps,
  the test arena).
- `--file-timeout=<s>` (default 900 s of real time) fails a file that never finishes and quits; each file prints its
  time (`PASS test_audio.gd (31.2 s)`).

`default_bus_layout.tres` carries a fixed uid in its header: a clean import used to write a random one into it, so
every fresh checkout was dirty after the import.

## Candidates

Name: `majo-client-<version>+<commit7>-<platform>.zip`, platform `macos-universal` or `windows-x86_64`, made by
`tools/ci/package.py` (entries sorted, timestamps = the commit time, unix modes kept, UTF-8 names), listed with their
SHA-256 in `SHA256SUMS`. Inside, one folder of the same name:

- the game: `魔女之旅 · 骑帚旅行.app` (macOS) or `majo-client.exe` + `majo-client.pck` (Windows);
- `README.txt` (what it is, the signing state, where saves live) and `VERSION.txt` (version, commit, web pin, engine
  and template SHA-256, signing);
- `LICENSES/`: `GODOT-ENGINE.txt` (the engine's MIT licence and every third-party notice, written by the engine
  itself), `PROJECT-LICENSE.txt` (the repository's MIT licence), `ASSET-CREDITS.md` and `asset-manifest.json` (the web
  edition's credits and per-asset licences at the pin: models, textures, audio, fonts), `fonts/OFL-*.txt`.

**macOS is universal (x86_64 + arm64).** The official 4.7.2 templates ship only a universal binary
(`godot_macos_release.universal`); an `arm64` preset fails with "template binary not found". Apple Silicon runs the
arm64 slice natively. Thinning would need a re-sign after `lipo`; not worth it for a candidate.

Export presets (`export_presets.cfg`, committed): `*.json` and `*.bin` are included (the world, data and text are read
with `FileAccess`), `tests/`, `tools/`, `docs/` and `builds/` are excluded, and so are the models nothing in this game asks for:
the cast and the big sculpts of the engine it grew out of (`assets/web/models/chars/char_…`, `sculpt/akari_*`, …), a hundred
megabytes of every download. All presets leave out the same files, and `tests/test_smoke.gd` fails when a script or a data file
names one of them. macOS uses Godot's built-in ad-hoc signing
and no notarization; Windows is not signed and does not rewrite the exe's resources (that needs rcedit + Wine on
Linux). Credentials never go in this file; `tests/test_smoke.gd` checks that the credential fields stay empty.

## The launch smoke

`core/smoke.gd` (added by `G._ready` only when `--smoke` is given) and `tools/ci/smoke.py`:

```
<game> --headless --log-file <dir>/godot-new.log  -- --smoke=new  --save-dir=<dir>/save
<game> --headless --log-file <dir>/godot-load.log -- --smoke=load --save-dir=<dir>/save
```

- **new**: the title comes up (headless still builds the UI) → "new" is selected and confirmed with real key events
  (`Input.parse_input_event`, Down / Enter) → the journey starts → chapter 1: the apprentice quest is tracked and
  active, the story has a current step → she turns to a marked heading and the play clock runs 3 s → the game's own
  `write()` → the file reads back → report → quit.
- **load** (a new process): the title lists the save → "continue" → the journey loads (`loaded` = true) → quests,
  flags, place (live and saved), heading and play time match the first run.
- `--smoke` implies `--title` and `--save`; saves go only to `--save-dir` (default `user://smoke/`), never to the
  player's file. Each run writes `<dir>/save/smoke-<phase>.json` with every check and the environment (OS, arch,
  engine, exported / release template, display, renderer). Exit 0 only when every check passed; `--smoke-timeout`
  (default 900 s) ends a stuck run with exit 1.
- **Renderer**: these runs are headless, so the dummy renderer runs and nothing is drawn; the report says so. A drawn
  launch is the local render smoke below and, later, real devices.

## Acceptance: three kinds, kept apart

| Kind | Where | What it proves | Status |
|---|---|---|---|
| **CI archive** | the workflow run + its artifacts | a clean checkout builds, tests pass, both packages export, each launches headless on a fresh hosted machine (boot, title, new game, chapter 1, save, quit, relaunch, load) | **passed** (below) |
| **Local** | this Mac (Apple Silicon, macOS 27) | the exported macOS binary and pack, headless smoke; render smoke only off-screen inside an `LSUIElement` wrapper (`-- --offscreen`), never a window on the desktop | **passed** (below) |
| **Device** | other real machines (a Windows PC, an Intel Mac, a clean Mac user account) | install from the zip as a player would, Gatekeeper / SmartScreen, a drawn first minute, save and reload | pending: a person's job |

### Results, Dec 6 (code at snapshot `a829eaf`, web 1e5a60f, Godot 4.7.2)

**CI archive**: [run 47619805305](https://github.com/shoal-rat/majo-no-tabitabi/actions/runs/47619805305), all jobs
green.
- world: reused from the cache written by the cold bake in run 47617006436 (boot 77 s, bake 137 s on SwiftShader).
- test: 34 test files, 2509 checks, 0 failures (8.5 min); the tree was clean after the import and after the tests.
- export: macOS 30 s, Windows 4 s, with no `ERROR` lines.
- launch on `macos-latest` (macOS 26, arm64): universal binary (x86_64 + arm64), ad-hoc signature valid, Gatekeeper
  rejects it (expected). Smoke PASS: new 8.9 s, load 4.8 s.
- launch on `windows-latest`: `NotSigned` (expected). Smoke PASS: new 10.7 s, load 7.1 s.
- Both launches are headless (dummy renderer, nothing drawn); the report says so.

| CI artifact | SHA-256 |
|---|---|
| `majo-client-0.1.0+a829eaf-macos-universal.zip` (478.5 MiB) | `ffbbae955b4618dabe531e29ef0b2f41ab32690435f4a5963cab23920cca16ec` |
| `majo-client-0.1.0+a829eaf-windows-x86_64.zip` (457.2 MiB) | `6eba4f20bfbfa403bc60bbc3efeb8140e3d2233f5c4639a938eb914d5fc74247` |

**Local** (this Mac, Apple M5): a clean clone of the same snapshot, generated content rebuilt (the world baked on
Metal):
- prepare 54 s, import 125 s; the tree was clean after the import.
- Tests: 34 files, 2509 checks, 0 failures.
- Exports: macOS 39 s, Windows 7 s.
- The packaged macOS candidate: `codesign --verify` passes (ad-hoc, hardened runtime) and Gatekeeper rejects it.
  Headless smoke PASS.
- Render smoke PASS on the candidate's app inside an `LSUIElement` copy, off-screen: Metal on the Apple M5, new game
  → chapter 1 drawn, a frame saved.

The local zips differ from the CI ones (for example `ef1c9718…` vs `ffbbae95…` for macOS) only because the world inside
differs (see Determinism); the packaging itself is deterministic.

**Device**: pending. Nobody has yet installed either zip on a real Windows PC, an Intel Mac or a clean macOS account.

Every failure on the way to green was fixed in the code, not retried:
- the world bake did not fit in the test job (it got its own job and the render gate);
- download-artifact unzipped the candidate;
- two dice-dependent checks: `test_life_small` butterflies, and `test_wilds_puzzles` bramble burnout.

## Signing and distribution gaps

- **macOS**: ad-hoc signature only. A downloaded copy carries quarantine and Gatekeeper refuses it (no Developer ID,
  not notarized). Needed: an Apple Developer Program membership, a "Developer ID Application" certificate, and
  notarization credentials (an App Store Connect API key or an app-specific password); in CI they would be repository
  secrets used only on a protected branch. Nothing here strips quarantine or works around Gatekeeper.
- **Windows**: unsigned; SmartScreen warns. Needed: an Authenticode certificate (OV / EV, or a cloud signing service
  such as Azure Trusted Signing) and, without rcedit, the exe's version resources are Godot's.
- **Not yet**: an icon of our own (Godot's default), a Windows installer, an Intel-Mac launch (the hosted macOS runner
  is Apple Silicon; the universal binary's x86_64 slice is untested), a drawn launch in CI (hosted runners have no
  GPU).

## Running it here

```bash
MAJO_WEB=../majo-no-tabitabi-public tools/ci/prepare.sh        # the web checkout must sit at tools/ci/web.lock
tools/ci/world-check.sh                                         # the bake equals tools/ci/world.sha256 (--record after a pin or bake-tool change)
tools/test.sh
tools/godot.sh --headless --path . --export-release macOS builds/export/macos/majo-client.zip
tools/godot.sh --headless --path . -s res://tools/ci/notices.gd -- --out="$PWD/builds/notices.txt"
python3 tools/ci/package.py --platform macos-universal --export builds/export/macos/majo-client.zip \
  --web ../majo-no-tabitabi-public --notices builds/notices.txt
```

The local smoke copies the exported binary out of the bundle (a crash outside a bundle shows no dialog) and puts the
pack next to it as `<binary>.pck` (release templates refuse `--main-pack`), then runs `tools/ci/smoke.py`.
