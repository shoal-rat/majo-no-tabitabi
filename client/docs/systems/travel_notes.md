# Travel notes: the nine waysides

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

```gdscript
var TN = G.sys("travel_notes")
TN.markers() · TN.journal() · TN.record(id) · TN.points · TN.key(id)
```

The [reed ferry](errands.md) is a separate conversation on the same shoreline. The chart adds its place
pin only once the player finds it. A completed walk, gust or thread places one corresponding recollection
in the lore journal. It does not consume any of the nine existing waypoints.

Tests include `tests/test_travel_notes.gd` and `tests/test_ferry.gd`.
