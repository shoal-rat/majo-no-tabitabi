# marks: magic's marks on the land

`systems/marks/marks.gd` (`G.sys("marks")`) ports what the web's spells leave on the ground and in the grass:

- the **scorch layer** (`src/world/terrain/textures.js` ScorchLayer, painted on `terrain:scorch` in
  `src/world/terrain.js`): burn, wet and frost marks that fade back;
- the grass's **blasts** (`src/world/flora/grass.js` gBlast): every `element:applied` and `fx:blast` bends the field
  outward;
- the cast **shapes** of `src/fx/air-frost.js`: the crystal cluster of an ice hit (frostBloom) and the air sheets of a
  gust (windWake), in `systems/marks/air_frost.gd` + `air_frost.gdshader`;
- the fx kit's **stains** (`src/fx/kit.js` `mark`): the dark scorch under a fire blast, the feathery frost, wet sheen
  and cracks of the hits, discs that are eaten away over a few seconds, in `systems/marks/stains.gd` +
  `stains.gdshader`.

Everything here is look only. Fire spread, damage, statuses, reactions and the destruction burns list (the rewind)
are unchanged and never read the map.

## The mark map

| | client | web |
|---|---|---|
| texels | RGBA8, 2 m, the web's grid (x = 0 on a texel edge) | RGBA8, 2 m, 2560² over the whole world |
| channels | r burn, g wet, b frost, a bare earth of magic's craters | r burn, g wet, b frost, a forest floor (craters: the terrain's own deform data) |
| extent | 256² texels = a 512 m window round the camera | the world |
| fade | burn 360 s, wet 45 s, frost 75 s, linear, one pass a second over the 16² tiles that hold marks | same |
| paint | soft ragged disc: full to 0.75 r, gone at 1.25 r, reach wobbled per texel by the web's `hashI(i, j, 3)`; a texel keeps the stronger paint; water washes frost off (frost − v), frost takes half the wet (wet − v / 2) | same |

The window is addressed toroidally (texel = world texel mod 256, sampled with repeat), so when the camera drifts
64 texels (128 m) from its centre the window moves and only the texels that enter it are cleared. Every paint is also
kept as a disc (x, z, r, channel, strength, time; at most 1536, faded ones dropped), and the entering texels are
repainted from that list at the strength the disc has left, so a mark is still there when she comes back (the web keeps
the whole world in its texture). The forest floor stays in the bake's `woodland_r8.bin` (`docs/systems/look.md`).

**Who paints.** `terrain:scorch` with kind `burn | wet | frost` (elements: water on the ground → wet, ice on the
ground → frost; the grass fire's burnt cells → burn through `elements.scorch`; craft's stand-in → burn). Destruction
paints its scorch stars ray by ray through `paint` (`destruction._mark`, the web's `G.terrain.scorch` calls) and its
summary `terrain:scorch` (`source: "destruction"`) is skipped. A fresh spell crater (`terrain:deformed`, kind `spell`,
amount < 0) leaves a burnt rim: r × 0.85, strength min(.85, .6 + depth × .06). `terrain:scorch` kind `restore`
(destruction `unburn`, craft 溯光) and `destruction.unburn(x, z, r, level)` drain the burn; `destruction.clear()`
clears the map. Without the marks system, `elements.scorch` and `destruction._mark` fall back to fx ground decals.

**Bare earth (A).** The web terrain browns magic's craters and their thrown soil from its deform data (terrain/shader.js
"craters": trDefo); the client's terrain mesh carries no deform channel, so the map does: every `terrain:deformed`
(spell craters, destruction's carves, the replay of saved stamps as one `restore`) reads the world's deform grid over
its block (`world.deform_read`, the strongest of the four cells round a texel) and writes A = 0.6 × soil + 0.4 × depth,
soil = smoothstep(.1, .62, dig) on a bowl or smoothstep(.12, .42, heap) × (1 − smoothstep(.85, 1.7, heap)) on a heap
(taller heaps are rock), depth = smoothstep(1, 6, dig). A does not fade. The blocks are remembered (at most 256, the
oldest two folded into one) so a window move redraws the earth of the texels that enter it; `reset` (world
`deform_clear`) and `clear()` drop it. While any texel holds earth the shaders read the map.

## What the shaders do (`render/marks.gdshaderinc`)

Globals (`project.godot` `[shader_globals]`): `mv_marks` (the map), `mv_marks_rect` (window x0, z0 m, size m, game
time s; size 0 while no tile holds a mark, and then the shaders skip the texture read), `mv_blast_a` / `mv_blast_b`
(8 blasts, a column each: x, z, birth s, strength). `mv_marks_at(xz)` reads the map (0 outside the window, faded over
its last 16 m).

- **Grass** (`render/grass.gdshader`, web `gGround` / `gBend` / `vGCol`): no blades on a burn until it has faded below
  0.58 (~2.5 min), then they grow back from its edge (~6 min); wet ground × (.62, .68, .78); frost whitens the blades
  to `0xe8f4ff` (× .8 by 0.6). The web's frosted lawn is an even pale grey a few metres out and white tips over dark
  slate only close to the camera (its shadow map's finest reach). So where the frost is full (smoothstep(.2, .7,
  frost)) and within 2.5 m of the camera (gone by 5 m) the white keeps the carpet's depth: × (.14, .17, .25) at the
  root rising to 1 at the tip, and two blades in five × .3; the ground under them takes FROST_SHADE (terrain, below).
  Round 14 kept this depth out to 16 m and greyed the whole field (vfx_ice right_mid d 63 → 10 in round 15).
  Blasts: an outward shock ring running at 16 m/s (2.5 m wide, strength k × (1 − age / 3)
  × 1.6) and a flattened disc (full within 3k m, gone at 6k m, × e^(−1.2 age) × .8) that lays the blades down by .6 of
  it; off after 3 s. k = min(3, radius × .6) for `element:applied` (× 1.6 for wind), min(3, radius × .5) for `fx:blast`.
  Flowers take the same bend, lie down by 0.68 of the flattening (round 13, web meadowFlowers.js) and vanish on burns.
  The broom's wake (laid lanes, stripped petals) is `docs/systems/wake.md`.
- **Terrain** (`render/terrain.gdshader`, web shader.js "craters" + "scorch layer"): bare earth `0x5c4232 → 0x7a5a42` by
  the ground noise where smoothstep(.08, .72, soil + (n − .5) × .24), × .7 in a pit 6 m deep, night-tinted (web trLand);
  the lawn's root shade and relief stay off it (`bare` out of `mv_marks_ground`: terrain `grassy` × (1 − bare)). Char
  `0x2e2622 → 0x463a32` where smoothstep(.3, .8, burn × (.85 + .3 n)) (× (.92 − .5 bare): a blasted pit stays readable
  inside the black), so it thins out in patches as it fades; wet × (.58, .64, .74), mud (× (.62, .5, .42)) on bare
  earth and char, not under water; frost `0xe4f2ff` (× .85 by 0.6; half at night). Frost on the lawn within 3 m of
  the camera (gone by 6 m) lies in the blades' shade: × FROST_SHADE (.36, .4, .5) on top of the lawn's root shade (the
  web shades it with its blades' shadow map; the client's grass casts none, and the white ground glared between the
  blades).

## The shapes (`systems/marks/air_frost.gd`)

Two MultiMesh draws (ribbons: 24 slots, prisms: 64), a (u, v) grid bent in the vertex shader, unshaded, premultiplied
with the web's small additive share (ribbon .18, prism .06), the erosion threshold eating a procedural noise (streaks /
7 × 7 cells, made in the shader). A kind with nothing alive is hidden.

| shape | when | numbers (web) |
|---|---|---|
| frost bloom | `element:applied` ice (not a field's tick): on the ground at r 1.08 sc, h 1.9 sc, 1.14 s, sc = clamp(radius / 3.4, .5, 2.6) (web shatter_ice); a hit on a body (`no_ground`): .66, 1.23, 1.06 s (hit_ice); ice cast: at the wand .2, .35 (big .6), .43 s | 7 prisms (4 on low quality) on the golden angle, the middle one 1.15 h, the others .81 / .58 h at .51 / .90 r, leaning out, grow .53 → 1, erode −1.3 → .95, `0x1e68a8 → 0xbaf4ff` |
| wind wake | wind cast: at the wand 1.45 m × .46 (big 2.6 × .8), .32 s; small form: down the cone 12.2 m × 2.36, .7 s | 3 sheets (2 on low), twisting 4.6 rad/s, grow .41 → 1, erode −.15 → .87, `0x53bfa6` / `0x8bdbc0` rims `0xf0ffed` |

The leaf burst of the gust (`fx.burst("leaves")`) and the cone stay in `systems/spells/forms.gd`.

## The stains (`systems/marks/stains.gd`)

The web's kit `mark` is an fx disc (fx/shapes.js kind 0) laid on `groundPlane` (world/ground.js: least squares over the
centre and three rings of 8, tilted ≤ 0.7, lowered until no sample is more than .12 under it) + .03 m, the disc itself
.04 over its plane. Here: one MultiMesh (32 slots, oldest reused) with the same plane fit on `world.height_at`, the
web's numbers per kind, the noise made in the shader (the web's painted texture: billow fbm 4 × 4 sharpened, streaks
18 × 2, 7 × 7 cells / seams), unshaded, premultiplied, no additive share:

| kind | grow | erode | noise, tiles | A → rim B | body, soft, core, I | lit |
|---|---|---|---|---|---|---|
| scorch | .6 → 1 | .12 → .95 | billow 3 × 1 | `0x161210` → `0x3a2d24` | .85, .05, .6, 1 | fx ambient |
| frost | .25 → 1 | .18 → .95 | streaks max(6, round(4r)) × .7 | `0xa8d8f4` → white | .45, .05, 1, 1.1 | – |
| wet | .4 → 1 | .18 → .95 | billow 2 × 1 | `0x1d3b52` → `0x9fe0ff` | .45, .04, 1, .9 | – |
| crack | .5 → 1 | .55 → .98 | seams 3 × 1 | `0x140f0c` → `0x2a2019` | 1, .03, 1, 1 | fx ambient |

Size × mix(grow) over 1 − (1 − t)³; the erosion threshold e runs over t; the rim mask smoothstep(0, .2, 1 − v) eats the
edge first; alpha = smoothstep(e, e + soft, n), the rims of the holes (n − e < .07) colour B, the deep inside
(n − e > .3) A × core, alpha × body off the rims. Fx ambient (web fx.js updateAmbientLight) = hemisphere × .55 + sun ×
.32, at least (.1, .11, .16).

**Who lays them.** The fx recipes' `mark` steps (`systems/fx/recipes.gd`: hit_fire, hit_water, hit_ice, hit_thunder,
hit_earth, shatter_ice, shatter_rock, the explosions) go to `marks.stain(x, z, y, r, kind, life)`; char, mud, a mark
that never fades, and a blast with a deck, a bridge or a roof under it (one ray down from 1 m over the blast finds a
surface .35 m over the land) stay fx decals, which drape over those. The step lays its mark when the blast is within
1.6 m × max(1, scale) of the ground (web recipes.js `near()`), not the 0.8 m `grounded` test of the other ground steps:
a fire blast bursts 0.6 m over a hit point that is itself ~.3 m up, and its scorch was skipped (round 15). As on the
web, destruction digs the blast's crater a frame after the burst (its queue), so the scorch lies on the ground as it was
and floats over the fresh bowl as a crisp disc, the bowl showing through its holes.

## Cost

- Map: 256² RGBA8 = 256 KB, one `ImageTexture.update` on a frame where something changed (a paint, the 1 Hz fade
  while marks live, a window move); nothing while the land is clean.
- Reads: one `mv_marks` read per grass blade vertex and per terrain fragment while any mark or crater earth lies in the
  window, none otherwise; the grass also tests 8 blast slots (uniforms) per vertex.
- CPU: a paint touches (2.5 r / 2 + 2)² texels; a fade pass walks only the live 16² tiles; a window move clears and
  repaints a 64-texel strip and reads the earth of the remembered deform blocks inside it; a deform reads its block.
- Shapes: 2 draws while any shape lives (≤ 64 prisms × 32 tris, ≤ 24 ribbons × 192 tris).
- Stains: 1 draw while any stain lives (≤ 32 discs × 384 tris; 12–24 value-noise taps per disc fragment); laying one
  takes 25 height samples and one ray.

## Verify

`tools/test.sh --only=test_marks`: paint / ragged edge / channel mixing, fade rates, erase and restore, the window
leaving and coming back (repaint), the events, destruction's stars and `elements.scorch` landing in the map without a
decal, blasts on, off after 3 s, the shapes of an ice hit and a gust, a dug crater's bare earth (kept over a window move,
gone with the land's reset), a stain laid and gone after its life, a fire blast 0.95 m up leaving its scorch as a stain
(no decal). Look: the parity kit (`tools/audit/sweep`: `probe.sh <prefix> --probe-only=vfx_ice,vfx_fire`, rows
vfx_ice_45 / _120, vfx_fire_30 / _90).

## Not yet

- Grass cleared by destruction (`terrain:scorch` kinds `clear` and `strip`: craters, a lingering tornado) is not read
  by the grass shader yet (web `gCraters` / `scarFeed`, which greens a scar over time); the blades still stand in a
  fresh crater that no burn cleared. The bare earth (A) is there to read once the greening is ported.
- The web's crater dirt relief (dirtN) is not drawn: bare earth here is colour only.
- Round 15 lays the scorch disc (stains); the crater floor round it still reads near black in vfx_fire_90 where the
  web's is a warm orange-brown (sRGB ~26 22 9 against 37 18 4 beside the disc, in the tree's shade): the same char and
  earth colours, lit on the web by its burning grass. That fire light and the explosion's dust column (taller and
  more opaque here, hiding the disc's middle and the rune circle on it) are fx's. The brown rim and thrown soil match (86 53 23
  against the web's 87 53 19, round 14).
- The web's frosted blades stand taller than the client's (vfx_ice centre: green above the frost line here), flora's.
- The web's flower plants spring back from a gust on their own (flora/life.js); the client's flowers only take the
  3 s blast bend.
- Marks lie on the terrain and the grass only: a deck, a bridge or a roof under a scorch shows nothing (the old fx
  decals draped over them). The stains leave a blast over a deck to fx's decal.
