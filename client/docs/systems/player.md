# Player, camera, input, actors

The shared Godot exports use a 1,250 m flight limit. This leaves 161.6 m
of headroom above the new Frostwatch summit. Ground probes can reach the
coast from the new limit. When loading an older journey, the player stands
at least as high as the rebuilt ground. Cruise, boost, climb and mana use
are unchanged. See [measured relief](wonders.md#measured-relief).

Round 1 port of the web heroine (web `src/player/*`, `src/actors/rig.js`, `src/core/input.js`, web main 2.1.0).
Same numbers as the web; Godot's AnimationTree does the blending.

| System | Script | What |
|---|---|---|
| `input` | `systems/input/input.gd` | web BINDINGS as an InputMap, rebinding, sprint hold/toggle, gamepad, virtual source |
| `player` | `systems/player/player.gd` | the heroine: CharacterBody3D (Jolt), state machine, stamina, climb, swim, glide, broom, wardrobe |
| `camera` | `systems/camera/camera.gd` | third-person orbit, collision, broom chase, lock-on hook, cinematics, free fly |

Helpers (no system row): `systems/player/{stamina,climb,broom,wardrobe,props,arena,strip}.gd`,
`actors/{actor,actor_pose,clip_lib}.gd`.

### Cotton nightdress

The shared `voile` choice opens with `majo_finished`. The wardrobe uses five paintings across the desktop and a
horizontal strip on touch. A tap equips on release. Dragging leaves the selected outfit in place.
`systems/save/save.gd` reads the draft `nightgown` key in both save fields without changing the story flags.
`actors/voile_drape.gd` runs after seat and foot placement on this rig only. The upper rows fold over the two thighs,
then the free rows settle around the shins. High and medium tiers add stitched trim using those same skin weights.
Rebuild the mesh per [the pattern notes](../../../docs/api/heroine.md#nightdress), sync its manifest, then bake actor
light, clearance and draw skin. Run `test_clip`, `test_motion`, `test_filigree`, `test_player` and `test_save`.

## Numbers (web `MOVE`, `STAMINA`, `CLIMB`, `BROOM`)

Constants live in the scripts (`PlayerSystem.WALK`, `Stamina.SPRINT`, `Climb.UP`, `Broom.CRUISE` …).
`tests/test_player.gd` checks them against `data/gen/player.*.json` when the data export is present, and measures
them in the arena:

| | web | Godot (measured) |
|---|---|---|
| run / sprint | 5.5 / 8.5 m/s | 5.50 / 8.50 |
| full jump / tap hop / jump + air jump | 1.22 / 0.73–0.78 / 2.24 m | 1.22 / 0.67 (2-tick tap) / 2.24 |
| dodge (an upright wind step, see [motion.md](motion.md)) | 6 m in 0.36 s | 6.26 m after 22 ticks |
| swim / fast swim | 3.3 / 5.0 m/s | 3.30 / 5.0 |
| broom cruise / boost / ceiling | 15 / 26 m/s / 300 m in the historical JS fixture | 14.6 (still accelerating at 3 s) / 25.9 / 1,250 m |

During Saya's three laps, the approach to the south arch and the four street bends
each open a 1.25 s window for a tighter turn. Releasing the stick during that window brakes at 20 m/s², the same
rate used when pushing back. At 15 m/s this yields roughly 5.5 m of travel before
stopping. Holding forward still drives the broom. The window ends on flight time
and clears on mounting. Outside the window neutral input coasts at 5.5 m/s².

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
  out-of-world recovery (|x|, |z| > `OUT_OF_WORLD` = 3000, y < −60) counts from the arena origin while she is in it.
- World edge (baked world only, not the arena): the baked square is ±2560 m, the coast reaches |x| 2440 m, |z| 1500 m,
  and the sea goes on past both. In `move_body` the outward part of her velocity fades over the last `EDGE_BAND` =
  100 m before `EDGE` = 2800 m (per axis, from the island's centre), so flying or swimming out to sea she slows to a
  stop there; inward and along the edge she moves freely. The out-of-world recovery lies past the edge, so only a
  real fall out of the world trips it. `tests/test_player.gd` (`_world_edge`) flies her across 2600 m, into the edge
  on a side and at a corner, and out of the world.
- Being set down. `put(p, snap = false)` is the one way to place her where she has not walked to: a journey loaded, back
  from the water, a lost fight or a fall out of the world, a cut of the story. It loads what is missing there (the world's
  and the region's `reach`; up to 1.5 s when it lies far off, so the picture should be dark), then takes `p` if she has
  room there (`world.fit`), else a free floor within 2.1 m, else the nearest ground under the open sky: on her own level
  if there is any (the street, not the roof of the house she was in), or a roof. It takes the lens along (`camera.snap`).
  If she still falls half a second later, what `p` lay on is gone (a raft, a pillar of ice, an old save made in the air):
  she is put on the ground below. `teleport` only moves her: for places a few steps away, tests and captures.
- The way back. `safe` is the last dry ground she stood on. The water (2.3 s after her last breath), a lost fight (2.8 s)
  and falling under the land with nothing below (0.45 s, or y < −60) put her there; the world keeps the solids of that
  spot loaded however far she flies, and the picture goes dark round the moment (`ui.dip`). `rest_place()` is what a save
  stores: where she stands or swims, from the air the nearest firm ground below (not the top of a trunk), and `safe`
  while she lies there, sinks or falls out of the world. `tests/test_placement.gd` goes through all of it.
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
  A ledge that lies behind another face is none (`climb.gd _behind`): she is never lifted into a hill or through a wall.
  Wedged for `JAM_T` between faces all too steep to stand on (two rocks, a rock and a roof) she stands there and can jump.
  Cylinders thinner than 0.9 m radius are not climbable. On the final 1.5 m of a drop with no movement input or horizontal momentum, facing a wall no longer catches it. Steering in still catches it, as do upward jumps and long falls. Tests pair the two approaches on the same arena wall.

The 0.55 m walking step limit uses the height at the point of contact.
On the rounded cap that can be several centimetres above the feet.
The run into the bookshop in `test_inn_lane.gd` used to step an effective
0.71 m onto the books and catch the wall behind them. A deliberate jump
can still reach the top. `test_movement_cues.gd` checks ordinary stairs in
both directions.

### Mounted clearance

While riding, a second capsule (1.94 m long, 0.12 m radius) follows the shaft's heading and pitch about the seat.
Both ends move with the normal character sweep. Dismounting removes it from contact. Mount and hover lifts
also sweep into overhangs. The hair and coat still have their own spring contacts.

## API — `G.sys("player")`

- Read: `pos`, `vel`, `yaw`, `state` (`ground | air | climb | swim | glide | broom | dead`), `grounded`, `on_broom`,
  `gliding`, `speed`, `sprinting`, `boosting`, `hp / max_hp`, `mana / max_mana`, `stamina / max_stamina`, `winded`,
  `outfit`, `visual_pos` (render-interpolated), `body`, `actor`, `broom` (`Broom`: `bank`, `skim`, `speed` …),
  `holding` (the loading guard held her this tick). `broom.thrift` (0..1 of what a boost costs, a [knot](knots.md)'s work) and
  `broom_node()`, where the charms hang. On the broom mana comes back as it always does (`MANA_NIGHT`, `MANA_DAY`), whatever she drank or tied.
- Do: `put(p, snap = false)`, `teleport(p, snap = true)`, `rest_place()`, `set_control(on)`, `mount_broom()`, `dismount_broom(reason)`, `toggle_broom()`,
  `take_damage(amount, opts) -> float`, `heal(n)`, `spend_mana(n)`, `add_mana(n)`, `play_action(name, opts)`,
  `await set_outfit(id)`, `revive()`, `respawn()`, `recalc_stats()`.
- `set_state` settles what one state owes the next: whatever holds her up (ground, wall, water, broom) gives the second jump
  and the air dodge back, and whatever catches her in the air (wings, wall, water, broom) ends the fall and the dodge.
- Command line: `-- --at=x,z | x,y,z`, `--yaw=r`, `--outfit=id`, `--god`, `--broom`, `--wings`, `--autostart`
  (abilities on), `--strip=kind` (captures), `--fly` (free camera), `--play` (start in play mode).
- Mode: the title flow (`ui.show_title`, called by the story) moves `G.mode` from boot to play. With no ui system, or
  with `--play`, she starts straight in play.

**Field walls and fences** ([low walls](world.md)) she hops over: at a run 0.17 s before she would touch one, in stride and
without losing pace; leaning on one from standing, after 0.15 s. It is the usual jump at its full height, whatever the key
does, and sends no `player:jump`. Coming down on one, from a jump or off the broom, she stands on its top. Guarding, wading or
in the middle of a dodge she does not hop.

Events (`G.on`): `player:jump {air, climb?, wall?, water?}`, `player:land {speed}`, `player:step {surface, speed, left}`,
`player:dodge {dir, air}`, `player:glide {on}`, `player:climb {on, kind?, how?, why?}`, `player:mantle {from, rise}`,
`player:eave {col}`, `player:slide {on}`, `player:dive {speed, from}`, `player:stroke`, `player:swim_wake {pos, …}`,
`player:splash {pos, power}`, `player:drowned`, `player:stamina {winded}`, `player:damaged {amount, element, …}`,
`player:healed {amount}`, `player:died {element, …}`, `player:respawn` (she falls and gets up: `state.stats.deaths`; the metres
she travels herself add up in `state.stats.distance`), `player:outfit {id, quiet}`,
`player:mount`, `player:dismount {reason}`, `player:boost {on}`,
`broom:wake {pos, speed, height, surface, skim, drive, boosting}` (one reused dictionary: read it, don't keep it),
`input:rebound`.

Optional hooks the player calls when the systems exist: `fx.burst(kind, at, opts)`, `audio.sfx(name, opts)`,
`ui.toast(key)`, `save.flags() / get_value / set_value / setting / upgrade / ability`,
`combat.lock_target {pos, height, dead}`, `G.sys("sky")` (else the arena adds plain lighting).

### Wings of light

Where the [wings](arts.md) are hers, {jump} pressed again in the air opens them once the air jump is spent, and holding it
does so as she falls. 9.5 m/s forward and 2.3 m/s down, stamina while they carry her; {sprint} and {descend} sink
faster; letting go folds them. They are slower than the broom, so no trip gets shorter. The breeze moves her a little:
`wings_tail` (−1 the wind in her face … 1 a gust at her back) and `wings_lift` say what she feels.

`systems/player/light_wings.gd` draws them: 43 feathers a side in three rows, one mesh, folded and beaten by its shader.
They open with one deep beat (0.42 s), ride still, breathe in a lift, spread and beat once into a gust, lie back in a head
wind, bank with her, cup the air on the last 2.6 m and go out in flakes. She lands on a soft knee with a ring of dust and
takes no fall damage. The [patrols](combat.md#passing-a-patrol) hear a gliding witch at 0.45 of the distance. Where a
[return bell](windbells.md) still sleeps the wind lends her nothing, and a flight that drifts in is set down.

### Air that carries her

Both ways of flying ask [the winds](winds.md) each tick. On the broom: `broom.air` (x, z a push to the side, y lift; it is
added to her speed, and what a wall takes off her is counted without it) and `broom.carried` (0…1: she leans to one side in
a warm column, and the lean has become a circle inside it; the lens comes round with her, `_pace` is how fast she goes; she
takes the whole lean however slow that is, and slips only a third as far to the side).
Lift does not brake her, and a dive through rising air is no faster. On the wings: `winds.under(pos)` in place of the
elements' wind alone, and the same circle. The camera has `air` (she is carried: further back, looking up) and `air_open`
(the top: wide, looking down over the land), both set by `systems/winds/signs.gd`.

### Low passes and overhangs

Holding boost, forward and descend follows the land instead of starting the automatic brake.
Release boost to settle, or use the broom toggle near the ground to commit to landing.
Exhaustion and the deep-water dive still take priority. If a climb hits a ceiling, a short
wall probe distinguishes a lip with clear space outside from a continuous roof. The broom can
back out of a lip only while rising. Normal swept movement still checks the head, feet, nose
and bristles. Releasing climb cancels the assist immediately.

## Camera — `G.sys("camera")`

`yaw`, `pitch`, `dist`, `forward`; `fov_kick(k)`, `snap()`, `set_behind(player_yaw)`,
`await cinematic(pos, look, dur, ease, exact)`, `release()`, `track` (captures: a fixed offset that follows her).
Mouse sensitivity and invert-Y come from the settings `sens` / `invertY` (read at setup and on `settings:changed`).
In free broom chase over water the shoulder drops by up to 1.05 m and the boom extends 0.95 m.
This leaves room for the reflected hat without changing the steering pitch. The adjustment releases
between 1.55 and 4.5 m, for steep views, targets and cinematics. Lens clearance uses the local pool level.

In a free orbit on foot, a high look brings the camera up beside the shoulder. Sweep the arm
along the shallower path first, then construct the view along the original aim. On level ground
the lens stays at least 0.7 m high. A shortened arm against a wall can still fade the entire rig.
On a clear flank the upper body and the rim light stay solid even from a metre away. The free
look, zoom and spell ray stay live throughout. Flight and an active lock keep their own framing.

The world streams around this camera. `snap()` takes effect on the camera's next frame; when she has been set down more
than 100 m away the node moves to her at once, so that the world's next look round is already at the new place.
A 0.24 m lens sphere sweeps from the head to the shoulder and then to the desired distance against layer 1.
Recovery is gradual (2.6/s, 4/s on the broom). After a close squeeze on foot, recover the first
two metres more quickly (up to 9.4/s) so she can see herself step away. In a free orbit, if
a column or a doorpost forces the arm below 1.47 m, test a sideways step to either shoulder.
Check both swept legs, the face, the chest and the width of the brim before accepting the view.
Keep a small preference for the current side while moving. Leave aim, lock, dialogue and flight alone.
A final sweep starts inside the actual capsule so pivot lag,
the floor clamp and shake cannot push the eye past a close wall. There is no minimum pull-in distance.
On foot, when a parapet catches that sweep but leaves the shoulder clear, verify both the
way up to eye height and the full route from there to the camera. A wall still cuts the view short.
In a free broom orbit just below a roof, a second sweep from lower in the capsule keeps
the desired eye if the lip only grazes the head sweep. For a deep overhang a clear shot
under it can replace the collapsed arm, releasing back to the requested pitch over 0.38 s.
Spell aiming starts at the safe unshaken position.

**A story shot** (`cinematic`) is written as a place and a thing to look at, often relative to where she happens to
stand, so the camera checks the place before it flies there (`shot_place`; a few hundred rays, once per shot):
- The lens stays 1.2 m over the land, where the grass stands, and 0.35 m over water.
- The place is kept when the lens stands in the open there and sees what it films, or at least 14 m toward it. What is
  narrower than 0.7 m (a trunk, a post) belongs in the picture. A thing with walls of its own may end the view.
- Otherwise a place round her is taken, nearest the asked one first: turned by 0, 0.45, 0.9 or 1.4 rad to either side, at
  the asked height or 0.8 m higher, drawn in where a wall stands between. A shot from more than 14 m away, where she is not
  the subject, is only lifted out of the roof it would stand in.
- A house in the lens' path makes the pan a cut.
- `exact = true` takes the place as it is written: a low or tight shot somebody has looked at (her pillow at the inn).
A shot that is dropped on its way (another shot, a line, `release()`, a new journey) still lets whoever waits for it go on.
The floor under the lens is the camera's own ray (+0.35 m). What has no collider (tree crowns, foliage cards, small
props, a passer-by) thins out by an ordered dither near the lens: the `mv_near` shader global (x on, reaches 1.5 m
flora and the flower sea's heads, stems and petals, 0.6 m world toon, 0.45 m cel) while this follow camera frames her.
Rigs (trailer takes), cinematics and `track` get the lens-only reaches (0.55 m flora, 0.35 m solids, 0.3 m cel): their
foreground framing stays, a crown, a door jamb or her hat brim the lens is inside goes. Off for the free camera.
Plants and things are gone at 68 % of the reach already, so a post or a hung cloth right before the lens disappears instead
of drawing a net of dots over the picture; people keep the long, soft band (35 %, `render/sightline.gdshaderinc`).
If the arm collapses against a wall, the far brim may still be more than 45 cm from the lens.
Both cel and ink use the same noise and fade the rig as a whole between 1.64 and 0.90 m
from the head. The follow focus identifies the rig by its root. The camera keeps its
usual layers so the planar reflection and shadows survive. The folding wand, summoning glint
and apprentice's three bellflowers opt into the same fade even though their origins are on moving
bones. If the chase lens is behind a nearby actor, the foreground cel fade reaches 1.31 m.
In conversation a negative follow radius selects a speaker or a wider pair. The meadow lowers
whole stems from their roots in a narrow corridor in front of them. Branches and flower heads
open around the line of sight. Ordinary rigs, mirrors and the free camera keep their own framing.
Web numbers: pivot 1.42 / 1.25 broom / 0.55 swim; distance 5.2 foot, 5.6 air or swim, 6.6 glide,
4.55 + 2.8·drive − 0.55·skim on the broom, 3.4 aiming, +1.4 locked on; FOV 60 + 13·drive (+2 sprinting) + kick.
In a fast fall she gets at most 1.4 m ahead of the pivot (`FALL_SLACK`; rising 3 m), so she stays in the picture down to the
landing.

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

### Camera casting

The optional setting lives on `G.sys("input").hand` for one play session. It starts disabled, has
no save key and cannot be enabled by importing settings. Capture runs only in focused play and
the explicitly opened practice room. Dialogue, ordinary menus, switching applications and leaving
practice shut down the provider and clear the mirror, steering and recognition.
Resuming the same session requires a fresh open palm before casting. Returning to the title forgets the opt-in.
A failure, denial, 30 s consent timeout or 2.6 s without video after startup disables the feature.
Ordinary bindings remain available.

Raise the right hand beside the shoulder, palm forward. Show the palm for 165 ms, close it for
85 ms or more and reopen it to release the selected element. A closing fist can complete the
165–250 ms arming interval if at least two consecutive palm observations span 75 ms or more
and the final gap is at most 125 ms. After selecting an element or finishing a point with a
target still locked, a 110–250 ms transition can use a palm span of at least 50 ms and a final
gap of at most 90 ms. Both the fist and reopening still require three fresh samples each. A level-one spell fires on reopening. Without a selected element the same
sequence taps the basic attack. A level-two element uses normal charging, including the 0.9 s
threshold and the sustained sun beam. After arming, hold a V for 270 ms to repeat basic attacks.
A deliberate V during a charge cancels it first, including its practice power bonus. A momentary
unclear frame stops repetition immediately. Holding a fresh V can start it again if the hand
remained visible and the interruption stayed below 250 ms. On Web, touching the two fingers of an
active V stops fire immediately. While the pair stays visible, reopening within 800 ms can start
a new 270 ms V hold. A different gesture, ambiguity or hand loss cancels that opportunity.
Losing the hand disarms the session.
Movement, element selection and target lock retain their existing bindings.

An extended index can start either interaction below without arming a cast. The initial pose
chooses the interaction. Once it starts, either index shape can steer the pointer. After selecting
an element, move at least 16% of the guide width away from the confirmation point and point
forward for 225 ms across at least three new samples to start aiming. Target dwell starts from
zero. A continuing point confirms only once. Lower the hand or show the palm to start over.

- Raise the index vertically for 225 ms. The fingertip at that moment becomes the wheel centre.
  Move it by at least 6.6% of the guide width towards one of eight sectors. Once highlighted, a sector
  stays active down to 4.6% displacement and up to 0.51 radians from its centre. Only the displayed
  star eases towards the icon. Dwell for 390 ms over a learned element to select it.
  Lowering the hand closes the wheel without changing the element.
- Point forward for 105 ms with the fingertip visible at a slight angle. When the measured palm
  radius exceeds 12% of the guide width, allow 165 ms for the fingertip to settle before using
  its height. The mirror marks it immediately. The star maps mirrored
  guide coordinates to the viewport. The active area is 38% by 34% around (0.50, 0.38).
  On Web the active area expands smoothly to 56% square as palm radius moves from 12% to
  16% of guide width. For a close hand, the initial fingertip height within 32–64% of the guide
  sets the horizon. In practice the horizon follows the row of disks at 40% of screen height.
  The camera samples hand size once on entry. If a close hand starts just above eye level,
  its resting height can follow the finger down towards that line during the first 120 ms,
  by at most 5% of the guide width. This runs alongside normal pointing.
  Raising a low hand gradually gives back vertical travel. At the rim the active area slides
  to absorb overtravel. The mirror keeps showing the actual tip.
  This is a two-dimensional cursor. A single camera cannot recover depth or a hidden fingertip.
  Dwell for 315 ms on a [visible target](combat.md#read) to lock it or switch directly to it.
  An offset greater than 4.4% of the screen height beyond its projected body gets a 415 ms dwell
  when in the assist area. The duration is chosen once per candidate. To release an existing lock,
  point again inside the direct area for 420 ms. An offset guess, a tie or a fast sweep cannot unlock it.

Forward pointing uses a short-lived eye-to-finger reference on both platforms. A fast filter
smooths the eye midpoint. A slower reference follows both the eyes and the fingertip. After
140 ms of reliable pairs the controller subtracts only the motion common to both, capped at
8% in normalized screen coordinates. Apparent eye spacing sets the tremor threshold. A large
jump, a changed scale, a lost pair or a time gap discards the reference. The corrected position
feeds the same visible-target checks in combat and practice. The displayed cursor and sweep
test still follow the finger. Past 60% of a dwell the estimate can drop out but cannot grow.
Unlocking always requires an unassisted direct point. Wheel choice and casting ignore the pair.

Both input modes need three fresh observations to start. The preview marks the fingertip immediately
and gives feedback while deciding. A [One Euro filter](https://gery.casiez.net/1euro/) adapts to
finger speed in camera time. Its cutoff is 1.65 Hz plus 13 times the filtered speed in guide widths
per second. The derivative filter uses 3 Hz. After a gap longer than 250 ms, a new observation
resets both filters. The wheel uses the filtered displacement from the initial position.

Both confirmations require at least four new observations of the same candidate. Ambiguous
frames, a different candidate and gaps longer than 250 ms restart the dwell. After three
steady observations, a single fast sample on the same unambiguous target can pause acquisition
for up to 75 ms. It earns no time or confirmation. A continued sweep resets progress and
the exception never applies to unlocking. A single index frame while opening a fist is tolerated during a regular charge. Two consecutive index frames
cancel the held spell without releasing it. The sustained sun beam stops at the first one.

With an open palm, tip the fingers to either side. A 4° dead zone, 1.65 gain, exponential smoothing
and ±48° limit map the signed wrist angle to a heading. The camera consumes each change once
and the player faces the aim direction. Lock-on and cinematic cameras take precedence. Closing
the hand freezes the aim through release, plus 380 ms in play or 90 ms in practice. A steady V
can steer a stream of ordinary attacks. Lower the hand to disengage at the current heading.
In the [range](ui.md#spell-practice) the same gesture states drive only the practice rig.

`hand_cast.gd` runs before virtual edges enter the physics tick. It never directly creates a spell.
Losing the hand, opening the wheel, changing elements, dodging, taking a hit or switching to manual
controls cancels only the gesture-owned hold. Ambiguity and missing frames normally expire after
250 ms. After at least three palm observations in the ready state, Web can start a new fist dwell
on a delayed frame up to 350 ms later if the [camera](web.md) confirms the hand stayed in place.
During a confirmed non-sun charge, a missing camera callback can take up to 350 ms
to deliver the same fist. Opening across a gap longer than 250 ms always cancels.
A render hitch up to 550 ms can preserve a hold only on a fresh matching pose. When a poll
arrives over 120 ms late during a confirmed charge, a fresh matching fist can restore the hold
within 850 ms. This includes up to 180 ms after the late poll for the next video callback.
An ordinary poll between adjacent camera frames is harmless. Polling without fresh frames
for 120 ms before the stall or channeling the sun spell disables this extension. A changed
pose across a gap cannot release a spell. Normal mana, cooldown and interruption rules apply.

The Mac export uses AVFoundation video and Vision hand joints in `Contents/Helpers/MajoHand`.
On macOS 12 and newer, a fast Vision person mask isolates the foreground before measuring
hand joints and eye landmarks. A small margin retains fingers. The area outside the mask
uses a uniform colour sampled from the frame average. The original sensor bounds are
preserved, and the optional mirror still shows the camera view. A failed segmentation
request yields an uncertain pose. macOS 11 uses the original full-frame Vision path.
The wrist and middle two knuckles give roll in aspect-correct pixel coordinates. The parent
writes one mode byte to the anonymous pipe (1 for gestures only, 2 with mirror, 3 with local
retouch). The helper replies with an eight-byte header and an optional JPEG up to 240 × 180.
The header stores pose, degrees plus 90, four normalized bytes for the face centre and size,
and a little-endian 16-bit image length. Only poses 9 and 10 add two bytes after that header
and before any JPEG. They encode mirrored guide X and Y in 0–255 and do not count towards
the JPEG length. On forward points the helper also looks for one reliable pair of eyes using
Vision landmarks at up to 320 × 240, independent of the mirror setting. Bit 7 on pose 10
signals three more bytes before any JPEG for the lens-centred, mirrored eye midpoint and
horizontal separation, scaled in guide widths. Points without this flag keep the original
ten-byte header. Vision supplies the preview rectangle only in mode 3. The reader
retains packet fragments, takes the newest pose and decodes at most one thumbnail per poll.
Full frames and raw joint positions stay in the helper. Closing the pipe exits the process even
during a permission prompt. No audio, recording or network is involved. `tools/godot.sh --headless --path . --export-release macOS <output.zip>` builds and
self-tests both architectures with the Mac command line tools. The signed game and outer launcher
include the camera usage explanation. Editor, headless, Windows and Android builds have no native
camera provider. The [desktop browser](web.md#camera-casting) has its own video adapter.

Run `tools/godot.sh --headless --fixed-fps 60 --path . -s res://tests/runner.gd -- --nosave --only=test_handcast`
for simulated poses and gameplay integration. `bash tools/handcast/build.sh` tests the Mac classifier
with generated joints. Neither test requests access to hardware.

### Trackpad on macOS

The desktop and Web builds use `systems/input/trackpad.gd`. Auto enables the profile on a Mac with a fine
pointer. The player can force it on other desktops or disable it when using a mouse. The profile keeps the
ordinary bindings. K repeats the primary attack and V holds or releases the selected spell when the default
mouse bindings are in place and the keys are free. T remains the alternate lock key. A custom assignment
takes precedence. No extra keys enter the save's `keys` dictionary.

One finger feeds the normal orbit. Aiming scales only pointer deltas (default 75%, adjustable from 40 to
100%). A pinch eases the free camera's arm between 0.72 and 1.40 times its normal length before collision
checks. Aiming and lock framing retain priority. The top-row zero resets the temporary distance unless it
already belongs to another action.

Godot 4.7.2 macOS emits a pan for a phased scroll and its momentum. The input adapter converts those deltas
to approximate points with a factor of 320. In play, a vertical stroke crosses 45 points by default and
must exceed lateral motion by a factor of 1.25. It can select at most one element until 185 ms of quiet.
The wheel, casting, attacks and other interface surfaces block the tail. Carrying a part sends a step to
the star thread instead. The swipe distance, direction, precision gain, enablement and mode persist with
the player's settings. If the engine changes how it scales macOS scroll deltas, recheck this conversion.

Run `tools/godot.sh --headless --fixed-fps 60 --path . -s res://tests/runner.gd -- --nosave --only=test_trackpad`
and repeat with `--android-preview` for the touch exclusion. The test injects Godot gestures and key events.
Check the movement threshold on hardware with natural scrolling both enabled and disabled.

## Actors

`Actor.create(asset_id, glb_path)`: the cast model, the shared clip libraries (`anim_ual`, `anim_miko`) retargeted
by bone name (`ClipLib`), an AnimationTree (locomotion BlendSpace1D on the web gait anchors, glide Blend3, two
full-body slots, two upper-body slots filtered to the upper bones), face morphs with blinks, spring bones for the
`J_Sec_*` chains. `play(state, opts)`, `move(v, back)`, `stop(layer)`, `set_expression(name, w)`, `attach(node, bone)`.

**Sharing motion.** `ClipLib.attach` roots the mixer at its own skeleton. An animation only depends
on the presence of source bones, any tagged clip copies, and whether it uses the player's posture
corrections. The current nineteen rigs share two read-only libraries. The mixer, gesture filters,
blend graph, local playback time, facial expressions and secondary motion stay per actor. The only
position track is the hips, so Godot's `Skeleton3D.motion_scale` handles height differences. The
city's direct sampler applies the same scale when combining riding and waving. Changing names
of ancestor nodes or adding skirt joints has no effect on this mapping. See `test_retarget.gd`.

Spring colliders are the web's (`spring.js` COLLIDERS from `actors.spring`: hips, thighs, shins, chest, arms, head,
neck, bone-to-bone capsules), and each chain kind feels only its own (`KIND[kind].cols`): coat / skirt the hips, legs
and shins; sleeves the hips, thighs and chest, never the arms they hang from; tails the hips and thighs; hair the
chest, arms, head and neck, and (in code, over the data) the hips, so long hair lies on the waist instead of in it.
Skirt and coat chains also feel a sphere round each hand (`Actor.HAND_R` 0.09 m) and a capsule along a prop held in
a hand (`attach` to a hand: the wand), so a swinging skirt stops at them. While she rides, the player adds the broom
shaft (r 0.034 m) and the twig bundle (r 0.085 m) as colliders every chain feels.

**Spring steps** (`Actor._step_springs`): SpringBoneSimulator3D steps once per skeleton update with the frame's
delta and keeps the chain tips in world space, so in a long frame (a slow machine, a hitch) her body jumps a whole
frame under the tips (boosting at 24 m/s and 20 fps: 1.2 m), and at full boost even a 1/60 s step drags a sleeve tip
18 cm, through her thigh: the one-pass push-out leaves sleeve and hair joints in her thigh, hips or chest. So the
skeleton's modifiers run by hand (MANUAL) from a `SpringStep` node after the animation (process priority 100): while
somebody moves or turns, the frame is cut into steps of at most 1/120 s, 0.1 m of travel and 0.02 rad of turn, the
skeleton standing at the root transform interpolated from the last frame for one extra update per step but the last
(the modifiers after the springs skipped: ~0.25 ms each for her). At most 4 steps for her, 2 for anybody else, 1 beyond
12 m from the camera, and none for people outside the picture, whose springs start again from where they hang
(`_spring_share`). Standing still or walking at 120 Hz it is one update a frame. Modifiers on the physics tick do
not help (every idle update still steps the springs, inertia only), nor does a clamped delta (the body's jump stays);
`center_from` NODE / BONE would move the tips with her, but Godot 4.7 places the colliders with `S⁻¹·center·G`, wrong
whenever she is turned.

**Cloth skinning** (`Actor._drape_long_cloth`, once per mesh, kept on it): garments the source rig weights to the
hips alone (her long overcoat, its lining and hem band) are re-skinned onto the skirt chains by angle round the hips
and by height, so they drape; skirts and coats already on the chains keep each vertex's share per chain but spread it
along the chain by height (no hem hanging on the second bone above its joint, which swung the wrong way round it). The cast's coats,
skirts and aprons hang on the same chains with the share their hips and thighs carried in the source (`cloth_folds.gd hangs`).
The skirt / coat panels sit 9-30 cm out from these leg-hugging chains: what keeps the cloth clear is how the chains
turn, not where the joints are.

The three pleated skirts have a second pass in `actors/lap_drape.gd` (see
[filigree](filigree.md)). The short hem follows the actual thighs, independently
of the long coat. Finish the last spring substep with the post modifiers enabled
and update the skeleton before a late-process draw. Otherwise the skin may be
submitted at the penultimate, uncorrected pose. `test_pleats` samples both the
submitted fold and skinned geometry through starts, straight runs and turns.

**Riding** (`SeatLift`, `systems/player/seat_lift.gd`, twice in the stack): she sits on the shaft with her legs to
one side, so her skirt and coat can only clear the broom if the hem passes over it on both sides of her seat. Each
cloth chain gets a role from where it hangs at rest: front of the leg, LAP (follows the thighs); back, UNDER (hangs
from the waist like a skirt, behind the shaft, instead of turning with the thigh into the seat); outer side, SIDE
(lies along the broom's top outward from her seat, so its outer face is up). Before the springs (`seat_lift`) the
roots over the shaft are lifted 0.07 m over its axis and UNDER / SIDE first bones are set to their drape; after them
(`seat_drape`) any segment that would pass through the shaft or the twig bundle (the broom mesh's sections plus a
0.045 m cloth margin) is turned past it to its role's side. The broom sits 12 mm lower than her seated contact
points (`Broom.SEAT`): the skirt she sits on.

### Preparing clearance

The quick path in `actors/clearance.gd` supplies the 19 × 16 hand grids (free and held),
upper arm, forearm and cuff radii, hat rim, and names of the panels that actually need cloth
skinning. It is keyed by actor, fitted surface layout, bone names, hierarchy, local rest
matrices and skin bind order. Only three models have such panels. The apprentice has distinct
measurements at Low. Changes to the rig, a missing file or a bad checksum select the live scan.
Spring response, hand solving and the seat pose still run on the current pose at runtime.

After fitting or reimporting an actor, regenerate from client/ with the same assets as the light
bake. The check recomputes the data without using it and compares the final skinned positions,
binds and weights, including reorders that leave bounds and counts unchanged. Both commands are headless.

```sh
tools/godot.sh --headless --path . -s res://tools/look/bake_clearance.gd -- --nosave --write-clearance
tools/godot.sh --headless --path . -s res://tools/look/bake_clearance.gd -- --nosave --check-clearance
```

**Hands off the body and the brim** (`ActorPose`, every actor near the camera, standing or walking): the shared clips
put hands inside these bodies (Huff's hands on the hips in the coat, her hands crossed in front through each other and
the wand through the skirt, folded arms into the other sleeve, gestures). `Actor._hand_envelope` keeps the rest shape
of everything but the arms and hair round the hips and chest (radius per 4 cm band and 22.5° sector, each cell widened
to its neighbours; cloth on spring chains counted 45 % of its distance from the chain's root, at most 0.06 m, further
out, for its swing and a bent knee under it) and the sleeves' radii (the forearm's widening to its cuff, measured over
its last 15 %, at least 1.25x). Each frame a hand's wrist, knuckles and thumb root are moved out of it (and out of the
other arm's sleeve, a bent elbow's a little wider) to 0.02 m, then the hand is turned at the wrist until its finger
joints and tips clear it by 0.016 m; what a turn cannot clear moves the wrist. A prop in a hand (`Actor.attach` on a
hand: the wand) is kept 0.04 m plus its thickness off the body (its end below the fist too) and off the other sleeve
along its length, by moving the wrist (swung at the wrist it would sweep through the skirt chains, which feel it); the
right hand is checked again once the left one has moved, if that arm is near. Two hands whose bone lines (palm,
knuckles, each finger in two, the held prop by its thickness more) come within 0.027 m are moved apart the cheapest
way that clears every close pair: one straight out from her, or both half sideways or up and down; parted hands get
their fingers off the body once more (the wrist only). Hands held together rest on the cloth instead of a swing's
width off it: a second envelope keeps 65 % of the swing margin (the chains give way to the hand colliders, but a gust
still swings a chain's top segment, which no collider holds, toward the hands) and is widened up and down only, so the
hands lie in a coat's front opening; the other sleeve counts as open 0.03 m past its wrist (a hand laid beyond the
cuff is out of it, one just inside leaves through it if that is nearer, and every finger's middle joint is checked).
The [player motion layer](motion.md) lets both hands swing freely in travel and reserves the right-hand grip for
combat, magic and the broom call. Other rigs can use the fallback clasp with empty hands. While listening, the cast
rests the hands either side of the garment. Only the shy gesture brings the hands together in front. It allows
0.008 m more separation around the bent middle joints and keeps the right hand just above the left. A clear hand is
trusted for a few frames while it, and the other wrist, move less than half its clearance. A hand near her hat brim's
height and inside its radius (`Actor._hat_brim`) is moved out past the rim, so a raised wand does not run through it.

**People round her** (`systems/cast/cast.gd`): story anchors and walks can put two people on one spot, or one on
her; standing people are eased apart on their drawn positions, 0.58 m from each other and 0.8 m from her (her coat
flares to about 0.4 m), and let back as the overlap clears. A flyer's broom shows 0.2 s after the seated pose starts
fading in and goes at once when they land; on a broom, dialogue gestures play on the upper body only.

`tests/test_clip.gd` measures all this on the CPU-skinned meshes with the pose as drawn (springs and both SeatLift
stages, copied in `skeleton_updated`): coat / skirt triangles crossed by the shaft (axis and surface) and the twigs
over cruise, weave and boost; by her hands in travel and with the wand in combat, standing, walking and stopping into a gust; her hat crossed by
forearms, hands and wand through eight cast clips; spring joints inside a body collider their chain feels; standing
in idle (empty hands), channel (wand in the right hand), Huff (hands on the hips), folded arms (the cast's: her controller ends a full-body loop at once), listen (on her
upper body, as the dialogue plays it), shy, think and talk, her fingers (joint to joint and to the tip) and the wand against every triangle but their own arm's, and the two hands'
bone lines at least 0.012 m apart, for her and three of the cast (Fran, her mother, Saya); two story people on one spot
beside her. Both outfits; `-- --clip-verbose` prints where and the layers' frame cost.

`ActorPose` (a SkeletonModifier3D before the springs):

- **Reach IK** (`actor.pose.reach.R / L / FR / FL = {w, target}`) retains story interactions.
  During a wall grip the player samples `actors/climb_pose.gd` once after the physics move. The modifier solves
  the four planted or recovering limbs in render space and leaves these story targets untouched. Diagonal
  pairs move with measured displacement. A mantle records the lip separately from the walkable floor.
  See the [wall and ledge pass](atelier.md#wall-and-ledge-pass) for the stride, launch and release rules.
- **Demeanor** (`pose.style = "girl"` for the heroine) adds a weight shift, breathing, chest counter-rotation and small gestures. The normal strength is 1.6, adjustable via `-- --demeanor=k`. Each running knee now follows its own ankle in the travel plane. A foot can pivot during a turn. Launch, braking and landing use the flight state and physical floor contact. See [movement and timing](motion.md#movement-and-timing) for the controls, references and regression cases shared across builds.

## Captures

Off-screen, one launch: `tools/godot.sh --path . --resolution 1x1 --position -30000,-30000 -- --offscreen
--size=960x540 --strip=all` saves six
frames `.tmp/shots/strip_[<tag>_]<kind>_<i>.png` (`--strip=all` or a list of `idle walk run jump climb swim flight`,
`--strip-tag=` prefix) from a side camera that matches
the web `T.orbitCam('left', 4, 1.1, 0.95)`. Frames go through `G.sys("debug").capture()`, which draws the
frame first (the parked off-screen window is occluded on macOS).

## Not yet

- Full-speed foot locking and tracking arbitrary scene objects. Dialogue partners and steering use explicit gaze targets.
- Background walkers still blend clips in seconds. The player has a separate contact clock on foot.
- Full-body one-shots may restart on a wardrobe change. Upper one-shots keep their progress.
- Stamina ring and toasts belong to the UI round; gamepad buttons are not rebindable.
- The glTF importer reports sparse-accessor size mismatches on some cast models. The two player outfits and Fran
  have vertex checks for all 13 facial shapes. The remaining cast have no equivalent per-shape test.

## Foot contact, flight and secondary motion

### Stride and sound

`actors/ground_stride.gd` measures displacement after the physics sweep. It
advances one normalized phase for the hero, including walking backwards
while aiming. A step crossing starts a surface sound. The camera, reflection
and spring solver can sample the same phase repeatedly without triggering
more sounds. No steps accrue against a wall or during a teleport.

The level-ground cadence and stance fractions draw on the
[measured rhythm of running on different grades](https://doi.org/10.1038/s41598-025-09968-y)
and [thigh motion at different speeds](https://pmc.ncbi.nlm.nih.gov/articles/PMC7595692/).
These are animation targets, shortened to fit the legs on our rigs. At 3.9 m/s
the target is 2.98 steps per second with roughly 200 ms of support per foot.
Gameplay speed, acceleration and the time when input takes effect are unchanged.

The heel rolls to the toe, the knee flexes early in the return arc and the
shoulder leads opposite the foot. The travel axis turns with the actor. On
stairs the physics tick projects the next ankle target for each boot because
the skeleton between modifier runs contains the uncorrected animation.
Rendering evaluates the curve again at the player's interpolation fraction.
Two shoe profiles distinguish the depth under the ankle in the travelling
and student boots from the two summer rigs. Carry, spell and flight poses
take precedence over the free arm.

`test_stride` covers the phase in both directions at four tick rates, repeated
sampling and the soles on a flat Jolt surface. `test_movement_cues` covers
stairs, pivots, landings and attacks. Use `test_clip` for wardrobe clearance.

### Ground, air and fabric

The [character and motion review](atelier.md) covers the support rays, two-bone pose, relative wind, wall slide,
local water height and frame-independent landing response. It also records where the outfit is refined before
material conversion and where its skinned details are attached after the rig is built.
The [traversal review](canopy.md) describes heel and toe support at speed, wall normals, steps, mantle exits,
elemental stride changes and the city and arena input scripts.

## Aim, recovery and controller response

During a cast or guard the body follows an explicit facing direction, the locked target or
the current aim. Movement stays camera-relative, including backpedalling and strafing.
Long charges and beams renew the facing timer. The shoulder camera lingers through release.
The recoil spring uses the analytic solution for stiffness 320 and damping 26, with velocity
limited to 5.5 m/s at full strength. The shake setting scales both recoil and combat FOV pushes.
`camera.lens_offset` exposes the visual displacement for the spell ray to subtract.

Both analog triggers are InputMap actions with a 0.5 threshold. Left casts and right attacks.
`input.pulse` sends a 15–120 ms response to the active controller. Only a higher priority pulse
can interrupt it. Keyboard or mouse use, pause, focus loss and disabling vibration stop the motor.
Disconnecting forgets the device. Headless tests and offscreen recordings never start vibration.
`test_feedback.gd` injects analog events and checks both edges. Physical motor strength still
needs a hardware playtest.
