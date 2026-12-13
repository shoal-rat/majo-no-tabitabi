extends "res://systems/world/atelier_mesh.gd"
## Sea stacks beyond the navigation boundary. One of the four silhouettes
## includes a hollow arch. The others vary the rhythm of stacks and shelves.
## No collision, map icons, place triggers or quest anchors.
const ROCK := Color("637593")
const CHALK := Color("d2c7af")
const TURF := Color("819a4d")
const SITES := [
	[3420, 650, -1.89, 0.82, 0], [3800, -458, -1.15, 0.87, 1],
	[3210, 1590, -2.36, 0.68, 2], [3440, -1860, -0.65, 0.86, 3],
	[-1040, 3600, 2.79, 1.05, 1], [920, 3430, 3.54, 0.83, 0],
	[-3660, 1270, 1.75, 1.22, 3], [-3510, -820, 1.11, 0.93, 2],
	[1530, -3610, -0.47, 1.29, 1], [-590, -3350, 0.42, 0.82, 3],
]


static func coast(root: Node3D, mat: Material) -> void:
	var cache := {}
	for row in SITES:
		var variant: int = row[4]
		if not cache.has(variant):
			var kit = new()
			kit._land(variant)
			cache[variant] = kit.build()
		var node := MeshInstance3D.new()
		node.name = "SeaStack_%d_%d" % [row[0], row[1]]
		node.mesh = cache[variant]
		node.material_override = mat
		node.transform = Transform3D(Basis(U, row[2]).scaled(Vector3.ONE * row[3]), Vector3(row[0], 0, row[1]))
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.visibility_range_end = 2860.0
		node.visibility_range_end_margin = 460.0
		node.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
		root.add_child(node)


func _land(variant: int) -> void:
	# Two shapes dominate in each group. Vary their rhythm and leave long
	# stretches of unbroken sea for the sun path.
	match variant:
		0:
			_stack(Vector3(156, 0, -12), 108, 144, 31, 0.69, 0.54)
			_stack(Vector3(238, 0, -38), 81, 85, 11, 0.64, 0.47)
			_stack(Vector3(-165, 0, 38), 27, 125, 27, 0.12, 0.76)
			_stack(Vector3(-203, 0, 43), 14, 44, 37, 0.23, 0.58)
			_arch()
			for i in 7:
				_stack(Vector3(81 + i * 27, 0, 49 + 14 * sin(i * 2.9)), 27 + i * 1.72, 20.0 + 45.0 * absf(sin(i * 1.12)), 7 + i, 0.37, 0.54)
		1:
			for i in 9:
				var p := Vector3((i - 4.0) * 62, 0, 49.0 * sin(i * 1.73))
				var h := 156.0 * exp(-pow(absf(i - 3.0) * 0.46, 1.65)) + 37.0 + 26.0 * sin(i * 4.8)
				_stack(p, 64.0 + 25.0 * cos(i * 0.55), h, i + 43, 0.24 + 0.12 * sin(i * 1.82), 0.14)
		2:
			for i in 5:
				_stack(Vector3(35 * i, 0, 8 * i), 28.0 + i * 5.2, 39.0 + i * 16, 3 * i + 6, 0.71, 0.68)
			_stack(Vector3(-92, 0, 35), 19, 81, 123, 0.15, 0.53)
		3:
			for i in 6:
				_stack(Vector3(-76 + i * 32.0, 0, -22.0 * sin(i * 2.9)), 22.0 + 11.0 * sin(i + 0.6),
					78.0 + 58.0 * sin(i * 1.54), 21 + i, 0.13, 0.19)
	for i in 13:
		var s := 6.0 + 13.0 * absf(sin(i * 3.1 + variant))
		_stack(Vector3(233.0 * sin(i * 2.4), 0, 59.0 + 26.0 * cos(5.1 * i)), s, 4 + 0.81 * s, 21 + i, 0.61, 0.27)


func _stack(p: Vector3, r: float, h: float, seed: int, taper: float, pale: float, near := false) -> void:
	var n := 13 if near or h > 30.0 else 7
	var drift := radial(seed * 12.7) * (r * 0.39)
	var last := PackedVector3Array()
	var levels := [0.0, 0.14, 0.37, 0.405, 0.61, 0.79, 0.87, 0.95, 1.0] if near or h > 30 else [0.0, 0.5, 1.0]
	for level: float in levels:
		var ring := PackedVector3Array()
		var w := lerpf(1.0, taper, pow(level, 0.74)) * (0.91 if level == 0.405 or level == 0.87 else 1.0)
		var y := level * h if level > 0 else -12.0
		for i in n:
			var a := i * TAU / n + seed * 0.64
			var d := radial(a)
			var ledge := 0.96 + 0.11 * sin(i * 5.45 + seed) + 0.084 * cos(i * 8.15 + level * 5.8)
			var tip := 1.0 + d.x * 0.104 + 0.047 * sin(4.5 * i + seed)
			ring.append(p + drift * level + d * Vector3(1.0, 0, 0.72) * w * r * ledge + U * y * tip)
		if last.size():
			for i in n:
				var j := (i + 1) % n
				var col := ROCK.lerp(CHALK, clampf(pale * 0.66 + level * 0.21 + 0.1 * sin(i * 7.7 + seed), 0, 1))
				if level == 0.405 or level == 0.87:
					col = col.darkened(0.17)
				if level == 1.0 and taper > 0.18:
					col = TURF
				face(last[i], last[j], ring[j], ring[i], col)
		last = ring
	# A fan with a slightly offset top makes different planes catch the light.
	var peak := p + drift + U * (h * 1.034)
	for i in n:
		var a := last[i]
		var b := last[(i + 1) % n]
		var start := _p.size()
		var norm := (b - a).cross(peak - a).normalized()
		var tint := TURF if taper > 0.18 else ROCK
		for q in [a, b, peak]:
			point(q, norm, tint, BASE, 0.0)
		_tri.append_array(PackedInt32Array([start, start + 2, start + 1]))


func _arch() -> void:
	var prev := PackedVector3Array()
	for i in 23:
		var a := PI * i / 22
		var b := sin(a)
		var x := cos(a)
		var lower := Vector3(x * (55.0 + 5.9 * sin(a * 4.8) + 2.5 * sin(7.7 * i)), -9.0 + 79.0 * pow(maxf(0, b), 0.82) + 5.0 * sin(3.71 * a), 4.2 * cos(a * 3.0))
		var upper := Vector3(x * (99.0 + 5.0 * cos(4.7 * i)), -15.0 + 145.0 * pow(maxf(0, b), 0.46) + 27.0 * x + 5.1 * sin(i * 0.86) - 5.8 * absf(sin(i * 3.2)), 0.0)
		var ring := PackedVector3Array([lower - F * 24, lower + F * 24, upper + F * 27, upper - F * 27])
		if i:
			for j in 4:
				var k := (j + 1) % 4
				var tint := TURF if j == 2 else ROCK.lerp(CHALK, 0.63 + 0.096 * sin(6.91 * i))
				face(prev[j], prev[k], ring[k], ring[j], tint)
		prev = ring
