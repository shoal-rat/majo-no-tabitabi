extends "res://systems/regions/chain.gd"
## Three slates by the west coast cairn. Dry they are slates; wet, and with a moon in the sky, each of them holds the moon
## and throws her on to the next. All three wet at once: the last one throws her on the glass that somebody has set on the
## cairn. A clear night will do, or a moon she has brought herself.
## Learnt from the slate fences of Penrhyn in Wales, which shine like a river after rain.

const SLATES := [Vector2(-6.5, 1.5), Vector2(0.8, -9.5), Vector2(6.5, -4.0)]
const TALL := 2.1
const LENT := 26.0                       # s her own moon stays
const NIGHT := Color("cfe0ff")
const FACE := Vector2(1.10, 1.86)        # m, the smooth side
const CLEFT := [Vector2(-0.66, 0.0), Vector2(0.66, 0.0), Vector2(0.67, 1.15), Vector2(0.63, 1.96), Vector2(0.43, 2.15), Vector2(0.13, 2.06),
	Vector2(-0.24, 2.21), Vector2(-0.50, 2.08), Vector2(-0.66, 1.90), Vector2(-0.64, 0.95)]

var _faces: Array = []                   # the water and the moon on each slate
var _beams: Array = []                   # the light between them: from the moon, 1 to 2, 2 to 3, 3 to the glass
var _mats: Array = []
var _film := [0.0, 0.0, 0.0]
var _shine := [0.0, 0.0, 0.0, 0.0]
var _wet := [false, false, false]
var _lent := 0.0
var _glass := Vector3.ZERO
var _said := false
var _lamp
var _slow := 0.0


func make_materials() -> void:
	for i in 4:
		var m := ShaderMaterial.new()
		m.shader = preload("res://render/moonbeam.gdshader")
		m.set_shader_parameter("open", 0.0 if i else 1.0)
		_mats.append(m)
	for i in 3:
		var m := ShaderMaterial.new()
		m.shader = preload("res://render/wet_slate.gdshader")
		m.set_shader_parameter("size", FACE)
		_faces.append(m)


func _mid(i: int) -> Vector3:
	return spot_at(SLATES[i].x, SLATES[i].y, 1.32)


## Each looks half way between where the light comes from and where it is to go.
func _frame(i: int) -> Basis:
	var to := _mid(i + 1) if i < 2 else foot + U_ * 1.6
	var from := _mid(i - 1) if i > 0 else _mid(0) + (_mid(0) - foot).normalized() * 4.0 + U_ * 3.0
	var n := ((to - _mid(i)).normalized() + (from - _mid(i)).normalized())
	return Basis(U_, atan2(n.x, n.z))


func near() -> void:
	plant()
	hang(3)
	var k = part("slates", {"to": 260.0, "finish": stone()})
	for i in 3:
		var b := _frame(i) * Basis(Vector3.RIGHT, -0.10)
		var p := spot_at(SLATES[i].x, SLATES[i].y)
		_slab(k, Transform3D(b, p), i)
		for s in [-1.0, 1.0]:                                # wedged between two field stones
			F.sack(k, p + b * Vector3(s * 0.62, 0.08, 0.05), Vector3(0.30, 0.24, 0.34), b, Color("9a9384"), 20 + i * 2 + int(s > 0.0), 5, 3.8, 1.0)
		solid_box(Transform3D(b, p + b * Vector3(0, TALL * 0.5, 0)), Vector3(1.3, TALL, 0.2))
	rise(k, 0)
	for i in 3:
		var b := _frame(i) * Basis(Vector3.RIGHT, -0.10)
		var p := spot_at(SLATES[i].x, SLATES[i].y)
		surface("face%d" % i, sheet(Transform3D(b, p + b * Vector3(0, 0.12 + FACE.y * 0.5, 0.064)), FACE), {"to": 200.0, "shadow": false, "finish": _faces[i]})
	k = part("glass", {"to": 200.0})                         # a ball of green float glass in a net on the cairn
	var top := foot + U_ * (float(row.get("top", 2.12)) + 0.20)
	k.bead(top, 0.19, 0.19, Color("6fae93"), 6)
	for j in 3:
		k.hoop(top, 0.195, 0.012, F.ROPE_PALE, Basis(Vector3(cos(j * 1.05), 0, sin(j * 1.05)), PI * 0.5), 16, 0)
	k.hoop(top - U_ * 0.17, 0.10, 0.030, F.ROPE_PALE, Basis(), 12, 0)


## As it was split off: three leaves of stone one behind the other, none with quite the outline of the next.
func _slab(k, at: Transform3D, i: int) -> void:
	for j in 3:
		var z0 := -0.055 + 0.038 * j
		var z1 := z0 + 0.038
		var edge := PackedVector2Array()
		for q in CLEFT.size():
			var c: Vector2 = CLEFT[q] if i % 2 else Vector2(-CLEFT[-1 - q].x, CLEFT[-1 - q].y)
			var wear: float = 0.0 if c.y < 0.1 else k.jitter(0.0, 0.05) + 0.018 * absi(j - 1)
			edge.append(Vector2(c.x * (1.0 - wear), c.y - wear * (1.6 if c.y > 1.5 else 0.0)))
		var col := Color("59637a").lerp(Color("454c60"), 0.5 * absi(j - 1)).lightened(0.05 * (i % 2))
		for q in edge.size():
			var a := edge[q]
			var b := edge[(q + 1) % edge.size()]
			k.face(at * Vector3(a.x, a.y, z0), at * Vector3(b.x, b.y, z0), at * Vector3(b.x, b.y, z1), at * Vector3(a.x, a.y, z1), col.lightened(0.10))
			for s in [z1, z0]:
				var u := a if s == z1 else b
				var v := b if s == z1 else a
				var m := at * Vector3(0, 1.0, s)
				k.face(m, at * Vector3(u.x, u.y, s), at * Vector3(v.x, v.y, s), m.lerp(at * Vector3(v.x, v.y, s), 0.5), col)


func begun() -> void:
	_glass = foot + U_ * (float(row.get("top", 2.12)) + 0.20)
	_beams.clear()
	for i in 3:
		_film[i] = 0.0
		_faces[i].set_shader_parameter("wet", 0.0)
		_faces[i].set_shader_parameter("moon", 0.0)
		reactor({"kind": "prop", "material": "stone", "pos": spot_at(SLATES[i].x, SLATES[i].y), "center": false, "radius": 0.72, "height": TALL,
			"on": {"wet": func(_r): _drench(i, true), "dry": func(_r): _drench(i, false)}})
	var ray := tube(1.0, 1.0, 10)
	for i in 4:
		var m := MeshInstance3D.new()
		m.mesh = ray
		m.material_override = _mats[i]
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		near_root.add_child(m)
		m.visible = false
		_beams.append(m)
	_aim_beams()
	G.on("element:applied", _applied)


## From the moon down on the first slate, then on and on.
func _aim_beams() -> void:
	var sky = G.sys("sky")
	var up: Vector3 = sky.moon_dir if sky and sky.moon_dir.y > 0.15 else (_frame(0).z + U_ * 1.1).normalized()
	var ends := [[_mid(0) + up * 26.0, _mid(0)], [_mid(0), _mid(1)], [_mid(1), _mid(2)], [_mid(2), _glass]]
	for i in 4:
		var a: Vector3 = ends[i][0]
		var b: Vector3 = ends[i][1]
		var y := (b - a).normalized()
		var x := y.cross(Vector3.FORWARD if absf(y.z) < 0.9 else Vector3.RIGHT).normalized()
		var r := 0.21 if i else 0.34
		_beams[i].global_transform = Transform3D(Basis(x * r, y * a.distance_to(b), x.cross(y) * r), (a + b) * 0.5)


func _applied(ev) -> void:
	if ev.element == "moon" and ev.team == "player" and (ev.pos as Vector3).distance_squared_to(foot) < 14.0 * 14.0:
		_lent = LENT


func moonlight() -> bool:
	if _lent > 0.0:
		return true
	var sky = G.sys("sky")
	var wx = G.sys("weather")
	return sky != null and sky.moon_k > 0.35 and (wx == null or wx.rain_at(foot.x, foot.z) < 0.15)


func _drench(i: int, wet: bool) -> void:
	_wet[i] = wet
	if wet and not solved and not _said and not moonlight():
		_said = true
		say("day", {}, 6.0)
	_follow()


## How far the moon gets: from slate to slate, as long as each of them is wet.
func _follow() -> void:
	if solved or chain == null or _end >= 0.0:
		return
	var n := 0
	if moonlight():
		while n < 3 and _wet[n]:
			n += 1
	while chain.i < n and hear("wet", chain.i):
		sound("crystal_chime", _mid(chain.i - 1), 0.7, 0.8 + 0.12 * chain.i)
	if n < chain.i and _end < 0.0:
		chain.i = n
		_slip()


func settle_in() -> void:
	for i in 4:
		_shine[i] = 0.0
	_set_lamp(solved)


## The glass keeps it: a light on the cairn every night from now on.
func _set_lamp(on: bool) -> void:
	var E = G.sys("elements")
	if E == null:
		return
	if on and _lamp == null:
		_lamp = E.add_light({"pos": _glass, "radius": 16.0, "intensity": 0.8, "show": true, "color": Color(0.74, 0.90, 0.92)})
	elif not on and _lamp != null:
		E.remove_light(_lamp)
		_lamp = null


func finale() -> void:
	_set_lamp(true)
	_burst("moon_motes", _glass)
	_ring(_glass, NIGHT, 5.0, 1.4)
	sound("sparkle", _glass, 0.8, 0.7)


func tick(dt: float, her: Vector3) -> void:
	super(dt, her)
	if _beams.is_empty() or chain == null:
		return
	_lent = maxf(0.0, _lent - dt)
	_slow -= dt
	if _slow <= 0.0:
		_slow = 0.5
		_aim_beams()
		_follow()
	var sky = G.sys("sky")
	for i in 4:
		var want := 0.0
		if solved:
			want = 0.55 * (sky.moon_k if sky else 0.0) if i else 0.0
		elif _end >= 0.0:
			want = 1.0
		else:
			want = 1.0 if chain.i >= maxi(1, i) and moonlight() else 0.0
		if _shine[i] != want:
			_shine[i] = move_toward(_shine[i], want, dt * 1.6)
			_beams[i].visible = _shine[i] > 0.01
			Props.set_glow(_mats[i], 0.8 * _shine[i])
			if i:
				_faces[i - 1].set_shader_parameter("moon", _shine[i])
	for i in 3:
		var want := 1.0 if _wet[i] else 0.0
		if _film[i] != want:
			_film[i] = move_toward(_film[i], want, dt * (4.0 if want > 0.0 else 0.5))      # it is wet at once and dries slowly
			_faces[i].set_shader_parameter("wet", _film[i])


func sleep() -> void:
	super()
	G.off("element:applied", _applied)
	_set_lamp(false)
	_wet.fill(false)
	_beams.clear()
