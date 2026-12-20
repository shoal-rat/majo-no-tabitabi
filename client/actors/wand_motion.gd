extends RefCounted
## One hand owns the wand. The existing cast, combat and broom clocks
## request it. No timers, tweens or gameplay events run from the skeleton.
const DRAW := 0.235
const RETURN := 0.295
const REST := 0.28
const BUSY := ["swim", "swim_idle", "climb_hold", "climb", "death", "broom_dismount"]
const RIDING := ["broom_mount", "sit_broom", "broom_boost"]
var amount := 0.0
var grip := 0.0
var summon := 0.0
var sweep := 0.0
var _stay := 0.0
var _watch := 0.0
var _engaged := false
var _cut := false
var lift := 0.0
var _blocked := false
var _pose: ActorPose
var _start := Vector3.ZERO
var _end := Vector3.ZERO
var capsule: SpringBoneCollisionCapsule3D
var _wand: Node3D
var _light: MeshInstance3D


func inherit_timing(old) -> void:
	_engaged = old._engaged
	_cut = old._cut
	amount = old.amount
	_stay = old._stay
	_watch = old._watch
	lift = old.lift
	summon = old.summon
	sweep = old.sweep


## Attach the light after the actor has measured the wood for its cloth
## capsule and hand line. The two ribbons must never count as geometry there.
func bind(pose: ActorPose) -> void:
	var prop: Node3D = pose._held[0]
	if not is_instance_valid(prop) or prop.name != &"wand":
		return
	_pose = pose
	_start = pose._held_a[0]
	_end = pose._held_b[0]
	_wand = prop
	_light = PlayerProps.wand_light()
	prop.add_child(_light)
	_apply(amount, true)


func _apply(next: float, force := false) -> void:
	if not force and next == amount and _wand.visible == (next > 0.0):
		return
	amount = next
	grip = smoothstep(0.0, 0.56, amount)
	_wand.visible = amount > 0.0
	_light.visible = amount > 0.0 and amount < 1.0
	if amount <= 0.0:
		_pose._held_a[0] = _start
		_pose._held_b[0] = _end
		return
	# The grip stays centred in the palm. The illuminated front runs
	# along +Y while the gold bands and inlaid tip become solid behind it.
	var length := lerpf(0.025, 1.0, smoothstep(0.045, 0.93, amount))
	_wand.scale = Vector3(1.0, length, 1.0)
	# Shorten the line used for sleeve and finger separation too. Otherwise
	# the invisible tip can kick the hand away on the first or last frame.
	var a := _wand.position.lerp(_start, length)
	var b := _wand.position.lerp(_end, length)
	_pose._held_a[0] = a
	_pose._held_b[0] = b
	if is_instance_valid(capsule):
		capsule.position_offset = (a + b) * 0.5
		capsule.mid_height = a.distance_to(b)
	if _light.visible:
		_light.scale = Vector3(1.0, 1.0 / length, 1.0)
		_light.position.y = 0.265 * length
		MvDrawParam.put(_light, &"unfold", amount)


func interrupt() -> void:
	_engaged = false
	_stay = 0.0
	_watch = 0.0
	_cut = true


func stow() -> void:
	_engaged = false
	_cut = false
	_stay = 0.0
	_watch = 0.0
	lift = 0.0
	summon = 0.0
	sweep = 0.0
	if is_instance_valid(_wand):
		_apply(0.0)


static func _magic(state: String) -> bool:
	return state.begins_with("cast_") or state.begins_with("charm_") or state.begins_with("guard") \
		or state.begins_with("kinkan") or state == "broom_summon" or state == "kagura"


## A stage actor has no input state. Follow the actual spell clip
## and the spar window. A spoken line can still contain a scripted cast.
var duelling := false
var cross_step := 0.0
var raise_time := -1.0


## A staged, single-handed lift. Maintain the length and roll through
## the arc. ActorPose separates the fingers and the held shaft from
## the sleeves after the solve, just as on a regular combat cast.
func raise_pose(m, sk: Skeleton3D) -> void:
	var t := raise_time
	var b: Dictionary = m._b
	var shoulders := (sk.get_bone_global_pose(b.armR).origin + sk.get_bone_global_pose(b.armL).origin)*0.5
	var lift := smoothstep(0.06, 0.83, t)
	var turn := smoothstep(1.48, 1.80, t)
	var breath := sin(PI*smoothstep(0.65, 1.58, t))
	var weight := smoothstep(0.0, 0.27, t)
	# Follow the star with the eyes under the brim, without
	# throwing the head all the way back into the hair.
	var gaze := weight*lift*(1.0-turn*0.68)
	m._rot(sk, b.neck, gaze*8.0, gaze*6.0, 0.0)
	m._rot(sk, b.head, gaze*10.0, gaze*9.5, 0.0)
	var wrist := Vector3(-0.25, -0.12, 0.29)
	wrist = wrist.lerp(Vector3(-0.32, 0.239+0.026*breath, 0.25), lift)
	wrist = wrist.lerp(Vector3(-0.23, 0.086, 0.402), turn)
	var axis := Vector3(-0.12 - 0.19*lift, 0.63+0.35*lift, 0.65-0.42*lift)
	axis = axis.lerp(Vector3(-0.15, 0.46, 1.0), turn)
	m.arm_toward(sk, b.armR, b.foreR, b.handR, shoulders+wrist, Vector3(-0.58,-1.0,-0.41), weight)
	m.align_grip(sk, b.handR, axis, Vector3(0.21,-0.32,1.0), weight)
	# Relax the other arm low and out of the follow-through.
	var support := Vector3(0.289+0.104*lift, -0.352+0.11*lift, 0.148-turn*0.111)
	m.arm_toward(sk, b.armL, b.foreL, b.handL, shoulders+support, Vector3(0.36,-1,-0.77), weight*0.91)


## The spell clock owns the release. A one-shot arm clip often finished
## while the circle was still charging, putting the shaft under the saddle.
var _draw := 0.0
var _lift := 0.0
var _lift_from := 0.0
var _extension := 0.0
var _since := 10.0
var _arc := 0.0


func duel_frame(progress: float, shot: bool, toss: bool, dt: float) -> void:
	if not duelling:
		return
	if shot:
		_since = 0.0
		_lift_from = _lift
	if progress >= 0.0:
		var t := minf(1.0, progress)
		_lift = smoothstep(0.0, 0.62, t)
		_extension = smoothstep(0.70, 1.0, t)
		_arc = lerpf(_arc, 1.0 if toss else 0.0, 1.0 - exp(-12.0 * dt))
		_since = 10.0
	elif _since < 0.54:
		# A brief wrist kick precedes the shoulder's return to guard.
		_lift = _lift_from * (1.0 - smoothstep(0.02, 0.41, _since))
		_extension = 1.0 - smoothstep(0.075, 0.52, _since)
		_since += dt
	else:
		# Interrupted casts retreat without the recoil of a release.
		_lift = move_toward(_lift, 0.0, dt * 5.2)
		_extension = move_toward(_extension, 0.0, dt * 6.3)


func duel_pose(m, sk: Skeleton3D) -> void:
	var b: Dictionary = m._b
	if _draw <= 0.0 or not duelling:
		return
	var root := sk.get_bone_global_pose(b.armR).origin
	var chest := sk.get_bone_global_pose(b.armL).origin.lerp(root, 0.5)
	var mounted: bool = m.passenger != null and m.passenger.brace > 0.01
	var lift := _lift
	var out := _extension
	var kick := sin(PI * minf(1.0, _since / 0.206))
	# Keep the entire stroke in front of the shoulder and outside
	# the brim. A falling star is lifted with an open, upward arc.
	var wrist := Vector3(-0.298, -0.212, 0.249)
	wrist = wrist.lerp(Vector3(-0.402, 0.045 + _arc * 0.084, 0.268), lift)
	wrist = wrist.lerp(Vector3(-0.243 - 0.078 * _arc, -0.047 + 0.157 * _arc, 0.438), out)
	wrist += Vector3(-0.033, 0.052, -0.068) * kick
	var axis := Vector3(-0.21, 0.43, 0.91)
	axis = axis.lerp(Vector3(-0.41, 0.54 + 0.23 * _arc, 0.84), lift)
	axis = axis.lerp(Vector3(0.07 - 0.19 * _arc, (-0.19 if mounted else 0.045) + 0.64 * _arc, 1.0), out)
	axis.y += kick * 0.37
	var target := chest + wrist
	m.arm_toward(sk, b.armR, b.foreR, b.handR, target, Vector3(-0.77,-1.0,-0.47), _draw)
	m.align_grip(sk, b.handR, axis, Vector3(-0.17,-0.82,0.44), _draw)
	if not mounted and m.reach.L == null:
		var rest := Vector3(0.301 + 0.072 * lift, -0.382 + 0.087 * lift, 0.109 - 0.137 * out)
		m.arm_toward(sk, b.armL, b.foreL, b.handL, chest + rest, Vector3(0.61,-1.0,-0.76), _draw * 0.84)
		m.relax_hand(sk, false, _draw, 0.81, 0.15)


func perform(a, dt: float) -> void:
	if not is_instance_valid(_wand):
		return
	var seated: bool = a.current in ["sit", "sit_ground"]
	var free: bool = a.pose.reach.R == null and not seated and not a.pose.kneel_close
	if not duelling:
		_lift = 0.0
		_extension = 0.0
		_since = 10.0
		_arc = 0.0
	_draw = move_toward(_draw, 1.0 if duelling and free else 0.0, dt * 5.65)
	var action: String = a.upper_state if not a.upper_state.is_empty() else a.current
	if not free:
		stow()
	elif duelling or _magic(action):
		_apply(move_toward(amount,1.0,dt/0.145))
	elif amount > 0.0:
		_apply(move_toward(amount,0.0,dt/(0.096 if G.mode == "talk" else RETURN)))


func advance(a, dt: float, release: float) -> void:
	if not is_instance_valid(_wand):
		grip = 0.0
		return
	# An external hide (e.g. a story prop) has priority until it is released.
	if amount > 0.0 and not _wand.visible:
		_blocked = true
	if _blocked:
		if not _wand.visible:
			stow()
			return
		_blocked = false
	var base: String = a.current
	var top: String = a.upper_state
	var reach = a.pose.reach.R
	# Pointing out a star is a silent spell. The seated actor owns the
	# reach and the release, even across a cut to the listener.
	if reach is Dictionary and reach.get("sighting", false) and base == "sit_ground" and G.mode in ["play","talk"]:
		_apply(smoothstep(0.06,0.68,reach.w))
		return
	var playing := G.mode == "play"
	if (not playing and G.mode != "cutscene") or a.pose.climbing or (base in BUSY and not (base == "broom_dismount" and _magic(top))) or (reach != null and reach.w > 0.01):
		stow()
		return
	var casting := _magic(top) if top != "" else _magic(base)
	if _cut:
		if casting:
			_cut = false
		else:
			_apply(move_toward(amount, 0.0, dt / 0.102))
			_cut = amount > 0.0
			return
	var defs: Dictionary = a.clips()
	var gesture = defs.get(top if top != "" else base)
	var mounted := base in RIDING
	if not casting and not mounted and gesture is Dictionary and gesture.get("gohei") == "hide":
		stow()
		return
	summon = 0.0
	sweep = 0.0
	if mounted:
		lift = 0.0
		_watch = 0.0
	if mounted and not casting:
		# Ground and air calls use different base clips but share this
		# 380 ms appearance clock. Never call the wand on a failed mount.
		var p = G.sys("player")
		if playing and p and p.on_broom and p.broom and p.broom.appear < 1.0 and top == "":
			var u: float = p.broom.appear
			_stay = 0.0
			sweep = smoothstep(0.25, 0.81, u)
			summon = smoothstep(0.0, 0.34, u) * (1.0 - smoothstep(0.63, 1.0, u))
			# A wand already in the hand stays there through the flick.
			var reveal := maxf(amount, smoothstep(0.03, 0.39, u))
			_apply(minf(reveal, 1.0 - smoothstep(0.56, 0.93, u)))
		elif top == "" and amount > 0.0 and a._u > 0.0:
			# After a cast in flight the right hand is still off the
			# broom. Finish dissolving before the grip locks back on.
			_apply(minf(amount, a._u))
		else:
			stow()
		return
	var combat = G.sys("combat") if playing and not mounted else null
	# Passing an enemy does not materialise a wand. Only the player's
	# own magic can start a ready stance and a handover ends it.
	_engaged = combat != null and combat.in_combat and (_engaged or casting)
	var ready: bool = _engaged and top == ""
	# One small upward turn when she first notices trouble. No repeated
	# wand inspections during a fight, even if she is standing still.
	_watch = minf(2.0, _watch + dt) if ready else (_watch if _engaged else 0.0)
	var flick := smoothstep(0.19, 0.75, _watch) * (1.0 - smoothstep(1.04, 1.91, _watch))
	lift = lerpf(lift, flick, 1.0 - exp(-11.0 * dt))
	if casting or ready:
		_stay = REST if not mounted else 0.0
		# Follow the cropped release when there is one. Even quick forms
		# must reach the full length by their existing gameplay cue.
		var duration := DRAW
		if casting and top != "" and release > 0.0:
			duration = clampf(release - 0.02, 0.025, DRAW)
		elif top.begins_with("charm_") or top.begins_with("guard"):
			duration = 0.095
		_apply(move_toward(amount, 1.0, dt / duration))
	else:
		_stay = maxf(0.0, _stay - dt)
		if _stay <= 0.0:
			_apply(move_toward(amount, 0.0, dt / RETURN))
