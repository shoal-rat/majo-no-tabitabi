extends Node
## flowers_beats — episode three 「如花般的少女」 (web src/story/flowers-beats.js @079f11a; web docs/api/story.md "Episode
## three"): the deep wood she flies under (the light shafts she follows, the soft ceiling of the canopy, the branch that
## hooks her hat), the flower sea opening out (an aerial reveal, a wake of petals), the girl and her bouquet, the guards of
## 塔冠之国 (the bouquet snatched, handed back, given up), the walk round the walls, the night at the inn, the return to a
## grey field and what the girl has become, the walker in the rain, and half a year on, the bookstall and the
## 魔法统合协会 paper (ui.show_newspaper). Nothing here owns quest state: progress goes into the step's vars (true under
## string keys, so a save reloads them unchanged) and the quest engine advances on its checks (questdefs.gd flowers.*).
##
##   S.flowers: PLAYED · guard_left · grey (0..1 the grey grade) · fade (-1 unset · 0 bright · 1 faded) · glints · tour
##   snag {on, pin, dir, perp, wob} · wake (petals per second behind the broom) · reset(id, restore) · tick(dt)
##   targets(c) → [Vector3] | null · handles(id) · await play(step, ok) · enter_wood() · dress(n, recolor) · count(m)
##   bouquet() → who holds it: "elaina" | a cast id | null
## World hooks: world.set_fade("flowerSea:heads" | "flowerSea:stems", k, how) · sky.set_custom_grade(GREY_GRADE, k).
## Numbers from the web (data/gen/story.flowers-beats.json, journey-map.json DEEPWOOD / FLOWER_SEA / CROWN).

const PLAYED := ["girl", "stopped", "contraband", "inn", "dawnGate", "field", "paper"]
const GREY_TINT := ["grey", "field", "rain"]
const BOUQUET_STEPS := ["crown", "stopped", "contraband"]
const FlowerSea = preload("res://systems/look/flower_sea.gd")
const SEA_HEADS := "flowerSea:heads"
const SEA_STEMS := "flowerSea:stems"
const BLACK := Color(0, 0, 0)
## the web rig's bone keys (src/actors/rig.js DEFAULT_BONES) → this skeleton's bones
const BONE := {"head": "J_Bip_C_Head", "neck": "J_Bip_C_Neck", "chest": "J_Bip_C_Chest", "upperChest": "J_Bip_C_UpperChest",
	"hips": "J_Bip_C_Hips", "armL": "J_Bip_L_UpperArm", "armR": "J_Bip_R_UpperArm", "foreL": "J_Bip_L_LowerArm",
	"foreR": "J_Bip_R_LowerArm", "thighL": "J_Bip_L_UpperLeg", "thighR": "J_Bip_R_UpperLeg", "kneeL": "J_Bip_L_LowerLeg",
	"kneeR": "J_Bip_R_LowerLeg"}
## in her arms, against the chest (the upper chest's frame is the body's: +y up, +z forward); the walker's bunch
static var BOUQUET_XF := Transform3D(Basis.from_euler(Vector3(0.35, 0.0, -0.2), EULER_ORDER_XYZ), Vector3(0.04, -0.12, 0.2))
static var BUNCH_XF := Transform3D(Basis.from_euler(Vector3(0.5, 0.0, 0.0), EULER_ORDER_XYZ), Vector3(0.0, -0.1, 0.24))

var S   # the story system
var guard_left := false
var grey := 0.0
var fade := -1.0
var wake := 0.0
var glints: Array = []        # [{i, x, z, y, node, mat}]
var tour: Array = []          # web TOUR: [{id, x, y, z, view, look}]
var snag := {"on": false, "pin": Vector3.ZERO, "dir": Vector3.FORWARD, "perp": Vector3.RIGHT, "wob": 0.0}

# the web's numbers (data/gen/story.flowers-beats.json and journey-map.json; these are the fallbacks)
var CEIL := 11.0
var GLINT_R := 5.0
var GREY: Array = ["grey", "field", "rain", "paper"]
var BRIGHT_PETALS: Array = ["meadow", "girl", "crown"]
var GREY_GRADE: Dictionary = {"sat": 0.42, "vib": 0.0, "knee": 0.0, "contrast": 0.97, "midLift": 0.0, "lift": [0.016, 0.018, 0.024],
	"gain": [0.95, 0.96, 0.985], "sh": [0.97, 0.99, 1.04], "vig": 0.2, "vigCol": [0.66, 0.68, 0.72]}
var LANE: Array = []          # [Vector2] the flight lane under the canopy (DEEPWOOD.lane)
var SEA := Vector3(-1330.0, 64.0, 255.0)        # x, r, z (FLOWER_SEA)
var CROWN := {"x": -1250.0, "z": 455.0, "r": 40.0, "y": 50.0}
var _wood := {"x": -1440.0, "z": 200.0, "rx": 222.0, "rz": 142.0, "cs": cos(0.25), "sn": sin(0.25)}
var _heads_how := {}
var _stems_how := {}

var _key = null               # the step the beats are set for ("" = not episode three)
## the client chapter's stage (systems/story/client/ep3_stage.gd: the layer's module "ep3", which resets and ticks it);
## its own steps (c_e3_*) borrow a web step's state through ext.like(id) (the field's fade, the grey grade, the petal wake, the
## bouquet's hands, the girl's dressing), and ext.bouquet_holder(key, who) may keep the bouquet with her (EX ep3-04)
var ext = null
var _like := ""               # the web step whose state the current step shares (= _key for web steps)
var _clock := 0.0
var _fade_want := 0.0
var _fade_had := -1.0
var _told := {}
var _fixed := {}
var _faces := {}
var _held_who = null          # who holds the bouquet
var _bones := {}              # skeleton instance id → upper chest / chest bone index
var _leaving := {"t": -1.0, "from": Vector3.ZERO, "to": Vector3.ZERO}
var _walker := {"t": -1.0, "from": Vector3.ZERO, "dir": Vector3.ZERO, "yaw": 0.0}
var _grey_k := 0.0
var _grey_on := false

# props (built once, shown per step)
var _root: Node3D
var _built := false
var _bouquet: Node3D
var _bunch: Node3D
var _branch: Node3D
var _sway: Node3D
var _petals: CPUParticles3D
var _stall: Node3D
var _vines := {}
var _bloom: Node3D
var _mats := {}
var _sphere: SphereMesh
var _cyl: CylinderMesh
var _box: BoxMesh


func _notification(what: int) -> void:
	# Only duplicates of the flower cup ever enter the scene tree.
	if what == NOTIFICATION_PREDELETE and is_instance_valid(_bloom):
		_bloom.free()


func _init(story) -> void:
	S = story
	name = "flowers_beats"
	_load_data()
	var d = S.dialogue if S else null
	if d == null:
		return
	d.hook("pick", func(_a, _c): _hold("flowerGirl"))
	d.hook("give", func(_a, _c):
		_hold("elaina")
		_act("offer", _npc_pos("flowerGirl")))
	d.hook("snatch", func(_a, _c):
		_hold("youngGuard")
		var C = G.sys("cast")
		if C:
			C.gesture("youngGuard", "point"))
	# the hook fires as the scene closes, and the close resets her pose: draw the wand a moment after
	d.hook("wand", func(_a, _c):
		(Engine.get_main_loop() as SceneTree).create_timer(0.1, false).timeout.connect(_act.bind("cast_raise", _npc_pos("youngGuard"))))
	d.hook("senior", func(_a, _c):
		_hold("seniorGuard")
		_act("stop", null))
	d.hook("leave", func(_a, _c): _leave())
	d.hook("return", func(_a, _c): _hold("elaina"))
	d.hook("handover", func(_a, _c):
		_hold("seniorGuard")
		_act("offer", _npc_pos("seniorGuard")))
	d.hook("paperCoin", func(_a, _c):
		_act("offer", _npc_pos("bookseller"))
		_sfx("coin")
		_toast("story.ui.paperCoin", "item", 2.6))


func _load_data() -> void:
	var fb = G.data("story.flowers-beats", {})
	if fb is Dictionary:
		CEIL = float(fb.get("CEIL", CEIL))
		GLINT_R = float(fb.get("GLINT_R", GLINT_R))
		if fb.get("GREY") is Array:
			GREY = fb.GREY
		if fb.get("BRIGHT_PETALS") is Array:
			BRIGHT_PETALS = fb.BRIGHT_PETALS
		if fb.get("GREY_GRADE") is Dictionary:
			GREY_GRADE = fb.GREY_GRADE
		if fb.get("TOUR") is Array:
			tour = fb.TOUR
	var jm = G.data("journey-map", {})
	var dw = jm.get("DEEPWOOD") if jm is Dictionary else null
	if dw is Dictionary:
		_wood = {"x": float(dw.x), "z": float(dw.z), "rx": float(dw.rx), "rz": float(dw.rz), "cs": cos(float(dw.angle)), "sn": sin(float(dw.angle))}
		for p in dw.get("lane", []):
			LANE.append(Vector2(float(p[0]), float(p[1])))
		for i in dw.get("glints", []).size():
			var g: Array = dw.glints[i]
			glints.append({"i": i, "x": float(g[0]), "z": float(g[1]), "y": 0.0, "node": null, "mat": null})
	var fs = jm.get("FLOWER_SEA") if jm is Dictionary else null
	if fs is Dictionary:
		SEA = Vector3(float(fs.x), float(fs.r), float(fs.z))
	var cr = jm.get("CROWN") if jm is Dictionary else null
	if cr is Dictionary:
		CROWN = cr
	if LANE.size() < 5:
		LANE = [Vector2(-1668, 158), Vector2(-1612, 182), Vector2(-1556, 170), Vector2(-1506, 196), Vector2(-1458, 226),
			Vector2(-1414, 244), Vector2(-1388, 251)]
	# web flower-lands setFade: heads toward 0xa49c8c by .8k and .12k darker, drooping 1.1k rad, .3k smaller and .28k
	# lower; stems .28k shorter and 0x5f8a3c → 0x7a7458 past half (instance colours are linear)
	_heads_how = {"grey": Color("a49c8c").srgb_to_linear(), "mix": 0.8, "dim": 0.12, "droop": 1.1, "shrink": 0.3, "sink": 0.28}
	var s0 := Color("5f8a3c").srgb_to_linear()
	var s1 := Color("7a7458").srgb_to_linear()
	_stems_how = {"stem": true, "sink": 0.28, "tint": Color(s1.r / s0.r, s1.g / s0.g, s1.b / s0.b), "tint_at": 0.5}


# ---- small helpers --------------------------------------------------------------------------------------------------

func _active() -> bool:
	var Q = G.sys("quests")
	return Q != null and Q.tracked_id() == "flowers"


func _done() -> bool:
	var Q = G.sys("quests")
	return Q != null and Q.is_done("flowers")


func _vars() -> Dictionary:
	if not _active():
		return {}
	var v = S.vars()
	return v if v is Dictionary else {}


func count(m) -> int:
	return m.size() if m is Dictionary else 0


## Mark one of a set (glints, spots) in the step's vars; false when it was marked already.
func _mark(set_name: String, id: String) -> bool:
	var v := _vars()
	if not _active():
		return false
	if not (v.get(set_name) is Dictionary):
		v[set_name] = {}
	if v[set_name].has(id):
		return false
	v[set_name][id] = true
	_refresh()
	return true


func _flag(k: String) -> void:
	var v := _vars()
	if not _active() or v.get(k, false):
		return
	v[k] = true
	_refresh()


func _refresh() -> void:
	var Q = G.sys("quests")
	if Q:
		Q.refresh()
	S.save()


## anchors read every frame (copies taken once: the anchors never move)
func _anchor(id: String) -> Vector3:
	if not _fixed.has(id):
		_fixed[id] = S.anchor(id)
	return _fixed[id]


func _face(id: String) -> float:
	if _faces.is_empty():
		var raw = JSON.parse_string(FileAccess.get_file_as_string("res://assets/world/anchors.json")) if FileAccess.file_exists("res://assets/world/anchors.json") else null
		_faces["_"] = 0.0
		if raw is Dictionary and raw.get("anchors") is Dictionary:
			for k in ["walker", "bookstall", "flowerGirl"]:
				_faces[k] = float(raw.anchors.get(k, {}).get("face", 0.0))
	return float(_faces.get(id, 0.0))


func _height(x: float, z: float) -> float:
	var W = G.sys("world")
	return W.height_at(x, z) if W else 0.0


func _flat(a: Vector3, x: float, z: float) -> float:
	return Vector2(a.x - x, a.z - z).length()


func _npc_pos(id: String):
	var C = G.sys("cast")
	var p = C.pos_of(id) if C else null
	return p if p is Vector3 else null


func _act(name_s: String, face) -> void:
	var P = G.sys("player")
	if P == null:
		return
	if face is Vector3:
		P.play_action(name_s, {"face": face})
	else:
		P.play_action(name_s)


func _toast(key: String, icon: String, dur: float, text := "") -> void:
	var ui = G.sys("ui")
	if ui == null:
		return
	var o := {"dur": dur}
	if icon != "":
		o["icon"] = icon
	ui.toast(text if text != "" else G.t(key), o)


func _sfx(id: String, at = null) -> void:
	var a = G.sys("audio")
	if a and a.has_method("sfx"):
		a.sfx(id, {"pos": at} if at is Vector3 else {})


func _fade_ui(alpha: float, dur: float) -> void:
	var ui = G.sys("ui")
	if ui:
		ui.fade(alpha, dur, BLACK)


func _wait(sec: float) -> void:
	await get_tree().create_timer(sec, false).timeout


func _cam():
	return G.sys("camera")


## A scene takes the controls mid-flight: lift her a little so the broom does not settle and drop her off.
func _steady(P) -> void:
	if P.on_broom and P.broom:
		P.broom.vy = maxf(P.broom.vy, 2.5)


func _ellipse(x: float, z: float) -> float:
	var dx: float = x - _wood.x
	var dz: float = z - _wood.z
	return Vector2((dx * _wood.cs + dz * _wood.sn) / _wood.rx, (dz * _wood.cs - dx * _wood.sn) / _wood.rz).length()


func _lane_yaw(i: int) -> float:
	var a: Vector2 = LANE[i]
	var b: Vector2 = LANE[mini(LANE.size() - 1, i + 1)]
	return atan2(b.x - a.x, b.y - a.y)


## The web step whose state a step shares: the stage's answer for its own steps, else the step itself.
func like(id) -> String:
	if id == null:
		return ""
	return str(ext.like(str(id))) if ext and str(id).begins_with("c_") else str(id)


func handles(id: String) -> bool:
	return _active() and PLAYED.has(id)


func bouquet():
	return _held_who


func _hold(who) -> void:
	_held_who = who


# ---- step bookkeeping ------------------------------------------------------------------------------------------------

func reset(id: String, restore := false) -> void:
	if ext == null and S and S.get("layer"):
		ext = S.layer.module("ep3")
	_key = id if _active() else ""
	_like = like(_key)
	_clock = 0.0
	guard_left = false
	_leaving.t = -1.0
	_walker.t = -1.0
	_told.clear()
	snag.on = false
	var done := _done()
	if _key != "":
		_build()
	if _built:
		_branch.visible = false
		var v := _vars()
		for gl in glints:
			var on: bool = _key == "canopy" and not (v.get("glints") is Dictionary and v.glints.has(str(gl.i)))
			gl.node.visible = on
			if on:
				gl.y = _height(gl.x, gl.z)
				gl.node.global_position = Vector3(gl.x, gl.y, gl.z)
		_bunch.visible = false
	# the field: bright and saturated on the first visit, faded and drooping from the return on (and ever after)
	_fade_want = 1.0 if (_key != "" and GREY.has(_like)) or done else 0.0
	# the bouquet: in the girl's lap while she talks, then with Elaina until she gives it up at the gate
	_hold("elaina" if BOUQUET_STEPS.has(_like) else null)
	if ext:
		_hold(ext.bouquet_holder(_key, _held_who))
	# the girl and her brother are dressed for the step on their next spawn
	var C = G.sys("cast")
	if C and (_key == "grey" or (restore and GREY.has(_like))):
		C.respawn("flowerGirl")
		C.respawn("brother")
	if _key == "paper" or done:
		_build_stall()
	if _stall:
		_stall.visible = _key == "paper" or done
	if _key == "paper" and (not restore or not _vars().get("moved", false)):
		_half_year(restore)


func tick(dt: float) -> void:
	var id: String = S.current_id() if _active() else ""
	if _key == null or _key != id:
		reset(id)
	_clock += dt
	# the field's colour (the world applies it to the sea's chunks as they load)
	if _fade_had != _fade_want:
		var W = G.sys("world")
		if W and W.has_method("set_fade"):
			W.set_fade(SEA_HEADS, _fade_want, _heads_how)
			W.set_fade(SEA_STEMS, _fade_want, _stems_how)
			_fade_had = _fade_want
			fade = _fade_had
	if _built:
		_follow()
		if snag.wob > 0.0:
			snag.wob = maxf(0.0, snag.wob - dt * 1.4)
			_sway.rotation = Vector3(sin(_clock * 21.0) * 0.05 * snag.wob, 0.0, sin(_clock * 17.0) * 0.04 * snag.wob)
		if wake > 0.0 or BRIGHT_PETALS.has(_like):
			_petal_wake()
	if _grey_on or GREY_TINT.has(_like):
		_grey_tint(dt)
	if _key == "":
		return
	if _leaving.t >= 0.0:
		_leaving_tick(dt)
	if _key == "rain":
		_walker_tick(dt)
	# the girl in the grey field stops moving once her pose has settled
	if _like == "grey" or _like == "field":
		_settle_girl(dt)
	if G.mode != "play":
		return
	var P = G.sys("player")
	if P == null:
		return
	var p: Vector3 = P.pos
	match _key:
		"canopy":
			_canopy(P)
			_ceiling(P, dt)
		"snag":
			_ceiling(P, dt)
			if snag.on:
				_snag_hold(P)
			elif not _vars().get("freed", false) and not S.busy and _flat(_anchor("snag"), p.x, p.z) < 6.0:
				_snag_start()
		"meadow":
			_ceiling(P, dt)
			if not _vars().get("seen", false) and not S.busy and Vector2(p.x - SEA.x, p.z - SEA.z).length() < SEA.y + 2.0:
				_reveal()
		"tour":
			_tour(P)
		"grey":
			if not _vars().get("arrived", false) and not S.busy and _flat(_anchor("flowerGirl"), p.x, p.z) < 55.0:
				_grey_arrive()


# ---- targets of the steps with several places to go -----------------------------------------------------------------

func targets(c):
	if not (c is Dictionary) or not (c.get("step") is Dictionary):
		return null
	var id := str(c.step.get("id", ""))
	var v: Dictionary = c.get("vars") if c.get("vars") is Dictionary else {}
	var out: Array = []
	if id == "canopy":
		for gl in glints:
			if not (v.get("glints") is Dictionary and v.glints.has(str(gl.i))):
				var y: float = gl.y if gl.y != 0.0 else _height(gl.x, gl.z)
				out.append(Vector3(gl.x, y + 3.6, gl.z))
	elif id == "tour":
		for s in tour:
			if not (v.get("spots") is Dictionary and v.spots.has(str(s.id))):
				out.append(Vector3(float(s.x), float(s.y) + 1.0, float(s.z)))
	elif id == "rain":
		var C = G.sys("cast")
		var n = C.get_npc("walker") if C else null
		if n and n.anchor != null:
			out.append(n.pos)
	return out if not out.is_empty() else null


# ---- the walk into the wood, the canopy, the snag --------------------------------------------------------------------

## The woods step is done at the wood's west edge: her thought, then she sinks under the canopy at the lane's mouth.
func enter_wood() -> void:
	if S.busy:
		return
	S.busy = true
	var ses: int = S.session
	await S.dialogue.play("woods")
	if ses != S.session:
		return
	var P = G.sys("player")
	var yaw := _lane_yaw(0)
	var x: float = LANE[0].x - sin(yaw) * 8.0
	var z: float = LANE[0].y - cos(yaw) * 8.0
	var gy := _height(x, z)
	if P and (P.pos.y - gy > CEIL - 2.0 or _flat(P.pos, x, z) > 30.0):
		P.set_control(false)
		_fade_ui(1.0, 0.45)
		await _wait(0.52)
		if ses != S.session:
			return
		P.put(Vector3(x, gy + (3.2 if P.on_broom else 0.05), z), not P.on_broom)
		P.yaw = yaw
		if P.on_broom and P.broom:
			P.broom.heading = yaw
			P.broom.course = yaw
			P.broom.speed = 0.0
		var cam = _cam()
		if cam:
			cam.snap()
		_fade_ui(0.0, 0.8)
		P.set_control(true)
	if ses == S.session:
		S.busy = false


func _canopy(P) -> void:
	var p: Vector3 = P.pos
	for gl in glints:
		if not gl.node.visible:
			continue
		var c: Color = gl.mat.albedo_color
		c.a = 0.6 + 0.4 * sin(_clock * 2.6 + gl.i)
		gl.mat.albedo_color = c
		if _flat(p, gl.x, gl.z) < GLINT_R and p.y - gl.y < CEIL + 1.0 and _mark("glints", str(gl.i)):
			gl.node.visible = false
			_burst(Vector3(gl.x, p.y + 0.4, gl.z), Color("fff0c0"), 0.55)
			_sfx("ui_chime")
			_toast("story.ui.glint", "sun", 1.8)


## The closed canopy: she cannot climb out of the wood until it opens on the flower sea.
func _ceiling(P, dt: float) -> void:
	var p: Vector3 = P.pos
	if _ellipse(p.x, p.z) > 0.95 or Vector2(p.x - SEA.x, p.z - SEA.z).length() < SEA.y + 12.0:
		return
	var lim := _height(p.x, p.z) + CEIL
	if p.y <= lim:
		return
	# pressed down softly from above (a player who came in high is not snapped through the crowns)
	P.body.global_position.y = maxf(lim, p.y - 14.0 * dt)
	if P.on_broom and P.broom:
		P.broom.vy = minf(P.broom.vy, 0.0)
	elif P.vel.y > 0.0:
		P.vel.y = 0.0
	if not _told.has("ceiling"):
		_told["ceiling"] = true
		_toast("story.ui.ceiling", "", 2.6)


func _snag_start() -> void:
	var P = G.sys("player")
	if S.busy or P == null:
		return
	S.busy = true
	var ses: int = S.session
	snag.on = true
	snag.pin = P.pos
	snag.dir = Vector3(LANE[4].x - LANE[2].x, 0.0, LANE[4].y - LANE[2].y).normalized()
	snag.perp = Vector3(-snag.dir.z, 0.0, snag.dir.x)
	if P.on_broom and P.broom:
		P.broom.speed = 0.0
		P.broom.strafe = 0.0
		P.broom.vy = 0.0
	P.vel = Vector3.ZERO
	_steady(P)
	# the branch reaches in from her left, its tip at the brim of her hat
	var a: Vector3 = P.pos + Vector3(0, 1.75, 0)
	var rig = P.actor
	if rig and rig.skeleton:
		var hb: int = rig.skeleton.find_bone(BONE.head)
		if hb >= 0:
			a = (rig.skeleton.global_transform * rig.skeleton.get_bone_global_pose(hb)).origin + Vector3(0, 0.2, 0)
	a += snag.dir * 0.12
	var b: Vector3 = a + snag.perp * 2.45 + Vector3(0, 1.3, 0)
	_branch.global_position = b
	_branch.quaternion = Quaternion(Vector3.UP, (a - b).normalized())
	_branch.visible = true
	snag.wob = 1.0
	_sfx("hit_body", P.pos)
	await S.dialogue.play("snag")
	if ses != S.session:
		return
	_toast("", "", 4.5, S.fill(G.t("story.ui.snagged")))
	S.busy = false


## Held by the hat: forward is blocked, she can back off along the lane (and is freed 1.6 m back).
func _snag_hold(P) -> void:
	var pin: Vector3 = snag.pin
	var dir: Vector3 = snag.dir
	var perp: Vector3 = snag.perp
	var p: Vector3 = P.pos
	var d := p - pin
	var along := d.x * dir.x + d.z * dir.z
	var lat := d.x * perp.x + d.z * perp.z
	var np := p
	if along > 0.35:
		np += dir * (0.35 - along)
		if P.on_broom and P.broom and P.broom.speed > 0.0:
			P.broom.speed = 0.0
		snag.wob = minf(1.0, snag.wob + 0.08)
	if absf(lat) > 0.7:
		np += perp * (signf(lat) * 0.7 - lat)
	if np.y > pin.y + 0.5:
		np.y = pin.y + 0.5
		if P.on_broom and P.broom:
			P.broom.vy = minf(P.broom.vy, 0.0)
	if np != p:
		P.body.global_position = np
	if along < -1.6 and not S.busy:
		_snag_free()


func _snag_free() -> void:
	snag.on = false
	snag.wob = 1.6
	S.busy = true
	var ses: int = S.session
	_sfx("ui_chime")
	_toast("story.ui.freed", "item", 2.4)
	await S.dialogue.play("snagFree")
	if ses == S.session:
		_flag("freed")
		S.busy = false


# ---- the flower sea opens out ------------------------------------------------------------------------------------------

func _reveal() -> void:
	var P = G.sys("player")
	if S.busy or P == null:
		return
	S.busy = true
	var ses: int = S.session
	if P.on_broom and P.broom:
		P.broom.speed = minf(P.broom.speed, 5.0)
	P.set_control(false)
	_steady(P)
	# the camera swings out over the wood's open edge beside her and climbs: she sits low in the frame and the bands of
	# colour open out ahead of her across the clearing (behind her the crowns close in, so it never goes there)
	var p: Vector3 = P.pos
	var u := Vector2(SEA.x - p.x, SEA.z - p.z)
	u /= maxf(1.0, u.length())
	var cx := p.x - u.x * 3.0 + u.y * 8.0
	var cz := p.z - u.y * 3.0 - u.x * 8.0
	var lx := p.x + u.x * 26.0
	var lz := p.z + u.y * 26.0
	var cam = _cam()
	if cam:
		await cam.cinematic(Vector3(cx, maxf(p.y, _height(cx, cz)) + 9.0, cz), Vector3(lx, _height(lx, lz) + 0.5, lz), 2.4)
	if ses != S.session:
		return
	await S.dialogue.play("meadow", {"cam": false, "keep_cam": true})
	if ses != S.session:
		return
	if cam:
		cam.release()
	_flag("seen")
	S.busy = false
	P.set_control(true)


## Petals stirred up behind the broom over the bright sea (meadow, girl, crown).
func _petal_wake() -> void:
	var P = G.sys("player")
	var emit := 0.0
	if P and P.on_broom and P.broom and BRIGHT_PETALS.has(_like) and _fade_had == 0.0:
		var p: Vector3 = P.pos
		var sp := absf(P.broom.speed)
		if sp > 3.5 and Vector2(p.x - SEA.x, p.z - SEA.z).length() < SEA.y - 2.0 and p.y - _height(p.x, p.z) < 3.8:
			emit = minf(60.0, sp * 3.2)
			var fx := sin(P.yaw)
			var fz := cos(P.yaw)
			_petals.global_position = Vector3(p.x - fx * 0.9, _height(p.x, p.z) + 0.7, p.z - fz * 0.9)
			_petals.direction = Vector3(-fx * 1.2, 2.5, -fz * 1.2).normalized()
	wake = emit
	if _petals.emitting != (emit > 0.0):
		_petals.emitting = emit > 0.0


# ---- 塔冠之国: the young guard walks off, the tour, the night ----------------------------------------------------------

func _leave() -> void:
	var C = G.sys("cast")
	var n = C.get_npc("youngGuard") if C else null
	if n == null or n.anchor == null:
		guard_left = true
		return
	_leaving.t = 0.0
	_leaving.from = n.pos
	# through the north gate into the town (gate at CROWN.r north of the centre)
	_leaving.to = Vector3(float(CROWN.x), float(CROWN.y), float(CROWN.z) - float(CROWN.r) + 6.0)
	n.pose = "walk"
	C.set_pose("youngGuard", "walk")


func _leaving_tick(dt: float) -> void:
	var C = G.sys("cast")
	if C == null:
		return
	_leaving.t += dt
	var from: Vector3 = _leaving.from
	var to: Vector3 = _leaving.to
	var k := minf(1.0, _leaving.t * 1.35 / maxf(0.01, from.distance_to(to)))
	var p := from.lerp(to, k)
	p.y = S.ground(p.x, p.z, float(CROWN.y) + 1.0)
	C.walk_pose("youngGuard", p, atan2(to.x - from.x, to.z - from.z))
	if k >= 1.0:
		_leaving.t = -1.0
		guard_left = true
		C.stage(true)


func _tour(P) -> void:
	var p: Vector3 = P.pos
	var v := _vars()
	for s in tour:
		if S.busy or (v.get("spots") is Dictionary and v.spots.has(str(s.id))):
			continue
		if _flat(p, float(s.x), float(s.z)) < 4.5 and absf(p.y - float(s.y)) < 4.0:
			_tour_stop(s)


func _tour_stop(s: Dictionary) -> void:
	S.busy = true
	var ses: int = S.session
	var P = G.sys("player")
	P.set_control(false)
	if P.on_broom and P.broom:
		P.broom.speed = 0.0
	_steady(P)
	var at := Vector3(float(s.x), float(s.y), float(s.z))
	var cam = _cam()
	if cam:
		await cam.cinematic(at + Vector3(s.view[0], s.view[1], s.view[2]), at + Vector3(s.look[0], s.look[1], s.look[2]), 1.4)
	if ses != S.session:
		return
	await S.dialogue.play("tour_" + str(s.id), {"cam": false, "keep_cam": true})
	if ses != S.session:
		return
	if cam:
		cam.release()
	_mark("spots", str(s.id))
	_toast("story.ui.tour." + str(s.id), "map", 2.4)
	S.busy = false
	P.set_control(true)


## The inn: lying on the bed, counting the boards of the ceiling until the morning.
func _rest(ok: Callable) -> void:
	var b: Vector3 = S.anchor("crownBed")
	_fade_ui(1.0, 0.4)
	await _wait(0.45)
	if not ok.call():
		_fade_ui(0.0, 0.4)
		return
	var cam = _cam()
	if cam:
		cam.cinematic(Vector3(b.x, b.y + 0.8, b.z), Vector3(b.x + 0.5, b.y + 6.0, b.z + 1.4), 0.0, "inOut", true)
	_fade_ui(0.0, 0.9)
	await S.dialogue.play("inn", {"cam": false, "keep_cam": true})
	if not ok.call():
		return
	if S.beats:
		S.beats.hour("dawn", true)
	await _wait(0.5)
	if cam:
		cam.release()


# ---- the return: the grey field --------------------------------------------------------------------------------------

func _grey_arrive() -> void:
	var P = G.sys("player")
	S.busy = true
	var ses: int = S.session
	if P.on_broom and P.broom:
		P.broom.speed = minf(P.broom.speed, 4.0)
	P.set_control(false)
	_steady(P)
	var g: Vector3 = S.anchor("flowerGirl")
	var p: Vector3 = P.pos
	var c := Vector3(g.x - p.x, 0.0, g.z - p.z).normalized()
	var cam = _cam()
	if cam:
		await cam.cinematic(Vector3(p.x - c.x * 5.0, maxf(p.y, g.y) + 7.0, p.z - c.z * 5.0), Vector3(g.x, g.y + 0.6, g.z), 2.2)
	if ses != S.session:
		return
	await S.dialogue.play("grey", {"cam": false, "keep_cam": true})
	if ses != S.session:
		return
	if cam:
		cam.release()
	_flag("arrived")
	S.busy = false
	P.set_control(true)


func _settle_girl(dt: float) -> void:
	var C = G.sys("cast")
	var g = C.get_npc("flowerGirl") if C else null
	if g == null or g.actor == null or not g.still:
		return
	g.age += dt
	var tree: AnimationTree = g.actor.tree
	if g.age > 1.2 and tree and tree.callback_mode_process != AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL:
		tree.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL


## The grey grade: eased in near the field from the return on (grey, field, the rain beyond), fading with distance as she
## flies off; handed back to the sky's own grade after.
func _grey_tint(dt: float) -> void:
	var sky = G.sys("sky")
	var P = G.sys("player")
	var want := 0.0
	if GREY_TINT.has(_like) and P:
		want = 1.0 - smoothstep(SEA.y + 90.0, SEA.y + 280.0, Vector2(P.pos.x - SEA.x, P.pos.z - SEA.z).length())
	_grey_k += (want - _grey_k) * minf(1.0, dt * 0.7)
	var hook: bool = sky != null and sky.has_method("set_custom_grade")
	if want == 0.0 and _grey_k < 0.01:
		_grey_k = 0.0
		grey = 0.0
		if _grey_on:
			_grey_on = false
			if hook:
				sky.set_custom_grade({}, 0.0)
		return
	_grey_on = true
	grey = _grey_k
	if hook:
		sky.set_custom_grade(GREY_GRADE, _grey_k)


# ---- the walker in the rain -----------------------------------------------------------------------------------------------

func _walker_tick(dt: float) -> void:
	var C = G.sys("cast")
	var P = G.sys("player")
	var n = C.get_npc("walker") if C else null
	if n == null or n.anchor == null or P == null:
		return
	if _walker.t < 0.0:
		if _flat(n.pos, P.pos.x, P.pos.z) > 170.0:
			return
		_walker.t = 0.0
		_walker.from = S.anchor("walker")
		_walker.yaw = _face("walker")
		_walker.dir = Vector3(sin(_walker.yaw), 0.0, cos(_walker.yaw))
	_walker.t += dt
	var from: Vector3 = _walker.from
	var p: Vector3 = from + _walker.dir * minf(120.0, _walker.t * 0.6)
	p.y = _height(p.x, p.z)
	C.walk_pose("walker", p, _walker.yaw)
	if G.mode == "play" and not S.busy and not _vars().get("passed", false) and _flat(p, P.pos.x, P.pos.z) < 30.0:
		_pass_walker(n)


func _pass_walker(n) -> void:
	var P = G.sys("player")
	S.busy = true
	var ses: int = S.session
	P.set_control(false)
	_steady(P)
	var w: Vector3 = n.pos
	var d: Vector3 = _walker.dir
	var cam = _cam()
	if cam:
		# over the tall grass of the slope before him
		var lens := Vector3(w.x + d.x * 6.0 - d.z * 3.0, w.y + 1.3, w.z + d.z * 6.0 + d.x * 3.0)
		lens.y = maxf(lens.y, _height(lens.x, lens.z) + 2.0)
		await cam.cinematic(lens, Vector3(w.x + d.x * 2.5, w.y + 1.0, w.z + d.z * 2.5), 1.3)
	if ses != S.session:
		return
	await S.dialogue.play("walker", {"cam": false, "keep_cam": true})
	if ses != S.session:
		return
	if cam:
		cam.release()
	_flag("passed")
	S.busy = false
	P.set_control(true)


# ---- half a year on ---------------------------------------------------------------------------------------------------

func _half_year(restore: bool) -> void:
	var a: Vector3 = S.anchor("bookstall")
	var f := _face("bookstall")
	var P = G.sys("player")
	if restore and P and _flat(a, P.pos.x, P.pos.z) < 250.0:
		_flag("moved")
		return
	var ses: int = S.session
	S.busy = true
	if P:
		P.set_control(false)
	if not restore:
		_fade_ui(1.0, 0.8)
		await _wait(0.9)
	else:
		_fade_ui(1.0, 0.0)
	if ses != S.session:
		return
	if P:
		if P.on_broom:
			P.dismount_broom("ground")
		P.put(Vector3(a.x + sin(f) * 7.5, a.y, a.z + cos(f) * 7.5), true)
		P.yaw = f + PI
	if S.beats:
		S.beats.hour("afternoon", false)
	var cam = _cam()
	if cam:
		cam.snap()
	var ui = G.sys("ui")
	if ui:
		ui.banner(G.t("story.ui.halfYear"), "")
	await _wait(1.4)
	if ses != S.session:
		return
	_fade_ui(0.0, 1.4)
	_flag("moved")
	S.busy = false
	if P:
		P.set_control(true)


# ---- the talk and look steps (story.gd interact) ----------------------------------------------------------------------

func play(step: Dictionary, ok: Callable) -> void:
	var id := str(step.id)
	var P = G.sys("player")
	if id == "inn":
		await _rest(ok)
		return
	if id == "field":
		if P:
			P.play_action("interact", {"face": S.target(step)})
		await S.dialogue.play("field", {"npc": "brother"})
		if ok.call() and P and not P.on_broom and not (ext and ext.stays("field")):
			P.mount_broom()
		return
	if id == "paper":
		await S.dialogue.play("paper", {"npc": "bookseller"})
		if not ok.call():
			return
		var ui = G.sys("ui")
		if ui and ui.has_method("show_newspaper"):
			await ui.show_newspaper()
		if not ok.call():
			return
		await S.dialogue.play("paperEnd", {"npc": "bookseller"})
		return
	await S.dialogue.play(id, {"npc": str(step.get("npc", ""))})
	if not ok.call():
		return
	if id == "girl":
		_toast("story.ui.bouquet", "item", 3.0)
	if id == "contraband" and not (ext and ext.stays("contraband")):
		_hold(null)
		_toast("story.ui.handover", "item", 3.0)


# ---- episode-cast spawn: the girl and her brother in the grey field ----------------------------------------------------

## The cast calls this for every member it spawns (recolor(re, hex) sets a cel slot outright). In the grey steps the girl
## gets pale green-grey skin, vines on chest, neck, arms and thighs, faint spots, a huge red bloom round her waist, no
## blinking and no turning, and her pose stops once it has settled; her brother's legs get vines. Nothing graphic.
func dress(n, recolor: Callable) -> void:
	var rig = n.actor
	if rig == null or rig.skeleton == null:
		return
	var Q = G.sys("quests")
	if Q == null or not Q.is_active("flowers") or not GREY.has(like(S.current_id())):
		return
	if n.id == "flowerGirl":
		n.still = true
		n.age = 0.0
		rig.blink_enabled = false
		rig.fidgets = false
		rig.set_expression("surprised", 0.18)
		recolor.call("^(Face|Body)$", 0xd3dcbf)
		_build_vines()
		_vine(rig, "upperChest", "chest", "y", 0.15, 6)
		_vine(rig, "neck", "neck", "y", 0.065, 2)
		for side in ["L", "R"]:
			_vine(rig, "arm" + side, "upper", "x", 0.06, 4)
			_vine(rig, "fore" + side, "arm", "x", 0.048, 4)
			_vine(rig, "thigh" + side, "thigh", "-y", 0.085, 4)
		# faint spots: cheeks, throat, the backs of the hands
		for s in [["head", Vector3(0.045, 0.045, 0.075), 0.022], ["head", Vector3(-0.05, 0.03, 0.07), 0.017],
				["head", Vector3(0.0, 0.11, 0.08), 0.015], ["neck", Vector3(0.02, 0.04, 0.045), 0.018],
				["foreL", Vector3(0.12, 0.03, 0.03), 0.022], ["foreR", Vector3(-0.1, 0.035, 0.03), 0.02]]:
			var d := MeshInstance3D.new()
			d.mesh = _sphere
			d.material_override = _spot_mat()
			d.scale = Vector3(s[2], s[2] * 0.8, s[2] * 0.35)
			d.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			_on_bone(rig, d, s[0], s[1])
		_on_bone(rig, _bloom.duplicate(), "hips", Vector3(0, -0.05, 0.08))
	elif n.id == "brother":
		n.still = true
		_build_vines()
		for b in [["thighL", "thigh", 0.085], ["thighR", "thigh", 0.085], ["kneeL", "shin", 0.06], ["kneeR", "shin", 0.06]]:
			_vine(rig, b[0], b[1], "-y", b[2], 4)


func _on_bone(rig, node: Node3D, key: String, pos := Vector3.ZERO) -> bool:
	var bn: String = BONE.get(key, key)
	if rig.skeleton.find_bone(bn) < 0:
		node.free()
		return false
	rig.attach(node, bn, pos, node.rotation)
	return true


func _vine(rig, bone: String, kind: String, axis: String, r: float, leaves: int) -> void:
	var o := MeshInstance3D.new()
	o.mesh = _vines[kind]
	o.material_override = _mat(0x46683a, "paint")
	for k in leaves:
		var u := (float(k) / float(leaves - 1) - 0.5) * 0.3
		var a := k * 2.1
		var l := MeshInstance3D.new()
		l.mesh = _sphere
		l.material_override = o.material_override
		l.scale = Vector3(0.032, 0.007, 0.02)
		var rr := r + 0.01
		if axis == "x":
			l.position = Vector3(u, cos(a) * rr, sin(a) * rr)
		else:
			l.position = Vector3(cos(a) * rr, -u if axis == "-y" else u, sin(a) * rr)
		l.rotation = Vector3(a, a * 0.7, 0.4)
		o.add_child(l)
	_on_bone(rig, o, bone)


# ---- props ------------------------------------------------------------------------------------------------------------

func _mat(hex: int, surface: String) -> Material:
	var k := "%x_%s" % [hex, surface]
	if not _mats.has(k):
		_mats[k] = Look.toon(Color.hex((hex << 8) | 0xff), {"surface": surface})
	return _mats[k]


func _spot_mat() -> Material:
	if not _mats.has("spot"):
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.albedo_color = Color(Color("9fc08a"), 0.5)
		m.render_priority = 1
		_mats["spot"] = m
	return _mats["spot"]


func _mesh(parent: Node3D, mesh: Mesh, m: Material, pos := Vector3.ZERO, sc := Vector3.ONE) -> MeshInstance3D:
	var o := MeshInstance3D.new()
	o.mesh = mesh
	o.material_override = m
	o.position = pos
	o.scale = sc
	parent.add_child(o)
	return o


func _burst(p: Vector3, color: Color, k: float) -> void:
	var fx = G.sys("fx")
	if fx and fx.has_method("burst"):
		fx.burst("summon", p, {"color": color, "scale": k})


func _build() -> void:
	if _built:
		return
	_built = true
	_root = Node3D.new()
	_root.name = "journey_flowers_beats"
	(G.world_root if G.world_root else self).add_child(_root)
	_sphere = SphereMesh.new()
	_sphere.radius = 1.0
	_sphere.height = 2.0
	_sphere.radial_segments = 10
	_sphere.rings = 7
	_cyl = CylinderMesh.new()
	_cyl.top_radius = 1.0
	_cyl.bottom_radius = 1.0
	_cyl.height = 1.0
	_cyl.radial_segments = 7
	_cyl.rings = 1
	_box = BoxMesh.new()
	_bouquet = _make_bouquet()
	_bunch = _make_bouquet()
	_build_branch()
	_build_glints()
	_build_petals()


## Her flowers wrapped in the girl's shawl, knotted at the stems (held against the chest).
func _make_bouquet() -> Node3D:
	var g := Node3D.new()
	g.name = "bouquet"
	var shawl := CylinderMesh.new()
	shawl.top_radius = 0.15
	shawl.bottom_radius = 0.06
	shawl.height = 0.34
	shawl.radial_segments = 10
	shawl.rings = 1
	_mesh(g, shawl, _mat(0xeae4d0, "cloth"))
	_mesh(g, _sphere, _mat(0xc85a5e, "cloth"), Vector3(0, -0.16, 0), Vector3(0.07, 0.05, 0.07))
	var petal := [0xd8303a, 0x4f6fd0, 0xf0c43a]
	for i in 17:
		var a := i * 2.39996
		var r := 0.04 + 0.1 * sqrt(i / 17.0)
		var x := cos(a) * r
		var z := sin(a) * r
		var y := 0.2 + 0.07 * (1.0 - r / 0.14)
		_mesh(g, _cyl, _mat(0x5d8a3e, "paint"), Vector3(x * 0.8, y - 0.06, z * 0.8), Vector3(0.007, 0.12, 0.007))
		_mesh(g, _sphere, _mat(petal[i % 3], "paint"), Vector3(x, y, z), Vector3(0.045, 0.028, 0.045))
	g.visible = false
	_root.add_child(g)
	return g


## The branch that hooks her hat: a bough with four twigs, leaves along both (its base at the node, its tip up +y).
func _build_branch() -> void:
	_branch = Node3D.new()
	_branch.name = "snag_branch"
	_sway = Node3D.new()
	_branch.add_child(_sway)
	var wood := _mat(0x5b4532, "wood")
	var leaf := _mat(0x4f7a3a, "paint")
	var L := 2.8
	var bough := CylinderMesh.new()
	bough.top_radius = 0.018
	bough.bottom_radius = 0.055
	bough.height = L
	bough.radial_segments = 7
	_mesh(_sway, bough, wood, Vector3(0, L / 2.0, 0))
	for t in [[0.9, 0.9, 0.7], [1.6, -1.1, 0.55], [2.2, 0.7, 0.45], [2.6, -0.5, 0.3]]:
		var tw := Node3D.new()
		tw.position.y = t[0]
		tw.rotation.z = t[1]
		_sway.add_child(tw)
		var twig := CylinderMesh.new()
		twig.top_radius = 0.008
		twig.bottom_radius = 0.018
		twig.height = t[2]
		twig.radial_segments = 5
		_mesh(tw, twig, wood, Vector3(0, t[2] / 2.0, 0))
		for k in 4:
			var o := _mesh(tw, _sphere, leaf, Vector3(0.05 if k % 2 else -0.05, t[2] * (0.35 + k * 0.18), 0.02), Vector3(0.07, 0.012, 0.045))
			o.rotation.z = 0.6 if k % 2 else -0.6
	for k in 6:
		_mesh(_sway, _sphere, leaf, Vector3(0.06 if k % 2 else -0.06, 1.2 + k * 0.26, 0), Vector3(0.08, 0.012, 0.05))
	_branch.visible = false
	_root.add_child(_branch)


## The light shafts under the canopy: bright where they leave the leaves, thinning toward the floor, a glint at 3.6 m.
func _build_glints() -> void:
	var shaft := CylinderMesh.new()
	shaft.top_radius = 1.1
	shaft.bottom_radius = 2.3
	shaft.height = 18.0
	shaft.radial_segments = 14
	shaft.rings = 1
	shaft.cap_top = false
	shaft.cap_bottom = false
	var sg := Gradient.new()
	sg.offsets = PackedFloat32Array([0.0, 0.12, 0.55, 1.0])
	sg.colors = PackedColorArray([Color8(255, 250, 225, 0), Color8(255, 248, 220, 217), Color8(255, 240, 200, 102), Color8(255, 236, 190, 0)])
	var st := GradientTexture2D.new()
	st.gradient = sg
	st.width = 16
	st.height = 128
	st.fill_from = Vector2(0, 0)
	st.fill_to = Vector2(0, 1)
	var sm := StandardMaterial3D.new()
	sm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	sm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	sm.cull_mode = BaseMaterial3D.CULL_DISABLED
	sm.albedo_texture = st
	sm.albedo_color = Color(Color("fff0c8"), 0.5)
	var gg := Gradient.new()
	gg.offsets = PackedFloat32Array([0.0, 0.3, 1.0])
	gg.colors = PackedColorArray([Color8(255, 252, 230, 255), Color8(255, 236, 170, 140), Color8(255, 226, 150, 0)])
	var gt := GradientTexture2D.new()
	gt.gradient = gg
	gt.width = 64
	gt.height = 64
	gt.fill = GradientTexture2D.FILL_RADIAL
	gt.fill_from = Vector2(0.5, 0.5)
	gt.fill_to = Vector2(1.0, 0.5)
	var quad := QuadMesh.new()
	quad.size = Vector2(2.2, 2.2)
	for gl in glints:
		var g := Node3D.new()
		g.name = "glint_%d" % gl.i
		var sh := _mesh(g, shaft, sm, Vector3(0, 9, 0))
		sh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var gm := StandardMaterial3D.new()
		gm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		gm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		gm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		gm.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		gm.albedo_texture = gt
		gm.albedo_color = Color("fff2c4")
		var sp := _mesh(g, quad, gm, Vector3(0, 3.6, 0))
		sp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		g.visible = false
		_root.add_child(g)
		gl.node = g
		gl.mat = gm


## The wake: loose petals (FlowerSea.petals: curved, lit, tumbling, 2.2–4.6 cm) in the sea's colours; chapter three's
## client (ep3_flowersea.gd) re-colours them by the band under the broom.
func _build_petals() -> void:
	var q: Dictionary = G.quality if G.quality is Dictionary else {}
	var n: int = 50 if q.get("mobile", false) else (70 if q.get("name", "") == "low" else (140 if q.get("name", "") in ["high", "ultra"] else 100))
	_petals = CPUParticles3D.new()
	_petals.name = "petal_wake"
	_petals.amount = n
	_petals.lifetime = 3.0
	_petals.lifetime_randomness = 0.4   # 1.8 .. 3 s, as the web's
	_petals.local_coords = false
	_petals.emitting = false
	_petals.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	_petals.emission_box_extents = Vector3(0.8, 0.2, 0.8)
	_petals.direction = Vector3.UP
	_petals.spread = 40.0
	_petals.initial_velocity_min = 1.6
	_petals.initial_velocity_max = 3.4
	_petals.gravity = Vector3(0, -1.3, 0)
	_petals.damping_min = 0.6
	_petals.damping_max = 1.2
	_petals.color_initial_ramp = FlowerSea.band_gradient([Color("e0414a"), Color("5a7ee0"), Color("f4cc44"), Color("f6efe4")])
	FlowerSea.petals(_petals, 0.022, 0.046)
	_root.add_child(_petals)


## The bouquet against the chest of whoever holds it, the walker's bunch on his: placed on the bone each frame (the cast
## frees its rigs when they leave the range, the props stay).
func _follow() -> void:
	var who = _held_who
	var rig = null
	if who != null:
		if who == "elaina":
			var P = G.sys("player")
			rig = P.actor if P else null
		else:
			var C = G.sys("cast")
			rig = C.actor(who) if C else null
	_place_on(_bouquet, rig, BOUQUET_XF)
	if _like == "rain":   # the rain step and the client steps that share its state (c_e3_flyon): the walker keeps his bunch
		var C = G.sys("cast")
		_place_on(_bunch, C.actor("walker") if C else null, BUNCH_XF)
	elif _bunch.visible:
		_bunch.visible = false


func _place_on(node: Node3D, rig, xf: Transform3D) -> void:
	if rig == null or not is_instance_valid(rig) or rig.skeleton == null or not rig.is_inside_tree():
		if node.visible:
			node.visible = false
		return
	var sk: Skeleton3D = rig.skeleton
	var id := sk.get_instance_id()
	if not _bones.has(id):
		var b := sk.find_bone(BONE.upperChest)
		_bones[id] = b if b >= 0 else sk.find_bone(BONE.chest)
	var bi: int = _bones[id]
	if bi < 0:
		node.visible = false
		return
	node.global_transform = sk.global_transform * sk.get_bone_global_pose(bi) * xf
	node.visible = true


## The bookstall (half a year on): a trestle under a striped awning, books in stacks and rows, the paper under a stone.
func _build_stall() -> void:
	if _stall or G.sys("world") == null:
		return
	if not _built:
		_build()
	var a: Vector3 = S.anchor("bookstall")
	var f := _face("bookstall")
	_stall = Node3D.new()
	_stall.name = "bookstall"
	_root.add_child(_stall)
	var x := a.x + sin(f) * 1.1
	var z := a.z + cos(f) * 1.1
	_stall.global_position = Vector3(x, _height(x, z), z)
	_stall.rotation.y = f
	var plank := _mat(0x7a5a3c, "wood")
	var cloth := _mat(0x8a5a7a, "cloth")
	var cloth2 := _mat(0xefe6d6, "cloth")
	var paper := _mat(0xf1ead8, "paper")
	_mesh(_stall, _box, plank, Vector3(0, 0.86, 0), Vector3(2.2, 0.08, 0.85))
	for lx in [-1.0, 1.0]:
		for lz in [-0.35, 0.35]:
			_mesh(_stall, _box, plank, Vector3(lx, 0.43, lz), Vector3(0.07, 0.86, 0.07))
	for px in [-1.12, 1.12]:
		for pz in [-0.42, 0.42]:
			_mesh(_stall, _box, plank, Vector3(px, 1.12, pz), Vector3(0.05, 2.25, 0.05))
	_mesh(_stall, _box, cloth, Vector3(0, 2.3, 0.08), Vector3(2.5, 0.04, 1.2)).rotation.x = -0.18
	for i in 5:
		_mesh(_stall, _box, cloth2 if i % 2 else cloth, Vector3(-1.0 + i * 0.5, 2.31, 0.08), Vector3(0.5, 0.045, 1.21)).rotation.x = -0.18
	var spines := [0x6a3a2e, 0x2e4a6a, 0x5a6a3a, 0x8a6a3a, 0x4a3a5a, 0x7a2e3a]
	for i in 9:
		_mesh(_stall, _box, _mat(spines[i % 6], "cloth"), Vector3(-0.95 + i * 0.075, 1.02 + (i % 2) * 0.025, -0.18),
			Vector3(0.05 + (i % 3) * 0.012, 0.24 + (i % 2) * 0.05, 0.17))
	for i in 4:
		_mesh(_stall, _box, _mat(spines[(i + 2) % 6], "cloth"), Vector3(0.0, 0.925 + i * 0.05, -0.12), Vector3(0.24, 0.05, 0.18)).rotation.y = i * 0.2
	for i in 6:
		_mesh(_stall, _box, paper, Vector3(0.62, 0.91 + i * 0.012, 0.12), Vector3(0.42, 0.012, 0.3)).rotation.y = 0.04 if i % 2 else -0.05
	_mesh(_stall, _sphere, _mat(0x9a9488, "stone"), Vector3(0.62, 0.99, 0.12), Vector3(0.07, 0.045, 0.06))
	_stall.visible = false


## The vines (helix tubes round a limb) and the great red bloom, built once and shared by every dressing.
func _build_vines() -> void:
	if not _vines.is_empty():
		return
	if not _built:
		_build()
	_vines = {"chest": _helix(0.42, 0.15, 2.3, "y", 0.0), "neck": _helix(0.12, 0.065, 1.5, "y", 1.0),
		"arm": _helix(0.26, 0.048, 2.6, "x", 0.0), "upper": _helix(0.26, 0.06, 2.0, "x", 2.0),
		"thigh": _helix(0.38, 0.085, 2.4, "-y", 0.0), "shin": _helix(0.36, 0.06, 2.6, "-y", 1.4)}
	# a cup of petals too big for any flower: outer ring spread wide, inner ring standing up round her waist
	_bloom = Node3D.new()
	_bloom.name = "bloom"
	var red := _mat(0xb3172b, "paint")
	var deep := _mat(0x7e0f22, "paint")
	for i in 13:
		var p := Node3D.new()
		p.rotation.y = TAU * i / 13.0
		_bloom.add_child(p)
		_mesh(p, _sphere, red, Vector3(0, 0.12, 0.6), Vector3(0.3, 0.05, 0.5)).rotation.x = -0.55
	for i in 9:
		var p := Node3D.new()
		p.rotation.y = TAU * (i + 0.5) / 9.0
		_bloom.add_child(p)
		_mesh(p, _sphere, deep if i % 2 else red, Vector3(0, 0.26, 0.3), Vector3(0.2, 0.04, 0.34)).rotation.x = -1.1
	_mesh(_bloom, _sphere, _mat(0x6a7a3a, "paint"), Vector3(0, -0.02, 0), Vector3(0.36, 0.08, 0.36))


func _helix(length: float, r: float, turns: float, axis: String, phase: float) -> ArrayMesh:
	var pts := PackedVector3Array()
	for i in 29:
		var k := i / 28.0
		var a := phase + k * turns * TAU
		var u := (k - 0.5) * length
		var c := cos(a) * r
		var s := sin(a) * r
		pts.append(Vector3(u, c, s) if axis == "x" else (Vector3(c, -u, s) if axis == "-y" else Vector3(c, u, s)))
	return _tube(pts, 0.011, 5)


## A thin tube along the points (outward faces wound clockwise, Godot's front).
static func _tube(pts: PackedVector3Array, r: float, sides: int) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := pts.size()
	for i in n:
		var t := (pts[mini(i + 1, n - 1)] - pts[maxi(i - 1, 0)]).normalized()
		var nx := t.cross(Vector3.UP if absf(t.y) < 0.9 else Vector3.RIGHT).normalized()
		var ny := t.cross(nx)
		for j in sides:
			var a := TAU * j / sides
			var d := nx * cos(a) + ny * sin(a)
			st.set_normal(d)
			st.add_vertex(pts[i] + d * r)
	for i in n - 1:
		for j in sides:
			var a := i * sides + j
			var b := i * sides + (j + 1) % sides
			st.add_index(a)
			st.add_index(a + sides)
			st.add_index(b)
			st.add_index(b)
			st.add_index(a + sides)
			st.add_index(b + sides)
	return st.commit()
