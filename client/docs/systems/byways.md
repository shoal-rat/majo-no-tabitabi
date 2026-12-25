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
| `people.gd` | the people: the journey's bodies with a hat, a colour and a place that follows their story; `pose: "sit"` seats one on a chair; where somebody stands the grass is trodden down |
| `marks.gd`, `marks/<kind>.gd` | what stays: lamps, mills, a cloud, a footbridge, a garden, a boat, a choir … |
| `jobs.gd` | the day work on the two boards: which slip is up, what it pays |
| `mail.gd` | letters that come back later, and the byways' own food |
| `lens.gd`, `strip.gd`, `flash.gd` | the close look at something in her hands (it ends by itself when she is hit, falls or is no longer there); the slip of paper low on the screen for what the hands keep in step, or for a sentence in pieces (`torn()`, the [winds](winds.md)' letter); signals of light |
| `rider.gd`, `beast.gd`, `ghost.gd` | somebody else on a broom, or on foot (`foot`, `clip`); a stag or a dog; prints in the grass of something nobody sees |
| `sign.gd`, `easel.gd`, `timber.gd` | the slip of paper by somebody with an offer; the sketchbook over the view; the beams and planks of the broken bridge |
| `props.gd`, `props_*.gd` | their things, built in code with the finish of the world's dressing (`Props.make(name, arg)` finds the file) |

## The nineteen

The first eight:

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

The five that go on from them:

| id | who, where | after | what she does | ends |
|---|---|---|---|---|
| `blue_tail` | Lotta the seamstress, a roof terrace of the City of Magic | the repair in the magic quest; 6–19 | a blue-tailed magpie has eleven thimbles: a chase over the roofs, or the trail of feathers it loses; the thimbles are its chicks' cups; things to trade for them, and then the bird wants a race | `taken`, `swapped`, `guests` |
| `three_sketches` | Otto, the old oak on the moor | the errand of the hat; the lake behind her | three drawings that wait for their moment: birds at dawn, a rainbow in the spray, a fish that leaps by night | `figure`, `plain` |
| `shy_boat` | Simon, the south cove | `lantern_load`; 6–20 | gets a man over the bay (raft, ice, thread or broom), then stands still and looks the other way until a boat with painted eyes dares to come | `loose`, `own` |
| `white_crown` | Ruben, the grass east of the stone gate | the apprentice quest; 6–20 | three signs, then a stag that butts everybody: an ice thorn sits in its antler. Beaten down, or tired out and thawed free | `calm`, `felled` |
| `hive_ledger` | Etta, the bee garden in the west | the magic quest; 7–17 | warm fog over a swarm (water and fire on one spot), three bees' dances read off a pane of glass, the swarm followed to one of two homes | `wild`, `box` |

And six where the map was empty, on the coast and high up:

| id | who, where | after | what she does | ends |
|---|---|---|---|---|
| `good_night` | Yvonne, the beacon keep on the north-west ridge (−2187, −1012) | the magic quest; 20:42–24 | a lamp that says good night to the next mountain in long and short; an answer that comes from nobody; a flight across the valley to a hut whose keeper left a clockwork | `truth`, `same` |
| `yesterday_fish` | old Bern, the cliff over the sea fog (676, −1009) | the apprentice quest; 5–18 | fishes with a line of starlight in the fog, where what people lost yesterday drifts, and once a sentence | `come`, `keep` |
| `crossroad_soup` | Tobias, the old crossroads in the southern moor (921, 665) | the apprentice quest; 6–20 | three things that come out of the ground for water, wind and fire; something of her own for the pot; the fire by hand | `leave`, `stay` |
| `tide_choir` | Constance, the river mouth of the south coast (−180, 748) | the magic quest; 8–19:24 | conducts six seals, one of them late; walks out to hear why (it is far off, and sound is slow); then the concert at sundown | `first`, `near` |
| `unseen_dog` | Ludwig, the empty meadow in the north-west (−1524, −737) | the apprentice quest; 6–20 | throws a stick for something that leaves only prints, chases it, and makes it rain | `seen`, `bell` |
| `borrowed_sun` | Greta, a hamlet in the shade under the great eastern rock (957, −809) | the magic quest; 9–15:12, clear | lays the noon sun from a mirror on the rim into a mirror in the yard, and from there on a bench or into a boy's window | `bench`, `window` |

What stays of the first eight: Lucie's stall with the bread of that end; the lanterns on the pier or the slope, lit every dusk, and the boat
at its berth; three mills that turn and play by day or by night, and rising air over them; a cloud among the sheep (or a
wet fold), and rain drawn on the map a few hours ahead; a footbridge and a stall between the bakers; stones that
walk at night, over the field wall to the hollow at (184, −287), where they sleep round a warm stone or turn at the last
of five white pegs; a letterbox on the west road that brings nine letters over the next days; the garden as it grew, or a
lotus pond in the hollow beside it.

What stays of the others: a line on Lotta's terrace with something lost and found every morning; three framed drawings under
the oak; a boat with eyes in the south cove that takes her out to the arch under the cliff; stags that let themselves be
stroked once a day (or a cart that sells white powder); honey from the hollow oak or from a blue hive at the west farm, and the
same jar in the shops of the City of Magic; two lamps that say good night to each other every evening and a cup of tea; a cast
into the fog a day; a bowl of soup a day, never the same twice; a concert at every sundown with applause from over the water; a
dog, or its prints and a bell, at her side on that meadow, and a stick to throw; sun on a bench with flowers, or shadow plays on
a curtain, on every clear noon.

`borrowed_sun` needs the great rock at (957, −760) that comes with the new relief: without it the yard has its own sun.

## Day work

Two notice boards: at the corner of the inn in the City of Magic (after the first broom race) and by the bakery of the home
town (after the apprentice quest). Each has two slips a day, new ones at five in the morning; of the inn's three jobs one stays
away each day. Each job has three ways that take turns, and is offered only after the story has used what it asks for. A job is
a byway with a `job` row (`data/byways/jobs.json`): the board gives it, it has its page in the journal while it is under way, and
it can be taken again the next day.

| id | board | what, and its three ways |
|---|---|---|
| `job_trays` | inn | the trays of the magic quest again: near, low under the bridges, high to the balconies. The wind rises with every day she has won; each cup still on the tray at the end pays 6 more |
| `job_roofs` | inn | a race on brooms against a child of the roofs: round the rooftops, through the canyon and up the bell tower, down from the bell. The child flies 4 % faster after every win of hers, at most 16 % |
| `job_stones` | inn | the jeweller's test of the magic quest, longer: two trays of five stones, each kind tried with four to six elements in the order it came into the world, and the tracker's line tells that story in words (amber and opal, thunder stone and agate, crystal and diamond); at the last one the glass cracks |
| `job_geckos` | home | the geckos of the apprentice quest in other hiding places round the yard: four, five, or by night with a small light |
| `job_lunch` | home | two things that come out of the ground only when they are asked the right way, something of her own that has no business in a pot, and the fire under it by hand |

The purse (`jobs.gd`): 40 stardust the first time she does a way, 10 after that, never more than 60 a game day. The three
variants of the ring courses (`trials.md`) are paid out of the same purse. Main story and guild pay are not touched.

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

`state.byways = {v, pinned, slept, day?, list: {id: {s, n, nt, nc, hold?, o, vars, end, t, runs, log, made, day?}}, marks: {id: {n,
t, v}}, seen, rumours, jobs?: {day, dust, n, won}}` (`day`: the story's held sun has been let go; `hold`: game hours a
failure costs before the node opens; a job's `day`: the day it was last done; `jobs`: the purse of the day, how often each way was
done and won). Written at every node and every finished objective, restored there with each objective's own progress
(`o`). A journey without the field starts with none; a quest or node that is no longer in the data lapses and may be
offered again.

`start()` runs before the journey is on, under a sky that does not know its hour yet. So what is under way goes on one
frame of the journey later (`_go_on()`): first everybody stands where their story has them, whoever is in sight included,
then the nodes are set up again. What had been begun stays begun, whatever its `when` says by then.

## Writing one

A row in a pack of `data/byways/index.json`:

```
{ "id", "giver", "offer": {"when": cond, "start": node | "starts": {answer: node}, "dlg"?}, "vars"?, "keeps"?: [{"nodes", "timber"}],
  "nodes": { id: { "when"?: cond, "holds"?: true, "music"?: mood, "enter"?: effects, "all" | "any": [objective rows], "done"?: effects,
                   "next": [{"if"?: "var>=n" | [..], "to": node | "end:id"}], "fail"?: {"do", "to", "after_h"?}, "timeout"?: {"s", "to"} } },
  "ends":  { id: { "reward": {"dust", "items"}, "effects"?, "unlock"?: [ids], "rest"?: game hours } } }
```

An objective row has `k` (its kind; the script's header lists its fields) and may have `as` (its name, for its line in the
tracker), `if` / `only` (when there is nothing to do this time), `else` (what to do instead once it failed), `got` and
`do` (a line and effects when it is done). Kinds that can fail need an `else`, a `fail` of their node, or `safe`.

`holds`: the node's `when` is asked all the time, not only at its beginning. When it is over (the sun has left the
mirror) the node waits for the next time, as it does before the first.

An objective is near, and moves, within 220 m of what it has pins or a circle for, and everywhere while its byway is the
followed one. Whatever goes along with her (a swarm, a string of lanterns) says where it is in `along()`: it is always near.

`keeps` says what she has built and still needs: loaded in one of its nodes, or taken up again there, the bridge lies as
she left it, with one beam or two.

Kinds: bake beam build call carry cast chase combo cook cross dance deduce defend escort ferry fetch fight fish follow forage
geckos guide herd hunt listen load meet moment perform put race restore rise scene search settle shy signal sketch sneak spin
stones talk tally tend trade trail tray visit. The header of each script says what it wants and what it takes.

`data/byways/sketches.json` names one thing of each quest: the journal draws it in the margin of the quest's page, ink and a thin
wash, from the prop itself (`ui/screens/menu/margin_sketch.gd`).

Words: `byways.<id>.title | desc | place | said | rumour | n.<node> | o.<node>.<as> | hint.<node> | wait.<node> | end.<end> |
keep.<end>`, scripts `byways.dlg.<id>_offer | _soon | _on | _on_<node> | _aside | _later`. In a script `if=bw:var==x` reads
the run's variables and `do=bw:var=x` writes them.

`music` names one of the score's own pieces (`Score.EXPLORE`, `systems/audio/score.gd`): it plays while the quest is
followed and she is within 90 m of what there is to do, never over a fight or the main story. What she has to find by ear
(`listen`, `spin`) makes the music and the country step back as she comes near (`objective.gd hear()`).

A mark (`data/byways/marks.json`) is a place with pieces: prop lamps mills cloud stones stall letterbox garden footbridge
flock mist pool nest boat stags comb beacon angle choir mirror shade dog board (`marks/<kind>.gd`, the header lists the fields). It is built within 160 m of her and freed beyond 190 m,
with `when` a condition or for good once an end has set it; a piece with `v` belongs to that variant only, `grass` keeps
the meadow off. `pool` measures the ground in 32 directions and lays the water as far as the hollow holds it.

Ground a quest needs free of trees and houses: the stones' way (186.5, −233) to (184, −287) with 8 m round its end, the
six beds round (−457, 338), the pond (−450.5, 321.5) with 8 m, the fold (1257, −101), both banks of the brook at (547, 340)
and (551, 361). `test_byways.gd` checks every place, prop and footpath in the data against trunks and walls. The planted
woods keep 12 m from every point in `data/byways` (`tools/map/gen-woods.mjs` reads it): plant them again after a place
has been added or moved, or a willow hangs over the choir.

A prop needs a shader with the game's own light (`render/look.gdshaderinc`): a plain `StandardMaterial3D` has no
ambient light here and turns black in the shade. `wool.gdshader` (clouds), `still.gdshader` (wet soil, water that
lies still), `gem.gdshader` (cut stones), `picture.gdshader` (the framed drawings) and `pale.gdshader` (somebody who is
not quite there) are the five of this folder.

## Tests

`tests/test_byways_load.gd`: a journey left in the middle and gone on with through the real Continue: the hour, whoever stood
beside her, the postman on his road, the barrow, the ovens; and the bakers' timber after some of it broke. `tests/test_byways_hands.gd`: what no plan of the lanes does:
another byway followed on the way, a step while she listens, an hour that passes, ice that begins a step off the rock.

`tests/test_careless.gd`: the same hands, but in the middle of every objective she does something else first (`tests/careless/acts.gd`:
flies 300 m off, opens every page, saves and loads, dies, lets eleven hours pass, takes up another byway, sets this one aside,
talks to somebody else, casts everything, presses every key, sits down at a fire, leaves in the middle of the words) and must still
be able to finish, with all the timber she builds with. The suite plays three quests with three acts; its header names the sweeps over all byways, the three chapters
(between their scenes and inside those that wait for her hands) and every prompt of the island.

`tests/test_byways.gd`: the data, the places against ground, water, colliders and the wind's passes, the air from ring to
ring of every race (hers as wide as she is, and the other one's curve), every lasting change
in every variant, every link of every quest by direct events, every node saved, loaded, set aside and left with nothing
left behind (nodes, hotspots, foes, parts, winds), following, the journal with real keys, offers, the boards and their purse, old
saves. `tests/test_byways_play_a … j.gd` play one way through each quest and each job with real keys (`tests/byways/play.gd`,
`lanes.gd`); `-- --only=byways_play --byways=all` plays every row, to every end.

## Real places

- The sheep of the fold (`systems/life/herds_sheep.gd`): dark faces and knees and the deep curl of the wool from the
  black-nosed sheep of the high Valais.
- The stones' pegs: the Pilgrims' Way to Lindisfarne, a line of poles across the sands that says where, and at what hour,
  one may walk.
- The flooded hollow of the flower valley: the turloughs of the Burren, meadows that fill after long rain and let their
  flowers stand in the water.
- The beds: the kitchen gardens of medieval priories, raised earth behind a low hurdle of woven hazel.
- The hamlet without sun: Rjukan in Norway and Viganella in the Antrona valley, two places behind a mountain that set mirrors on
  the slope above to have a patch of sun on the square in winter.
