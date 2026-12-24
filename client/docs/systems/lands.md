# The lands

The island's open ground is twenty lands. Each has two ground colours, a colour for the tips of its grass, its own
rock, grass of its own height, thickness and dryness, two wild flowers and a few small plants. A traveller can tell
where she is from the colour of the land: the 4.6 km road from the hometown to the City of Magic runs through seven of
them, 400 to 730 m of each.

| File | Holds |
| --- | --- |
| `data/map/lands.json` | the table one edits: palettes, character, plants, places |
| `tools/map/gen-lands.mjs` | draws the map from it → `data/map/lands.bin` (about 2 s) |
| `systems/world/lands.gd` | loads the map, hands it to the shaders (global `mv_land`), answers the scatterers |
| `render/lands.gdshaderinc` | what the ground, the grass and the plants read from it (`mv_meadow` and the functions round it) |
| `systems/world/understory.gd`, `field_plants.gd`, `render/understory.gdshader` | the small plants |
| `tests/test_lands.gd` | the map follows the table, the lands' places and sizes, borders, drifts, plants |

## The twenty

What each borrows is a colour chord and a way of growing, taken from a real place at its best hour of the year.

| Land | What one sees | Small plants | Learns from |
| --- | --- | --- | --- |
| `home` | fresh meadow, daisies, buttercups, clover; also round the City of Magic | umbels, foxgloves | the hay meadows of Swaledale (Yorkshire) |
| `heather` | low mauve scrub over ochre bracken | heather, gorse, bracken | the North York Moors in August |
| `hay` | tall gold hay before the cut, poppies and cornflowers in it | feather grass, umbels | the Piano Grande at Castelluccio (Umbria) |
| `steppe` | silver-green waves under the wind, sage and straw | feather grass, cushions | the feather-grass steppe of Askania-Nova (Ukraine) |
| `lakeside` | wet emerald meadow, ragged robin | irises, rushes, umbels | the Biebrza marshes (Poland) |
| `alpine` | short turf over pale stone, edelweiss, moss campion | cushions, scree plants | the Alpe di Siusi (Dolomites) |
| `birch` | pale yellow grass and green fern beds under white stems | bracken, toadstools, cotton grass | the birch groves of Koli (Finland) |
| `pass` | thin ochre-green turf, bare earth, stones | cushions, heather, stones | the Furka and the Grimsel (Alps) |
| `avenue` | amber grass, rust fern: autumn country | bracken, feather grass | the Upper Engadin in October |
| `deepwood` | a dark floor of moss and fern, pale bells | bracken, toadstools | the beech woods of Shirakami (Aomori) |
| `vale` | blossom valley, pink and lavender in strips | foxgloves, umbels | Hanamiyama (Fukushima), the plateau of Valensole |
| `cinder_crown` | red ash with pale pumice, sparse tufts | cushions, stones | Kelimutu (Flores), Okama at Zao, Stromboli |
| `hollow_cedars` | moss and rust-brown needles | bracken, toadstools | Yakushima, Takachiho, the Hoh forest |
| `calf_water` | a cold shore: slate, frost | cushions, stones | Jökulsárlón (Iceland) |
| `organ_shore` | blue-green sea turf over near-black stone | thrift, stones | the Giant's Causeway, Staffa, Stuðlagil |
| `painted_downs` | ochre and rose clay, dry tufts | feather grass, cushions | Zhangye, Landmannalaugar, the Painted Hills |
| `white_combs` | short turf with scars of white chalk | cushions, thrift | the South Downs at the Seven Sisters |
| `glass_flats` | crimson glasswort, pale salt | cushions | Panjin's red shore, Uyuni |
| `lampwick_fen` | rust sedge and green moss | cotton grass, rushes | Oze, Kushiro, Kemeri, the Flow Country |
| `sky_stair` | terraces of lavender and mustard | irises | the Hani terraces of Honghe, Shiroyone Senmaida |

The magic on top is where they lie: a moor, a steppe and a blossom valley within one day's walk, each in its own best
month.

## The map

A land has places in the table (`at`: x, z, radius, or x, z and two radii for a region's own ellipse, which wins over
the discs round it). The generator gives every spot to the nearest one, bends the borders by noise (about ±75 m, so none
runs straight) and blends everything but the number over `blend` = 70 m. `lands.bin` is 256 × 256 cells of 20 m, eight
layers of RGBA8, 2 MB in memory. Colours are stored as square roots of linear light, so dark ones keep their steps:

| Layer | r g b | a |
| --- | --- | --- |
| 0 | land, neighbour, the land's share | blade height / 2 |
| 1 | ground colour | level of the second tone |
| 2 | second tone | level of the bare earth |
| 3 | rock | stones |
| 4 | blade tips | swell: 0 a hollow, 1 a crown |
| 5 | thickness / 2, droop / 2, dry stalks | clover |
| 6 | first flower | level of its drifts |
| 7 | second flower | – |

A *level* is what the shaders' noise has to reach for the share the table asks for. The generator measures it on the same
noise, so `share` 0.3 is 30 % of the ground and `cover` 0.2 a fifth of it in flower.

The shaders read the map a little to the side (`mv_land_uv`, up to about 10 m) so a border runs in tongues, and only by
the slow noises, two and three mips down. A fine noise there tears the swell into rags, and a field seen from the broom
turns into mould instead of brush strokes.

## How the ground is painted

- **Two tones in swaths.** The second tone lies in strokes some 150 × 37 m, laid along the prevailing wind and swaying a
  little (`mv_lie`), more of it where the land swells. From high above the island looks like a painted map.
- **Value before hue.** Sun-dried crowns are pale and warm, hollows deep and cool (the swell, from the heights 28 and
  72 m round a spot). The far field keeps this as its light and shade, so a slope seen from the broom has form.
- **The far field is its tips.** From 8 m on the ground turns into the land's tip colour, which the blades take too
  (`mv_meadow_far`). From 0.12 m a pixel on, the noises of 9 and 23 m sink into their mean: only the big shapes are left.
- **One brush at every distance.** Broad dabs, about twice as long as wide, lie along the wind over the whole field, in its
  tone and through every edge in it. The four channels of one noise are an octave apart and the distance picks among them,
  so a dab is 3 m wide 30 m off and 20 m wide 240 m off: about as wide on the canvas, like a painter's brush. A dab has
  an edge, soft but there, and where the two tones meet the dabs tear the border. Near by they are the tussocks between the
  blades, from high up they make the island a painted map. (Long thin strokes read as combed sand or as motion blur, dabs
  of full contrast as camouflage.)
- **Bare earth** shows in ragged patches of 1–5 m, in the land's own soil: much of it is the stone it weathered from, so
  chalk shows white and ash red. Stones of the land's share lie in it. From afar the few spots of a rich meadow close, and
  those of a stony land run into dabs like the rest of the field.
- **A short turf is a lawn.** Under about 0.8 m of the table's `height` (the home meadow has 1.0) the ground wears a sward of
  its own, the TURF tile (`tools/look/gen-ground.mjs`), its blades are slender and keep close to the ground's colour: chalk
  downs, moors and alpine turf read as one lawn, not as a scatter of tufts over paint.
- **Rivers** lie in gravel, and a ragged strip of it 1–6 m wide stands above the water (`mv_gravel`, by height: all water is
  at y 0 and begins some 13 m from a river's line); the blades end where the gravel does.
- **Bare lands.** A row with `strata` (the painted downs, the white combs, the glacier's shore) wears no turf at all: alpha of the
  seventh texture layer is 0 there, `Lands.bare(x, z)` says so on the CPU, and the baked small plants are swept off it
  (`Woods.FLOOR`, `woods.swept`).
- **Salt flats** (`mv_flats`, round the Tree Below): no surf reaches them, so the turf goes down to the water's edge and what
  dries there leaves a white crust in plates.
- **Wind crests** some 40 m apart run over the field in gusts (`mv_wind_wave`); the blades lie over in them and turn
  their pale sides up, the far ground takes the same light.
- **Paths** are worn into the turf with a soft, ragged edge; the grass is trodden short at the rim, stands uncut just
  beyond it and hangs over. **Shores** have sand in tongues, a wet band, bars of pebbles and one thread of weed and
  shell where the last high water stood (`off`: metres along the ground, so it is as thin on a flat beach as on a steep
  one). Sand, gravel and pebbles are the land's own stone ground down (`tr_grains`: three parts of layer 3, two of the
  plain sand): grey under the heather, ochre by the painted downs, white under the chalk.

## Flower drifts

Flowers stand in drifts of 8–30 m across and up to 80 m long, not in an even sprinkle. `mv_drift` in the shaders and
`Lands.drift` in GDScript are the same field, so four things agree on where a drift lies: the painted heads on the
ground, the coloured tips among the blades, the sprays near the eye (`Look.FLOWER_RINGS`) and the bake's single flowers,
which `Lands.gather` thins out between the drifts and tints in the land's colours. The rows and their saved numbers
stay. A drift is of one of the land's two flowers, with a stem in ten of the other in it; where the two kinds of drift
meet they mingle. Heads stand in clumps of 2–7 m with green between them, so a drift is a cluster of dabs and not a
stain; where the heads pass under a pixel each clump is one dab with an edge, a little greyer than its flowers, close in the
heart of the drift and scattered at its rim.

## Small plants

Thirteen kinds, built in `field_plants.gd`: umbels, bracken, reeds, thrift, shingle, foxgloves, heather, gorse, feather
grass, cotton grass, cushions, irises, toadstools. `plants` in the table gives a land its kinds and `cover`, how much of
its open ground they hold. `Understory.species` lays them out in colonies some 20–40 m across, with a few of the land's
others among them; the flowering kinds keep to the drifts. Along a border both lands' plants come up, as often as the
land's share there. Banks, shores, path edges and woods keep their own rules (rushes, thrift, shingle, bracken) in every
land. Petals take the land's flower colours in the shader, leaves lean toward its grass, and a stone is a knocked-about piece of its
rock: within 24 m with worn brows, cracks and crusts of lichen on its back.

Every kind has a plainer level for the squares the camera is not in or within 12 m of (176–684 triangles near, 104–396
plain): one draw per kind and 32 m square. The bushes are built like bushes: short leaves or upright sprays
(`scale`, `spray`) overlapping on a dark body, all in the light of the round form they stand on, so a hundred of them
shade as one mass and the crown carries the flowers.

## Home and the seasons

The hometown and the City of Magic stand in `home`. A chapter's season (`mv_season`) is painted over the home meadow too:
inside its zone the shaders read the home land whatever lies there, so chapter grounds look as their story wants.

## Changing a land

```sh
# edit data/map/lands.json, then
node tools/map/gen-lands.mjs --preview=<file>.png   # and look at the plan
```

After a change of heights (`gen-map.mjs`, a new bake) run it again: the swell comes from the ground. Neighbours should
share one of their two tones or a value, never the same hue at the same value. Keep the ground colours under full
saturation: the sun and the grade add to them.

## Cost

One texture array for everything. A pixel of open ground takes 16 texture reads, four of them from the land map, and 18
inside a flower drift; within 190 m the lawn's own tiles add four to six. Rock takes 22 to 25 ([look.md](look.md)
§Rock). Reads that only matter near by (the blades' shade, the chips and strokes in the rock) stop with distance.

## Limits

- The map is 20 m a cell; a land narrower than about 60 m would only be a tint.
- The regions that will get their own shape (`cinder_crown` to `sky_stair`) wear a palette that suits today's ground.
