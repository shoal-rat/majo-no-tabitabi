class_name ClipLib
extends RefCounted
## The shared humanoid clip libraries (web manifest clipsFrom ['anim_ual', 'anim_miko']) retargeted onto a character by
## bone name. Root the mixer at the skeleton. Each track targets ".:J_Bip_…" regardless of the GLB node names.
## Rotation tracks use identity-rest joints on both sides. Only the hips retain translation, scaled by the
## skeleton's motion_scale. The heroine's outfits get a separate library with the heroine-motion corrections.
##
## Godot's importer strips a "_Loop" suffix from clip names (and sets the loop): anim_name("Idle_Loop") == "Idle".

const LIB_HIPS := 0.887
const LIB_FILES := ["res://assets/web/models/chars/anim_ual.glb", "res://assets/web/models/chars/anim_miko.glb"]
const HEROINE := ["char_elaina_apprentice", "char_elaina", "char_elaina_swim_a", "char_elaina_swim_b", "char_elaina_voile"]
## Nobody goes head over heels in these clothes: under the name and with the length of the library's somersault she stands, and
## wind_step.gd carries her.
const UPRIGHT := {"Roll": "Idle"}
## Bones of the upper-body layer (web clips.js UPPER_BONE).
static var UPPER := RegEx.create_from_string("Spine|Chest|Neck|Head|Shoulder|Arm|Hand|Thumb|Index|Middle|Ring|Little|Hair|Bust|Eye")

static var _src: Array = []            # [Animation] from both libraries
static var _tracks := {}              # source -> [track, bone name, mask bit]
static var _bones := {}               # source bone -> mask bit
static var _libs := {}                # immutable retarget inputs -> AnimationLibrary
static var _manifest = null


static func anim_name(web_clip: String) -> String:
	var n := web_clip
	var at := n.find("@")
	if at > 0:
		return n.replace("@", "__")   # "Jump_Start@air": a separate copy of the clip (its own action)
	if n.ends_with("_Loop"):
		n = n.substr(0, n.length() - 5)
	return n


static func hips_height(asset_id: String) -> float:
	if _manifest == null:
		var txt := FileAccess.get_file_as_string("res://assets/web/manifest.json")
		_manifest = JSON.parse_string(txt) if txt != "" else {}
		if _manifest == null:
			_manifest = {}
	var row = _manifest.get(asset_id)
	if row is Dictionary and row.has("hipsHeight"):
		return float(row.hipsHeight)
	return LIB_HIPS


static func _load_sources() -> void:
	if _src.size() > 0:
		return
	for f in LIB_FILES:
		if not ResourceLoader.exists(f):
			push_warning("[actor] clip library missing: " + f)
			continue
		var inst: Node = (load(f) as PackedScene).instantiate()
		var ap: AnimationPlayer = inst.find_child("AnimationPlayer", true, false)
		if ap:
			for n in ap.get_animation_list():
				var a := ap.get_animation(n)
				a.resource_name = n
				_src.append(a)
				var rows := []
				for t in a.get_track_count():
					var ty := a.track_get_type(t)
					if ty != Animation.TYPE_ROTATION_3D and ty != Animation.TYPE_POSITION_3D:
						continue
					var path := str(a.track_get_path(t))
					var bone := path.get_slice("/", path.get_slice_count("/") - 1)
					if ty == Animation.TYPE_POSITION_3D and bone != "J_Bip_C_Hips":
						continue
					if not _bones.has(bone):
						_bones[bone] = _bones.size()
					rows.append([t, bone, _bones[bone]])
				_tracks[a] = rows
		inst.free()


## Keep the mixer and height local to the actor. The animation data can then
## be shared even between characters with different heights and asset paths.
static func attach(id: String, skel: Skeleton3D, mixer: AnimationMixer, clip_defs: Dictionary) -> AnimationLibrary:
	skel.motion_scale = hips_height(id) / LIB_HIPS
	mixer.root_node = mixer.get_path_to(skel)
	var lib := library_for(id, skel, clip_defs)
	mixer.add_animation_library("", lib)
	return lib


static func library_for(asset_id: String, skel: Skeleton3D, clip_defs: Dictionary) -> AnimationLibrary:
	_load_sources()
	var heroine := HEROINE.has(asset_id)
	# The actual dependency is whether a source bone is present. Extra
	# hair or skirt springs and the order of the binds do not affect it.
	var mask := PackedByteArray()
	mask.resize(_bones.size())
	for name in _bones:
		mask[_bones[name]] = int(skel.find_bone(name) >= 0)
	var tags := PackedStringArray()
	for st in clip_defs:
		var c: String = clip_defs[st].get("clip", "")
		if c.find("@") > 0:
			tags.append(c)
	var key := [mask, heroine, tags]
	if _libs.has(key):
		return _libs[key]
	var lib := AnimationLibrary.new()
	for src in _src:
		if not UPRIGHT.has(str(src.resource_name)):
			lib.add_animation(src.resource_name, _retarget(src, mask, heroine))
	for src in _src:
		if UPRIGHT.has(str(src.resource_name)):
			var stand := lib.get_animation(UPRIGHT[str(src.resource_name)]).duplicate() as Animation
			stand.length = src.length
			lib.add_animation(src.resource_name, stand)
	if not heroine and lib.has_animation(SEAT_FROM):
		for id: String in SEATS:
			lib.add_animation(id, _side_by_side(lib.get_animation(SEAT_FROM), SEATS[id]))
	# 'Name@tag' states: the same tracks as a separate animation
	for c in tags:
		var base := anim_name(c.substr(0, c.find("@")))
		if lib.has_animation(base) and not lib.has_animation(anim_name(c)):
			lib.add_animation(anim_name(c), lib.get_animation(base).duplicate(true))
	_libs[key] = lib
	return lib


static func _retarget(src: Animation, mask: PackedByteArray, heroine: bool) -> Animation:
	var a := Animation.new()
	a.length = src.length
	a.loop_mode = src.loop_mode
	var mode := _mode_of(src.resource_name) if heroine else ""
	var free: Array = EMPTY_HANDS.get(str(src.resource_name), ["", 1.0])
	var easy := _easy_stand(src, heroine) if EASY_STAND.has(str(src.resource_name)) else {}
	var raise := _raise(src, mode, float(CARRIAGE[str(src.resource_name)])) if CARRIAGE.has(str(src.resource_name)) else {}
	var gain := _leg_gain(src) if _soft(src) else 0.0
	for row in _tracks[src]:
		if not mask[row[2]]:
			continue
		var t: int = row[0]
		var bone: String = row[1]
		var nt := a.get_track_count()
		var ty := src.track_get_type(t)
		if easy.has([bone, ty]):
			a.add_track(ty)
			a.track_set_imported(nt, false)
			a.track_set_path(nt, NodePath(".:" + bone))
			for k: Array in easy[[bone, ty]]:
				a.track_insert_key(nt, k[0], k[1] if ty == Animation.TYPE_POSITION_3D or mode == "" or not _corrects(mode, bone) else _heroine_rot(mode, bone, k[1]))
			continue
		if free[0] != "" and src.track_get_type(t) == Animation.TYPE_ROTATION_3D:
			var m := _FINGER.search(bone)
			if m and str(free[0]).contains(m.get_string(1)):
				a.add_track(Animation.TYPE_ROTATION_3D)
				a.track_set_imported(nt, false)
				a.track_set_path(nt, NodePath(".:" + bone))
				a.rotation_track_insert_key(nt, 0.0, resting_finger(m.get_string(2), int(m.get_string(3)) - 1, m.get_string(1) == "R", free[1]))
				continue
		src.copy_track(t, a)
		a.track_set_imported(nt, false)
		a.track_set_path(nt, NodePath(".:" + bone))
		if mode != "" and src.track_get_type(t) == Animation.TYPE_ROTATION_3D and _corrects(mode, bone):
			for i in src.track_get_key_count(t):
				a.track_set_key_value(nt, i, _heroine_rot(mode, bone, src.track_get_key_value(t, i)))
		if raise.has(bone) and ty == Animation.TYPE_ROTATION_3D:
			for i in a.track_get_key_count(nt):
				a.track_set_key_value(nt, i, (a.track_get_key_value(nt, i) as Quaternion) * raise[bone])
		if gain > 0.0 and (ty == Animation.TYPE_POSITION_3D or bone.ends_with("Leg") or bone.ends_with("Foot")):
			for i in a.track_get_key_count(nt):
				var key = a.track_get_key_value(nt, i)
				a.track_set_key_value(nt, i, key + Vector3.UP * gain if ty == Animation.TYPE_POSITION_3D else _straight(bone, key))
	if not heroine and str(src.resource_name) in WALKS:
		_walk_tall(a)
	return a


# ---- straight legs -----------------------------------------------------------------------------------------------------

## The library's standing clips keep both knees bent by some twenty degrees from the first frame to the last: seen from the side
## people stood as if about to sit down. Such a clip gets most of it back. Thigh and shin share it, the soles stay as they were
## and the hips rise by what the leg gains.
const SOFT_KNEES := Vector2(14.0, 25.0)
const STRAIGHTER := 13.0         # degrees
const THIGH := 0.332             # m, the library's own leg
const SHIN := 0.390


static func _soft(src: Animation) -> bool:
	var legs := 0
	for row in _tracks[src]:
		if str(row[1]).ends_with("LowerLeg") and src.track_get_type(row[0]) == Animation.TYPE_ROTATION_3D:
			legs += 1
			for i in src.track_get_key_count(row[0]):
				var bend := rad_to_deg(2.0 * acos(minf(absf((src.track_get_key_value(row[0], i) as Quaternion).w), 1.0)))
				if bend < SOFT_KNEES.x or bend > SOFT_KNEES.y:
					return false
	return legs == 2


static func _straight(bone: String, q: Quaternion) -> Quaternion:
	var half := Quaternion(Vector3.RIGHT, deg_to_rad(STRAIGHTER * 0.5))
	if bone.ends_with("UpperLeg"):
		return q * half
	if bone.ends_with("LowerLeg"):
		return half.inverse() * q * half.inverse()
	return half * q if bone.ends_with("Foot") else q


## How much longer the straightened leg reaches down (m, the mean of the two at the clip's start).
static func _leg_gain(src: Animation) -> float:
	var out := 0.0
	for side: String in ["J_Bip_L_", "J_Bip_R_"]:
		var q := {}
		for row in _tracks[src]:
			if str(row[1]).begins_with(side) and str(row[1]).ends_with("Leg") and src.track_get_type(row[0]) == Animation.TYPE_ROTATION_3D:
				q[str(row[1]).trim_prefix(side)] = src.rotation_track_interpolate(row[0], 0.0)
		if q.size() < 2:
			return 0.0
		var reach := func(thigh: Quaternion, shin: Quaternion) -> float: return -(thigh * (Vector3.DOWN * THIGH + shin * (Vector3.DOWN * SHIN))).y
		out += 0.5 * (reach.call(_straight("UpperLeg", q["UpperLeg"]), _straight("LowerLeg", q["LowerLeg"])) - reach.call(q["UpperLeg"], q["LowerLeg"]))
	return out


## The walks of the library set the loaded leg down with a knee bent by thirty degrees, one more than the other: people crept. The
## hips go up as far as both legs reach and the legs are solved again to the same steps; no foot moves. (Her own is ground_stride.gd.)
const WALKS := ["Walk", "Walk_Formal"]
const TALLER := 0.024            # m
const REACH := 0.7185            # m from hip to ankle: the straightest leg, a knee of 15 degrees
const KNEE := Vector3(-0.0190, -0.3311, -0.0059)
const ANKLE := Vector3(-0.0097, -0.3898, -0.0199)


static func _walk_tall(a: Animation) -> void:
	var at := {}
	for t in a.get_track_count():
		at[[str(a.track_get_path(t).get_concatenated_subnames()), a.track_get_type(t)]] = t
	var root: int = at.get(["J_Bip_C_Hips", Animation.TYPE_POSITION_3D], -1)
	var sway: int = at.get(["J_Bip_C_Hips", Animation.TYPE_ROTATION_3D], -1)
	var legs := []
	for side: String in ["J_Bip_L_", "J_Bip_R_"]:
		var row := []
		for part: String in ["UpperLeg", "LowerLeg", "Foot"]:
			row.append(at.get([side + part, Animation.TYPE_ROTATION_3D], -1))
		if row.min() < 0:
			return
		legs.append(row)
	if root < 0 or sway < 0:
		return
	var times := PackedFloat32Array()
	for i in a.track_get_key_count(root):
		times.append(a.track_get_key_time(root, i))
	var keys := [[], [], [], [], [], []]
	for i in times.size():
		var hips: Vector3 = a.track_get_key_value(root, i)
		var turn := a.rotation_track_interpolate(sway, times[i])
		var rise := TALLER
		var solved := []
		for side in 2:
			var flip := Vector3(1.0 if side == 0 else -1.0, 1.0, 1.0)
			var thigh: Quaternion = turn * a.rotation_track_interpolate(legs[side][0], times[i])
			var shin: Quaternion = thigh * a.rotation_track_interpolate(legs[side][1], times[i])
			var foot: Quaternion = shin * a.rotation_track_interpolate(legs[side][2], times[i])
			var v1 := thigh * (KNEE * flip)
			var v2 := shin * (ANKLE * flip)
			var down := v1 + v2
			# how far the joint may rise before this leg is at full stretch
			rise = minf(rise, maxf(0.0, sqrt(maxf(0.0, REACH * REACH - down.x * down.x - down.z * down.z)) + down.y))
			solved.append([thigh, shin, foot, v1, v2])
		a.track_set_key_value(root, i, hips + Vector3.UP * rise)
		for side in 2:
			var leg: Array = solved[side]
			var v1: Vector3 = leg[3]
			var v2: Vector3 = leg[4]
			var to := v1 + v2 - Vector3.UP * rise
			var axis := v1.cross(v2)
			var wanted := acos(clampf((to.length_squared() - v1.length_squared() - v2.length_squared()) / (2.0 * v1.length() * v2.length()), -1.0, 1.0))
			var knee := Quaternion(axis.normalized(), wanted - v1.angle_to(v2)) if axis.length_squared() > 1e-8 else Quaternion.IDENTITY
			var swing := Quaternion((v1 + knee * v2).normalized(), to.normalized())
			var thigh: Quaternion = swing * (leg[0] as Quaternion)
			var shin: Quaternion = swing * knee * (leg[1] as Quaternion)
			keys[side * 3].append(turn.inverse() * thigh)
			keys[side * 3 + 1].append(thigh.inverse() * shin)
			keys[side * 3 + 2].append(shin.inverse() * (leg[2] as Quaternion))
	for side in 2:
		for part in 3:
			var t: int = legs[side][part]
			while a.track_get_key_count(t):
				a.track_remove_key(t, a.track_get_key_count(t) - 1)
			for i in times.size():
				a.rotation_track_insert_key(t, times[i], (keys[side * 3 + part][i] as Quaternion).normalized())


# ---- seats for a short skirt -------------------------------------------------------------------------------------------

## The library sits like a boy: on a chair with the knees a foot apart, on the ground leaning back on both hands with one knee drawn
## up to the chest. Who wears a short skirt (actor.gd _anim_of) sits with her legs side by side, and in the grass on her heels, with the
## back and the hands of the seat on a chair. [hips (m; NAN leaves the clip's), thigh, shin and foot: degrees round x in her frame]
const SEAT_FROM := "Sitting_Idle"
const SEATS := {"Sit_Close": [NAN, NAN, -87.4, -4.8, 0.0], "Sit_Heels": [0.230, -0.020, -68.0, 88.0, 150.0]}
const SEATED := {"sit": "Sit_Close", "sit_ground": "Sit_Heels"}


static func _side_by_side(from: Animation, seat: Array) -> Animation:
	var a := from.duplicate(true) as Animation
	for t in a.get_track_count():
		if a.track_get_type(t) == Animation.TYPE_POSITION_3D:
			for i in (a.track_get_key_count(t) if is_finite(seat[0]) else 0):
				a.track_set_key_value(t, i, Vector3((a.track_get_key_value(t, i) as Vector3).x, seat[0], seat[1]))
			continue
		var bone := str(a.track_get_path(t).get_concatenated_subnames())
		var part := 0 if bone.ends_with("UpperLeg") else (1 if bone.ends_with("LowerLeg") else (2 if bone.ends_with("Foot") else -1))
		if part < 0 or a.track_get_type(t) != Animation.TYPE_ROTATION_3D:
			continue
		while a.track_get_key_count(t):
			a.track_remove_key(t, a.track_get_key_count(t) - 1)
		a.rotation_track_insert_key(t, 0.0, Quaternion(Vector3.RIGHT, deg_to_rad(seat[2 + part] - (seat[1 + part] if part else 0.0))))
	return a


# ---- how the head is carried -------------------------------------------------------------------------------------------

## Clips in which people look ahead of them, and how far down (degrees) the face may point on the average of the clip. The source
## pokes the neck forward and drops the face by 13-20 degrees: everybody studied the ground, and a listener the speaker's collar.
const CARRIAGE := {"Idle": 2.0, "Idle_No": 2.0, "Yes": 3.0, "Idle_Talking": 2.0, "Idle_FoldArms": 2.0, "Idle_Torch": 2.0, "Explain_A": 2.0, "Explain_B": 2.0,
	"Offer": 4.0, "Listen": 2.0, "Wave": 1.0, "Walk": 3.0, "Walk_Formal": 1.0, "Walk_Carry": 4.0, "Jog_Fwd": 6.0, "Sprint": 8.0}
const ON_NECK := 0.55            # the part of it the neck takes back, the head the rest
const HEAD_CHAIN := ["J_Bip_C_Hips", "J_Bip_C_Spine", "J_Bip_C_Chest", "J_Bip_C_UpperChest", "J_Bip_C_Neck", "J_Bip_C_Head"]


## The turns of neck and head that bring the clip's mean pitch of the face to `down` degrees. The nods in it stay.
static func _raise(src: Animation, mode: String, down: float) -> Dictionary:
	var chain := {}
	for row in _tracks[src]:
		if row[1] in HEAD_CHAIN and src.track_get_type(row[0]) == Animation.TYPE_ROTATION_3D:
			chain[row[1]] = row[0]
	if not (chain.has("J_Bip_C_Neck") and chain.has("J_Bip_C_Head")):
		return {}
	var mean := 0.0
	for i in 17:
		var q := Quaternion.IDENTITY
		for bone: String in HEAD_CHAIN:
			if chain.has(bone):
				var turn := src.rotation_track_interpolate(chain[bone], src.length * i / 16.0)
				q = q * (_heroine_rot(mode, bone, turn) if mode != "" and _corrects(mode, bone) else turn)
		mean += rad_to_deg(asin(clampf(-(q * Vector3.BACK).y, -1.0, 1.0))) / 17.0
	var lift := minf(down - mean, 0.0)
	return {"J_Bip_C_Neck": Quaternion(Vector3.RIGHT, deg_to_rad(lift * ON_NECK)), "J_Bip_C_Head": Quaternion(Vector3.RIGHT, deg_to_rad(lift * (1.0 - ON_NECK)))}


# ---- standing at ease --------------------------------------------------------------------------------------------------

## Clips whose source stands as if braced for a push: feet a pace apart, both knees bent. They take the legs of the library's
## other family of clips instead (feet side by side, knees straightened below), with one knee let go; everything from the waist up stays
## where the clip had it.
const EASY_STAND := ["Idle", "Idle_No", "Yes", "Idle_Talking", "Idle_FoldArms", "Idle_Lantern", "Idle_TalkingPhone", "Idle_Torch", "Interact", "Consume"]
const EASY_FROM := "Explain_A"
const EASY_TURN := 0.55          # how much of the clip's turned hips stays: feet and hips a little aside, the face ahead
const EASY_KNEE := 5.0           # degrees: the free knee
const EASY_WIDE := 2.8           # degrees each leg stands out from the hips, her own excepted: she keeps her feet together


## The tracks an eased stand replaces: [bone, track type] -> [[time, value], …].
static func _easy_stand(src: Animation, heroine: bool) -> Dictionary:
	var out := {}
	var from: Animation = null
	for a: Animation in _src:
		if a.resource_name == EASY_FROM:
			from = a
	if from == null:
		return out
	var hips := -1
	var above := -1                                    # the first bone over the hips the clip turns: it takes back what the hips give up
	var above_bone := ""
	for row in _tracks[src]:
		if src.track_get_type(row[0]) == Animation.TYPE_ROTATION_3D:
			if row[1] == "J_Bip_C_Hips":
				hips = row[0]
			elif row[1] == "J_Bip_C_Spine" or (row[1] == "J_Bip_C_Chest" and above < 0):
				above = row[0]
				above_bone = row[1]
	if hips < 0 or above < 0:
		return out
	var gain := _leg_gain(from)
	for row in _tracks[from]:
		var bone: String = row[1]
		var ty := from.track_get_type(row[0])
		if ty == Animation.TYPE_POSITION_3D:
			out[[bone, ty]] = [[0.0, from.position_track_interpolate(row[0], 0.0) + Vector3.UP * gain]]
		elif bone.ends_with("Leg") or bone.ends_with("Foot") or bone.ends_with("ToeBase"):
			var q := _straight(bone, from.rotation_track_interpolate(row[0], 0.0))
			var let_go := {"J_Bip_L_UpperLeg": -1.0, "J_Bip_L_LowerLeg": 2.0, "J_Bip_L_Foot": 0.9}   # the heel comes up, the toe stays down
			if let_go.has(bone):
				q = q * Quaternion(Vector3.RIGHT, deg_to_rad(EASY_KNEE * float(let_go[bone])))
			out[[bone, ty]] = [[0.0, q]]
	if not heroine:
		for side: String in ["J_Bip_L_", "J_Bip_R_"]:
			var leg := [side + "UpperLeg", Animation.TYPE_ROTATION_3D]
			var shin := [side + "LowerLeg", Animation.TYPE_ROTATION_3D]
			var foot := [side + "Foot", Animation.TYPE_ROTATION_3D]
			if not (out.has(leg) and out.has(shin) and out.has(foot)):
				continue
			var turn := Quaternion(Vector3.BACK, deg_to_rad(EASY_WIDE * (1.0 if side == "J_Bip_L_" else -1.0)))
			var down: Quaternion = out[leg][0][1] * out[shin][0][1]
			out[leg][0][1] = turn * (out[leg][0][1] as Quaternion)
			out[foot][0][1] = down.inverse() * turn.inverse() * down * (out[foot][0][1] as Quaternion)   # the sole stays flat
	var h := []
	var s := []
	for i in 17:
		var at := src.length * i / 16.0
		var was := src.rotation_track_interpolate(hips, at)
		var now := Quaternion(Vector3.UP, was.get_euler().y * EASY_TURN)
		h.append([at, now])
		s.append([at, now.inverse() * was * src.rotation_track_interpolate(above, at)])
	out[["J_Bip_C_Hips", Animation.TYPE_ROTATION_3D]] = h
	out[[above_bone, Animation.TYPE_ROTATION_3D]] = s
	return out


# ---- empty hands ----------------------------------------------------------------------------------------------------

## Clips in which nobody holds a thing although the source closes its fists (whose hands are free, how far they curl): the
## fingers rest there half open, each a little more bent than its neighbour, for the whole clip.
const EMPTY_HANDS := {"Idle": ["LR", 1.0], "Idle_No": ["LR", 1.0], "Yes": ["LR", 1.0], "Walk": ["LR", 1.0], "Walk_Formal": ["LR", 1.0],
	"Jog_Fwd": ["LR", 1.3], "Sprint": ["LR", 1.3], "Interact": ["LR", 0.8], "Sitting_Enter": ["LR", 0.9], "Sitting_Exit": ["LR", 0.9],
	"Jump_Start": ["LR", 0.8], "Jump": ["LR", 0.7], "Jump_Land": ["LR", 0.8], "NinjaJump_Start": ["LR", 0.8], "NinjaJump_Idle": ["LR", 0.7],
	"NinjaJump_Land": ["LR", 0.8], "LayToIdle": ["LR", 0.9], "Idle_Talking": ["L", 0.9], "Sitting_Talking": ["L", 0.9], "Explain_B": ["L", 0.9]}
## bend of the three joints of a resting finger (degrees); the thumb lies along the index
const REST_HAND := {"Index": [20, 28, 14], "Middle": [26, 35, 16], "Ring": [31, 39, 18], "Little": [35, 40, 19]}
const REST_THUMB := [Vector3(0.10, 0.36, -0.15), Vector3(0.09, 0.18, -0.14), Vector3(0.03, 0.13, -0.10)]
static var _FINGER := RegEx.create_from_string("^J_Bip_([LR])_(Thumb|Index|Middle|Ring|Little)([123])$")


static func resting_finger(finger: String, joint: int, right: bool, curl := 1.0) -> Quaternion:
	var q: Quaternion
	if finger == "Thumb":
		q = Quaternion.from_euler(REST_THUMB[joint])
	else:
		var fan: float = {"Index": 0.100, "Middle": 0.012, "Ring": -0.072, "Little": -0.150}[finger] if joint == 0 else 0.0      # the four lie together
		q = Quaternion.from_euler(Vector3(0.0, fan, -deg_to_rad(REST_HAND[finger][joint] * curl)))
	return Quaternion(q.x, -q.y, -q.z, q.w) if right else q


# ---- heroine pose corrections (web src/actors/heroine-motion.js) --------------------------------------------------

static func _mode_of(name: String) -> String:
	if name == "Idle":
		return "idle"
	if name == "Walk" or name == "Walk_Formal":
		return "walk"
	if name == "Jog_Fwd" or name == "Sprint":
		return "run"
	if name == "Jump_Land" or name == "NinjaJump_Land":
		return "land"
	if name in ["Jump_Start", "Jump", "NinjaJump_Start", "NinjaJump_Idle"]:
		return "jump"
	if name.begins_with("Cast_") or name.begins_with("Charm_Throw") or name.begins_with("Spell_Simple_Shoot"):
		return "cast"
	if name == "Broom_Ride" or name == "Broom_Boost":
		return "ride"
	return ""


static var _BONE := RegEx.create_from_string("^J_Bip_([LRC])_(UpperLeg|LowerLeg|Foot|UpperArm|LowerArm|Shoulder|Hand|Chest|UpperChest)$")


static func _corrects(mode: String, bone: String) -> bool:
	var m := _BONE.search(bone)
	return m != null and _pose(mode, m.get_string(2), 1, 0.0, 0.0, 0.0).size() > 0


static func _beyond(a: float, start: float, f: float) -> float:
	return signf(a) * (minf(absf(a), start) + maxf(0.0, absf(a) - start) * f)


static func _pose(mode: String, j: String, side: int, x: float, y: float, z: float) -> Array:
	match mode:
		"jump":
			if j == "UpperLeg": return [_beyond(x - 16, 34, .3), y * .5, _beyond(z, 5, .22)]
			if j == "LowerLeg": return [_beyond(x, 35, .53), y * .3, z * .3]
			if j == "Foot": return [x * .9, y * .72, z * .70]
			if j == "UpperArm": return [x * .90, y * .88, lerpf(z, -side * 74, .82)]
			if j == "Hand": return [x * .75, y * .70, z * .73]
			if j == "Chest" or j == "UpperChest": return [x * .76, y * .88, z * .9]
		"land":
			if j == "Chest" or j == "UpperChest": return [x * .65, y * .85, z * .85]
			if j == "UpperArm": return [x * .90, y * .88, lerpf(z, -side * 70, .5)]
			if j == "Hand": return [x * .75, y * .70, z * .73]
		"ride":
			if j == "UpperLeg": return [x + (11 if side > 0 else 3), y * .90 + 4, z * .90]
			if j == "LowerLeg": return [x + (4 if side > 0 else -8), y * .74, z * .78]
			if j == "Foot": return [x * .74 + 3, y * .68, z * .70]
			if j == "Shoulder": return [x * .85, y * .77, z * .70]
			if j == "Hand": return [x * .76, y * .75, z * .72]
			if j == "Chest" or j == "UpperChest": return [x * .89, y * .84, z * .90]
		"cast":
			if j == "UpperArm": return [x + (13 if side < 0 else 5), y * .95, z + (5 if side < 0 else -4)]
			if j == "Hand": return [x * .81, y * .86, z * .76]
			if j == "Shoulder": return [x * .91, y * .90, z * .84]
			if j == "UpperChest": return [x * .94, y * .94, z * .90]
	if mode == "idle" or mode == "walk" or mode == "run":
		if mode == "run" and j == "LowerLeg": return [_beyond(x, 88, .64), y, z]
		if j == "Chest" or j == "UpperChest": return [x * (.72 if mode == "run" else .76), y * (.72 if mode == "run" else .86), z * .82]
		if j == "Shoulder": return [x * .82, y * .77, z * .78]
		if j == "Hand": return [x * .78, y * .70, z * .68]
		if j == "UpperArm":
			var target := 60.0 if mode == "run" else 66.0
			var strength := .29 if mode == "run" else .16
			return [x * .96, y * .97, lerpf(z, -side * target, strength)]
		if j == "LowerArm": return [x * .96, y * (.93 if mode == "run" else .85), z * .95]
	return []


## One key: in the joint's log-rotation vector (degrees), the same as the web (no Euler flips on rolls).
static func _heroine_rot(mode: String, bone: String, q: Quaternion) -> Quaternion:
	var m := _BONE.search(bone)
	var side := 1 if m.get_string(1) == "L" else (-1 if m.get_string(1) == "R" else 0)
	var j := m.get_string(2)
	var sg := -1.0 if q.w < 0.0 else 1.0
	var x := q.x * sg
	var y := q.y * sg
	var z := q.z * sg
	var w := q.w * sg
	var l := sqrt(x * x + y * y + z * z)
	var th := 2.0 * atan2(l, w)
	var c := th * rad_to_deg(1.0) / l if l > 1e-8 else 2.0 * rad_to_deg(1.0)
	var v := [x * c, y * c, z * c]
	var tgt := _pose(mode, j, side, v[0], v[1], v[2])
	if tgt.is_empty():
		return q
	var fade := clampf((PI - th) / 0.34, 0.0, 1.0)
	var r := Vector3(lerpf(v[0], tgt[0], fade), lerpf(v[1], tgt[1], fade), lerpf(v[2], tgt[2], fade)) * deg_to_rad(1.0)
	var theta := r.length()
	var f := (sin(theta / 2.0) / theta if theta > 1e-8 else 0.5) * sg
	return Quaternion(r.x * f, r.y * f, r.z * f, cos(theta / 2.0) * sg)
