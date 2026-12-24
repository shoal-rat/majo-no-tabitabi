# Errands: roadside errands, travellers, their props

Round 3 port of the web's errands (web `src/gameplay/errands.js`, `errands-npc.js`, `errands-props.js`; data
`src/data/errands.js` → `data/gen/errands.json`; words and dialogue scripts `gameplay.errands.*`). Same rules and
numbers as web 2.1.0.

| Script | What |
|---|---|
| `systems/errands/errands.gd` | `G.sys("errands")`: state, offers, talking, the stove, set dressing, providers |
| `systems/errands/travellers.gd` | `ErrandTravellers`: the six errand travellers and a ferry operator (journey-cast Actors, recoloured) |
| `systems/errands/hat.gd` | `ErrandHat`: er_hat's hat on the wind |
| `systems/errands/ford.gd` | `ErrandFord`: er_ford's ford, ice sheet + slab, the carter's crossing |
| `systems/errands/props.gd` | `ErrandProps`: hat, easel, seat, stove, cart (sculpted GLBs), the ice sheet (built) |

## The five errands

| id | giver (landmark) | steps | needs | reward | keepsake |
|---|---|---|---|---|---|
| `er_letter` | marta (farm_north) → greta (farm_west) | deliver, reply | | 90 dust, 2 dango | recipe |
| `er_hat` | otto (swing_oak) | chase, return | | 70 dust, 1 dango | sketch |
| `er_stove` | hanna (shepherd_hut) | light, warm | fire | 60 dust, 3 dango | |
| `er_ford` | tomas (the ford's near bank) | freeze, across | ice | 70 dust, pumpkin, 3 apples | |
| `er_stars` | ilse (shrine_cityroad) | stars (6), tell | flag majo_named | 80 dust, sun tea | jar |

- Travellers are out only with the broom; a new offer steps aside while the tracked main-quest step's target is
  within ERRAND_CLEAR 220 m of them (a running errand keeps its traveller). Talk = the story's dialogue
  (`gameplay.errands.dlg.<id>_offer|_wait|_<last step>|_after`), {interact} within 2.8 m, not during a race, a scene,
  the spar or the finale. Without the needed spell she only hears the trouble. A talk cut off half way (she leaves for
  the title) settles nothing: no errand accepted, no step taken, no reward.
- **er_hat**: the offer's line `do: errand:hatOff` (a dialogue hook) tears the hat off; it rides the wind along
  HAT.path (7.2 m/s, wobble, the elements' wind), shies from her hand within 7 m (dodge 11), a wind spell whose line
  passes within gustR 3.2 (+6 %/m, reach 48 m) carries it back toward her for 1.6 s; uncaught after 80 s it settles in
  the snag at moor_snags. Caught within catchR 2.6 (catchBroom 3.3 on the broom). Done → back on his head (bone
  attachment).
- **er_stove**: a `lantern` reactor (material metal) — fire lights it (flame + glowing door + steam from the pipe);
  accepted while it already burns, the step moves on at once.
- **er_ford**: the crossing line runs square to the east brook through its deepest point near FORD (513, 358); the
  water's edges come from the terrain. Ice on the water (a `prop` reactor, material water) lays the ice sheet and a
  walkable slab for 45 s (held while he crosses); the carter pushes his cart across at 1.4 m/s; the step moves on.
- **er_stars**: counts the wilds' stray stars (`wilds.star_count()`, else `state.wilds.stars`), moves on at 6
  (`wilds:star`); the last talk reads the note `gameplay.wilds.note.1` aloud.

## The lamp at the reed ferry

`systems/errands/ferry.gd` places a short scene on the gravel shore where the east brook runs into the Mirror
Lake (x 422, z 356.7), its other bank 32 m across. The ground there comes from the map's generator, which keeps the
baked ground of data only and not of code: `test_ferry.gd` checks that the shore is dry and the water open. Look for a
boardwalk, a boat and a drifting orange light. Walk east along z 356 to reach the ring from the bank, aim
wind at the lamp from within 24 m, or use the learned [star thread](craft.md). The gust follows a 2.65 s
curve with ripples. The thread lifts the light over 1.85 s. Nera reacts to the method, and a light answers
from the far shore. The scene works in either encounter order and adds no required errand or payout.

`flags.journey_ferry` stores a first sighting (`seen`), conversation (`promise`), pickup before or after
meeting Nera (`found` or `held`), or the outcome (`walk`, `wind`, `thread`). A reload during a cast restores
the last stable state. `journey_ferry_at` and the optional `met_at` field on older errands use play time for
the [bookmark](ui.md#journal-bookmark). Check `test_ferry.gd` for pickup, dialogue, reloads and both spells.

## The two lodgers

The pinned request outside the hotel is an optional short detour on the way to
the bookseller. Start outside the hotel in the second episode. Go east along
the same side of the street, turn left and look for green and blue awnings.
The pear and book signs flank the turning. The same bird printed on the
request hangs over the bend. A call comes from the eaves 10.85 m before the
ledge. A strip of the baker's blue shawl is caught on a hook.

The hotel notice inside still belongs to the main story. This one sits
outside, has low interaction priority, and asks for an explicit second choice.
Decline, skip, check the hooks first, or walk past. No fee, clock, level,
ability unlock, reward roll, required leg, or tracker slot is involved.
The three street residents have a line for the walk out and another for
the walk home. Only the lane entrance goes on the map. The journal tucks
the folded directions, then a memory of the visit, into keepsakes.

- `guild.gd` owns the interaction and the optional `flags.inn_martins`.
  A missing flag is a fresh notice. `out` moves the timber off the board.
  `home` puts the nests on the wall and a thank-you picture back at the inn.
  Commit when the player hangs the shelf, so skipping a caption or reloading
  never loses the result. A loaded slot invalidates pending dialogue choices.
- `bulletin.gd`, `book_lane.gd` and `shop_lane.gd` build the notice, two
  sides of the turning, corner mark and eaves. The ash and coloured shutters
  take their cues from [Eguisheim](https://www.touropia.com/gfx/b/2016/12/Eguisheim.jpg)
  and its [window boxes and shaded bends](https://lion-tours.de/media/2/2345/elsass-frankreich-eguisheim_md.jpg).
  The flower boxes and cap have separate contacts above the old plinth.
  Build the street in seventeen sections during the approach. The eaves use
  the outer lip for interaction so the natural turn past the window boxes
  brings the hooks within reach.
- `martins.gd` models a pair under the soffit. The deep blue wings, short
  tail fork and white rump follow a [house martin photograph](https://avise-birds.bio.uci.edu/passeriformes/hirundinidae/delichon_urbicum/images/2homa.jpg).
  The [RSPB account](https://www.rspb.org.uk/birds-and-wildlife/house-martin)
  informed the raised pellets and small, high opening of a closed mud nest.
  Two independent arrivals, folded wings at rest, a single banking circuit
  by the second bird and a synthesised short call keep the ledge inhabited.
- `tests/test_inn_board.gd` includes reaching either site first, accepting,
  declining, interruption, restored slots, the return picture, camera framing
  and the original story and save invariants.

## Travellers

Journey-cast bodies (innkeeper, mother, father, examining witch) as full Actors, every material whose name matches a
tint rule multiplied by its colour (own copies; Look's converted materials stay shared). Threaded load within
NPC_NEAR 140 m, let go beyond NPC_FAR 165 m, face her within 7 m (not sitting or walking). The cast asks
`errands.npc(id)` (actor, pos, pos_of()) and `errands.name_of(id)` for ids it does not know, so dialogue frames and
names them. Any system can bring people of its own the same way: append itself to `cast.hosts` (the [pedlar](wilds.md#shops)
also reuses `ErrandTravellers` for his body). Seen within 90 m → `state.errands.seen` (map pins for open offers).

## State, events, providers

`state.errands = {list: {id: {s: active | done, step, v}}, keep: {id: 1}, seen: {npc: 1}}`; mid-states (the flying
hat, the ice, the crossing) are not saved — a reload puts the hat in its snag / her hands and the carter on the bank
his step says. Events `errand:accepted {id}`, `errand:step {id, step}`, `errand:done {id}`.

```gdscript
var E = G.sys("errands")
E.state(id) · E.step_of(id) · E.is_open(id) · E.accept(id) · E.advance(id) · E.complete(id, {silent})
E.talk(npc)               # coroutine: the dialogue for that traveller's errand
E.markers()               # story's map provider: open offers (seen), the running errands' next targets
E.tracker()               # quests' HUD tracker: the nearest running errand within TRACK_NEAR 700 m (always when free);
                          # the stray stars have no one place: over a running quest only while a star is within 105 m
                          # the one she follows in the journal comes first, none while she follows the main quest
E.journal()               # {list, keeps, done, active, of}
E.npc(id) · E.name_of(id) (both also know the people of the byways) · E.seen(id) · E.target(id) · E.resolve_at(lm, rec) · E.refresh_blocked(target?)
E.hat · E.ford · E.stove · E.travellers
```

Rewards go through `wilds.grant` when the wilds system is there, else `collect.spawn_pickup`, else the inventory.
Placement records resolve through `wilds.resolve_at` when present, else locally (landmark x, z rotated by its angle;
y modes h / h0 / abs).

Tests: `tests/test_errands.gd`: data and homes, the ford geometry, travellers (broom, flag, load, tint,
facing, let go, cast lookup), the letter through the real dialogue with pay and keepsake, the hat (hook, gust, catch,
snag after a reload, back on his head), the stove (no fire, fire lights it, already burning), the ford (ice, slab,
crossing, thaw), the stars count, blocking by the story's target, markers / journal / tracker.
