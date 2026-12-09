# Player, camera, input, actors

Round 1 port of the web heroine (web `src/player/*`, `src/actors/rig.js`, `src/core/input.js`, web main 2.1.0).
Same numbers as the web; Godot's AnimationTree does the blending.

| System | Script | What |
|---|---|---|
| `input` | `systems/input/input.gd` | web BINDINGS as an InputMap, rebinding, sprint hold/toggle, gamepad, virtual source |
| `player` | `systems/player/player.gd` | the heroine: CharacterBody3D (Jolt), state machine, stamina, climb, swim, glide, broom, wardrobe |
| `camera` | `systems/camera/camera.gd` | third-person orbit, collision, broom chase, lock-on hook, cinematics, free fly |

Helpers (no system row): `systems/player/{stamina,climb,broom,wardrobe,props,arena,strip}.gd`,
`actors/{actor,actor_pose,clip_lib}.gd`.

## Numbers (web `MOVE`, `STAMINA`, `CLIMB`, `BROOM`)

Constants live in the scripts (`PlayerSystem.WALK`, `Stamina.SPRINT`, `Climb.UP`, `Broom.CRUISE` …).
`tests/test_player.gd` checks them against `data/gen/player.*.json` when the data export is present, and measures
them in the arena:

| | web | Godot (measured) |
|---|---|---|
| run / sprint | 5.5 / 8.5 m/s | 5.50 / 8.50 |
| full jump / tap hop / jump + air jump | 1.22 / 0.73–0.78 / 2.24 m | 1.22 / 0.67 (2-tick tap) / 2.24 |
| dodge | 6 m in 0.36 s | 6.26 m after 22 ticks |
| swim / fast swim | 3.3 / 5.0 m/s | 3.30 / 5.0 |
| broom cruise / boost / ceiling | 15 / 26 m/s / 300 m | 14.6 (still accelerating at 3 s) / 25.9 / 300 |

## World contract

The player uses `G.sys("world")` when it has `height_at`; otherwise it builds `PlayerArena` (heightmap, steps,
6 m wall, eave wall, ladder tower, tree, lake, pier, ceiling slab). It asks:

- world: `height_at(x, z) -> float`; optional `anchor("spawn") -> Vector3` (INF when unknown) and
  `water_level_at(x, z)` (used only without a water system).
- water (`G.sys("water")`): `sea_level` and `is_water(x, z, y)` at the ground height there (sea, lakes, the bake's
  pools); `wake(pos, strength)` each tick while she swims or skims on the broom, `spray(pos, amount)` for a splash.
  Without it: the world's `water_level_at`, else no water.
- `use_arena(at = (6000, 0, 6000)) -> origin` moves her into the arena parked off the island (|x|, |z| > 2560, at sea
  level so the broom's MAX_Y stays absolute); `use_world()` brings her back to the spawn. Tests use it; the
  out-of-world recovery (|x|, |z| > 2600, y < −60) counts from the arena origin while she is in it.
- Loading guard: with a world that has `ground_ready(x, z)` (the terrain tile's heightfield and the chunk's colliders
  are in), she never drops through ground still streaming in (after a teleport or a lake change, or on a slow machine
  whose frames carry several physics steps). Standing, she keeps her height (lifted to `height_at` if the land rises);
  falling, she falls as ever until `height_at` and lands there with the same `_land` (fall damage included) the
  heightfield gives. No hold in the air, while rising, over deep water (the water takes her first), in the arena, or
  in the broom / glide / swim / climb states; standing above the land (a bridge whose chunk is loading) at most
  `HOLD_HIGH` = 5 s; a room floor under the terrain (a few city rooms) waits where she is, the lift to `height_at`
  happens only while the heightfield itself is out. `holding` is true on a tick it held her; no safe spot is kept
  then. `tests/test_player.gd` (`_loading_guard`) stops the world's streaming and drops her 6 m and 45 m over land not
  yet in (she lands on it; the 45 m fall costs what it costs on loaded ground) and over the sea (she swims).
- Colliders on physics layer 1. Metadata read by the climb probe and footsteps:
  `climb = false` (never climbable: roofs, thin trunks), `climb = "ladder"`, `eave = true` (hang under the top
  instead of mantling), `surface = "stone" | "wood" | …`, `terrain = true` (or a body named `terrain`).
  Cylinders thinner than 0.9 m radius are not climbable.

## API — `G.sys("player")`

- Read: `pos`, `vel`, `yaw`, `state` (`ground | air | climb | swim | glide | broom | dead`), `grounded`, `on_broom`,
  `gliding`, `speed`, `sprinting`, `boosting`, `hp / max_hp`, `mana / max_mana`, `stamina / max_stamina`, `winded`,
  `outfit`, `visual_pos` (render-interpolated), `body`, `actor`, `broom` (`Broom`: `bank`, `skim`, `speed` …),
  `holding` (the loading guard held her this tick).
- Do: `teleport(p, snap = true)`, `set_control(on)`, `mount_broom()`, `dismount_broom(reason)`, `toggle_broom()`,
  `take_damage(amount, opts) -> float`, `heal(n)`, `spend_mana(n)`, `add_mana(n)`, `play_action(name, opts)`,
  `await set_outfit(id)`, `revive()`, `respawn()`, `recalc_stats()`.
- Command line: `-- --at=x,z | x,y,z`, `--yaw=r`, `--outfit=id`, `--god`, `--broom`, `--wings`, `--autostart`
  (abilities on), `--strip=kind` (captures), `--fly` (free camera), `--play` (start in play mode).
- Mode: the title flow (`ui.show_title`, called by the story) moves `G.mode` from boot to play. With no ui system, or
  with `--play`, she starts straight in play.

Events (`G.on`): `player:jump {air, climb?, wall?, water?}`, `player:land {speed}`, `player:step {surface, …}`,
`player:dodge {dir, air}`, `player:glide {on}`, `player:climb {on, kind?, how?, why?}`, `player:mantle {from, rise}`,
`player:eave {col}`, `player:slide {on}`, `player:dive {speed, from}`, `player:stroke`, `player:swim_wake {pos, …}`,
`player:splash {pos, power}`, `player:drowned`, `player:stamina {winded}`, `player:damaged {amount, element, …}`,
`player:healed {amount}`, `player:died {element, …}`, `player:respawn`, `player:outfit {id, quiet}`,
`player:mount`, `player:dismount {reason}`, `player:boost {on}`,
`broom:wake {pos, speed, height, surface, skim, drive, boosting}` (one reused dictionary: read it, don't keep it),
`input:rebound`.

Optional hooks the player calls when the systems exist: `fx.burst(kind, at, opts)`, `audio.sfx(name, opts)`,
`ui.toast(key)`, `save.flags() / get_value / set_value / setting / upgrade / ability`,
`combat.lock_target {pos, height, dead}`, `G.sys("sky")` (else the arena adds plain lighting).

## Camera — `G.sys("camera")`

`yaw`, `pitch`, `dist`, `forward`; `fov_kick(k)`, `snap()`, `set_behind(player_yaw)`,
`await cinematic(pos, look, dur, ease)`, `release()`, `track` (captures: a fixed offset that follows her).
Mouse sensitivity and invert-Y come from the settings `sens` / `invertY` (read at setup and on `settings:changed`).
The world streams around this camera, and `snap()` takes effect on the camera's next frame.
Collision: a 0.24 m lens sphere is swept from her head out to the shoulder, then out to the wanted distance, against
layer 1 (the world's static colliders, roofs' stepped slats included, and the terrain heightfield); a pull-in may lag
by at most 0.12 m, the way out is slow (2.6/s, 4/s on the broom); a start inside a solid falls back to the thin ray.
The floor under the lens is the camera's own ray (+0.35 m). What has no collider (tree crowns, foliage cards, small
props, a passer-by) thins out by an ordered dither near the lens: the `mv_near` shader global (x on, reaches 1.5 m
flora and the flower sea's heads, stems and petals, 0.6 m world toon, 0.45 m cel) while this follow camera frames her.
Rigs (trailer takes), cinematics and `track` get the lens-only reaches (0.55 m flora, 0.35 m solids, 0.3 m cel): their
foreground framing stays, a crown, a door jamb or her hat brim the lens is inside goes. Off for the free camera.
Web numbers: pivot 1.42 / 1.25 broom / 0.55 swim; distance 5.2 foot, 5.6 air or swim, 6.6 glide,
4.55 + 2.8·drive − 0.55·skim on the broom, 3.4 aiming, +1.4 locked on; FOV 60 + 13·drive (+2 sprinting) + kick.

## Input — `G.sys("input")`

`held / pressed / released(action)`, `move_x / move_y`, `take_look()`, `rebind(action, code)`, `reset_keys()`,
`set_sprint_mode("hold" | "toggle")`, `key_label(action)`, `bindings(action)`, `setting(k, fallback)`,
`sim_down / sim_up / sim_tap / sim_move / sim_look / sim_release_all` (tests, captures, touch).
Auto-forward: a press walks forward until forward/back is pressed; a short action lock pauses it; losing control
clears it (web #49).

Input owns the key format; the ui settings form calls it (`systems/ui/mv_input.gd` delegates rebind, reset and labels):

- Setting `keys` = `{action: web code}` holding only the changed actions, for example `{"jump": "KeyE"}`. A missing,
  empty or unbindable code (Escape and the other reserved keys) means the default binding. `sprintMode` = hold | toggle.
- Stored through the save system when it has `setting / set_setting`, else the ui settings store, else in memory.
  Input re-applies the bindings on `settings:changed`.
- `rebind(action, code) -> String`: the action that had the key and now gets the old one (a swap), `""` for a plain
  change, `"same"` when nothing changes (same key, unknown action, unbindable code).

## Actors

`Actor.create(asset_id, glb_path)`: the cast model, the shared clip libraries (`anim_ual`, `anim_miko`) retargeted
by bone name (`ClipLib`), an AnimationTree (locomotion BlendSpace1D on the web gait anchors, glide Blend3, two
full-body slots, two upper-body slots filtered to the upper bones), face morphs with blinks, spring bones for the
`J_Sec_*` chains. `play(state, opts)`, `move(v, back)`, `stop(layer)`, `set_expression(name, w)`, `attach(node, bone)`.

Spring colliders are the web's (`spring.js` COLLIDERS from `actors.spring`: hips, thighs, shins, chest, arms, head,
neck, bone-to-bone capsules), and each chain kind feels only its own (`KIND[kind].cols`): coat / skirt the hips, legs
and shins; sleeves the hips, thighs and chest, never the arms they hang from; tails the hips and thighs; hair the
chest, arms, head and neck, and (in code, over the data) the hips, so long hair lies on the waist instead of in it.
Skirt and coat chains also feel a sphere round each hand (`Actor.HAND_R` 0.09 m) and a capsule along a prop held in
a hand (`attach` to a hand: the wand), so a swinging skirt stops at them. While she rides, the player adds the broom
shaft (r 0.034 m) and the twig bundle (r 0.085 m) as colliders every chain feels.

**Cloth skinning** (`Actor._drape_long_cloth`, once per mesh, kept on it): garments the source rig weights to the
hips alone (her long overcoat, its lining and hem band) are re-skinned onto the skirt chains by angle round the hips
and by height, so they drape; skirts and coats already on the chains keep each vertex's share per chain but spread it
along the chain by height (no hem hanging on the second bone above its joint, which swung the wrong way round it).
The skirt / coat panels sit 9-30 cm out from these leg-hugging chains: what keeps the cloth clear is how the chains
turn, not where the joints are.

**Riding** (`SeatLift`, `systems/player/seat_lift.gd`, twice in the stack): she sits on the shaft with her legs to
one side, so her skirt and coat can only clear the broom if the hem passes over it on both sides of her seat. Each
cloth chain gets a role from where it hangs at rest: front of the leg, LAP (follows the thighs); back, UNDER (hangs
from the waist like a skirt, behind the shaft, instead of turning with the thigh into the seat); outer side, SIDE
(lies along the broom's top outward from her seat, so its outer face is up). Before the springs (`seat_lift`) the
roots over the shaft are lifted 0.07 m over its axis and UNDER / SIDE first bones are set to their drape; after them
(`seat_drape`) any segment that would pass through the shaft or the twig bundle (the broom mesh's sections plus a
0.045 m cloth margin) is turned past it to its role's side. The broom sits 12 mm lower than her seated contact
points (`Broom.SEAT`): the skirt she sits on.

**Hands off the cloth and the brim** (`ActorPose`): standing and walking, a hand inside the garment's rest shape
round the hips (`Actor._cloth_envelope`: radius per 4 cm band and 30° sector) is moved straight out onto it, plus
0.05 m (the hand, a wand's butt); a hand near her hat brim's height and inside its radius (`Actor._hat_brim`) is
moved out past the rim, so a raised wand does not run through it.

**People round her** (`systems/cast/cast.gd`): story anchors and walks can put two people on one spot, or one on
her; standing people are eased apart on their drawn positions, 0.58 m from each other and 0.8 m from her (her coat
flares to about 0.4 m), and let back as the overlap clears. A flyer's broom shows 0.2 s after the seated pose starts
fading in and goes at once when they land; on a broom, dialogue gestures play on the upper body only.

`tests/test_clip.gd` measures all this on the CPU-skinned meshes with the pose as drawn (springs and both SeatLift
stages, copied in `skeleton_updated`): coat / skirt triangles crossed by the shaft (axis and surface) and the twigs
over cruise, weave and boost; by her hands and the wand standing, walking, stopping into a gust; her hat crossed by
forearms, hands and wand through eight cast clips; spring joints inside a body collider their chain feels; two story
people on one spot beside her. Both outfits; `-- --clip-verbose` prints where and the layers' frame cost.

`ActorPose` (a SkeletonModifier3D before the springs):

- **Reach IK** (`actor.reach.R / L / FR / FL = {w, target}`), the web `twoBoneTo` / `legTwoBone`. Climbing sets all
  four on the wall face with the climb phase (web `poseClimb`).
- **Demeanor** (`pose.style = "girl"` for the heroine): small offsets on top of every clip, by state weight, so she
  moves like a girl rather than the library's neutral mannequin — idle weight on one leg (swapping every 5–9 s) with
  the free knee turned in, toes in, hands together in front, head tilted; walking with the feet on one line and the
  pelvis dropping on the swinging side while the chest stays level; running with elbows in, forearms loose, heels
  kicked up and out; knees together in the air and turned in on landing; shoulders drawn a little forward and up while
  she stands. The numbers are in `ActorPose._girl`, laid on at `ActorPose.GIRL_STRENGTH` (1.6, raised from 1.0 after
  the director's review); `-- --demeanor=k` overrides it while tuning.
  This layer is the client's own (the web has only the heroine-motion clip corrections, also ported).

## Captures

Off-screen, one launch: `tools/godot.sh --path . --resolution 1x1 --position -30000,-30000 -- --offscreen
--size=960x540 --strip=all` saves six
frames `.tmp/shots/strip_[<tag>_]<kind>_<i>.png` (`--strip=all` or a list of `idle walk run jump climb swim flight`,
`--strip-tag=` prefix) from a side camera that matches
the web `T.orbitCam('left', 4, 1.1, 0.95)`. Frames go through `G.sys("debug").capture()`, which draws the
frame first (the parked off-screen window is occluded on macOS).

## Not yet

- Foot planting / leg yaw / head look-at, the landing-knee and broom-pose fits (web `fitLandingKnee`, `fitBroomPose`).
- Gait cycles are not phase-locked across the blend space (Godot's sync keeps time, not foot contacts).
- A wardrobe change restarts the clip instead of carrying its time.
- Stamina ring and toasts belong to the UI round; gamepad buttons are not rebindable.
- The glTF importer reports sparse-accessor size mismatches on the cast models; blend shapes load, not checked shape
  by shape.
