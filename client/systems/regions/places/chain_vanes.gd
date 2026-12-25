extends "res://systems/regions/chain.gd"
## The wind pump of the far west farm. It has been put where no wind comes. A canvas horn catches whatever blows and sends
## it into the paddock; three boards of sailcloth on posts can be turned until one breath goes from each to the next and
## into the wheel. One sees where it goes: it carries leaves. Her gust will do, the draught of her broom, or the next
## squall that comes by itself.
## Learnt from the tjasker pumps of Friesland and the sailcloth wind catchers of old ships.

const HORN := Vector2(-14.2, 14.0)
const BOARDS := [Vector2(-4.4, 14.0), Vector2(-4.4, 21.4), Vector2(4.4, 21.4)]
const WHEEL := Vector2(4.4, 15.6)
const START := [1, 0, 2]                 # how they stand when she finds them
const RIGHT_WAY := [3, 3, 1]
const CLOTH := [Color("c8483f"), Color("3f7c9c"), Color("d9a232")]
const SPEED := 13.0                      # m/s of the breath
const LEAVES := 26
const STREAKS := 9                       # pale ones among them, long as an arm span
const HIGH := 1.55

var m_ := [1, 0, 2]
var _drawn := [1.0, 0.0, 2.0]           # as they are drawn
var _boards: Array = []
var _wheel: Node3D
var _pour: Node3D
var _spin := 0.0
var _angle := 0.0
var _way := PackedVector3Array()         # of the breath that is on its way
var _long := PackedFloat32Array()
var _gone := -1.0
var _good := 0
var _there := false
var _mm: MultiMesh
var _leaf: StandardMaterial3D
var _leaves: MultiMeshInstance3D
var _streaks: MultiMeshInstance3D
var _hit_n := 0
var _squall := 9.0


func _at(v: Vector2, up := HIGH) -> Vector3:
	return spot_at(v.x, v.y, up)


func near() -> void:
	plant()
	var yaw := float(row.yaw)
	var b := Basis(U_, yaw)
	hang(3)
	var k = part("horn", {"to": 320.0})
	var h := _at(HORN)
	var side := Basis(b.z, b.x, U_)                          # what is turned round the plan's x: its y runs downwind
	k.lathe(h - b.x * 1.5, PackedVector2Array([Vector2(1.18, 0.0), Vector2(1.02, 0.35), Vector2(0.70, 0.95), Vector2(0.42, 1.65), Vector2(0.30, 2.5)]), Color("f1e3c0"), 20, 0, side)
	k.lathe(h - b.x * 1.5, PackedVector2Array([Vector2(0.28, 2.5), Vector2(0.40, 1.65), Vector2(0.68, 0.95), Vector2(1.0, 0.35), Vector2(1.17, 0.0)]), Color("a8553f"), 20, 0, side)
	for q in [[-1.5, 1.19], [-0.55, 0.71], [1.0, 0.31]]:
		k.hoop(h + b.x * float(q[0]), float(q[1]), 0.034, F.DRIFT.darkened(0.2), side, 22, 0)
	for s in [-1.0, 1.0]:
		for x in [-1.25, 0.75]:
			var foot_: Vector3 = h + b.x * x + b.z * s * 0.95
			k.limb(on_ground(foot_.x, foot_.z, -0.2), h + b.x * x + b.z * s * 0.7 - U_ * 0.8, h + b.x * x + b.z * s * (0.95 if x < 0.0 else 0.40), 0.065, 0.05, 6, F.DRIFT)
	k = part("posts", {"to": 260.0})
	for i in 3:
		var p := _at(BOARDS[i], 0.0)
		k.limb(p - U_ * 0.3, p + U_ * 0.4, p + U_ * 0.72, 0.10, 0.085, 8, F.DARK_OAK)
		k.lathe(p + U_ * 0.62, PackedVector2Array([Vector2(0.24, 0.0), Vector2(0.24, 0.06), Vector2(0.002, 0.07)]), F.OAK, 16, 0)
		for j in 8:                                          # the eight notches it can stand in
			var d := Basis(U_, yaw + j * PI / 4.0) * Vector3(0, 0, 0.21)
			k.block(p + d + U_ * 0.70, Vector3(0.03, 0.02, 0.07), F.BRASS_KNOB, Basis(U_, yaw + j * PI / 4.0), 4)
		solid_cylinder(p - U_ * 0.2, 0.2, 2.6)
	for i in 3:
		_board(part("board%d" % i, {"to": 320.0}), i)
	k = part("pump", {"to": 300.0})
	var w := _at(WHEEL, 0.0)
	for s in [-1.0, 1.0]:
		k.limb(w + b.x * s * 0.62 - U_ * 0.3 - b.z * 0.4, w + b.x * s * 0.40 + U_ * 0.9 - b.z * 0.16, w + b.x * s * 0.14 + U_ * HIGH - b.z * 0.10, 0.07, 0.055, 6, F.OAK)
		k.limb(w + b.x * s * 0.62 - U_ * 0.3 + b.z * 0.3, w + b.x * s * 0.40 + U_ * 0.9 + b.z * 0.10, w + b.x * s * 0.14 + U_ * HIGH - b.z * 0.02, 0.07, 0.055, 6, F.OAK)
	k.beam(w + U_ * HIGH - b.z * 0.55, w + U_ * HIGH + b.z * 0.42, 0.10, F.IRON, 4)
	k.limb(w - b.z * 0.52 - U_ * 0.2, w - b.z * 0.52 + U_ * 0.7, w - b.z * 0.52 + U_ * (HIGH - 0.05), 0.045, 0.04, 6, F.IRON)
	k.cord(PackedVector3Array([w - b.z * 0.52 + U_ * 0.92, w - b.z * 0.86 + U_ * 0.98, w - b.z * 1.0 + U_ * 0.84]), 0.045, F.IRON, 4, 7)
	var t := w - b.z * 1.55                                  # the trough, dry until then
	for s in [-1.0, 1.0]:
		k.block(on_ground(t.x, t.z) + b.x * 0.0 + b.z * s * 0.34 + U_ * 0.24, Vector3(2.3, 0.44, 0.08), F.PALE_WOOD.darkened(0.12), b, 9)
		k.block(on_ground(t.x, t.z) + b.x * s * 1.12 + U_ * 0.24, Vector3(0.08, 0.44, 0.68), F.PALE_WOOD.darkened(0.2), b, 9)
	k.block(on_ground(t.x, t.z) + U_ * 0.10, Vector3(2.2, 0.06, 0.62), F.DARK_OAK, b, 9)
	solid_box(Transform3D(b, on_ground(t.x, t.z, 0.24)), Vector3(2.35, 0.46, 0.76))
	solid_cylinder(w - U_ * 0.2, 0.45, 1.9)
	k = part("wheel", {"to": 300.0})                         # about its axle, set in place by begun()
	for j in 10:
		var d: Vector3 = Basis(Vector3.BACK, j * TAU / 10.0) * U_
		var x: Vector3 = Basis(Vector3.BACK, j * TAU / 10.0) * Vector3.RIGHT
		k.beam(d * 0.08, d * 0.98, 0.035, F.OAK, 0)
		k.face(d * 0.34 - x * 0.05 + Vector3(0, 0, 0.05), d * 0.96 - x * 0.07 + Vector3(0, 0, 0.09), d * 0.96 + x * 0.24 - Vector3(0, 0, 0.07), d * 0.34 + x * 0.11 - Vector3(0, 0, 0.04), CLOTH[j % 3].lerp(Color("f1e3c0"), 0.25 if j % 2 else 0.85))
	k.hoop(Vector3.ZERO, 0.98, 0.024, F.IRON, Basis(Vector3.RIGHT, PI * 0.5), 30, 4)      # (iron round the tips)
	k.bead(Vector3.ZERO, 0.11, 0.09, F.BRASS_KNOB, 4)
	k = part("pour", {"to": 160.0, "shadow": false})
	var spout := w - b.z * 1.0 + U_ * 0.82
	k.cord(PackedVector3Array([spout, spout - b.z * 0.10 - U_ * 0.05, spout - b.z * 0.20 - U_ * 0.22, spout - b.z * 0.25 - U_ * 0.46]), 0.045, Color("bfe9f2"), 3, 7)
	k.block(on_ground(t.x, t.z) + U_ * 0.36, Vector3(2.16, 0.02, 0.60), Color("6fb4c4"), b, 6)


## A square of sailcloth between two yards, bellied like a sail, about its post. +z is the way it looks.
func _board(k, i: int) -> void:
	k.limb(Vector3(0, 0.62, 0), Vector3(0, 1.4, 0), Vector3(0, 2.75, 0), 0.055, 0.04, 7, F.OAK)
	for y in [0.86, 2.46]:
		k.limb(Vector3(-0.98, y, 0.02), Vector3(0, y + 0.03, 0.0), Vector3(0.98, y, 0.02), 0.036, 0.036, 6, F.DARK_OAK)
	var n := 8
	for a in n:
		for c in 6:
			var p := func(u: float, v: float) -> Vector3:
				return Vector3(u * 0.94, 0.90 + 1.52 * v, 0.06 + 0.24 * (1.0 - u * u) * sin(v * PI))
			var u0 := -1.0 + 2.0 * a / n
			var u1 := -1.0 + 2.0 * (a + 1) / n
			var col: Color = CLOTH[i] if a in [2, 5] else Color("f3e7c8")
			k.face(p.call(u0, c / 6.0), p.call(u1, c / 6.0), p.call(u1, (c + 1) / 6.0), p.call(u0, (c + 1) / 6.0), col)
	for s in [-1.0, 1.0]:                                    # a handle on either side, and a tail of ribbon
		k.limb(Vector3(s * 0.98, 1.0, 0), Vector3(s * 1.12, 1.12, 0), Vector3(s * 0.98, 1.24, 0), 0.025, 0.025, 5, F.BRASS_KNOB)
		k.leaf(Vector3(s * 0.96, 2.46, 0.0), Vector3(s * 0.55, 0.12, 0.05), 0.10, CLOTH[i])
	k.lathe(Vector3(0, 2.75, 0), PackedVector2Array([Vector2(0.05, 0.0), Vector2(0.10, 0.06), Vector2(0.07, 0.15), Vector2(0.002, 0.24)]), CLOTH[i], 10, 0)


func begun() -> void:
	var yaw := float(row.yaw)
	_boards.clear()
	for i in 3:
		_boards.append(near_root.get_node_or_null("board%d" % i))
		_boards[i].global_position = _at(BOARDS[i], 0.0)
		hotspot(_at(BOARDS[i], 1.1), 1.9, "chains.vanes.turn", _turn.bind(i), func(): return not solved)
	_wheel = near_root.get_node_or_null("wheel")
	_wheel.global_transform = Transform3D(Basis(U_, yaw), _at(WHEEL) + Basis(U_, yaw).z * 0.34)
	_pour = near_root.get_node_or_null("pour")
	reactor({"kind": "prop", "material": "cloth", "pos": _at(HORN, 0.4), "center": false, "radius": 1.5, "height": 2.4, "flammable": 0.0,
		"on": {"hit": func(_r, el, _pw, _i): if el == "wind": _blow()}})
	_mm = MultiMesh.new()
	_mm.transform_format = MultiMesh.TRANSFORM_3D
	_mm.use_colors = true
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = PackedVector3Array([Vector3(-0.18, 0, 0), Vector3(-0.03, 0.09, 0.03), Vector3(0.18, 0, 0), Vector3(-0.03, -0.09, 0.03)])
	a[Mesh.ARRAY_INDEX] = PackedInt32Array([0, 1, 2, 0, 2, 3])
	var leaf := ArrayMesh.new()
	leaf.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
	_leaf = StandardMaterial3D.new()                         # unlit: seen against the sun they must not be black
	_leaf.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_leaf.vertex_color_use_as_albedo = true
	_leaf.vertex_color_is_srgb = true
	_leaf.cull_mode = BaseMaterial3D.CULL_DISABLED
	leaf.surface_set_material(0, _leaf)
	_mm.mesh = leaf
	_mm.instance_count = LEAVES
	for i in LEAVES:
		_mm.set_instance_color(i, [Color("8fae4f"), Color("d6a640"), Color("c86f3a"), Color("f0e6c4")][i % 4])
	_leaves = MultiMeshInstance3D.new()
	_leaves.multimesh = _mm
	_leaves.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_leaves.custom_aabb = AABB(foot - Vector3(30, 6, 30), Vector3(60, 16, 60))
	_leaves.visible = false
	near_root.add_child(_leaves)
	var s := MultiMesh.new()
	s.transform_format = MultiMesh.TRANSFORM_3D
	var bar := BoxMesh.new()
	bar.size = Vector3(0.04, 0.04, 1.9)
	bar.material = Props.glow(Color("eafff2"), 1.0, {"alpha": 0.5})
	s.mesh = bar
	s.instance_count = STREAKS
	_streaks = MultiMeshInstance3D.new()
	_streaks.multimesh = s
	_streaks.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_streaks.custom_aabb = _leaves.custom_aabb
	_streaks.visible = false
	near_root.add_child(_streaks)


func settle_in() -> void:
	m_ = RIGHT_WAY.duplicate() if solved else START.duplicate()
	for i in 3:
		_drawn[i] = float(m_[i])
		_face(i)
	_pour.visible = solved
	_spin = 0.0
	_gone = -1.0
	_leaves.visible = false
	_streaks.visible = false


## Its cloth looks the way the rule counts: m eighths of a circle from the plan's x towards its z.
func _face(i: int) -> void:
	_boards[i].rotation = Vector3(0, float(row.yaw) + PI * 0.5 - _drawn[i] * PI / 4.0, 0)


func _turn(i: int) -> void:
	m_[i] = posmod(m_[i] + 1, 4)
	sound("door_creak", _at(BOARDS[i]), 0.7, 1.0 + 0.1 * i)
	sound("cloth_rustle", _at(BOARDS[i]), 0.5)


## A breath goes in at the horn. Everything after that is the rule's.
func _blow(quiet := false) -> void:
	if solved or _gone >= 0.0 or not awake:
		return
	var list := []
	for i in 3:
		list.append({"pos": BOARDS[i], "m": m_[i]})
	var r := Rules.stream(HORN + Vector2(1.0, 0.0), Vector2(1, 0), list, WHEEL)
	_way.resize(0)
	_long.resize(0)
	var sum := 0.0
	for p: Vector2 in r[0]:
		var at := _at(p)
		if not _way.is_empty():
			sum += at.distance_to(_way[-1])
		_way.append(at)
		_long.append(sum)
	_good = r[1]
	_there = r[2]
	_gone = 0.0
	_hit_n = 1
	var w = G.sys("weather")
	_leaf.albedo_color = Color.WHITE.lerp(Color(0.34, 0.38, 0.52), float(w.state.night) if w else 0.0)
	_leaves.visible = true
	_streaks.visible = true
	sound("gust", _way[0], 0.4 if quiet else 0.9, 1.1)
	_burst("leaves", _way[0], {"dir": (_way[1] - _way[0]).normalized(), "scale": 0.9})


func _on_way(x: float) -> Vector3:
	for j in range(1, _long.size()):
		if x <= _long[j]:
			return _way[j - 1].lerp(_way[j], (x - _long[j - 1]) / maxf(0.01, _long[j] - _long[j - 1]))
	return _way[-1]


func tick(dt: float, her: Vector3) -> void:
	super(dt, her)
	if _wheel == null or chain == null:
		return
	for i in 3:
		var d := wrapf(float(m_[i]) - _drawn[i], -2.0, 2.0)
		if absf(d) > 0.001:
			_drawn[i] = _drawn[i] + d * minf(1.0, dt * 9.0)
			_face(i)
	_spin = lerpf(_spin, 5.2 if solved else 0.0, minf(1.0, dt * 0.8))
	if _spin > 0.02:
		_angle += _spin * dt
		_wheel.basis = Basis(U_, float(row.yaw)) * Basis(Vector3.BACK, _angle)
	if _gone >= 0.0:
		_run(dt)
		return
	if solved or her.distance_squared_to(foot) > 3600.0:
		return
	var P = G.sys("player")
	if P and P.on_broom and P.broom.boosting and her.distance_squared_to(_at(HORN)) < 20.0:
		_blow()
	_squall -= dt
	if _squall <= 0.0:                                       # the wind itself, now and then
		_squall = 13.0
		_blow(true)


func _run(dt: float) -> void:
	_gone += dt * SPEED
	var end: float = _long[-1]
	if _hit_n < _way.size() - 1 and _gone > _long[_hit_n]:    # it comes to a board
		sound("cloth_rustle", _way[_hit_n], 0.9, 0.9 + 0.12 * _hit_n)
		_burst("hit_wind", _way[_hit_n], {"scale": 0.6})
		_hit_n += 1
	for i in LEAVES:
		var x := _gone - i * 0.17
		var show := x > 0.0 and x < end
		var p := _on_way(clampf(x, 0.0, end))
		var a := i * 2.4 + x * 1.1
		p += Vector3(cos(a) * 0.42, sin(a * 1.3) * 0.38, sin(a) * 0.42)
		_mm.set_instance_transform(i, Transform3D(Basis.from_euler(Vector3(a * 1.7, a, a * 0.6)) * (1.0 if show else 0.0), p))
	for i in STREAKS:
		var x := _gone - 0.4 - i * 0.42
		var p := _on_way(clampf(x, 0.0, end))
		var on := _on_way(clampf(x + 0.8, 0.0, end)) - p
		var show := x > 0.0 and on.length_squared() > 0.01
		var a := i * 1.9 + x * 0.6
		var b := Basis.looking_at(on, U_) if show else Basis.from_scale(Vector3.ZERO)
		_streaks.multimesh.set_instance_transform(i, Transform3D(b, p + b.x * cos(a) * 0.5 + b.y * sin(a) * 0.45))
	if _gone > end + LEAVES * 0.17:
		_gone = -1.0
		_leaves.visible = false
		_streaks.visible = false
	elif _gone > end and _gone - dt * SPEED <= end:
		_arrived()


## Where it ended says how many knots glow: one for each board that sent it on, one for the wheel.
func _arrived() -> void:
	if _there:
		_spin = 6.0
		sound("hit_wood", _way[-1], 0.8)
	else:
		_burst("leaves", _way[-1], {"scale": 0.7})
	while chain.i > _good:
		chain.i -= 1
		sound("cloth_rustle", cord_at, 0.5, 0.7)
	while chain.i < _good and hear("way", chain.i):
		pass


func finale() -> void:
	_pour.visible = true
	sound("splash", _way[-1] if not _way.is_empty() else foot, 0.8, 0.8)
	_burst("splash", _at(WHEEL, 0.6))


func sleep() -> void:
	super()
	_boards.clear()
	_wheel = null
	_mm = null
	_leaf = null
	_leaves = null
	_streaks = null
