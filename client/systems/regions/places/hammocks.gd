extends "res://systems/regions/place.gd"
## 吊床林, the hammock wood of the Hollow Cedars (docs/systems/regions.md): five cedars in a ring, three hammocks between them,
## one of them ten metres up. Lying in one, she looks straight up where the five crowns close round a piece of sky.

const F := Forms
const TreeKit := preload("res://systems/world/tree_kit.gd")
const U_ := Vector3.UP
const C := Vector2(-692.0, -1020.0)
# which two trees (data/regions.json trees), how high its lowest point hangs, its colours
const BEDS := [[0, 1, 0.72, ["d98f3a", "f3e4c0", "b8562f"]], [2, 3, 0.78, ["3f6f8c", "efe6cf", "7fa6a0"]], [1, 2, 10.4, ["b5493f", "f0dcb4", "8a3a44"]]]
const STAY := 17.0                             # s the view upwards is held if she keeps still

var trees: Array = []                          # [foot, radius] of the five
var beds: Array = []                           # [lowest point, along, tree a, tree b]
var _in := -1
var _t := 0.0
var _seen := 0


func _lay() -> void:
	if not trees.is_empty():
		return
	for q: Array in row.get("trees", []):
		trees.append([on_ground(q[0], q[1]), float(q[3])])
	for b: Array in BEDS:
		var a: Array = trees[b[0]]
		var c: Array = trees[b[1]]
		var way := Vector3(c[0].x - a[0].x, 0, c[0].z - a[0].z)
		var mid := (a[0] + c[0]) * 0.5 as Vector3
		mid.y = maxf(ground(mid.x, mid.z), maxf(a[0].y, c[0].y) - 0.4) + float(b[2])
		beds.append([mid, way.normalized(), a, c])


## How far from a tree's middle a rope lies so high over its foot (m): it is drawn tight over the ribs and the roots' first swell.
static func _girth(tree: Array, up: float) -> float:
	return TreeKit.girth("cedar", up, float(tree[1])) * (1.04 + 0.34 * exp(-1.6 * (up - 1.0))) + 0.01


func near() -> void:
	_lay()
	var k := part("beds", {"to": 200.0})
	k.rng.seed = 3
	for i in beds.size():
		_bed(k, i)
	# a string of lamps from tree to tree, over the heads
	for i in 5:
		var a: Array = trees[i]
		var c: Array = trees[(i + 1) % 5]
		var d := Vector3(c[0].x - a[0].x, 0, c[0].z - a[0].z).normalized()
		var from: Vector3 = a[0] + d * (_girth(a, 4.6) + 0.03) + U_ * 4.6
		var to: Vector3 = c[0] - d * (_girth(c, 4.6) + 0.03) + U_ * 4.6
		k.swag(from, to, 0.75, 0.016, F.ROPE_PALE)
		for u: float in [0.18, 0.5, 0.82]:
			var p := from.lerp(to, u) - U_ * (0.75 * 4.0 * u * (1.0 - u) + 0.30)
			k.lamp(p, 0.72)
		k.hoop(a[0] + U_ * 4.6, _girth(a, 4.6) + 0.03, 0.022, F.ROPE_PALE, Basis(), 20, 0)
	# in the middle a mat, a low table, tea
	var m := on_ground(C.x, C.y - 0.5)
	for q: Array in [[1.55, 0.030, Color("b99a5e")], [1.25, 0.038, Color("a8854c")], [1.18, 0.044, Color("c9ad70")], [0.62, 0.050, Color("a8854c")], [0.55, 0.055, Color("c2a466")]]:
		k.lathe(m, PackedVector2Array([Vector2(q[0], 0.0), Vector2(float(q[0]) - 0.02, q[1]), Vector2(0.01, float(q[1]) + 0.002)]), q[2], 26, F.STRAW)
	k.lathe(m + U_ * 0.05, PackedVector2Array([Vector2(0.10, 0.0), Vector2(0.09, 0.26), Vector2(0.44, 0.28), Vector2(0.45, 0.33), Vector2(0.01, 0.335)]), F.OAK, 18, F.WOOD)
	F.pot(k, m + Vector3(0.10, 0.385, -0.06), 0.8, 0.55)
	for i in 3:
		var a := 1.1 + i * 2.0
		k.lathe(m + Vector3(cos(a) * 0.30, 0.385, sin(a) * 0.30), PackedVector2Array([Vector2(0.026, 0.0), Vector2(0.040, 0.02), Vector2(0.044, 0.065), Vector2(0.037, 0.065), Vector2(0.028, 0.02), Vector2(0.002, 0.018)]), [F.CREAM, Color("9fc0b8"), Color("e0b48a")][i], 10, F.WORN)
	for i in 4:
		var a := 0.4 + i * TAU / 4.0
		F.sack(k, m + Vector3(cos(a) * 1.05, 0.13, sin(a) * 1.05), Vector3(0.31, 0.11, 0.31), F.basis(a), [Color("b8583f"), Color("5f7f5a"), Color("d6a84e"), Color("4f7389")][i], 40 + i, 6, 3.2, 0.5)
	solid_cylinder(m, 0.46, 0.38)


## The cloth between two trees: gathered at its ends, wide and low in the middle, a fringe along its edges.
func _bed(k, i: int) -> void:
	var b: Array = beds[i]
	var low_: Vector3 = b[0]
	var d: Vector3 = b[1]
	var side := Vector3(-d.z, 0, d.x)
	var cols := []
	for c: String in BEDS[i][3]:
		cols.append(Color(c))
	const NU := 18
	const NV := 8
	const HALF := 1.55                              # m: half the cloth's length
	var at := func(u: float, v: float) -> Vector3:
		var w := 0.16 + 0.44 * pow(sin(PI * clampf(u, 0.02, 0.98)), 0.7)
		var e := v * 2.0 - 1.0
		return low_ + d * (u * 2.0 - 1.0) * HALF + side * e * w + U_ * (0.62 * pow(u * 2.0 - 1.0, 2.0) + 0.26 * e * e * sin(PI * u))
	for iu in NU:
		for iv in NV:
			var u0 := float(iu) / NU
			var u1 := float(iu + 1) / NU
			var v0 := float(iv) / NV
			var v1 := float(iv + 1) / NV
			var col: Color = cols[[0, 1, 0, 2, 2, 0, 1, 0][iv]]
			var p: Array = [at.call(u0, v0), at.call(u1, v0), at.call(u1, v1), at.call(u0, v1)]
			var n := ((p[1] - p[0]) as Vector3).cross(p[3] - p[0]).normalized() * 0.006
			if n.y < 0.0:
				p = [p[3], p[2], p[1], p[0]]
				n = -n
			k.face(p[0] + n, p[1] + n, p[2] + n, p[3] + n, col, 0)
			k.face(p[3] - n, p[2] - n, p[1] - n, p[0] - n, col.darkened(0.12), 0)
		if iu % 1 == 0:                                      # the fringe
			for v: float in [0.0, 1.0]:
				var q: Vector3 = at.call((iu + 0.5) / NU, v)
				k.beam(q, q - U_ * (0.14 + 0.03 * (iu % 3)) + side * (v * 2.0 - 1.0) * 0.02, 0.012, cols[1])
	for s: float in [-1.0, 1.0]:                             # its cords, the rope to the tree, the rope round it
		var tree: Array = b[2] if s < 0.0 else b[3]
		var knot: Vector3 = low_ + d * s * (HALF + 0.62) + U_ * 1.06
		for v in 5:
			k.cord(PackedVector3Array([at.call(0.0 if s < 0.0 else 1.0, v / 4.0), knot]), 0.010, F.ROPE_PALE)
		var hold := Vector3(tree[0].x, low_.y + 1.75, tree[0].z)
		var r := _girth(tree, hold.y - tree[0].y)
		k.cord(PackedVector3Array([knot, hold - d * s * r]), 0.022, F.ROPE_PALE)
		k.bead(knot, 0.045, 0.05, F.ROPE_PALE, 0)
		for q in 3:
			k.hoop(hold + U_ * (0.05 * q - 0.05), r + 0.02, 0.026, F.ROPE_PALE.darkened(0.05 * q), Basis(), 20, 0)
	F.sack(k, at.call(0.13, 0.5) + U_ * 0.10, Vector3(0.24, 0.085, 0.17), F.basis(atan2(d.x, d.z) + PI * 0.5), cols[2].lightened(0.15), 70 + i, 6, 3.0, 0.5)
	if i == 1:                                               # someone's book, open on its face
		var q: Vector3 = at.call(0.68, 0.45) + U_ * 0.03
		k.block(q, Vector3(0.15, 0.022, 0.21), Color("7a3b34"), F.basis(1.1) * Basis(Vector3.FORWARD, 0.25))
		k.block(q + Vector3(0.10, 0.004, 0.05), Vector3(0.15, 0.022, 0.21), Color("7a3b34"), F.basis(1.1) * Basis(Vector3.FORWARD, -0.25))
	solid_box(Transform3D(F.basis(atan2(d.x, d.z)), low_ - U_ * 0.02), Vector3(0.78, 0.07, 1.7))


func wake() -> void:
	for i in beds.size():
		hotspot(beds[i][0] + U_ * 0.35, 2.3 if i < 2 else 3.2, "regions.hammocks.lie", lie.bind(i), func() -> bool: return _in < 0)
	guests("treebirds", PackedVector2Array([C + Vector2(6, 5), C + Vector2(-8, -7)]), 5.5, 18.5)
	guests("glowmoths", PackedVector2Array([C + Vector2(3, 3), C + Vector2(-5, 4)]), 19.0, 5.0)


func sleep() -> void:
	_in = -1


func lie(i: int) -> void:
	var P = G.sys("player")
	if P == null:
		return
	var b: Array = beds[i]
	if P.on_broom:
		P.dismount_broom("ground")
	P.teleport((b[0] as Vector3) + U_ * 0.10, false)
	var d: Vector3 = b[1]
	P.yaw = atan2(-d.z, d.x)
	P.act("sit_ground")
	_in = i
	_t = 0.0
	var cam = G.sys("camera")
	if cam:                                                  # past her shoulder, up to where the crowns meet
		var eye: Vector3 = b[0] + U_ * 1.05 + Vector3(-d.z, 0, d.x) * 0.55
		cam.cinematic(eye, Vector3(C.x, b[0].y + 34.0, C.y + 0.6), 2.6)
	say("up%d" % (_seen % 4) if i < 2 else "high", {}, 6.0)
	_seen += 1
	if not state().get("done", false):
		done()


func tick(dt: float, _her: Vector3) -> void:
	if _in < 0:
		return
	_t += dt
	var P = G.sys("player")
	var gone: bool = P == null or P.dead or P.on_broom or P.pos.distance_to(beds[_in][0]) > 1.6 or (_t > 0.8 and P.speed > 0.5)
	if gone or _t > STAY:
		_in = -1
		var cam = G.sys("camera")
		if cam:
			cam.release()
