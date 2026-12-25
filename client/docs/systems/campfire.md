# A fire to sit down at

System `campfire` (`systems/campfire/`). One thing with one key: she sits down, the kettle steams, something goes through her
head, and there are three things to do besides getting up again.

- **歇一歇** lets the hours go by, forward only: to dawn (6), noon (12), dusk (18) or night (22), whichever she picks. They pass
  before her eyes in 3.6 to 7.5 s: the light walks round, by night the stars draw threads round the pole, a small dial shows
  the hour. Any key, a click or a touch and she sleeps through the rest. She gets up rested (all of her health and mana),
  nothing else is paid. The hours go through `byways.rest()`, the one way time is waited away in this game, so the byways'
  clock, the shops' day and the story's held afternoon know about them.
- **煮点什么** puts two things out of the satchel into the kettle (`ui/screens/pot.gd`). One brew at a time, 10 minutes of play.
- **换绳结** is there once she owns a [knot](knots.md).

A cup is ready when she sits down: 35 % of health and mana, once in eight minutes of play, wherever she sits.

## Where

| fire | how it comes |
|---|---|
| `wayside` | eight shelters beside the roads and paths (`systems/regions/places/fireside.gd`, rows `fireside_1` … in `data/regions.json`): a pennant and smoke by day, a lantern and the fire by night, earth trodden bare round the ring (one of them stands on a beach), marked on the map once she has been there (路边的火). Beside the even ones grow glowshrooms (after dark), beside the odd ones sunflowers (by day), two a day: the only place where these two are found. Inside each lid somebody has scratched what is good together, two of them jokes |
| `camp` | every camp she has settled, as long as it is quiet ([combat](combat.md)) |
| `own` | wherever a flame of hers strikes level open ground (0.22 m in 1.7 m) that is dry (nor a paddy), at least 24 m from another fire and away from houses: for 9 s a small flame stays and she may keep it (`把火留住`, from 9 m, unless anything else is in reach). Stones and a tripod come up in 0.45 s, the grass fire round it goes down. One at a time; it goes out when she is 90 m away or after 16 s of rain, in no save |

Nobody sits down in a fight, in a talk or scene, or under the eclipse. By the lake of the second story, where the sun stands still
until she has flown over it (`byways.sun_stands()`), the fire does not offer to let the hours go by. No roadside foe keeps within
55 m of a wayside fire (`encounters.FIRE_CALM`): whoever sleeps there does not wake up among wolves.

## What comes out of the kettle

`data/brews.json`, in either order; a roasted apple is an apple, a grilled fish a fish. Every brew changes how she gets about, not
a number of a blow. The name and a ring that runs out stand under her health.

| brew | of | what it does |
|---|---|---|
| 提灯汤 `lamp` | mushroom, glowshroom | after dark a light of 8 m goes with her, moths round it; it counts as light for shades and flowers, and foes see her as they do by day |
| 夜莓茶 `night` | berry, sunseed | on her feet mana comes back at 4 a second without the sun (else 1.6) |
| 冬钓粥 `warm` | fish, rice | 60 health at once; neither frost nor cold takes hold |
| 泥路羹 `road` | pumpkin, carrot | 20 health; mud, frost and shallow water do not slow her |
| 猫步茶 `soft` | apple, sunseed | her steps, jumps and landings are heard at a third of the distance |
| 讲和糊 `feed` | rice, berry | wolves, stags and ember snakes let her be until she strikes at one (named and strong ones do not care) |
| 杂烩 `plain` | anything else | 20 health |

The page says what a pair is once she has cooked it, before that only that it has not been tried. A star marks the
things that make a brew she has cooked or read of in a lid (`campfire.heard`). On a touchscreen it is 1.28
times as large, with rimmed buttons for a thumb; the knots' page likewise.

## The scene

`sitting.gd`. A blink of 0.28 s and she sits on a mat, turned to the fire and a little out to the view; the camera
stands behind her shoulder at 43°: she on the left, the fire in the middle, the land above it. A wayside says where its
view is (`yaw`); elsewhere it is the widest of 24 directions (`widest()`: the horizon to 500 m, what stands within 30 m,
the sun or the moon as a small extra), and seat and camera move round the fire until both have room. Only what is drawn
of her sits (`player.stage_seat`), her body stays where she stood (whoever came in over the shelter's roof gets up on the ground
beside the fire). While the hours go by the camera sinks and looks up,
and what it is that passes stands in the lower dark bar. Everything is undone in one function, whether she gets up, the
save is left or the fire is taken away.

- **Thoughts** (`thoughts.gd`, `campfire.think.<set>.<n>`): sets for the kind of place, the land (shore, wet, snow, high, woods,
  field), rain, a clear night and the hour, and one for anywhere; 84 lines. The last 48 she has had do not come again.
- **Company** (`guest.gd`): three times out of four there is a chance of an animal, by land and hour: fox, deer, frog, by night
  a hedgehog or a little owl, by day a robin. It comes from ahead over open ground, settles as near as its kind dares, between
  her and the flames (what she may choose covers the other side of the picture), and goes its way when she gets up. Hedgehog,
  owl and robin are made for this place (`little.gd`: a body, a head, for the owl two wings, 740 to 1,610 triangles in all, no
  skeleton; waddle, hops, flight, a turning head and a peck at crumbs are reckoned there): the block-shaped cat, raccoon and
  hedgehog of the wildlife do not bear being looked at from three metres.
- **Star threads** (`star_threads.gd`, `render/star_threads.gdshader`): 640 stars drawn out into threads, one draw of 17,900
  triangles, only while the hours run on a night with a clear sky.

## For other systems

    var F = G.sys("campfire")
    var h = F.add({"id": "x", "kind": "camp", "pos": p, "fire": node, "spout": at, "out": yaw, "enabled": callable});  h.remove()
    F.has("lamp")   F.left()   F.cup()   F.cook(a, b)   F.sitting
    events: campfire:sit {id, kind} · campfire:rest {hours} · campfire:brew {id, first}

State `state.campfire {brew, till, known, read, said, cup}`, every field optional; an older save starts without it.

Learned from: the *laavu* of the Finnish hiking paths (a lean-to open to its fire, a rack that whoever used some wood fills
again), the tripod kettles of herdsmen, the round rush mats of tea huts, long exposures of the pole star.

Test: `tests/test_campfire.gd` (what makes what, the hours, a brew's one change each, leaving in the middle, her own flame);
the camps' fires are in `tests/test_camp_goals.gd`, the waysides in `tests/test_waysides.gd`.
