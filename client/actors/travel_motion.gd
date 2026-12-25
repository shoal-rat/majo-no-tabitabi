extends RefCounted
## Player-only acting layer. Advance once with the clip clock. The modifier can
## evaluate the same clean sample repeatedly (mirrors, hit stop and warm-up).
const TOES := Vector3(0, -0.084, 0.122)
const RELEASE_WINDOW := 0.153
const CHANNELS := ["cast_channel", "guard", "kinkan_charge"]
var mount_time := 0.0
var ride := preload("res://actors/ride_pose.gd").new()
const Cycle := preload("res://actors/ground_stride.gd")
var steps: Cycle
var gait_weight := 0.0
var _path := Basis.IDENTITY
var _pump := 0.0
var _starting := 0.0
var rest := 0.0
var carry := 0.0
var stride := 0.0
var _settled := 0.0
var glance := 0.0
var breath := 0.0
var turn := 0.0
var travel := 0.0
var speed := 0.0
var channel := 0.0
var concentration := 0.0
var grip := 0.0
var windup := 0.0
var strike := 0.0
var trail := 0.0
var release_time := 0.0
var clip_start := 0.0
var _gesture := 0.0
var _weight := 0.0
var _phase := 0.0
var _here := 0.0
var _heading := 0.0
var _has_heading := false
var focus := preload("res://actors/wand_motion.gd").new()
var relaxed := 0.0
var _cast: Dictionary = {}
var _quick := false
var _basic := false
var charge := 0.0
var recoil := 0.0
var _free := 0.0
var _move := 0.0
var _arc := 0.0
var _push := 0.0
var _high := 0.0
var _air := 0.0
var _wrist := Transform3D.IDENTITY
var _sample := -1
var _handoff := 0.0
var _palm := Transform3D.IDENTITY
var _palm_frame := -1
var _frame := 0
var _last_contact := -1
var brake := 0.0
var _brake_age := 1.0
var _brace_side := 0
var _last_speed := 0.0
var _turn_step := 0.0
var _pivot := -1
var _plant_height := Vector2.ZERO
var _arrive := 0.0
var _settling := false
var _support := PackedByteArray([0, 0])
var _pin := PackedVector3Array([Vector3.ZERO, Vector3.ZERO])
var _prev_toe := PackedVector3Array([Vector3.ZERO, Vector3.ZERO])
var _age := Vector2.ZERO
var _step := 0.0
var _active := false
var _apprentice := false
var _wardrobe := ""
var _body: Dictionary = {}


func _init() -> void:
	var clips = G.data("actors.clips", {})
	if clips is Dictionary:
		_body = clips.get("CAST_BODY", {})


## A wardrobe swap keeps the breathing and movement clocks but refits
## the fingers and contacts to the new skeleton.
func inherit_timing(old) -> void:
	_phase = old._phase
	_here = old._here
	rest = old.rest
	_move = old._move
	_pump = old._pump
	_settled = old._settled
	turn = old.turn
	travel = old.travel
	glance = old.glance
	charge = old.charge
	channel = old.channel
	concentration = old.concentration
	focus.inherit_timing(old.focus)
	grip = old.grip
	relaxed = old.relaxed
	ride.boost = old.ride.boost


func reset_contacts() -> void:
	_support.fill(0)
	_prev_toe.fill(Vector3.ZERO)
	_age = Vector2.ZERO
	_has_heading = false
	_last_speed = 0.0
	_pump = 0.0
	_brake_age = 1.0
	brake = 0.0
	_turn_step = 0.0
	_pivot = -1


## A new upper clip can replace an old one without changing the through-pose
## time of the spell. Both the quick crop and a caller's crop are in clip seconds.
func cue(d: Dictionary, rate: float) -> void:
	clip_start = float(d.get("from", 0.0))
	var name: String = d.get("clip", "")
	_cast = _body.get(name, {}) if d.has("release") else {}
	_high = 1.0 if name in ["Cast_Sun", "Cast_Moon", "Cast_Thunder"] else 0.0
	release_time = maxf(0.0, float(d.get("release", 0.0)) - clip_start) / maxf(0.01, rate)
	_basic = name.begins_with("Charm_")
	_quick = release_time < 0.16
	recoil = 0.0
	windup = 0.0
	strike = 0.0
	trail = 0.0


func interrupt() -> void:
	focus.interrupt()
	charge = 0.0
	channel = 0.0
	_spell(0.0, 0.0)


func _spell(t: float, blend: float) -> void:
	recoil = 0.0
	_arc = 0.0
	_push = 0.0
	windup = 0.0
	strike = 0.0
	trail = 0.0
	if _cast.is_empty() or blend <= 0.001:
		return
	var d := t - release_time
	var snap := minf(RELEASE_WINDOW, release_time * 0.68)
	var span := 0.15 if _basic else (0.26 if _quick else 0.36)
	var k := blend * (0.49 if _basic else (0.75 if _quick else 1.0))
	# Wrist yields after the actual release. The slower shoulder response
	# below uses the recovery envelope, never a second gameplay cue.
	if not _basic and not _quick:
		recoil = blend * smoothstep(0.012, 0.078, d) * (1.0 - smoothstep(0.078, 0.231, d))
	_arc = blend * (1.0 - smoothstep(0.13, span + 0.14, d))
	_push = smoothstep(-snap, -0.024 if not _quick else -0.011, d) * (1.0 - smoothstep(0.04, span, d))
	windup = k * smoothstep(0.0, maxf(0.01, release_time - snap), t) * (1.0 - smoothstep(-snap, 0.012, d))
	strike = k * smoothstep(-snap, 0.012, d) * (1.0 - smoothstep(0.035, span, d))
	trail = k * smoothstep(0.0, 0.105, d) * (1.0 - smoothstep(0.105, span + 0.09, d))


func advance(a, dt: float) -> void:
	_step = maxf(0.0, dt)
	_frame += 1
	focus.advance(a, _step, release_time)
	grip = focus.grip
	_handoff = maxf(0.0, _handoff - _step)
	if grip > 0.0 or a.current == "broom_dismount":
		_handoff = 0.38
	relaxed = 0.0
	_wardrobe = a.asset_id
	_apprentice = _wardrobe == "char_elaina_apprentice"
	gait_weight = 0.0
	_starting = 0.0
	_active = (G.mode == "play" or (G.mode == "cutscene" and grip > 0.0)) and not a.pose.climbing
	if not _active:
		# Conversation suspends travel controls, not support on a live
		# broom. Follow the actual blend even during a long reply.
		ride.advance(a, dt)
		reset_contacts()
		_sample = -1
		_handoff = 0.0
		_here = 0.0
		glance = 0.0
		rest = 0.0
		turn = 0.0
		channel = 0.0
		carry = 0.0
		_settled = 0.0
		stride = 0.0
		concentration = 0.0
		charge = 0.0
		recoil = 0.0
		windup = 0.0
		strike = 0.0
		trail = 0.0
		return
	mount_time = mount_time + dt if a.current == "broom_mount" else 0.0
	ride.advance(a, dt)
	var moving: bool = a.current == "move" and not a.busy
	_settling = a.current == "broom_dismount" and ride.landing == 0.0 and a.pose.support > 0.0
	_arrive = 1.0 if _settling else smoothstep(0.48, 0.94, ride.landing)
	var on_feet: bool = moving or a.current == "idle"
	speed = float(a._move_v * a._ground_k) if moving else 0.0
	var top: String = a.upper_state
	var blend: float = a._u
	var quiet: bool = on_feet and speed < 0.12
	_phase += dt * (1.67 + 0.56 * a.exert + 0.09 * sin(_phase * 0.43))
	breath = sin(_phase) * 0.84 + sin(2.0 * _phase - 1.07) * 0.16
	_here = _here + dt if quiet and top == "" and focus.amount == 0.0 else 0.0
	var cycle := fmod(_here, 8.9)
	var attention := smoothstep(1.56, 2.54, cycle) * (1.0 - smoothstep(2.98, 4.13, cycle))
	glance = lerpf(glance, attention, 1.0 - exp(-8.5 * dt))
	var k := 1.0 - exp(-12.0 * dt)
	var sk: Skeleton3D = a.skeleton
	var axis := sk.global_basis.z
	var yaw := atan2(axis.x, axis.z)
	var delta := angle_difference(_heading, yaw) if _has_heading else 0.0
	_has_heading = true
	_heading = yaw
	var steer := clampf(delta / maxf(dt, 0.001) * 0.27, -1.0, 1.0) if moving and absf(delta) < 0.7 else 0.0
	turn = lerpf(turn, steer, 1.0 - exp(-9.0 * dt))
	# Keep the already loaded foot under the body. The trailing foot
	# takes a small recovery step when the runner stops or cuts across.
	if _last_speed >= 3.4 and _last_speed - speed > 19.0 * dt and _brake_age > 0.31 and moving:
		_brake_age = 0.0
		_brace_side = 0 if _plant_height.x < _plant_height.y else 1
	_brake_age += dt
	_last_speed = speed
	brake = smoothstep(0.0, 0.112, _brake_age) * (1.0 - smoothstep(0.12, 0.335, _brake_age)) if on_feet else 0.0
	var pivoting := absf(steer) > 0.58 and speed < 3.4
	if pivoting and _pivot < 0:
		_pivot = 0 if _plant_height.x < _plant_height.y else 1
	_turn_step = lerpf(_turn_step, 1.0 if pivoting else 0.0, 1.0 - exp(-24.0 * dt))
	if _turn_step < 0.015:
		_pivot = -1
	travel = lerpf(travel, float(a.leg_yaw) if moving else 0.0, k)
	_move = lerpf(_move, smoothstep(0.05, 0.86, speed), k)
	_weight = clampf(float(a.pose.strength) / 1.6, 0.0, 1.2)
	if moving and steps and a.pose.reach.FR == null and a.pose.reach.FL == null:
		gait_weight = minf(_weight, 1.0) * steps.weight * smoothstep(0.06, 0.51, a.pose.support)
		_path = Basis(Vector3.UP, travel * 0.9)
		# During acceleration the imported run and the new stride need
		# not be on the same foot. Start from the planted stance. Let
		# the forearms keep some momentum across a quick change of pace.
		_starting = smoothstep(0.35, 0.73, a.pose.support) * (1.0 - _turn_step) * minf(_weight, 1.0)
		var pump := steps.jog if gait_weight > 0.0 else 0.0
		_pump = lerpf(_pump, pump, 1.0 - exp(-17.0 * dt))
	var stance := (1.0 - smoothstep(0.06, 0.72, speed)) if on_feet else 0.0
	rest = lerpf(rest, stance, 1.0 - exp(-(9.0 if quiet else 24.0) * dt))
	var casting := top.begins_with("cast_") or top.begins_with("kinkan_") or top.begins_with("charm_")
	_spell(a._uone.t, blend if casting else 0.0)
	_air = float(a.pose.w.air) * (1.0 - blend)
	channel = lerpf(channel, 1.0 if top in CHANNELS else 0.0, k)
	var spells = G.sys("spells") if top == "cast_channel" else null
	var energy: float = spells.charge if spells and spells.get("charging") == true else 0.0
	charge = lerpf(charge, smoothstep(0.12, 0.98, energy), 1.0 - exp(-13.0 * dt))
	concentration = lerpf(concentration, maxf(channel * 0.68, maxf(windup, strike)), k)
	_gesture = blend
	var allowed := grip * (1.0 - smoothstep(0.0, 0.86, blend))
	# Feet can unplant immediately. Give the cuff more time to clear
	# the bag as the arm begins its first backward swing.
	_settled = lerpf(_settled, stance, 1.0 - exp(-(9.0 if on_feet else 24.0) * dt))
	carry = minf(1.0, _settled * allowed * _weight)
	relaxed = minf(1.0, _settled * (1.0 - grip) * (1.0 - blend) * _weight) if on_feet else 0.0
	stride = minf(1.0, _move * allowed * _weight) if on_feet else 0.0
	_free = (1.0 - blend) * minf(1.0, _weight) if on_feet else 0.0


## Match the player's first look toward a turn, then let the shoulders
## follow and the hips take the stride. Preserve the underlying clip accents.
func body(m, sk: Skeleton3D) -> void:
	if not _active or _weight < 0.001:
		if ride.brace > 0.001:
			ride.posture(m,sk)
			ride.apply(m,sk)
		return
	var b: Dictionary = m._b
	ride.posture(m, sk)
	var quiet := minf(1.0, rest) * (1.0 - _gesture)
	var look := quiet * glance
	var ease := 1.0 - _gesture * 0.83
	var curl := 0.0
	var pitch := 0.0
	var bank := 0.0
	var dip := 0.0
	var arm := 0.0
	var play := minf(1.0, windup + strike + trail)
	if play > 0.0:
		curl = float(_cast.tw) * (strike * 0.64 - windup * 0.46 + trail * 0.08)
		pitch = float(_cast.lean) * strike * 0.61 - float(_cast.get("rear", 0.066)) * windup - float(_cast.recoil) * trail
		bank = float(_cast.roll) * (strike - windup * 0.72)
		arm = float(_cast.arm) * (0.32 * windup + 0.59 * strike + 0.22 * trail)
		dip = float(_cast.drop) * (0.38 * windup + 0.68 * strike + 0.14 * trail)
	curl -= 0.146 * charge
	pitch -= 0.073 * charge
	dip += charge * 0.052
	var hip := sk.get_bone_global_pose(b.hips)
	var hips_twist := travel * _move * 0.76 + curl * 0.27
	var bias: float = m._stance * 0.019 * rest
	hip.origin.x += (bias - (0.017 * windup - 0.01 * strike) * rest) * _weight
	# The imported idle root crouches about 4 cm below the measured rest
	# height. Leave knee travel for the weight transfer and spell recoil.
	if m.support > 0.001 and m.reach.FL == null and m.reach.FR == null:
		var tall := sk.get_bone_global_rest(b.hips).origin.y - 0.005      # a centimetre here bends both knees by 19 degrees
		if steps:
			tall -= maxf(0.0, 0.129 - steps.boot)
		hip.origin.y = lerpf(hip.origin.y, tall + 0.002 * breath - dip * 0.72, minf(rest * _weight, 1.0))
	if gait_weight > 0.0:
		hip.origin = hip.origin.lerp(steps.pelvis(sk, _path), gait_weight)
		var lean := 0.044 + 0.073 * steps.jog + 0.046 * steps.race
		var sway := -steps.side * (0.047 - steps.jog * 0.018)
		var twist := -steps.counter * (0.094 - steps.jog * 0.024)
		hip.basis = hip.basis.orthonormalized().slerp(Basis.from_euler(Vector3(lean, twist, sway)), gait_weight)
	if brake > 0.0:
		hip.origin += Vector3(0.013 if _brace_side == 0 else -0.013, -0.043, -0.035) * brake
	hip.basis = Basis(Vector3.UP, hips_twist * _weight) * hip.basis
	sk.set_bone_global_pose(b.hips, hip)
	var counter := -travel * _move * 0.70
	if gait_weight > 0.0:
		# The shoulder opposite the forward foot leads. An upper
		# action hands back the arm gradually, independently of speed.
		counter += steps.counter * (0.13 + 0.075 * steps.jog) * gait_weight * (1.0 - _gesture)
	var spine := counter + curl * 0.73 + turn * 0.09 * ease - look * 0.075
	var rise := quiet * breath * 0.014
	var fold := pitch + channel * 0.045 - rise + brake * 0.106
	_tilt(sk, b.spine, Vector3(fold * 0.51, spine * 0.61, bank * 0.4 - turn * 0.028))
	_tilt(sk, b.chest, Vector3(fold * 0.49 - 0.021 * quiet, spine * 0.39, bank * 0.6 - quiet * 0.018))
	var gaze := turn * ease * 0.18 - curl * 0.78 - look * 0.38 + quiet * 0.033 * sin(_phase * 0.55)
	var nod := -0.053 * look - pitch * 0.61 + rise * 0.34 + 0.029 * strike
	var tilt := -0.06 * look - bank * 0.56 + 0.024 * turn
	_tilt(sk, b.neck, Vector3(nod * 0.42, gaze * 0.43, tilt * 0.45))
	_tilt(sk, b.head, Vector3(nod * 0.58, gaze * 0.57, tilt * 0.55))
	var after := maxf(recoil * 0.52, trail * 0.86) if not _quick else 0.0
	_tilt(sk, b.shoulderR, Vector3(-0.063 * after, 0.042 * quiet + 0.075 * strike - 0.084 * after - 0.067 * charge, -rise - 0.054 * look + after * 0.047))
	_tilt(sk, b.shoulderL, Vector3(0, -0.027 * quiet - 0.063 * strike, rise * 0.7))
	if arm > 0.0 and m.reach.L == null:
		_tilt(sk, b.armL, Vector3(-arm * 0.33, arm * 0.29, arm))
		_tilt(sk, b.foreL, Vector3(0, 0, -arm * 0.53))
	if (m.support > 0.001 or _arrive > 0.0) and m.reach.FL == null and m.reach.FR == null:
		var feet := maxf(_arrive, minf(1.0, rest * _weight))
		var tick := _last_contact != _frame and _step > 0.0
		_contact(m, sk, 0, b.thighL, b.kneeL, b.footL, feet, tick)
		_contact(m, sk, 1, b.thighR, b.kneeR, b.footR, feet, tick)
		_last_contact = _frame


func _tilt(sk: Skeleton3D, bone: int, v: Vector3) -> void:
	if bone >= 0 and v.length_squared() > 0.00000001:
		sk.set_bone_pose_rotation(bone, sk.get_bone_pose_rotation(bone) * Quaternion.from_euler(v * _weight))


## Set both resting feet before applying slope and stair offsets. While moving,
## follow the planted toe in world XZ until heel lift or a change of heading.
func _contact(m, sk: Skeleton3D, side: int, thigh: int, knee: int, foot: int, still: float, tick: bool) -> void:
	if mini(thigh, mini(knee, foot)) < 0:
		return
	var left := side == 0
	var sign_x := 1.0 if left else -1.0
	var ankle := sk.get_bone_global_pose(foot)
	var base := sk.get_bone_global_rest(foot)
	var h := steps.boot if steps else clampf(base.origin.y, 0.108, 0.139)
	var target := Vector3(sign_x * (0.068 if _apprentice else 0.076), h, 0.065 if left else -0.078)
	if _arrive > 0.0 and not _settling and not left:
		still = smoothstep(0.32, 1.0, _arrive)
	var anchor := maxf(still, _starting)
	var new_pos := ankle.origin.lerp(target, anchor)
	var path := Basis(Vector3.UP, travel * _move * 0.76)
	var track := path.transposed() * new_pos
	var gait := _move * (1.0 - still) * minf(1.0, _weight)
	# Keep the ankle under the hip. The shin folds in the plane of travel.
	track.x = lerpf(track.x, sign_x * clampf(sign_x * track.x, 0.054, 0.094), gait)
	new_pos = path * track
	var pivot := side == _pivot
	if (brake > 0.0 and side != _brace_side) or (_turn_step > 0.0 and not pivot):
		new_pos.y += maxf(0.042 * brake, 0.049 * _turn_step)
		new_pos.z += 0.064 * brake * (1.0 - _turn_step)
	var yaw := sign_x * (0.049 if _apprentice else 0.091)
	var angle := ankle.basis.orthonormalized().slerp(Basis(Vector3.UP, yaw) * base.basis.orthonormalized(), anchor)
	if gait_weight > 0.0:
		var step := steps.left if left else steps.right
		var shoe := steps.shoe(step, sign_x, _path, sk)
		new_pos = new_pos.lerp(shoe, gait_weight)
		var forward := _path * Basis(Vector3.UP, yaw * 0.72)
		var flat := Basis(Vector3.UP, atan2(sk.global_basis.z.x, sk.global_basis.z.z))
		var roll := sk.global_basis.orthonormalized().transposed() * flat * forward * Basis(Vector3.RIGHT, step.z)
		angle = angle.slerp(roll, gait_weight)
	var stance := sk.global_transform * (new_pos + angle * TOES)
	var offset := _pin[side] - stance
	offset.y = 0.0
	var lift := new_pos.y - h
	var pivot_k := _turn_step if pivot else 0.0
	_plant_height[side] = lift
	if tick:
		# In a run the ankle can already be low while the toe is still
		# swinging forward. Wait for it to slow down before acquiring a pin.
		var step := stance - _prev_toe[side]
		_prev_toe[side] = stance
		step.y = 0.0
		var grounded := speed < 2.8 or step.length() < maxf(2.2, speed * 0.45) * _step
		var eligible: bool = m.support > 0.23 and ((speed > 0.31 and absf(turn) < 0.94) or pivot_k > 0.05)
		if not eligible or lift > 0.092 or offset.length_squared() > 0.0784:
			_support[side] = 0
			_age[side] = 0.0
		if eligible and (grounded or pivot) and _support[side] == 0 and lift < 0.043 + gait * 0.023:
			_pin[side] = stance
			offset = Vector3.ZERO
			_support[side] = 1
		if _support[side]:
			_age[side] += _step
	if _support[side]:
		var hold := (1.0 - smoothstep(0.034, 0.092, lift)) * smoothstep(0.0, 0.038, _age[side])
		hold *= (1.0 - smoothstep(0.14, 0.28, offset.length())) * (1.0 - still)
		hold *= 1.0 - 0.28 * smoothstep(3.2, 8.5, speed)
		hold *= 1.0 - gait_weight * (1.0 - 0.64 * absf(turn))
		hold = maxf(hold, pivot_k * (1.0 - smoothstep(0.10, 0.20, offset.length())))
		var pinned := path.transposed() * (new_pos + sk.global_basis.inverse() * offset * (hold * _weight))
		pinned.x = sign_x * maxf(0.033, sign_x * pinned.x)
		new_pos = path * pinned
	if new_pos.distance_squared_to(ankle.origin) < 0.00000001 and still < 0.001 and gait < 0.001:
		return
	var line := path * Vector3(sign_x * 0.047, 0.0, 1.0)
	m._leg_two_bone(sk, thigh, knee, foot, new_pos, line, maxf(gait_weight, maxf(still, gait * 0.88)), 0.17)
	var placed := sk.get_bone_global_pose(foot)
	placed.basis = angle
	sk.set_bone_global_pose(foot, placed)


## Both arms hang beside the skirt with a soft elbow. The satchel projects at her right hip, so over the travelling coat that hand
## settles just before it; the height comes from what the arm's reach leaves.
func resting_wrist(shoulder: Vector3, right: bool, inhale: float) -> Vector3:
	var h: Vector3
	# The upper arm and forearm are 408 mm together in each of the player's rigs: at 392 the elbow is bent by 32 degrees. The wrist is
	# aimed where the cloth lets it lie: a hand that is pushed out afterwards pulls the elbow straight.
	var length := 0.392
	if _wardrobe == "char_elaina":
		h = Vector3(-0.196, 0.0, 0.186) if right else Vector3(0.285, 0.0, 0.078)
	elif _wardrobe == "char_elaina_voile":
		h = Vector3(-0.198, 0.0, 0.046) if right else Vector3(0.198, 0.0, 0.052)
	elif _apprentice:
		h = Vector3(-0.240, 0.0, 0.062) if right else Vector3(0.240, 0.0, 0.068)
	else:
		h = Vector3(-0.185, 0.0, 0.086) if right else Vector3(0.183, 0.0, 0.062)
		if _wardrobe == "char_elaina_swim_a":
			h = Vector3(-0.173, 0.0, 0.158) if right else Vector3(0.176, 0.0, 0.162)
		length = 0.378 if right else 0.369
	h.z += 0.006 * inhale
	length -= 0.0025 * inhale
	var reach_xz := Vector2(h.x - shoulder.x, h.z - shoulder.z)
	h.y = clampf(shoulder.y - sqrt(maxf(0.0, length * length - reach_xz.length_squared())), -0.045, 0.050)
	return h


## Let the forearm follow the opposite knee. The elbow, not the
## fingers, leads on the return past the purse.
func _swing(m, sk: Skeleton3D, upper: int, fore: int, hand: int, s: float, k: float) -> void:
	var fast := _pump
	var swing := -s * steps.counter
	var ahead := smoothstep(-0.38, 0.96, swing)
	var outside := 0.19 if _apprentice else 0.211
	if s < 0 and _wardrobe == "char_elaina":
		outside = 0.265
	var width := lerpf(outside + 0.014 * fast, 0.157 - 0.036 * steps.race, ahead)
	var height := lerpf(-0.021 + 0.023 * swing * swing, 0.067 + 0.119 * ahead, fast)
	var depth := lerpf(0.039 + 0.134 * swing, 0.121 + 0.187 * swing, fast)
	var waist := sk.get_bone_global_pose(m._b.hips).origin
	var shoulder := sk.get_bone_global_pose(upper).origin
	var target := waist + Vector3(width * s, height, depth)
	target = shoulder + (target - shoulder).limit_length(0.393 - 0.01 * fast)
	var pole := Vector3((0.23 + 0.14 * fast) * s, -0.39 - 0.57 * fast, -1.0)
	m.arm_toward(sk, upper, fore, hand, target, pole, k)
	var wrist := sk.get_bone_global_pose(hand)
	var along := (wrist.origin - sk.get_bone_global_pose(fore).origin).normalized()
	var forward := Vector3(-0.16 * s, -0.21 + 0.27 * ahead, 1)
	var line := Vector3(-0.025 * s, -1, 0.16 + swing * 0.16).lerp(forward, fast).normalized()
	var x := along.slerp(line, 0.53).normalized() * s
	# walking, the back of the hand looks out and ahead, the palm to the thigh: turned straight to the side it showed its open palm
	var y := Vector3(s, -0.18 * fast, 0.75 * (1.0 - fast)).slide(x).normalized()
	wrist.basis = wrist.basis.orthonormalized().slerp(Basis(x, y, x.cross(y)), k)
	sk.set_bone_global_pose(hand, wrist)


func hands(m, sk: Skeleton3D) -> void:
	if not _active or _weight < 0.001:
		return
	var b: Dictionary = m._b
	if ride.brace > 0.001:
		ride.apply(m, sk)
	var right: bool = m.reach.R == null and m._holding(0) and grip > 0.0
	var free: bool = m.reach.L == null and not m._holding(1) and ride.brace < 0.001
	var lift: float = focus.lift * carry
	var gait := stride * (1.0 - carry)
	var pump := gait_weight * (1.0 - smoothstep(0.0, 0.94, _gesture))
	if pump > 0.001:
		if m.reach.R == null and not right and not m._holding(0):
			_swing(m, sk, b.armR, b.foreR, b.handR, -1.0, pump)
		if free:
			_swing(m, sk, b.armL, b.foreL, b.handL, 1.0, pump)
	if relaxed > 0.001 and m.reach.R == null:
		# A small asymmetry around the satchel. Lower the wrist and let
		# the fingers hang along the seam when there is nothing to hold.
		var waist := sk.get_bone_global_pose(b.hips).origin
		var shoulder := sk.get_bone_global_pose(b.armR).origin - waist
		var target: Vector3 = waist + resting_wrist(shoulder, true, breath)
		target += Vector3(-0.004, 0.01, 0.011) * glance
		m.arm_toward(sk, b.armR, b.foreR, b.handR, target, Vector3(-0.14, -0.32, -1.0), relaxed)
		m.align_grip(sk, b.handR, Vector3(0.16, 0.11, 1.0), Vector3(0.047, -1.0, 0.15), relaxed)
	if right:
		var arm_swing := sk.get_bone_global_pose(b.handR).origin - sk.get_bone_global_pose(b.hips).origin
		if carry > 0.001:
			var hip := sk.get_bone_global_pose(b.hips).origin
			# Short wand. Keep the elbow behind the seam and the hand
			# outside the skirt. The forearm leads, then the wrist turns.
			var width := 0.213 if _apprentice else 0.239
			var turn_up := smoothstep(0.12, 0.96, lift)
			var arc := 4.0 * lift * (1.0 - lift)
			var at := hip + Vector3(-width - 0.016 * arc - 0.019 * lift,
				0.097 + 0.123 * lift + 0.004 * breath, 0.199 + 0.046 * lift + 0.023 * arc)
			m.arm_toward(sk, b.armR, b.foreR, b.handR, at, Vector3(-0.31, -1.0, -0.83), carry)
			var axis := Vector3(-0.42 - 0.12 * arc + 0.135 * turn_up, -0.225 + 0.93 * turn_up + 0.022 * breath, 0.91 - 0.25 * turn_up)
			m.align_grip(sk, b.handR, axis, Vector3(0.06 + 0.21 * lift, -1.0 + 0.52 * lift, 0.18 + 0.69 * lift), carry)
		if gait > 0.001:
			# Preserve the grip through the swing past the travelling bag.
			var swing := smoothstep(-0.15, 0.31, arm_swing.z)
			if gait_weight > 0.0:
				swing = lerpf(swing, 0.5 + 0.5 * steps.counter, gait_weight)
			var jog := smoothstep(1.4, 5.2, speed)
			var side := 0.274 if _apprentice else 0.32
			var offset := Vector3(-side + 0.09 * swing, 0.026 + (0.051 + jog * 0.088) * swing, 0.017 + swing * 0.248)
			var target := sk.get_bone_global_pose(b.hips).origin + offset
			m.arm_toward(sk, b.armR, b.foreR, b.handR, target, Vector3(-0.4,-1.0,-0.82), gait * 0.69)
			var reach := sk.get_bone_global_pose(b.handR).origin - sk.get_bone_global_pose(b.foreR).origin
			var axis := Vector3(-0.44 + 0.22 * swing, -0.22 + 0.68 * swing + jog * 0.32, 0.94 - jog * 0.21)
			m.align_grip(sk, b.handR, axis, reach + Vector3(0.035,-0.07,0.08), gait)
		if _air > 0.001:
			m.align_grip(sk, b.handR, Vector3(-0.49, 0.56, 0.79), Vector3(-0.05, -0.65, 0.88), _air * 0.84)
		if focus.summon > 0.0:
			_call_broom(m, sk)
		elif _arc > 0.001 or channel > 0.001:
			_present(m, sk)
		_flow(m, sk)
	elif _handoff > 0.0 and m.reach.R == null and ride.weight < 0.995 and _gesture < 0.05:
		# Blend the last fraction of the flick back into the animated
		# arm. A broom contact or a new gesture always takes precedence.
		_flow(m, sk, smoothstep(0.0, 0.14, _handoff) * (1.0 - smoothstep(0.61, 0.995, ride.weight)))
	else:
		# Keep a clean starting sample for the next draw, including
		# when an instant cast skips the whole anticipation.
		_wrist = sk.get_bone_global_pose(b.handR)
		_wrist.basis = _wrist.basis.orthonormalized()
		_sample = _frame
	var loose := minf(1.0, carry + relaxed)
	if free and loose > 0.001:
		var waist := sk.get_bone_global_pose(b.hips).origin
		# The opposite cuff settles back as the right hand lifts. Its fingers
		# remain loose and never come up to meet the handle.
		var p := waist + Vector3(0.19 if _apprentice else 0.214, 0.022 + 0.004 * breath, 0.045 - 0.032 * lift)
		var shoulder := sk.get_bone_global_pose(b.armL).origin - waist
		var ease := relaxed / maxf(relaxed + carry, 0.001)
		p = p.lerp(waist + resting_wrist(shoulder, false, breath), ease)
		var pole := Vector3(0.28, -1.0, -0.84).lerp(Vector3(0.14, -0.32, -1.0), ease)
		m.arm_toward(sk, b.armL, b.foreL, b.handL, p, pole, loose)
		var hand := sk.get_bone_global_pose(b.handL)
		var x := Vector3(-0.055, -0.99, 0.2 - 0.067 * lift).normalized()
		var z := Vector3(-0.15, 0.1, 1.0).slide(x).normalized()
		hand.basis = hand.basis.orthonormalized().slerp(Basis(x, z.cross(x), z), loose)
		sk.set_bone_global_pose(b.handL, hand)
	if free and channel > 0.001:
		var side := sk.get_bone_global_pose(b.hips).origin + Vector3(0.354, 0.166 + 0.018 * breath, 0.123)
		m.arm_toward(sk, b.armL, b.foreL, b.handL, side, Vector3(0.36, -1.0, -0.69), channel * _gesture)
	if free:
		_free_hand(m, sk)
	if free and _gesture > 0.001 and m.hat.x > 0.0 and b.head >= 0 and not _cast.is_empty():
		# A raised empty hand can clear the rim while its forearm still
		# cuts through. Keep the elbow-to-finger line below the tilted brim.
		var head := sk.get_bone_global_pose(b.head)
		var up := head.basis.y.normalized()
		var wrist := sk.get_bone_global_pose(b.handL).origin
		var height: float = (wrist - head.origin).dot(up) - m.hat.y
		var excess := maxf(height + 0.15, 0.0)
		if excess > 0.0:
			m._two_bone(sk, b.armL, b.foreL, b.handL, wrist - up * excess * _gesture)
	if m._near(sk):
		if m.reach.R == null and grip < 1.0 and ride.weight < 0.001:
			_relax(m, sk, _free * (1.0 - grip), true)
		if right:
			m.grasp_right(sk, grip, -0.12 * focus.lift * carry + 0.067 * strike)
		if free:
			_relax(m, sk, maxf(_free, maxf(0.86 * strike, channel)))


## The off hand follows a gesture without jumping ahead on a quick
## upper-layer cut. Solve before the sleeve, hat and hand separation.
func _free_hand(m, sk: Skeleton3D) -> void:
	var b: Dictionary = m._b
	var blend := smoothstep(0.0, 0.14, _handoff)
	if _palm_frame != _frame:
		var target := sk.get_bone_global_pose(b.handL)
		target.basis = target.basis.orthonormalized()
		if _palm_frame == _frame - 1 and blend > 0.0 and _step < 0.12:
			var k := 1.0 - exp(-29.0 * _step)
			var turn_angle := _palm.basis.get_rotation_quaternion().angle_to(target.basis.get_rotation_quaternion())
			var rot := minf(k, 12.0 * _step / maxf(turn_angle, 0.0001))
			_palm.origin += ((target.origin - _palm.origin) * k).limit_length(3.65 * _step)
			_palm.basis = _palm.basis.slerp(target.basis, rot)
			if blend < 1.0:
				_palm = target.interpolate_with(_palm, blend)
		else:
			_palm = target
		_palm_frame = _frame
	if blend > 0.0:
		m._two_bone(sk, b.armL, b.foreL, b.handL, _palm.origin)
		var hand := sk.get_bone_global_pose(b.handL)
		hand.basis = _palm.basis
		sk.set_bone_global_pose(b.handL, hand)


## A small outward wrist flick, then turn the tip down along the
## approaching broom. The left hand can settle on the shaft independently.
func _call_broom(m, sk: Skeleton3D) -> void:
	var b: Dictionary = m._b
	var hip := sk.get_bone_global_pose(b.hips).origin
	var u: float = focus.sweep
	var arc := sin(PI * u)
	var wrist := Vector3(-0.29 - 0.039 * arc, 0.21 - 0.096 * u + 0.013 * arc, 0.156 + 0.12 * u)
	m.arm_toward(sk, b.armR, b.foreR, b.handR, hip + wrist, Vector3(-0.53, -1.0, -0.7), focus.summon)
	var axis := Vector3(-0.53 + 0.35 * u, 0.72 - 1.07 * u, 0.63 + 0.3 * u)
	m.align_grip(sk, b.handR, axis, Vector3(0.08, -0.64, 0.85), focus.summon)


## Draw back, extend and decelerate along a continuous arc in model space.
## Preserve clip-specific shoulder motion and an off-axis flourish on the return.
func _present(m, sk: Skeleton3D) -> void:
	var b: Dictionary = m._b
	var hip := sk.get_bone_global_pose(b.hips).origin
	var open := 0.0 if _cast.is_empty() else float(_cast.arm)
	var radius := 0.62 if _quick else 1.0
	var draw := Vector3(-0.22 - open * 0.13, 0.16 + 0.14 * _high * radius, 0.22 - 0.083 * radius)
	var point := Vector3(-0.109 + 0.062 * open, 0.255 + 0.055 * _high, 0.372)
	var pos := draw.lerp(point, _push) + Vector3(-0.052, 0.014, 0.044) * sin(PI * _push)
	var z := Vector3(-0.57 * radius, 0.77 + _high * 0.5, 0.43 - _high * 0.25)
	z = z.lerp(Vector3(-0.065, 0.23 + 0.09 * _high, 1.0), _push)
	var amt := maxf(_arc, channel * 0.83)
	if _basic:
		var accent := signf(float(_cast.tw))
		pos = Vector3(-0.231 + accent * (_push - 0.5) * 0.062, 0.164 + 0.052 * _push, 0.252 + 0.089 * _push)
		z = Vector3(-0.13 + accent * (_push - 0.5) * 0.22, 0.48 - 0.35 * _push, 1.0)
		amt = maxf(amt, smoothstep(0.0, 0.48, _arc))
	pos += Vector3(-0.013, 0.021, -0.037) * recoil
	z += Vector3(-0.042, 0.163, 0.0) * recoil
	if channel > 0.001:
		var hold := channel * (1.0 - _push)
		pos = pos.lerp(Vector3(-0.165, 0.221 + 0.011 * breath, 0.31) + Vector3(-0.071, 0.065, -0.103) * charge, hold)
		z = z.lerp(Vector3(-0.12 - 0.2 * charge, 0.84 + 0.22 * charge, 0.8), hold)
	m.arm_toward(sk, b.armR, b.foreR, b.handR, hip + pos, Vector3(-0.58, -1.0, -0.34), amt)
	m.align_grip(sk, b.handR, z, Vector3(0.28, -0.29, 1.0), amt)


## Filter a wrist target before cloth separation, never after. The solver
## still enforces the two arm lengths and has the final say on clearance.
func _flow(m, sk: Skeleton3D, weight := 1.0) -> void:
	var b: Dictionary = m._b
	if _sample != _frame:
		var target := sk.get_bone_global_pose(b.handR)
		target.basis = target.basis.orthonormalized()
		if _sample == _frame - 1 and _step < 0.12:
			var walking := maxf(stride,carry) * (1.0 - _gesture)
			var k := 1.0 - exp(-lerpf(29.0 - 8.0 * walking, 52.0, _push) * _step)
			var delta := _wrist.basis.get_rotation_quaternion().angle_to(target.basis.get_rotation_quaternion())
			var w := minf(k, (13.0 - 7.0 * walking) * _step / maxf(delta, 0.0001))
			_wrist.basis = _wrist.basis.slerp(target.basis, w)
			_wrist.origin += ((target.origin - _wrist.origin) * k).limit_length((4.0 - 1.86 * walking) * _step)
		else:
			_wrist = target
		_sample = _frame
	var original := sk.get_bone_global_pose(b.handR)
	m._two_bone(sk, b.armR, b.foreR, b.handR, original.origin.lerp(_wrist.origin, weight))
	var pose := sk.get_bone_global_pose(b.handR)
	pose.basis = _wrist.basis if weight >= 1.0 else original.basis.orthonormalized().slerp(_wrist.basis, weight)
	sk.set_bone_global_pose(b.handR, pose)


func _relax(m, sk: Skeleton3D, k: float, right := false) -> void:
	var tuck := gait_weight * steps.jog * (1.0 - _gesture) if gait_weight > 0.0 else 0.0
	var walk := gait_weight * (1.0 - steps.jog) * (1.0 - _gesture) if gait_weight > 0.0 else 0.0
	m.relax_hand(sk, right, k, 1.0 + 0.11 * relaxed - 0.58 * strike + 0.08 * breath + 0.87 * tuck + 0.18 * walk, maxf(maxf(relaxed, tuck), walk))
