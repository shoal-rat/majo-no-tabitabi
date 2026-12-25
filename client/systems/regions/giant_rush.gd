extends RefCounted
## The meshes of the giant rushes (systems/regions/places/lampwick_fen.gd; render/lamp_rush.gdshader reads them): a soft
## rush, Juncus effusus, a hundred times too tall. The stem has no leaves, only brown sheaths round its foot; the flowers
## hang out of its side some way below the top; at the top the rind has split and shows the white pith that lamps were
## once lit with.
##   build(rows, foot, fine) -> surface arrays      rows as lampwick_fen.gd RUSHES, foot: the pool's bed (y)
##   axis(row, foot, t) -> Vector3                  the stem's middle at t of its length

const U_ := Vector3.UP
const SPLIT := 0.925              # where the rind ends and the pith goes on alone
const RIND_LOW := Color("477f3a")
const RIND_MID := Color("7bb04c")
const RIND_TOP := Color("bfcb68")
const SHEATH := Color("6b3a30")
const STRAW := Color("c9a05c")
const PITH := Color("fbf6df")
const HUSK := Color("b9803f")

var p := PackedVector3Array()
var n := PackedVector3Array()
var c := PackedColorArray()
var uv := PackedVector2Array()
var uv2 := PackedVector2Array()
var tri := PackedInt32Array()
var which := 0
var rng := RandomNumberGenerator.new()


static func axis(row: Array, foot: Vector3, t: float) -> Vector3:
	var a := float(row[4])
	var d := Vector3(sin(a), 0, cos(a))
	var s := Vector3(cos(a), 0, -sin(a))
	return foot + Vector3(float(row[0]), float(row[2]) * t, float(row[1])) + d * float(row[5]) * pow(t, 1.9) + s * 0.9 * sin(t * 2.7) * t


static func thick(row: Array, t: float) -> float:
	return float(row[3]) * lerpf(1.0, 0.27, pow(t, 0.75)) * (1.0 + 0.22 * exp(-t * 26.0))


static func build(rows: Array, foot: Vector3, fine: bool) -> Array:
	var m = new()
	m.rng.seed = 1187
	for i in rows.size():
		m.which = i
		m._stem(rows[i], foot, fine)
		m._sheaths(rows[i], foot, fine)
		m._flowers(rows[i], foot, fine)
	var out := []
	out.resize(Mesh.ARRAY_MAX)
	out[Mesh.ARRAY_VERTEX] = m.p
	out[Mesh.ARRAY_NORMAL] = m.n
	out[Mesh.ARRAY_COLOR] = m.c
	out[Mesh.ARRAY_TEX_UV] = m.uv
	out[Mesh.ARRAY_TEX_UV2] = m.uv2
	out[Mesh.ARRAY_INDEX] = m.tri
	return out


func _point(at: Vector3, normal: Vector3, col: Color, t: float, around: float, kind := 0.0) -> int:
	p.append(at)
	n.append(normal)
	c.append(col.srgb_to_linear())
	uv.append(Vector2(which, t))
	uv2.append(Vector2(around, kind))
	return p.size() - 1


func _frame(row: Array, foot: Vector3, t: float) -> Basis:
	var d := (axis(row, foot, minf(1.0, t + 0.01)) - axis(row, foot, maxf(0.0, t - 0.01))).normalized()
	var x := d.cross(Vector3.BACK).normalized()
	return Basis(x, d, x.cross(d))


## A tube along the stem from a to b; colours and radii by callables of t.
func _tube(row: Array, foot: Vector3, a: float, b: float, rings: int, sides: int, radius: Callable, colour: Callable, kind: float) -> void:
	var last := -1
	for r in rings + 1:
		var t := lerpf(a, b, float(r) / rings)
		var mid := axis(row, foot, t)
		var f := _frame(row, foot, t)
		var rad: float = radius.call(t)
		var col: Color = colour.call(t)
		var first := p.size()
		for s in sides + 1:
			var ang := TAU * s / sides
			var out := f.x * cos(ang) + f.z * sin(ang)
			_point(mid + out * rad, out, col, t, float(s) / sides, kind)
		if last >= 0:
			for s in sides:
				tri.append_array(PackedInt32Array([last + s, first + s, first + s + 1, last + s, first + s + 1, last + s + 1]))
		last = first


func _stem(row: Array, foot: Vector3, fine: bool) -> void:
	var sides := 18 if fine else 9
	_tube(row, foot, 0.0, SPLIT, 26 if fine else 11, sides, func(t: float) -> float: return thick(row, t), func(t: float) -> Color:
		var col := RIND_LOW.lerp(RIND_MID, smoothstep(0.02, 0.45, t)).lerp(RIND_TOP, smoothstep(0.55, 0.93, t))
		return SHEATH.lerp(col, smoothstep(0.02, 0.13, t)), 0.0)
	# the pith, a soft white rod that thins to a wick
	_tube(row, foot, SPLIT - 0.03, 1.0, 7 if fine else 3, 10 if fine else 6, func(t: float) -> float:
		return thick(row, SPLIT) * lerpf(0.66, 0.20, pow(clampf((t - SPLIT + 0.03) / (1.03 - SPLIT), 0.0, 1.0), 1.4)), func(_t: float) -> Color: return PITH, 1.0)
	# the rind in five strips, each curled its own way
	var f := _frame(row, foot, SPLIT)
	var mid := axis(row, foot, SPLIT)
	var rad := thick(row, SPLIT)
	var steps := 6 if fine else 3
	for q in 5:
		var ang := TAU * (q + rng.randf_range(-0.16, 0.16)) / 5.0
		var out := f.x * cos(ang) + f.z * sin(ang)
		var side := f.y.cross(out)
		var long := rng.randf_range(1.3, 2.3) * (0.6 + rad * 1.6)
		var curl := rng.randf_range(1.5, 3.1)
		var at := mid + out * rad
		var a := 0.12
		var prev := -1
		for r in steps + 1:
			var u := float(r) / steps
			var dir := f.y * cos(a) + out * sin(a)
			var nor := out * cos(a) - f.y * sin(a)
			var w := rad * 0.60 * (1.0 - pow(u, 2.2)) + 0.01
			var col := RIND_TOP.lerp(STRAW, u)
			var here := _point(at - side * w, nor, col, SPLIT + 0.02 * u, 0.0)
			_point(at + side * w, nor, col, SPLIT + 0.02 * u, 0.1)
			if prev >= 0:
				tri.append_array(PackedInt32Array([prev, here, here + 1, prev, here + 1, prev + 1]))
			prev = here
			a += curl / steps
			at += dir * long / steps


## Brown scales round the foot, one over the other, their points standing off.
func _sheaths(row: Array, foot: Vector3, fine: bool) -> void:
	var many := 6 if fine else 3
	for q in many:
		var ang := 2.399 * q + which
		var t0 := 0.03 + 0.014 * q
		var tall := rng.randf_range(2.4, 5.2) / float(row[2])
		var cols := 6 if fine else 3
		var rows := 7 if fine else 4
		var first := p.size()
		for r in rows + 1:
			var u := float(r) / rows
			var t := t0 + tall * u
			var mid := axis(row, foot, t)
			var f := _frame(row, foot, t)
			var half := lerpf(1.35, 0.03, pow(u, 1.7))
			var rad := thick(row, t) * (1.05 + 0.02 * q) + 0.42 * pow(u, 4.0)
			for s in cols + 1:
				var a := ang + lerpf(-half, half, float(s) / cols)
				var out := f.x * cos(a) + f.z * sin(a)
				var edge := absf(2.0 * s / cols - 1.0)
				_point(mid + out * rad, (out + f.y * 0.25 * u).normalized(), SHEATH.lerp(STRAW, clampf(0.75 * pow(edge, 3.0) + 0.55 * u * u, 0.0, 1.0)), t, a / TAU)
		for r in rows:
			for s in cols:
				var i := first + r * (cols + 1) + s
				tri.append_array(PackedInt32Array([i, i + cols + 1, i + cols + 2, i, i + cols + 2, i + 1]))


## A spray of small seed lanterns on thin stalks, out of one side of the stem.
func _flowers(row: Array, foot: Vector3, fine: bool) -> void:
	var t := float(row[6])
	var mid := axis(row, foot, t)
	var f := _frame(row, foot, t)
	var face := float(row[4]) + 2.1 + which * 0.7
	var out := Vector3(sin(face), 0, cos(face))
	var root := mid + out * thick(row, t) * 0.9
	var many := 11 if fine else 7
	for q in many:
		var turn := lerpf(-1.25, 1.25, (q + 0.5) / many) + rng.randf_range(-0.12, 0.12)
		var rise := rng.randf_range(0.35, 1.25)
		var long := rng.randf_range(1.5, 3.5)
		var d := (out.rotated(U_, turn) * cos(rise) + U_ * sin(rise)).normalized()
		var steps := 6 if fine else 3
		var at := root
		var prev := -1
		var along := PackedVector3Array([root])
		for r in steps + 1:
			var u := float(r) / steps
			var w := 0.050 * (1.0 - 0.7 * u)
			var x := d.cross(U_).normalized()
			var y := x.cross(d)
			var here := p.size()
			for s in 3:
				var a := TAU * s / 3.0
				var o := x * cos(a) + y * sin(a)
				_point(at + o * w, o, RIND_TOP.lerp(STRAW, u), t, 0.0)
			if prev >= 0:
				for s in 3:
					var e := (s + 1) % 3
					tri.append_array(PackedInt32Array([prev + s, here + s, here + e, prev + s, here + e, prev + e]))
			prev = here
			at += d * long / steps
			d = (d + Vector3.DOWN * 0.30 * (6.0 / steps) * (0.35 + u)).normalized()
			along.append(at)
		var pods := 5 if fine else 2
		for s in pods:
			var u := 1.0 - s * (0.17 if fine else 0.4)
			var i := clampi(int(u * steps), 0, steps)
			var hang := along[i] - U_ * rng.randf_range(0.16, 0.34)
			_pod(hang, rng.randf_range(0.17, 0.29) * (1.0 if fine else 1.3), t, q * 0.13 + s * 0.31, fine)


## A papery husk, ribbed, open at the bottom.
func _pod(at: Vector3, s: float, t: float, seed: float, fine: bool) -> void:
	var sides := 7 if fine else 4
	var prof := [[0.10, 1.05], [0.62, 0.62], [0.86, 0.0], [0.60, -0.70], [0.22, -1.12]] if fine else [[0.12, 1.0], [0.88, 0.0], [0.15, -1.1]]
	var last := -1
	for r in prof.size():
		var here := p.size()
		for k in sides:
			var a := TAU * k / sides + seed * 9.0
			var o := Vector3(cos(a), 0, sin(a))
			_point(at + o * prof[r][0] * s + U_ * prof[r][1] * s, (o + U_ * prof[r][1] * 0.6).normalized(), HUSK.lightened(0.12 * (k % 2)), t, seed, 2.0)
		if last >= 0:
			for k in sides:
				var e := (k + 1) % sides
				tri.append_array(PackedInt32Array([last + k, last + e, here + e, last + k, here + e, here + k]))
		last = here
