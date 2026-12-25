extends "res://systems/regions/wayside.gd"
## A kite that got away and hangs in a tree. A gust or two shakes it loose, or she flies up and takes it down. Put up again
## from the post it stays aloft on its string, seen from far off; after dark it carries a small lamp.
## Learnt from the sand swallows of Beijing and the kites of Weifang.

const PAPER := F.PAINTED
const SIZE := 1.35
const HIGH := [27.0, 33.0, 25.0, 38.0]          # m of string
const RIBBONS := ["d8504a", "ffce6a", "a9cdea", "f2f7ff"]
const SHAKES := 2.0
const BITS := 10                                # pieces of the string
const REACH := 26.0                             # m a gust carries
enum { STUCK, FALLING, LOOSE, RISING, FLYING }

var mode := STUCK
var pos := Vector3.ZERO                         # where the kite is
var _s := 0.0                                   # s in this mode
var _t := 0.0
var _shook := 0.0
var _swing := 0.0
var _loop := 0.0                                # s left of a loop
var _kite: Node3D
var _cord: MultiMesh
var _caught := Vector3.ZERO
var _out := Vector3.BACK                        # from the trunk to it
var _last := Vector3.ZERO


func _tree() -> Vector3:
	return on_ground(float(row.trees[0][0]), float(row.trees[0][1]))


func far() -> void:
	plant()
	_out = Vector3(float(row.hang[0]), 0, float(row.hang[2]))
	_caught = _tree() + _out + U_ * float(row.hang[1])
	var k = part("kite", {"to": 900.0})
	match k_:
		0: _swallow(k)
		1: _goldfish(k)
		2: _moon(k)
		_: _whale(k)
	k.bead(Vector3(0, -0.05, 0.24) * SIZE, 0.085, 0.10, Color("ffd38a"), 2)
	k = part("cord", {"to": 1.0})                 # one metre of string along z, set out by _string()
	k.beam(Vector3.ZERO, Vector3(0, 0, 1), 0.016, Color("fff3dc"), PAPER)


func _x(z := 0.0) -> Transform3D:
	return Transform3D(Basis().scaled(Vector3.ONE * SIZE), Vector3(0, 0, z * SIZE))


func _pair(k, outline: PackedVector2Array, z: float, col: Color, bow := 0.0) -> void:
	F.sheet(k, outline, _x(z), col, PAPER, bow)
	F.sheet(k, F.mirrored(outline), _x(z), col, PAPER, bow)


## The same on both faces of the paper.
func _on(k, outline: PackedVector2Array, z: float, col: Color, bow := 0.0) -> void:
	F.sheet(k, outline, _x(z), col, PAPER, bow)
	F.sheet(k, outline, _x(-z), col, PAPER, bow)


func _on_pair(k, outline: PackedVector2Array, z: float, col: Color, bow := 0.0) -> void:
	_on(k, outline, z, col, bow)
	_on(k, F.mirrored(outline), z, col, bow)


func _tails(k, from: Array, long: float) -> void:
	for q: Vector2 in from:
		F.ribbon(k, Vector3(q.x, q.y, 0) * SIZE, Vector3(0, -1, 0), Vector3(1, 0, 0), long, 0.15, Color(RIBBONS[k_]), 1.5)


func _swallow(k) -> void:
	var ink := Color("2f4c8c")
	var milk := Color("fff4e0")
	_pair(k, PackedVector2Array([Vector2(0.0, 0.52), Vector2(0.42, 0.66), Vector2(0.95, 0.62), Vector2(1.42, 0.36), Vector2(1.62, 0.0), Vector2(1.12, 0.14), Vector2(0.60, 0.10), Vector2(0.20, -0.10), Vector2(0.0, -0.12)]), 0.0, ink, 0.10)
	_on_pair(k, PackedVector2Array([Vector2(0.34, 0.54), Vector2(0.88, 0.52), Vector2(1.26, 0.28), Vector2(0.86, 0.30), Vector2(0.38, 0.26)]), 0.012, milk, 0.10)
	for q: Array in [[0.56, 0.41, 0.075, "d8504a"], [0.80, 0.41, 0.065, "ffbf5a"], [1.02, 0.355, 0.05, "d8504a"]]:
		_on_pair(k, F.oval(Vector2(q[0], q[1]), q[2], q[2], 10), 0.022, Color(q[3]), 0.10)
	_on(k, F.oval(Vector2(0, 0.10), 0.21, 0.62, 16), 0.024, milk)
	_on(k, F.oval(Vector2(0, -0.10), 0.13, 0.32, 12), 0.032, Color("e88a72"))
	_on(k, F.oval(Vector2(0, 0.76), 0.19, 0.20, 14), 0.030, ink)
	_on_pair(k, F.oval(Vector2(0.095, 0.80), 0.060, 0.060, 10), 0.038, milk)
	_on_pair(k, F.oval(Vector2(0.095, 0.80), 0.026, 0.026, 8), 0.044, Color("1c1a26"))
	_on(k, PackedVector2Array([Vector2(-0.05, 0.92), Vector2(0.0, 1.06), Vector2(0.05, 0.92)]), 0.030, Color("f0a040"))
	_pair(k, PackedVector2Array([Vector2(0.0, -0.40), Vector2(0.13, -0.44), Vector2(0.46, -1.26), Vector2(0.31, -1.34), Vector2(0.03, -0.72)]), 0.0, ink)
	_tails(k, [Vector2(-0.38, -1.28), Vector2(0.38, -1.28)], 2.6)


func _goldfish(k) -> void:
	var red := Color("ee5a34")
	var gold := Color("ffb04a")
	_on(k, F.oval(Vector2(0, 0.25), 0.44, 0.76, 20), 0.014, red)
	_on(k, F.oval(Vector2(0, 0.10), 0.29, 0.50, 16), 0.024, Color("ffd88c"))
	for i in 9:                                              # scales
		var q := Vector2((float(i % 3) - 1.0) * 0.17 + 0.085 * float(i / 3 % 2), 0.36 - 0.19 * float(i / 3))
		_on(k, F.oval(q, 0.085, 0.070, 9), 0.032, gold)
	_on_pair(k, F.oval(Vector2(0.31, 0.74), 0.135, 0.135, 12), 0.034, Color("fffaf0"))
	_on_pair(k, F.oval(Vector2(0.33, 0.76), 0.066, 0.066, 10), 0.042, Color("241c2a"))
	_pair(k, PackedVector2Array([Vector2(0.36, 0.34), Vector2(0.82, 0.52), Vector2(1.12, 0.36), Vector2(1.02, 0.06), Vector2(0.72, -0.06), Vector2(0.36, 0.02)]), 0.0, gold, 0.06)
	_pair(k, PackedVector2Array([Vector2(0.26, -0.24), Vector2(0.62, -0.30), Vector2(0.66, -0.56), Vector2(0.30, -0.46)]), 0.0, gold)
	F.sheet(k, PackedVector2Array([Vector2(-0.12, -0.42), Vector2(0.12, -0.42), Vector2(0.62, -0.82), Vector2(0.78, -1.28), Vector2(0.50, -1.50), Vector2(0.24, -1.18), Vector2(0.0, -1.62), Vector2(-0.24, -1.18), Vector2(-0.50, -1.50),
			Vector2(-0.78, -1.28), Vector2(-0.62, -0.82)]), _x(), red.lightened(0.10), PAPER)
	for s in [-0.36, 0.0, 0.36]:
		_on(k, PackedVector2Array([Vector2(s * 0.3 - 0.025, -0.55), Vector2(s * 0.3 + 0.025, -0.55), Vector2(s * 1.35 + 0.02, -1.24), Vector2(s * 1.35 - 0.02, -1.24)]), 0.012, gold)
	_tails(k, [Vector2(-0.60, -1.42), Vector2(0.0, -1.56), Vector2(0.60, -1.42)], 1.9)


func _moon(k) -> void:
	var gold := Color("ffe08c")
	var n := 22
	for i in n:                                              # the crescent, open to the right
		var a0 := lerpf(0.62, TAU - 0.62, float(i) / n)
		var a1 := lerpf(0.62, TAU - 0.62, float(i + 1) / n)
		var o0 := Vector2(cos(a0), sin(a0))
		var o1 := Vector2(cos(a1), sin(a1))
		var i0 := Vector2(0.44, 0.0) + (o0 * 1.0 - Vector2(0.44, 0.0)).normalized() * 0.72
		var i1 := Vector2(0.44, 0.0) + (o1 * 1.0 - Vector2(0.44, 0.0)).normalized() * 0.72
		if i0.distance_to(Vector2(0.44, 0)) > o0.distance_to(Vector2(0.44, 0)):
			i0 = o0
		if i1.distance_to(Vector2(0.44, 0)) > o1.distance_to(Vector2(0.44, 0)):
			i1 = o1
		F.sheet(k, PackedVector2Array([o0, o1, i1, i0]), _x(), gold, PAPER)
		_on(k, PackedVector2Array([o0, o1, o1 * 0.92, o0 * 0.92]), 0.012, Color("5f86c4"))
	_on(k, PackedVector2Array([Vector2(-0.66, 0.24), Vector2(-0.44, 0.17), Vector2(-0.43, 0.215), Vector2(-0.65, 0.285)]), 0.016, Color("3a3350"))   # a closed eye
	_on(k, PackedVector2Array([Vector2(-0.56, -0.30), Vector2(-0.36, -0.22), Vector2(-0.35, -0.265), Vector2(-0.55, -0.345)]), 0.016, Color("c8584e"))
	_on(k, F.oval(Vector2(-0.60, -0.06), 0.10, 0.08, 10), 0.014, Color("ffb7a0"))
	var star := PackedVector2Array()
	for i in 10:
		star.append(Vector2(0.62, -0.02) + Vector2(sin(TAU * i / 10.0), cos(TAU * i / 10.0)) * (0.27 if i % 2 == 0 else 0.115))
	F.sheet(k, star, _x(), Color("fff6d2"), PAPER)
	k.beam(Vector3(0.80, 0.56, 0) * SIZE, Vector3(0.62, 0.25, 0) * SIZE, 0.012, Color("fff3dc"), PAPER)
	_tails(k, [Vector2(-0.62, -0.78), Vector2(-0.10, -0.99), Vector2(0.42, -0.90)], 2.3)


func _whale(k) -> void:
	var blue := Color("5b83bb")
	var pale := Color("e6f1fb")
	F.sheet(k, PackedVector2Array([Vector2(0, 1.42), Vector2(0.30, 1.28), Vector2(0.50, 0.90), Vector2(0.54, 0.38), Vector2(0.40, -0.18), Vector2(0.20, -0.74), Vector2(0.09, -1.16), Vector2(-0.09, -1.16), Vector2(-0.20, -0.74),
			Vector2(-0.40, -0.18), Vector2(-0.54, 0.38), Vector2(-0.50, 0.90), Vector2(-0.30, 1.28)]), _x(), blue, PAPER)
	_on(k, PackedVector2Array([Vector2(0, 1.30), Vector2(0.20, 1.16), Vector2(0.33, 0.80), Vector2(0.32, 0.38), Vector2(0.18, 0.02), Vector2(0, -0.12), Vector2(-0.18, 0.02), Vector2(-0.32, 0.38), Vector2(-0.33, 0.80), Vector2(-0.20, 1.16)]), 0.014, pale)
	for i in 5:
		var x := (i - 2) * 0.105
		_on(k, PackedVector2Array([Vector2(x - 0.014, 1.10 - absf(x) * 0.8), Vector2(x + 0.014, 1.10 - absf(x) * 0.8), Vector2(x * 0.7 + 0.010, 0.10 + absf(x) * 0.6), Vector2(x * 0.7 - 0.010, 0.10 + absf(x) * 0.6)]), 0.022, blue.lightened(0.18))
	_on_pair(k, F.oval(Vector2(0.415, 0.86), 0.050, 0.062, 10), 0.024, Color("1f2236"))
	_on_pair(k, F.oval(Vector2(0.425, 0.875), 0.018, 0.020, 7), 0.030, Color("ffffff"))
	_pair(k, PackedVector2Array([Vector2(0.50, 0.58), Vector2(0.95, 0.46), Vector2(1.34, 0.16), Vector2(1.46, -0.10), Vector2(1.06, 0.02), Vector2(0.52, 0.22)]), 0.0, blue.darkened(0.08), 0.07)
	_pair(k, PackedVector2Array([Vector2(0.0, -1.04), Vector2(0.34, -1.16), Vector2(0.86, -1.10), Vector2(0.74, -1.42), Vector2(0.28, -1.44), Vector2(0.0, -1.30)]), 0.0, blue.darkened(0.08))
	_tails(k, [Vector2(-0.62, -1.36), Vector2(0.0, -1.28), Vector2(0.62, -1.36)], 2.8)


func near() -> void:
	plant()
	var k = part("post", {"to": 160.0})
	var up := U_ * 1.32
	k.limb(foot - U_ * 0.5, foot + U_ * 0.6, foot + up, 0.075, 0.055, 7, F.OAK.lightened(0.12))
	var b := F.basis(atan2(WIND.x, WIND.z))
	for s in [-1.0, 1.0]:                                    # the fork that holds the reel
		k.limb(foot + up - U_ * 0.10, foot + up + b * Vector3(s * 0.16, 0.05, 0), foot + up + b * Vector3(s * 0.17, 0.24, 0), 0.032, 0.022, 6, F.OAK.lightened(0.05))
	var axle := foot + up + U_ * 0.19
	k.beam(axle - b.x * 0.25, axle + b.x * 0.25, 0.026, F.PALE_WOOD)
	k.lathe(axle - b.x * 0.115, PackedVector2Array([Vector2(0.004, 0.0), Vector2(0.115, 0.0), Vector2(0.115, 0.018), Vector2(0.070, 0.022), Vector2(0.076, 0.115), Vector2(0.070, 0.208), Vector2(0.115, 0.212), Vector2(0.115, 0.230), Vector2(0.004, 0.230)]),
			Color("e4d3ac"), 12, 0, k.axis_basis(b.x))
	k.beam(axle + b.x * 0.25, axle + b.x * 0.25 + b.z * 0.12, 0.022, F.PALE_WOOD)
	F.ribbon(k, foot + up - U_ * 0.16, Vector3(0, -1, 0), b.x, 0.62, 0.09, Color(RIBBONS[k_]), 0.35)
	k = part("stones", {"to": 120.0, "finish": stone()})
	for i in 6:
		var a := TAU * i / 6.0 + k_
		F.crag(k, foot + Vector3(cos(a), 0, sin(a)) * 0.23 + U_ * 0.02, Vector3(0.14, 0.10, 0.12), a, Color("9aa0a8"), i + k_ * 7, -1000.0, 1)
	rise(k, 0)


func wake() -> void:
	solid_cylinder(foot, 0.10, 1.5)
	var h = hotspot(_caught, 3.8, "regions.kite.take", _loosen, func(): return mode == STUCK)
	if h:
		h.o.broom = true                              # it hangs in a crown: she reaches it from the saddle
	hotspot(foot + U_ * 1.0, 2.2, "regions.kite.launch", _launch, func(): return mode == LOOSE)
	hotspot(foot + U_ * 1.0, 2.2, "regions.kite.tug", _tug, func(): return mode == FLYING and _loop <= 0.0)
	G.on("spell:cast", _cast)
	guests("songbirds", PackedVector2Array([Vector2(_caught.x + 3.0, _caught.z + 4.0)]), 6.0, 19.0)


func sleep() -> void:
	G.off("spell:cast", _cast)


func begin() -> void:
	super()
	_kite = root.get_node_or_null("kite")
	var line: MeshInstance3D = root.get_node_or_null("cord")
	if line and _cord == null:
		_cord = MultiMesh.new()
		_cord.transform_format = MultiMesh.TRANSFORM_3D
		_cord.mesh = line.mesh
		_cord.instance_count = BITS
		var mi := MultiMeshInstance3D.new()
		mi.name = "string"
		mi.multimesh = _cord
		mi.material_override = line.material_override
		mi.visibility_range_end = 130.0
		mi.custom_aabb = AABB(foot - Vector3(50, 5, 50), Vector3(100, 60, 100))
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(mi)
		line.visible = false
	var st := state()
	_shook = 0.0
	_s = 99.0
	mode = FLYING if bool(st.get("done", false)) else (LOOSE if bool(st.get("loose", false)) else STUCK)
	_place(0.0)


func _cast(e) -> void:
	var g: Dictionary = Shore.cast_of(e, "wind")
	if g.is_empty() or mode != STUCK:
		return
	var from: Vector3 = g.from
	var to := Vector2(_caught.x - from.x, _caught.z - from.z)
	if to.length() > REACH * (1.3 if g.big else 1.0):
		return
	if to.length() > 2.5 and to.normalized().dot(g.to) < 0.80:
		return
	_shook += SHAKES if g.big else 1.0
	_swing = 1.0
	sound("leaves", _caught, 0.8)
	sound("cloth", _caught, 0.6, 1.2)
	var fx = G.sys("fx")
	if fx:
		fx.burst("leaves", _caught, {"count": 14})
	if _shook >= SHAKES:
		_loosen()
	else:
		say("shake")


func _loosen() -> void:
	if mode != STUCK:
		return
	mode = FALLING
	_s = 0.0
	_last = _caught
	state()["loose"] = true
	sound("cloth_rustle", _caught, 0.8)


func _launch() -> void:
	if mode != LOOSE:
		return
	var P = G.sys("player")
	if P and P.has_method("act"):
		P.act("cast_lob")
	mode = RISING
	_s = 0.0
	_last = pos
	sound("whoosh", foot, 0.6, 1.1)
	sound("cloth", foot, 0.8, 0.9)


func _tug() -> void:
	_loop = 2.6
	var P = G.sys("player")
	if P and P.has_method("act"):
		P.act("interact")
	sound("cloth", foot, 0.6, 1.3)


## Where it hangs in the wind at time t on a string of that length.
func _aloft(t: float, long: float) -> Vector3:
	var el := 1.02 + 0.06 * sin(t * 0.31 + k_)
	var side := U_.cross(WIND)
	var k: float = long / float(HIGH[k_])
	return foot + U_ * 1.5 + WIND * long * cos(el) + U_ * long * sin(el) + side * k * (2.7 * sin(t * 0.43 + k_ * 2.0) + 1.1 * sin(t * 0.97)) + U_ * k * 1.1 * sin(t * 0.63 + 1.0)


func _lying() -> Transform3D:
	var b := F.basis(atan2(WIND.x, WIND.z) + 0.9)
	return Transform3D(b * Basis(Vector3.RIGHT, -0.42), foot + b * Vector3(0.0, 1.62, -0.72))


func _hanging() -> Basis:
	return Basis(U_, atan2(_out.x, _out.z) + 0.25) * Basis(Vector3.BACK, [0.7, -0.6, 0.5, 0.9][k_]) * Basis(Vector3.RIGHT, -0.25)


func drift(dt: float) -> void:
	if _kite == null:
		return
	var her: Vector3 = sys._her
	if not her.is_finite() or her.distance_squared_to(foot) > 950.0 * 950.0:
		return
	_t += dt
	_s += dt
	_swing = maxf(0.0, _swing - dt * 0.7)
	_loop = maxf(0.0, _loop - dt)
	_place(dt)


func _place(dt: float) -> void:
	if _kite == null:
		return
	var tail := foot + U_ * 1.5
	var b := Basis()
	match mode:
		STUCK:
			var sway := 0.05 * sin(_t * 1.7) + 0.35 * _swing * sin(_t * 14.0)
			pos = _caught + U_ * 0.12 * sin(_t * 1.1)
			b = _hanging() * Basis(Vector3.BACK, sway)
			tail = pos - U_ * 2.6 + WIND * 0.5 * sin(_t * 0.9)
		FALLING:
			var u := clampf(_s / 3.0, 0.0, 1.0)
			var lie := _lying()
			var side := U_.cross(WIND)
			var e := u * u * (3.0 - 2.0 * u)
			pos = _last.lerp(lie.origin, e) + side * sin(u * TAU * 1.5) * 1.5 * (1.0 - u) + U_ * 0.5 * sin(u * TAU * 1.5 + 1.0) * (1.0 - u)
			b = _hanging().slerp(lie.basis, e) * Basis(Vector3.BACK, 0.7 * sin(u * TAU * 1.5) * (1.0 - u))
			tail = pos.lerp(tail, u)
			if u >= 1.0:
				mode = LOOSE
				sound("cloth", foot, 0.5)
				say("fell")
		LOOSE:
			var lie := _lying()
			pos = lie.origin
			b = lie.basis
		_:
			var long: float = HIGH[k_]
			var u := 1.0
			if mode == RISING:
				u = clampf(_s / 6.5, 0.0, 1.0)
				long = lerpf(2.4, long, u * u * (3.0 - 2.0 * u))
			var p := _aloft(_t, long)
			if mode == RISING:
				p = _last.lerp(p, smoothstep(0.0, 0.22, u))
				if u >= 1.0:
					mode = FLYING
					finish("k%d" % k_)
			var roll := 0.0
			var z := (tail - p).normalized()
			var y := (U_ - z * z.y).normalized()
			var x := y.cross(z)
			if _loop > 0.0:                                  # once round, nose first
				var a := TAU * smoothstep(0.0, 1.0, 1.0 - _loop / 2.6)
				p += (x * sin(a) + y * (cos(a) - 1.0)) * 4.2
				roll = -a
			elif dt > 0.0:
				roll = clampf(-(p - pos).dot(x) / dt * 0.12, -0.5, 0.5)
			pos = p
			b = Basis(x, y, z) * Basis(Vector3(0, 0, 1), roll)
	_kite.transform = Transform3D(b, pos)
	_string(pos, tail)


func _string(a: Vector3, c: Vector3) -> void:
	if _cord == null:
		return
	var sag := 0.05 * a.distance_to(c)
	var last := a
	for i in BITS:
		var t := float(i + 1) / BITS
		var p := a.lerp(c, t) - U_ * sag * 4.0 * t * (1.0 - t)
		var d := p - last
		var l := maxf(d.length(), 0.001)
		var z := d / l
		var x := (U_.cross(z) if absf(z.y) < 0.99 else Vector3.RIGHT.cross(z)).normalized()
		_cord.set_instance_transform(i, Transform3D(Basis(x, z.cross(x), z * l), last))
		last = p
