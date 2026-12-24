# Wilds: stray stars, landmarks, lookouts, puzzles; collect: pickups, growth levels, food

Round 3 port of the open country's exploration layer (web `src/gameplay/wilds.js`, `wilds-puzzles.js`, `pickups.js`,
the `applyUpgrade` / `useItem` half of `gameplay.js`; data `src/data/wilds.js`, `src/data/items.js`; words
`gameplay.wilds.*`; web `docs/api/gameplay.md`; acceptance `tools/acceptance/journey-activities.mjs` part 1).
Same rules, numbers and words as the web 2.1.0; the six [chains](#chains) are this client's own. Every puzzle is answered by
the element system's own reactions, never by a scripted key.

| Script | What |
|---|---|
| `systems/wilds/wilds.gd` | `G.sys("wilds")`: stray stars, far glints, star rewards, landmark discovery, cairns, perches, map markers, the Travel Sights journal |
| `systems/wilds/puzzles.gd` | the 17 landmark puzzles (8 kinds) and the boxes of the chains, their chests and loot; created by wilds as `wilds.puzzles` |
| `systems/wilds/chain_rules.gd`, `systems/regions/chain.gd`, `systems/regions/places/chain_*.gd` | [chains](#chains): the rule, what all six share, the six |
| `systems/wilds/props.gd` | static drawing helpers: glow materials, gem / heart meshes, sculpted LOD props, the chest, flames, colliders |
| `systems/wilds/glint.gdshader` | the far star glint: a pixel-sized cross billboard, faded in by distance |
| `systems/wilds/rune.gdshader` | the stone circle's rune bands |
| `systems/wilds/shots.gd` | off-screen captures beside the web stills and the contact sheet (`--wilds-shots`) |
| `systems/collect/collect.gd` | `G.sys("collect")`: pickups (stardust, hearts, mana orbs, food), growth levels, eating |
| `systems/collect/shop.gd` | what stardust buys: stock, prices, the counter in the City of Magic |
| `systems/collect/pedlar.gd`, `pedlar_cart.gd` | the travelling pedlar: his round, wares, talk and horse; his wagon as one mesh |
| `data/shops.json`, `data/locales_client/shop.json` | what is sold where, every word of the shops |
| `data/wilds_sites.json` | the resolved positions of the 48 stars, 5 cairns and 17 puzzles (see "Positions") |
| `tools/wilds/export-sites.js`, `import-sites.py` | how that file is made from the running web build |

Saved (`state.wilds`, as on the web): `lm` (found landmarks), `stars`, `sighted` (stars marked by a lookout),
`puzzles` (`"solved"` | `"open"`), `cairns`, `perches`, `seen` (puzzles she has stood near), `steps` (star rewards
paid), plus `rings` and `pages` which wilds keeps for the ring courses and page trials. Growth levels live in
`state.upgrades`, pickups go to `state.inventory`. Mid-states (a frozen pool, a burning thicket, a flying lantern) are
not saved, as on the web: they are physical and happen again.

## Numbers (web)

| | web | Godot |
|---|---|---|
| stray stars | 39 on landmarks (`STARS`) + 9 on peaks (`PEAK_STARS`) = 48 | same, same positions |
| star pick-up | touch 2.6 m from her chest (on foot or broom); +3 stardust (`STAR_DUST`); toast n/48 | same |
| star drawing | gem (3 layers) spinning within 220 m; far glint 12–21 px, fades in 14–40 m, out 420–900 m | same; one MultiMesh for gems, one for glints |
| star rewards | every 6 (`STAR_STEP`): 8 rows, 380 stardust, broom / charm / mana / hp levels at 12 / 24 / 36 / 48, a line of 「漏星魔女的手记」 | same |
| discovery | first visit (inside landmark radius + 18 m, \|dy\| < 140, checked every 0.3 s): toast or banner (large landmarks, not during a boss), map pin, +5 stardust (`FIND_DUST`) | banked at the moment of discovery, including at flight speed |
| cairns | 5, 「添一块石头」 (interact 2.8 m), +10 stardust (`CAIRN_DUST`), marks the stars within 700 m (`CAIRN_REACH`), the word of it 1.4 s later | same |
| perches | 4 high points (`PERCHES`: tower, lighthouse, keep 950 m; aqueduct 700 m) mark the stars in reach | same, checked every 0.5 s |
| Travel Sights | 6 regions (coast moor heart crags vale west): places found, stars, chests per region | same, `journal()` feeds the ui's menu |
| chests | interact 2.7 m, a hint until solved, 「打开匣子」 after; props drawn within 260 m | same |
| pickups | caps star 160, heart 40, orb 40, food 40; gravity 15; magnet within 5.5 m (stardust) / 4 m; taken at 0.75 m; life 60 s (food 150 s), blinking the last 5 s | same; the oldest pickup gives way at the cap, as on the web |
| growth levels | hp mana broom charm stamina, max 5 each (`UPGRADES`) | same, through `collect.apply_upgrade` |

Puzzles (web `wilds-puzzles.js`):

| kind | answer | numbers |
|---|---|---|
| beacon (2) | fire or sun on the basket / lamp (a `lantern` reactor) | the flame shows, the light sweeps (lighthouse), the sealed chest opens to her |
| bramble (3) | fire burns the dry thicket (wood, flammable 1, burn 6 s) | burnout → solved, the thicket shrinks away |
| rubble (3) | thunder on stone (shatter), earth ≥ 1.1, or a heavy blow | the heap breaks into chunks and dust |
| drift (2) | ice on the pool freezes the drifting chest | the chest orbits and slips away within 5 m; open it before the ice thaws |
| ember (1) | water, ice or rain on the coals | steam, the coals go dark |
| circle (1) | water the 13 stones, then one thunder strike | dry stones are immune to thunder; all 13 charged inside 1.5 s → the chest rises 1.4 m |
| wheel (2) | wind gusts spin the wheel | each hit adds 1.15 × max(0.7, power); spin ≥ 2.8 → the lid lifts |
| lantern (3) | fire warms the sky lantern | it rises and drifts on the wind, settles somewhere it can be reached; caught within 2.6 m (+0.6 on the broom), never lost |

## Chains

A cord hangs between two posts beside the way, one knot in it for each thing that has to happen here, one after the other. A
knot begins to glow when its thing holds, with a bell a little higher each time. What comes at the wrong time, or too late,
lets the last one go dark again and no other. A look at the cord says in one line what the next knot is about. When all of
them glow a box comes up out of the ground (90 stardust and one thing for the [kettle](campfire.md); the first three she
opens hold a [knot](knots.md) too), and what she has set going there goes on for good.

| place | steps | another way | what stays |
|---|---|---|---|
| 西野石棚 `chain_dolmen` | the stone bowl in the mouth steams, in the steam stand three signs; thunder on the three ringed stones in that order (3, 1, 2) | rain and a wet morning make the bowl steam by themselves | the rings glow, and the signs come back with every rain |
| 西原农庄 `chain_vanes` | three boards of sailcloth, turned by eighths, until one breath goes horn, board, board, board, wheel | her gust, the draught of her boosting broom, or the squall that comes every 13 s | the pump runs, the trough is full |
| 远西石堆 `chain_fires` | three baskets of fire in a wind that never stops: each needs 8 s in the lee until its coals are white | a pillar of earth to windward, a plank, or she stands there herself | three fires by night |
| 西岸石堆 `chain_slates` | three slates wet at once under the moon; she throws herself from one to the next and into the glass float on the cairn | the night after rain, or a moon of her own, by day too | the glass shines, and on clear nights the way of the light |
| 海边栈桥 `chain_bell` | the star thread pulls the drowned bell up as far as the water; ice under it; pull again; ring it | anything that floats will bear it; any knock will ring it | the bell hangs and rings when the wind gets up, the lighthouse has answered |
| 芦苇池 `chain_frogs` | warm water, fog; a frog calls from one of five stones and jumps on when she has found him, three times | rain brings him out as well; his throat lights up when he calls and throws rings that can be seen in the fog | he sings with all the others every evening |

The rule (`Chain.hear(on, at)`, `Chain.tick(dt)`) and the two calculations (`stream`: where a breath of wind goes between boards;
`in_lee`: whether something stands to windward) are in `chain_rules.gd`, without a world. A row of `data/wilds_extra.json` has the
steps, the box and the pay; the row of the same id in `data/regions.json` has the place, which builds the things and calls
`hear()`. `puzzles.gd` keeps the state (`state.wilds.puzzles`) and the box. Loose steps are in no save.

Learned from: *quipu* and the knotted strings children were given for errands; the cup marks of Kilmartin Glen, which show
when they are wet; Frisian *tjasker* pumps; the three fires on the dunes of Jutland; the slate fences of Penrhyn; the bell of
Rungholt; the ponds of Ōmi.

## Eating

{heal} eats the food that fits: with health missing the smallest one that covers the wound, else the one that gives most;
with health whole and magic missing, the same by magic. What a bite would restore for nothing counts half against it, so
she does not spend a moon mochi on a scratch. One bite every 1.2 s, on foot only, never in a scene. The chip beside the
spell dial and the touch button show the very food the key would take, with its number (`collect.food`, kept fresh four
times a second). Whole and rested, she keeps it and says so. The satchel page has a button for every food.

## Shops

Stardust buys food and the next level of health, magic, broom and charm. Two people sell. Both use the same rows
(`data/shops.json`: `item` | `up` | `news`, `price`, `n` portions a day, `dish` = one of a list by day) and the same
screen ([ui](ui.md)), which reads them live: a price moves the moment a level is bought. Upgrades cost what
`items.json` says, food has one price list. Shelves are filled again at dawn. The day is counted from the sky's clock; for
the one frame after a load in which the sky still shows the game before it, and when the story sets the sun back past
this morning's dawn, the shelves stay as they are.

**The counter** stands at the story's anchor `shop` in the City of Magic and opens once the broom is mended
(`majo_repaired`). Dango in any number, one dish of five by the day, sun tea, and the four upgrades up to level 5. The
landlady greets a first customer; after that the list opens at once. Her word under the wares follows hour, rain and purse.

**The pedlar** is on the road once the errand at home is done. Toby has a wagon, a horse called 税官 and six waysides:
the mill, the eastern fold, the woodcutters' cart, the western fold, the pass and the orchard, one a day in this order, so
whoever listens to him knows where he is tomorrow. Nobody sees him go or come out of thin air. He stays while the wagon is
in view (280 m), into the next day if need be. If she is at his next stop before him, as he tells his customers to be, he
comes when she looks away; if she stands and waits within 40 m for three seconds, the screen goes dark for a moment while he draws up, and
she is set down before the counter. He sells

- something fresh (six), the dish of the place (three), a cup (two, a quarter cheaper in the rain),
- one trinket: the first level of an upgrade she does not have yet, one a day; the higher levels stay in the city,
- one [knot](knots.md) she lacks, another one every day, once her broom has a loop for it,
- the news of the road (25): marks up to three stars near his stop on her map, or a place she has never seen.

Whoever has knots may change them at his counter. What he says changes with the place, the rain, the night and what they have
talked about before. The horse takes a carrot or an apple out of her bag once a day, and the news is free for the rest of that
day. After the first talk a small wagon on the map shows where he stands.

The wagon, the horse's oats, the barrel, the crates and the stool are one mesh (`pedlar_cart.gd`, about 17,100 triangles, one
surface), and what lies on the counter is what he still has. A worker cuts it, again when something is sold; the main
thread only hands it over. The horse's eight materials are painted into the vertices of two surfaces (coat, eyes). The
bowed canvas comes from the Central European *Planwagen*, the fold-down counter from French fairground vans, the glass
bells along the eaves from the furin sellers of Japan, the horse's straw hat with holes for the ears from the carriage
horses of Provence and Sicily. The horse's facets run into one another (`_soften`), but for the sharp edges of ears and
hooves. Built within 230 m, dropped beyond 280 m, with a lamp at night and in the rain. While he
stands there the grass under it stays short (`world.set_grass_zone`); on the plot itself (`plot` in shops.json, in the
wagon's frame) no flowers are planted at all (`world/understory.gd`). `cast.hosts` lets the dialogue find him, as it finds
the errands' travellers.

Another system can put a ware on either counter: `collect.add_stock("pedlar", {"item": "sun_tea", "price": 14, "n": 3})`
returns its key, `drop_stock` takes it away again. Such rows are saved.

`state.shop = {day, sold: {"shop.key": n}, knot, extra: {shop: {key: row}}, city, met, fed, treated, talked, told}`, every field
optional; old saves start without it. `knot` is the one of the [knots](knots.md) she bought today: it stays on his cloth, crossed
out, until the shelves are filled again.

Everything that is paid once (the table below, the errands, the regions' own tasks, 30 at each of the seven places of the
[arts](arts.md)) comes to about 4,940 stardust; the four upgrades cost 5,940 up to level 5. So the order in which she buys
them is a choice.

## The exploration economy

Stardust a full exploration pays, from the web's own tables (`tests/test_wilds.gd` adds every source up):

| source | stardust |
|---|---|
| 48 stray stars × 3 | 144 |
| star rewards (8 rows) | 380 |
| 45 landmarks found × 5 | 225 |
| 5 cairns × 10 | 50 |
| 17 puzzle chests | 1390 |
| **wilds, as on the web** | **2189** |
| ring courses at gold (gd-trials) | 300 |
| six [chains](#chains) × 90 | 540 |
| **total** | **3029** (the web's "about 2400", and the chains) |

[Regions](regions.md) pay for their own tasks beside that, once each: 40 for a shaped land's, 20 for a site's with a name, 6
for a small thing beside a path (`regions.gd PAY`), about 1,090 in all (`tests/test_regions.gd` adds them up).

Free growth levels: broom 2 (12 stars, the beacon keep's chest), charm 2 (24 stars, the lighthouse chest), mana 1
(36 stars), hp 1 (48 stars) = 6. Stamina levels come from the craft sites. The rest is [bought](#shops).

The chests also pay food: all 12 food kinds the journey has (dango, apple, roasted apple, carrot, berry, mushroom,
fish, grilled fish, rice, pumpkin, sun tea, moon mochi). Glowshrooms and sunseeds grow beside the wayside fires
([campfire](campfire.md)). The other `ITEMS` ids (moon tears, fireflies, kite, fox kits) belong to the Moonveil engine
leftovers the web never creates in the journey.

## How it works

- **Stars.** One MultiMesh of gems (only the stars within 220 m spin and bob; the rest keep last frame's transform),
  one MultiMesh of glint quads. The glint shader sizes each quad in pixels and reads its phase and on/off from
  `INSTANCE_CUSTOM`, so a far star costs one instance and no per-frame work. A taken star hides both instances.
  The touch test runs over the near list only.
- **Discovery.** Every 0.3 s the landmark scan checks her position against the not-yet-found landmarks. A find
  pays, pins the map, adds the journal line, and shows the banner (large landmarks) or a toast.
- **Lookouts.** Cairns are interact hotspots; adding the stone plays her crouch, then marks the stars in reach
  (`sighted`), which the map draws. Perches mark the stars in their reach when she stands on top.
- **Puzzles.** Each kind builds its props at the resolved position, registers its reactors with
  `G.sys("elements")` and adds a chest hotspot. The elements system decides what burns, freezes, conducts or
  shatters; the puzzle only listens (`burnout`, `ignite`, `shatter`, `hit`, `freeze`, `thaw`, `charge`).
  `update(dt)` animates only the puzzles within 260 m of her or the camera.
- **Collect.** Pickups hop out, settle on the ground (a cached physics ray, recast after 0.5 m of travel, and the
  water surface), run to her inside the magnet range and go into the inventory. Foe drops arrive through combat's
  `combat:drop` fallback, so combat needs no wilds code. Food uses the web's prop models, normalised to 0.38 m.

## Positions

The web places stars, cairns and puzzles relative to landmarks at run time (site rotation, colliders, pool shapes).
Rather than re-derive those rules, `tools/wilds/export-sites.js` runs inside the web build and returns the resolved
records, and `import-sites.py` writes them to `data/wilds_sites.json`. From the web repository:

```
node tools/play.mjs --name wilds-export --quality high --size 960x540 --params "pos=600,300" --timeout 400 \
  --script <client>/tools/wilds/export-sites.js > <client>/.tmp/wilds/export.txt
python3 tools/wilds/import-sites.py .tmp/wilds/export.txt     # from the client
```

The same script saves nine web stills (`web_star`, `web_beacon`, …). `systems/wilds/shots.gd` takes the same nine
views in the client (off-screen, no save written) and, with the web stills copied to `.tmp/wilds/web/`, writes the
contact sheet `.tmp/wilds/sheet.jpg` (web | Godot pairs):

```
tools/godot.sh --path . --resolution 1x1 --position -30000,-30000 -- --offscreen --size=960x540 --play --wilds-shots
```

## Field stops

After wind-road discovery has had priority, the 0.3 s scan asks
`life.field_site` for one of nine wildlife lookouts. A grounded pause
of about two seconds within the horizontal and vertical bounds produces
a localized observation and reveals any unseen stars within 146–365 m.
It uses the usual `sight_from` path and shares the chime cooldown.
Leaving the spot, moving faster than 1.15 m/s, flying, leaving play or
reloading interrupts the pause. The `field_` key in the save's existing
`seen` dictionary prevents repeats. All observations are optional. Star
collection, rewards and quest flags are unchanged.

One-off exploration rewards enter the inventory in the same tick as the map, puzzle or journal entry.
The short arc to the purse is cosmetic. Fast flight, a full pickup pool, a scene change or a save mid-arc
cannot reduce or double the payout. Enemy drops, loose food, hearts and mana still use physical pickup rules.

## API

```
wilds:   wstate() · stars() · star_count() · star_total() · collect_star(id, o) · discover(id, o) · is_found(id)
         cairn_stone(id, o) · sight_from(pos, reach, o) · grant(loot, pos, o) · markers() · journal()
         resolve_at(lm, rec) · add_marker_source(fn) · ring_journal / page_places (Callables other systems set)
puzzles: state(id) · get_p(id) · counts() · open_chest(id, o) · debug_open(id) · markers(out)
collect: spawn_pickup(kind, pos, n) · grant_reward(kind, pos, n, quiet) · apply_upgrade(k, n) · level(k) · flush() · clear() · stats()
         use_item(id) · eat() · next_food(idle) · food {id, n, icon} · icon_of(id)
         open_shop(id) · add_stock(id, row) -> key · drop_stock(id, key) · shop · pedlar
events:  wilds:star {id, n, of} · wilds:found {id, region} · wilds:solved {id, kind, lm} · wilds:chest {id, lm}
         item:collected {id, kind, pos} · upgrade {id, level} · item:used {id}
         shop:open {shop} · shop:bought {shop, id, price} · pedlar:fed {item}
```

## Tests

- `tests/test_wilds.gd`: the web numbers, stars on foot and from the broom, rewards and their notes, discovery,
  pins and the journal (6 regions, 45 landmarks, 48 stars, 23 chests), cairns and perches, pickups (stardust split,
  foe drops, hearts, every food), eating, level caps, the full economy (2189 + rings 300 + chains 540), a save round trip.
- `tests/test_eating.gd`, `tests/test_shop.gd`, `tests/test_pedlar.gd`: which food the key takes and when it refuses; the
  counter opened with {interact}, levels bought through the screen, prices that move, sold-out rows, another system's ware,
  the save, shelves under a sky that is not this game's; the pedlar's round over the days, how he leaves and how he comes
  to a witch who waits, his talk by weather and hour, the horse, the news on the map.
- `tests/test_chains.gd`: the rule, the rows, and each of the six done with a wrong step on the way.
- `tests/test_wilds_puzzles.gd`: the 17 puzzles of the web solved with real casts (`spells.cast`), every chest opened through
  the interact key, the stardust and the 12 food kinds paid, a save / load that keeps them open; the side checks of
  the web acceptance run (a dry circle takes no lightning, the drifting chest slips, the sky lantern rises, the
  thicket burns, the beacon flame shows).

## Missing or different

- Ring courses and page trials live in the trials system (`docs/systems/trials.md`). At its `start()` it hands wilds
  its map pins (`add_marker_source`), ring records (`ring_journal`) and region places (`page_places`); their state
  stays in `state.wilds.rings` / `.pages`, and trials and errands pay through `grant()`.
- The mended lantern posts are craft sites (`docs/systems/craft.md`); only the lake-road post is exercised there.
- Bursts and sounds go through `fx.burst` / `audio.sfx` by the web's names; `moon_motes` (stars, caught lanterns) and
  `lantern_ignite` (lit beacons) were added to the client fx recipes for this round.
- Moonveil collectables, stone / great lanterns, rest posts and races are engine leftovers the web never creates in
  the journey (PARITY: n/a).

## Wind roads

[Island routes and sightlines](wayfinding.md) covers the 30 trailheads, 13 aerial landmarks, real-world visual references, onward clues and existing saves. Discovery, rewards and the star counts still come from Wilds.
