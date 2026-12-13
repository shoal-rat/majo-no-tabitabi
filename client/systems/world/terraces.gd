extends RefCounted
## Terraces on the same two-metre lattice as the bake. Convex footprints run
## clockwise in map coordinates. The original citadels and quests stay put.
const CAPITAL := Vector2(-2160, -520)
const HOME := Vector2(2220, 50)
const CROWN := Vector2(-1250, 420)
const APPROACH := [Vector2(14, 78), Vector2(194, 47), Vector2(366, 47), Vector2(366, 19)]
const VINE_ROAD := [Vector3(6, 2.52, -18), Vector3(37, 1.61, -20), Vector3(61, 0, -17), Vector3(71, 0, 0)]
const ROSE_ROAD := [Vector3(-6, 10.52, -18), Vector3(-36, 8.11, -21), Vector3(-64, 3.32, -15), Vector3(-85, 0, 0)]
const EAST := [Vector2(198, -120), Vector2(319, -219), Vector2(403, -232), Vector2(484, -202),
	Vector2(526, -144), Vector2(555, -68), Vector2(531, -12), Vector2(462, 15),
	Vector2(294, 24), Vector2(194, 15)]
const NORTH := [Vector2(-162, -285), Vector2(-113, -327), Vector2(48, -350),
	Vector2(112, -316), Vector2(126, -254), Vector2(-138, -254)]
const WEST := [Vector2(-272, -128), Vector2(-244, -157), Vector2(-221, -153),
	Vector2(-215, -19), Vector2(-245, -15), Vector2(-273, -46)]
const HILL := [Vector2(-83, 53), Vector2(-28, 34), Vector2(113, 34), Vector2(123, 79),
	Vector2(87, 119), Vector2(-20, 125), Vector2(-74, 97)]
const HARBOUR := [Vector2(38, -42), Vector2(80, -70), Vector2(110, -51),
	Vector2(120, 55), Vector2(34, 55)]
const BELLS := [Vector2(-65, -51), Vector2(-26, -84), Vector2(59, -80),
	Vector2(66, -36), Vector2(-54, -36)]
const VINE := [Vector2(54, -5), Vector2(112, -13), Vector2(137, 34),
	Vector2(126, 77), Vector2(79, 95), Vector2(54, 78)]
const ROSE := [Vector2(-136, 32), Vector2(-112, 0), Vector2(-60, -5),
	Vector2(-60, 82), Vector2(-107, 94), Vector2(-134, 75)]

var chart = preload("res://systems/world/district_map.gd").new()
var active := false
var _land: Dictionary[Vector2i, bool] = {}
var _spans: Dictionary[Vector2i, bool] = {}
var _paved: Dictionary[Vector2i, float] = {}
var _sky: Dictionary[Vector2i, float] = {}


func grade(mp, h: PackedFloat32Array, n: int) -> void:
	active = true
	_pad(mp, h, n, CAPITAL, EAST, 30, 19)
	_pad(mp, h, n, CAPITAL, NORTH, 46, 10)
	_pad(mp, h, n, CAPITAL, WEST, 30, 12)
	_pad(mp, h, n, HOME, HILL, 19, 14)
	_pad(mp, h, n, HOME, HARBOUR, 19, 14)
	_pad(mp, h, n, HOME, BELLS, 19, 14)
	_pad(mp, h, n, CROWN, VINE, 47, 11)
	_pad(mp, h, n, CROWN, ROSE, 39, 17)

	# At the two old citadels the hills meet the foot of the wall above
	# the level stone slabs. Carry the paving onto that sloping ground.
	_wall_walk(CAPITAL + Vector2(0, -150), 80.6, 44, 0.5, 3.2)
	_wall_walk(Vector2(-1250, 455), 40.0, 56, 0.0, 1.8)
	# A narrow return where the rising north terrace meets the rear lane.
	paving(Vector3(-2165, 32, -765), Basis.IDENTITY, 35, 1.8)
	_clear_span(mp, CAPITAL, APPROACH, 4)
	for road in [VINE_ROAD, ROSE_ROAD]:
		var path := []
		for q: Vector3 in road:
			path.append(Vector2(q.x, q.z))
		_clear_span(mp, CROWN, path, 3)


func _wall_walk(centre: Vector2, radius: float, count: int, phase: float, depth: float) -> void:
	var chord := radius * sin(PI / count)
	for i in count:
		var b := Basis(Vector3.UP, (i + phase) * TAU / count)
		paving(Vector3(centre.x, 0, centre.y) + b.z * radius, b, chord + 0.5, depth)


func _clear_span(mp, centre: Vector2, path: Array, half: int) -> void:
	for i in range(1, path.size()):
		var a: Vector2 = path[i - 1] + centre
		var b: Vector2 = path[i] + centre
		var count := ceili(a.distance_to(b) * 0.5)
		for j in count + 1:
			var ij := Vector2i((a.lerp(b, float(j) / count) * 0.5).round()) + Vector2i(1280, 1280)
			for dx in range(-half, half + 1):
				for dz in range(-half, half + 1):
					var key := ij + Vector2i(dx, dz)
					_spans[key] = true
					mp.mark_tile(key.x >> 7, key.y >> 7)


func _pad(mp, h: PackedFloat32Array, n: int, origin: Vector2, outline: Array, y: float, rim: int) -> void:
	chart.terrace(origin, outline)
	var bounds := Rect2(outline[0], Vector2.ZERO)
	var normals := PackedVector2Array()
	for k in outline.size():
		bounds = bounds.expand(outline[k])
		var v: Vector2 = outline[k] - outline[k - 1]
		normals.append(v.orthogonal().normalized())
	bounds = bounds.grow(rim + 3)
	var start := Vector2i(((bounds.position + origin + Vector2(2560, 2560)) * 0.5).floor())
	var size := Vector2i((bounds.size * 0.5).ceil()) + Vector2i(2, 2)
	var offset := Vector2(start * 2) - Vector2(2560, 2560) - origin
	var delta := PackedFloat32Array()
	delta.resize(size.x * size.y)
	for j in size.y:
		for i in size.x:
			var p := offset + Vector2(i * 2, j * 2)
			var d := -INF
			for k in normals.size():
				d = maxf(d, normals[k].dot(p - outline[k]))
				if d >= rim:
					break
			if d >= rim:
				continue
			var ij := start + Vector2i(i, j)
			var at := ij.x + n * ij.y
			var dy := (y - h[at]) * (1.0 - smoothstep(3.0, rim, d))
			delta[i + size.x * j] = dy
			h[at] += dy
			if d <= 5.0:
				_land[ij] = true
	mp.register_region("district", start.x, start.y, size.x, size.y, delta, true)


func cleared(x: float, z: float) -> bool:
	var key := Vector2i(roundi(1280 + x * 0.5), roundi(1280 + z * 0.5))
	return _land.has(key) or _spans.has(key)


func paving(p: Vector3, b: Basis, width: float, depth: float) -> void:
	var centre := Vector2(p.x, p.z) + Vector2(2560, 2560)
	var i_axis := Vector2(b.x.x, b.x.z)
	var j_axis := Vector2(b.z.x, b.z.z)
	var half := i_axis.abs() * width + j_axis.abs() * depth + Vector2(4, 4)
	var start := Vector2i(((centre - half) * 0.5).floor())
	var end := Vector2i(((centre + half) * 0.5).ceil())
	for j in range(start.y, end.y):
		for i in range(start.x, end.x):
			var key := Vector2i(i, j)
			var v := Vector2(i * 2 + 1, j * 2 + 1) - centre
			var d := maxf(absf(v.dot(i_axis)) - width, absf(v.dot(j_axis)) - depth)
			if d < 3.5:
				_paved[key] = maxf(_paved.get(key, 0), 1.0 - smoothstep(0.2, 3.5, d))


func pave(bytes: PackedByteArray, dn: int) -> void:
	# Negative distances reserve the inside of new flagstone paths.
	# Farm and meadow paint remain visible beyond the garden walls.
	for ij in _paved:
		var addr := (ij.y * dn + ij.x) * 8 + 2
		var distance := bytes.decode_half(addr)
		bytes.encode_half(addr, minf(distance, 3.0 - 5.0 * _paved[ij]))
	_paved.clear()


func skyline(p: Vector3, half: Vector2, top: float) -> void:
	for j in range(floori((p.z - half.y - 2) / 4), floori((p.z + half.y + 2) / 4) + 1):
		for i in range(floori((p.x - half.x - 2) / 4), floori((p.x + half.x + 2) / 4) + 1):
			var key := Vector2i(i, j)
			_sky[key] = maxf(_sky.get(key, 0.0), p.y + top)


func roof(x: float, z: float) -> float:
	return _sky.get(Vector2i(floori(x / 4), floori(z / 4)), -INF)
