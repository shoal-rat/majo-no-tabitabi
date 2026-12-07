[简体中文](README.md)

# Wandering Witch · A Broom Journey (desktop client)

![Elaina rides her broom side-saddle low over a sea of red and blue flowers toward a sunlit forest edge, under a blue sky with drifting clouds.](docs/images/flower-sea.webp)

This is the desktop client of the fan game *Wandering Witch · A Broom Journey*, rebuilt in Godot 4. The full journey will live here. The web edition (this repository's `main` branch; [play it in your browser](https://weikezhang.cn/majo-no-tabitabi/)) stops after episode three and serves as a trial. The client starts from the same three episodes with a better picture, and the story continues from there.

This is an unofficial, non-commercial fan project with no connection to the rights holders of the original work.

**Status:** in development (0.1.0); no public installer yet. On every push, GitHub Actions builds internal candidate packages for macOS (universal) and Windows x64 from a clean checkout and checks that they launch on both systems. The candidates are not properly signed. They are for development testing and are not a release.

## The picture: the same style, lit natively

![A lane in the deep wood: Elaina hovers on her broom between tall dark trunks under a dense green canopy, with wildflowers at her feet.](docs/images/deep-wood.webp)

The web edition's soft, hand-painted cel look comes over unchanged: soft shading bands, ink outlines and rim light, and the web edition's own AgX curve and colour grade. The difference is that the client draws with the machine's GPU directly instead of working inside a browser's limits:

- **Shadows reach much farther.** Cascaded shadows go out to 260 m on high and 360 m on ultra. The web edition has a single shadow map covering ±70 m, so distant hills, trees and city walls cast no shadow there.
- **Ambient occlusion** puts contact shadow at grass roots, wall corners and under eaves, so houses and trees sit on the ground.
- **Real volumetric fog** that scatters the light.
- **Native resolution** with 4× MSAA.
- **Ultra** adds SDFGI global illumination and SSIL bounce light, meant for discrete GPUs.

The sky, cumulus clouds and their shadows, the weather fronts along the route, the eclipse over Starscar Lake and the water are ported from the web edition's own algorithms, so both editions match. There are four quality tiers (low, medium, high, ultra), switchable in the settings. Frame times for the test scene at 1080p on an Apple M5: low 10 ms, medium 16.7 ms, high 28.3 ms.

![Elaina flies toward the City of Magic: sandstone towers and red spires rise out of a bank of white mist, with mountains behind.](docs/images/city-approach.webp)

## The story: three episodes, and more to come

### Episode 1: "Elaina the Apprentice Witch"

She sets out from the desk in her hometown to Fran's cottage in the forest to become her apprentice. Helping with the chores teaches her first spell, a sparring match with Fran teaches her to fight, and then come the naming, the brooch and the goodbye to her mother.

![Morning in her hometown: Elaina flies over the red and blue roofs of timbered houses toward green hills.](docs/images/hometown.webp)

### Episode 2: "The Land of Mages"

The client has this episode in full. Heading west she crosses Starscar Lake under an eclipse, then the wilds and the high pass, and flies through the gate into the City of Magic. You play every part of it: the gate guard's welcome, a collision on the rooftops and the tile repair, being turned away from the grand inn, getting into a cheap inn through its roof hatch, and a night search across the roofs after the brooch goes missing. Then she teaches Saya to ride a broom on the meadow (rings, dead stops, letting go and calling the broom back), asks around the market for clues, and leaves at dawn once the brooch is back.

![Elaina flies over the crowded orange rooftops of the City of Magic, past castle towers and a clock tower, while other witches on brooms cross the sky.](docs/images/city-rooftops.webp)

![Elaina skims the dark Starscar Lake on her broom under a total eclipse, a black sun ringed in light above the shining water.](docs/images/eclipse.webp)

### Episode 3: "A Girl Like a Flower"

She flies into a wood with no sky and threads her way under the canopy, where a low branch snags her hat. Past the trees lies a flower sea nobody planted, red, blue and yellow bands spreading out below the broom. Beside it, on a hilltop, sits the small Tower-Crown Country. Half a year later, a paper at a roadside bookstall closes the journey. After the credits, the whole map is open for free travel.

![From the air, Elaina flies toward a walled hilltop town of red roofs on a green ridge above the sea.](docs/images/crown.webp)

### The expansion: episodes one to three past five hours

The expansion of the first three episodes is done: 39 scenes in all. Episode one adds a year at Fran's cottage, with the chores, the test in the meadow, the four seasons and the watch star. Episode two adds 18 scenes in the Land of Mages, from the wind at the pass and the city on the roofs to "fly after me", the real stones and a practice exam. Episode three adds 12 scenes, among them the wood with no sky, the checkpoint, the brazier and the wall lamps and the grey sea, through to half a year later. The new content is told through play: putting clues in order on a deduction board, flying after someone or leading someone, moving props with a gust of just the right strength, and days that follow a calendar. Changes in the flower sea, the deep wood and the towns are shown to the player wherever possible, never padded with grinding, forced waits or backtracking.

By an estimate from the game data, a normal first play of the three main routes now takes about 5.7 hours (3.9 for a quick player, 8.3 for a slow one). The final check is a person playing for the first time, without idling, timed per chapter; automated runs count only as route acceptance. Each scene and its budget are in [docs/story/EXPANSION.md](docs/story/EXPANSION.md).

## What you can do

![Close behind Elaina as she walks a lantern-lit street of the City of Magic toward the market stalls and the cathedral steps; her robe shows the cel shading.](docs/images/city-street.webp)

Gameplay matches the web edition: broom flight, climbing and swimming; magic in six elements and their combinations; duels where every attack shows its wind-up; six page trials; the star thread and rewind; landmarks, stray stars and puzzles across the open country; errands for travellers on the road; city life in the City of Magic; a wardrobe and an original score. The full tour and the controls table are in the web edition's [README](https://github.com/shoal-rat/majo-no-tabitabi/blob/main/README.en.md). The client is desktop only (macOS and Windows) and its keys can be rebound in the settings. Phones and tablets keep playing the web edition.

![A tracking shot of Elaina flying low across the flower sea toward the wood.](docs/images/broom-flowers.webp)

## Run it from source

You need [Godot 4.7.2](https://godotengine.org/download/archive/4.7.2-stable/) (pinned in `tools/ci/godot.lock`), Node.js 22 and Chrome. The game's data, assets and baked world are not stored in the repository; they are generated from one fixed web-edition commit (`tools/ci/web.lock`):

```sh
git clone -b godot-client https://github.com/shoal-rat/majo-no-tabitabi.git majo-client
git clone https://github.com/shoal-rat/majo-no-tabitabi.git majo-web
git -C majo-web checkout "$(sed -n 's/^sha=//p' majo-client/tools/ci/web.lock)"
(cd majo-web && npm ci)
cd majo-client
MAJO_WEB=../majo-web tools/ci/prepare.sh
```

Then open `majo-client` in Godot 4.7.2. To run the headless tests:

```sh
GODOT=/path/to/godot tools/test.sh
```

## Developer docs

- [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md): how the client is put together
- [docs/PLAN.md](docs/PLAN.md): the plan per round and open items
- [docs/systems/](docs/systems/): one document per system; the picture is in [look.md](docs/systems/look.md), CI and candidates in [ci.md](docs/systems/ci.md)
- [docs/story/](docs/story/): the playtime baseline and the expansion plan

Bugs and suggestions go to the pinned **[feedback thread #7](https://github.com/shoal-rat/majo-no-tabitabi/issues/7)**; please say it is the client.
