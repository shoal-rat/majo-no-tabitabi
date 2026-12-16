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
- [Mondstadt from above](https://www.hoyolab.com/article/23701221) and
  [Fontaine at street level](https://www.hoyolab.com/article/21602117)
  informed the empty space at crossings, contrast between blue and terracotta,
  cafe furniture, fabric shade and lamps at pedestrian height.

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
3. `townhouse.gd` builds reusable metre-scale meshes. The shell retains
   roof shape, chimneys, cornices and windows at distance. The near pass
   adds dormers, door hardware, deep sills, flowers and moving fabric.
   The shared ornament shader filters stone joints and roof courses at
   distance. Window lights vary per room. Clock hands and stall shutters
   use the journey clock. Streetlamps and shop lamps register with the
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
