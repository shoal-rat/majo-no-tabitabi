[← Back to the game](../README.en.md) · [简体中文](DEVELOPING.zh-CN.md)

# Running, changing and publishing

## Run from source and publish

Both editions use `client/`. Prepare the data using the [client instructions](../client/README.en.md) and a clean source worktree at the revision in `client/tools/ci/web.lock`. The browser build needs Node.js 22.12+, Python 3.10+ and Godot 4.7.2 with matching Web export templates. Follow the [web setup](../client/docs/systems/web.md), then run these commands in the repository root.

```sh
npm ci
npm run release
npm run verify:web
npm run serve
```

Open [the local preview](http://127.0.0.1:8751/) in a WebGL 2 browser. With a verified `dist/` you only need the last command. On macOS, double-clicking `启动游戏.command` uses port 47327. Keep the same browser, hostname and port for existing saves.

`npm run build` and `npm run release` produce `dist/` with a choice of editions at the root and the game in `play/`. Host that directory over HTTPS, including under a subpath. The [desktop release instructions](../tools/updater/README.md) cover building all three archives from the same commit and signing the feed. Pages verifies the signature and the actual GitHub assets, then tests a Windows update and save reload before deployment.

## Source index and acceptance tests

Edit gameplay in [client/](../client/), loading and touch controls in [client/tools/web/](../client/tools/web/) and the landing page in [site/](../site/). [tools/client-web.mjs](../tools/client-web.mjs) assembles the site. The index below covers the legacy JavaScript data sources and baking tools. Run `npm run serve:source` to inspect those inputs. Legacy Electron packaging uses a separate `release/electron-web/` directory.

| What you want to change | Start here |
| --- | --- |
| Story steps and their conditions | [src/story/questdefs.js](../src/story/questdefs.js) |
| Dialogue and quest text | [src/locales/zh-CN/story.dlg.main.js](../src/locales/zh-CN/story.dlg.main.js) · [story.quests.js](../src/locales/zh-CN/story.quests.js) |
| Fran's trial and the combat tutorial | [src/story/fran-spar.js](../src/story/fran-spar.js) · [spar-lessons.js](../src/story/spar-lessons.js) |
| Journal notes shown the first time something is needed | [src/gameplay/onboarding.js](../src/gameplay/onboarding.js) |
| Route, main road and story anchors | [src/data/journey-map.js](../src/data/journey-map.js) |
| Episode registry (chapters, countries, stamps) | [src/data/episodes.js](../src/data/episodes.js) · [Adding an episode](api/ui.md#adding-an-episode) |
| The City of Magic and city life | [src/data/bellcrown.js](../src/data/bellcrown.js) (`CITY_LIFE`) · [src/world/builders/mage-city.js](../src/world/builders/mage-city.js) · [src/world/life/](../src/world/life/) |
| Landmarks, stray stars, puzzles, ring courses | [src/data/landmarks.js](../src/data/landmarks.js) · [src/data/wilds.js](../src/data/wilds.js) · [src/gameplay/wilds.js](../src/gameplay/wilds.js) |
| Page trials | [src/gameplay/wilds-pages.js](../src/gameplay/wilds-pages.js) · `PAGE_SITES` in `src/data/wilds.js` |
| Elements, combinations, spell fusions | [src/elements/](../src/elements/) · [src/spells/fusions.js](../src/spells/fusions.js) |
| Monsters and the pace of fights | [src/combat/](../src/combat/) · [src/combat/pacing.js](../src/combat/pacing.js) |
| Climbing, swimming and stamina | [src/player/climb.js](../src/player/climb.js) · [src/player/stamina.js](../src/player/stamina.js) |
| Star thread, star knots, back-light | [src/craft/](../src/craft/) · [src/data/craft.js](../src/data/craft.js) (catchable parts, mending sites, numbers) · [src/locales/zh-CN/craft.js](../src/locales/zh-CN/craft.js) |
| Terrain destruction and healing | [src/world/destruction.js](../src/world/destruction.js) |
| Music | [tools/music/](../tools/music/README.md) · the scores are in `cues/`, render one with `node tools/music/render.mjs <name>` |
| Sculpted models | [tools/sculpt/](../tools/sculpt/README.md) · shape code turned into GLBs with LODs. Add `?sculpt=0` to the game's address to see the old objects they replaced, `?sculpt=all` to turn all of them on, or `?sculpt=type,type` for just those types |
| Colour look, sun, sky, weather | [src/render/post.js](../src/render/post.js) (`GRADES`, `LOOKS`) · [src/world/sky.js](../src/world/sky.js) · [src/world/journey-weather.js](../src/world/journey-weather.js) |
| Wardrobe | [src/data/outfits.js](../src/data/outfits.js) · [src/ui/wardrobe.js](../src/ui/wardrobe.js) |
| Touch controls | [src/ui/touch.js](../src/ui/touch.js) |

Run `npm run verify:web` and the [browser smoke tests](../client/docs/systems/web.md) for the new site. The following checks exercise the JavaScript source used in data preparation. They run with a temporary browser profile.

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
