# Byways: side quests with a shape of their own

People beside the road who have something on their mind. A byway is a small graph: nodes with things to do, links that
depend on what she did or said, several ends, and a change in the world that stays. `G.sys("byways")`
(`systems/byways/byways.gd`); data in `data/byways/`, words in `data/locales_client/byways.json`.

It reads `state.story` and `state.quests` and never writes them. The main quest stays the tracked one
(`quests.tracked_id()`) whatever is followed.

| Script (`systems/byways/`) | What |
|---|---|
| `byways.gd` | offers, taking up, setting aside, leaving, talking, following, map and journal rows, the save |
| `loader.gd` | reads the packs and checks each graph; a quest with a fault is left out with a warning |
| `run.gd` | one quest under way: its node, its variables, its objectives, what they built |
| `objective.gd`, `objectives/<kind>.gd` | the kinds of things to do |
| `cond.gd`, `effects.gd`, `places.gd` | conditions, effects and places as they are written in the data (the header of each lists every field) |
| `people.gd` | the eleven people: the journey's bodies with a hat, a colour and a place that follows their story; `pose: "sit"` seats one on a chair |
| `marks.gd`, `marks/<kind>.gd` | what stays: lamps, mills, a cloud, a footbridge, a garden … |
| `mail.gd` | letters that come back later, and the byways' own food |
| `sign.gd`, `easel.gd`, `timber.gd` | the slip of paper by somebody with an offer; the sketchbook over the view; the beams and planks of the broken bridge |
| `props.gd`, `props_farm.gd`, `props_road.gd` | their things, built in code with the finish of the world's dressing |

## The eight of the first part

| id | who, where | after | what she does | ends |
|---|---|---|---|---|
| `loose_pages` | Lucie, bread table on the knoll by the coast road (2071, 179) | the herbs of the apprentice quest | a recipe book has lost three pages: a gust to free one, standing still for one, chasing one; then three ovens at once | `whole`, `torn` (bread by salt, honey or neither) |
| `lantern_load` | Quint, the farm well (2104, 302) | `loose_pages`; 16:00–19:30, dry | carries six burning lanterns to the pier, hangs them where she chooses, brings a boat home by them after dark | `bright`, `few` |
| `mill_song` | Nora and her grandfather, the three mills (2228, −432) | the weather vane | hears which mill is out of tune, turns the sails to their notes, rides the tune up the wind | `day`, `night` (when the mills will play) |
| `more_sheep` | Bruno, the east fold (1257, −95) | the weather vane | brings nine sheep in before the rain, counts them, and there are ten | `keep`, `free`, `wet` |
| `two_bakers` | Mona and Bart, two banks of the brook (546, 344) | the apprentice quest | lays a bridge of timber, carries the one's bread over it to the other and back on her own feet, gets a loaded barrow across, and chooses whose bread goes first | `mona`, `bart`, `both`, `pudding` |
| `walking_stones` | Vera, the standing stones (197, −228) | the apprentice quest | sketches the stones, waits for night, follows one, reasons out why they walk | `hearth`, `pegs`, `myth` |
| `fog_post` | Pepin, the west road (−562, −296) | the apprentice quest; 3:30–8:00 | takes a postman through the fog: by the wood with wolves behind them, or by the quarry unseen | `quiet`, `told`, `mixed` |
| `borrowed_rain` | Cécile, the flower valley (−468, 338) | the honest answer of the apprentice quest | moves a rain cloud over six beds, returns the water as steam | `bed` (white, red, blue), `pool`, `thyme` |

What stays: Lucie's stall with the bread of that end; the lanterns on the pier or the slope, lit every dusk, and the boat
at its berth; three mills that turn and play by day or by night, and rising air over them; a cloud among the sheep (or a
wet fold), and rain drawn on the map a few hours ahead; a footbridge and a stall between the bakers; stones that
walk at night, over the field wall to the hollow at (184, −287), where they sleep round a warm stone or turn at the last
of five white pegs; a letterbox on the west road that brings nine letters over the next days; the garden as it grew, or a
lotus pond in the hollow beside it.

A failure is another way, never a wall: the loaves that fell in the brook are fished out and become a pudding, a lost
load is searched for over the water, letters scattered in the wood are gathered and sorted. The third miss brings the
node's hint, the fifth widens every tolerance by 1.6 (`objective.gd` `HINT_AT`, `EASE_AT`, `slack()`).

## Offers

A quest opens when its `offer.when` holds. Who has a word for her carries a folded slip of paper by the shoulder, seen
from 70 m; no arrow, no light. Before its hour or in the wrong weather the same person says when to come back. An end
unlocks the next ones as a rumour: a circle of 90 m on the map, a pin only for what wants to be found by map. No new offer
opens within 70 m of where the main story wants her, with foes near the giver, in a race, a scene or the eclipse. Three
can be under way at once.

Someone who waits for an hour lets her sit it out: the hours pass behind a dark screen (`rest`), and the clock of the
byways (`clock()`: play time and hours slept, 60 s to the game hour) goes with them.

Between episode one and its lake the story holds the sun at a quarter past four (`weather.gd`, `sky.lake_scene`). Lanterns,
stones and fog need an evening, so with a byway under way the day goes on from that hour (`weather.day_runs`,
`_run_day()`), and within 380 m of the lake the story has its afternoon back: the hours up to it pass in the dark.
`B.hour()` is the hour the sky shows; conditions read that one.

## Following

`state.byways.pinned`: `""` lets the game choose as before, `"main"`, an errand's id or a byway's id holds one. What is
taken up is followed. The tracker, the compass, the search card and the map pins speak of the followed one; the map
shows the places of the others quietly. The journal lists them under 路边的事 (`ui/screens/menu/roadside.gd`): who asked
and in what words, what is left, what came of it; there a quest is followed, set aside, taken up again or left. A quest
set aside keeps its node. A quest left can be offered again after a day; lasting changes it had made half way are
taken back.

## The save

`state.byways = {v, pinned, slept, day?, list: {id: {s, n, nt, nc, hold?, o, vars, end, t, runs, log, made}}, marks: {id: {n,
t, v}}, seen, rumours}` (`day`: the story's held sun has been let go; `hold`: game hours a
failure costs before the node opens). Written at every node and every finished objective, restored there with each objective's own progress
(`o`). A journey without the field starts with none; a quest or node that is no longer in the data lapses and may be
offered again.

## Writing one

A row in a pack of `data/byways/index.json`:

```
{ "id", "giver", "offer": {"when": cond, "start": node | "starts": {answer: node}, "dlg"?}, "vars"?, "keeps"?: [{"nodes", "timber"}],
  "nodes": { id: { "when"?: cond, "music"?: mood, "enter"?: effects, "all" | "any": [objective rows], "done"?: effects,
                   "next": [{"if"?: "var>=n" | [..], "to": node | "end:id"}], "fail"?: {"do", "to", "after_h"?}, "timeout"?: {"s", "to"} } },
  "ends":  { id: { "reward": {"dust", "items"}, "effects"?, "unlock"?: [ids], "rest"?: game hours } } }
```

An objective row has `k` (its kind; the script's header lists its fields) and may have `as` (its name, for its line in the
tracker), `if` / `only` (when there is nothing to do this time), `else` (what to do instead once it failed), `got` and
`do` (a line and effects when it is done). Kinds that can fail need an `else`, a `fail` of their node, or `safe`.

`keeps` says what she has built and still needs: loaded in one of its nodes, or taken up again there, the bridge lies as
she left it, with one beam or two.

Kinds: bake build call carry cast chase combo cross deduce defend escort fight guide herd listen load meet put restore rise
search settle sketch sneak spin talk tally tend trail visit.

Words: `byways.<id>.title | desc | place | said | rumour | n.<node> | o.<node>.<as> | hint.<node> | wait.<node> | end.<end> |
keep.<end>`, scripts `byways.dlg.<id>_offer | _soon | _on | _on_<node> | _aside | _later`. In a script `if=bw:var==x` reads
the run's variables and `do=bw:var=x` writes them.

`music` names one of the score's own pieces (`Score.EXPLORE`, `systems/audio/score.gd`): it plays while the quest is
followed and she is within 90 m of what there is to do, never over a fight or the main story. What she has to find by ear
(`listen`, `spin`) makes the music and the country step back as she comes near (`objective.gd hear()`).

A mark (`data/byways/marks.json`) is a place with pieces: prop lamps mills cloud stones stall letterbox garden footbridge
flock mist pool (`marks/<kind>.gd`, the header lists the fields). It is built within 160 m of her and freed beyond 190 m,
with `when` a condition or for good once an end has set it; a piece with `v` belongs to that variant only, `grass` keeps
the meadow off. `pool` measures the ground in 32 directions and lays the water as far as the hollow holds it.

Ground a quest needs free of trees and houses: the stones' way (186.5, −233) to (184, −287) with 8 m round its end, the
six beds round (−457, 338), the pond (−438, 353.5) with 8 m, the fold (1257, −101), both banks of the brook at (547, 340)
and (551, 361). `test_byways.gd` checks every place, prop and footpath in the data against trunks and walls.

A prop needs a shader with the game's own light (`render/look.gdshaderinc`): a plain `StandardMaterial3D` has no
ambient light here and turns black in the shade. `wool.gdshader` (clouds) and `still.gdshader` (wet soil, water
that lies still) are the two of this folder.

## Tests

`tests/test_byways.gd`: the data, the places against ground, water, colliders and the wind's passes, every lasting change
in every variant, every link of every quest by direct events, every node saved, loaded, set aside and left with nothing
left behind (nodes, hotspots, foes, parts, winds), following, the journal with real keys, offers, old saves.
`tests/test_byways_play_a|b|c.gd` play one way through each quest with real keys (`tests/byways/play.gd`, `lanes.gd`);
`-- --only=byways_play --byways=all` plays all twenty-seven, to every end.

## Real places

- The sheep of the fold (`systems/life/herds_sheep.gd`): dark faces and knees and the deep curl of the wool from the
  black-nosed sheep of the high Valais.
- The stones' pegs: the Pilgrims' Way to Lindisfarne, a line of poles across the sands that says where, and at what hour,
  one may walk.
- The flooded hollow of the flower valley: the turloughs of the Burren, meadows that fill after long rain and let their
  flowers stand in the water.
- The beds: the kitchen gardens of medieval priories, raised earth behind a low hurdle of woven hazel.
