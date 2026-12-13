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
