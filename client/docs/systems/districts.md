# The six new town districts

The playable client adds outer neighbourhoods to the three existing settlements.
The web bake, story locations, fast travel points and save format stay in place.
The new streets and buildings are original client geometry. None of the visual
references below are shipped as textures or models.

## Visual studies and scale

- The [official aerial from episode two](https://majotabi.jp/assets/story/2_1.jpg)
  shows a high civic centre, two broad bands of roofs stepping away from it,
  green breaks between the towers and walls that turn at the edges of a bluff.
  The [episode guide](https://majotabi.jp/story.html) and
  [rooftop views](https://dwa.hatenablog.com/entry/2020/10/10/100000)
  informed the pale stone, amber spires and blue-green highlights.
  The capital's old gate, high church and inn keep their coordinates. The coast
  limits the western extension. A much larger eastern ward and a higher school
  precinct behind the church give the skyline width.
- [Views of the hometown in episode one](https://www.reddit.com/r/anime/comments/11jgtxc/rewatchspoilerswandering_witch_the_journey_of/)
  informed the horizon of many steep roofs, broken by blue belfries. Its older
  cottages and the path to the woods remain visible at the centre.
- The [double enceinte of Carcassonne](https://miviaje.com/conoce-la-ciudad-medieval-de-carcassonne/)
  informed the retained inner curtain, outer approaches and towers that provide
  sightlines along the next wall. The [Eguisheim street study](atlas.md#field-studies)
  informed the timber corners, shutters, flowers and short, varied frontages.
- The reference look asks for empty space at crossings, contrast between blue
  and terracotta, cafe furniture, fabric shade and lamps at pedestrian height.

The stills give proportions. They do not give surveyed lengths. The original
capital's curtain spanned approximately 462 by 310 metres. The new outer
tower centres span about 819 by 411 metres, from local x −269 to 550 and
z −345 to 66 including the old gate. This is a bounding span, useful when
comparing identical aerial cameras. The central church continues to dominate.

| Place | New houses | Layout |
| --- | ---: | --- |
| East | 123 | Market cross, observatory, orchard gate and southern viaduct |
| North | 45 | Upper library court, with a ramp meeting the old parapet |
| West | 12 | Compact coastal street between two walls |
| Home | 67 | Three sets of lanes surrounding the family square |
| Vine | 14 | Upper east terrace outside the episode-three checkpoint |
| Rose | 11 | Lower western terrace and switchback approach |

These 272 houses include the library wings. Towers, stalls and original
buildings are separate. The two outlying terraces of the third town meet
the road in front of the gate. Its checkpoint stays on the original route.

## From the plan to the world

1. `terraces.gd` grades eight convex pieces on the bake's two-metre lattice.
   It runs after the five exported landforms and before heightfields, tiles
   and the ground texture. Overlaps accumulate relative to the current grid.
   Runtime regions are included in the delta lookup and texture update. The
   episode-two flood patch does not reach the terraces. The diagnostic
   `--no-map` switch also disables the extensions.
2. `districts.gd` places the streets, dwellings and civic structures. It
   stamps their actual footprints into the path field. Negative distances
   indicate a paved interior. The untouched cells between them keep the
   garden and farm paint. The tree and trunk filters use the same clearings.
   Bridges clear their spans without levelling the ground below. These
   clearings also participate in spell protection and encounter placement.
3. `townhouse.gd` builds reusable metre-scale meshes. The shell is the
   walls, their stone foot, the roof and the chimney; the fronts on it are
   painted house by house (see "City fronts"). The near pass adds corner
   posts or quoins, dormers, the door and its hardware, and over the shop
   a balcony, a striped canopy or a tiled pent roof on braces.
   The shared ornament shader filters stone joints and roof courses at
   distance. Clock hands and stall shutters use the journey clock. Streetlamps and shop lamps register with the
   existing night light map. The chimney batches reuse the ambient smoke
   shader. No additional image assets are required.
   Each of the four flowering tree varieties shares a trio of meshes from
   `planter_tree.gd`. The stone pot, tapered forks and open leaf silhouette
   cast shadows for the whole district. Each tree adds sprays out to 144 m
   and stamens, folded tips and bedding flowers to 64 m (88 and 35 on low,
   scaled by tree size). The same wind weight drives each end of a shared
   petal joint. The detail nodes use the planter's own transform, exterior
   render mask and independent range margins. Trunk and pot contacts stay
   in the original district compound.
4. Each district has a compound for the main solids and a separate
   two-sided mesh for smaller architectural surfaces. The kit records
   the faces of chimneys, dormers, awnings, rails and tower caps once.
   The same transforms place the visible instances and their collision.
   The bridge parapets stop at the circular landings so the inside of
   each turn stays open. Flagstone paths follow the retaining walls
   where a slope meets the lower courses. A four-metre clearance grid
   accounts for the new silhouettes in city flights. Small fittings
   remain visual. The added houses have exterior shells only.
5. `district_map.gd` records roofs, streets, greenery and curtain walls
   during placement. One coloured mesh draws over the existing tiles and
   under the exploration veil and labels, including on the fallback map.

## City fronts

The bake's 539 houses in the City of Magic shared four painted window grids, and the 272 houses of the outer districts one
flat blue pane. `facades.gd` hides the bake's walls (the kit's plaster stays, two centimetres behind) and gives every house
a front of its own, chosen by its number and stable from run to run: twelve recipes (burgher, palazzo, brick, tower,
painted, slate, lodge, three timber frames, and cottage and mews for the smaller towns) of a lower and an upper wall,
windows floor by floor (ten kinds, a loggia and an arcade), shutters, bands, a blind bay with a niche, a sundial, wall
ties or a walled-up window, murals and climbing plants on the free sides; a side wall over an open place is dressed like
a front (`on_show`). A mural stands on a plain wall, never on shingles or between posts, and has it to itself: no window,
band or blind bay runs into the picture or its scroll (`_signed`). Pigments come in four families that drift through the
quarters, and neighbours differ. A front is one instanced quad per free wall; `render/facade.gdshader` finds reveal, pane
and room along the view ray and lets hoods, sills and shutters throw their shadow along the sun. The upper storeys of the
two inns, which are rooms of `parts.json`, take the same way.

- `data/city_houses.json` (`tools/world/city_houses.py`): the houses read back from the bake, with the open space in
  front of each storey so that nobody has a window onto a neighbour's wall, and no wide one half behind it.
- Where the bake models a timber frame, the painted panels stand 12 cm forward, level with its short braces, so that posts
  and rails carry the wall and no brace ends in the air; a storey with a balcony keeps its panels back, for the door. The
  gap the bake leaves over the piers of an arcade, between capital and beam, is closed with a stone.
- `districts.gd` writes the same rows for its own houses as it builds them and hands them to `dress()`: the shop floor
  is storey -1, a wide window with goods on either side of the kit's door. `CRAFTS` says which recipes a town has.
  Casks, crates, tubs and benches stand under some shop windows, 2.6 m clear of every resident's route.
- `data/city_parts.json` (`tools/world/city_parts.py`): some 2,700 places for what hangs, stands and grows on the bake's
  houses: balcony sets (garden, linen, parlour, herbs, a witch's corner), awnings, washing and flags across the lanes,
  trade signs, posters, casks, crates, tubs, rain pipes, and along the roofline chimneys, dormers, vanes, finials,
  arbours, glass lofts, turrets, masts and a telescope. Every place is tested by rays and boxes against the bake: a wall
  behind it that looks into the open (the houses are hollow, so a ray alone would also find a party wall), floor under
  it, nothing in it, clear of doors, shop windows and everybody's spot in the stories.
- The street floor of sides and backs, blank in the bake, has barred windows, a walled-up one, wall ties or a store's
  arched door (`_ground()`), and some sides a stepped buttress at either end where the lane stays 2.5 m wide.
- 25 stair towers (`stairs()` in the same tool, `house_kit.gd` `_stair`) stand against the backs of tall houses, from the
  paving to a lantern room over the eaves, slits and a string course climbing with the steps inside. After the stair
  towers of Rothenburg and Nördlingen, where the steps got a tower of their own because the houses had no room for them.
  The lane before one stays 3.4 m wide, streets and broom roads run clear of them, and `facades.gd` leaves out the windows
  behind.
- The two inns share one plan and one hand (`inn()` in the same tool, `house_kit.gd` `_inn`): oak posts, rails and
  crooked braces carry the timber of the upper storeys down to the street, field stones along the foot, a rose up the
  street corner, a lantern on either side of the wide door, benches, casks and tubs where nobody walks.
- `house_kit.gd` holds the shapes, `house_parts.gd` joins them into still meshes: roofline, lived-in things, window trim,
  fine parts (leaves, slats, handles), a shadow mesh with a tenth of the triangles, and the crest, the roofline's large
  faces, which stands in for it from 64 m on (40, 50, 110 on low, med, ultra). Each layer has its own range by tier
  (`REACH`) and its own squares, 4 to 10 to a side of a chunk. A square is built on a worker thread, the nearest first,
  when the camera is within its range and 56 m, and goes again 112 m beyond it: a cup on a sill is seen to 24 m and need
  not lie in the video memory for a whole town. Low keeps the roofline, the crest and, to 26 m, what people keep outside;
  phones the first two only. Crates, casks, tubs, wood piles, benches, buttresses, chimneys, dormers, lofts, turrets and
  stair towers are solid and not climbable.
- The bake's houses have no backs to their walls, so a camera inside one looks out through them. Sills, bands, hoods and
  buttresses follow suit (`house_kit.gd` `OUTER`): their hidden side is not drawn.
- `street.gd`, `shopfront.gd`, `window_trim.gd` and `place_detail.gd` keep the street floor: shops, doors, lamps, carts.
- **Streaming**: a chunk of houses is fitted out one thing a frame, in the order one notices them. `window_trim.gd` keeps
  the queue (`prepare`): fronts, far body, rooms behind the panes, shop windows, doors, joinery, book carts, gardens, the
  street. The fronts of a City chunk are laid house by house for 2.5 ms a frame (`facades.gd` `SPELL`), the modelled parts
  are joined on a worker thread. Behind a curtain (`prepare(true, at)`) everything within reach of `at` is done at once. A
  chunk that comes up within 190 m of the camera with no curtain takes its turn first, 5 ms a frame (`HASTE`), and its
  houses show once they have their fronts; `pending()` counts what is still to come.
- The joinery round the bake's windows (`window_trim.gd`) hangs in squares of 64 m: whole and with its shadow to 62 m, its
  ten large bars alone to 300 m.

**A town from further off** (`far_town.gd`, `data/far_town.*`, `tools/world/far_town.py`): a tile or a baluster draws its
own shadow only within 30 m of the camera at high (14, 20, 48 on low, med, ultra). Beyond that a sub-mesh of the bake
hands its shadow over to its large faces and to one solid per roof, sunk 13 cm so that it never shades its own tiles.
From 160 m on (90, 125, 240) it hands over altogether: to its faces of more than 0.14 m² and 15 cm, about a dot high from
there, to the beams and string courses that draw its fronts, to smaller faces in bright paint (awnings, shutters, signs,
gilt), and to one painted face per slope of a roof in the mean colour of its tiles. The six chunks of the city and the two
of the villages have 2.66 M triangles near and 0.32 M far. Plaster, rock and the lamps stay as they are.

**What throws the shadow** (`still_shadow.gd`): a solid sub-mesh of the bake casts none itself, a twin of the same mesh in a
plain paint does it for it (child `Cast`, shadows only). The engine draws a shadow from the welded points of a mesh, a third of
those the picture needs, as long as its paint neither moves nor drops them; `render/toon` thins out before the camera, so it
was drawn whole, fragment by fragment. Tiles have a paint of their own there (`render/roof_shadow.gdshader`): it lets a roof
sag as the picture does (`render/old_roof.gdshaderinc`), or the ribs would shade themselves in stripes. What is cut from a
texture and what follows a field keeps casting for itself. `StillShadow.throw(mesh, on)` switches a shadow off and on, whoever
throws it. The twins of a whole town now cost 0.3 ms of a frame (M5, high, 1080p) and the corners of its bake in the picture
0.6 to 1.5 ms, so smaller squares and further levels have little left to win. The engine's own simplifier halves a mesh of
walls only at an error of 0.8 m and more: they are plain boxes already.

After a new world bake run `city_houses.py`, `wall_frames.py`, `city_parts.py`, `village_parts.py`, `window_rooms.py` and
`far_town.py` in that order, then import and run `cut_runs.gd`. Each file keeps the hash of the chunk it was made from; a chunk that has changed falls back
to the bake.

## Windows

`render/rooms.gdshaderinc` is what one sees through any pane: a room with its paper, shelves, a lamp and curtains,
something on the sill, in a shop the goods of its trade, and over it the sky the glass mirrors. All of it is found along
the view ray, nothing is modelled. Each room has its own evening by the journey clock: lamps come on between five and
half past seven, go out one by one between ten and two, and one in seven burns on; a lit room licks the reveal and the
wall round its window. The City's fronts and the outer districts use it in `render/facade.gdshader`.

`window_rooms.gd` lays the same rooms behind the 1,883 panes of the bake that look into the open: the home town, the
crown country, the villages, the inns and the City's shop floors, one mesh a chunk (`data/window_rooms.json`,
`tools/world/window_rooms.py`). Beyond its reach (110, 190, 260 m on med, high, ultra; not on low) the bake's own panes
show.

The hearth of the nearest room she can walk into (`hearths.gd`) burns after dark for whoever passes within 50 m.

## Villages and farms

`tools/world/village_parts.py` places wood piles, benches, flower beds behind stones or low palings, casks, crates, tubs,
ivy and climbing roses by the houses of the home town and the crown country, wood piles and casks by the walls of the four
farms (let into the slope where the ground falls); the fronts of her home and of the teacher's cottage (posts, braces,
a round light in the gable, carved barge boards, a tiled hood over the door, field stones at the foot; `house_kit.gd`
`FRONTS`); and the crown country's gate: arms and a raised grille in the arch, cloth and fires on the towers. Same
rows and same tests as the City's. Round every house outside the City the grass gives way to trodden earth
(`yard_ground.gd`, distances from `data/wall_frames.json`).

Real places behind both: Prague's Lesser Town and the lanes of Graz (tall fronts, each its own lime wash, house signs),
Naples' Spanish Quarter (washing and life on balconies over a dim street), Bologna (arcades under painted beams),
Kampen and Lübeck (crow-stepped brick), Český Krumlov (painted ashlar and sundials), Rothenburg ob der Tauber
(timbered inns), Carcassonne (the crown country's gate), Hallstatt and the Bregenzerwald (benches, wood piles under
the eave, roses up the south wall).

## Residents

`systems/life/neighbours.gd` reuses the city and hometown animation pools
and their existing near-detail budgets. Residents follow 18 authored
ground routes. The old south approach also sees deliveries. Traders and
customers alternate speaking and listening, with a greeting for a nearby
player. Walkers have two passing lanes and make room at close range.
Individual shifts thin the streets in the evening. The stalls open at
06:27 and close at 20:15. The postal circuit samples the height envelope
ahead of each rider, in both directions round the loop.

The high preset schedules 174 people across the capital and third town
and 46 at home by day. During the late shift those counts become 33 and
8. These are additional scheduled roles. Camera distance, performance
tier, story exclusions and pool capacity determine who appears on screen.
The figures include six airborne couriers. A market conversation is
ambient animation and does not add a dialogue or trading quest.

## Checks and cameras

`tests/test_districts.gd` checks footprints and ground samples in a booted
world. It casts rays along both passing lanes, verifies ridge landings,
tower clearance, counter positions and work shifts, and checks the menu
mesh and encounter exclusions. Run it on low, high and ultra as well as
the existing world, landform, map, life, look, atlas, combat and chapter
tests. The story tests use scripted travel between scenes.

`tools/look/city_take.gd` provides fixed views. Use the repository's
off-screen runner. The wide comparison uses `sky`, `plan`, `home` and
`crown`. The street views use `walk`, `court`, `shop` and `dusk`.
`--city-hour` overrides the local hour for lighting checks.

```sh
tools/godot.sh --path . --fixed-fps 60 --disable-render-loop --disable-vsync \
  --resolution 1x1 --position -30000,-30000 -- --offscreen --size=1440x810 \
  --take=res://tools/look/city_take.gd --city-view=walk \
  --take-out=.tmp/city-walk --nosave
```
