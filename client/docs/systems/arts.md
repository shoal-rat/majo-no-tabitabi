# The five extra arts

Light wings, paper birds, sun magic, moon magic and the gathered light. The main road never needs them. Each has one
source in the world, a short scene in which it becomes hers, and a place nearby that asks for it. The spells themselves
(numbers, casting, damage) are described in [magic](magic.md), the flight in [player](player.md#wings-of-light).

| art | source | counted on the spells page | the place that asks for it |
|---|---|---|---|
| wings 光翼 | the first of the five [return bells](windbells.md) that wakes up | no, a hint | five feathers of light down the hill from that bell |
| shikigami 纸鸟 | 24 of the 48 stray stars | stars found, stars missing | five shy crumbs of stardust over her head |
| sun 光 | the cape's lamp and the keep's fire, both lit | fires lit, fires missing | the pierced hour plates beside the two beacons |
| moon 月 | the moon in the reed tarn on a clear night, or the byway `walking_stones` | no, a hint | two wells under a stone lid |
| kinkan 聚光 | the third guardian page won | pages won, pages missing | seven seals of ink round the stone of that page |

| script | what |
|---|---|
| `systems/spells/sources.gd` | `spells.sources`: what she has done, what is due, when a scene may begin, rewards, map pins, tips |
| `systems/spells/moments.gd` | the scenes: shots, what appears in her hands, on her back, between the pages |
| `systems/spells/tryouts/spot.gd` | base of a try-out: built within 190 m, dropped beyond 230 m |
| `systems/spells/tryouts/{feathers,crumbs,dial,well,seals}.gd` | the five try-outs |
| `systems/spells/tryouts/water_moon.gd` | the reflection in the tarn (a source, not a try-out) |
| `systems/spells/tryouts/stone_props.gd` | hour plate, ring, drawer, well, lid, basket, one mesh each |
| `systems/spells/paper_birds.gd` | the two birds: fight, fetch, formation, rest |
| `data/arts_sources.json` | counts, places, the feather lines |
| `data/locales_client/arts.json` | every word of this page |

## Learning one

The condition is read from the save (`wilds`, `flags`, `byways`), so nothing has to be counted twice. An event only says
when to look again: `wind:awake`, `wilds:star`, `wilds:solved`, `wilds:pageWon`, `byway:done`. An art that is earned waits
in `due` until she has stood on the ground for 0.8 s with nobody fighting, talking or racing. In the air a toast says that
something tugs at her. Then come two to four thoughts, each with its own shot, with the thing itself among them: the wings
open on her back, two pages of the notebook fold themselves into birds, a spark comes down into her palms, the moon rises
out of the water, three pages meet. The learn card follows and `arts:learned {id, at}` is sent.

A save that already meets a condition gets the art in `start()`, without a scene. So does a game that was closed while an
art was still due. What is due is looked up again before it begins, and a scene that a load cuts short gives nothing to
the save that was loaded: another save's debt is not paid here. After one scene the next waits until she stands still again.

`state.arts = {<art>: {at, tried}, spots: {<spot>: true}, caught}`, every field optional. `at` remembers which bell, page or
moon it came from and places the try-out.

## The places

Every one is answered with the art and nothing else, needs no fight, gives 30 stardust once and says a dry line. The wells
add a moon mochi, the plates a tin of sun tea. A pin stands on the map while the art is known and the place still waits. Plates and
wells stand there from the first day and stay; feathers, crumbs and seals go when they are answered.

- **Feathers.** The ledge below the bell and five points lie in the data; heights follow the ground and the fall of a glide
  (2.3 m for every 9.5 m), never less than 1.7 m over the grass. Only a gliding witch takes them, within 3 m. Each rings a
  note higher, and what she has taken stays taken, so a second jump only fetches the rest. The five lines run over the
  meadow at the post road, between the pines above the snow, along the rim of the gorge at the pass, over the southern
  terraces and down towards the sea. Where a crown stands in the way by now, the whole line swings about the ledge, up to
  34°, until it has 1.5 m of room (`_find_way`): the island may be replanted without a word to this file.
- **Crumbs.** They gather where she learned the art, later wherever she sends the birds up outside a fight. They keep 3.2 m
  from her on foot and on the broom, and hold still for a paper bird.
- **Hour plates.** Light that falls through the ring lands on the plate; one hour is a star of copper. By day the real sun
  draws a spot that never gets there. Her own light hangs 3.1 m over her feet, so she has to stand across from the star, the
  spot falling 0.6 times as far on the other side. With sun magic selected a faint spot shows where it would land from here.
  0.35 s on the star opens the drawer.
- **Wells.** The lid weighs 240 kg and is a real body. Pushing gives a line and nothing else. Lifted with moon magic and
  carried 1.25 m aside, it lets the board under it come up with a basket. She may set it down or throw it.
- **Seals.** One struck alone is drawn again by the other six after 1.5 s; only the pillar strikes all seven. Inside the
  ring the gauge fills by itself in 7 s, so nobody has to look for a fight first.
- **The moon in the tarn.** It lies there at night with a clear sky. It goes to pieces when somebody walks about, and comes
  to a witch who stands still at the edge. After 1.6 s before her she may reach for it.

## Moon magic

`arts.moon_target()` is what the moon would lift now: the loose thing or small foe under the crosshair, else the first one
near the line she looks along, within 15 m. A glint marks it while moon magic is selected. It lifts craft parts that are not
tied to anything, bodies marked `moon`, and foes with a radius under 0.75 m that are no bosses and not anchored. It leaves
alone what weighs 450 kg or more. The thing floats 2.3 m before her for 4 mana a second (by day more than that comes back,
at night a full bar lasts about 40 s) and bumps into walls instead of passing them. {cast} throws it at 34 m/s, {attack}
sets it down. The thread needs the same hand, so aiming it drops the moon.

## Paper birds

Two birds for 30 s (35 mana, 12 s pause). In a fight each darts at the nearest foe within 18 m every 1.4 s for 10 damage.
Otherwise they fetch pickups she can use and cannot reach. They keep formation beside the broom, settle on her hat or her
hair when she stands still for 2.4 s, and never touch a foe that has not noticed her. Another system can give them errands:
append an object to `spells.arts.birds.keepers` with `bird_seek(from, reach)`, `bird_carry(thing, pos)` and
`bird_give(thing)`. `collect` and the crumbs do.

## Keys

Tap {thread} throws the star thread, hold it 0.35 s to call the birds. Tap {rewind} lights the past, hold it for the pillar.
The rules of the shared keys are in [craft](craft.md#shared-keys).

## What the places were taken from

The hour plates come from the Jantar Mantar in Jaipur and from the pierced gnomons of Italian churches (San Petronio in
Bologna) that throw a spot of sun along a line in the floor. The wells are dressed kerbs like the *vere da pozzo* of Venice.
The wings follow the spread wing of a barn owl and the gilded wings of Fra Angelico's angels. The birds are folded, not
drawn: one sheet, a crease for every edge.

## Cost

Nothing of this is built away from its place. The water moon, the crumbs and the feathers draw one quad or small mesh each.
A plate or a well is one mesh with one collider. Wings: one mesh, one surface, at most 2,200 triangles. Birds: one mesh each.

## Tests

- `test_arts.gd`: a new journal knows none and says why; a save that has done it all knows them on load without a word; one
  star, fire or page short is short; every source is earned in play, read through line by line and put on the card; nothing
  happens in the air or in a fight; the page of spells counts for her; the save goes through JSON.
- `test_tryouts.gd`: every place is played with the keys on the island as it is, all five feather lines flown in one glide,
  and laid anew round a tree planted in their way; no tree stands in a well or a plate.
- `test_key_split.gd`, `test_light_wings.gd`, `test_magic.gd`: the keys, the flight, the spells.
