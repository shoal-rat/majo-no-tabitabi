# life: ambient (City of Magic smoke, lanterns, pigeons, cats, glints, book carts, warm windows, mist)

Port of web `src/world/life/city-ambient.js` (art round 2, "a living city") and `src/world/city-mist.js`, numbers as
in web 2.1.0. The module is purely visual: no colliders, no physics, no save state, no events, no player text.

Files: `systems/life/ambient.gd` (the life module: spots, tiers, meshes, per-frame state, capture scenes),
`ambient_geo.gd` (a small port of the web GeoBuilder: colour, tri, box, lathe, tube, append),
`ambient_body.gdshader` (pigeons, cats and the book cart: vertex motion plus the look's toon light),
`ambient_smoke.gdshader`, `ambient_glint.gdshader`, `ambient_lantern.gdshader`, `ambient_window.gdshader`,
`ambient_mist.gdshader`, `tests/test_life_ambient.gd`.

## How it works

- `systems/life/life.gd` loads the module and calls `setup(life)` once, then `update(dt)` every frame.
- `setup` reads the spots from `data/life_city.json` (`dress` and `mist`, exported from the running web build by
  `tools/life/export-city.mjs`) and the BELL box from `data/gen/bellcrown.json`. It builds everything once, at the
  tier from `life.tier`.
- Each kind is one `MultiMeshInstance3D` (one draw) under `life.root/ambient/city-ambient`. The mist is a sibling
  node because its visibility test is separate. Instances are written once, as one buffer, when the module builds.
- `_instance_buffer` packs twelve transform floats, an explicit white RGBA multiplier for the painted
  bodies, then four optional animation floats. This keeps the paint on the cats, pigeons and book carts
  independent of their phase on WebGL. The tests inspect the packed rows before the renderer reads them.
- All motion runs in the shaders from one time value, `u_time`. It is the module's own clock and wraps at 3600 s, like
  the web `uTime`. Every per-instance value (phase, coat colour, mist size / seed / speed) is in `INSTANCE_CUSTOM`.
- Per frame the CPU sets a few uniforms and two visibility flags. It does not allocate, touch instances or walk the
  scene:
  - `u_time` on each material;
  - the group's visibility: shown while the camera is within 420 m of (BELL.x - 2, BELL.z - 90);
  - `u_light` on the smoke, which goes grey as the light falls;
  - the window opacity;
  - the mist's visibility (camera within 2600 m of the BELL box centre) and its `u_day` and `u_alpha`.
- Light: the web's `G.env.light` is `daylightAt()`, the veil times the solar transmission, floored at 0.02. The client
  uses `G.sys("sky").weather.sunlight` (= (1 - night) × (1 - 0.95 eclipse)) with the same 0.02 floor, so the windows
  also come up during the eclipse.
- Lit bodies (pigeons, cats, cart) use `ambient_body.gdshader`. Its `light()` is `render/toon.gdshader`'s, unchanged,
  because the environment's ambient is black and a plain material would go dark. Look knobs: pigeons and the cart
  `look_a` (0.3, 0, 0.4, 1); cats rim 0.4, as the web `look: { rim: 0.4 }`. Vertex colours are the web's linear
  colours.
- Unlit kinds: smoke (blend mix, fogged), glints (additive, no fog), lanterns (opaque, fogged: paper that
  takes the light of the sky by day, the web `glow(0xffb45c, 2.1)` from dusk on), windows (blend mix, fogged), mist (blend mix, no fog, render priority 2 like the web `renderOrder`).
  The windows are pulled 0.05 % toward the camera in view space, in place of the web's polygon offset.
- The billboards (smoke, glints, mist) build the quad in view space (`skip_vertex_transform`). Every MultiMesh has a
  custom AABB padded around its instance origins, since the shaders move vertices away from them (smoke rises 5.5 m,
  mist puffs drift 9 m and are up to 120 m wide).

## Numbers carried over (web 2.1.0)

| kind | per spot / motion | look |
|---|---|---|
| smoke | puffs per chimney T2 6 / T1 4 / T0 3 (a third of the chimneys). Multi-flue stacks spread puffs 0.68 m apart. Cycle `fract(t·0.085 + phase)` (11.8 s): rise 5.5 m, drift (1.6, 0.9) m plus a 0.35 m sway, size 0.45 → 1.9 m. Phase k / per + hash01(x, z) · 0.37 | alpha 0.42 × soft disc × fade in / out; colour mix((0.55, 0.55, 0.6), (0.93, 0.92, 0.9), light) |
| lanterns | lathe of 7 rings × 8 sides, scale 0.9 + 0.3·hash01(x, z). Bob 0.45 m at 0.55 rad/s, sway 0.25 m at 0.31 rad/s | oiled paper in two tints over bamboo hoops, gilt caps; by night linear 0xffb45c × 2.1, brightest low in the belly |
| pigeons | T2 18 / T1 12 / T0 6 per fountain. Every third bird on the rim (r - 0.15, +1.03 m), the rest at r + 0.8 + 3.5·hash01. r = 3.9 m. Peck `pow(max(0, sin(t·2.3 + φ·37)), 6)` × 0.9 rad | body 0x8d929c, neck 0x6f8a8a, beak 0xd8a05a, tail body × 0.7 |
| cats | scale 1.6. Tail wag 0.09 m at 1.3 rad/s, head turn ±0.35 rad at 0.37 rad/s | coats 0xe39a52, 0x2c2a2e, 0x9a9aa2, 0xf2ede4, 0x7a5a3e by hash01(z, x); ears (0.85, 0.72, 0.72) |
| glints | 5 per shop window, spread 1.2 × 0.8 m, +0.15 m out. Cycle 2.86 s: rise 0.5 m, size 0.18 · sin(πt) | (1, 0.92, 0.65) × 2.2, additive |
| books | cart floats at 0.75 m with 0.12 m bob and 0.06 rad sway. A separate ledger bobs 0.08 m and slides 0.1 m. | stitched bindings, eight upright books and one turning leaf |
| windows | 0.64 × 1.98 m pane, 1.66 m up, 0.0215 m out, width × the spot's scale | 0xffc27a, opacity 0.85·k, k = clamp((0.72 - light) / 0.4) |
| mist | drift ±9 m in x, ±7 m in z, ±1.5 m in y, at 0.035–0.071 rad/s. Size × (0.92 + 0.08 sin), quad 1.6 × 0.75 of size. Fades in from 18 to 70 m and out from 1600 to 2300 m | shade = fog · (0.85 + 0.25 day). lit = mix(fog, (1, 0.97, 0.92), 0.65 day) · (0.6 + 0.5 day). alpha (0.54 - 0.22 rain) · (0.45 + 0.55 day) |

Spot recovery:
- Pigeons: the export stores each fountain as the mean of its 18 birds. The module snaps it back to the nearest
  `plan.squares` centre within 4 m. Recomputing the web's bird placement from those centres reproduces the exported
  means exactly.
- Glints: the export stores each shop window as the mean of its 5 sparkles. The real spot is within about 0.15 m of
  that mean.
- Lanterns, cats: exported positions are rounded to 1 cm, so their hash-based scale and phase differ from the web's.
  The spread is the same.

## Instances and draws per tier

Life tier → web tier: low (0.3) → T0, med (0.65) → T1, high (1.0) and ultra (1.3) → T2. The mist uses the web
quality density: low 0.5, med 0.75, high 1, so 70 × density puffs.

| tier | smoke | lanterns | pigeons | cats | glints | books | windows | mist | draws (day / night) |
|---|---|---|---|---|---|---|---|---|---|
| low | 147 (49 chimneys × 3) | – | 18 | – | – | – | – | 35 | 3 / 3 |
| med | 584 | 72 | 36 | 59 | 225 | 34 | 5982 | 53 | 7 / 8 |
| high | 876 | 72 | 54 | 59 | 225 | 34 | 5982 | 70 | 7 / 8 |
| ultra | as high | | | | | | | 70 | 7 / 8 |

Draws: the windows draw only while k > 0.01. Outside 420 m only the mist draws; past 2600 m nothing does. Triangles:
lantern 96, pigeon 72, cat 162, book cart 908, quad 2. CPU per frame: about 0.02 ms (life `ms` with the module on, high tier).

## Tests and captures

- `tools/test.sh --only=life_ambient` checks:
  - the spot counts against `data/life_city.json`;
  - pigeon fountains on square centres;
  - the tier mapping and the instance and draw counts for every tier;
  - near and far visibility (inside, 500 m out, 3000 m out);
  - the windows off by day, half on at light 0.52 and on at night, both from the sky's noon and 23:00;
  - the mist thinner at night and in rain;
  - the time uniform reaching the shaders;
  - `clear()` freeing everything and `update()` rebuilding.
- Captures:

  ```
  tools/godot.sh --path . --resolution 1x1 --position -30000,-30000 -- --offscreen --size=1600x900 \
    --life-shots=ambient_day,ambient_roofs,ambient_dusk,ambient_mist
  ```

  - `ambient_day`: the west fountain square at 10:00, at pigeon height.
  - `ambient_roofs`: a cat on its ridge with two smoking chimneys behind it. The camera spot was picked clear of the
    roofs with the plan's sky grid.
  - `ambient_dusk`: the central square at 19:00, with the windows and lanterns lit.
  - `ambient_mist`: the plateau from 60 m above the eastern woods, with the mist skirt below the walls.

## The book carts

The active city export includes 34 book carts in `dress.books`. They share the
geometry from `systems/world/book_cart.gd` in one draw. Two tall bindings once passed the old
420 mm motion threshold. Instead the shader uses a part tag
in UV.x for that book and another for its moving leaf. Rotate the leaf around
the fold before rocking the whole tray. Even a 424 mm top edge stays attached.
The flying shelf eases clear of an approaching visitor, moving out under
the end of the awning then overhead. The visitor uniform uses the actor's
feet so orbiting the camera cannot lift a shelf. When a vertical approach
leaves no clearance it folds away briefly, then unfolds beneath the rider.

The carts at rest in front of the windows are separate scenery. The window trim
bake finds rows of seven closed covers in the static meshes by their edge lengths,
spacing and heights. The 24 matches get a jacket, raised spine, wheel hubs and
axles in one instanced batch per affected chunk at all quality settings. Each
gets one box with automatic climbing disabled. The street ahead stays open.
`python3 tools/look/window_trim.py` refreshes both the pane and cart positions.

## Missing / known

- Phones use the web's T0; the client has no phone tier, so low = T0.
- The cart's wood surface detail (web `surface: 'wood', look.detail 0.4`) is not carried over. The body shader uses
  plain vertex colours with the look's painted wash.
- Pigeons standing in the client's grass (grass range 45–125 m) are mostly hidden by it. The web places them the same
  way.
- The windows and lanterns read cream rather than orange after the AgX tone curve. The web runs the same curve in its
  post pass, so this matches.
- `u_time` wraps at 3600 s. The mist (the web's own time never wraps) and the sway terms jump once an hour.
