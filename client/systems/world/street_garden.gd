extends "res://systems/world/atelier_mesh.gd"
## Living fittings for the eastern lanes. One opaque surface per shop kit.
## The two index reductions keep all the timber, stalks and light locations.
## Petals and leaves keep their anchors and wind phase across both boundaries.

const STAMEN := Color("fdb839")
const VEIN := Color("ccdc68")
const WARM := Color("ffedc5")
const BLOOM := 19
var _mid := PackedInt32Array()
var _far := PackedInt32Array()
var _cursor := 0


func _copy_solid(stop: int) -> void:
	if stop > _cursor:
		var solid := _tri.slice(_cursor, stop)
		_mid.append_array(solid)
		_far.append_array(solid)


func _detail(from: int, mid: PackedInt32Array, far: PackedInt32Array) -> void:
	_copy_solid(from)
	_mid.append_array(mid)
	_far.append_array(far)
	_cursor = _tri.size()


func build() -> ArrayMesh:
	if _cursor == 0:
		return super.build()
	_copy_solid(_tri.size())
	return _surface({0.024: _mid, 0.079: _far})


## A bow in the midrib, turned hems and a point below the plane. The cooler
## base stays behind its neighbours. Rotate each blade a little on its stalk.
func leaf(p: Vector3, d: Vector3, width: float, col: Color, facing := F) -> void:
	var start := _tri.size()
	var along := d.normalized()
	var across := along.cross(facing)
	if across.length_squared() < 0.0001:
		across = along.cross(U if absf(along.y) < 0.95 else R)
	var seed := sin(p.y * 11.0 + d.x * 6.1 + p.x * 9.0)
	across = across.normalized().rotated(along, seed * 0.39)
	var n := across.cross(along)
	var x := across * width * (0.73 + 0.07 * seed)
	var ridge := n * width * 0.34
	var tint := col.lerp(Color("668532"), 0.17 + 0.12 * seed)
	var i := _p.size()
	point(p, n, tint.darkened(0.30), GREEN, 0.0)
	point(p + d * 0.41 + ridge, n, tint.lerp(VEIN, 0.23), GREEN, 0.36)
	point(p + d * 0.74 + ridge * 0.39, n, tint.lerp(VEIN, 0.18), GREEN, 0.6)
	point(p + d - ridge * 0.48 + x * 0.19 * seed, (n + along * 0.41).normalized(), tint.lightened(0.11), GREEN, 0.78)
	for side: int in [-1, 1]:
		var j := _p.size()
		var s: Vector3 = x * side
		var norm := (n + across * (0.47 * side + seed * 0.21)).normalized()
		point(p + d * 0.21 + s * 0.73 + ridge * 0.12, norm, tint.darkened(0.14), GREEN, 0.19)
		point(p + d * 0.46 + s + ridge * 0.2, norm, tint, GREEN, 0.37)
		point(p + d * 0.72 + s * 0.72 - ridge * 0.16, (norm + along * 0.31).normalized(), tint.lerp(VEIN, 0.12), GREEN, 0.6)
		if side < 0:
			_tri.append_array(PackedInt32Array([i,j,i+1, i+1,j,j+1, i+1,j+1,i+2, i+2,j+1,j+2, i+2,j+2,i+3]))
		else:
			_tri.append_array(PackedInt32Array([i,i+1,j, i+1,j+1,j, i+1,i+2,j+1, i+2,j+2,j+1, i+2,i+3,j+2]))
	_detail(start, PackedInt32Array([i,i+5,i+1, i+1,i+5,i+6, i+1,i+6,i+3, i,i+1,i+8, i+1,i+9,i+8, i+1,i+3,i+9]),
		PackedInt32Array([i,i+5,i+3, i,i+3,i+8]))


## A petal unfurls from a narrow, warm throat. A rolled margin catches
## skylight while two uneven lobes and a notch break up the outer rim.
func petal(p: Vector3, axis: Vector3, ray: Vector3, size: float, breadth: float, cup: float, tint: Color, phase: float, wave: float) -> void:
	var start := _tri.size()
	var i := _p.size()
	var side := axis.cross(ray)
	var length := size * (0.95 + 0.09 * sin(phase))
	var swing := 0.08 * sin(phase * 2.8)
	var root := p + ray * (size * 0.08)
	var tip := p + (ray + side * swing + axis * cup) * length
	var mid := p + (ray * 0.59 + axis * (cup * 0.49 - 0.075)) * length
	var n := (axis - ray * cup).normalized()
	var brim := (n - ray * 0.29).normalized()
	var light := tint.lerp(WARM, 0.28)
	var shade := tint.lerp(Color("d15c42"), 0.29).darkened(0.1)
	point(root, n, shade, BLOOM, wave)
	point(mid, n, tint, BLOOM, wave)
	point(tip - ray * size * 0.053, brim, tint.lerp(WARM, 0.21), BLOOM, wave)
	for k: int in [-1, 1]:
		var s := side * float(k)
		var b := breadth * size * (1.0 + k * swing)
		var wing := (n - s * 0.43).normalized()
		point(mid - ray * size * 0.16 + s * b * 0.72 + axis * size * 0.041, wing, shade.lerp(tint, 0.71), BLOOM, wave)
		point(mid + ray * size * 0.16 + s * b + axis * size * (cup * 0.32 + 0.05), wing, tint.lerp(WARM, 0.12), BLOOM, wave)
		point(tip + s * b * 0.57 + axis * size * 0.013, (brim - s * 0.18).normalized(), light, BLOOM, wave)
	_tri.append_array(PackedInt32Array([i,i+1,i+3, i+3,i+1,i+4, i+4,i+1,i+5, i+1,i+2,i+5,
		i,i+6,i+1, i+6,i+7,i+1, i+1,i+7,i+8, i+1,i+8,i+2]))
	_detail(start, PackedInt32Array([i,i+7,i+4, i+4,i+7,i+5, i+5,i+7,i+8]), PackedInt32Array([i,i+7,i+4]))


func rosette(p: Vector3, axis: Vector3, radius: float, tint: Color, seed: int, layered: bool) -> void:
	var frame := axis_basis(axis)
	var wave := 0.26 if layered else 0.45
	var count := 7 if layered else 5
	for i in count:
		var angle := seed + i * TAU / count
		var ray := frame * radial(angle)
		petal(p, axis, ray, radius, 0.4 if layered else 0.53, 0.27 + 0.13 * cos(angle * 2.6), tint, angle, wave)
	if layered:
		for i in 5:
			var angle := seed + 0.47 + i * TAU / 5.0
			petal(p + axis * radius * 0.08, axis, frame * radial(angle), radius * 0.66, 0.60, 0.69, tint.lerp(WARM, 0.17), angle, wave)
	var start := _tri.size()
	var center := _p.size()
	var h := 0.42 if layered else 0.28
	point(p + axis * h * radius, axis, Color("fff0a0"), BLOOM, wave)
	point(p - axis * radius * 0.035, -axis, STAMEN.darkened(0.33), BLOOM, wave)
	for k in 8:
		var d := frame * radial(k * TAU / 8.0)
		point(p + (axis * (h * 0.6) + d * 0.32) * radius, (axis + d).normalized(), STAMEN if k % 2 else Color("f58d2d"), BLOOM, wave)
		var a := center + 2 + k
		var b := center + 2 + (k + 1) % 8
		_tri.append_array(PackedInt32Array([center,b,a, center+1,a,b]))
	var c := center
	_detail(start, PackedInt32Array([c,c+4,c+2, c,c+6,c+4, c,c+8,c+6, c,c+2,c+8]), PackedInt32Array([c+2,c+7,c+4]))


func flowers(p: Vector3, s: float, seed: int, tint: Color) -> void:
	for j in 9:
		var d := radial(2.4 * j + seed)
		leaf(p, (d * 0.219 + U * (0.19 + 0.097 * sin(j * 3.1 + seed))) * s,
			0.088 * s, LIME if j % 3 == 0 else LEAF, d)
	for j in 4:
		var d := radial(2.4 * j + seed)
		var c := p + (d * 0.159 + U * (0.302 + 0.068 * sin(seed + 51.0 * j))) * s
		var axis := (U * (0.85 + 0.3 * cos(j + seed)) + d * 0.85 + F * 0.69).normalized()
		for v in [R, F]:
			var w: Vector3 = v * 0.005 * s
			face(p - w, p + w, c + w, c - w, MOSS, GREEN, 0.0, 0.44)
		var col := tint.lerp(CREAM, 0.15 * (j % 3)) if j else CREAM
		rosette(c, axis, (0.092 + 0.012 * sin(j * 3.41 + seed)) * s, col, j * 2 + seed, false)
