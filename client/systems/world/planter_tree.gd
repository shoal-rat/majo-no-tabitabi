extends "res://systems/world/atelier_mesh.gd"
## Pruned flowering trees. One district-wide shadow silhouette, two additive
## layers shared across all instances of a cultivar. The layers are grown on
## the same skeleton, down to the origins of the flower spurs.
const Frame := preload("res://systems/world/atelier_mesh.gd")
const ASHLAR := 13
const WOOD := 9                # (-1: with its bark on)
const SUN := [Color("c7d976"), Color("dbe778"), Color("ffe6dd"), Color("fff392")]
const TONE := [Color("5a944f"), Color("8cbb50"), Color("f391a1"), Color("d09549")]
const BARK := Color("75483d")

var spray := Frame.new()
var fine := Frame.new()


func grow(k: int) -> Array:
	lathe(Vector3.ZERO, PackedVector2Array([Vector2(1.39, 0), Vector2(1.29, 0.34), Vector2(1.52, 0.52),
		Vector2(1.5, 0.62), Vector2(1.11, 0.62), Vector2(1.06, 0.51)]), STONE, 12, ASHLAR)
	lathe(Vector3.ZERO, PackedVector2Array([Vector2(1.08, 0.52), Vector2(0.18, 0.55)]), BARK, 12)
	lathe(Vector3.ZERO, PackedVector2Array([Vector2(0.41, 0.45), Vector2(0.235, 1.31), Vector2(0.19, 2.85),
		Vector2(0.091, 4.47)]), OAK, 8, WOOD, Basis.IDENTITY, -1.0)
	for j in 5:
		var dir := radial(1.25 * j)
		_wood(U * 1.21 - dir * 0.06, U * 0.54 + dir * 0.62, 0.155, 0.043, 5)
		fine.flowers(U * 0.55 + dir * 0.91, 0.72, j, Color("e6ac6d") if j % 2 else CREAM)
	for i in 8:
		var d := radial(i * 2.4)
		var a := U * (1.86 + i * 0.25)
		var p := U * (3.64 + i * 0.35) + d * (1.69 - i * 0.19)
		var knot := a.lerp(p, 0.53) + d * 0.24 + d.cross(U) * 0.14
		_wood(a, knot, 0.133, 0.095, 5)
		_wood(knot, p, 0.098, 0.067, 5)
		for j in 6:
			var id := 6 * i + j
			var fork := radial(j * 2.4 + i * 0.43)
			var q := p + fork * (1.02 + 0.27 * sin(i * 3.1 + j)) + U * 0.72 * sin(j * 4.71 + i)
			if j == 5:
				q = p + U * 0.51
			_wood(p, q, 0.053, 0.019, 3)
			var tint: Color = TONE[k].lerp(SUN[k], (0.25 + 0.25 * sin(id * 1.3)) * (0.49 + 0.07 * i))
			_tuft(q, tint, k, id)
	return [build(), spray.build(), fine.build()]


func _wood(a: Vector3, b: Vector3, base: float, tip: float, n: int) -> void:
	var axis := axis_basis((b - a).normalized())
	var start := _p.size()
	for i in n:
		var d := axis * radial(i * TAU / n)
		var light := 0.085 * (1.0 + d.y)
		point(a + d * base, d, BARK.lerp(OAK, light), WOOD, -1.0)
		point(b + d * tip, d, OAK.lightened(light), WOOD, -1.0)
		var j := start + 2 * i
		var m := start + 2 * ((i + 1) % n)
		_tri.append_array(PackedInt32Array([j, j + 1, m + 1, j, m + 1, m]))


func _tuft(q: Vector3, hue: Color, k: int, id: int) -> void:
	var tint := hue.lerp(Color("983551") if k == 2 else Color("235149"), 0.39)
	var r := 0.57 + 0.12 * sin(1.87 * id)
	for i in 8:
		var angle := id * 1.97 + i * 2.4
		var d := radial(angle)
		var lift := 0.87 * sin(id + i * 2.01)
		var u := (d + U * lift).normalized()
		var f := d.cross(U)
		var n := f.cross(u).normalized()
		var v := u * r * (0.94 + 0.19 * cos(id + i * 3.14))
		var c := hue.lerp(tint, 0.36 - lift * 0.26)
		var end := q + v
		var middle := q + v * 0.53
		# A broken silhouette at every distance. The four corners face
		# away from the spur and each tier grows through the next.
		var j := _p.size()
		point(q, n, tint.darkened(0.17), GREEN, 0)
		point(middle + f * 0.28 * r + n * 0.034, (n + f).normalized(), c, GREEN, 0.17)
		point(end, n, hue, GREEN, v.length() * 0.6)
		point(middle - f * 0.28 * r - n * 0.07, (n - f).normalized(), c, GREEN, 0.14)
		_tri.append_array(PackedInt32Array([j, j + 2, j + 1, j, j + 3, j + 2]))
		var first := spray._p.size()
		var base := fine._p.size()
		var face_out := d * 0.36 + U
		var nose := u * (0.32 + 0.07 * sin(id + i)) - U * 0.112
		var petal := hue.lerp(SUN[k], 0.17 + 0.21 * (1.0 + lift))
		spray.leaf(middle, u * 0.22 - f * 0.20 + n * 0.087, 0.117, tint, face_out)
		spray.leaf(end, nose + f * 0.094, 0.106, c, face_out)
		spray.leaf(end, nose - f * 0.175 + U * 0.14, 0.094, petal, face_out)
		fine.leaf(middle, nose * 0.77 + f * 0.187, 0.084, hue, face_out)
		fine.leaf(middle, u * 0.11 - U * 0.206, 0.078, tint, n)
		fine.leaf(end, nose * 0.52 - n * 0.18, 0.073, c if k != 2 or i % 4 else LEAF, face_out)
		var spur := end + nose + f * 0.094
		if k == 2:
			var front := (d + U * (lift - 0.28)).normalized()
			_bloom(spur, front, petal, angle)
			if i % 3 == 0:
				_bloom(end + nose - f * 0.175 + U * 0.14, (front - f).normalized(), hue, angle + 1.4)
		else:
			fine.leaf(end, u * 0.13 + n * 0.18, 0.067, petal, f + n)
			fine.leaf(spur, d * 0.119 + f * 0.145 + U * 0.068, 0.063, hue, face_out)
			fine.leaf(spur, nose * 0.46 - f * 0.092, 0.072, petal, face_out)
		_bind(spray, first, q)
		_bind(fine, base, q)


# The same wind weight on either side of a joint, including the stamens.
func _bind(layer: Frame, first: int, q: Vector3) -> void:
	for i in range(first, layer._p.size()):
		layer._uvs[i] = Vector2(GREEN, layer._p[i].distance_to(q) * 0.6)


func _bloom(p: Vector3, axis: Vector3, col: Color, phase: float) -> void:
	var b := axis_basis(axis)
	var r := 0.112 + 0.026 * cos(phase)
	var cream := col.lerp(Color("fff7ec"), 0.77)
	for i in 5:
		var ray := b * radial(phase + TAU * i / 5.0)
		var edge := axis.cross(ray) * 0.43 * r
		var lip := p + (ray + axis * 0.46) * r
		var mid := lip - (ray * 0.33 + axis * 0.09) * r
		var j := fine._p.size()
		fine.point(p, axis, Color("d05267"), GREEN, 0)
		fine.point(mid - edge, axis, cream, GREEN, 0)
		fine.point(lip - edge * 0.67, axis, Color("fffbed"), GREEN, 0)
		fine.point(lip - ray * 0.12 * r, axis, cream, GREEN, 0)
		fine.point(lip + edge * 0.67, axis, Color("fffbed"), GREEN, 0)
		fine.point(mid + edge, axis, cream, GREEN, 0)
		fine._tri.append_array(PackedInt32Array([j, j+2, j+1, j, j+3, j+2, j, j+4, j+3, j, j+5, j+4]))
		var h := p + axis * r * 0.49
		fine.gradient(p - edge * 0.19, p + edge * 0.19, h + ray * 0.29 * r + edge * 0.22,
			h + ray * 0.29 * r - edge * 0.22, Color("db7658"), Color("ffe389"), GREEN)
