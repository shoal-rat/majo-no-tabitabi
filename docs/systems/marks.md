# marks: magic's marks on the land

`systems/marks/marks.gd` (`G.sys("marks")`) ports what the web's spells leave on the ground and in the grass:

- the **scorch layer** (`src/world/terrain/textures.js` ScorchLayer, painted on `terrain:scorch` in
  `src/world/terrain.js`): burn, wet and frost marks that fade back;
- the grass's **blasts** (`src/world/flora/grass.js` gBlast): every `element:applied` and `fx:blast` bends the field
  outward;
- the cast **shapes** of `src/fx/air-frost.js`: the crystal cluster of an ice hit (frostBloom) and the air sheets of a
  gust (windWake), in `systems/marks/air_frost.gd` + `air_frost.gdshader`.

Everything here is look only. Fire spread, damage, statuses, reactions and the destruction burns list (the rewind)
are unchanged and never read the map.

## The mark map

| | client | web |
|---|---|---|
| texels | RGBA8, 2 m, the web's grid (x = 0 on a texel edge) | RGBA8, 2 m, 2560² over the whole world |
| channels | r burn, g wet, b frost (a unused) | r burn, g wet, b frost, a forest floor |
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

## What the shaders do (`render/marks.gdshaderinc`)

Globals (`project.godot` `[shader_globals]`): `mv_marks` (the map), `mv_marks_rect` (window x0, z0 m, size m, game
time s; size 0 while no tile holds a mark, and then the shaders skip the texture read), `mv_blast_a` / `mv_blast_b`
(8 blasts, a column each: x, z, birth s, strength). `mv_marks_at(xz)` reads the map (0 outside the window, faded over
its last 16 m).

- **Grass** (`render/grass.gdshader`, web `gGround` / `gBend` / `vGCol`): no blades on a burn until it has faded below
  0.58 (~2.5 min), then they grow back from its edge (~6 min); wet ground × (.62, .68, .78); frost whitens the blades
  to `0xe8f4ff` (× .8 by 0.6). Blasts: an outward shock ring running at 16 m/s (2.5 m wide, strength k × (1 − age / 3)
  × 1.6) and a flattened disc (full within 3k m, gone at 6k m, × e^(−1.2 age) × .8) that lays the blades down by .6 of
  it; off after 3 s. k = min(3, radius × .6) for `element:applied` (× 1.6 for wind), min(3, radius × .5) for `fx:blast`.
  Flowers take the same bend, lie down by 0.68 of the flattening (round 13, web meadowFlowers.js) and vanish on burns.
  The broom's wake (laid lanes, stripped petals) is `docs/systems/wake.md`.
- **Terrain** (`render/terrain.gdshader`, web shader.js "scorch layer"): char `0x2e2622 → 0x463a32` by the ground noise
  where smoothstep(.3, .8, burn × (.85 + .3 n)) (× .92), so it thins out in patches as it fades; wet × (.58, .64, .74),
  muddier on char (× (.62, .5, .42)), not under water; frost `0xe4f2ff` (× .85 by 0.6; half at night).

## The shapes (`systems/marks/air_frost.gd`)

Two MultiMesh draws (ribbons: 24 slots, prisms: 64), a (u, v) grid bent in the vertex shader, unshaded, premultiplied
with the web's small additive share (ribbon .18, prism .06), the erosion threshold eating a procedural noise (streaks /
7 × 7 cells, made in the shader). A kind with nothing alive is hidden.

| shape | when | numbers (web) |
|---|---|---|
| frost bloom | `element:applied` ice (not a field's tick): on the ground at r 1.08 sc, h 1.9 sc, 1.14 s, sc = clamp(radius / 3.4, .5, 2.6) (web shatter_ice); a hit on a body (`no_ground`): .66, 1.23, 1.06 s (hit_ice); ice cast: at the wand .2, .35 (big .6), .43 s | 7 prisms (4 on low quality) on the golden angle, the middle one 1.15 h, the others .81 / .58 h at .51 / .90 r, leaning out, grow .53 → 1, erode −1.3 → .95, `0x1e68a8 → 0xbaf4ff` |
| wind wake | wind cast: at the wand 1.45 m × .46 (big 2.6 × .8), .32 s; small form: down the cone 12.2 m × 2.36, .7 s | 3 sheets (2 on low), twisting 4.6 rad/s, grow .41 → 1, erode −.15 → .87, `0x53bfa6` / `0x8bdbc0` rims `0xf0ffed` |

The leaf burst of the gust (`fx.burst("leaves")`) and the cone stay in `systems/spells/forms.gd`.

## Cost

- Map: 256² RGBA8 = 256 KB, one `ImageTexture.update` on a frame where something changed (a paint, the 1 Hz fade
  while marks live, a window move); nothing while the land is clean.
- Reads: one `mv_marks` read per grass blade vertex and per terrain fragment while any mark lives, none otherwise; the
  grass also tests 8 blast slots (uniforms) per vertex.
- CPU: a paint touches (2.5 r / 2 + 2)² texels; a fade pass walks only the live 16² tiles; a window move clears and
  repaints a 64-texel strip.
- Shapes: 2 draws while any shape lives (≤ 64 prisms × 32 tris, ≤ 24 ribbons × 192 tris).

## Verify

`tools/test.sh --only=test_marks`: paint / ragged edge / channel mixing, fade rates, erase and restore, the window
leaving and coming back (repaint), the events, destruction's stars and `elements.scorch` landing in the map without a
decal, blasts on, off after 3 s, the shapes of an ice hit and a gust. Look: `.tmp/marks/probe_marks.sh` (the parity
kit's vfx_fire / vfx_ice / vfx_wind at 0.5, 2 and 8 s).

## Not yet

- Grass cleared by destruction (`terrain:scorch` kinds `clear` and `strip`: craters, a lingering tornado) is not read
  by the grass shader yet (web `gCraters` / `scarFeed`); the blades still stand in a fresh crater.
- The web's flower plants spring back from a gust on their own (flora/life.js); the client's flowers only take the
  3 s blast bend.
- Marks lie on the terrain and the grass only: a deck, a bridge or a roof under a scorch shows nothing (the old fx
  decals draped over them).
