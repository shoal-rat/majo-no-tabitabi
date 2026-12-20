extends "res://systems/world/atelier_mesh.gd"
## Shape the visual to the very same cylinder or box that rolls and
## floats. The physics, buoyancy cells and saved part ids are untouched.
const SAP := Color("f6c884")
const HEART := Color("d18a51")
const BARK := Color("704036")
const FLOUR := Color("edaf70")
var _far := PackedInt32Array()


func cut(profile: Shape3D, basis: Basis) -> ArrayMesh:
	if profile is CylinderShape3D:
		_rounds(profile.radius, profile.height * 0.5, basis)
	elif profile is BoxShape3D:
		_split(profile.size * 0.5)
	return _surface({0.019: _far})


func _rounds(r: float, half: float, basis: Basis) -> void:
	var along := basis.y
	var end := along * (half - 0.009)
	for i in 20:
		var t := TAU * i / 20
		var d := basis * radial(t)
		var e := basis * radial(t + TAU / 20.0)
		var p := d * r
		var q := e * r
		var hue := BARK.lerp(Color("bd7546"), 0.40 + 0.24 * sin(7 * t) + 0.14 * sin(3 * t))
		gradient(p - end, q - end, q + end, p + end, hue.darkened(0.10), hue)
		for hand: int in [-1, 1]:
			var cap := basis * Basis(R, PI) if hand == -1 else basis
			var a := cap * radial(t)
			var b := cap * radial(t + TAU / 20.0)
			var v := end * hand
			var centre := v + cap.y * 0.009
			face(v + a * r, v + b * r, centre + b * r * 0.93, centre + a * r * 0.93, hue.lightened(0.06))
	for hand: int in [-1, 1]:
		var cap := basis * Basis(R, PI) if hand == -1 else basis
		var p := cap.y * half
		lathe(p, PackedVector2Array([Vector2(r * 0.93, 0), Vector2(0, 0)]), SAP, 20, BASE, cap)
	_far = _tri.duplicate()
	for hand: int in [-1, 1]:
		var cap := basis * Basis(R, PI) if hand == -1 else basis
		var p := cap.y * (half + 0.0015) + cap.x * (0.055 * r)
		for j in 4:
			var size := r * (0.23 + j * 0.18)
			for i in 17:
				var a := TAU * i / 17
				var b := a + TAU / 17
				var u := cap * radial(a)
				var v := cap * radial(b)
				var x := p + u * (size + 0.023 * r * cos(4 * a))
				var y := p + v * (size + 0.023 * r * cos(4 * b))
				face(x, y, y - v * r * 0.043, x - u * r * 0.043, HEART)
		for t in [1.32, 4.7]:
			var d := cap * radial(t)
			beam(p + d * r * 0.47, p + d * r * 0.88, 0.006, BARK)
	# Scraped patches and short, staggered splits break up the bark.
	for i in 20:
		var d := basis * radial(TAU * (i + 0.5) / 20.0)
		var u := d.cross(along)
		var p := d * r * 0.994 + end * 0.41 * cos(i * 7.0)
		var len_ := 0.32 + 0.16 * sin(i * 2.8)
		var w := r * (0.125 if i % 4 == 0 else 0.047)
		var a := p - end * len_
		var b := p + end * len_ + u * r * 0.045
		face(a, a - u * w, b - u * w * 0.22, b, HEART if i % 4 == 0 else BARK.darkened(0.22))


func _split(half: Vector3) -> void:
	var frame := Basis.IDENTITY if half.x > half.z else Basis(U, PI * 0.5)
	var h := half.y
	var w := minf(half.x, half.z)
	var l := maxf(half.x, half.z)
	# Bevelled section, end grain and marks from a plane on both sides.
	var e := minf(0.016, h * 0.22)
	var ring := PackedVector2Array([Vector2(h - e, -w), Vector2(h, -w + e), Vector2(h, w - e), Vector2(h - e, w),
		Vector2(-h + e, w), Vector2(-h, w - e), Vector2(-h, -w + e), Vector2(-h + e, -w)])
	var end := frame.x * l
	for i in 8:
		var j := (i + 1) % 8
		var p := frame.y * ring[i].x + frame.z * ring[i].y
		var q := frame.y * ring[j].x + frame.z * ring[j].y
		var hue := SAP if i % 2 == 0 else (FLOUR if i in [1, 5] else HEART)
		face(p - end, q - end, q + end, p + end, hue)
		face(end, p + end, (p + q) * 0.5 + end, q + end, HEART)
		face(-end, q - end, (p + q) * 0.5 - end, p - end, HEART)
	_far = _tri.duplicate()
	for i in 9:
		var p := frame.z * (w * (i - 4) * 0.19) + end * (0.29 * sin(i * 3.2))
		var a := p - end * (0.46 + 0.16 * cos(i))
		var b := p + end * (0.50 + 0.13 * sin(i))
		for hand: int in [-1, 1]:
			var lift := U * (hand * (h + 0.002))
			var d := frame.z * (hand * w * 0.041)
			face(lift + a - d, lift + a + d, lift + b + d, lift + b + d * 0.38, HEART if i % 2 == 0 else SAP)
