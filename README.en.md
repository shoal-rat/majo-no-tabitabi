<h1 align="center">Wandering Witch · A&nbsp;Broom&nbsp;Journey</h1>

<p align="center">Free fan game · <a href="docs/guide/README.en.md">Field guide</a> · <a href="README.md">简体中文</a></p>

<p align="center">
  <strong><a href="https://weikezhang.cn/majo-no-tabitabi/play/">Play online</a> · <a href="https://weikezhang.cn/majo-no-tabitabi/#download">Accelerated downloads</a></strong> · Windows / macOS / Android
</p>

<p align="center">
  <a href="https://weikezhang.cn/majo-no-tabitabi/play/"><img src="docs/images/journey/broom-spray.webp" width="100%" alt="Elaina rides sidesaddle towards distant stone spires, kicking up spray as her broom skims the water. Click to play in your browser." /></a>
</p>

**Why build a raft when you can fly across the lake?**

Well, there are logs on the shore of Starscar Lake, a sail close by, and you happen to know a wind spell.

Play as Elaina. Leave the desk in your room and go looking for Fran in the woods. She’ll teach you to carry firewood with a golden thread. Down at the lake, try tying those logs together with it. Rig the sail and give it a gust of wind. Remember to get on first.

## Throw a fireball into a tornado

<p align="center">
  <img src="docs/images/journey/fire-whirl.gif" width="49%" alt="Elaina summons a tornado beside the clock tower and ignites it with a fireball." />
  <img src="docs/images/journey/rewind-tree.gif" width="49%" alt="Logs fly out of the tall grass along trails of light and a fallen tree stands up again." />
</p>

**In a duel**, charge a wind spell, let the tornado form and toss in a fireball. See how high the flames climb. Next, try sending a bolt of lightning into a rain cloud. Your journal records each discovery. There are 29 combinations to find across six elements.

**Knocked down a tree in the process?** Once you’ve learnt 溯光, press <kbd>G</kbd>, aim at the fallen tree and left-click. The logs fly back into place one by one and the trunk rises. If you’ve scorched the grass, cast it again on the burn.

## Look up when you get to town

<p align="center">
  <img src="docs/images/journey/stone-spires.webp" width="49%" alt="Elaina flies above the mist towards tree-covered stone spires and floating islands." />
  <img src="client/docs/images/city-rooftops.webp" width="49%" alt="Witches fly between the towers as Elaina crosses the red-tiled roofs of the City of Magic." />
</p>

The City of Magic has a market at street level, cats on the rooftops and an inn you enter through a skylight. This is where you’ll meet Saya. Lead her through a string of rings, practise stopping short, then let go of your broom and call it back.

The game adapts the first three stories of *Wandering Witch: The Journey of Elaina* on one continuous map. Fly straight to the sea of flowers beyond the woods, or land along the way to light a shepherd’s stove and freeze a river for a cart full of pumpkins. There are 48 stray stars to find. Look under the bridges.

Listen for the harp in [The Wings I Borrowed from the Wind](client/assets/score/bgm_flight.mp3) as you take off. Climb higher and the horns and strings join in. [Browse the original score](client/docs/systems/score.md)

## Your first flight

This third-person adventure has Simplified Chinese menus and dialogue. Play with a keyboard and mouse or use touch controls in landscape.

Choose **踏上旅途** to start. Walk up to the desk in your room and press <kbd>E</kbd> to open the travelogue. Once you learn to ride, press <kbd>F</kbd> to call your broom. Use Space to rise, <kbd>C</kbd> to descend and hold <kbd>Shift</kbd> to boost. Lost your way? Open your journal with <kbd>J</kbd> or your map with <kbd>M</kbd>.

When the wind sets you down at the foot of a mountain, look for a mailbox with a red flag. Carry its letter to the summit and ring the bell to unlock flight in that region.

[Controls and tips](docs/guide/README.en.md) · [Choose an edition](https://weikezhang.cn/majo-no-tabitabi/) · [Release notes and checksums](https://github.com/shoal-rat/majo-no-tabitabi/releases/tag/client-v0.5.0-atelier.1)

The browser and desktop editions share the same story and mechanics. **Each keeps its own local save.** The footage above comes from the desktop game. The browser starts on low settings with some differences in shadows and post-processing.

<details>
<summary>Loading, installation and existing saves</summary>

- **Download the game** from the [game site](https://weikezhang.cn/majo-no-tabitabi/#download). Select your platform to start an accelerated download. The browser verifies the file before saving. Use the same browser as the web game to reuse cached data. If a download stops, select Resume.
- **Browser** play requires WebGL 2. The first visit transfers about 493 MiB. Use Wi-Fi if possible. The loader can reuse verified files after a disconnection. Return with the same browser and site address to keep your save. On a touchscreen, turn the device sideways.
- **Android preview** (about 527 MiB) requires ARM64, Android 7.0 or later and OpenGL ES 3. Play in landscape. Install each update over the previous preview. Uninstalling or clearing app data deletes local saves. [APK SHA-256](https://github.com/shoal-rat/majo-no-tabitabi/releases/download/client-v0.5.0-atelier.1/majo-android-arm64.apk.sha256)
- **Windows** users should extract the whole archive and run the top-level `majo-client.exe`. The program is unsigned.
- **macOS** users can open `Majo.app` on Apple silicon or Intel. The app has a local signature and hasn’t been notarised. If your system blocks the desktop game, you can play in your browser.

**Desktop updates** can be turned on or off in Settings. On 0.2.0, 0.3.0 or the earlier 0.3.1, use the usual launcher. Restart when the update is ready. The first upgrade needs a small signed download from GitHub (2.8 MiB on Windows or 5.2 MiB on macOS). The launcher then reuses installed data and downloads changed pieces in parallel from the game site. A resumable full download from GitHub is available as an automatic fallback. Older games may need a second restart. For 0.1.0 or earlier, download the new package into a separate folder and use the same OS account to keep your save.

</details>

## Feedback and development

Stuck on a quest or seeing clipping or frame drops? Leave a note in [feedback thread #7](https://github.com/shoal-rat/majo-no-tabitabi/issues/7) with your journal objective, location, steps to reproduce, OS or browser and graphics preset. A screenshot helps with visual issues.

[Godot client](client/README.en.md) · [Web export](client/docs/systems/web.md) · [Desktop updates](tools/updater/README.md) · [Capture tools](client/tools/trailer/)

<details>
<summary>Run from source and publish</summary>

Both editions use `client/`. Prepare the data using the [client instructions](client/README.en.md) and a clean source worktree at the revision in `client/tools/ci/web.lock`. The browser build needs Node.js 22.12+, Python 3.10+ and Godot 4.7.2 with matching Web export templates. Follow the [web setup](client/docs/systems/web.md), then run these commands in the repository root.

```sh
npm ci
npm run release
npm run verify:web
npm run serve
```

Open [the local preview](http://127.0.0.1:8751/) in a WebGL 2 browser. With a verified `dist/` you only need the last command. On macOS, double-clicking `启动游戏.command` uses port 47327. Keep the same browser, hostname and port for existing saves.

`npm run build` and `npm run release` produce `dist/` with a choice of editions at the root and the game in `play/`. Host that directory over HTTPS, including under a subpath. The [desktop release instructions](tools/updater/README.md) cover building all three archives from the same commit and signing the feed. Pages verifies the signature and the actual GitHub assets, then tests a Windows update and save reload before deployment.

</details>

<details>
<summary>Source index and acceptance tests</summary>

Edit gameplay in [client/](client/), loading and touch controls in [client/tools/web/](client/tools/web/) and the landing page in [site/](site/). [tools/client-web.mjs](tools/client-web.mjs) assembles the site. The index below covers the legacy JavaScript data sources and baking tools. Run `npm run serve:source` to inspect those inputs. Legacy Electron packaging uses a separate `release/electron-web/` directory.

| What you want to change | Start here |
| --- | --- |
| Story steps and their conditions | [src/story/questdefs.js](src/story/questdefs.js) |
| Dialogue and quest text | [src/locales/zh-CN/story.dlg.main.js](src/locales/zh-CN/story.dlg.main.js) · [story.quests.js](src/locales/zh-CN/story.quests.js) |
| Fran's trial and the combat tutorial | [src/story/fran-spar.js](src/story/fran-spar.js) · [spar-lessons.js](src/story/spar-lessons.js) |
| Journal notes shown the first time something is needed | [src/gameplay/onboarding.js](src/gameplay/onboarding.js) |
| Route, main road and story anchors | [src/data/journey-map.js](src/data/journey-map.js) |
| Episode registry (chapters, countries, stamps) | [src/data/episodes.js](src/data/episodes.js) · [Adding an episode](docs/api/ui.md#adding-an-episode) |
| The City of Magic and city life | [src/data/bellcrown.js](src/data/bellcrown.js) (`CITY_LIFE`) · [src/world/builders/mage-city.js](src/world/builders/mage-city.js) · [src/world/life/](src/world/life/) |
| Landmarks, stray stars, puzzles, ring courses | [src/data/landmarks.js](src/data/landmarks.js) · [src/data/wilds.js](src/data/wilds.js) · [src/gameplay/wilds.js](src/gameplay/wilds.js) |
| Page trials | [src/gameplay/wilds-pages.js](src/gameplay/wilds-pages.js) · `PAGE_SITES` in `src/data/wilds.js` |
| Elements, combinations, spell fusions | [src/elements/](src/elements/) · [src/spells/fusions.js](src/spells/fusions.js) |
| Monsters and the pace of fights | [src/combat/](src/combat/) · [src/combat/pacing.js](src/combat/pacing.js) |
| Climbing, swimming and stamina | [src/player/climb.js](src/player/climb.js) · [src/player/stamina.js](src/player/stamina.js) |
| Star thread, star knots, back-light | [src/craft/](src/craft/) · [src/data/craft.js](src/data/craft.js) (catchable parts, mending sites, numbers) · [src/locales/zh-CN/craft.js](src/locales/zh-CN/craft.js) |
| Terrain destruction and healing | [src/world/destruction.js](src/world/destruction.js) |
| Music | [tools/music/](tools/music/README.md) · the scores are in `cues/`, render one with `node tools/music/render.mjs <name>` |
| Sculpted models | [tools/sculpt/](tools/sculpt/README.md) · shape code turned into GLBs with LODs. Add `?sculpt=0` to the game's address to see the old objects they replaced, `?sculpt=all` to turn all of them on, or `?sculpt=type,type` for just those types |
| Colour look, sun, sky, weather | [src/render/post.js](src/render/post.js) (`GRADES`, `LOOKS`) · [src/world/sky.js](src/world/sky.js) · [src/world/journey-weather.js](src/world/journey-weather.js) |
| Wardrobe | [src/data/outfits.js](src/data/outfits.js) · [src/ui/wardrobe.js](src/ui/wardrobe.js) |
| Touch controls | [src/ui/touch.js](src/ui/touch.js) |

Run `npm run verify:web` and the [browser smoke tests](client/docs/systems/web.md) for the new site. The following checks exercise the JavaScript source used in data preparation. They run with a temporary browser profile.

```sh
node tools/acceptance/journey-story.mjs          # title entries, all three episodes to the credits, a real save reload, both outcomes of Fran's trial, rematch, episode 3 offered to a save that finished episode 2
node tools/acceptance/journey-flight.mjs         # check weather, sun, windmills and a crater after reloading
node tools/acceptance/journey-cloud-weather.mjs  # cloud cover along the weather fronts, reproduced from saved time
node tools/acceptance/journey-cloud-flight.mjs   # the broom climbs into a daytime cloud, looks down, and descends into it again
node tools/acceptance/journey-city-clouds.mjs    # the city wall hidden by cloud and revealed again, sunbeams
node tools/acceptance/journey-eclipse.mjs        # the eclipse over the lake and the reflections on the water
node tools/acceptance/journey-activities.mjs     # every puzzle kind solved with real spells, stars, a ring course, the six page trials, save round trip
node tools/acceptance/journey-errands.mjs        # all five roadside errands through dialogue, flight and spells, save round trips
node tools/acceptance/broom-wake.mjs             # check broom forces and wake without a browser
node tools/acceptance/meadow-wake.mjs            # check grass and petals without a browser
node tools/acceptance/pressure-waves.mjs         # check wakes and ripples without a browser
node tools/check-i18n.mjs src                    # no player-visible text hard-coded in the source
node tools/dead-code.mjs                         # source files that never reach the game bundle
```

`node tools/play.mjs --name x --script f.js [--mobile --size 844x390]` runs the legacy game headlessly with your own script, takes screenshots and simulates touch.

</details>

Read [CONTRIBUTING.md](CONTRIBUTING.md) before making changes. Open an issue with the Proposal template, explain the effect on players and comment `/claim` to claim the issue. Submit a PR from your branch with `Closes #N` on the first line. If you use an AI agent, have it read [AGENTS.md](AGENTS.md) first.

## Licence and credits

This is an unofficial, non-profit fan game with no affiliation to the rights holders. The title, characters and setting of *Wandering Witch: The Journey of Elaina* belong to their respective owners. The [MIT licence](LICENSE) covers the project’s original code.

The game has an original score. Third-party assets use CC0 or CC BY, and fonts use the OFL. Art generated or sculpted for the project and CC0 assets need no additional attribution. The broom’s wake, petals and spray adapt work from [Petalwake](https://github.com/jjcm/petalwake) (MIT). Keep the [credits and licences](CREDITS.md) and [asset manifest](assets/manifest.json) with any redistribution.
