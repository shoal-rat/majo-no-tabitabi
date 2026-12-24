extends "res://systems/regions/wayside.gd"
## A scarecrow that the wind has robbed of something. It cannot speak: it turns on its pole until one arm points at the
## place where the thing lies. Brought back and put on, it turns to where the next of its brothers is still waiting.
## Learnt from the scarecrows of Kamiyama and Nagoro in Shikoku, who each have a name and a place in the village.

const THING := ["hat", "scarf", "crow", "mitten"]
# where each thing lies: metres from the scarecrow
const LOST := [Vector2(-41.0, 27.0), Vector2(36.0, 33.0), Vector2(33.0, -38.0), Vector2(-24.0, 41.0)]
const COATS := ["5e7fa8", "a8574c", "6f8f5c", "8a6a9c"]
const PATCH := ["3d2a28", "f0d9a4", "d9a24a", "e9c7a0"]
const ROWS := 7
const HALF := Vector2(5.2, 4.0)                 # its field, metres to either side
const ARM := 1.02                               # height of the shoulders above the figure's own middle
enum { LOST_, CARRIED, WORN }

var mode := LOST_
var yaw := 0.0
var lies := Vector3.ZERO
var _figure: Node3D
var _thing: Node3D
var _t := 0.0
var _bow := 0.0
var _creak := 0.0
var _held := Vector3.ZERO


func _lost_at() -> Vector3:
	var o: Array = row.get("lost", [LOST[k_].x, LOST[k_].y])
	return on_ground(foot.x + float(o[0]), foot.z + float(o[1]))


func far() -> void:
	plant()
	lies = _lost_at()
	var k = part("figure", {"to": 520.0})
	_dummy(k)
	k = part("thing", {"to": 420.0})
	match k_:
		0: _hat(k)
		1: _scarf(k)
		2: _bird(k)
		_: _mitten(k)


## In its own frame: +x is the arm that points, +z its face.
func _dummy(k) -> void:
	var coat := Color(COATS[k_])
	k.limb(Vector3(0, -0.6, -0.05), Vector3(0.02, 0.7, -0.05), Vector3(0, 2.02, -0.04), 0.065, 0.05, 7, F.DRIFT)
	k.limb(Vector3(-0.92, 1.44, -0.03), Vector3(0, 1.50, -0.04), Vector3(1.06, 1.55, -0.03), 0.038, 0.034, 6, F.DRIFT.darkened(0.08))
	# the coat, stuffed: rounder at the belly, flared at the hem
	k.lathe(Vector3(0, 0.60, 0), PackedVector2Array([Vector2(0.36, 0.0), Vector2(0.33, 0.08), Vector2(0.27, 0.30), Vector2(0.29, 0.52), Vector2(0.27, 0.74), Vector2(0.19, 0.92), Vector2(0.075, 1.00)]), coat, 14, 0, Basis().scaled(Vector3(1.0, 1.0, 0.74)))
	k.lathe(Vector3(0, 0.615, 0), PackedVector2Array([Vector2(0.004, 0.02), Vector2(0.35, 0.0)]), coat.darkened(0.45), 14, 0, Basis().scaled(Vector3(1.0, 1.0, 0.74)))
	for s in [-1.0, 1.0]:                                    # sleeves, straw out of the cuffs
		var a := Vector3(s * 0.17, 1.46, 0)
		var c := Vector3(s * (0.80 if s > 0.0 else 0.70), 1.50 + 0.03 * s, 0)
		F.tube(k, PackedVector3Array([a, a.lerp(c, 0.5) - U_ * 0.035, c]), PackedVector2Array([Vector2(0.135, 0.15), Vector2(0.115, 0.125), Vector2(0.125, 0.14)]), [coat, coat.lightened(0.04), coat.darkened(0.06)], 0, 10, 0.08)
		for i in 13:
			var an := TAU * i / 13.0
			var o := Vector3(0, cos(an), sin(an)) * 0.075
			k.beam(c - Vector3(s * 0.05, 0, 0) + o * 0.7, c + Vector3(s * k.jitter(0.13, 0.24), -0.02, 0) + o * k.jitter(1.0, 2.0), 0.012, F.THATCH.lightened(0.12 * (i % 3)), 0)
	for i in 26:                                             # and out of the hem
		var an := TAU * i / 26.0
		var o := Vector3(cos(an) * 0.30, 0, sin(an) * 0.22)
		k.beam(Vector3(0, 0.66, 0) + o * 0.9, Vector3(0, 0.60 - k.jitter(0.10, 0.22), 0) + o * k.jitter(1.0, 1.35), 0.013, F.THATCH.lightened(0.10 * (i % 3)), 0)
	for q: Array in [[-0.13, 0.95, 0.17, 0.12], [0.15, 0.78, 0.13, 0.14], [0.05, 1.28, 0.10, 0.09]]:   # patches with big stitches
		var z := 0.205 + 0.02 * (1.0 - absf(float(q[0])) * 3.0)
		k.block(Vector3(q[0], q[1], z), Vector3(q[2], q[3], 0.018), Color(PATCH[k_]) if k_ else Color("d9b26a"), Basis(Vector3.BACK, float(q[0])) * Basis(U_, float(q[0]) * 1.8))
	k.cord(PackedVector3Array([Vector3(-0.27, 1.02, 0.07), Vector3(-0.12, 1.00, 0.215), Vector3(0.12, 1.00, 0.215), Vector3(0.27, 1.02, 0.07), Vector3(0.0, 1.03, -0.20), Vector3(-0.27, 1.02, 0.07)]), 0.017, F.ROPE_PALE, F.STRAW, 5)
	for i in 4:                                              # buttons
		k.bead(Vector3(0.0, 1.38 - 0.13 * i, 0.215 - 0.02 * absf(1.5 - i)), 0.020, 0.018, F.BRASS_KNOB, 0)
	# the head: a flour sack tied at the neck
	var sack := Color("e8d3a6")
	k.lathe(Vector3(0, 1.56, 0.01), PackedVector2Array([Vector2(0.085, 0.0), Vector2(0.075, 0.045), Vector2(0.175, 0.13), Vector2(0.205, 0.24), Vector2(0.185, 0.36), Vector2(0.10, 0.45), Vector2(0.004, 0.475)]), sack, 14)
	for i in 14:                                             # the frill under the string
		var an := TAU * i / 14.0
		var o := Vector3(cos(an), 0, sin(an))
		F.tri(k, Vector3(0, 1.60, 0.01) + o * 0.075, Vector3(0, 1.535, 0.01) + o.rotated(U_, 0.20) * 0.13, Vector3(0, 1.535, 0.01) + o.rotated(U_, -0.20) * 0.13, sack.darkened(0.08))
	k.hoop(Vector3(0, 1.605, 0.01), 0.080, 0.014, Color("8a5a3a"), Basis(), 12, 0)
	for s in [-1.0, 1.0]:                                    # button eyes, rouged cheeks
		var e := Vector3(s * 0.082, 1.835, 0.190)
		k.lathe(e, PackedVector2Array([Vector2(0.004, 0.018), Vector2(0.026, 0.016), Vector2(0.030, 0.0)]), Color("2c2733"), 10, 0, k.axis_basis(Vector3(s * 0.25, 0, 1).normalized()))
		F.sheet(k, F.oval(Vector2.ZERO, 0.030, 0.022, 9), Transform3D(F.basis(s * 0.62), Vector3(s * 0.135, 1.765, 0.165)), Color("e98f7a"), 0)
	for i in 7:                                              # the stitched smile
		var x := lerpf(-0.075, 0.075, i / 6.0)
		var p := Vector3(x, 1.738 + 6.0 * x * x, 0.212 - 2.2 * x * x)
		k.beam(p - U_ * 0.013, p + U_ * 0.013, 0.007, Color("6b3a34"), 0)
	k.cord(PackedVector3Array([Vector3(-0.08, 1.776, 0.198), Vector3(-0.04, 1.748, 0.209), Vector3(0.0, 1.738, 0.213), Vector3(0.04, 1.748, 0.209), Vector3(0.08, 1.776, 0.198)]), 0.0045, Color("6b3a34"), 0, 4)
	F.tri(k, Vector3(-0.022, 1.815, 0.207), Vector3(0.022, 1.815, 0.207), Vector3(0.0, 1.775, 0.245), Color("e08a4c"))
	F.tri(k, Vector3(0.022, 1.815, 0.207), Vector3(0.0, 1.835, 0.205), Vector3(0.0, 1.775, 0.245), Color("ee9c5a"))
	F.tri(k, Vector3(0.0, 1.835, 0.205), Vector3(-0.022, 1.815, 0.207), Vector3(0.0, 1.775, 0.245), Color("d67c42"))
	for i in 17:                                             # straw hair
		var an := lerpf(0.35, TAU - 0.35, i / 16.0) + PI * 0.5
		var o := Vector3(cos(an), 0, sin(an))
		if o.z > 0.72:
			continue
		k.beam(Vector3(0, 1.965, 0.01) + o * 0.135, Vector3(0, 1.80 - k.jitter(0.0, 0.12), 0.01) + o * k.jitter(0.215, 0.27), 0.015, F.THATCH.lightened(0.08 * (i % 3)), 0)


# each thing about its own middle, as it is worn
func _hat(k) -> void:
	var straw := Color("e6bd66")
	k.lathe(Vector3(0, -0.02, 0), PackedVector2Array([Vector2(0.43, 0.0), Vector2(0.38, 0.028), Vector2(0.20, 0.030), Vector2(0.185, 0.10), Vector2(0.145, 0.185), Vector2(0.06, 0.215), Vector2(0.004, 0.218)]), straw, 18, F.STRAW)
	k.lathe(Vector3(0, -0.022, 0), PackedVector2Array([Vector2(0.004, 0.012), Vector2(0.19, 0.012), Vector2(0.43, 0.0)]), straw.darkened(0.30), 18, F.STRAW)
	k.lathe(Vector3(0, 0.012, 0), PackedVector2Array([Vector2(0.203, 0.0), Vector2(0.196, 0.055)]), Color("c8424a"), 18)
	for s in [-1.0, 1.0]:
		F.ribbon(k, Vector3(s * 0.05, 0.03, -0.20), Vector3(s * 0.25, -0.9, -0.35).normalized(), Vector3(1, 0, 0), 0.40, 0.055, Color("c8424a"), 0.25)
	k.flowers(Vector3(0.17, 0.05, 0.09), 0.16, 12, Color("fff2d8"))


func _scarf(k) -> void:
	var red := Color("d2453f")
	F.tube(k, _ring(0.135, 0.02, 0.0), _wide(17, 0.055, 0.045), _tones(17, red), 0, 8)
	F.tube(k, _ring(0.150, -0.03, 1.4), _wide(17, 0.05, 0.04), _tones(17, red.lightened(0.05)), 0, 8)
	for s in 2:
		var a := Vector3(0.05 - 0.07 * s, -0.03, 0.17)
		F.ribbon(k, a, Vector3(0.12 - 0.30 * s, -1.0, 0.18).normalized(), Vector3(1, 0, 0), 0.62 + 0.14 * s, 0.15, red.lightened(0.05 * s), 0.30)


func _ring(r: float, y: float, turn: float) -> PackedVector3Array:
	var out := PackedVector3Array()
	for i in 17:
		var a := TAU * i / 16.0 + turn
		out.append(Vector3(cos(a) * r, y + 0.015 * sin(a * 2.0), sin(a) * r))
	return out


func _wide(n: int, a: float, b: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in n:
		out.append(Vector2(a, b))
	return out


func _tones(n: int, col: Color) -> Array:
	var out := []
	for i in n:
		out.append(col.darkened(0.10 * (i / 2 % 2)) if i / 2 % 2 else Color("f3e2c2"))
	return out


func _bird(k) -> void:                                       # a crow carved from one piece of pear wood
	var ink := Color("4c4560")
	k.lathe(Vector3(0, 0.0, -0.02), PackedVector2Array([Vector2(0.004, -0.17), Vector2(0.055, -0.13), Vector2(0.090, -0.02), Vector2(0.085, 0.07), Vector2(0.055, 0.14), Vector2(0.004, 0.17)]), ink, 10, 0, Basis(Vector3.RIGHT, 1.15))
	k.bead(Vector3(0, 0.115, 0.10), 0.062, 0.060, ink.lightened(0.05))
	F.tri(k, Vector3(-0.022, 0.115, 0.150), Vector3(0.022, 0.115, 0.150), Vector3(0, 0.095, 0.240), Color("e0a64c"))
	F.tri(k, Vector3(0.022, 0.115, 0.150), Vector3(0, 0.140, 0.146), Vector3(0, 0.095, 0.240), Color("f0ba60"))
	F.tri(k, Vector3(0, 0.140, 0.146), Vector3(-0.022, 0.115, 0.150), Vector3(0, 0.095, 0.240), Color("f0ba60"))
	F.tri(k, Vector3(0.022, 0.115, 0.150), Vector3(-0.022, 0.115, 0.150), Vector3(0, 0.095, 0.240), Color("c98a3c"))
	for s in [-1.0, 1.0]:
		k.bead(Vector3(s * 0.045, 0.135, 0.135), 0.013, 0.013, Color("f6e7c4"))
		F.sheet(k, PackedVector2Array([Vector2(0.0, 0.07), Vector2(0.055, 0.02), Vector2(0.050, -0.10), Vector2(0.0, -0.22), Vector2(-0.030, -0.06)]), Transform3D(Basis(Vector3.RIGHT, 1.25) * Basis(U_, s * 1.45), Vector3(s * 0.088, 0.03, -0.02)), ink.darkened(0.15), 0)
		k.beam(Vector3(s * 0.03, -0.05, 0.0), Vector3(s * 0.03, -0.155, 0.02), 0.012, Color("c98a3c"), 0)
	F.sheet(k, PackedVector2Array([Vector2(-0.03, 0.0), Vector2(0.03, 0.0), Vector2(0.06, -0.19), Vector2(-0.06, -0.19)]), Transform3D(Basis(Vector3.RIGHT, 1.35), Vector3(0, -0.02, -0.15)), ink.darkened(0.10), 0)


func _mitten(k) -> void:
	var wool := Color("e7b24c")
	k.lathe(Vector3(0, 0, 0), PackedVector2Array([Vector2(0.062, 0.0), Vector2(0.066, 0.045), Vector2(0.055, 0.055), Vector2(0.078, 0.11), Vector2(0.082, 0.18), Vector2(0.058, 0.245), Vector2(0.004, 0.265)]), wool, 12, 0, Basis().scaled(Vector3(1.0, 1.0, 0.62)))
	k.lathe(Vector3(0, -0.002, 0), PackedVector2Array([Vector2(0.066, 0.0), Vector2(0.071, 0.02), Vector2(0.068, 0.045)]), Color("fff0d0"), 12, 0, Basis().scaled(Vector3(1.0, 1.0, 0.64)))
	k.lathe(Vector3(0.062, 0.075, 0), PackedVector2Array([Vector2(0.030, 0.0), Vector2(0.034, 0.05), Vector2(0.026, 0.095), Vector2(0.004, 0.115)]), wool.darkened(0.04), 9, 0, Basis(Vector3.BACK, -0.75))
	for i in 3:
		k.bead(Vector3(-0.035 + 0.035 * i, 0.155 + 0.022 * (i % 2), 0.049), 0.012, 0.012, Color("c8424a"))


func near() -> void:
	plant()
	lies = _lost_at()
	var rng := RandomNumberGenerator.new()
	rng.seed = 40 + k_
	var face_ := float(row.get("yaw", 0.0))
	var b := F.basis(face_)
	var k = part("fence", {"to": 170.0})
	var w := HALF.x + 0.45                                   # woven, open in front
	var d := HALF.y + 0.45
	var line := PackedVector3Array()
	for q: Array in [[Vector2(1.05, d), Vector2(w, d)], [Vector2(w, d), Vector2(w, -d)], [Vector2(w, -d), Vector2(-w, -d)], [Vector2(-w, -d), Vector2(-w, d)], [Vector2(-w, d), Vector2(-1.05, d)]]:
		var n := int((q[0] as Vector2).distance_to(q[1]) / 0.46)
		for i in n + (1 if q[1] == Vector2(-1.05, d) else 0):
			var c: Vector2 = (q[0] as Vector2).lerp(q[1], float(i) / n)
			var p := foot + b.x * c.x + b.z * c.y
			p.y = ground(p.x, p.z)
			line.append(p)
	F.wattle(k, line, 0.66, 3 + k_)
	k = part("furrows", {"to": 150.0, "shadow": false})
	for j in ROWS:                                           # the earth drawn up into ridges
		var path := PackedVector3Array()
		var wide := PackedVector2Array()
		var tones := []
		for i in 34:
			var u := lerpf(-HALF.x, HALF.x, i / 33.0)
			var p := foot + b.x * (u + rng.randf_range(-0.05, 0.05)) + b.z * (_bed(j) + rng.randf_range(-0.035, 0.035))
			p.y = ground(p.x, p.z) - 0.015
			path.append(p)
			var end := smoothstep(0.0, 0.10, minf(i, 33 - i) / 33.0 + 0.015)
			wide.append(Vector2(0.27 * rng.randf_range(0.86, 1.12), 0.115 * rng.randf_range(0.70, 1.25)) * end)
			tones.append(Color("7a5b46").lightened(rng.randf_range(-0.05, 0.12)))
		F.tube(k, path, wide, tones, 0, 7, 0.18)
	var rows := PackedFloat32Array()
	var second := PackedFloat32Array()
	var many: int = [11, 13, 25, 21][k_]
	for j in ROWS:                                           # the field, on its ridges
		for i in many:
			var u := lerpf(-HALF.x + 0.35, HALF.x - 0.35, i / (many - 1.0)) + rng.randf_range(-0.08, 0.08)
			var v := _bed(j) + rng.randf_range(-0.07, 0.07)
			if Vector2(u, v).length() < 0.8 or (absf(u) < 0.7 and v > 0.0) or rng.randf() < 0.06:
				continue
			var p := foot + b.x * u + b.z * v
			p.y = ground(p.x, p.z) + 0.09
			var s := rng.randf_range(0.80, 1.18)
			var xf := Transform3D(Basis(U_, rng.randf() * TAU).scaled(Vector3.ONE * s), p)
			if k_ == 0 and i % 4 == 1:
				second.append_array(row_of(xf))
			else:
				rows.append_array(row_of(xf))
	sow("crop", _crop(k_), rows, {"to": 130.0, "cell": 60.0})
	if second.size():
		sow("pumpkin", _crop(4), second, {"to": 130.0, "cell": 60.0})
	k = part("things", {"to": 130.0})
	var at := foot + b.x * (HALF.x - 0.7) + b.z * (HALF.y + 1.25)
	at.y = ground(at.x, at.z)
	F.basket(k, at, 0.4 + k_)
	k = part("boulder", {"to": 260.0, "finish": stone()})
	F.crag(k, lies + U_ * 0.14, Vector3(0.62, 0.36, 0.50), k_ * 1.3, Color("9ba1aa"), 80 + k_, -1000.0, 3)
	F.crag(k, lies + Vector3(0.72, 0.05, 0.25), Vector3(0.28, 0.18, 0.24), k_ * 0.7, Color("8d939c"), 90 + k_, -1000.0, 2)
	rise(k, 0)


func _bed(j: int) -> float:
	return lerpf(-HALF.y + 0.45, HALF.y - 0.45, j / (ROWS - 1.0))


## One plant of the field: 0 cabbage, 1 sunflower, 2 barley, 3 lavender, 4 pumpkin.
func _crop(what: int) -> ArrayMesh:
	var k = Kit.new()
	k.rng.seed = 9 + what
	var green := Color("7fa84e")
	match what:
		0:
			for r in 3:
				for i in 6 - r:
					var a := TAU * i / (6 - r) + r * 0.5
					var d := Vector3(cos(a), 0, sin(a))
					F.petal(k, d * 0.03 + U_ * 0.03, d * (0.30 - 0.07 * r) + U_ * (0.13 + 0.08 * r), 0.24 - 0.04 * r, Color("8fb888").lightened(0.10 * r))
			k.bead(Vector3(0, 0.16, 0), 0.105, 0.10, Color("c6dda0"), 5, 0.0)
		1:
			var h := 1.55
			k.limb(Vector3.ZERO, Vector3(0.03, h * 0.5, 0.02), Vector3(0.0, h, 0.05), 0.024, 0.016, 5, green.darkened(0.1))
			for i in 6:
				var a := i * 2.4
				var y := 0.35 + 0.18 * i
				k.leaf(Vector3(0.01, y, 0.01), Vector3(cos(a), 0.15, sin(a)).normalized() * 0.34, 0.20, green.lightened(0.05 * (i % 2)), U_)
			var f := Transform3D(Basis(Vector3.RIGHT, 0.35), Vector3(0, h, 0.07))
			for i in 15:
				var a := TAU * i / 15.0
				var d := Vector3(cos(a), sin(a), 0)
				F.petal(k, f * (d * 0.08), f * (d * 0.215 + Vector3(0, 0, 0.02)), 0.075, Color("ffc331").lightened(0.06 * (i % 2)), f.basis.z)
			k.lathe(f.origin, PackedVector2Array([Vector2(0.105, 0.0), Vector2(0.09, 0.035), Vector2(0.004, 0.045)]), Color("6b4230"), 12, 0, f.basis * k.axis_basis(Vector3(0, 0, 1)))
			k.lathe(f * Vector3(0, 0, -0.012), PackedVector2Array([Vector2(0.004, -0.03), Vector2(0.09, -0.012), Vector2(0.105, 0.0)]), green, 12, 0, f.basis * k.axis_basis(Vector3(0, 0, 1)))
		2:
			for i in 15:
				var a := i * 2.4
				var r := 0.13 * sqrt(i / 15.0)
				var p := Vector3(cos(a) * r, 0, sin(a) * r)
				var tip := p * 2.1 + U_ * k.jitter(0.72, 0.92)
				var face_ := Vector3(cos(a), 0.2, sin(a))
				F.petal(k, p, tip, 0.016, Color("cfae5a"), face_)
				F.petal(k, tip - U_ * 0.02, tip + Vector3(p.x, 0.13, p.z), 0.036, Color("f0cd74").lightened(k.jitter(0.0, 0.1)), face_)
				F.petal(k, tip + Vector3(p.x, 0.10, p.z), tip + Vector3(p.x * 1.6, 0.27, p.z * 1.6), 0.010, Color("f7dc90"), face_)
		3:
			for i in 13:
				var a := i * 2.4
				var r := 0.16 * sqrt(i / 13.0)
				var p := Vector3(cos(a) * r, 0, sin(a) * r)
				var tip := p * 2.3 + U_ * k.jitter(0.42, 0.56)
				F.petal(k, p, tip, 0.016, Color("8aa386"), Vector3(cos(a), 0.2, sin(a)))
				k.lathe(tip, PackedVector2Array([Vector2(0.016, 0.0), Vector2(0.026, 0.06), Vector2(0.003, 0.16)]), Color("9b7fd0").lightened(k.jitter(0.0, 0.14)), 3, 5, k.axis_basis((p * 1.3 + U_).normalized()))
		_:
			k.lathe(Vector3(0, 0.0, 0), PackedVector2Array([Vector2(0.10, 0.0), Vector2(0.235, 0.07), Vector2(0.255, 0.16), Vector2(0.19, 0.26), Vector2(0.05, 0.285), Vector2(0.004, 0.27)]), Color("f0893a"), 14)
			for i in 7:                                      # its ribs
				var a := TAU * i / 7.0
				var d := Vector3(cos(a), 0, sin(a))
				F.tube(k, PackedVector3Array([d * 0.10 + U_ * 0.01, d * 0.215 + U_ * 0.10, d * 0.195 + U_ * 0.20, d * 0.05 + U_ * 0.275]), PackedVector2Array([Vector2(0.03, 0.03), Vector2(0.062, 0.062), Vector2(0.058, 0.058), Vector2(0.018, 0.018)]),
						[Color("e8772c"), Color("f79a48"), Color("f7a354"), Color("d98436")], 0, 7)
			k.limb(Vector3(0, 0.26, 0), Vector3(0.01, 0.32, 0.01), Vector3(0.05, 0.37, 0.02), 0.026, 0.018, 5, Color("7d8a4c"))
			for i in 4:
				var a := i * 1.7
				k.leaf(Vector3(cos(a), 0.05, sin(a)) * 0.24, Vector3(cos(a), 0.30, sin(a)) * 0.26, 0.24, green, U_)
	return k.build()


func wake() -> void:
	solid_cylinder(foot, 0.16, 2.0)
	hotspot(lies + U_ * 0.7, 2.4, "regions.scarecrow.pick_" + str(THING[k_]), _pick, func(): return mode == LOST_)
	hotspot(foot + U_ * 1.1, 2.3, "regions.scarecrow.give_" + str(THING[k_]), _give, func(): return mode == CARRIED)
	hotspot(foot + U_ * 1.1, 2.3, "regions.scarecrow.nod", _nod, func(): return mode == WORN and _bow <= 0.0)
	guests("songbirds" if bool(state().get("done", false)) else "crows", PackedVector2Array([Vector2(foot.x + 9.0, foot.z - 7.0), Vector2(foot.x - 10.0, foot.z + 6.0)]), 6.0, 19.0)


func begin() -> void:
	super()
	_figure = root.get_node_or_null("figure")
	_thing = root.get_node_or_null("thing")
	# (this runs at every approach: what she carries she still carries)
	mode = WORN if bool(state().get("done", false)) else (CARRIED if bool(state().get("held", false)) else LOST_)
	yaw = _aim()
	_bow = 0.0
	_held = lies + U_ * 0.5
	_show(0.0)


func _pick() -> void:
	var P = G.sys("player")
	if P and P.has_method("act"):
		P.act("pickup")
	mode = CARRIED
	state()["held"] = true
	_held = lies + U_ * 0.6
	sound("pickup", lies, 0.7)
	say("found_" + str(THING[k_]))


func _give() -> void:
	var P = G.sys("player")
	if P and P.has_method("act"):
		P.act("offer")
	mode = WORN
	state().erase("held")
	_bow = 2.4
	sound("cloth_rustle", foot, 0.8)
	sound("ui_chime", foot, 0.4, 1.0, 0.5)
	finish("k%d" % k_)


func _nod() -> void:
	_bow = 2.4
	sound("cloth_rustle", foot, 0.5, 0.9)
	var to := _brother()
	say("next" if to != Vector3.INF else "rest")


## The nearest of the other three that still waits, INF when all are dressed.
func _brother() -> Vector3:
	var best := Vector3.INF
	var least := INF
	for id_ in sys.places:
		var p = sys.places[id_]
		if p == self or p.tongue != tongue or bool(p.state().get("done", false)):
			continue
		var at := Vector3(float(p.row.site[0]), foot.y, float(p.row.site[1]))
		if at.distance_squared_to(foot) < least:
			least = at.distance_squared_to(foot)
			best = at
	return best


## The turn of its body that brings the right arm (+x) over what it points at.
func _aim() -> float:
	var to := lies
	if mode == WORN:
		to = _brother()
		if to == Vector3.INF:
			return float(row.get("yaw", 0.0))
	return atan2(to.x - foot.x, to.z - foot.z) - PI * 0.5


func drift(dt: float) -> void:
	if _figure == null:
		return
	var her: Vector3 = sys._her
	if not her.is_finite() or (mode != CARRIED and her.distance_squared_to(foot) > 560.0 * 560.0):
		return
	_t += dt
	_bow = maxf(0.0, _bow - dt)
	var off := wrapf(_aim() - yaw, -PI, PI)
	yaw += clampf(off, -1.0, 1.0) * minf(1.0, dt * 0.9)
	if absf(off) > 0.05 and her.distance_squared_to(foot) < 400.0:
		_creak -= dt
		if _creak <= 0.0:
			_creak = 1.3
			sound("door_creak", foot + U_ * 1.4, 0.16, 1.7)
	_show(dt)


func _show(dt: float) -> void:
	if _figure == null or _thing == null:
		return
	var blow := 0.055 * sin(_t * 0.83 + k_) + 0.03 * sin(_t * 1.9)
	var dip := sin(PI * clampf(1.0 - absf(_bow - 1.2) / 1.2, 0.0, 1.0) * 0.5) * 0.34
	var b := Basis(U_, yaw + blow) * Basis(Vector3.RIGHT, dip) * Basis(Vector3.BACK, 0.018 * sin(_t * 1.3))
	_figure.transform = Transform3D(b, foot)
	match mode:
		LOST_:
			_thing.transform = Transform3D(Basis(U_, k_ * 1.1) * Basis(Vector3.BACK, 0.22), lies + U_ * (0.47 if k_ != 2 else 0.62) + U_ * 0.012 * sin(_t * 2.0))
		CARRIED:                                             # it floats along at her shoulder
			var P = G.sys("player")
			if P:
				var h := Basis(U_, float(P.yaw))
				var want: Vector3 = P.pos + h * Vector3(-0.62, 1.42 + 0.34 * (k_ / 2) + 0.05 * sin(_t * 1.7 + k_), -0.35 - 0.42 * (k_ % 2))      # each has its own place there
				_held = _held.lerp(want, 1.0 - exp(-5.0 * dt)) if _held.distance_squared_to(want) < 400.0 else want
				_thing.transform = Transform3D(h * Basis(Vector3.BACK, 0.12 * sin(_t * 1.3)), _held)
		_:
			var at: Vector3 = [Vector3(0.0, 1.995, 0.0), Vector3(0.0, 1.60, 0.01), Vector3(-0.50, 1.735, 0.0), Vector3(0.80, 1.535, 0.0)][k_]
			var own: Basis = [Basis(Vector3.RIGHT, -0.10) * Basis(Vector3.BACK, 0.07), Basis(), Basis(U_, 0.35), Basis(Vector3.BACK, -PI * 0.5)][k_]
			_thing.transform = Transform3D(b * own, foot + b * at)
