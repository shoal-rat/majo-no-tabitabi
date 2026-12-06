extends Node3D
## Fran's finale of the evaluation (web src/story/fran-meteor.js): once the spar has a result and she stands within
## 38 m of the trial ground, Fran gathers light at her wand, the camera pulls wide, a stone falls on the valley to the
## west and the trial lake is made (world.set_flooded(true), flag majo_trial_lake, event "journey:trial-impact"). Enter
## skips after 0.55 s (the impact still happens). A cutscene: G.mode "cutscene", her control off.
##   active · time · tick(dt) · reset()

const IMPACT_T := 4.8
const END_T := 9.1
const TRIAL_LAKE := Vector2(1725, -48)

var S
var shot = null        # {time, point, wide, impact, settle, returning}
var fx: Node3D
var focus: Node3D
var sparks: Array = []
var fall: Node3D
var coal: MeshInstance3D
var target: Node3D
var incoming: MeshInstance3D
var wave: Node3D
var flash: MeshInstance3D
var outer: MeshInstance3D
var foam: MeshInstance3D
var shards: MultiMeshInstance3D
var dust: MultiMeshInstance3D
var _lake := TRIAL_LAKE


func _init(story) -> void:
	S = story
	name = "finale"


var active: bool:
	get: return shot != null
var time: float:
	get: return float(shot.time) if shot else 0.0


func _ready() -> void:
	var raw = null
	if FileAccess.file_exists("res://assets/world/water.json"):
		raw = JSON.parse_string(FileAccess.get_file_as_string("res://assets/world/water.json"))
	if raw is Dictionary and raw.get("trialLake") is Dictionary:
		_lake = Vector2(float(raw.trialLake.x), float(raw.trialLake.z))


static func _flat(c: Color, alpha := false) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = c
	if alpha:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		m.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	return m


static func _mi(parent: Node3D, mesh: Mesh, mat: Material) -> MeshInstance3D:
	var o := MeshInstance3D.new()
	o.mesh = mesh
	o.material_override = mat
	o.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(o)
	return o


static func _sphere(r: float, seg := 6) -> SphereMesh:
	var m := SphereMesh.new()
	m.radius = r
	m.height = r * 2.0
	m.radial_segments = seg
	m.rings = maxi(2, seg / 2)
	return m


static func _ring(r: float) -> TorusMesh:
	var m := TorusMesh.new()
	m.inner_radius = r * 0.966
	m.outer_radius = r
	m.rings = 80
	m.ring_segments = 3
	return m


func _build() -> void:
	fx = Node3D.new()
	fx.name = "trial_meteor"
	(G.world_root if G.world_root else self).add_child(fx)
	focus = Node3D.new()
	fall = Node3D.new()
	wave = Node3D.new()
	target = Node3D.new()
	for n in [focus, fall, wave, target]:
		fx.add_child(n)
	var ember := _flat(Color("ffbe62"))
	var white := _flat(Color("ffefd0"))
	for i in 15:
		sparks.append(_mi(focus, _sphere(0.045 + (i % 3) * 0.012, 4), white if i % 3 else ember))
	var lit := StandardMaterial3D.new()
	lit.albedo_color = Color("6b453e")
	lit.roughness = 1.0
	coal = _mi(fall, _sphere(6.9, 8), lit)
	coal.scale = Vector3(1, 0.81, 0.85)
	var axis := Vector3(0.54, 1, -0.49).normalized()
	for i in 8:
		var a := i * 2.39996
		var off := 2.6 * sqrt(i / 8.0)
		var w := 2.1 + (i % 3) * 0.81
		var l := 19.0 + (i % 4) * 7.0
		var cone := CylinderMesh.new()
		cone.top_radius = 0.0
		cone.bottom_radius = w
		cone.height = l
		cone.radial_segments = 5
		var flame := _mi(fall, cone, ember if i % 3 else white)
		flame.quaternion = Quaternion(Vector3.UP, axis)
		flame.position = axis * (l * 0.43 + 3.5) + Vector3(cos(a) * off, 0, sin(a) * off)
		var hot := _mi(fall, _sphere(1.4, 4), ember)
		hot.position = Vector3(sin(a) * 5.7, cos(a) * 4.4, cos(2 * a) * 3.3)
	var flint := _flat(Color("ffd892"))
	for i in 12:
		var k := i / 11.0
		var a := i * 2.39996
		var rad := 2.8 + 4.7 * k
		var fleck := _mi(fall, _sphere(0.38 + 0.67 * (1.0 - k), 4), flint)
		fleck.position = axis * (5.0 + k * 46.0) + Vector3(sin(a) * rad, 0, cos(a) * rad)
		fleck.scale.y = 1.65
	flash = _mi(wave, _sphere(1.0, 12), _flat(Color(1.0, 0.906, 0.686, 0.0), true))
	incoming = _mi(target, _ring(34.0), _flat(Color(1.0, 0.804, 0.514, 0.65), true))
	outer = _mi(wave, _ring(1.0), _flat(Color(1.0, 0.898, 0.686, 1.0), true))
	foam = _mi(wave, _ring(1.0), _flat(Color(0.831, 0.961, 0.937, 1.0), true))
	shards = _cloud(_sphere(1.0, 5), _lit(Color("8d725b")), 34)
	dust = _cloud(_sphere(1.0, 6), _flat(Color(0.8, 0.698, 0.549, 0.4), true), 26)
	fx.visible = false


static func _lit(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = 1.0
	return m


func _cloud(mesh: Mesh, mat: Material, count: int) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = count
	var o := MultiMeshInstance3D.new()
	o.multimesh = mm
	o.material_override = mat
	o.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	wave.add_child(o)
	return o


func _cam(pos: Vector3, look: Vector3, dur: float) -> void:
	var cam = G.sys("camera")
	if cam and cam.has_method("cinematic"):
		cam.cinematic(pos, look, dur)


func _fran_pos() -> Vector3:
	var C = G.sys("cast")
	var n = C.get_npc("fran") if C else null
	return n.pos if n else S.anchor("franTrial")


func _start() -> void:
	if fx == null:
		_build()
	var w = G.sys("world")
	var point := Vector3(_lake.x, w.height_at(_lake.x, _lake.y) if w and w.has_method("height_at") else 0.0, _lake.y)
	shot = {"time": 0.0, "point": point, "wide": false, "impact": false, "settle": false, "returning": false}
	fx.visible = true
	focus.visible = true
	fall.visible = false
	target.visible = false
	wave.visible = false
	target.global_position = point + Vector3(0, 1.2, 0)
	G.mode = "cutscene"
	var P = G.sys("player")
	if P:
		P.set_control(false)
	var C = G.sys("cast")
	if C:
		C.gesture("fran", "cast_raise")
	var teacher := _fran_pos()
	_cam(teacher + Vector3(-2.65, 1.6, 3.5), teacher + Vector3(0, 1.38, 0), 0.36)
	var ui = G.sys("ui")
	if ui:
		var inp = G.sys("input")
		var touch: bool = inp != null and inp.get("touch") == true
		ui.toast(G.t("story.spar.valley", {"skip": G.t("story.spar.skipTouch" if touch else "story.spar.skipKey")}), {"dur": 3.3, "icon": "earth"})
	var A = G.sys("audio")
	if A:
		A.sfx("cast_earth", {"pos": teacher, "vol": 0.7})


func _hit() -> void:
	if shot == null or shot.impact:
		return
	shot.impact = true
	var sv = G.sys("save")
	if sv and not sv.flag("majo_trial_lake"):
		var w = G.sys("world")
		if w and w.has_method("set_flooded"):
			w.set_flooded(true)
		sv.set_flag("majo_trial_lake", true)
		G.emit("journey:trial-impact", {"x": shot.point.x, "z": shot.point.z})
		S.save()
	fall.visible = false
	target.visible = false
	wave.global_position = Vector3(shot.point.x, 0.62, shot.point.z)
	wave.visible = true
	S.scenes.shake(0.38, 0.72)
	var A = G.sys("audio")
	if A:
		A.sfx("shatter_rock", {"vol": 0.85})
		A.sfx("quake", {"vol": 0.92})


func _release() -> void:
	if shot == null:
		return
	shot = null
	if fx:
		fx.visible = false
	var cam = G.sys("camera")
	if cam and cam.has_method("release"):
		cam.release()
	if G.mode == "cutscene":
		G.mode = "play"
		var P = G.sys("player")
		if P:
			P.set_control(true)


func reset() -> void:
	_release()


func _skip_pressed() -> bool:
	var ui = G.sys("ui")
	if ui and ui.get("input") and ui.input.has_method("code_pressed") and ui.input.code_pressed("Enter"):
		return true
	return Input.is_key_pressed(KEY_ENTER) or Input.is_key_pressed(KEY_KP_ENTER)


func tick(dt: float) -> void:
	var sv = G.sys("save")
	var v = S.vars()
	if shot == null and G.mode == "play" and S.current_id() == "duel" and v is Dictionary and str(v.get("franResult", "")) != "" \
			and sv and not sv.flag("majo_trial_lake") and S.near(S.anchor("franTrial"), 38.0):
		_start()
	if shot == null:
		return
	var d: Dictionary = shot
	var p: Vector3 = d.point
	d.time += dt
	if d.time > 0.55 and _skip_pressed():
		_hit()
		_release()
		return
	if not d.wide:
		focus.global_position = _fran_pos() + Vector3(0.28, 1.4, 0)
		for i in sparks.size():
			var pr := fmod(d.time * 0.75 + i / 15.0, 1.0)
			var r := (1.0 - pr) * 0.92 + 0.03
			var a: float = d.time * 4.0 + i * 2.4
			sparks[i].position = Vector3(cos(a) * r, (1.0 - pr) * 0.45 + 0.15 * sin(a * 1.5), sin(a) * r)
			sparks[i].scale = Vector3.ONE * (0.5 + pr)
		if d.time >= 1.85:
			d.wide = true
			focus.visible = false
			target.visible = true
			var C = G.sys("cast")
			if C:
				C.gesture("fran", "cast_throw")
			_cam(p + Vector3(112, 84, 117), p + Vector3(-2, 30, -4), 0.033)
	if d.wide and not d.impact:
		var u := clampf((d.time - 2.05) / (IMPACT_T - 2.05), 0.0, 1.0)
		var h := 1.0 - (u * 0.46 + u * u * 0.54)
		fall.visible = d.time > 2.05
		fall.global_position = p + Vector3(62 * h, 114 * h + 1, -56 * h)
		coal.rotation = Vector3(u * 0.8, u * 2.6, u)
		incoming.scale = Vector3.ONE * (0.58 + 0.45 * u)
		(incoming.material_override as StandardMaterial3D).albedo_color.a = 0.5 + 0.42 * sin(PI * u)
		if d.time >= IMPACT_T:
			_hit()
	if d.impact:
		var age := maxf(0.0, d.time - IMPACT_T)
		var fade := clampf(1.0 - age / 3.0, 0.0, 1.0)
		flash.visible = age < 0.55
		flash.scale = Vector3(5 + age * 55, 3 + age * 37, 5 + age * 55)
		(flash.material_override as StandardMaterial3D).albedo_color.a = 0.75 * clampf(1.0 - age / 0.55, 0.0, 1.0)
		outer.scale = Vector3.ONE * (5 + age * 39)
		(outer.material_override as StandardMaterial3D).albedo_color.a = fade * 0.82
		foam.scale = Vector3.ONE * (1 + maxf(0.0, age - 0.15) * 23)
		(foam.material_override as StandardMaterial3D).albedo_color.a = fade * 0.85
		for i in shards.multimesh.instance_count:
			var a := i * 2.39996
			var r := 3.0 + (10 + ((i * 17) % 21)) * age
			var vy := 15.0 + ((i * 13) % 20)
			var s := (1.02 + (i % 3) * 0.45) * clampf(3.3 - age, 0.0, 1.0)
			var b := Basis.from_euler(Vector3(i + age * (0.4 + (i % 4)), age * 1.5, i)).scaled(Vector3(s, s * 0.73, s * 0.88) + Vector3.ONE * 1e-4)
			shards.multimesh.set_instance_transform(i, Transform3D(b, Vector3(cos(a) * r, maxf(-8.0, 3 + vy * age - 11.9 * age * age), sin(a) * r)))
		for i in dust.multimesh.instance_count:
			var a := i * 2.39996
			var r := 5.0 + age * (5 + ((i * 7) % 8))
			var y := 1.0 + age * (3 + ((i * 5) % 6))
			var s := (1.1 + age * 2.6) * (1 + (i % 3) * 0.21)
			var b := Basis.from_euler(Vector3(i, i + age * 0.14, 0)).scaled(Vector3(s * 1.8, s * 0.68, s * 1.25))
			dust.multimesh.set_instance_transform(i, Transform3D(b, Vector3(cos(a) * r, y, sin(a) * r)))
		(dust.material_override as StandardMaterial3D).albedo_color.a = 0.51 * clampf((2.95 - age) / 1.7, 0.0, 1.0)
		if age > 1.15 and not d.settle:
			d.settle = true
			_cam(p + Vector3(100, 86, 110), p, 1.05)
	if d.time > 8.65 and not d.returning:
		d.returning = true
		var P = G.sys("player")
		var face := _fran_pos().lerp(P.pos if P else _fran_pos(), 0.42)
		_cam(face + Vector3(-4.5, 2.25, 4.4), face + Vector3(0, 1.1, 0), 0.04)
	if d.time >= END_T:
		_release()
