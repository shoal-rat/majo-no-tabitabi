extends "res://systems/world/atelier_mesh.gd"
## Local +Z is the front of each site. Match the rock axes and the real
## lip and pool in the bake. Set pieces keep their existing physics shells.
const BED := 7
const LICHEN := Color("7da348")
const SHALE := Color("78838b")
const FELSIC := Color("b5ac9c")
const HONEY := Color("edbb57")
const MAUVE := Color("be94de")
const PINK := Color("f07185")
var frame_world: Transform3D
var height: Callable
var low := false


func foot(x: float, z: float) -> Vector3:
	var p := frame_world * Vector3(x, 0, z)
	var h: float = height.call(p.x, p.z)
	return Vector3(x, h - frame_world.origin.y, z)


# Faceted plinth with an eroded apron. The same offset is used by
# adjoining faces and the two bevels, so there are no cracks at corners.
func rock(base: Vector3, r: Vector3, tint: Color, seed: int) -> void:
	var n := 8 if r.x > 1.25 else 6
	var rim := PackedVector3Array()
	var next := PackedVector3Array()
	var yaw := seed * 1.9
	for j in n:
		rim.append(base + (radial(yaw + TAU * j / n) * 1.18 - U * 0.46) * r)
	for k in 3:
		next.clear()
		for j in n:
			var d := radial(yaw + TAU * j / n)
			var cap := 0.96 + sin(j * 7.45 + seed) * 0.052
			var f := 0.98 + sin(seed * 8.3 + j * 2.63) * 0.095
			var p := d * f * (1.0 if k == 0 else (0.93 if k == 1 else 0.68))
			p.y = cap * (0.12 if k == 0 else (0.81 if k == 1 else 1.0))
			next.append(base + p * r)
		for j in n:
			var b := (j + 1) % n
			var color := tint.darkened(0.19) if k == 0 else (tint if k == 1 else tint.lightened(0.09))
			face(rim[j], rim[b], next[b], next[j], color, BED)
		rim = next.duplicate()
	for j in n:
		var b := (j + 1) % n
		var a := rim[j]
		var c := rim[b]
		var mid := base + U * r.y * 1.011
		var normal := (c - a).cross(mid - a).normalized()
		var index := _p.size()
		for vertex in [a, c, mid]:
			point(vertex, normal, tint.lightened(0.17), BED, 0.0)
		_tri.append_array(PackedInt32Array([index, index + 2, index + 1]))


func tuft(p: Vector3, s: float, seed: int, col := LICHEN) -> void:
	# (a large one has more blades, not wider ones)
	for j in 9 + int(7.0 * maxf(s - 0.8, 0.0)):
		var d := radial(j * 2.4 + seed)
		var h := 0.25 + 0.21 * sin(j * 1.73 + seed)
		leaf(p + d * 0.03 * s, s * (d * (0.20 + 0.20 * fposmod(j * 0.618 + 0.65, 1.0)) + U * h), minf(0.076 * s, 0.056 + 0.014 * s), col if j % 3 else LEAF, d)


func spill(center: Vector3, width: float, count: int, seed: int) -> void:
	for j in count:
		var d := radial(j * 2.4 + seed)
		var b := center + d * width * sqrt((j + 0.2) / count)
		var p := foot(b.x, b.z)
		var s := 0.29 + 0.19 * sin(j * 3.7 + seed) + (0.62 if j % 8 == 0 else 0.0)
		rock(p - U * s * 0.12, Vector3(1.16, 0.69, 0.76) * s, SHALE.lerp(FELSIC, (j % 5) * 0.22), seed + j)
		if j % 3 == 0:
			tuft(p + U * (s * 0.46), 1.37, j)


func crag() -> void:
	# A continuous foundation under the six cantilevered slabs, recessed
	# behind the face. More blue-grey at the wet foot, lichen on the brows.
	for k in range(-3, 4):
		var x := 6.2 * k
		var z := -4.0 if k == 0 else 2.0 - absi(k) * 1.6
		var bottom := foot(x, z).y - 6.5
		var top := (113.0 - absi(k) * 0.72) - frame_world.origin.y
		var h := top - bottom
		rock(Vector3(x, bottom, z), Vector3(4.72, h, 4.06), SHALE, k + 13)
		if k == 0:
			continue
		var side := signf(x)
		for j in 4:
			var p := Vector3(x + sin(j * 4.6) * 0.46, bottom + h * j * 0.211, z + 1.01)
			rock(p, Vector3(4.84 - 0.2 * j, h * 0.29, 4.11 - 0.25 * j), SHALE.lerp(FELSIC, 0.14 + 0.16 * j), k * 23 + j)
		for j in 3:
			var q := foot(x + side * (j - 1) * 2.13, z + 4.36)
			var size := 4.6 + 2.36 * sin(j * 1.63 + 2.8 * k)
			rock(q - U * 1.8, Vector3(2.25, size + 2, 2.86), SHALE.lerp(FELSIC, 0.32), 7 * k + j)
			if low:
				continue
			var brow := Vector3(q.x, top - 3.2 - 0.71 * j, z + 3.72)
			rock(brow - U * 0.77, Vector3(2.19, 1.06, 1.52), FELSIC, k * 10 + j)
			tuft(brow + U * 0.25, 3.9, k + j)
			ivy(brow + F * 1.08, 2.9 + sin(k * 2.4 + j), k + j)
		if not low:
			spill(Vector3(x, 0, z + 6.1), 3.4, 9, k + 32)
	# Catch the source between two damp lips and taper it into the notch.
	for side in [-1, 1]:
		rock(Vector3(2.95 * side, 107.8 - frame_world.origin.y, -1.69), Vector3(1.8, 7.88, 2.68), SHALE, 33 + side)
	rock(Vector3(0, 110.0 - frame_world.origin.y, -1.99), Vector3(3.16, 5.26, 2.51), SHALE, 51)


func quarry() -> void:
	# Bedrock behind and below the high cut. Keep the old gantry,
	# worked blocks and route along the foot of the face unobstructed.
	for k in range(-3, 4):
		var x := k * 4.3
		var p := foot(x, -3.72)
		var top := 72.5 - 0.32 * absi(k) + 0.74 * k - frame_world.origin.y
		rock(p - U * 2.8, Vector3(3.71, top - p.y + 2.8, 3.62), SHALE.lerp(FELSIC, 0.55), 14 + k)
		var b := foot(x, -0.83)
		rock(b - U * 2, Vector3(2.91, 6.87 + sin(k), 2.43), FELSIC, k + 19)
		if low:
			continue
		for i in 3:
			var c := foot(x + (i - 1) * 1.68, 1.5)
			rock(c - U * 0.7, Vector3(1.47, 2.2 + cos(i + k * 4.19), 1.42), SHALE.lerp(FELSIC, 0.38), k * 17 + i)
			if (i + k) % 2 == 0:
				tuft(c, 1.74, k * 3 + i)
		spill(Vector3(x, 0, 2.64), 1.86, 9, 23 + k)
		if k % 2:
			var v := Vector3(x, top - 0.56, -0.29)
			rock(v - U * 0.88, Vector3(2.19, 1.06, 1.31), FELSIC, k + 56)
			ivy(v + F * 0.84, 2.73, k)
			tuft(v + U * 0.16, 2.06, k)


func granite() -> void:
	# The existing tor is about 4 m wide at each end of the stack.
	rock(-U * 1.06, Vector3(2.57, 6.41, 2.46), SHALE.lerp(FELSIC, 0.61), 44)
	for j in 8:
		var d := radial(2.4 * j)
		var p := foot(3.07 * d.x, 3.07 * d.z)
		var h := 1.71 + 0.57 * sin(j * 1.71)
		rock(p - U * 0.38, Vector3(1.66, h, 1.29), SHALE.lerp(FELSIC, 0.22 + (j % 3) * 0.32), j)
		if not low:
			tuft(p + U * (h - 0.43), 1.82, j)
			spill(d * 4.19, 1.76, 5, j)


func keep() -> void:
	# The wall follows the contour in 18 steps. Its ends can overhang
	# on the steep slope, so carry them down to the slope independently.
	for i in 18:
		if i in [4, 5, 12]:
			continue
		var a := i * TAU / 18.0
		var d := radial(a)
		var c := d * 20.0
		var floor_y := foot(c.x, c.z).y - 0.53
		for j in 5:
			var p := c + d * (j - 2) * 1.51
			var b := foot(p.x, p.z)
			var h := floor_y - b.y
			if h > -0.3:
				block(Vector3(p.x, (floor_y + b.y) * 0.5 - 0.93, p.z),
					Vector3(1.55, 2.18 + h, 1.59), SHALE, Basis(U, a), BED)
			if h > 0.82:
				rock(b - U * 1.35, Vector3(1.66, 1.8 + 0.64 * h, 1.74), SHALE, i + j)
			if j == 2 and not low and i % 3 == 1:
				tuft(b + d, 2.43, i)
	# A continuous line of spurs below the downhill arc. Follow the
	# actual slope on the three lower terraces instead of a flat base.
	for i in range(-6, 14):
		var d := radial(i * PI / 18)
		var p := foot(d.x * 19.7, d.z * 19.7)
		var q := foot(d.x * 22.65, d.z * 22.65)
		if p.y < q.y + 1.14:
			continue
		var delta := p.y - q.y
		var base := Vector3(d.x * 20.33, q.y - 4.1, d.z * 20.33)
		rock(base, Vector3(3.87, 4.63 + delta, 3.91), FELSIC, i + 42)
		if i % 2:
			var ledge := base + U * (4.25 + delta) + d * 1.1
			tuft(ledge, 3.64, i)
			ivy(ledge + d * 1.24, 3.12, i, d)
	# Keep on a spur. Fill the downhill side only.
	for side in [-1, 1]:
		for j in 9:
			var p := foot(5.2 * side, (j - 4) * 1.33)
			if p.y < -0.84:
				rock(p - U * 1.98, Vector3(1.29, 1.41 - p.y, 1.54), SHALE, j)
	if not low:
		banner(Vector3(-5.1, 12.79, 6.11), 2.12, 6.53, RED)
		banner(Vector3(-5.96, 12.79, 2.96), 2.01, 5.45, RED, -PI / 2)
