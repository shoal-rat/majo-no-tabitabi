class_name Actor
extends Node3D
## The shared character rig (web src/actors/rig.js): the heroine, NPCs and duelists are Actors.
##
##   var a := Actor.create("char_fran", "res://assets/web/models/journey/fran.glb")
##   a.play("wave")                 # a logical state of the clip table (web clips.js; G.data("actors.clips").CLIPS)
##   a.move(speed_mps, back)        # the locomotion blend (idle / walk / run / sprint at ground speed)
##   a.set_expression("joy", 1.0)   # face morphs: blink blink_l blink_r joy fun angry sorrow surprised a i u e o
##   a.attach(node, "handR", pos, rot)
##
## Blending is Godot's AnimationTree, built in code: a FULL layer (a Transition between the locomotion BlendSpace1D,
## the glide Blend3 and two one-shot slots that alternate so every change cross-fades) and an UPPER layer (two more
## slots) mixed over it by a Blend2 filtered to the spine-and-up bones (web UPPER_BONE), so casts and gestures play over
## whatever the legs do. Hair, sleeves and skirt chains (J_Sec_*) swing on a SpringBoneSimulator3D, in short steps while
## she moves, whatever the frame rate (_step_springs).

## The states the player and the cast need when data/gen is absent (subset of web clips.js; G.data wins).
const FALLBACK_CLIPS := {
	"idle": {"clip": "Idle_Loop", "loop": true, "fade": 0.25},
	"move": {"blend": true, "loop": true, "fade": 0.22},
	"walk": {"clip": "Walk_Loop", "loop": true, "fade": 0.22, "v": 0.83},
	"run": {"clip": "Jog_Fwd_Loop", "loop": true, "fade": 0.2, "v": 4.97},
	"sprint": {"clip": "Sprint_Loop", "loop": true, "fade": 0.2, "v": 7.55},
	"slide": {"clip": "Slide_Loop", "loop": true, "fade": 0.2},
	"jump": {"clip": "Jump_Start", "loop": false, "fade": 0.08, "speed": 1.6, "from": 0.22},
	"air_jump": {"clip": "Jump_Start@air", "loop": false, "fade": 0.1, "speed": 1.5, "from": 0.2},
	"fall": {"clip": "Jump_Loop", "loop": true, "fade": 0.3},
	"glide": {"multi": ["glide_c", "glide_l", "glide_r"], "loop": true, "fade": 0.35},
	"land": {"clip": "Jump_Land", "loop": false, "fade": 0.08, "speed": 1.5, "from": 0.3, "to": 0.75},
	"land_soft": {"clip": "NinjaJump_Land", "loop": false, "fade": 0.1, "speed": 1.25, "from": 0.5, "to": 0.85},
	"land_hard": {"clip": "Land_Hard", "loop": false, "fade": 0.05},
	"climb": {"clip": "ClimbUp_1m", "loop": false, "fade": 0.1},
	"climb_hold": {"clip": "Jump_Loop", "loop": true, "fade": 0.18, "speed": 0.15},
	"swim": {"clip": "Swim_Fwd_Loop", "loop": true, "fade": 0.3, "v": 2.4},
	"swim_idle": {"clip": "Swim_Idle_Loop", "loop": true, "fade": 0.35},
	"sit_broom": {"clip": "Broom_Ride_Loop", "loop": true, "fade": 0.25},
	"broom_boost": {"clip": "Broom_Boost_Loop", "loop": true, "fade": 0.25},
	"broom_mount": {"clip": "Broom_Mount", "loop": false, "fade": 0.08, "speed": 1.15, "next": "sit_broom"},
	"broom_dismount": {"clip": "Broom_Dismount", "loop": false, "fade": 0.08, "speed": 1.2},
	"dodge": {"clip": "Roll", "loop": false, "fade": 0.05, "speed": 1.75, "to": 1.2},
	"hit": {"clip": "Hit_Chest", "loop": false, "fade": 0.05, "layer": "upper"},
	"hit_head": {"clip": "Hit_Head", "loop": false, "fade": 0.05, "layer": "upper"},
	"hit_heavy": {"clip": "Hit_Knockback", "loop": false, "fade": 0.05},
	"death": {"clip": "Death01", "loop": false, "fade": 0.12},
	"revive": {"clip": "LayToIdle", "loop": false, "fade": 0.1},
	"wave": {"clip": "Wave", "loop": false, "fade": 0.2, "layer": "upper"},
	"cast_fire": {"clip": "Cast_Fire", "loop": false, "fade": 0.06, "layer": "upper", "speed": 1.1},
	"kagura": {"clip": "Kagura_Loop", "loop": true, "fade": 0.5},
}
## The web's spring colliders when data/gen is absent (actors.spring COLLIDERS: name, bone a, offset a, bone b, offset b,
## radius) and the colliders each chain kind feels (KIND[kind].cols, bits in this order).
const SPRING_COLLIDERS := [
	["hips", "J_Bip_C_Hips", [0, 0.07, -0.01], "J_Bip_C_Hips", [0, -0.05, -0.01], 0.13],
	["thighL", "J_Bip_L_UpperLeg", [0, 0, 0], "J_Bip_L_LowerLeg", [0, 0, 0], 0.075],
	["thighR", "J_Bip_R_UpperLeg", [0, 0, 0], "J_Bip_R_LowerLeg", [0, 0, 0], 0.075],
	["shinL", "J_Bip_L_LowerLeg", [0, 0, 0], "J_Bip_L_Foot", [0, 0, 0], 0.055],
	["shinR", "J_Bip_R_LowerLeg", [0, 0, 0], "J_Bip_R_Foot", [0, 0, 0], 0.055],
	["chest", "J_Bip_C_Spine", [0, 0.02, -0.005], "J_Bip_C_UpperChest", [0, 0.06, -0.005], 0.11],
	["armL", "J_Bip_L_UpperArm", [0, 0, 0], "J_Bip_L_LowerArm", [0, 0, 0], 0.045],
	["armR", "J_Bip_R_UpperArm", [0, 0, 0], "J_Bip_R_LowerArm", [0, 0, 0], 0.045],
	["head", "J_Bip_C_Head", [0, 0.075, 0.005], "J_Bip_C_Head", [0, 0.04, -0.02], 0.09],
	["neck", "J_Bip_C_Neck", [0, 0, 0], "J_Bip_C_Neck", [0, 0.05, 0], 0.05],
]
const SPRING_COLS := {"hair": 992, "sleeve": 39, "skirt": 31, "tail": 7}
const HAND_R := 0.09      # m: hand collider radius for skirt / coat chains (the cloth hangs ~0.07-0.1 m out from them)
const GAITS := ["idle", "walk", "run", "sprint"]
const FACE := ["blink", "blink_l", "blink_r", "joy", "fun", "angry", "sorrow", "surprised", "a", "i", "u", "e", "o"]
const BONES := {
	"head": "J_Bip_C_Head", "neck": "J_Bip_C_Neck", "chest": "J_Bip_C_Chest", "upperChest": "J_Bip_C_UpperChest",
	"spine": "J_Bip_C_Spine", "hips": "J_Bip_C_Hips", "handR": "J_Bip_R_Hand", "handL": "J_Bip_L_Hand",
	"footR": "J_Bip_R_Foot", "footL": "J_Bip_L_Foot",
}

static var CLIPS: Dictionary = {}

var asset_id := ""
var model: Node3D
var skeleton: Skeleton3D
var tree: AnimationTree
var springs: SpringBoneSimulator3D
var pose: ActorPose            # procedural layer: demeanor + reach IK (actors/actor_pose.gd)
## Hand / foot IK targets (web rig.reach): { "R" | "L" | "FR" | "FL": {w, target: Vector3 world} | null }
var reach: Dictionary:
	get: return pose.reach if pose else {}
## Idle fidgets (web: Idle_Fidget_A / _B after 8–15 s standing still)
var fidgets := false
var _idle_t := 0.0
var _fidget_at := 8.0 + randf() * 7.0
## the full layer's state, the upper layer's state ("" when none)
var current := ""
var upper_state := ""
## a full-body one-shot is playing, and how far through it (0..1)
var busy := false
var progress := 0.0
var blend_w := {"glide_l": 0.0, "glide_r": 0.0}
var leg_yaw := 0.0
var exert := 0.0
var plant := 0.0
var blink_enabled := true
var blink_rate := 1.0

var _face_mesh: MeshInstance3D
var _face_idx: Dictionary = {}
var _face_w: Dictionary = {}
var _face_t: Dictionary = {}
var _face_k: Dictionary = {}
var _blink_t := 2.0
var _blink_ph := -1.0   # seconds since closing began
var _blink_queue := false
var _shut := 0.0         # how far a blink closes the lids this frame (systems/look/cel_head.gd)
const BLINK_END := 0.237
const Reading := preload("res://actors/line_reading.gd")
var _reading: Reading
var _slot := "a"             # the full-layer slot that played last
var _uslot := "ua"
var _full_in := "loco"       # the active input of the full Transition
var _u := 0.0                # upper-layer weight
var _u_target := 0.0
var _u_fade := 0.2
var _loop_state := "idle"    # where the full layer returns after a one-shot
var _one := {"t": 0.0, "dur": 0.0, "next": "", "layer": ""}
var _uone := {"t": 0.0, "dur": 0.0, "next": ""}
var _move_v := 0.0
var _move_back := false
var _anch: Array = []        # [[speed, point]] locomotion anchors (web rig._loco)
var _gait_v := {}
var _swim_v := 2.4
var _ground_k := 1.0
var _hips_k := 1.0
## the springs' kind per setting, their own gravity (set in _springs), and whether a gust is bending them now
var _spring_kind := PackedByteArray()      # 0 hair, 1 sleeve, 2 skirt, 3 tail, 4 the hair in front of the shoulders
var _spring_g := PackedFloat32Array()
var _gusting := false
var _gust_t := 0.0
var air_velocity := Vector3.ZERO
var _relative_wind := Vector3.ZERO

## Spring steps: while somebody moves or turns, the springs take steps of SPRING_STEP s, SPRING_REACH m of root travel and
## SPRING_TURN rad of turn at most, the frame's root motion shared out over them (_step_springs): SPRING_HER a frame at most for
## her, SPRING_OTHERS for anybody else, one beyond SPRING_NEAR m from the camera, none for people nobody sees (_spring_share);
## _spring_from is the skeleton's world transform at the last step
const SPRING_STEP := 1.0 / 120.0
const SPRING_REACH := 0.1
const SPRING_TURN := 0.02
const SPRING_HER := 4
const SPRING_OTHERS := 2
const SPRING_NEAR := 12.0
## Pieces (by the name after the first _) that lie flat on another one. They take shadow and throw none: in the shadow maps
## each of them and its ink cost four draws for nothing anyone sees.
const FLAT := ["accent", "ankle", "book", "edge", "gem", "hairGlint", "hairShade", "hatEdge", "hatRibbon", "hatUnder", "hemWelt",
	"metal", "outsole", "paper", "rose", "roseToe", "sole", "starDust", "stitch"]
var _spring_from := Transform3D.IDENTITY
var _spring_from_ok := false

## The speed the chains feel (m/s): along the ground, falling, rising. The springs keep their tips in the world, so in a
## fall every joint lagged behind the one above it until coat fronts and braids stood on end over her head, and a boost laid
## them out flat. What goes beyond this pushes the chains along (_load_springs) as fast as their drag holds them back.
const AIR_FELT := Vector3(3.6, 1.2, 2.4)
const DRAG := [0.45, 0.45, 0.6, 0.45, 0.45]      # of a chain by its kind: hair, sleeve, skirt, tail, front hair
## The plait and the lock before her shoulders (kind 4) lie on her chest, in its lee: this share of the way she goes does not
## reach them. Out in the wind they swung through the sleeve and came out of the hair behind her like thorns.
const LEE := 0.7
## what holds them there: a bar before the shoulders (UpperChest, half its length, radius), felt by these two alone
const BREAST := [Vector3(0.0, 0.044, 0.02), 0.10, 0.05]
var _gust := Vector3.ZERO
var _borne := false                        # this figure's chains are carried along like that
var _held := 0.0

## web spring.js: the air a chain feels (air x wk) against its own weight (grav x 9.8 m/s²), carried over to the
## client's spring gravity: m/s of wind -> gravity units here. Skirt: the wind's lift x .25 (airV).
const GUST_AIR := [0.0251, 0.0138, 0.0079, 0.0574, 0.0100]


func reset_air() -> void:
	air_velocity = Vector3.ZERO
	_relative_wind = Vector3.ZERO
	_spring_from_ok = false
	if lap:
		lap.reset()
	if springs:
		springs.reset()


static func clips() -> Dictionary:
	if CLIPS.is_empty():
		var d = G.data("actors.clips", {})
		var c = d.get("CLIPS") if d is Dictionary else null
		CLIPS = c if c is Dictionary and c.size() > 0 else FALLBACK_CLIPS
	return CLIPS


const Clearance := preload("res://actors/clearance.gd")
const GarmentFit := preload("res://actors/garment_fit.gd")
const Folds := preload("res://actors/cloth_folds.gd")
const Lap := preload("res://actors/lap_drape.gd")
const DrawSkin := preload("res://actors/draw_skin.gd")


## The lighting baker needs the exact mesh order and cut of the cloth
## that will be handed to Look before dressing the moving skeleton.
static func fit_rest_mesh(m: Node3D, id: String, hair := "") -> void:
	preload("res://actors/rest_fit.gd").apply(m, id, G.quality.get("name") != "low")
	preload("res://actors/groom.gd").comb(m, id, hair)
	preload("res://actors/costume_detail.gd").tailor(m, id)


## hair: a style of the person's own in place of the model's (actors/groom.gd OWN)
static func create(id: String, path: String, hair := "") -> Actor:
	if not ResourceLoader.exists(path):
		return null
	var a := Actor.new()
	a.asset_id = id
	a.name = "actor_" + id
	var m := (load(path) as PackedScene).instantiate()
	# the look's cel + ink outline: the imported materials take no ambient (the environment's own is black, the look
	# carries the web ambient in its shaders), so an unconverted rig went black against the sun. Look.apply skips
	# materials that are already cel, so callers that apply it again (foe_body) change nothing.
	fit_rest_mesh(m, id, hair)
	Look.apply(m, id, {"character": true})
	# the manifest's per-model scale (web core/assets.js: gltf.scene.scale.setScalar(info.scale)): Fran 1.095, the
	# exam witch 1.057, Elaina's father 1.148 and mother 1.064, the innkeeper 1.045, Saya 0.978
	var row = Look.manifest().get(id)
	var s := float(row.get("scale", 1.0)) if row is Dictionary else 1.0
	if s > 0.0 and not is_equal_approx(s, 1.0):
		m.scale = Vector3.ONE * s
	a._build(m)
	preload("res://actors/costume_detail.gd").dress(a.skeleton, id)
	var skirt: MeshInstance3D
	if id in ["char_elaina", "char_elaina_apprentice", "char_elaina_swim_a"]:
		var summer := id == "char_elaina_swim_a"
		skirt = a.skeleton.get_node_or_null("akari_skirt" if summer else "traveller_skirt")
		if skirt:
			a.lap = Lap.new()
			a.lap.install(a.skeleton, skirt, summer)
			if id == "char_elaina":
				a.lap.over(a.skeleton)
	var trim: MeshInstance3D
	if id in ["char_elaina_father", "char_elaina_mother", "char_innkeeper"]:
		trim = preload("res://actors/household_details.gd").family(a.skeleton, id)
	else:
		trim = preload("res://actors/needlework.gd").sew(a.skeleton, id)
	if trim and trim.mesh.get_blend_shape_count() >= 2 and trim.mesh.get_blend_shape_name(1) == &"wallFold":
		a._climb_panels.append(trim)
	if skirt:
		if trim:
			trim.skin = skirt.skin
		for part in [skirt, a.skeleton.get_node_or_null("akari_beach_shirt"), trim]:
			if part is MeshInstance3D:
				var slot: int = part.find_blend_shape_by_name(GarmentFit.TUCK)
				if slot >= 0:
					a._seat_panels.append(part)
					a._seat_keys.append(slot)
	return a


## Call once on the finished player / resident before attaching the model.
func use_pose_palette() -> void:
	if MvDrawParam.local:
		DrawSkin.install(skeleton, Look.shader("outline"), [Look.shader("cel"), Look._cel_double(), Look._cel_strands()])


var lap: Lap
var _seat_panels: Array[MeshInstance3D] = []
var _seat_keys := PackedInt32Array()


func seated_fold(weight: float) -> void:
	if _seat_panels.is_empty():
		return
	var f := smoothstep(0.01, 0.78, weight) * (1.0 - smoothstep(0.0, 1.0, _fold))
	if is_equal_approx(lap.weight, f):
		return
	lap.weight = f
	for j in _seat_panels.size():
		DrawSkin.morph(_seat_panels[j], _seat_keys[j], f)


func has(state: String) -> bool:
	return clips().has(state) and (clips()[state].get("blend", false) or clips()[state].has("multi") or _anim_of(state) != "")


func def_of(state: String) -> Dictionary:
	return clips().get(state, {})


func _anim_of(state: String) -> String:
	var d: Dictionary = clips().get(state, {})
	var c: String = d.get("clip", "")
	if c == "":
		return ""
	var n := ClipLib.anim_name(c)
	if asset_id == "char_saya":                                    # in a short skirt
		n = ClipLib.SEATED.get(state, n)
	return n if tree and tree.has_animation(n) else ""


# ---- build --------------------------------------------------------------------------------------------------------

func _build(m: Node3D) -> void:
	model = m
	add_child(m)
	skeleton = m.find_child("Skeleton3D", true, false)
	if skeleton == null:
		return
	_hips_k = ClipLib.hips_height(asset_id) / ClipLib.LIB_HIPS
	var meshes := m.find_children("*", "MeshInstance3D", true, false)
	for mi in meshes:
		var mm := mi as MeshInstance3D
		if mm.mesh and mm.mesh.get_blend_shape_count() >= 5 and _face_mesh == null:
			_face_mesh = mm
			for i in mm.mesh.get_blend_shape_count():
				_face_idx[str(mm.mesh.get_blend_shape_name(i))] = i
		var piece := str(mm.name).get_slice("_", 1)
		var flat := (piece in FLAT and not mm.name in [&"mother_metal", &"innkeeper_metal"]) or mm.name == &"father_collar"    # their metal is a shawl
		flat = flat or (mm.name == &"traveller_blouse" and asset_id == "char_elaina")      # the shirt under her coat
		mm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if flat else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	for f in FACE:
		_face_w[f] = 0.0
		_face_t[f] = 0.0
		_face_k[f] = 8.0
	# Cast members often appear on the same frame. Give each part a
	# stable starting phase without advancing the world's random stream.
	_blink_t = 1.22 + 2.91 * float(absi(asset_id.hash()) % 251) / 251.0
	var cut := Clearance.find(asset_id, skeleton, meshes, ActorPose.ENV_NB * ActorPose.ENV_NS)
	_drape_long_cloth(cut)
	for mi in _cloth_mis:
		if mi.mesh.get_blend_shape_count() == 2 and mi.mesh.get_blend_shape_name(1) == &"wallFold":
			_climb_panels.append(mi)
	tree = AnimationTree.new()
	tree.name = "AnimationTree"
	m.add_child(tree)
	ClipLib.attach(asset_id, skeleton, tree, clips())
	tree.tree_root = _graph()
	tree.active = true
	pose = ActorPose.new()
	pose.name = "pose"
	pose.hat = cut.hat if cut else _hat_brim()
	skeleton.add_child(pose)
	if cut:
		pose.body_env = cut.reach
		pose.body_rest = cut.rest
		pose.arm_r = cut.arm
		pose.cuff_r = cut.cuff
	else:
		_hand_envelope()
	if not asset_id.contains("_swim_"):
		pose.panels = preload("res://actors/panel_hang.gd").new()
		pose.panels.bind(skeleton)
		pose.panels.open = asset_id == "char_elaina"
		pose.panels.long = asset_id in ["char_fran", "char_exam_witch", "char_elaina_mother", "char_innkeeper"]
	_springs()
	for g in GAITS:
		_gait_v[g] = float(clips().get(g, {}).get("v", 0.0)) * _hips_k
	_swim_v = float(clips().get("swim", {}).get("v", 2.4)) * _hips_k
	var vw: float = _gait_v.walk
	var vr: float = _gait_v.run
	var vs: float = _gait_v.sprint
	_anch = [[0.0, "idle"], [0.55 * vw, "walk"], [1.35 * vw, "walk"], [maxf(0.75 * vr, 1.4 * vw), "run"], [1.05 * vr, "run"], [maxf(vs, 1.1 * vr), "sprint"]]
	_build_blend_space()
	play("idle", {"fade": 0.0})


func _slot_node() -> AnimationNodeBlendTree:
	return null


func _graph() -> AnimationNodeBlendTree:
	var bt := AnimationNodeBlendTree.new()
	var loco := AnimationNodeBlendSpace1D.new()
	loco.sync = true
	bt.add_node("loco", loco, Vector2(0, 0))
	var lts := AnimationNodeTimeScale.new()
	bt.add_node("loco_ts", lts)
	bt.connect_node("loco_ts", 0, "loco")
	var glide := AnimationNodeBlend3.new()
	glide.sync = true
	bt.add_node("glide", glide)
	for p in [["glide_l", "Glide_Bank_L", 0], ["glide_c", "Glide", 1], ["glide_r", "Glide_Bank_R", 2]]:
		var an := AnimationNodeAnimation.new()
		an.animation = p[1]
		bt.add_node(p[0], an)
		bt.connect_node("glide", p[2], p[0])
	for s in ["a", "b", "ua", "ub"]:
		var an := AnimationNodeAnimation.new()
		bt.add_node(s, an)
		var ts := AnimationNodeTimeScale.new()
		bt.add_node(s + "_ts", ts)
		bt.connect_node(s + "_ts", 0, s)
	var full := AnimationNodeTransition.new()
	for i in ["loco", "glide", "a", "b"]:
		full.add_input(i)
	full.set_input_reset(2, true)
	full.set_input_reset(3, true)
	full.xfade_time = 0.2
	bt.add_node("full", full)
	bt.connect_node("full", 0, "loco_ts")
	bt.connect_node("full", 1, "glide")
	bt.connect_node("full", 2, "a_ts")
	bt.connect_node("full", 3, "b_ts")
	var up := AnimationNodeTransition.new()
	up.add_input("ua")
	up.add_input("ub")
	up.set_input_reset(0, true)
	up.set_input_reset(1, true)
	up.xfade_time = 0.1
	bt.add_node("upper", up)
	bt.connect_node("upper", 0, "ua_ts")
	bt.connect_node("upper", 1, "ub_ts")
	var mix := AnimationNodeBlend2.new()
	mix.filter_enabled = true
	for i in skeleton.get_bone_count():
		var bn := skeleton.get_bone_name(i)
		if ClipLib.UPPER.search(bn) != null:
			mix.set_filter_path(NodePath(".:" + bn), true)
	bt.add_node("mix", mix)
	bt.connect_node("mix", 0, "full")
	bt.connect_node("mix", 1, "upper")
	bt.connect_node("output", 0, "mix")
	return bt


func _build_blend_space() -> void:
	var bt := tree.tree_root as AnimationNodeBlendTree
	var loco := bt.get_node("loco") as AnimationNodeBlendSpace1D
	loco.min_space = 0.0
	loco.max_space = maxf(10.0, (_anch[_anch.size() - 1][0] as float) + 1.0)
	for i in _anch.size():
		var an := AnimationNodeAnimation.new()
		an.animation = _anim_of(_anch[i][1])
		loco.add_blend_point(an, _anch[i][0], -1, StringName("p%d" % i))


## The cloth chains that hang from the hips and legs (J_Sec_*_01 roots of Hakama / Skirt / Robe / SashTail), each as
## its bones root first. SeatLift walks them; _drape_long_cloth re-skins cloth onto the Hakama / Skirt / Robe ones.
static func cloth_chains(sk: Skeleton3D, tails := true) -> Array[PackedInt32Array]:
	var out: Array[PackedInt32Array] = []
	for i in sk.get_bone_count():
		var bn := sk.get_bone_name(i)
		if not (bn.begins_with("J_Sec_") and bn.ends_with("_01")):
			continue
		if not (bn.find("Hakama") >= 0 or bn.find("Skirt") >= 0 or bn.find("Robe") >= 0 or (tails and bn.find("SashTail") >= 0)):
			continue
		var ids := PackedInt32Array([i])
		var b := i
		while true:
			var nx := -1
			for c in sk.get_bone_children(b):
				if sk.get_bone_name(c).begins_with("J_Sec_"):
					nx = c
					break
			if nx < 0:
				break
			ids.append(nx)
			b = nx
		out.append(ids)
	return out


## Cloth skinning, once per mesh (cached across actors), for meshes on the cloth chains:
## - Long garments the source rig weights to the hips alone (the heroine's overcoat, its lining and its hem band,
##   0.28 … 0.99 m) are a rigid shell: they cannot drape, so the broom and her legs came through them. They are skinned
##   onto the skirt chains instead, by angle round the hips (between the two nearest chains) and by height, so the
##   springs swing them like the skirt under them and SeatLift keeps them over the broom. The cast's coats, skirts and
##   aprons (Folds.hangs) hang on the chains the same way with the share their hips and thighs carried.
## - Skirts and coats already on the chains keep each vertex's share per chain, but the share is spread along the
##   chain by height (a hat per bone centred on its segment, so each joint is shared half and half). The source weights
##   put a short skirt's hem, 10 cm above the second joint, mostly on the second bone, so any bend at that joint swung
##   the hem the wrong way round the joint, into her legs or the broom.
## The face and meshes off the chains are untouched; blend shapes are carried over.
const CLOTH_SKIN := &"cloth_skin"   # meta on the source mesh: its re-skinned ArrayMesh, or false (leave it)
var _cloth_mis: Array[MeshInstance3D] = []   # her skirt / coat meshes (re-skinned onto the cloth chains)

func _drape_long_cloth(cut: Dictionary = {}) -> void:
	if cut and cut.panels.is_empty():
		return
	var hips := skeleton.find_bone("J_Bip_C_Hips")
	if hips < 0:
		return
	var hp := skeleton.get_bone_global_rest(hips).origin
	var spine := skeleton.find_bone("J_Bip_C_Spine")
	var chest := skeleton.find_bone("J_Bip_C_Chest")
	var thighs := [skeleton.find_bone("J_Bip_L_UpperLeg"), skeleton.find_bone("J_Bip_R_UpperLeg")]
	var chains: Array = []
	for ids in cloth_chains(skeleton, false):
		if ids.size() < 2:
			continue
		var r := skeleton.get_bone_global_rest(ids[0]).origin - hp
		var ys := PackedFloat32Array()
		for b in ids:
			ys.append(skeleton.get_bone_global_rest(b).origin.y)
		chains.append({"a": atan2(r.x, r.z), "ids": ids, "ys": ys})
	if chains.size() < 2:
		return
	chains.sort_custom(func(p, q): return p.a < q.a)
	var of := {}   # chain bone -> chain index
	for c in chains.size():
		for b in (chains[c].ids as PackedInt32Array):
			of[b] = c
	for mi in model.find_children("*", "MeshInstance3D", true, false):
		var mm := mi as MeshInstance3D
		if mm.skin == null or mm.mesh == null or not (mm.mesh is ArrayMesh) or mm == _face_mesh:
			continue
		if cut and not cut.panels.has(str(mm.name)):
			continue
		if mm.mesh.has_meta(CLOTH_SKIN):
			if mm.mesh.get_meta(CLOTH_SKIN) is ArrayMesh:
				mm.mesh = mm.mesh.get_meta(CLOTH_SKIN)
				_cloth_mis.append(mm)
			continue
		var bind := {}   # bone -> bind index
		var bone_of := PackedInt32Array()   # bind index -> bone
		for k in mm.skin.get_bind_count():
			var nm := mm.skin.get_bind_name(k)
			var b := skeleton.find_bone(nm) if nm != "" else mm.skin.get_bind_bone(k)
			bind[b] = k
			bone_of.append(b)
		var full := chains.size() >= 6 and mm.mesh.get_aabb().position.y < hp.y - 0.10
		var long := full and mm.mesh.get_aabb().position.y < hp.y - 0.35 and _hips_only(mm, hips)
		var cast := full and Folds.hangs(mm.name)
		var out: ArrayMesh = null
		if cut or long or cast or _on_chains(mm, of, bone_of):
			out = ArrayMesh.new()
			for k in mm.mesh.get_blend_shape_count():
				out.add_blend_shape(mm.mesh.get_blend_shape_name(k))
			out.blend_shape_mode = (mm.mesh as ArrayMesh).blend_shape_mode
			var panel := mm.name in [&"elaina_overcoat", &"elaina_turnback", &"elaina_hemWelt"] and \
					out.blend_shape_mode == Mesh.BLEND_SHAPE_MODE_NORMALIZED and out.get_blend_shape_count() == 1
			if panel:
				out.add_blend_shape("wallFold")
			for s in mm.mesh.get_surface_count():
				var arr := mm.mesh.surface_get_arrays(s)
				var V: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
				if panel and mm.name == &"elaina_turnback":
					V = GarmentFit.coat_reference(skeleton, arr)
				var SB: PackedInt32Array = arr[Mesh.ARRAY_BONES]
				var SW: PackedFloat32Array = arr[Mesh.ARRAY_WEIGHTS]
				var per := SB.size() / maxi(1, V.size())
				var B := PackedInt32Array()
				var W := PackedFloat32Array()
				B.resize(V.size() * 4)
				W.resize(V.size() * 4)
				for i in V.size():
					var acc := {}
					if long:
						_hang(chains, V[i], hp, 1.0, hips, acc)
					elif cast:
						# what the hips and thighs carried hangs on the chains; belts, bodices and boots stay where they are
						var legs := 0.0
						for j in per:
							var b := bone_of[SB[i * per + j]]
							if b == hips or thighs.has(b):
								legs += SW[i * per + j]
							elif SW[i * per + j] > 0.0:
								acc[b] = acc.get(b, 0.0) + SW[i * per + j]
						_hang(chains, V[i], hp, legs, hips, acc)
					else:
						var share := {}
						for j in per:
							var wt := SW[i * per + j]
							if wt <= 0.0:
								continue
							var b := bone_of[SB[i * per + j]]
							if of.has(b):
								share[of[b]] = share.get(of[b], 0.0) + wt
							else:
								acc[b] = acc.get(b, 0.0) + wt
						for c in share:
							_chain_weights(chains[c], V[i].y, share[c], -1, acc)
					# The pleats and the sewn waistband were following different bones.
					# Blend up to the same spine/chest split as the band's own upper loops.
					if mm.name == &"traveller_skirt" and s == 1 and V[i].y > 0.86 and spine >= 0 and chest >= 0:
						var sew := smoothstep(0.86, 0.981, V[i].y)
						var top := sew * clampf((V[i].y - 0.98) * 7.0, 0.0, 0.21)
						for bone in acc:
							acc[bone] *= 1.0 - sew
						acc[spine] = acc.get(spine, 0.0) + sew - top
						acc[chest] = acc.get(chest, 0.0) + top
					var keys := acc.keys()
					keys.sort_custom(func(p, q): return acc[p] > acc[q])
					var tot := 0.0
					for j in mini(4, keys.size()):
						if bind.has(keys[j]):
							tot += acc[keys[j]]
					for j in 4:
						var ok := j < keys.size() and bind.has(keys[j])
						B[i * 4 + j] = bind[keys[j]] if ok else 0
						W[i * 4 + j] = acc[keys[j]] / tot if ok and tot > 0.0 else 0.0
				arr[Mesh.ARRAY_BONES] = B
				arr[Mesh.ARRAY_WEIGHTS] = W
				if mm.name == &"traveller_skirt" and s == 2:
					GarmentFit.underskirt(out.surface_get_arrays(1), arr)
				var morphs: Array[Array] = []
				if mm.mesh.get_blend_shape_count():
					morphs = mm.mesh.surface_get_blend_shape_arrays(s)
				if panel:
					morphs.append(_climb_fold(arr))
				out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr, morphs)
				out.surface_set_material(s, mm.mesh.surface_get_material(s))
				out.surface_set_name(s, (mm.mesh as ArrayMesh).surface_get_name(s))
		mm.mesh.set_meta(CLOTH_SKIN, out if out != null else false)
		if out != null:
			mm.mesh = out
			_cloth_mis.append(mm)


## Gather the three sides of the travelling coat together for wall work. The original
## riding key remains at index zero. The fold has no effect on walking or flight.
var _climb_panels: Array[MeshInstance3D] = []
var _fold := 0.0


static func _climb_fold(arr: Array) -> Array:
	var shape := []
	shape.resize(Mesh.ARRAY_MAX)
	var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX].duplicate()
	var n: PackedVector3Array = arr[Mesh.ARRAY_NORMAL].duplicate()
	var t: PackedFloat32Array = arr[Mesh.ARRAY_TANGENT].duplicate()
	for j in v.size():
		var p := v[j]
		var u := clampf((0.916 - p.y) / 0.635, 0.0, 1.0)
		var k := u * u * (3.0 - 2.0 * u)
		if k <= 0.0:
			continue
		var delta := Vector3(-0.32 * p.x, 0.152, -0.13 * p.z)
		var col_y := Vector3.UP - delta * (6.0 * u * (1.0 - u) / 0.635)
		var jac := Basis(Vector3.RIGHT * (1.0 - 0.32 * k), col_y, Vector3.BACK * (1.0 - 0.13 * k))
		v[j] = p + delta * k
		n[j] = (jac.inverse().transposed() * n[j]).normalized()
		var tangent := jac * Vector3(t[4 * j], t[4 * j + 1], t[4 * j + 2])
		tangent = tangent.slide(n[j]).normalized()
		for axis in 3:
			t[4 * j + axis] = tangent[axis]
	shape[Mesh.ARRAY_VERTEX] = v
	shape[Mesh.ARRAY_NORMAL] = n
	shape[Mesh.ARRAY_TANGENT] = t
	return shape


func _gather(dt: float) -> void:
	var to := 0.0
	if pose and pose.climbing:
		to = 1.0 - smoothstep(0.36, 0.88, pose.climbing._mantle)
	if is_equal_approx(to, _fold):
		return
	_fold = move_toward(_fold, to, dt * 5.8)
	var w := smoothstep(0.0, 1.0, _fold)
	for mi in _climb_panels:
		DrawSkin.morph(mi, 1, w)


## What a hand rests on, for ActorPose (hands off the body): the body and clothes round the torso and hips at rest
## (everything but the arms and the hair) as the largest horizontal distance from the hips' vertical axis per height band
## and sector (ActorPose.ENV_*), each cell widened to its neighbours so one lookup covers a hand between two cells.
## Also the sleeves' radii round the upper arm and the forearm (ActorPose.arm_r) and at the cuff (ActorPose.cuff_r), for a
## hand laid on the other arm.
## One pass over the vertices per mesh, kept on the mesh (shared by every actor of the model).
const HAND_SWAY := Vector2(0.45, 0.06)    # spring cloth's swing off its rest place: share of the distance from its root, most
const HAND_SWAY_HELD := 0.35              # the share of it kept for hands at rest or held together (ActorPose.body_rest): the chains
                                          # give way to the hand colliders, but a gust still swings a chain's top segment
                                          # (its root bone, which no collider holds) toward the hands

func _hand_envelope() -> void:
	var hips := skeleton.find_bone("J_Bip_C_Hips")
	if hips < 0 or pose == null:
		return
	var n := ActorPose.ENV_NB * ActorPose.ENV_NS
	var env := PackedFloat32Array()
	env.resize(n)
	var env0 := PackedFloat32Array()
	env0.resize(n)
	var arm := Vector3.ZERO
	var hp := skeleton.get_bone_global_rest(hips).origin
	for mi in model.find_children("*", "MeshInstance3D", true, false):
		var mm := mi as MeshInstance3D
		if mm.mesh == null or mm.skin == null or str(mm.name).to_lower().contains("hair"):
			continue
		if not mm.mesh.has_meta(&"hand_env0"):
			_hand_env_of(mm, hp)
		var e: PackedFloat32Array = mm.mesh.get_meta(&"hand_env")
		var e0: PackedFloat32Array = mm.mesh.get_meta(&"hand_env0")
		for i in n:
			env[i] = maxf(env[i], e[i])
			env0[i] = maxf(env0[i], e0[i])
		var ar: Vector3 = mm.mesh.get_meta(&"arm_r")
		arm = Vector3(maxf(arm.x, ar.x), maxf(arm.y, ar.y), maxf(arm.z, ar.z))
	pose.body_env = _env_widened(env, 1)
	pose.body_rest = _env_widened(env0, 0)   # up and down only: hands together lie in a coat's front opening
	if arm.x > 0.0:
		pose.arm_r = Vector2(clampf(arm.x, 0.035, 0.12), clampf(arm.y, 0.03, 0.12))
		pose.cuff_r = maxf(pose.arm_r.y * ActorPose.CUFF, minf(arm.z, 0.2))


## Each envelope cell widened to its neighbours: a band up and down, and `side` sectors either side.
static func _env_widened(env: PackedFloat32Array, side: int) -> PackedFloat32Array:
	var ns := ActorPose.ENV_NS
	var out := PackedFloat32Array()
	out.resize(env.size())
	for b in ActorPose.ENV_NB:
		for c in ns:
			var r := 0.0
			for db in range(maxi(0, b - 1), mini(ActorPose.ENV_NB, b + 2)):
				for dc in range(-side, side + 1):
					r = maxf(r, env[db * ns + (c + dc + ns) % ns])
			out[b * ns + c] = r
	return out


## One mesh's share of _hand_envelope: vertices carried mostly by an arm (sleeves) or the hair are left out of the
## envelope; arm vertices give the sleeve radii instead (the middle 70 % of each arm segment, and the forearm's last 15 %
## for the cuff, both arms, at rest).
## Cloth on spring chains (skirt, coat tails) swings off its rest place as she moves: its vertices count HAND_SWAY of
## their distance from the chain's root further out.
func _hand_env_of(mm: MeshInstance3D, hp: Vector3) -> void:
	var n := ActorPose.ENV_NB * ActorPose.ENV_NS
	var e := PackedFloat32Array()
	e.resize(n)
	var e0 := PackedFloat32Array()            # the same with less of the swing (HAND_SWAY_HELD)
	e0.resize(n)
	var arm := Vector3.ZERO                   # sleeve radii: upper arm, forearm, cuff
	var sk: Skin = mm.skin
	var kind := PackedByteArray()          # per skin bind: 0 body, 1 upper arm, 2 forearm and hand, 3 hair, 4 spring cloth
	kind.resize(sk.get_bind_count())
	var root := PackedVector3Array()       # per spring cloth bind: its chain's root joint at rest
	root.resize(sk.get_bind_count())
	for i in sk.get_bind_count():
		var nm := sk.get_bind_name(i)
		if nm == "" and sk.get_bind_bone(i) >= 0:
			nm = skeleton.get_bone_name(sk.get_bind_bone(i))
		if nm.contains("UpperArm") or (nm.begins_with("J_Sec_") and nm.contains("Sleeve")):
			kind[i] = 1
		elif nm.contains("LowerArm") or nm.contains("Hand") or nm.contains("Thumb") or nm.contains("Index") \
				or nm.contains("Middle") or nm.contains("Ring") or nm.contains("Little"):
			kind[i] = 2
		elif nm.contains("Hair"):
			kind[i] = 3
		elif nm.begins_with("J_Sec_"):
			var b := skeleton.find_bone(nm)
			if b >= 0:
				kind[i] = 4
				while skeleton.get_bone_parent(b) >= 0 and skeleton.get_bone_name(skeleton.get_bone_parent(b)).begins_with("J_Sec_"):
					b = skeleton.get_bone_parent(b)
				root[i] = skeleton.get_bone_global_rest(b).origin
	var seg := []                          # [a, b] of the upper arms and the forearms at rest, both sides
	for side in ["L", "R"]:
		var u := skeleton.find_bone("J_Bip_%s_UpperArm" % side)
		var l := skeleton.find_bone("J_Bip_%s_LowerArm" % side)
		var h := skeleton.find_bone("J_Bip_%s_Hand" % side)
		if u >= 0 and l >= 0 and h >= 0:
			seg.append([skeleton.get_bone_global_rest(u).origin, skeleton.get_bone_global_rest(l).origin, 0])
			seg.append([skeleton.get_bone_global_rest(l).origin, skeleton.get_bone_global_rest(h).origin, 1])
	var coarse := mm.name == &"traveller_coat" and (mm.mesh as ArrayMesh).surface_get_array_len(0) < 1500
	for s in mm.mesh.get_surface_count():
		var arr := mm.mesh.surface_get_arrays(s)
		var V: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var B = arr[Mesh.ARRAY_BONES]
		var W = arr[Mesh.ARRAY_WEIGHTS]
		if B == null or W == null or V.is_empty():
			continue
		var per: int = (B as PackedInt32Array).size() / V.size()
		for i in V.size():
			var w_arm := 0.0
			var w_hair := 0.0
			var sway := 0.0
			var w_sway := 0.0
			for k in per:
				var bi: int = B[i * per + k]
				if bi < kind.size() and kind[bi] != 0:
					if kind[bi] == 3:
						w_hair += W[i * per + k]
					elif kind[bi] == 4:
						if W[i * per + k] > w_sway:
							w_sway = W[i * per + k]
							sway = minf(HAND_SWAY.y, HAND_SWAY.x * V[i].distance_to(root[bi]))
					else:
						w_arm += W[i * per + k]
			var v := V[i]
			if w_arm > 0.5:
				for sg in seg:
					var a: Vector3 = sg[0]
					var ab: Vector3 = sg[1] - a
					var t := (v - a).dot(ab) / maxf(1e-6, ab.length_squared())
					var r := v.distance_to(a + ab * t)
					if t > 0.15 and t < 0.85 and r < 0.2:
						if sg[2] == 0:
							arm.x = maxf(arm.x, r)
						else:
							arm.y = maxf(arm.y, r)
					elif sg[2] == 1 and t >= 0.85 and t <= 1.0 and r < 0.2:   # the cuff: the forearm's last 15 %
						arm.z = maxf(arm.z, r)
				continue
			if w_hair > 0.5:
				continue
			var c := ActorPose.env_index(v - hp)
			if c >= 0:
				var rr := Vector2(v.x - hp.x, v.z - hp.z).length()
				# The coarse cut of the low tier has too few rows to show how far the jacket stands out between them: reserve its
				# depth. Leave the opening for clasped hands and the other rigs alone.
				if coarse:
					rr += 0.013 * smoothstep(0.09, 0.17, absf(v.x)) * (1.0 - smoothstep(0.87, 0.99, v.y))
				e[c] = maxf(e[c], rr + sway)
				e0[c] = maxf(e0[c], rr + sway * HAND_SWAY_HELD)
	mm.mesh.set_meta(&"hand_env", e)
	mm.mesh.set_meta(&"hand_env0", e0)
	mm.mesh.set_meta(&"arm_r", arm)


## Her hat's brim for ActorPose (hands and wand kept out of it): Vector2(radius, height of the brim's rim above the
## head bone), at rest; zero without a hat. Kept on the mesh.
func _hat_brim() -> Vector2:
	var head := skeleton.find_bone("J_Bip_C_Head")
	if head < 0:
		return Vector2.ZERO
	var hp := skeleton.get_bone_global_rest(head).origin
	for mi in model.find_children("*", "MeshInstance3D", true, false):
		var mm := mi as MeshInstance3D
		if mm.mesh == null or not str(mm.name).to_lower().contains("hat"):
			continue
		if mm.mesh.has_meta(&"brim"):
			return mm.mesh.get_meta(&"brim")
		var r := 0.0
		var V: Array[PackedVector3Array] = []
		for s in mm.mesh.get_surface_count():
			V.append(mm.mesh.surface_get_arrays(s)[Mesh.ARRAY_VERTEX])
			for v in V[s]:
				r = maxf(r, Vector2(v.x - hp.x, v.z - hp.z).length())
		var y := 0.0
		var n := 0
		for vs in V:
			for v in vs:
				if Vector2(v.x - hp.x, v.z - hp.z).length() > 0.85 * r:
					y += v.y - hp.y
					n += 1
		var b := Vector2(r, y / maxi(n, 1))
		mm.mesh.set_meta(&"brim", b)
		return b
	return Vector2.ZERO


func _hips_only(mm: MeshInstance3D, hips: int) -> bool:
	for s in mm.mesh.get_surface_count():
		var arr := mm.mesh.surface_get_arrays(s)
		var B = arr[Mesh.ARRAY_BONES]
		var W = arr[Mesh.ARRAY_WEIGHTS]
		if B == null or (B as PackedInt32Array).is_empty():
			return false
		for i in (B as PackedInt32Array).size():
			if W[i] > 0.01:
				var nm := mm.skin.get_bind_name(B[i])
				if (skeleton.find_bone(nm) if nm != "" else mm.skin.get_bind_bone(B[i])) != hips:
					return false
	return true


## Does any vertex of the mesh hang on a cloth chain bone past its root?
static func _on_chains(mm: MeshInstance3D, of: Dictionary, bone_of: PackedInt32Array) -> bool:
	for s in mm.mesh.get_surface_count():
		var arr := mm.mesh.surface_get_arrays(s)
		var B = arr[Mesh.ARRAY_BONES]
		var W = arr[Mesh.ARRAY_WEIGHTS]
		if B == null or (B as PackedInt32Array).is_empty():
			continue
		for i in (B as PackedInt32Array).size():
			if W[i] > 0.05 and of.has(bone_of[B[i]]):
				return true
	return false


## A point's share w between the two chains it hangs between, by its angle round the hips.
static func _hang(chains: Array, v: Vector3, hp: Vector3, w: float, hips: int, acc: Dictionary) -> void:
	var a := atan2(v.x - hp.x, v.z - hp.z)
	var n := chains.size()
	var k1 := n - 1
	for c in n:
		if chains[c].a <= a:
			k1 = c
	var k2 := (k1 + 1) % n
	var span := wrapf(chains[k2].a - chains[k1].a, 0.0, TAU)
	var f := clampf(wrapf(a - chains[k1].a, 0.0, TAU) / maxf(span, 1e-4), 0.0, 1.0)
	_chain_weights(chains[k1], v.y, (1.0 - f) * w, hips, acc)
	_chain_weights(chains[k2], v.y, f * w, hips, acc)


## One chain's share w of a vertex at height y, spread along the chain: a hat per bone centred on its segment, so each
## joint is shared half and half; below the last joint the last bone. Above the root: with hips >= 0 the hips (blending
## into the root over 6 cm), else the first bone.
static func _chain_weights(c: Dictionary, y: float, w: float, hips: int, acc: Dictionary) -> void:
	if w <= 0.0:
		return
	var ys: PackedFloat32Array = c.ys
	var ids: PackedInt32Array = c.ids
	var s := 0.0
	if y >= ys[0]:
		s = -(y - ys[0]) / 0.12
	else:
		s = float(ys.size() - 1)
		for j in ys.size() - 1:
			if y >= ys[j + 1]:
				s = j + (ys[j] - y) / maxf(ys[j] - ys[j + 1], 1e-4)
				break
		if y < ys[ys.size() - 1]:
			s = ys.size() - 1 + (ys[ys.size() - 1] - y) / maxf(ys[ys.size() - 2] - ys[ys.size() - 1], 1e-4)
	if hips >= 0:
		var wh := clampf(0.5 - s, 0.0, 1.0)
		if wh > 0.0:
			acc[hips] = acc.get(hips, 0.0) + wh * w
	for k in ids.size():
		var wk := clampf(1.0 - absf(s - (k + 0.5)), 0.0, 1.0)
		if (k == ids.size() - 1 and s >= k + 0.5) or (k == 0 and hips < 0 and s <= 0.5):
			wk = 1.0
		if wk > 0.0:
			acc[ids[k]] = acc.get(ids[k], 0.0) + wk * w


## Spring chains: VRoid J_Sec_<Part>_<n>_01 … (hair, ribbons, sleeves, hakama / skirt, sash tails, charm).
func _springs() -> void:
	var roots: Array = []
	for i in skeleton.get_bone_count():
		var bn := skeleton.get_bone_name(i)
		if bn.begins_with("J_Sec_") and bn.ends_with("_01"):
			roots.append(bn)
	if roots.is_empty():
		return
	_spring_kind.clear()
	_spring_g.clear()
	_gusting = false
	springs = SpringBoneSimulator3D.new()
	springs.name = "springs"
	skeleton.add_child(springs)
	springs.setting_count = roots.size()
	_borne = not asset_id.contains("_swim_")
	# the skeleton's modifiers (the pose layer, the springs, the seat) run when _step_springs says, after the animation
	skeleton.modifier_callback_mode_process = Skeleton3D.MODIFIER_CALLBACK_MODE_PROCESS_MANUAL
	var stepper := SpringStep.new()
	stepper.name = "spring_step"
	stepper.actor = self
	stepper.process_priority = 100
	add_child(stepper)
	_spring_from_ok = false
	var kinds: Array = []
	for i in roots.size():
		var r: String = roots[i]
		var base := r.substr(0, r.length() - 3)
		var end := r
		for k in range(2, 6):
			var cand := "%s_%02d" % [base, k]
			if skeleton.find_bone(cand) >= 0:
				end = cand
		springs.set_root_bone_name(i, r)
		springs.set_end_bone_name(i, end)
		springs.set_extend_end_bone(i, true)
		springs.set_end_bone_length(i, 0.05)
		var kind := "tail"
		if r.find("Hair") >= 0:
			kind = "hair"
		elif r.find("Sleeve") >= 0:
			kind = "sleeve"
		elif r.find("Hakama") >= 0 or r.find("Skirt") >= 0 or r.find("Robe") >= 0:
			kind = "skirt"
		kinds.append(kind)
		var gv := 0.25 if kind != "hair" else 0.12
		var front := kind == "hair" and _borne and r.contains("HairSide")
		_spring_kind.append(4 if front else int({"hair": 0, "sleeve": 1, "skirt": 2, "tail": 3}[kind]))
		_spring_g.append(gv)
		var stiff: float = 2.0 if front else float({"hair": 1.2, "sleeve": 0.9, "skirt": 2.2, "tail": 0.8}[kind])
		springs.set_stiffness(i, stiff)
		springs.set_drag(i, DRAG[_spring_kind[i]])
		springs.set_gravity(i, gv)
		springs.set_radius(i, 0.02)
		springs.set_enable_all_child_collisions(i, true)
	# colliders (web spring.js COLLIDERS, actors.spring): capsules between two bone points (bone + offset), radius in m.
	# Each chain kind feels only its own (KIND[kind].cols, bits in CI order): coat / skirt the hips, thighs and shins;
	# sleeves the hips, thighs and chest (never the arms they hang from); tails the hips and thighs; hair the chest,
	# arms, head and neck. Riding colliders added later (the player's broom) are felt by every chain.
	var sd = G.data("actors.spring", {})
	var cols: Array = sd.get("COLLIDERS", SPRING_COLLIDERS) if sd is Dictionary else SPRING_COLLIDERS
	var kmask: Dictionary = {}
	for k in SPRING_COLS:
		kmask[k] = int(sd.get("KIND", {}).get(k, {}).get("cols", SPRING_COLS[k])) if sd is Dictionary else SPRING_COLS[k]
	var made: Array = []   # [bit, NodePath]
	for ci in cols.size():
		var c: Array = cols[ci]
		var a := skeleton.find_bone(str(c[1]))
		var b := skeleton.find_bone(str(c[3]))
		if a < 0 or b < 0:
			continue
		var pa := Vector3(c[2][0], c[2][1], c[2][2])
		var pb: Vector3 = skeleton.get_bone_global_rest(a).affine_inverse() * (skeleton.get_bone_global_rest(b) * Vector3(c[4][0], c[4][1], c[4][2]))
		var d := pb - pa
		var cap := SpringBoneCollisionCapsule3D.new()
		cap.name = "col_" + str(c[0])
		cap.bone_name = str(c[1])
		cap.radius = float(c[5]) * _hips_k
		cap.position_offset = (pa + pb) * 0.5
		if d.length() > 1e-4:
			cap.rotation_offset = Quaternion(Vector3.UP, d.normalized() * (1.0 if d.y >= 0.0 else -1.0))   # symmetric
		cap.mid_height = d.length()
		springs.add_child(cap)
		made.append([ci, NodePath(cap.name)])
	# her hands, for the skirt and coat only (code, not actors.spring): a sphere round each hand, big enough for the
	# cloth that hangs HAND_R in front of its chain, so clasped hands, a held wand and swinging arms rest on the skirt
	# and the coat instead of sinking into them (the springs keep the chain joints that far off the hand)
	var hands: Array = []
	for sd_ in ["L", "R"]:
		var hb := skeleton.find_bone("J_Bip_%s_Hand" % sd_)
		var fb := skeleton.get_bone_parent(hb) if hb >= 0 else -1
		if fb < 0:
			continue
		var hr := skeleton.get_bone_global_rest(hb)
		var sp := SpringBoneCollisionSphere3D.new()
		sp.name = "col_hand" + sd_
		sp.bone_name = skeleton.get_bone_name(hb)
		sp.radius = HAND_R * _hips_k
		sp.position_offset = hr.basis.inverse() * (hr.origin - skeleton.get_bone_global_rest(fb).origin).normalized() * 0.04
		springs.add_child(sp)
		hands.append(NodePath(sp.name))
	# the bar before her shoulders, for the hair that hangs there
	var bar: NodePath
	if _spring_kind.has(4):
		var bc := SpringBoneCollisionCapsule3D.new()
		bc.name = "col_breast"
		bc.bone_name = "J_Bip_C_UpperChest"
		bc.radius = BREAST[2]
		bc.position_offset = BREAST[0]
		bc.rotation_offset = Quaternion(Vector3.UP, Vector3.RIGHT)
		bc.mid_height = float(BREAST[1]) * 2.0
		springs.add_child(bc)
		bar = NodePath(bc.name)
	# long hair reaches her waist: it feels the hips too (code, over actors.spring KIND.hair.cols), so its tips lie on
	# the skirt band and the coat instead of in them
	var hips_bit := 0
	for ci in cols.size():
		if str(cols[ci][0]) == "hips":
			hips_bit = 1 << ci
	for i in roots.size():
		var m: int = kmask.get(kinds[i], 0xFFFF)
		if kinds[i] == "hair":
			m |= hips_bit
		var ex: Array = made.filter(func(e): return m & (1 << int(e[0])) == 0).map(func(e): return e[1])
		if kinds[i] != "skirt":
			ex.append_array(hands)
		if bar and _spring_kind[i] != 4:
			ex.append(bar)
		springs.set_exclude_collision_count(i, ex.size())
		for k in ex.size():
			springs.set_exclude_collision_path(i, k, ex[k])


# ---- playback -----------------------------------------------------------------------------------------------------

## Cross-fade to a state on its layer. o: { fade, speed, layer, restart, next, loop, from }. Same looping state again: no-op.
func play(state: String, o: Dictionary = {}) -> bool:
	if tree == null:
		return false
	var d: Dictionary = clips().get(state, {})
	if d.is_empty():
		return false
	if d.get("blend", false):
		move(_move_v, _move_back)
		return true
	# Cast plans crop the lead-in to a fixed gameplay delay. Never mutate
	# the shared clip definition, including for a subsequent quick cast.
	if (o.get("from") is float or o.get("from") is int) and not o.get("loop", d.get("loop", false)):
		d = d.duplicate()
		d["from"] = clampf(float(o.from), 0.0, float(d.get("to", d.get("release", INF))))
	# The charm stream fires three times per second. Leave part of each
	# beat free for recovery and never modify the shared library clip.
	if state.begins_with("charm_"):
		d = d.duplicate()
		d.to = float(d.get("from", 0.0)) + 0.205
	var layer: String = o.get("layer", d.get("layer", "full"))
	var loop: bool = o.get("loop", d.get("loop", false))
	var fade: float = o.get("fade", d.get("fade", 0.2))
	var sp: float = o.get("speed", d.get("speed", 1.0))
	if layer == "full":
		if state == current and loop and not o.get("restart", false):
			return true
		if d.has("multi"):
			_full_to("glide", fade)
		else:
			var an := _anim_of(state)
			if an == "":
				return false
			_slot = "b" if _slot == "a" else "a"
			_setup_slot(_slot, an, d, loop, sp)
			_full_to(_slot, fade)
			if not loop:
				_one.t = 0.0
				_one.dur = _dur(an, d) / maxf(0.01, sp)
				_one.next = o.get("next", d.get("next", ""))
		current = state
		busy = not loop
		progress = 0.0
		if state == "dodge" and pose:
			pose.wind_step.begin(o.get("way", Vector3.BACK), float(o.get("whip", 0.0)))
		if loop:
			_loop_state = state
		return true
	# upper layer
	var an := _anim_of(state)
	if an == "":
		return false
	if state == upper_state and loop and not o.get("restart", false):
		return true
	_uslot = "ub" if _uslot == "ua" else "ua"
	_setup_slot(_uslot, an, d, loop, sp)
	tree.set("parameters/upper/transition_request", _uslot)
	upper_state = state
	_u_target = 0.56 if state.begins_with("charm_") else 1.0
	_u_fade = maxf(0.02, fade)
	_uone.t = 0.0
	_uone.dur = 1e9 if loop else _dur(an, d) / maxf(0.01, sp)
	_uone.next = o.get("next", d.get("next", ""))
	if pose and pose.motion:
		pose.motion.cue(d, sp)
	return true


func _dur(an: String, d: Dictionary) -> float:
	var a := tree.get_animation(an)
	var from: float = d.get("from", 0.0)
	var to: float = d.get("to", a.length if a else 1.0)
	return maxf(0.05, to - from)


func _setup_slot(s: String, an: String, d: Dictionary, loop: bool, sp: float) -> void:
	var bt := tree.tree_root as AnimationNodeBlendTree
	var node := bt.get_node(s) as AnimationNodeAnimation
	node.animation = an
	var a := tree.get_animation(an)
	var from: float = d.get("from", 0.0)
	var to: float = d.get("to", a.length if a else 0.0)
	node.use_custom_timeline = d.has("from") or d.has("to")
	if node.use_custom_timeline:
		node.start_offset = from
		node.timeline_length = maxf(0.05, to - from)
		node.stretch_time_scale = false
	node.loop_mode = Animation.LOOP_LINEAR if loop else Animation.LOOP_NONE
	tree.set("parameters/%s_ts/scale" % s, sp)


func _full_to(input: String, fade: float) -> void:
	var bt := tree.tree_root as AnimationNodeBlendTree
	(bt.get_node("full") as AnimationNodeTransition).xfade_time = maxf(0.0, fade)
	tree.set("parameters/full/transition_request", input)
	_full_in = input


## Stop a layer (upper: fade it out; only if `state` is the one playing, when given).
func stop(layer: String = "upper", fade: float = 0.2, state: String = "") -> void:
	if layer == "upper":
		if state != "" and state != upper_state:
			return
		_u_target = 0.0
		_u_fade = maxf(0.02, fade)
		upper_state = ""


## Locomotion: the idle / walk / run / sprint blend at ground speed v (m/s); back = walking backwards.
func move(v: float, back: bool = false) -> void:
	_move_v = v
	_move_back = back
	if current != "move" or _full_in != "loco":
		var fade: float = clips().get("move", {}).get("fade", 0.22)
		_full_to("loco", fade)
		current = "move"
		busy = false
		_loop_state = "move"


func set_speed(k: float) -> void:
	_ground_k = k


## Swim and other gaits with a natural speed: playback follows the ground speed.
func set_ground_speed(mps: float) -> void:
	var s := clampf(mps / maxf(0.1, _swim_v), 0.3, 2.5)
	tree.set("parameters/%s_ts/scale" % _slot, s)


# ---- face -----------------------------------------------------------------------------------------------------------

func set_expression(name: String, w: float = 1.0, spd: float = 8.0) -> void:
	if _face_t.has(name):
		_face_t[name] = clampf(w, 0.0, 1.0)
		_face_k[name] = spd


## A line owns a transient contribution, never an expression target.
func begin_reading(text: String) -> void:
	end_reading()
	if _face_mesh and _face_idx.has("a") and not text.is_empty():
		_reading = Reading.new(text)


func end_reading() -> void:
	if not _reading:
		return
	_reading = null
	for key in Reading.MOUTHS:
		if _face_idx.has(key):
			DrawSkin.morph(_face_mesh, _face_idx[key], _face_w[key])


func clear_expressions() -> void:
	for f in FACE:
		_face_t[f] = 0.0


## Carry the clip states and the face over from the rig this one replaces (a change of clothes).
func adopt(old: Actor) -> void:
	_move_v = old._move_v
	_move_back = old._move_back
	if old.current == "move":
		move(_move_v, _move_back)
	elif old.current != "":
		play(old.current, {"fade": 0.0})
	if pose and pose.motion and old.pose and old.pose.motion:
		pose.motion.inherit_timing(old.pose.motion)
		# A wardrobe change is continuous, even on the first frame.
		# Preserve the clearance weight and gait, but let the new
		# garment solve against its own envelope and contact history.
		pose.stand = old.pose.stand
		pose.w = old.pose.w.duplicate()
		pose._stance = old.pose._stance
		pose._stance_to = old.pose._stance_to
		pose._stance_t = old.pose._stance_t
	if old.upper_state != "":
		var opt := {"fade": 0.0}
		if pose and pose.motion and old.pose and old.pose.motion:
			opt["from"] = old.pose.motion.clip_start
			opt["speed"] = old.tree.get("parameters/%s_ts/scale" % old._uslot)
		if play(old.upper_state, opt) and opt.has("from") and old._uone.dur < 1e8:
			# Resume the cropped animation, keeping the original clock for
			# the release accents. A change during recovery cannot recast.
			var slot: AnimationNodeAnimation = tree.tree_root.get_node(_uslot)
			var elapsed: float = old._uone.t * opt.speed
			slot.use_custom_timeline = true
			slot.start_offset = opt.from + elapsed
			slot.timeline_length = maxf(0.05, (old._uone.dur - old._uone.t) * opt.speed)
			_uone = old._uone.duplicate()
			_u = old._u
	_blink_t = old._blink_t
	_blink_ph = old._blink_ph
	_blink_queue = old._blink_queue
	for f in FACE:
		_face_k[f] = old._face_k[f]
		_face_w[f] = old._face_w[f]
		_face_t[f] = old._face_t[f]


## Put a node on a bone (web rig.attach): pos / rot in the bone's frame.
func attach(node: Node3D, bone_key: String, pos: Vector3 = Vector3.ZERO, rot: Vector3 = Vector3.ZERO) -> void:
	if skeleton == null:
		return
	var bn: String = BONES.get(bone_key, bone_key)
	var ba := BoneAttachment3D.new()
	ba.bone_name = bn
	skeleton.add_child(ba)
	node.position = pos
	node.rotation = rot
	ba.add_child(node)
	if bn.ends_with("_Hand"):
		_prop_collider(bn, node)
		_prop_line(bn, node)


## Stage actors share a measured right hand with the travelling wardrobe.
## The skeleton owns the clip clock even when the combat scene temporarily
## borrows the same actor from the story.
func stage_prop() -> Node3D:
	if pose != null:
		pose.stage_wand = preload("res://actors/wand_motion.gd").new()
	var prop := PlayerProps.equip_wand(self)
	if pose and prop.get_parent():
		pose.stage_wand.bind(pose)
	return prop


## A prop in a hand (the wand) is kept out of the body, the clothes and the other hand by the pose: its long axis as a
## line in the hand bone's frame, and its thickness.
func _prop_line(bone: String, node: Node3D) -> void:
	if pose == null:
		return
	for mi in node.find_children("*", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		if m.mesh == null:
			continue
		var box := m.mesh.get_aabb()
		var ax := box.get_longest_axis_index()
		var h := Vector3.ZERO
		h[ax] = box.size[ax] * 0.5
		var r := 0.0
		for i in 3:
			if i != ax:
				r = maxf(r, box.size[i] * 0.5)
		var x := node.transform * _rel(node, m)          # mesh -> the hand bone's frame
		pose.hold(bone.contains("_R_"), node, x * (box.get_center() - h), x * (box.get_center() + h), r)
		return


## A prop in her hand (the wand) is felt by the skirt and coat springs too: a capsule along its longest side, as thick
## as the cloth hangs out from its chains, so a wand held low rests on the skirt instead of running through it.
func _prop_collider(bone: String, node: Node3D) -> void:
	if springs == null:
		return
	var box := AABB()
	var first := true
	for mi in node.find_children("*", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		if m.mesh == null:
			continue
		var x := node.transform * _rel(node, m)   # mesh -> the hand bone's frame
		var b := x * m.mesh.get_aabb()
		box = b if first else box.merge(b)
		first = false
	if first:
		return
	var ax := box.get_longest_axis()
	var c := box.get_center()
	var half := box.get_longest_axis_size() * 0.5
	var r := 0.0
	for i in 3:
		if absf(box.size[i] - box.get_longest_axis_size()) > 1e-5:
			r = maxf(r, box.size[i] * 0.5)
	var cap := SpringBoneCollisionCapsule3D.new()
	cap.name = "col_prop_%d" % springs.get_child_count()
	cap.bone_name = bone
	cap.radius = r + HAND_R - 0.02
	cap.mid_height = 2.0 * half
	cap.position_offset = c
	cap.rotation_offset = Quaternion(Vector3.UP, ax.normalized())
	springs.add_child(cap)
	if node.name == &"wand":
		node.visibility_changed.connect(_wand_visibility.bind(node, cap, c))
		if pose and pose.motion:
			pose.motion.focus.capsule = cap
		elif pose and pose.stage_wand:
			pose.stage_wand.capsule = cap
	for i in _spring_kind.size():
		if _spring_kind[i] != 2:
			var n := springs.get_exclude_collision_count(i)
			springs.set_exclude_collision_count(i, n + 1)
			springs.set_exclude_collision_path(i, n, NodePath(cap.name))


## A stowed wand should not keep pushing the skirt out during a gesture.
func _wand_visibility(node: Node3D, cap: SpringBoneCollisionCapsule3D, original: Vector3) -> void:
	if is_instance_valid(cap):
		cap.position_offset = original if node.visible else Vector3(0, -1000, 0)


## a mesh's transform relative to the prop's root, out of the tree
static func _rel(root: Node3D, n: Node3D) -> Transform3D:
	var x := Transform3D.IDENTITY
	var p: Node = n
	while p != null and p != root:
		x = (p as Node3D).transform * x
		p = p.get_parent()
	return x


## World position of a bone as posed this frame (web rig.bones[key].getWorldPosition), or null when the actor is
## hidden or has no such bone. Spells start at the right hand this way (web S.handPos).
func bone_pos(bone_key: String) -> Variant:
	if skeleton == null or not is_visible_in_tree():
		return null
	var b := skeleton.find_bone(str(BONES.get(bone_key, bone_key)))
	if b < 0:
		return null
	return skeleton.global_transform * skeleton.get_bone_global_pose(b).origin


# ---- per frame ------------------------------------------------------------------------------------------------------

## A visual gust near her (fx gust_at: a charge's updraft, the rush of a big release): hair, sleeves and the skirt lift
## as in the web (spring.js air flow), by tilting each chain's gravity into the wind. Nothing near: nothing written.
func _gust_springs(dt: float) -> void:
	if springs == null:
		return
	var fx = G.sys("fx")
	var w := Vector3.ZERO
	var sample := global_position + Vector3(0.0, 1.3 * _hips_k, 0.0)
	if fx != null and int(fx.get("gust_n")) > 0:
		w = fx.gust_at(sample)
	if pose and pose.style == "girl":
		# World-space inertia already follows the root. A light, filtered share of relative
		# air keeps a steady-speed glide alive after the springs settle. Suppress indoor wind.
		var air := Vector3.ZERO
		var weather = G.sys("weather")
		var elements = G.sys("elements")
		if elements and elements.has_method("wind_at") and not (weather and weather.get("state") is Dictionary and weather.state.get("sheltered", false)):
			air = elements.wind_at(sample)
		var travel := air_velocity * 0.19
		travel.y *= 0.32
		var goal := (air * 0.48 - travel).limit_length(6.0)
		_relative_wind = _relative_wind.lerp(goal, 1.0 - exp(-8.0 * dt))
		w += _relative_wind
	if lap:
		lap.air = w.limit_length(14.0)
	_gust = w.limit_length(14.0) if w.length_squared() >= 0.01 else Vector3.ZERO
	_gust_t += dt


## Each chain's weight, tilted into the wind and by what carries it along with her (`borne`, m/s). Nothing of either: nothing written.
func _load_springs(borne: Vector3, way := Vector3.ZERO) -> void:
	var blows := _gust != Vector3.ZERO
	if not blows and borne.length_squared() < 0.01 and way.length_squared() < 0.01:
		if _gusting:
			_gusting = false
			for i in _spring_kind.size():
				springs.set_gravity(i, _spring_g[i])
				springs.set_gravity_direction(i, Vector3.DOWN)
		return
	_gusting = true
	for i in _spring_kind.size():
		var k := _spring_kind[i]
		var v := (borne if k != 4 else borne.lerp(way, LEE)) * float(DRAG[k]) - Vector3(0.0, _spring_g[i], 0.0)
		if blows:
			var fl := 0.75 + 0.35 * sin(_gust_t * 2.9 + i) + 0.2 * sin(_gust_t * 7.3 + i * 2.1)
			var a := _gust * (float(GUST_AIR[k]) * fl)
			if k == 2:
				a.y *= 0.25
			v += a
		var l := v.length()
		springs.set_gravity(i, l)
		springs.set_gravity_direction(i, v / l if l > 1e-5 else Vector3.DOWN)


## SpringBoneSimulator3D takes one step per skeleton update, with the frame's delta, and keeps the chain tips in
## world space: in a long frame (a slow machine, a hitch) her body jumps a whole frame's motion under the tips at once
## (boosting at 24 m/s and 20 fps: 1.2 m) and the collision push-out lands them inside her chest or hips; at full boost
## even a 1/60 s step drags a sleeve tip 18 cm, through her thigh. So while she moves or turns, the frame is cut into
## steps (SPRING_STEP, SPRING_REACH, SPRING_TURN): for each step but the last the skeleton stands at the root transform
## interpolated between the last frame and this one and runs its modifiers once (an extra skeleton update, without the
## ones after the springs, whose work the next update redoes); the last is the frame's own update, where she really
## stands. Standing still or walking at 120 Hz, it is the one update per frame. Runs after the
## animation (SpringStep's priority).
func _step_springs(dt: float) -> void:
	var to := skeleton.global_transform
	var n := 1
	var most := _spring_share()
	if springs.active != (most > 0):
		springs.active = most > 0
		if most > 0:
			springs.reset()          # back in sight: hang from where they are now
	if _spring_from_ok and most > 1:
		var moved := to.origin.distance_to(_spring_from.origin)
		var turn := to.basis.get_rotation_quaternion().angle_to(_spring_from.basis.get_rotation_quaternion())
		if moved > 0.01 or turn > 0.005:
			n = mini(maxi(maxi(ceili(dt / SPRING_STEP - 0.01), ceili(moved / SPRING_REACH)), ceili(turn / SPRING_TURN)), most)
	var way := (to.origin - _spring_from.origin) / dt if _borne and _spring_from_ok and dt > 0.0 else Vector3.ZERO
	if way.length_squared() > 3600.0:        # not a speed but another place
		way = Vector3.ZERO
	_load_springs(_carried(way), way)
	if n > 1:
		var home := skeleton.transform
		var post := 0   # the active modifiers after the springs (bits by child index past them), off for the extra steps
		var after := springs.get_index() + 1
		for i in range(after, mini(skeleton.get_child_count(), after + 30)):
			var m := skeleton.get_child(i) as SkeletonModifier3D
			if m and m.active:
				m.active = false
				post |= 1 << (i - after)
		# The broom is a sibling, outside the interpolated skeleton.
		# Sample the seat at the same instant as the rider. Otherwise
		# both hands reach for next frame's branch during a turn.
		var saddle = (pose.motion.ride if pose.motion else pose.passenger) if pose else null
		if saddle and saddle.brace > 0.001 and is_instance_valid(saddle.holder):
			saddle.step_frame = to.affine_inverse() * saddle.holder.global_transform.orthonormalized()
		for k in range(1, n):
			skeleton.global_transform = _spring_from.interpolate_with(to, float(k) / n)
			skeleton.advance(dt / n)
			skeleton.notification(Skeleton3D.NOTIFICATION_UPDATE_SKELETON)
		skeleton.transform = home
		if saddle:
			saddle.step_frame = null
		for i in range(after, mini(skeleton.get_child_count(), after + 30)):
			if post & (1 << (i - after)):
				(skeleton.get_child(i) as SkeletonModifier3D).active = true
	if lap:
		lap.frame_time = dt
	skeleton.advance(dt / n)
	# advance() queues the modifier update. Finish it here, before a
	# late-process draw can submit the last intermediate spring step
	# with the seat, the pleats and any other post modifiers disabled.
	skeleton.notification(Skeleton3D.NOTIFICATION_UPDATE_SKELETON)
	_spring_from = to
	_spring_from_ok = true


## On a seat (0..1) the shapes of bench_cloth.gd are cut for skirt chains that lie still on the thighs: their own weight pulled
## them six degrees a joint through the board, and a hand at rest pushed one aside.
func hold_skirts(k: float) -> void:
	if springs == null or is_equal_approx(k, _held):
		return
	_held = k
	for i in _spring_kind.size():
		if _spring_kind[i] == 2:
			springs.set_stiffness(i, lerpf(2.2, 420.0, k * k))
			springs.set_enable_all_child_collisions(i, k < 0.5)


## The part of her speed that the chains do not feel (AIR_FELT): nothing of a stroll, most of a dive or a boost.
static func _carried(v: Vector3) -> Vector3:
	var flat := Vector2(v.x, v.z).length() / AIR_FELT.x
	var rise := v.y / (AIR_FELT.z if v.y > 0.0 else AIR_FELT.y)
	var along := 1.0 - 1.0 / sqrt(1.0 + flat * flat)
	return Vector3(v.x * along, v.y * (1.0 - 1.0 / sqrt(1.0 + rise * rise)), v.z * along)


## The most steps the springs may take this frame (0: they rest, the pose layers still run).
func _spring_share() -> int:
	if not is_visible_in_tree():
		return 0
	if pose and pose.motion:             # the player's own rig
		return SPRING_HER
	var cam := G.camera
	if cam == null or not cam.is_inside_tree():
		return SPRING_OTHERS
	var way := global_position + Vector3(0.0, 0.8, 0.0) - cam.global_position
	var d := way.length()
	if d > 3.0:
		# outside a wide picture's corners, with a metre and a half round the body
		var edge := atan(tan(deg_to_rad(cam.fov * 0.5)) * 2.6) + 1.5 / d
		if way.dot(-cam.global_basis.z) < d * cos(minf(edge, PI)):
			return 0
	return SPRING_OTHERS if d < SPRING_NEAR else 1


class SpringStep extends Node:
	var actor: Actor

	func _process(dt: float) -> void:
		actor._step_springs(dt)


func _process(dt: float) -> void:
	if not _climb_panels.is_empty():
		_gather(dt)
	if pose:
		pose.wind_step.advance(current, dt)
		if lap:
			lap.press = pose.wind_step.press
			lap.trail = pose.wind_step.trail
	_gust_springs(dt)
	if tree == null:
		return
	# locomotion blend position and cycle rate (blended feet move at ground speed)
	var v := _move_v * _ground_k
	tree.set("parameters/loco/blend_position", v)
	var nat := _natural(v)
	var rate := v / nat if nat > 0.1 else 1.0
	tree.set("parameters/loco_ts/scale", -rate if _move_back else rate)
	var b: float = blend_w.glide_r - blend_w.glide_l
	tree.set("parameters/glide/blend_amount", b)
	# one-shots
	if busy:
		_one.t += dt
		progress = clampf(_one.t / maxf(0.01, _one.dur), 0.0, 1.0)
		if _one.t >= _one.dur:
			busy = false
			var nx: String = _one.next
			if nx != "":
				play(nx)
			elif _loop_state == "move":
				move(_move_v, _move_back)
			else:
				play(_loop_state)
	if upper_state != "" and _uone.dur < 1e8:
		_uone.t += dt
		if _uone.t >= _uone.dur:
			var nx: String = _uone.next
			if nx != "":
				play(nx, {"layer": "upper"})
			else:
				stop("upper", 0.095 if upper_state.begins_with("charm_") else 0.2)
	_u = move_toward(_u, _u_target, dt / _u_fade)
	tree.set("parameters/mix/blend_amount", _u)
	if pose:
		if upper_state != "" or _u <= 0.0:
			pose.greeting = upper_state == "wave"
			pose.fingers_top = HAND_TO_FACE.get(upper_state, INF)
		if pose.stage_wand:
			pose.stage_wand.perform(self,dt)
		# Match the current spine mask, including its first and last frame.
		if pose.passenger:
			pose.passenger.advance(self,dt)
		pose.stand = move_toward(pose.stand, _stand_to(), dt * 4.0)
		var gs: String = upper_state if upper_state != "" else current
		pose.gesture = gs
		var quiet := current == "idle" or (current == "move" and _move_v * _ground_k < 0.1 and not busy)
		# Turning in place drives the walk blend for the feet. Preserve
		# the conversation on the upper layer through those little steps.
		var conversing: bool = pose.attention.is_finite() and (G.mode == "talk" or pose.style == "")
		var acting := quiet or (conversing and current == "move" and not busy)
		if acting and (upper_state == "" or upper_state == "nod") and (conversing or G.mode == "talk" or G.mode == "cutscene"):
			gs = "listen"
		pose.conversation(gs if acting or current == "listen" else "", dt)
		var settle := (current == "idle" if pose.style == "" else conversing and quiet) and not busy
		pose.cast_idle = move_toward(pose.cast_idle, 1.0 if settle else 0.0, dt * 5.0)
	if fidgets:
		_fidget(dt)
	if pose and pose.style != "":
		_demeanor(dt)
		if pose.motion:
			pose.motion.advance(self, dt)
	_face(dt)


## Gestures that lift a hand before the face, and how high its fingers may stand there (m over the head's joint: the lips at
## 0.04, the chin at 0, the eyes at 0.085).
const HAND_TO_FACE := {"laugh": 0.042, "think": -0.008}

## The full-body states a person stands in (ActorPose keeps the hands out of the body there; walking too, fading out
## toward a run): not riding, sitting, kneeling, swimming, climbing, in the air or at work with a tool.
const STANDING := ["idle", "walk", "walk_formal", "fidget_b", "cheer", "bow", "pray", "open", "listen", "dance", "phone",
	"fold_arms", "lantern", "torch", "call_out"]

func _stand_to() -> float:
	if current == "move":
		var v := _move_v * _ground_k
		var vw: float = _gait_v.get("walk", 0.83)
		var vr: float = _gait_v.get("run", 4.97)
		return 1.0 - clampf((v - 1.4 * vw) / maxf(0.1, 0.75 * vr - 1.4 * vw), 0.0, 1.0)
	return 1.0 if current in STANDING else 0.0


## Weights of the demeanor layer from what is playing (damped, so the carriage changes smoothly).
func _demeanor(dt: float) -> void:
	var loco := current == "move" and not busy
	var v := _move_v * _ground_k if loco else 0.0
	var vw: float = _gait_v.get("walk", 0.83)
	var vr: float = _gait_v.get("run", 4.97)
	var still := (current == "idle" or (loco and v < 0.05)) and _u < 0.5
	var run_k := clampf((v - 1.4 * vw) / maxf(0.1, 0.75 * vr - 1.4 * vw), 0.0, 1.0) if loco else 0.0
	var walk_k := clampf(v / maxf(0.05, 0.55 * vw), 0.0, 1.0) * (1.0 - run_k) if loco else 0.0
	var air := current in ["jump", "fall", "air_jump"]
	var land := current in ["land", "land_soft", "land_hard"]
	var W := pose.w
	var k := 1.0 - exp(-8.0 * dt)
	W.idle = lerpf(W.idle, 1.0 if still else 0.0, 1.0 - exp(-4.0 * dt))
	W.walk = lerpf(W.walk, walk_k, k)
	W.run = lerpf(W.run, run_k, k)
	W.air = lerpf(W.air, 1.0 if air else 0.0, 1.0 - exp(-10.0 * dt))
	W.land = lerpf(W.land, 1.0 if land else 0.0, 1.0 - exp(-14.0 * dt))
	pose.clasp = move_toward(pose.clasp, 0.0 if upper_state != "" else 1.0, dt * 6.0)   # with the gesture's blend


func _fidget(dt: float) -> void:
	var still := (current == "idle" or (current == "move" and _move_v < 0.05)) and _u < 0.01 and not busy
	if not still or G.mode == "talk" or (pose and pose.attention.is_finite()) \
			or (pose and pose.stage_wand and pose.stage_wand.duelling) \
			or (pose and pose.motion and pose.motion.focus.amount > 0.0):
		_idle_t = 0.0
		return
	_idle_t += dt
	if _idle_t < _fidget_at:
		return
	_idle_t = 0.0
	_fidget_at = 9.0 + randf() * 8.0
	if randf() < 0.6:
		play("fidget_a")
	else:
		play("fidget_b")


func _natural(v: float) -> float:
	if v <= 0.0:
		return 0.0
	var A := _anch
	for i in A.size() - 1:
		if v <= A[i + 1][0]:
			var f: float = (v - A[i][0]) / maxf(1e-4, A[i + 1][0] - A[i][0])
			return lerpf(_gait_v.get(A[i][1], 0.0), _gait_v.get(A[i + 1][1], 0.0), f)
	return _gait_v.get(A[A.size() - 1][1], 1.0)


## Close quickly, stay shut through one frame even at 20 Hz, then
## reopen in a slower sweep. The eyelid is independent of frame rate.
static func eyelid(age: float) -> float:
	return smoothstep(0.0, 0.063, age) * (1.0 - smoothstep(0.114, BLINK_END, age))


func _auto_blink(dt: float) -> float:
	if blink_enabled:
		_blink_t -= dt * blink_rate
		if _blink_t <= 0.0 and _blink_ph < 0.0:
			_blink_ph = 0.0
			# A double has a proper open interval. Do not start a
			# third blink or push through an authored wink or smile.
			_blink_queue = not _blink_queue and randf() < 0.13
			_blink_t = 0.347 if _blink_queue else randf_range(1.95, 5.45)
	if _blink_ph < 0.0:
		return 0.0
	_blink_ph += dt
	if _blink_ph >= BLINK_END:
		_blink_ph = -1.0
		return 0.0
	var reserve := maxf(_face_w.blink_l, _face_w.blink_r)
	reserve = maxf(reserve, _face_w.joy + _face_w.fun * 0.36 + _face_w.sorrow * 0.37 + _face_w.angry * 0.22)
	return eyelid(_blink_ph) * maxf(0.0, 1.0 - reserve)


func _face(dt: float) -> void:
	if _face_mesh == null:
		return
	var voice := 0.0
	if _reading:
		if not _reading.advance(dt):
			_reading = null
		else:
			if _reading.breath:
				if blink_enabled and _blink_ph < 0.0 and not _blink_queue and _blink_t < 1.35:
					_blink_t = 0.0
				if pose:
					pose.thought()
			# Preserve authored vowels and reserve space for expressions
			# which already deform the mouth corners or lower the jaw.
			var vowel: float = _face_w.a + _face_w.i + _face_w.u + _face_w.e + _face_w.o
			var emotion: float = _face_w.joy * 0.58 + _face_w.surprised * 0.41 + _face_w.sorrow * 0.32
			voice = maxf(0.0, 1.0 - emotion) * (1.0 - smoothstep(0.0, 0.18, vowel))
	var blink := _auto_blink(dt)
	var playing: bool = pose and pose.motion and G.mode == "play" and _face_w.sorrow < 0.01 and _face_w.surprised < 0.01
	for f in FACE:
		var w: float = _face_w[f]
		var t: float = _face_t[f]
		if absf(w - t) > 1e-4:
			w = lerpf(w, t, 1.0 - exp(-float(_face_k[f]) * dt))
			_face_w[f] = w
		var out := w
		if voice > 0.0:
			var id := Reading.MOUTHS.find(f)
			if id >= 0:
				out = maxf(w, _reading.weights[id] * voice)
		# Gameplay effort is a small additive read. Story and hurt morphs
		# keep their targets and never inherit the expression after a cut.
		if playing:
			if f == "angry":
				out = maxf(out, pose.motion.concentration * 0.28)
			elif f == "i" and _face_w.a + _face_w.u + _face_w.e + _face_w.o < 0.01:
				out = maxf(out, pose.motion.concentration * 0.12)
			elif f == "fun" and _face_w.angry < 0.01:
				out = maxf(out, pose.motion.glance * pose.motion.relaxed * 0.135)
		if f == "blink":
			out = maxf(w, blink)
			if pose:
				out = maxf(out, smoothstep(0.0,0.72,pose.doze))
			_shut = out
		if _face_idx.has(f):
			DrawSkin.morph(_face_mesh, _face_idx[f], out)
