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
		var a := _retarget(src, mask, heroine)
		lib.add_animation(src.resource_name, a)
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
	for row in _tracks[src]:
		if not mask[row[2]]:
			continue
		var t: int = row[0]
		var bone: String = row[1]
		var nt := a.get_track_count()
		src.copy_track(t, a)
		a.track_set_imported(nt, false)
		a.track_set_path(nt, NodePath(".:" + bone))
		if mode != "" and src.track_get_type(t) == Animation.TYPE_ROTATION_3D and _corrects(mode, bone):
			for i in src.track_get_key_count(t):
				a.track_set_key_value(nt, i, _heroine_rot(mode, bone, src.track_get_key_value(t, i)))
	return a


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
