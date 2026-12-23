extends "res://systems/regions/wayside.gd"
## The lookout on the Long Edge: a slab of gritstone that sticks out over forty metres of air, a post with a box of paper.
## One folds a plane, waits for the wind, lets it go and watches it get smaller. The wind comes in from the west and can
## only go up when it meets the wall; further out, over dark warm rock, kites circle because the air rises there too.
## Three flags in the meadow say how far others have got, a fourth is hers.
## Learnt from Stanage, Curbar and Froggatt Edge in the Peak District: a wall of level courses, heather on top, and under
## it the half-cut millstones nobody came back for.

const OUT := Vector3(-1, 0, 0)                  # out over the edge: west
const SIDE := Vector3(0, 0, 1)
const PACE := 0.72
const GRAVITY := 9.81
const TRIM := 9.2                               # m/s at which it glides straight
const GLIDE := 4.6                              # m forward for one down
const WARM := Vector2(88.0, 37.0)              # out and aside from the slab's tip: where the air rises
const WARM_R := 22.0
# the others: [how far (m), aside (degrees), colour]
const RIVALS := [[140.0, -9.0, "d8463c"], [200.0, 7.0, "eebc3f"], [270.0, 21.0, "4f7fc4"]]
const GRIT := "9d9184"
const RINGS := 6                                # of the wind sock

enum {IDLE, FOLDED, ALOFT, DOWN}

var mode := IDLE
var tip := Vector3.ZERO                         # the end of the slab
var pos := Vector3.ZERO                         # the plane's
var v := 0.0
var climb := 0.0                                # its path's angle to the level (rad)
var heading := 0.0                              # 0 straight out, + to the side (rad)
var flown := 0.0                                # m, the last one
var _t := 0.0
var _down := 0.0
var _plane: Node3D
var _best: Node3D
var _sock: Array = []
var _solids: Array = []


func plant() -> void:
	super()
	tip = foot + OUT * 6.2 + U_ * 0.22


## The wind's breath at the edge, 0 a lull … 1 a gust. The sock shows it.
static func gust(t: float) -> float:
	var x := 0.5 + 0.5 * sin(0.70 * t + 1.1 * sin(0.19 * t))
	return x * x * (3.0 - 2.0 * x)


## Where the top begins, going east along this z.
func _rim(z: float) -> float:
	var x := foot.x - 34.0
	var from := ground(x, z)
	while x < foot.x + 30.0:
		x += 0.75
		if ground(x, z) > from + 18.0 and ground(x + 3.0, z) - ground(x, z) < 1.6:
			return x
	return foot.x


func far() -> void:
	plant()
	var k = part("edge", {"to": 1300.0, "finish": stone()})
	var col := Color(GRIT)
	var rng := RandomNumberGenerator.new()
	rng.seed = 77
	_solids = []
	var b := Basis(U_, 0.0)
	_solids.append(F.sack(k, foot + OUT * 2.7 + U_ * -0.20, Vector3(3.5, 0.42, 1.6), b, col.lightened(0.04), 3, 10, 6.0, 0.7))      # the slab
	_solids.append(F.sack(k, foot + OUT * 0.7 + U_ * -1.45, Vector3(2.7, 0.95, 2.1), Basis(U_, 0.12), col, 4, 8, 5.0))
	for q in k._p.size():                                    # feet have worn the slab along its middle
		var c: Color = k._colors[q]
		c.a = lerpf(0.12, 1.0, smoothstep(0.35, 1.25, absf((k._p[q] as Vector3).z - foot.z)))
		k._colors[q] = c
	var i := 0
	for at in [-43.0, -30.0, -17.0, 13.0, 22.0, 38.0]:       # outcrops along the rim: a big one and what has come off it
		var big := rng.randf_range(0.75, 1.5)
		for j in rng.randi_range(1, 4):
			i += 1
			var size := big if j == 0 else rng.randf_range(0.30, 0.62) * big
			var half := Vector3(rng.randf_range(1.3, 1.9), rng.randf_range(0.55, 1.05), rng.randf_range(1.5, 2.8)) * size
			var z: float = foot.z + at + (0.0 if j == 0 else rng.randf_range(1.6, 2.9) * big * (1.0 if j % 2 else -1.0) * (1.0 + 0.5 * (j / 2)))
			var x := _rim(z) + half.x * rng.randf_range(-0.1, 0.4) + (0.0 if j == 0 else rng.randf_range(0.0, 2.6))
			var lie := Basis(U_, rng.randf_range(-0.7, 0.7)) * Basis(Vector3.BACK, rng.randf_range(-0.16, 0.10))
			_solids.append(F.sack(k, Vector3(x, ground(x + 0.8, z) + half.y * rng.randf_range(-0.55, 0.05), z), half, lie, col.darkened(rng.randf_range(0.0, 0.10)), 10 + i, 6 if size < 0.6 else 8, 5.4))
	rise(k, 0)
	for q in k._p.size():                                    # the courses of the wall stand high above its foot: moss only on ledges
		k._uvs[q] = Vector2(0.0, maxf(0.3, k._uvs[q].y))
	k = part("best", {"to": 700.0})
	_flag(k, Vector3.ZERO, Color("fff6e4"), Color("e85f86"), 1.25)


## A pole with a long pennant.
func _flag(k, at: Vector3, col: Color, edge: Color, size := 1.0) -> void:
	k.limb(at - U_ * 0.5, at + U_ * 2.4 * size, at + U_ * 5.0 * size, 0.055 * size, 0.03 * size, 6, F.PALE_WOOD)
	var top := at + U_ * 4.85 * size
	var n := 9
	for i in n:                                              # it swings the more the further it is from the pole
		var a := float(i) / n
		var c := float(i + 1) / n
		var wa := lerpf(0.62, 0.02, a) * size
		var wc := lerpf(0.62, 0.02, c) * size
		var pa := top + WIND * a * 2.5 * size - U_ * (0.62 * size + 0.35 * a * size)
		var pc := top + WIND * c * 2.5 * size - U_ * (0.62 * size + 0.35 * c * size)
		for side in 2:
			var f: int = k._p.size()
			var nrm := U_.cross(WIND) * (1.0 if side == 0 else -1.0)
			var tone := edge if i % 3 == 2 else col
			k.point(pa - U_ * wa, nrm, tone, 1, a * 0.9)
			k.point(pa + U_ * wa, nrm, tone, 1, a * 0.9)
			k.point(pc + U_ * wc, nrm, tone, 1, c * 0.9)
			k.point(pc - U_ * wc, nrm, tone, 1, c * 0.9)
			k._tri.append_array(PackedInt32Array([f, f + 2, f + 1, f, f + 3, f + 2]) if side == 1 else PackedInt32Array([f, f + 1, f + 2, f, f + 2, f + 3]))
	k.bead(at + U_ * 5.02 * size, 0.07 * size, 0.07 * size, k.BRASS, 4)


func rival(i: int) -> Vector3:
	var a := deg_to_rad(float(RIVALS[i][1]))
	var p: Vector3 = tip + (OUT * cos(a) + SIDE * sin(a)) * float(RIVALS[i][0])
	p.y = ground(p.x, p.z)
	return p


func near() -> void:
	plant()
	var rng := RandomNumberGenerator.new()
	rng.seed = 78
	var k = part("post", {"to": 190.0})
	var at := on_ground(foot.x + 1.9, foot.z + 2.7)          # the box, open towards who comes from the slab
	var b := F.basis(-PI * 0.5 - 0.35)
	k.beam(at - U_ * 0.4, at + U_ * 0.84, 0.15, F.PALE_WOOD, F.WOOD)
	k.block(at + U_ * 0.94 + b.z * 0.02, Vector3(0.78, 0.22, 0.52), F.PALE_WOOD.lightened(0.15), b, F.WOOD)
	k.block(at + b * Vector3(0, 1.07, 0.02), Vector3(0.62, 0.05, 0.38), Color("fffaf0"), b, 0)      # paper
	for i in 3:
		k.block(at + b * Vector3(0.02 * (i - 1), 1.10 + 0.004 * i, 0.03 - 0.01 * i), Vector3(0.40, 0.006, 0.28), Color(["ffffff", "f4ead6", "e8f1ff"][i]), b * Basis(U_, 0.18 * (i - 1)), 0)
	for s in [-1.0, 1.0]:                                    # posts of its little roof
		k.beam(at + b * Vector3(s * 0.34, 0.9, -0.22), at + b * Vector3(s * 0.34, 1.62, -0.22), 0.05, F.PALE_WOOD, F.WOOD)
	k.block(at + b * Vector3(0, 1.66, -0.02), Vector3(1.06, 0.05, 0.84), Color("d0694a"), b * Basis(Vector3.RIGHT, 0.24), F.TILES)
	k.cord(PackedVector3Array([at + b * Vector3(0.30, 1.40, -0.20), at + b * Vector3(0.34, 1.16, 0.10), at + b * Vector3(0.24, 1.12, 0.20)]), 0.006, F.ROPE_PALE, 0, 4)
	k.limb(at + b * Vector3(0.24, 1.12, 0.20), at + b * Vector3(0.18, 1.12, 0.22), at + b * Vector3(0.10, 1.125, 0.23), 0.010, 0.004, 6, Color("e0a83c"))      # a pencil
	k.block(at + b * Vector3(0, 0.95, 0.275), Vector3(0.44, 0.13, 0.012), F.CREAM, b, F.PAINTED)
	_paper(k, Transform3D(b * Basis(U_, 0.7), at + b * Vector3(-0.17, 1.17, 0.0)), 0.85, 1)
	F.bench(k, on_ground(foot.x + 3.4, foot.z - 2.4), PI * 0.5 + 0.12, 2.0)
	k = part("mast", {"to": 260.0})
	var m := _mast()
	k.limb(m - U_ * 0.4, m + U_ * 1.8, m + U_ * 3.6, 0.055, 0.035, 7, F.PALE_WOOD)
	k.bead(m + U_ * 3.64, 0.06, 0.06, k.BRASS, 4)
	for i in RINGS:                                          # the sock: short cones, one hung on the other
		var c = part("sock%d" % i, {"to": 260.0})
		var r0 := lerpf(0.20, 0.10, float(i) / RINGS)
		var r1 := lerpf(0.20, 0.10, float(i + 1) / RINGS)
		c.lathe(Vector3.ZERO, PackedVector2Array([Vector2(r0, 0.0), Vector2(r1, 0.30)]), Color("ee6a43") if i % 2 == 0 else Color("fff4e2"), 12, 0, c.axis_basis(Vector3(0, 0, 1)))
		c.lathe(Vector3.ZERO, PackedVector2Array([Vector2(r1, 0.30), Vector2(r0, 0.0)]), (Color("ee6a43") if i % 2 == 0 else Color("fff4e2")).darkened(0.25), 12, 0, c.axis_basis(Vector3(0, 0, 1)))
	k = part("flags", {"to": 700.0})
	for i in 3:
		_flag(k, rival(i), Color(str(RIVALS[i][2])), Color("fff4e2"))
	k = part("mill", {"to": 200.0, "finish": stone()})      # half-cut millstones, one of them has become a table
	var table := on_ground(foot.x + 5.4, foot.z - 2.7)
	_mill(k, table + U_ * 0.36, Basis(), 0.72)
	F.sack(k, table + U_ * 0.02, Vector3(0.40, 0.36, 0.42), Basis(), Color(GRIT), 200, 6)
	var lean := on_ground(foot.x + 1.4, foot.z - 7.6)
	F.sack(k, lean + U_ * 0.30, Vector3(1.1, 0.75, 0.9), Basis(U_, 0.4), Color(GRIT), 201, 7)
	_mill(k, lean + Vector3(1.25, 0.52, 0.25), Basis(Vector3.BACK, -1.22), 0.68)
	for i in 5:
		var z: float = foot.z + [-31.0, -17.0, 11.0, 24.0, 38.0][i]
		var p := on_ground(_rim(z) - 21.0 - 2.0 * (i % 3), z)
		_mill(k, p + U_ * [0.10, 0.46, 0.12, 0.40, 0.10][i], Basis(U_, i * 1.3) * Basis(Vector3.BACK, [0.10, 1.05, -0.12, 0.9, 0.05][i]), [0.75, 0.62, 0.80, 0.70, 0.66][i])
	for i in 11:                                             # dark slabs in the meadow: the sun warms them, the air above them goes up
		var a := i * 2.4
		var q := tip + OUT * WARM.x + SIDE * WARM.y + Vector3(cos(a), 0, sin(a)) * 3.4 * sqrt(i)
		q.y = ground(q.x, q.z) + 0.06
		F.sack(k, q, Vector3(rng.randf_range(1.5, 2.7), 0.26, rng.randf_range(1.2, 2.2)), Basis(U_, rng.randf() * TAU), Color("5d5753"), 220 + i, 6, 4.0)
	rise(k, 0)
	k = part("plane", {"to": 900.0})
	_paper(k, Transform3D(), 1.0, 2)


func _mast() -> Vector3:
	return on_ground(foot.x + 0.6, foot.z - 3.4)


func _mill(k, at: Vector3, turn: Basis, r: float) -> void:
	var col := Color(GRIT).lightened(0.10)
	k.lathe(at - turn * U_ * 0.14, PackedVector2Array([Vector2(0.11, 0.0), Vector2(r, 0.0), Vector2(r * 1.02, 0.05), Vector2(r, 0.26), Vector2(r * 0.93, 0.29), Vector2(0.16, 0.30), Vector2(0.11, 0.26), Vector2(0.11, 0.0)]), col, 20, 0, turn)


## A folded plane, nose along +z.
func _paper(k, x: Transform3D, size: float, pen: int) -> void:
	var white := Color("fffdf6")
	var shade := Color("e9e6f2")
	var ink := Color(["d8574a", "4d7fc0", "e58a3a"][pen % 3])
	for s: float in [-1.0, 1.0]:
		var nose := x * (Vector3(0, 0, 0.27) * size)
		var tail := x * (Vector3(0.008 * s, 0.0, -0.21) * size)
		var wing := x * (Vector3(0.175 * s, 0.045, -0.21) * size)
		var keel := x * (Vector3(0.0, -0.075, -0.19) * size)
		F.tri(k, nose, wing, tail, white)
		F.tri(k, nose, tail, keel, shade)
		var lift := x.basis * Vector3(-0.03 * s, 0.10, 0) * 0.02 * size
		F.tri(k, x * (Vector3(0.060 * s, 0.018, -0.10) * size) + lift, x * (Vector3(0.150 * s, 0.040, -0.20) * size) + lift, x * (Vector3(0.115 * s, 0.031, -0.20) * size) + lift, ink)


func wake() -> void:
	for h: PackedVector3Array in _solids:
		var c := ConvexPolygonShape3D.new()
		c.points = h
		solid(c, Transform3D())
	var at := on_ground(foot.x + 1.9, foot.z + 2.7)
	solid_cylinder(at, 0.30, 1.6)
	solid_cylinder(_mast(), 0.09, 3.6)
	solid_cylinder(on_ground(foot.x + 5.4, foot.z - 2.7), 0.72, 0.62)
	solid_box(Transform3D(F.basis(PI * 0.5 + 0.12), on_ground(foot.x + 3.4, foot.z - 2.4) + U_ * 0.23), Vector3(2.0, 0.46, 0.46))
	for i in 3:
		solid_cylinder(rival(i), 0.07, 4.0)
		hotspot(rival(i) + U_ * 1.1, 2.6, "regions.long_edge.read", _read.bind(i))
	hotspot(at + U_ * 1.0, 1.9, "regions.long_edge.fold", _fold, func(): return mode != FOLDED and mode != ALOFT)
	hotspot(foot + OUT * 3.6 + U_ * 1.0, 3.0, "regions.long_edge.throw", _throw, func(): return mode == FOLDED)
	guests("eagles", PackedVector2Array([Vector2(tip.x - WARM.x, tip.z + WARM.y)]), 8.5, 17.5)
	guests("swallows", PackedVector2Array([Vector2(foot.x - 16.0, foot.z + 14.0), Vector2(foot.x - 14.0, foot.z - 22.0)]), 6.0, 19.0)


func begin() -> void:
	super()
	_best = root.get_node_or_null("best")
	_plane = near_root.get_node_or_null("plane") if near_root else null
	_sock = []
	if near_root:
		for i in RINGS:
			_sock.append(near_root.get_node_or_null("sock%d" % i))
	mode = IDLE
	if _plane:
		_plane.visible = false
	_mark()


func sleep() -> void:
	mode = IDLE
	_plane = null
	_sock = []


## Her own flag, where her farthest came down.
func _mark() -> void:
	if _best == null:
		return
	var st := state()
	_best.visible = st.has("x")
	if st.has("x"):
		_best.position = on_ground(float(st.x), float(st.z))


func _read(i: int) -> void:
	say("flag_%d" % i, {"n": _steps(float(RIVALS[i][0]))}, 7.0)


static func _steps(m: float) -> String:
	return preload("res://systems/regions/paths.gd")._numeral(int(m / PACE))


func _fold() -> void:
	var P = G.sys("player")
	if P and P.has_method("act"):
		P.act("pickup")
	mode = FOLDED
	_plane.visible = true
	sound("paper", foot, 0.8, 1.1)
	say("folded" if not bool(state().get("folded", false)) else "again")
	state()["folded"] = true


## It goes where she looks; how steep she throws hardly matters, what the wind does then matters a lot.
func _throw() -> void:
	var P = G.sys("player")
	var cam: Camera3D = W.get_viewport().get_camera_3d() if W and W.is_inside_tree() else null
	var look: Vector3 = -cam.global_transform.basis.z if cam else OUT
	var from: Vector3 = (P.pos as Vector3) + U_ * 1.5 if P else tip + U_ * 1.5
	if Vector2(look.x, look.z).normalized().dot(Vector2(OUT.x, OUT.z)) < 0.35:
		say("inland")
		return
	if P:
		if "yaw" in P:
			P.yaw = atan2(look.x, look.z)
		if P.has_method("act"):
			P.act("cast_throw")
	launch(from, atan2(look.dot(SIDE), look.dot(OUT)), clampf(asin(clampf(look.y, -1.0, 1.0)), -0.6, 0.8))


func launch(from: Vector3, aside: float, up: float) -> void:
	mode = ALOFT
	pos = from + (OUT * cos(aside) + SIDE * sin(aside)) * 0.5
	v = 10.5
	climb = up
	heading = aside
	if _plane:
		_plane.visible = true
	sound("whoosh", from, 0.35, 1.7)


func tick(dt: float, her: Vector3) -> void:
	super(dt, her)
	_t += dt
	_show_wind()
	match mode:
		FOLDED:
			var P = G.sys("player")
			if P and _plane:
				_plane.visible = true
				var turn := Basis(U_, float(P.yaw))
				_plane.transform = Transform3D(turn * Basis(Vector3.RIGHT, -0.12), (P.pos as Vector3) + turn * Vector3(-0.27, 1.12, 0.36))
			if her.distance_squared_to(foot) > 900.0:        # she has gone off with it: it goes back into the box
				mode = IDLE
				if _plane:
					_plane.visible = false
		ALOFT:
			var h := dt * 0.5
			for i in 2:
				_glide(h, _t + h * i)
			_lay(her)
			if pos.y <= maxf(W.height_at(pos.x, pos.z), 0.0) + 0.06:
				_land()
		DOWN:
			_down += dt
			if _down > 40.0:
				mode = IDLE
				if _plane:
					_plane.visible = false


func _show_wind() -> void:
	if _sock.is_empty() or _sock[0] == null:
		return
	var g := gust(_t)
	var p := _mast() + U_ * 3.42
	var fall := lerpf(1.35, 0.06, g)
	for i in RINGS:
		var a := fall * (0.75 + 0.10 * i) + 0.05 * sin(_t * 9.0 + i * 1.1) * (0.3 + g)
		var d := (WIND * cos(minf(a, 1.5)) - U_ * sin(minf(a, 1.5)) + SIDE * 0.10 * sin(_t * 2.3 + i * 0.5)).normalized()
		var x := U_.cross(d).normalized()
		_sock[i].transform = Transform3D(Basis(x, d.cross(x), d), p)
		p += d * 0.28


## One step of the flight: a glider that seeks its own speed, carried by the wind and by air that rises.
func _glide(h: float, t: float) -> void:
	var g := gust(t)
	var out := (pos - tip).dot(OUT)
	var aside := (pos - tip).dot(SIDE)
	var lift := 3.4 * g * exp(-pow(maxf(0.0, out - 2.0) / 20.0, 2.0))
	lift += 3.6 * _warmth() * exp(-(pow(out - WARM.x, 2.0) + pow(aside - WARM.y, 2.0)) / (WARM_R * WARM_R))
	v = maxf(0.8, v + (-GRAVITY * sin(climb) - GRAVITY / (GLIDE * TRIM * TRIM) * v * v) * h)
	climb += (GRAVITY * v / (TRIM * TRIM) - GRAVITY * cos(climb) / v) * h
	heading += 0.030 * sin(t * 0.8 + 1.0) * h
	pos += (OUT * cos(heading) + SIDE * sin(heading)) * v * cos(climb) * h + U_ * (v * sin(climb) + lift) * h + WIND * g * 3.4 * h


## The rock is warm from mid-morning to the evening.
func _warmth() -> float:
	var sky = G.sys("sky")
	if sky == null or not sky.has_method("hour"):
		return 1.0
	var h: float = sky.hour()
	return smoothstep(8.0, 10.0, h) * (1.0 - smoothstep(17.5, 19.5, h))


func _lay(her: Vector3) -> void:
	if _plane == null:
		return
	var d := (OUT * cos(heading) + SIDE * sin(heading)) * cos(climb) + U_ * sin(climb)
	var x := U_.cross(d).normalized()
	var roll := 0.30 * sin(_t * 1.9) + 0.10 * sin(_t * 5.3)
	var size := clampf(pos.distance_to(her) / 13.0, 1.0, 6.5)      # a real one would be gone from sight after thirty metres
	_plane.transform = Transform3D(Basis(x, d.cross(x), d) * Basis(Vector3.BACK, roll) * Basis.from_scale(Vector3.ONE * size), pos)


func _land() -> void:
	mode = DOWN
	_down = 0.0
	pos.y = maxf(W.height_at(pos.x, pos.z), 0.0) + 0.05
	flown = Vector2(pos.x - tip.x, pos.z - tip.z).length()
	if _plane:
		_plane.transform.origin = pos
	var st := state()
	var before := float(st.get("best", 0.0))
	var beaten := int(st.get("beaten", 0))
	if flown > before:
		st["best"] = flown
		st["x"] = pos.x
		st["z"] = pos.z
		_mark()
	var now := 0
	for r: Array in RIVALS:
		if flown > float(r[0]):
			now += 1
	if now > beaten:
		st["beaten"] = now
		say("beat_%d" % (now - 1), {"n": _steps(flown)}, 6.0)
		if now == RIVALS.size():
			done()
			say("all", {}, 7.0)
	elif flown > before:
		say("best" if before > 0.0 else "first", {"n": _steps(flown)})
	else:
		say("landed", {"n": _steps(flown)})
