extends "res://systems/byways/marks/piece.gd"
## angle — a rod at the edge of a cliff whose line goes down into the mist: {at, face, out: place (where the line goes in), stand:
## place, catch: [{what, arg?, size?, say, give?, pull = 0.25, beat = 2.2, secs = 8}, …] | {variant: […]}} (one a day, in turn). The key lets the line down;
## then the bell: one ring is a nibble, a peal is a bite and the key has to come within a moment; then holding the key
## winds in and tightens, letting go slackens: between the two ticks of the slip of paper the line comes in, too tight
## it tears, too slack and the thing is gone. An objective (kind fish) puts its own `rows` on the line and reads `landed`
## and `lost`.

const Strip := preload("res://systems/byways/strip.gd")
const Lens := preload("res://systems/byways/lens.gd")
const LO := 0.30
const HI := 0.78
const SEGS := 9

var rows: Array = []           # of an objective; empty: the day's own
var landed := 0
var lost := 0
var ease := 1.0
var state := ""                # "" · cast · wait · bite · reel · show
var strain := 0.0
var way := 0.0                 # how much of the line is in
var _n: Node3D
var _rod: Node3D
var _tip: Node3D
var _line: MultiMesh
var _mat: ShaderMaterial
var _thing: Node3D
var _row: Dictionary = {}
var _t := 0.0
var _due := 0.0
var _nibble := 0.0
var _over := 0.0
var _tap := false
var _strip
var _out := Vector3.ZERO


func build() -> void:
	var at := Places.at(d.at)
	_n = add(Props.make("rod_rest"), at, Places.yaw(d.at, float(d.get("face", 0.0))))
	_rod = _n.get_node("Rod")
	_tip = _rod.get_node("Tip")
	_out = Places.at(d.out)
	var mi := MultiMeshInstance3D.new()
	_line = MultiMesh.new()
	_line.transform_format = MultiMesh.TRANSFORM_3D
	var seg := BoxMesh.new()
	seg.size = Vector3(0.014, 1.0, 0.014)
	_line.mesh = seg
	_line.instance_count = SEGS
	mi.multimesh = _line
	_mat = TrialSculpt.glow_material(Color("#ffe2ad"), 1.0)
	mi.material_override = _mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.custom_aabb = AABB(at - Vector3.ONE * 40.0, Vector3.ONE * 80.0)
	mi.top_level = true
	root.add_child(mi)
	_string(_end())
	hot(at + Vector3(0, 0.9, 0), "angle", _start, {"radius": 2.8, "priority": 5, "enabled": func(): return state == "" and B.can_talk() and (not rows.is_empty() or _today())})
	hot(at + Vector3(0, 0.9, 0), "angle", func(): _tap = true, {"radius": 6.0, "priority": 9, "enabled": func(): return state in ["wait", "bite", "reel"],
		"prompt": func(): return B.tt("prompt.angle." + state)})


func _today() -> bool:
	return d.has("catch") and int(B.bstate().seen.get("angle_" + id, -1)) != floori(B.clock() / B.DAY)


func _today_s() -> Dictionary:
	var list = d.catch.get(str(rec.get("v", "")), d.catch.values()[0]) if d.catch is Dictionary else d.catch
	return list[posmod(floori(B.clock() / B.DAY), list.size())]


## Where the end of the line is: resting at the rod, in the mist, or on its way up.
func _end() -> Vector3:
	var tip := _tip.global_position
	match state:
		"":
			return tip + Vector3(0, -0.9, 0)
		"cast":
			var u := clampf(_t / 0.9, 0.0, 1.0)
			return tip.lerp(_out, u) + Vector3(0, 3.2 * sin(u * PI), 0)
		"wait", "bite":
			return _out + Vector3(0, 0.10 * sin(B.time * 1.7), 0)
	var side := Vector3(sin(B.time * 1.9), 0.0, cos(B.time * 1.3)) * 0.8 * (1.0 - way)
	return _out.lerp(tip + Vector3(0, -1.0, 0), way) + side


func _string(b: Vector3) -> void:
	var a := _tip.global_position
	var sag := (1.0 - clampf(strain * 2.0, 0.0, 1.0)) * a.distance_to(b) * 0.10
	var was := a
	for i in SEGS:
		var u := (i + 1.0) / SEGS
		var p := a.lerp(b, u) + Vector3(0, -sag * 4.0 * u * (1.0 - u), 0)
		var v := p - was
		var len := maxf(0.001, v.length())
		var y := v / len
		var x := y.cross(Vector3.RIGHT if absf(y.x) < 0.9 else Vector3.BACK).normalized()
		_line.set_instance_transform(i, Transform3D(Basis(x, y * len, x.cross(y)), (was + p) * 0.5))
		was = p


func _start() -> void:
	var f := _n.global_basis.z
	var s := Places.at(d.stand)
	if Lens.on(_n.global_position - f * 3.1 + f.cross(Vector3.UP) * 0.9 + Vector3(0, 2.5, 0), _n.global_position + f * 7.0 + Vector3(0, -1.6, 0), s):
		ease = 1.0
		_cast()


func _cast() -> void:
	state = "cast"
	_t = 0.0
	way = 0.0
	strain = 0.0
	_tap = false
	_row = rows[mini(landed, rows.size() - 1)] if not rows.is_empty() else _today_s()
	B.sfx("swish", {"pos": _tip.global_position, "vol": 0.8})


func _ring(k: float) -> void:
	B.sfx("bell_small", {"pos": _tip.global_position, "vol": 0.35 + 0.6 * k, "pitch": 1.5 + 0.2 * k})


func _let_go(why: String) -> void:
	lost += 1
	B.toast("byways.ui.angle." + why)
	B.sfx("cloth_rustle" if why != "torn" else "tear", {"pos": _tip.global_position, "vol": 0.7})
	if _strip:
		_strip.shake()
		_strip.fold()
		_strip = null
	_drop()
	_cast()


func _drop() -> void:
	if _thing:
		_thing.queue_free()
		_thing = null


func _stop() -> void:
	state = ""
	strain = 0.0
	if _strip:
		_strip.fold()
		_strip = null
	_drop()
	Lens.off()


func tick(dt: float) -> void:
	_t += dt
	if state != "":
		if state != "show" and Lens.asked(dt, false):
			_stop()
		elif not Lens.open():
			_stop()
		else:
			call("_do_" + state, dt)
	elif int(_t * 4.0) == int((_t - dt) * 4.0):
		return
	_string(_end())
	var bend := 0.18 * strain + (0.05 * sin(B.time * 40.0) if state == "bite" else 0.0) + (0.02 * sin(B.time * 26.0) if _nibble > 0.0 else 0.0)
	_rod.rotation.x = lerpf(_rod.rotation.x, bend, 1.0 - exp(-dt * 14.0))
	_mat.set_shader_parameter("color", Color("#ffe2ad") if state != "reel" or (strain > LO and strain < HI) else Color("#ff8f6a"))


func _do_cast(_dt: float) -> void:
	if _t < 0.95:
		return
	state = "wait"
	_t = 0.0
	_due = randf_range(2.6, 5.2)
	_nibble = 0.0
	B.sfx("bubble", {"pos": _out, "vol": 0.6})


func _do_wait(dt: float) -> void:
	_nibble = maxf(0.0, _nibble - dt)
	if _t > _due * 0.5 and _t - dt <= _due * 0.5:
		_nibble = 0.35                    # somebody is only looking
		_ring(0.0)
	if _tap:
		_tap = false
		_let_go("early")
	elif _t > _due:
		state = "bite"
		_t = 0.0
		_ring(1.0)


func _do_bite(dt: float) -> void:
	if int(_t / 0.22) != int((_t - dt) / 0.22):
		_ring(1.0)
	if _tap:
		_tap = false
		state = "reel"
		_t = 0.0
		strain = 0.45
		_over = 0.0
		_strip = Strip.new()
		B.root.add_child(_strip)
		_thing = Props.make(str(_row.what), _row.get("arg"))
		_thing.scale = Vector3.ONE * float(_row.get("size", 1.0))
		add(_thing, _out, _n.rotation.y + PI, float(_row.get("size", 1.0)))
		_thing.visible = false
		B.sfx("whoosh", {"pos": _out, "vol": 0.7})
	elif _t > 1.35 * ease:
		_let_go("late")


func _do_reel(dt: float) -> void:
	var I = G.sys("input")
	var hold: bool = I != null and I.held("interact")
	var pull := float(_row.get("pull", 0.25)) / ease
	strain += dt * ((0.66 if hold else -0.52) + pull * sin(_t * float(_row.get("beat", 2.2))) + (pull * 1.6 if fposmod(way, 0.5) > 0.36 else 0.0))
	strain = clampf(strain, 0.0, 1.08)
	var lo := LO - (0.10 if ease > 1.0 else 0.0)
	var hi := HI + (0.10 if ease > 1.0 else 0.0)
	if strain > lo and strain < hi:
		way = minf(1.0, way + dt / float(_row.get("secs", 8.0)))
		_over = maxf(0.0, _over - dt)
		if int(_t * 5.0) != int((_t - dt) * 5.0) and hold:
			B.sfx("lock_open", {"pos": _n.global_position, "vol": 0.18, "pitch": 1.7})
	else:
		way = maxf(0.0, way - dt * 0.03)
		_over += dt * (2.2 if strain > 1.0 else (1.0 if strain < 0.06 else 0.0))
	_strip.pull(strain, lo, hi, way)
	if _thing:
		_thing.visible = way > 0.12
		_thing.global_position = _end()
		_thing.rotation.y += dt * (0.7 + 1.6 * absf(strain - 0.5))
	if _over > 1.1:
		_let_go("torn" if strain > 0.5 else "slack")
	elif way >= 1.0:
		state = "show"
		_t = 0.0
		landed += 1
		_strip.fold()
		_strip = null
		B.sfx("pickup", {"pos": _tip.global_position, "vol": 0.8})
		B.burst("sparkle_hang", _tip.global_position + Vector3(0, -1.0, 0), {"scale": 0.9, "color": Color("#cfe6ff")})
		B.toast(str(_row.say))
		if rows.is_empty():               # the day's catch: written down as it lands
			B.bstate().seen["angle_" + id] = floori(B.clock() / B.DAY)
		if _row.has("give"):
			G.sys("wilds").grant(_row.give, G.sys("player").pos)
		if rows.is_empty():
			B.save_quiet()


func _do_show(dt: float) -> void:
	strain = lerpf(strain, 0.35, 1.0 - exp(-dt * 3.0))
	if _thing:
		var near := _n.global_position - _n.global_basis.z * 0.6 + _n.global_basis.z.cross(Vector3.UP) * 0.2 + Vector3(0, 1.75, 0)
		_thing.global_position = _tip.global_position + Vector3(0, -1.0, 0)
		_thing.global_position = _thing.global_position.lerp(near, smoothstep(0.0, 1.0, _t))
		_thing.rotation.y = lerp_angle(_thing.rotation.y, _n.rotation.y + PI, 1.0 - exp(-dt * 4.0))
	if _t < 2.8:
		return
	_drop()
	if not rows.is_empty() and landed < rows.size():
		_cast()
		return
	_stop()


func free_all() -> void:
	if state != "":
		_stop()
	super()
