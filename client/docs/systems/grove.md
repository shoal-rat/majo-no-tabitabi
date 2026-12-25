# Trees and shrubs (the grove)

Where each tree stands is the plan of [woods.md](woods.md); this page is about its body, its light and its cost.

Every tree and shrub of the streamed world has one body per species and is drawn by one place. The bake still decides
where a tree stands, how tall it is and which way it leans. The kit gives it a trunk, limbs and a crown, and the grove
puts the trees in view on screen. Nothing here comes from outside: meshes, leaves and bark are written by three
seeded scripts.

| File | Holds |
| --- | --- |
| `tools/look/gen-trees.mjs` | the species: habit, crown masses, limbs, roots, cards → `data/flora/trees.bin` + `trees.json` (< 1 s) |
| `tools/look/gen-canopy.mjs` | the leaf atlas, 16 painted clumps drawn leaf by leaf → `render/tex/canopy_atlas.png` (~5 s) |
| `tools/look/gen-bark.mjs` | five bark layers (furrowed, birch, pine plates, smooth, cedar strips) → `render/tex/bark.png` (~1.5 s) |
| `systems/world/tree_kit.gd` | meshes, materials, species colours (`LEAF`), bark and moss (`SKIN`), distances (`THIN`) |
| `systems/world/grove.gd` | which trees are drawn at which tier, in 64 m cells (`World.grove`) |
| `render/crown_body.gdshaderinc` | leaf cards: light, season, wind, level of detail; `crown.gdshader` is all of it, `crown_out.gdshader` the one past the sun's shadow maps |
| `render/crown_place.gdshaderinc` | where a card's corner stands, for the eye and for the sun |
| `render/crown_shade.gdshader`, `crown_shade_far.gdshader` | the crown in the sun's shadow maps |
| `tools/look/gen-card-cut.py` | the corners of the cards → `data/flora/card_cut.json` (~15 s, after `gen-canopy.mjs`) |
| `render/wood.gdshader` | trunks, limbs and roots |
| `systems/world/skyline.gd` + `render/skyline.gdshader` | whole woods past the last tree the grove draws |
| `tools/look/studio.sh` | a running game that takes orders, to see a change on a frame in seconds |

## A crown

A crown is a set of *puffs* (ellipsoids) carried by limbs that really run into them. The bole runs on, thinning, past the
crown's middle; small sprays sit on the outer half of every limb and a dim collar of leaves round the bole where it goes
in (`dress()`), so from below no wood ends bare before the leaves behind it. Inside the crown the wood goes dark (`UV2.y`, how
deep it stands), and so do the leaves that the eye sees through the crown, on its far side: the near rim stays in the light. Leaf cards cover the outside of
each puff and turn toward the eye, so no card is ever seen edge on. Conifers have *boughs* instead: a card that turns
about its own axis only, which keeps the tiers of a spruce when it is seen from above. Willow strands turn about the
vertical.

Light works on the puffs, never on single cards. Each corner takes the normal of its puff blended with the crown's, the
sun fades along its way through the crown ellipsoid, and the sky light that reaches a card is baked into the mesh. The
shadow map is read where the sun ray leaves the crown: a wall, a hill or another tree shades it, its own cards never
speckle it. **Wells** (`sun_well`): columns along the sun's rays, a stride or three across, where no tree's leaves throw a
shade. All trees keep the same ones free, so in a closed wood the sun reaches the ground in pools and lights the leaves it
passes; the floor there takes more of it (`v_pool` in the ground's shader). Leaves drift in hue leaf by leaf (atlas blue), tree by tree and over the land (`TreeKit.leaf`), a fifth of
the bake's random tint is kept.

The clumps of the atlas are sprigs on twigs (`clump` in `gen-canopy.mjs`): six to nine leaves, large at the foot and small at the
tip, each sprig of one value and turned its own way, with the crown's dark between them. Blossom clumps are open flowers whose
middles are hardly deeper than the petals, or a cherry would be sown with dots from afar.

**Before the lens** a branch gives way whole: cards within a stride or two of the camera, and those between it and the rider
(`mv_leaf_fade`), shrink to nothing in `vertex()`. Cutting them pixel by pixel left loose leaves and dots across the picture.

On ultra the engine's bounced light would lay the sky's blue on the shade a second time (`light()` holds the sky's already), so
the crowns take an eighth of it there (`bounce`).

The habits are in `gen-trees.mjs`: `round` (linden), `vase` (elm), `spread` (oak, plane, cherry), `layers` (beech),
`column` (hornbeam, poplar), `tiers` (ginkgo), `weep` (birch), `clouds` (Scots pine), `umbrella` (stone pine),
`fountain` (willow), boughs in whorls (spruce, fir), `giant` (cedar) and the shrubs' `dome` and `cushion`. Sizes are metres before the
instance's scale. A species with a row in `SIZE` is scaled to the height the bake had for it; the cedar has none and keeps its
own 48 m. A kit mesh is as tall as the bake's was, because felling and the colliders use that height.

What a giant's `trunk` row may say beside the usual: `deep` (how far its foot goes into the ground, in trunk radii, for slopes),
`grain` (how much larger than life the bark is painted), `long` (how drawn out its plates are), `stout` (the plain trunk of the
middle distance keeps a round, rooted foot). `TreeKit.girth(species, up, tall)` is the bole's radius at a height, for whatever
is tied to a tree.

## Level of detail

Every card has a rank. Rank 1 marks the few cards that stay when the tree is far away and grow while the others shrink
to nothing in random order. The far mesh is exactly the end state of that motion, so nothing pops and there is no
dithered double image.

| Tier | Mesh | Where (high) |
| --- | --- | --- |
| near + wood | fine crown; trunk with forked limbs and roots | inside the species' `reach` |
| mid + trunk | common crown; plain trunk | to `THIN` (62–180 m) |
| far | the ranked cards and a stem | to about 415 m (low 195, med 290) |
| speck | a handful of triangles | from about 315 m (low 150, med 220) to the flora distance |
| far_out | the far body, lit at its corners | past the sun's shadow maps (260 m) |
| shade | the far body, shadow maps only | where a shadow falls less than 45 m from the camera |
| shade_far | the same, solid | other shadows inside the tree shadow distance |

Low has no near bodies: its crowns are common and its trunks plain from the first metre. The firs' plain trunks darken by
height into the dusk of their crown (`crown_in` in `wood.gdshader`), or their stems would show red through the thin crowns.
A cell of tall and small trees stands in both lists, far and speck, until the smallest tree in its farthest corner has
changed over (`Bed.least`); each tree still picks its own body in the shader, and `_between` in the tests counts them.

`TreeKit.stature(species)` is 1 for trees up to 20 m and grows with the height (2.4 for the cedar): the distances of all tiers,
the thinning of the crown and the height the moss climbs are multiplied by it. A cell knows its tallest tree, so the shadow of
a giant is drawn from further away.

Budgets are locked by `tests/test_grove.gd`: near 2600, mid 1100, far 260, speck 60, wood 3400, trunk 420 triangles.

### What a crown costs

A wood is bound by its small triangles, a slope of firs by the pixels of its cards: most of a card is clear, and a clear
pixel in front of a wall of trees runs the whole shader like a leaf, because nothing ends it early. Five things keep that down.

- **The cards are cut.** A card is a whole tile of the atlas in `trees.bin`; `TreeKit` gives it a few corners round the
  painted clump instead (`FIGURE`: `eye` for mid, far and speck, `leaves` and `solid` for the shades). The eye's have four
  corners like the whole tile: with a fifth on the firs' long boughs the far trees cost more than uncut ones, for all the
  clear pixels it saved (0.2-2.4 ms, the medians of five views). Nothing that is painted lies outside, on any mip level. In the common crown a fir's bough is
  two strips of half a tile each: they are cut by their left and right edge at the foot, at the bend and at the tip (`bend`),
  so the two halves stay one bough. A cut card keeps the winding it had, for the engine turns the normal of a card that shows
  its back. It takes 5 to 12 ms a species, so the thread that reads the plants does it (`TreeKit.prepare`, called by
  `grove.pack`).
- **Past the sun's shadow maps the light is worked out at the corners** (`crown_out.gdshader`, `unshaded`). There is no
  shadow to look up any more, and the engine's loops over lamps, probes and shadow splits are what a crown's pixel mostly
  pays for. The light itself is one function, `crown_light`, for both. The specks keep the full shader: they cover so few
  pixels that it makes no difference. So does all of ultra, because its bounce light reaches that far.
- **Outside in.** The triangles of a crown go from its rim inwards, and the cells of the wood from near to far, so what is
  hidden is found hidden.
- **A tree outside the picture ends at once.** The cells are sorted by the frustum, the trees in them are not, and the shadow
  maps get whole batches. So the first thing a corner asks is whether the ball round its tree (`ball`, `TreeKit.ball`) meets the
  picture it is drawn for (`botanical_unseen`); if not, it goes behind the lens and is spared the sway, the thinning and the light.
- **The shades look at no picture** where they fall farther than 45 m from the camera: figures as large as the leaves are
  throw the same light, and the crowns' cells go into the shadow map from the sun's side.

## The grove

`world._load_instances`, `landforms.gd` and the places hand over whole blocks: `add(key, proto, buf, ids, far)`. The
grove sorts them into 64 m cells. When the camera has moved 2 m or turned about 3 degrees it gathers the cells in view
into one MultiMesh per species and tier. While the same trees stay in view nothing is copied. A gather takes 7 ms for
the whole great wood with 32,000 trees in reach, and far less in the open.

- `takes(proto)`: whether a prototype is drawn here. `mute(row)`: the stem half of a place's own tree, which the crown
  half already brings.
- `tree(key, proto, index)` → `{xf, tint, land}`; `change(key, proto, index, xf, tint, land)`: craft fells, chars and
  rewinds trees through these. A felled tree has zero height in its row. `systems/craft/trees.gd` `drawn(t)` answers
  for grove trees and for the few that keep their own blocks (the ancient landmark, dead trees).
- `body(proto)`: the trunk and crown a falling tree takes along.
- The saved id of a tree is its index in the streamed block and has not changed.

Conifers and the evergreen pines keep their needles in winter (`evergreen` in `trees.json`). The others turn and drop
their leaves with the season map, down to the bare twigs in the atlas.

## Seeing a change

```sh
# start (about 40 s the first time), then every order takes seconds; it leaves after 3 idle minutes
tools/look/studio.sh t do '{"kit":true,"parade":{"at":[1246,-600],"species":["oak","birch"],"gap":9,"row":6,"back":21,"hour":10},"prefix":"p_","fast":true}' 150
# the streamed world from given eyes (rows as in tools/audit/sweep/probe.gd)
tools/look/studio.sh t do '{"reload":["res://render/crown.gdshader"],"rows":"res://<file>.json","views":["woods"],"prefix":"g_","fast":true}' 150
```

Frames go to `.tmp/sweep/img`. New files need `tools/godot.sh --headless --path . --import` once, GDScript changes a
restart. The tests: `test_grove`, `test_world`, `test_craft`, `test_forest_contacts`, `test_canopy`.

## Measured

1080p, high, camera frame + shadow maps, millions of triangles. Before: the older mid meshes, sixteen batches per tile.

| View | Before | Now |
| --- | ---: | ---: |
| woods | 6.5 + 5.1 | 5.6 + 2.0 |
| river | 7.7 + 6.0 | 5.1 + 1.4 |
| meadow at eye height | 5.4 + 2.9 | 6.7 + 0.6 |
| thicket | 12.5 + 4.6 | 8.8 + 1.9 |

## Limits

- `flora_ancient` and dead trees keep their own meshes. The oak over the swing at the master's house is a tree of the kit that
  stands for itself (`lone()`, `data/world_fixes.json` `trees`): nobody fells it.
- The crown's cards write no motion vectors of their own; the game runs with MSAA, not temporal antialiasing.
- Past the last grove tree a wood is one hull per tile (`skyline.gd`). It shares the species colour but not the outline.
