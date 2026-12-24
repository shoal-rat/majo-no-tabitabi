# Travel notes: the nine waysides, the passport

Port of web `src/gameplay/travel-notes.js` (data `src/data/waysides.js` → `data/gen/waysides.json`; words
`gameplay.travelNotes.<id>.{title, text, action}`). Optional discoveries; neither advances the story. The set pieces
themselves (the mill, folds, carts, stones …) are world builders (web `world/builders/journey-waysides.js`).

- **mill · eastFold · woodCart · standingStones · westFold · reedBank · lookout · pass · orchardCart**: an interact
  prompt (radius 4, the mill 4.5 m; priority −1) at the spot (the mill 3.75 m and the carts 2.35 m off the centre
  along its angle). Using it records the note: flag `journey_<id>`, the text as a toast, the journal (story's lore).
  Once — except **westFold**, whose rest heals her every time; **reedBank** sends the cranes up
  (`life.spawn("cranes", x, z, true)` when the life system has it).
- The **mill** is also recorded by a wind spell of hers aimed at its sails from close by (d < 28 m, aimed within
  ~34°, |dy − 5| < 13).
- Within 32 m (and < 49 m above) the place is **discovered**: `state.discovered["journey_<id>"]`, a map pin.

## Passport

Four times a second the system asks which of the journey's places she is in: `place_at(x, z)` takes the smallest circle of
`data/gen/journey-map.json` JOURNEY_POI round her (the City of Magic by its wall, not by its circle, which reaches far out
over the road; the lake of the trial only once it is there), "" on open land. After .7 s there (web boot.js):

- `state.discovered[<place>]`: the map page writes its name.
- `state.stamps[<country>] = 1` for the country the place belongs to (`data/gen/episodes.json`), and for every country before
  it on the road, as on the web: a journey that is already further on gets its earlier stamps with the next one. The map
  page's 旅路 shows them.
- A country she comes to for the first time is announced as soon as nothing else is being told (no scene, talk, page,
  fight or other card): event `country:enter` with its row, and `ui` shows the place card with the episode and the
  country's stamp. When a lesson takes her at once, the card waits for her next arrival at a place of that country. Where
  a journey begins or is loaded she has not come to: the stamp alone.
  Unlike the web, the smaller places have no card of their own, and open land belongs to no country (on the web all of it
  counts as the wilds, which stamped the second episode's first country on the walk from home to the cottage).

`world.region` holds the place she is in: the header of the menu's pages and the map's side panel name it. The title's
continue line names the place of the saved journey with the same `place_at`.

```gdscript
var TN = G.sys("travel_notes")
TN.markers() · TN.journal() · TN.record(id) · TN.points · TN.key(id) · TN.place_at(x, z) · TN.country_of(place)
```

The [reed ferry](errands.md) is a separate conversation further down the reed bank's brook. The chart adds its place
pin only once the player finds it. A completed walk, gust or thread places one corresponding recollection
in the lore journal. It does not consume any of the nine existing waypoints.

Tests include `tests/test_travel_notes.gd` and `tests/test_ferry.gd`.
