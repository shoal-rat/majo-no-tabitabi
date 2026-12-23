# Player motion and acting

The four player outfits use the supplied humanoid skeletons, clip library and expressions. The pause before a gesture and the silhouette of the free arm follow the reference look. [Animated series stills](https://www.animeclick.it/anime/29029/majo-no-tabitabi) informed the relaxed shoulders and light grip. The poses, timing curves and revolved prop are authored here. The runtime has no media dependency on those sources.

## Where the poses run

- The wardrobe binds `actors/travel_motion.gd` only to the player. `Actor._process` advances the clock after the locomotion and upper-body mix. A modifier may evaluate the same frame repeatedly while spring bones substep. That happens up to four times a frame for her, twice for somebody near the camera and never for people outside the picture ([player.md](player.md), Spring steps). The wrist filter and stance anchors advance once per animation evaluation.
- `ActorPose` applies the base demeanor, pelvis and chest offsets, foot placement, slope response and arm targets in that order. Existing cloth envelopes, inter-hand separation and brim clearance run on the result. Story reach targets have the last word. On the wall the climbing solver owns the skeleton. Facial accents are reserved for play. Explicit spell gestures can still drive the hands during a cutscene.
- During ordinary travel both hands are empty. At rest the wrists hang on different lines to clear the satchel, with the thumb and fingers loosely curved. Breathing and a small weight transfer continue. Her occasional glance now goes to the horizon. Walking and running use the underlying arm swing. Entering combat interrupts the glance.
- Both ankles are placed relative to the measured rest height. They stay staggered through a weight shift, with the pelvis 15 mm below rest before breathing and spell accents. In motion, a low, slowing toe can plant in world XZ. The constraint fades with lift, displacement and running speed. The existing heel and toe rays still supply height and tilt. A teleport, lost support, wall or authored reach releases the hold. Swing and airborne phases have no continuous world lock.
- Travel yaw is shared by the hips and spine, with a damped head lead when steering. Ordinary jumps leave the hands free. A jump in a fight opens the wand hand out and returns it to the speed-dependent carrying angle. Steering, launch and approach are coordinated with the movement controller. Stamina rules remain unchanged.

## Movement and timing

The [eye and head turn studies](https://pubmed.ncbi.nlm.nih.gov/11204402/) and [gaze anticipation measurements](https://pubmed.ncbi.nlm.nih.gov/22968738/) inform the sequence of a change in direction. In flight, steering drives the eyes and head before the shoulders and bank catch up. The broom remains under player control while the rider shifts her weight onto it. Ground launch starts with a planted transfer, then applies vertical velocity and gradually increases clearance.

Near a walkable surface, holding descend or asking to dismount under 2.8 m starts braking. Once the horizontal speed falls below 5 m/s near the surface, allow 240 ms for the legs to extend. The broom stays visible until a short sweep confirms the rider can stand. The shaft alone cannot confirm a landing. Forward and lateral input survive the transition, and climb cancels the approach. High dismounts, forced landings and the water dive have separate rules.

[Human braking during a turn](https://www.tandfonline.com/doi/full/10.1080/02640414.2020.1823130) and [foot trajectories on different surfaces](https://pubmed.ncbi.nlm.nih.gov/38753603/) guide the support changes. Ankle tracks are relative to the direction of travel. On a sharp cut the lower foot provides a short pivot and the other moves over it. A sudden speed drop loads the planted side and drives one recovery step. Separate toe and heel samples distinguish ramps from risers. On a rounded capsule contact at a stair lip, two vertical rays must confirm level treads within the step limit before the movement controller treats the contact as a stair. The pelvis follows the lower support, then a two-bone solve positions the boots at the interpolated visual height. The timing constants are tuned to these rigs and game speeds. No motion capture is required.

In dialogue the eyes acquire a new target before the neck, and a standing actor begins to turn after 125 ms. A brief nod follows a handover. During the turn, small steps use the walk blend while the listener retains the relaxed hand targets. This avoids exposing the raised wrists of the source clip. [Speech and gesture alignment](https://idsl1.phil-fak.uni-koeln.de/sites/dgfs2023/user_upload/INTERSPEECH_2023_Repp_et_al_Alignment_of_beat_gestures.pdf) informed the use of one accent per chosen clause. The text reveal supplies its timing. Short replies can complete with relaxed hands, and skipping a line cancels a pending accent. Scripted actions take precedence.

## Hands, casting and riding

The drawn hand and the free arm use different lines of action. The references were [series stills from episode 6](https://majotabi.jp/assets/story/6_3.jpg), [the wand close-up in 4Gamer](https://www.4gamer.net/games/338/G033856/20201216066/) and [the flying pose in episode 10](https://majotabi.jp/assets/story/10_8.jpg). The open silhouette and the offset casting arm follow the reference look. The timings, 3D filaments and short-wand grip are authored for this project.

The right hand alone holds the wand. The left can balance a sustained spell, gesture independently, hold a story prop or keep contact with the broom. Both hands can rest on the broom when flying. Listening leaves both hands open at the sides. Only the shy gesture folds them at the waist. The fallback clasp never puts a second hand on a held prop.

For standing dialogue, `ActorPose.conversation` crossfades the listener, shy pose and two speaking gestures. Each speaking gesture keeps the clip’s shoulder motion and maps wrist elevation to one open palm. The other arm hangs beside the hip. The targets scale with arm length and cuff width. The player's idle and dialogue share the same wrist solver in `TravelMotion.resting_wrist`.
The four supplied rigs share an arm length of 408 mm. The satchel and jacket project further at the sides.
The forearm settles around their front edges and its vertical drop is derived from the remaining reach.
The left and right targets are staggered. A near-vertical wrist and a partially tucked thumb keep the palm relaxed.
The speaking gesture, riding grip, wand fitting and shy pose retain priority. Fingers blend toward an absolute relaxed shape so a pre-curled source hand cannot close twice. Prop and reach targets take priority, then the existing cloth, sleeve and brim checks run. The cast’s broad idle also narrows the step while preserving the source ankle angles. Mounted and climbing poses keep their own contacts.

`actors/wand_motion.gd` advances once with the actor. It binds after measuring the full-size shaft. The controller retains a hidden attachment between spells, with its cloth capsule parked and grip released. The sources of a draw are as follows.

| Context | Motion |
| --- | --- |
| Live combat | A first deliberate magical action while in combat keeps the wand ready between attacks. Entering enemy range or a held lesson alone leaves both hands free. A small wrist turn plays once on readiness. In the ready stance the wrist sits 21.3 cm outside the pelvis centre for the apprentice or 23.9 cm in travel clothes, before cloth correction. |
| Magic | Cast, charm, guard, kinkan, ritual dance and explicit broom summon clips request a draw. The normal draw takes 235 ms. A timed release shortens this to the clip's remaining lead with a 20 ms margin, down to 25 ms. Immediate attacks keep their original gameplay timing. |
| Recovery | After a ground gesture ends or combat clears, allow a 280 ms interval for a follow-up and 295 ms to dissolve. A new request reverses the existing motion. Cancelling a charge, clearing a beam or refusing a release closes the channel loop only if it still owns the upper layer. |
| Successful broom call | Use the existing 380 ms appearance clock for both ground and airborne starts. Turn the tip out and down, return it to the hand by 93% of the call and take the handle. Visual growth of the broom starts at 24% of the clock. Control starts on the original tick. A small floor sigil and motes leave the upper body clear. |
| Hands occupied | Climbing, swimming, death, dismount, dialogue, an authored hide or a right-hand reach stow the prop. Passive flight never requests it, even in combat. A deliberate cast while mounted takes priority over the riding clip. |

Two tapered light strips and nine tiny faceted glints follow the emerging tip. They share a mesh and use a per-instance parameter in `render/wand_light.gdshader`. They are invisible at both endpoints, have no texture and cast no shadows. The hand line and spring capsule track the visible length. The light mesh is excluded from their measurement.

The arm settles toward a walking swing at 9 per second independently of the faster foot release. A step samples the source clip's hand relative to the hip before applying the carry correction. During the swing the hand moves in front of the bag at its high point and outside it on the return. The wrist filter eases toward limits of 2.14 m/s and 6 rad/s for a full carry, with the original faster limits for a cast. At rest the garment envelope interpolates adjacent bands and sectors with a 6 mm allowance, so crossing a satchel edge does not move the wrist by the width of an entire cell. The arm and cloth solver still runs last.

`PlayerProps.travel_wand` builds one shared mesh with a turned wooden grip, narrow rings and a faceted stone. Its endpoints are −25 mm and +265 mm in prop Y. The attachment maps this axis to right-hand +Z, offset by (−56.5, −15.5, −12) mm. The hand frame determines shaft direction and roll separately. The four finger chains have individual curls and the thumb is solved against the bind directions. The free hand fans out on extension. After stowing, the player and cast share the same relaxed finger rotations. A second separation pass protects the space between the fingers after a wrist is moved away from cloth. Within 14 m the finger pass uses cached local rotations.

The web reference is `../majo-no-tabitabi-public/src/player/player.js` (`placeGohei`), its clip data and `docs/api/animation.md`. The controller honours `gohei: hide` for free-hand gestures. A generic hold hint on a landing or kneel cannot conjure the wand. Independent hides retain ownership. An outfit swap refits the new hand and carries breathing, weight transfer, the draw fraction and the elapsed upper one-shot across the change. A grounded landing goes directly to locomotion to avoid a single frame of the previous fall loop.

`Actor.play` respects a caller's non-looping `from` in clip seconds. The animation node and the player's cast accents share the same crop and speed. The release delay is `(release − from) / speed`. For example the large moon clip uses (0.86 − 0.476) / 1.2 = 0.32 s and quick ice uses (0.27 − 0.15) / 1.25 = 0.096 s. The shared definition remains intact. Channel and guard loops have their own sustained pose.

`CAST_BODY` in `actors.clips` supplies twist, lean, roll, arm, drop, rear and recoil. An anticipation, release and recovery envelope drives the shoulders, supporting hand and torso. The guided right wrist eases into a forward extension, with a higher arc for celestial and thunder gestures. Its pre-clearance target limits are 4 m/s and 13 rad/s. Final arm length, sleeve and hat constraints can displace the hand further. The empty wrist is lowered relative to the tilted brim during high gestures. Concentration and a slight smile are additive to gameplay expressions, with the surprise and sorrow shapes taking precedence. The charge emitter and follow-through ribbon use the visible tip. Aim, cost, damage and projectile simulation still use the existing spell system.

`actors/ride_pose.gd` follows the grip positions, side-saddle chest turn, ankle trail, hand shapes and mount windows in the web's `src/actors/broom-pose.js`. It samples the actual `BroomMesh.shaft_rows()` in the moving holder. The nominal front and rear contacts at +266 and −254 mm shift to +265 and −242 mm at boost. When a grip would exceed the available arm and collarbone lengths, the target slides along the stem. The shoulder turns only as far as required to reach it. Head orientation is counter-rotated so the rider keeps her view. The rear hand keeps its own contact during a mounted spell, while the front hand blends back as the spell releases. Other upper-body gestures can free both hands. The existing seat and cloth modifiers follow.

## Verification

Run the headless suites with the repository wrapper, for example

```sh
tools/godot.sh --headless --path . -s res://tests/runner.gd -- --nosave --only=test_motion
tools/godot.sh --headless --path . -s res://tests/runner.gd -- --nosave --only=test_wand
tools/godot.sh --headless --path . -s res://tests/runner.gd -- --nosave --only=test_clip
```

`test_motion` samples the live modifier before pose restoration. It checks distances from the four finger chains to the shaft, thumb placement, toe stability through weight transfer, spell timing from the book, release direction, visibility, finger clearance throughout greeting transitions, riding targets and a mid-cast wardrobe change. `test_clip` checks skinned triangles, spring contacts and ankle drift through dialogue. The motion test follows each exchange in play and talk mode and measures wrist angles, which side gestures, and how far the listening hands reach. The tests sample specific frames and outfits. The geometry checks measure left-hand distance from the finite shaft, wrist separation during combat entry, tip motion at the first step and hand clearance while channeling. Joint distances cannot bound every rendered vertex.

`test_wand` exercises in-game input in the arena. It checks that walking, sprinting, jumping, landing and selecting an element leave the hands free. It samples repeated attacks, guard, element changes during charge, a cooldown rejection, an interrupted draw, a midair call and casting while riding. The probe tracks the time-varying shaft, the actual capsule length and left-hand joint distances in the modifier. `test_combat_spar` uses the actual story clearing and checks both empty hands during instruction and readiness after the first spell.

`test_movement_cues` samples both knee positions during a sprint and follows a braking step, a downhill reversal and two nine-step stair courses. Boot probes include the heel and tip during both ascent and descent. A separate pair of approaches targets a split tread and a slope. A dive at 26 m/s checks speed transfer, visible broom timing and travel during the first four frames back on foot. An explicit low dismount checks a dodge on the touchdown tick. Further cases cover pulling up, guarding, dodge and hit interruptions, a follow-up tap and recovery. `test_inn_street` checks two eye joints, both solved wrists throughout the turn, the gesture after a pause and the release of pending gestures and gaze on skip.

For an off-screen comparison, choose `poise`, `grip`, `orbit`, `channel`, `weave`, `magic`, `summon`, `duel`, `release`, `airmagic`, `pace`, `hop`, `flight` or `gesture`. Use a fresh output directory per take. Add `--acting-trace=1` for skeleton-space prop endpoints and world-space toe markers.

```sh
tools/godot.sh --path . --fixed-fps 60 --disable-render-loop --disable-vsync \
  --resolution 1x1 --position -30000,-30000 -- --offscreen --size=1280x720 \
  --take=res://tools/look/motion_take.gd --take-out=.tmp/motion/poise --nosave --acting-view=poise
```

The five-second `magic` and `weave` takes leave spell effects off for a close inspection of the wrists. `summon` uses the broom key twice. `duel` starts and ends a held lesson, `release` and `airmagic` use the actual wind spell with effects. `tools/look/resonance_take.gd` runs eight seconds with effects. Fixed capture cadence does not measure live frame rate. The supplied locomotion clips still have separate gait phases, so sharp changes of speed can slip. A full-body one-shot can restart on an outfit swap. The gaze targets speakers, travel direction and idle scenery. It does not track arbitrary scene objects.
