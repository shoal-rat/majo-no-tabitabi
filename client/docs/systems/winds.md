# Winds: the air that carries her, and what crosses her way

`G.sys("winds")` (`systems/winds/winds.gd`), data `data/winds.json`, words `data/locales_client/winds.json`, state
`save.state.winds` (`tops`, `met`, `sky`; made on first use, so an older journal needs nothing). A long flight has air in it
that goes up and down, and now and then somebody else who is up there.

| Script (`systems/winds/`) | What |
|---|---|
| `air.gd` | every number, pure: warmth by the hour, slopes, cold water, valleys, what the broom takes, how one circles |
| `winds.gd` | which places are warm now, what the air does at her place, the first time up to a top, the journal pages |
| `signs.gd`, `column.gdshader`, `breath.gdshader` | how one sees and hears it: birds, seeds and strokes, the clouds, breaths of wind on slopes and in valleys; coat, sound and lens |
| `heap.gd`, `heap.gdshader` | clouds one can fly up to: round lobes on cards, worn by the sky's own cloud volume, in the sky's colours; under a closed deck no sun finds them and they are rags of its own slate |
| `sky.gd`, `crossings/<kind>.gd` | the six things that cross her way, one at a time |

## The air

Lift is in m/s. `under(pos)` is the whole wind at a point (the elements' wind with the terms below); the wings use it as it
is, the broom through `broom_air()`.

| Source | When | Lift | Where |
|---|---|---|---|
| warm ground: 29 columns (`data/winds.json` `spots`) | the sun an hour behind it, 9:00–17:30, open sky, no rain; what is warm by itself (kiln, springs, mountain, the mills' song) all day and night at 75 % | 8.5 in the middle, nothing at the rim; goes round once for each 0.22 it goes up | radius 11–34 m, 48–320 m high |
| a slope the breeze runs into | steeper than 16 % | up to 4.5, −1.2 behind the crest | up to 45 m over the ground |
| a brook's valley | by day up the valley, at night down to the sea | 1.6 sideways, none up | 130 m either side |
| cold water | after dark | −2 | up to 40 m over it |

In a town the houses break it up to their roofs (`still`); in a race, a lesson, a spar, a story scene and where a wind bell
still sleeps there is none (`calm`), nor on the way of the light wings' five feathers while they still hang
(`spells.sources.wants_calm`): they are laid out for a plain glide.

**On the broom.** She takes at most +8 and −1, half of it when she stands still, 15 % while she is told to go down, and none
of it within a metre of the ground (a landing stays a landing). Wind only ever pushes her aside, never along: a way from
here to there takes as long as it did (see "How long ways take"). Leaning to one side in a column turns into a circle
inside it (`Air.round_turn`: tangent to a ring at half its radius, opening when she is too far in, closing when too far
out, never against her lean). She leans right into it however slow the circle is, comes no further out than three quarters
of the radius on the first turn and settles at 0.38 of it after four seconds, in the narrowest column (22 m) as in the widest;
the lens comes round with her, she slows to the pace of the ring (6–12.5 m/s) and goes up 7 m/s without the climb key. Lift
of 3 m/s and more gives 4 mana a second back unless she boosts. In a fight a step aside stays a step aside.

**On the wings** the same circle holds, and it is the only way up there is: 2.3 m/s of sink against 8.5 of lift, and stamina
comes back while the air carries them (4 a second more than they cost). From a top she glides four metres for each she comes
down, 25 s on a full breath: 240 m round the column lie open to her.

## How one sees it

A stranger has to read it as air from 200 m, without a glowing pillar and without a ring.

- Birds that go round in it, wings still, a little higher than she is wherever she is (`KETTLE`, `OVER`): storks over
  meadows, eagles over rock, gulls by the sea, crows over fields and roofs. They never get smaller than 24 mrad.
- What lies about goes up in two loose ribbons from the foot: seeds, petals, heather, leaves, chaff, dust, ash; pale strokes
  beside them. One MultiMesh for the three nearest columns; the shader works a copy's place out from its number, and three
  uniforms follow when something changes. A column keeps its third of the copies and its birds for as long as it is in
  sight, and another one takes them only when it is 60 m nearer (`STAYS`); either way they come and go within 1.2 s (`FADE`).
- The strokes go round more than up and have a wave in them: a line that only climbs is a scratch on the lens for somebody who
  hangs in it at a slant, and an arc at her own height is a straight line. From outside each bows towards the one who looks (up
  when it is over her, down when she is over it), and one sees only those that pass before the column (on its other side they
  run the other way, and crossed strokes are hatching); from 60 m on they grow fainter,
  from 90 m on thinner, beyond 380 m there are none. Round her they are shorter, and three in five turn over once; those fade
  out by 87 m (a loop made smaller instead is a bump). All are gone within 7 m of the lens.
- Strokes, seeds, breaths and the storm's curtain of rain have `render_priority` 1: the crowns of the trees are drawn as glass
  too (alpha to coverage), and would come out over whatever stands before them.
- A small cloud over each of the six nearest, larger with the sun, from 1700 m off. Round her feet the grass leans in when
  she stands at the foot of one.
- The birds' cries within 260 m. Inside, two of them come over and fly before her on her circle.
- She banks, the coat lifts, the wind in her ears opens, the lens leans back. At the top (80 % of the height) it opens wide
  for four seconds, stray stars within 900 m are marked, and the place has its line in her voice, once.
- On a windward slope short breaths of wind run up from below her and over the edge: three strokes that wind loosely round
  one another, waver, and curl over once on their way, fainter close to the lens, a few seeds and leaves among them. Along a
  brook they go with the wind of its valley, lower, slower, fewer.
- What to do in a column she is told in one line, at the first and, as long as she only flies straight through (four seconds;
  seven count as having stayed), at two more of them, 45 s apart at least.

## What crosses her way

`sky.gd`: after 40 s of flight the first, then one every 75–140 s of flight, in turn (a shuffled bag; the same kind not again
within seven minutes of flight, for a night has only two to choose from). Never under 14 m,
never where `byways.quiet_at` says no (story scenes, eclipse, within 250 m of the story's goal, foes near), never within
250 m of an open byway's goal, never in a town, a fight, a race. All six end by themselves when she does not care. Where they
have no place any more (a race, a spar, the border of a sleeping wind bell) they go the way they go by themselves (`part()`):
the geese call and turn away, the storm rains itself out, the wind takes the rest of the letter; a kite she has by its string
stays with her. Only a scene or a journal opened again takes them away at once (`leave()`). The day's purse is 60 stardust for
all of them together (`PURSE`).

| Kind | When | What she sees and does | What it gives |
|---|---|---|---|
| geese | dry; at night with a clear sky | they come up from behind, honking, and keep level 8.5 m to her right for 18 s; the short arm has a place free between two threads of air. Four seconds in it and they turn towards something she has not found (within 900 m) | 4 mana a second in the line; the way there |
| kite | day, dry | a red paper kite against the sky with a loose string, a child running after it through the grass (26 m, then it is out of breath). Twelve seconds to have it by the string (3.6 m), then back down to the child, who comes to meet her | 15 stardust, and a byway's rumour if there is one left |
| sparks | clear nights | a slow fireball crosses the sky and breaks; its five pieces hang there and come down one after the other before her, a tone higher each (6 m) | 3 stardust each |
| storm | cloudy, or afternoons | one cloud a quarter of a kilometre wide with its own rain: round it or through it. Feelers show 1.2 s ahead where it strikes (6.5 m, 18 damage); three to five drops of glass hang in it; its middle lifts 6 m/s | 4 stardust a drop |
| courier | 6:30–19:30, on the broom | the ring courses' letter carrier draws level and names the next landmark (460–920 m): first there rings the bell. She flies 16.3 m/s, a little slower when far ahead, a little faster when behind, and names no place with land more than 45 m over her on the straight way there | 20 stardust, or a rumour; half a gingerbread when the purse is empty |
| letter | not at night | four pieces of a torn letter in a whirl of shreds, one after the other; the words come together on a strip | a byway's rumour and its place on the map; else a stranger's letter |

The storm has the weather system's own rain, light and wet ground under it (`weather.cell`).

A kind she has met has its page under "见闻" in the journal (`journal()`), the warm air with the list of tops she has been
up to.

## How long ways take

The same pilot (30 m over the ground, no boost) without and with the winds, in seconds: the road from home to the City
297.7 / 297.6, the way south of it 279.3 / 278.6, from the north coast back to the farms 271.7 / 270.5. Lift is height and
not speed: a column of 170 m takes 14 s to its top and the dive from there wins four or five of them back.

## What the wings reach

On one breath from the top of a column, over whatever lies between:

| Column | High places |
|---|---|
| `bay` | the meadow of the eastern floating isle (178 m over the sea) |
| `organ` | the rim of the old quarry (41 m over its floor) |
| `charcoal`, `fields_south` | the crown of the swing oak |
| `lake` | the southern cairn, and a stray star 93 m up |
| `crag` | the hermit's cottage on its rock (51 m) |
| `cliff` | the Stone Crown (36 m) |
| `crown` | a stray star 120 m over the high ground, at 249 m |

On the broom every place could be reached before; now the mana for it comes with the way up.

## Cost

Script, high tier, medians of 240 frames on a busy machine, step and signs together: 55 µs a frame on a cruise with three
columns in sight, 90 circling in one, 25 where there is none; with a crossing 70–90 (courier, kite, storm, geese, letter),
45 for the sparks. The look round (`_survey`) is 40 µs twice a second, the clouds 65 once a second, slopes and valleys 60 ten
times a second. On foot at a column's foot the leaning grass adds a gust of 0.3 ms ten times a second (`wake.gust`; keep them
in one patch, see `_grass`).

Pictures: eight draws at most with everything there is (birds of three columns, the two beside her or a crossing's birds,
drift, strokes, clouds, breaths of wind), 40,000 to 55,000 triangles, most of them birds of 618; none beyond 760 m but the
clouds' one draw up to 1.7 km. None of it casts a shadow, and a lake shows the birds and the clouds, but no drift, strokes
or breaths (`Mirror.SKIP_LAYER`). Counted in the whole frame with everything of the winds shown and hidden in turn (means of 40 frames,
eight turns, high): +10 draws with a column 210 m ahead, +4 at 70 m, +2 inside, where single means differ by 30 anyway, since
the sun's cascades take turns; with geese or a kite the way she flies changes the frame more than they do. The kite's child and
the courier are whole people, with the parts and shadows of one. On the photo machine none of it could be told from the noise
of the frame time (1080p, high). Fewer copies on the lower tiers (`EACH`, `LINES`, `FLOCK`).

## Tests

`tests/test_winds.gd` (numbers; a pilot who leans into a column on the broom, both sides, and on the wings; slopes, cold water,
towns, calm; tops, journal, save), `tests/test_sky_events.gd` (each crossing flown with real keys by somebody who wants what it
gives, and once by somebody who does not care; the purse; when nothing may come).

Not done: the sky pedlar and the moth ambush of the design.
