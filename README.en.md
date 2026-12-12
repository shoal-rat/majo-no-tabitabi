[简体中文](README.md)

# Wandering Witch · A Broom Journey

![Elaina flies her broom toward the City of Magic: its walls and spires stand above a ring of mist, red-tiled roofs and the cathedral rise behind the gate, and autumn fields and paths lie below her.](docs/images/preview.webp)

A free, third-person fan game of the opening three stories of *Wandering Witch: The Journey of Elaina* (魔女之旅). You play Elaina: you leave the desk in your room, learn magic from Fran in the forest, and fly west on your broom until the City of Magic rises out of the plain; after that, a wood with no sky leads to a sea of flowers. The dialogue is written for the game. The whole road is one open map that you can fly, walk, climb and swim across, with monsters, trials and travellers who could use a hand along the way.

**[Play online or download the client](https://weikezhang.cn/majo-no-tabitabi/)** · Simplified Chinese · Keyboard and mouse or landscape touch. Start a journey and press E at the desk to open the travelogue. Your save belongs to the current browser and site address.

This is an unofficial, non-profit project made by a fan. It has no connection with the rights holders of the original work.

## Web and desktop editions

![The desktop client: Elaina rides her broom side-saddle low over the red and blue flower sea of episode 3, toward a sunlit forest edge.](docs/images/client-flower-sea.webp)

The website now builds from the [Godot client](client/). Both editions share the expanded episodes, book, map, music, combat and physics. WebGL 2 starts on low by default and limits some shadows and post-processing. First load needs about 478 MiB plus memory for the world. Use Wi-Fi if possible. Verified pieces can be reused after a disconnection or refresh.

[Play online](https://weikezhang.cn/majo-no-tabitabi/play/) · [Download for Windows or macOS](https://github.com/shoal-rat/majo-no-tabitabi/releases/tag/client-v0.2.0-atelier.1). Windows is unsigned. The universal Mac app is ad-hoc signed and has no notarization. Use the browser if your system blocks the app. Saves stay on each platform.

**Upgrading from 0.1.0**  Download the new package once and extract everything into a fresh folder. Use the same OS account to keep your save. Always start the top-level `majo-client.exe` on Windows or `Majo.app` on Mac. The launcher downloads signed releases while you play and applies them on your next start. Each update is about 500 MiB and supports resume. You can disable automatic updates in Settings.

## The three episodes

Episode 1, "Elaina the Apprentice Witch": walk from your hometown to the cottage in the forest and become Fran's pupil. While you help with her chores she shows you how to carry firewood on a thread of gold light; then you practise wind magic in the clearing and face Fran's trial. That bout is also the combat tutorial: lock-on, dodging, the guard, counter-attacks and answering a spell with the element that beats it are taught one at a time inside the fight. After it come the naming, the brooch and the goodbye to your mother.

Episode 2, "The Land of Mages": fly west over Starscar Lake, across the wilds and the high pass, and in through the arch of the south gate. The episode is told in full, in 30 playable steps: the gate guard's welcome and the two signs inside the gate, a collision with Saya on the rooftops and the tile repair, being turned away from the grand inn, getting into a cheap inn through its roof hatch, and a night search across the roofs for the stolen brooch. Then you teach Saya to ride on the meadow (rings, dead stops, letting go and calling the broom back), ask around the market for clues, and say goodbye at the city gate at dawn once the brooch is back.

Episode 3, "A Girl Like a Flower", starts right after the farewell. Fly into a wood with no sky and thread your way under the canopy, where a low branch snags your hat. Past the trees lies a sea of flowers nobody planted, red, blue and yellow bands spreading out below the broom. On the hilltop beside it sits the small Tower-Crown Country. Half a year later, a paper at a roadside bookstall closes the journey, followed by the epilogue and the credits. Once you have finished, the map stays open to fly, and you can return to the forest clearing for a rematch with Fran that adds a harder fourth movement.

Fran's meteor, the lake it makes and the eclipse over the lake on the way west were added for this adaptation.

![During the eclipse Elaina hovers on her broom above Starscar Lake; the black sun and its ring are reflected in the water.](docs/images/eclipse.webp)

## What you can do

### Duels, and learning to fight by fighting

![The page trial in the candle glade: the fire guardian wakes and fires a beam at Elaina. She raises her guard into it, a 「对波」 tug-of-war bar appears in the middle of the screen, the two beams push against each other, the gold one slowly wins and bursts on the guardian.](docs/images/guardian-clash.gif)

Foes wind up visibly before they strike, and once they start an attack they finish it unless they are staggered, shocked or frozen. Dodge or guard at the right moment and the attacker is left open for a counter; hitting it with different elements in turn breaks its posture; when it is nearly beaten it rallies and attacks faster. The eastern grassland has few monsters, while the western wilds and the high pass have camps, five named elites and ambushers who attack from broomback. Moor wolves, mud blobs, pass sentries, ember serpents, frost stags and bandit mages each need a different answer, and a foe with an elemental ward only takes damage from the element that counters it. Elites, page guardians and Fran's rematch fight in phases and take a skilled player a few minutes.

The combat tutorial is Fran's first bout. Beam clashes, parries, charging and tier-two combinations are taught at the first page trial you reach. Sprinting, the broom, eating bread, the spell wheel, the map and the rest are covered by Elaina's travel journal: it writes a short note the first time you need something, and crosses it off once you have done it.

### Magic and spell tiers

![In the flower valley a charged wind spell raises a tornado; a fireball flies into it, the tornado turns into a towering pillar of fire, and the grass below catches light.](docs/images/fire-tornado.gif)

Fran only teaches the small, tier-one forms. You learn wind after reading the book at home, water, fire and ice after Fran's confession, and thunder and earth at the naming. The charged tier-two forms have to be found in the open country. Six page trials lie along the road west, each with a stone bearing an element's sigil and a mechanism that answers only that element. Wind makes a stone harp sing, lightning strikes an iron rod, fire lights five candles, earth lifts a sunken lectern, water wakes a dry lily bud and ice stops a falling spring. Only a witch who has been named can open the seal. When it opens the guardian wakes, and its elemental ward breaks only to the element that counters it. Win, pick up the page it drops, and you have that element's tier-two form.

The element system has three rules: elements change materials, elements change elements, and materials never react with each other directly. Thunder in a puddle electrifies it, ice freezes it into a sheet, fire boils it into steam and earth churns it into mud. Your own spells can also fuse: fire into your tornado makes a fire whirl, thunder into a rain cloud makes a storm cloud that strikes the enemies below, and ice into it brings hail. There are 29 combinations, and each one goes into the journal's 「元素笔记」 (Element Notes) the first time you find it.

Fire and thunder blast scorched craters, earth pillars raise mounds, meteors leave craters and trees fall away from the blast. All of it is saved, and the land heals on game time: scorch marks fade in about four minutes, grass grows back in two and a half to six minutes, and a fallen tree sends up a sapling from its stump after twenty minutes. Towns, the hometown and story locations cannot be damaged.

### Getting around: broom, climbing, swimming

![Elaina boosts low over a flower meadow on her broom, pressing a trail into the grass, lifting petals and blades of grass behind her, a trail of gold light at the broom's tail and a lake ahead.](docs/images/broom-wake.gif)

Press F to call the broom. It cruises at 15 m/s, and holding Shift boosts it to 26 m/s at a cost in mana; diving trades height for speed. Fly low and the broom presses a trail through the flower meadows that slowly stands back up, throwing petals and grass into the air; skim the lake and it kicks up spray. The gold light in its wake only shows while you boost.

![Elaina walks up to a large boulder on a hillside, grabs the rock and climbs, leaps up the face twice, pulls herself onto the top and stands there above a valley and woods.](docs/images/climb.gif)

Rock faces, cliffs, boulders and house walls are all climbable: walk into one and she takes hold. Space leaps upward and Q lets go. At the top she pulls herself over. The eaves of a pitched roof give no footing, so in the city the places to stand are still the balconies, rooftop pads and footbridges, and the broom is how you get between them. Hold C while running down a steep slope to slide all the way down.

![Elaina skims Starscar Lake on her broom, throwing up a line of spray, then holds descend and dives straight into the water, surfaces and swims fast toward the middle of the lake, rings of ripples behind her.](docs/images/swim.gif)

Deep water is swimmable: hold Shift to swim fast, and Q makes a strong stroke. Holding C while skimming the water on the broom dives you straight in. Sprinting, climbing and fast swimming share the ring of twelve petals by her shoulder, her stamina: when it runs out the ring turns rose and has to refill completely before you can run or climb again, and running out in deep water makes her sink until the water carries her back to the bank. The broom costs no stamina and can be called from the water at any time. Three broken lantern posts stand beside the road in episode 2; each one you mend adds a level of stamina.

### Craft: the star thread, rafts and the back-light

![On the north shore of Starscar Lake, Elaina catches a log floating on the water with a thread of gold light, swings it up high and lays it against a small raft of three logs with a sail. A few small stars light up along the seam and the log is tied on. She puts the thread away, blows two gusts of wind into the sail, and the raft drifts off toward the middle of the lake.](docs/images/raft.gif)

The star thread 「牵星线」 is Fran's: a witch does not carry firewood by hand. Press Z to draw a fine gold thread from the tip of the wand, aim at a log, plank, crate, barrel, ladder or sail and left-click to catch it, then carry it where you want it. The mouse wheel pushes it out and pulls it in, and holding R while moving the mouse turns it. Trees felled by magic become logs you can carry. Lay a part against another one and small four-pointed stars, star knots 「结星」, light up where they touch; let go and they are tied, and a right-click unties them. Tied parts float, so you can build bridges, ramps and rafts; a raft with a sail catches the wind, and a gust of wind magic into the sail sends it off.

![A felled pine lies in the grass in a few logs. Elaina lights the back-light, the logs fly back into the trunk, and the whole tree swings up from the ground until it stands as it was.](docs/images/rewind.gif)

The back-light 「溯光」 comes to her while she mends the roof tiles in the City of Magic. Press G to light it, aim at something damaged and left-click, and its history runs backwards: logs fly back into the trunk and the fallen tree stands up again, shards close into the rock, scorched ground loses its black and the grass stands up, a crater's earth flows back in, and something broken reassembles. What she restores is removed from the save; whatever she leaves alone heals at its own pace as before.

### The City of Magic and the open country

![Elaina walks up the gate street of the City of Magic into the market square: tall houses and shop fronts with hanging signs on both sides, stalls with striped awnings, a fountain, street lamps and pigeons in the square, and the stair to the cathedral beyond. At the end the camera tilts up to the balconies and flower boxes above.](docs/images/city-life.gif)

The City of Magic covers its whole plateau. The gate arch is 22.5 m high and the gate towers 92 m. The streets are dim canyons between tall houses and life happens up high: nearly a thousand balconies, rooftop pads and footbridges are places to land, and the sky is full of witches on brooms. The houses are sculpted piece by piece, with pan-tile and slate roofs, dormers and chimneys, windows with shutters and flower boxes, shop fronts with signs for their trades, arcades, stepped stone gables, half-timbered storeys, corner turrets and tower-houses. The market stalls have keepers, there are pigeons in the squares and cats on the roofs, laundry hangs across the side streets, chimneys smoke, and windows light up one by one as the day dims. On the raised inner city stands the cathedral with its rose window. After you mend the roof tiles, the inn counter sells bread and growth items for stardust.

![Elaina banks hard on her broom above the market square of the City of Magic, the sun full on her face. Tall houses with balconies rise on both sides; behind her the stair climbs to the inner gate, and the cathedral's spires and dome stand against a blue sky.](docs/images/city-bank.webp)

The hometown's houses, the rocks and walls of the open country, the windmill, the landmarks, the page-trial stones and mechanisms, the monsters and the people on the road were all re-sculpted with the same tools.

The open country has 47 original landmarks, placed so that on the broom something new comes into view every few seconds. 48 stray stars hide on tower tops, windmill caps, under bridges and on the highest peaks; every 6 bring a reward and a line from 「漏星魔女的手记」 (Notes of the Star-Spilling Witch). 17 landmark puzzles can only be solved by the element rules, such as lighting a beacon, freezing a pool to hold a drifting chest in place, or wetting thirteen standing stones and lighting them all with one bolt of thunder. Three flight ring courses award medals by time. Along the road are five small stories of travellers: delivering a letter, chasing a hat the wind took, lighting a shepherd's stove, freezing a river so a pumpkin cart can cross, and reading the star notes aloud to the witch at a roadside shrine.

Along the route the weather is about 30% clear, 40% clear with cumulus, 20% cloudy and 10% showers; cloud shadows sweep across the hills and light shafts fall through the gaps. The default look is soft and clear, and the settings can switch back to the vivid original. Slow motion, camera cuts, screen flashes and camera shake can each be turned off.

### Music, interface and phones

<p>
  <img src="docs/images/map.webp" width="49%" alt="The map page of the journal: a parchment map inside a deep blue cover, marked with the landmarks found and the road; the 「旅路」 (Journey) column on the right carries four passport stamps: Elaina's hometown, Fran's forest, the western wilds and the City of Magic.">
  <img src="docs/images/journal.webp" width="49%" alt="The tasks page of the journal: the main story listed by episode on the left, and on the right the steps of episode 2, 「魔法使之国」, with the finished ones ticked off.">
</p>

The [original score](client/docs/systems/score.md) responds to the landscape, flight, weather, combat and story. The same recordings and transitions play on desktop and Web.

The interface is made to look like a travel journal. Entering a new country presses an entry stamp, narration appears like a line written in a diary, the map page prints the places you have been as passport stamps, and the crest at the top left shows life and mana as two arcs. When nothing is happening for a while, the whole interface goes quiet. The wardrobe page has everyday clothes, the witch's robe and two swimsuits; the swimsuits open once episode 2 is finished. Chapters, countries and stamps are all read from one episode registry, so a new episode is only data.

For touch, hold the device sideways. Use the left stick to move and drag the open area to turn. Hold the magic wheel and slide to choose. Low-memory browsers may close the page. On desktop, click the canvas to capture the mouse. If that is blocked, hold the right button and drag.

## Controls

| Action | Keyboard and mouse |
| --- | --- |
| Move, look around | W A S D, mouse |
| Inspect or talk, advance dialogue | E, Enter |
| Call or put away the broom | F |
| On the broom: climb, descend, boost | Space, C, Shift |
| On foot: jump, sprint | Space, Shift |
| Choose a spell | number keys, or hold Tab for the wheel |
| Cast | right mouse button; once you know a tier-two form, hold to charge and release |
| Magic bullet | left mouse button (hold for rapid fire) |
| Dodge, guard | Q, R (hold R to raise a shield; raise it just as a spell arrives to send it back) |
| Beam clash | when a beam comes at you, hold R into it and mash the left mouse button |
| Lock on | middle mouse button or T |
| Eat bread | X |
| Journal, map, spellbook, pause | J, M, B, Esc |
| Climb | walk into a rock face or wall to take hold; Space leaps upward, Q lets go |
| Slide | hold C while running down a steep slope |
| Swim | Shift swims fast, Q makes a strong stroke, F calls the broom out of the water; hold C while skimming the water on the broom to dive in |
| Star thread (once learned) | Z draws the thread, left-click catches or lets go; the wheel pushes and pulls, hold R and move the mouse to turn; let go against another part to tie a star knot, right-click unties |
| Back-light (once learned) | G lights it, aim at something damaged and left-click |

## Run it locally

Use Node.js 22.12+, Python 3.10+, a WebGL 2 browser and a [prepared client checkout](client/docs/systems/web.md) with Godot 4.7.2 Web export templates. The shared game lives in `client/`. Prepare it with a clean source worktree at `client/tools/ci/web.lock` for baking. Run these commands in the repository root.

```sh
npm ci
npm run release
npm run verify:web
npm run serve
```

Open [the preview](http://127.0.0.1:8751/). If you already have a verified `dist/`, only the serve step is needed. On macOS the launch command uses port 47327. Keep using the same host and port for existing saves.

## Build and publish

`npm run build` and `npm run release` produce `dist/` with a choice of editions at the root and the game in `play/`. Host that directory over HTTPS, including under a subpath. The [desktop release instructions](tools/updater/README.md) cover building all three archives from the same commit and signing the feed. Pages verifies the signature and the actual GitHub assets, then tests a Windows update and save reload before deployment.

## Where to start changing things

Edit gameplay in the [client](client/) and the browser shell in its `tools/web/` directory. The landing page lives in `site/`. Delivery uses [tools/client-web.mjs](tools/client-web.mjs). The source map below describes the legacy data and baking tools. Use `npm run serve:source` only to inspect those inputs. Legacy Electron packaging writes a separate staging site at `release/electron-web/`.

| What you want to change | Start here |
| --- | --- |
| Story steps and their conditions | [src/story/questdefs.js](src/story/questdefs.js) |
| Dialogue and quest text | [src/locales/zh-CN/story.dlg.main.js](src/locales/zh-CN/story.dlg.main.js) · [story.quests.js](src/locales/zh-CN/story.quests.js) |
| Fran's trial and the combat tutorial | [src/story/fran-spar.js](src/story/fran-spar.js) · [spar-lessons.js](src/story/spar-lessons.js) |
| Journal notes shown the first time something is needed | [src/gameplay/onboarding.js](src/gameplay/onboarding.js) |
| Route, main road and story anchors | [src/data/journey-map.js](src/data/journey-map.js) |
| Episode registry (chapters, countries, stamps) | [src/data/episodes.js](src/data/episodes.js); the steps for adding an episode are in "Adding an episode" in [docs/api/ui.md](docs/api/ui.md) |
| The City of Magic and city life | [src/data/bellcrown.js](src/data/bellcrown.js) (`CITY_LIFE`) · [src/world/builders/mage-city.js](src/world/builders/mage-city.js) · [src/world/life/](src/world/life/) |
| Landmarks, stray stars, puzzles, ring courses | [src/data/landmarks.js](src/data/landmarks.js) · [src/data/wilds.js](src/data/wilds.js) · [src/gameplay/wilds.js](src/gameplay/wilds.js) |
| Page trials | [src/gameplay/wilds-pages.js](src/gameplay/wilds-pages.js) · `PAGE_SITES` in `src/data/wilds.js` |
| Elements, combinations, spell fusions | [src/elements/](src/elements/) · [src/spells/fusions.js](src/spells/fusions.js) |
| Monsters and the pace of fights | [src/combat/](src/combat/) · [src/combat/pacing.js](src/combat/pacing.js) |
| Climbing, swimming and stamina | [src/player/climb.js](src/player/climb.js) · [src/player/stamina.js](src/player/stamina.js) |
| Star thread, star knots, back-light | [src/craft/](src/craft/) · [src/data/craft.js](src/data/craft.js) (catchable parts, mending sites, numbers) · [src/locales/zh-CN/craft.js](src/locales/zh-CN/craft.js) |
| Terrain destruction and healing | [src/world/destruction.js](src/world/destruction.js) |
| Music | [tools/music/](tools/music/README.md): the scores are in `cues/`, render one with `node tools/music/render.mjs <name>` |
| Sculpted models | [tools/sculpt/](tools/sculpt/README.md): shape code turned into GLBs with LODs. Add `?sculpt=0` to the game's address to see the old objects they replaced, `?sculpt=all` to turn all of them on, or `?sculpt=type,type` for just those types |
| Colour look, sun, sky, weather | [src/render/post.js](src/render/post.js) (`GRADES`, `LOOKS`) · [src/world/sky.js](src/world/sky.js) · [src/world/journey-weather.js](src/world/journey-weather.js) |
| Wardrobe | [src/data/outfits.js](src/data/outfits.js) · [src/ui/wardrobe.js](src/ui/wardrobe.js) |
| Touch controls | [src/ui/touch.js](src/ui/touch.js) |

## Tests

Run `npm run verify:web` and the [browser smoke tests](client/docs/systems/web.md) for the new site. The following checks exercise the JavaScript source used in data preparation. They run with a temporary browser profile.

```sh
node tools/acceptance/journey-story.mjs          # title entries, all three episodes to the credits, a real save reload, both outcomes of Fran's trial, rematch, episode 3 offered to a save that finished episode 2
node tools/acceptance/journey-flight.mjs         # across the map: weather, sun, windmills, a player-made crater through save and load
node tools/acceptance/journey-cloud-weather.mjs  # cloud cover along the weather fronts, reproduced from saved time
node tools/acceptance/journey-cloud-flight.mjs   # the broom climbs into a daytime cloud, looks down, and descends into it again
node tools/acceptance/journey-city-clouds.mjs    # the city wall hidden by cloud and revealed again, sunbeams
node tools/acceptance/journey-eclipse.mjs        # the eclipse over the lake and the reflections on the water
node tools/acceptance/journey-activities.mjs     # every puzzle kind solved with real spells, stars, a ring course, the six page trials, save round trip
node tools/acceptance/journey-errands.mjs        # all five roadside errands through dialogue, flight and spells, save round trips
node tools/acceptance/broom-wake.mjs             # no browser: the broom's flight forces and its wake
node tools/acceptance/meadow-wake.mjs            # no browser: the trail pressed into the meadow and the petals it lifts
node tools/acceptance/pressure-waves.mjs         # no browser: the wake and ripples on the water
node tools/check-i18n.mjs src                    # no player-visible text hard-coded in the source
node tools/dead-code.mjs                         # source files that never reach the game bundle
```

`node tools/play.mjs --name x --script f.js [--mobile --size 844x390]` runs the game headless with your own script, takes screenshots and simulates touch. The GIFs on this page were recorded frame by frame from the game with [tools/trailer/capture.mjs](tools/trailer/README.md); their shots are in [tools/trailer/shots/readme/](tools/trailer/shots/readme/).

## Feedback and contributing

Bug reports are welcome in the pinned **[feedback thread #7](https://github.com/shoal-rat/majo-no-tabitabi/issues/7)**: getting stuck, clipping, lighting or performance problems. For a larger problem, open a separate issue with the bug-report template. Please include the current journal objective, where you were, what you did, your browser and the quality tier, and an in-game screenshot when something looks wrong.

To change something yourself: first open an issue with the Proposal template, saying what you want to change, what a player would notice, and whether it shortens the journey or makes the game easier; then claim the issue with a `/claim` comment; then open a pull request from your own branch with `Closes #<issue>` on the first line. Every pull request is built automatically, and its character models and claim are checked. The full rules are in [CONTRIBUTING.md](CONTRIBUTING.md). If an AI coding agent helps you, have it read [AGENTS.md](AGENTS.md) first: it lists the conventions that must not change and the checks to run.

## Licence and assets

The project's original code is released under the [MIT licence](LICENSE): you may study, change, share and also use it commercially.

The title, characters and setting of *Wandering Witch: The Journey of Elaina* belong to their rights holders. Game assets keep their own licences: third-party assets are CC0 or CC-BY only, and fonts are OFL. Art generated or sculpted for the project and CC0 assets need no attribution. The background music is the project's own original score. The way the broom leaves trails in grass and on water, and the petals and spray it throws up, are adapted from [Petalwake](https://github.com/jjcm/petalwake) (MIT). Authors, sources and licences are collected in [CREDITS.md](CREDITS.md) and, item by item, in [assets/manifest.json](assets/manifest.json), so they can travel with any redistribution.
