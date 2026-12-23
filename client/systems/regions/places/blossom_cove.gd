extends "res://systems/regions/shore.gd"
## Petal Cove on the south coast: old cherries lean out over the sand and what falls from them goes to and fro with the
## tide. Who writes a line in the wet sand here finds, half a day later, that somebody has written back.
## Learnt from Kaizu-Osaki on Lake Biwa, where eight hundred cherries stand along the water.

const F := Forms
const U_ := Vector3.UP
const LINES := Vector2(-0.02, 5.0)     # where one writes
const ROUNDS := 3
const HALF_DAY := 700.0         # s of play until there is an answer
const PETAL := [Color("ffd3df"), Color("ffc2d3"), Color("fff0f2"), Color("f7aac2")]

var _t := 0.0
var _hers: Label3D
var _theirs: Label3D
var _top := PackedFloat32Array([0.0, 0.0])
var _fresh := -1.0              # s since she wrote, on this visit


func far() -> void:
	measure()


func near() -> void:
	measure()
	var rng := RandomNumberGenerator.new()
	rng.seed = 23
	wrack(rng, 420, 13.0, [Vector3(LINES.x, LINES.y - 0.4, 3.4)])
	var rows := PackedFloat32Array()                         # petals on the sand, thick along the tide line
	for i in (1500 if not low else 500):
		var u := rng.randf_range(-0.80, 0.55)
		var v: float = [1.6, 2.6, 6.5, 12.0, 19.0][rng.randi() % 5] + rng.randfn(0.0, 0.7 if i % 3 else 3.2) + 0.9 * sin(u * 13.0)
		var p := beach(u, v, 0.008)
		if p.y > 0.03:
			rows.append_array(row_of(Transform3D(lie(p, rng.randf() * TAU, 0.95).scaled_local(Vector3.ONE * rng.randf_range(0.8, 1.6)), p)))
	sow("petals", _petals(1.0), rows, {"to": 52.0, "cell": 44.0, "shadow": false})
	var k = part("raft0", {"to": 240.0, "shadow": false})
	_raft(k, 0)
	k = part("raft1", {"to": 240.0, "shadow": false})
	_raft(k, 1)
	k = part("things", {"to": 200.0})
	for i in 3:                                              # three sticks to write with, stuck in the sand
		var p := beach(LINES.x + 0.016 * (i - 1), LINES.y + 2.6)
		k.limb(p - U_ * 0.3, p + Vector3(0.04 * (i - 1), 0.5, 0.03), p + Vector3(0.10 * (i - 1), 0.98, 0.05), 0.026, 0.014, 6, F.DRIFT.darkened(0.08 * i))
		k.beam(p + Vector3(0.06 * (i - 1), 0.70, 0.035), p + Vector3(0.06 * (i - 1) + 0.16, 0.86, 0.03), 0.012, F.DRIFT, F.WOOD)
		k.bead(p + Vector3(0.045 * (i - 1), 0.62, 0.035), 0.026, 0.03, [Color("e36a7f"), Color("5f8fc0"), Color("d9a441")][i], F.STRAW)
	var at := beach(0.075, 15.0)                             # a bench of a trunk, a paper lantern on a pole, a small boat
	F.drift(k, at + F.basis(seaward()).x * -1.5 + U_ * 0.26, at + F.basis(seaward()).x * 1.5 + U_ * 0.28, 0.27, 8, false)
	var pole := beach(0.11, 14.6)
	k.limb(pole - U_ * 0.4, pole + Vector3(0.05, 1.2, 0), pole + Vector3(0.16, 2.35, 0.0), 0.06, 0.04, 7, F.DRIFT)
	k.beam(pole + Vector3(0.16, 2.3, 0), pole + Vector3(0.62, 2.42, 0), 0.03, F.DRIFT, F.WOOD)
	k.lamp(pole + Vector3(0.58, 2.05, 0), 0.8)
	F.skiff(k, beach(-0.24, 9.0, 0.10), lie(beach(-0.24, 9.0), seaward() + 0.5, 0.9), 4.6, 1.5, Color("f4e6df"), Color("c2607a"))
	k = part("prints", {"to": 60.0, "shadow": false})        # somebody came out of the water, wrote, and went back
	for i in 34:
		var there := i < 17
		var s := (i % 17) / 16.0
		var v := lerpf(0.6, LINES.y - 0.5, s)
		var p := beach(LINES.x + 0.010 + (0.006 if there else -0.006) * sin(s * 3.0) + (0.0032 if i % 2 else -0.0032), v, 0.012)
		var b := lie(p, landward() if there else seaward(), 0.95)
		k.lathe(p, PackedVector2Array([Vector2(0.050, 0.0), Vector2(0.004, 0.003)]), Color("8e7f64"), 9, F.WORN, b * Basis().scaled(Vector3(0.9, 1.0, 1.25)))
		k.lathe(p - b.z * 0.095, PackedVector2Array([Vector2(0.036, 0.0), Vector2(0.004, 0.003)]), Color("8e7f64"), 8, F.WORN, b)
		for j in 5:
			k.lathe(p + b * Vector3((j - 2.0) * 0.021, 0.0, 0.080 - 0.006 * absf(j - 1.0)), PackedVector2Array([Vector2(0.011, 0.0), Vector2(0.002, 0.002)]), Color("8e7f64"), 6, F.WORN, b)


func _petals(size: float) -> ArrayMesh:
	var k = Kit.new()
	k.rng.seed = 5
	for i in 7:
		var p := Vector3(k.jitter(-0.22, 0.22), 0.004, k.jitter(-0.22, 0.22)) * size
		_one(k, p, k.jitter(0.0, TAU), 0.024 * size, PETAL[i % 4])
	return k.build()


func _one(k, p: Vector3, yaw: float, s: float, col: Color) -> void:
	var b := Basis(U_, yaw)
	var tip := p + b * Vector3(0, s * 0.35, s * 1.1)
	var foot := p + b * Vector3(0, 0, -s)
	k.face(foot, p + b * Vector3(-s * 0.72, s * 0.22, s * 0.25), tip, p + b * Vector3(s * 0.72, s * 0.22, s * 0.25), col)


## Petals afloat, drawn out into a crescent by the swell.
func _raft(k, which: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 90 + which
	for i in (1100 if not low else 400):
		var a := rng.randf_range(-1.0, 1.0)
		var u: float = -0.10 + 0.24 * which + a * 0.20
		var v := -3.2 - 3.0 * (1.0 - a * a) - 2.0 * which + rng.randfn(0.0, 0.55 + 0.8 * absf(a))
		var q := flat(u, v)
		if W.height_at(q.x, q.y) > -0.06:
			continue
		_one(k, Vector3(q.x, 0.03, q.y), rng.randf() * TAU, rng.randf_range(0.045, 0.075), PETAL[rng.randi() % 4])


func _letters(n: Label3D, col: Color, size: int) -> void:
	n.font = preload("res://ui/theme/mv_fonts.gd").display(500, 0.06, size)
	n.font_size = size
	n.modulate = col
	n.outline_size = 0
	n.pixel_size = 0.0042
	n.double_sided = true
	n.alpha_cut = Label3D.ALPHA_CUT_DISABLED
	n.visibility_range_end = 40.0
	n.render_priority = 1


func wake() -> void:
	measure()
	var boat := beach(-0.24, 9.0)
	solid_box(Transform3D(lie(boat, seaward() + 0.5, 0.9), boat + U_ * 0.35), Vector3(1.2, 0.8, 4.0))
	solid_box(Transform3D(F.basis(seaward()), beach(0.075, 15.0, 0.25)), Vector3(3.0, 0.5, 0.5))
	solid_cylinder(beach(0.11, 14.6), 0.09, 2.3)
	_hers = Label3D.new()
	_letters(_hers, Color("6f5337"), 88)
	near_root.add_child(_hers)
	_theirs = Label3D.new()
	_letters(_theirs, Color("fdeee6"), 88)
	near_root.add_child(_theirs)
	var read := Basis(Vector3.RIGHT, -PI * 0.5)
	for one: Array in [[_hers, LINES.y + 0.5], [_theirs, LINES.y - 1.25]]:
		var p := beach(LINES.x, one[1], 0.035)
		one[0].transform = Transform3D(lie(p, landward(), 1.0) * read, p)   # read from the land side
	for i in 3:
		var p := beach(LINES.x + 0.016 * (i - 1), LINES.y + 2.6)
		var h = hotspot(p + U_ * 0.5, 1.5, "regions.blossom_cove.write", _write.bind(i), _may_write)
		if h != null and h.get("o") is Dictionary:
			h.o.prompt = _prompt(i)
		_sticks.append([h, i])
	hotspot(beach(LINES.x, LINES.y - 1.0, 0.3), 2.2, "regions.blossom_cove.read", _read, func(): return _answered() and not bool(state().get("read", false)))
	guests("gulls", PackedVector2Array([flat(-0.5, 5.0)]), 5.5, 19.0)
	guests("butterflies", PackedVector2Array([flat(-0.3, 22.0), flat(0.2, 24.0)]), 7.0, 18.0)


var _sticks: Array = []


func sleep() -> void:
	_sticks.clear()
	_hers = null
	_theirs = null


func begin() -> void:
	_fresh = -1.0
	_show()


func _round() -> int:
	return int(state().get("round", 0))


func _now() -> float:
	var sv = G.sys("save")
	return float(sv.state.playTime) if sv and sv.state is Dictionary and sv.state.has("playTime") else 0.0


func _wrote() -> bool:
	return state().get("at") != null


func _answered() -> bool:
	return _wrote() and _now() - float(state().at) > HALF_DAY


func _may_write() -> bool:
	return _round() < ROUNDS and (not _wrote() or (_answered() and bool(state().get("read", false)) and _round() < ROUNDS - 1))


func _prompt(i: int) -> String:
	var r := _round() + (1 if _wrote() else 0)
	return G.t("regions.blossom_cove.write", {"line": G.t("regions.blossom_cove.w%d%d" % [mini(r, ROUNDS - 1) + 1, i + 1])})


func _write(i: int) -> void:
	var st := state()
	if _wrote():                                             # the last one has been answered and read
		st["round"] = _round() + 1
	st["choice"] = i
	st["at"] = _now()
	st["read"] = false
	_fresh = 0.0
	var P = G.sys("player")
	if P:
		P.act("interact")
	sound("throw", beach(LINES.x, LINES.y), 0.2, 0.7)
	_show()


func _read() -> void:
	state()["read"] = true
	var P = G.sys("player")
	if P:
		P.act("kneel")
	say("a%d%d" % [_round() + 1, int(state().get("choice", 0)) + 1])
	if _round() >= ROUNDS - 1:
		done()
	_show()


func _show() -> void:
	if _hers == null:
		return
	var reply := _answered()
	_hers.visible = _wrote() and (_fresh >= 0.0 or not reply)
	_theirs.visible = reply
	if _wrote():
		_hers.text = G.t("regions.blossom_cove.w%d%d" % [_round() + 1, int(state().get("choice", 0)) + 1])
		_theirs.text = G.t("regions.blossom_cove.a%d%d" % [_round() + 1, int(state().get("choice", 0)) + 1])
	var prints: Node3D = near_root.get_node_or_null("prints")
	if prints:
		prints.visible = reply
	for s: Array in _sticks:
		if s[0] != null and s[0].get("o") is Dictionary:
			s[0].o.prompt = _prompt(s[1])


func tick(dt: float, her: Vector3) -> void:
	_t += dt
	var sea = G.sys("water")
	for i in 2:
		var n: Node3D = near_root.get_node_or_null("raft%d" % i)
		if n:                                                # out and in with the swell, on top of the highest wave under it
			var s := sin(_t * 0.23 + i * 2.2)
			var top := 0.0
			for q in 5 if sea else 0:
				var c := flat(-0.10 + 0.24 * i + 0.05 * (q - 2.0), -5.0 - 2.0 * i)
				top = maxf(top, sea.surface_at(c.x, c.y))
			_top[i] = lerpf(_top[i], top, minf(1.0, dt * 1.6))
			n.position = Vector3(-inland.x, 0.0, -inland.y) * (1.1 * s) + Vector3(along.x, 0, along.y) * 0.8 * sin(_t * 0.11 + i) + U_ * _top[i]
	if _hers == null or her.distance_squared_to(_hers.position) > 60.0 * 60.0:
		return
	var sky = G.sys("sky")
	var night: float = sky.weather.night if sky else 0.0
	var light := lerpf(1.0, 0.30, night)
	var fade := 0.78
	if _fresh >= 0.0:                                        # the next big wave takes it
		_fresh += dt
		fade *= smoothstep(0.0, 1.2, _fresh) * (1.0 - smoothstep(75.0, 82.0, _fresh))
		if _fresh > 82.0:
			_hers.visible = false
	elif _hers.visible:
		_hers.visible = false
	_hers.modulate = Color(0.435 * light, 0.325 * light, 0.215 * light, fade)
	_theirs.modulate = Color(0.99 * light, 0.93 * light, 0.90 * light, 0.92)
