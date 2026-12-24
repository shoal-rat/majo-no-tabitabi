extends RefCounted
## The rocks that stand in the sea before the cliffs (docs/systems/map-design.md §6). In the height grid each is a cone, two
## metres a cell: smooth, pointed, all of one kind. They are taken out of the grid before anything reads it, and stand there as
## hewn stacks like those of the chalk coast (landforms.gd _tower): sheer sides, bedded, turf on a flat head, some with a pine.
##   sink(mp, h, n)       the grid without them (map_patch.gd apply_heights)
##   towers() -> Array    the stacks, as rows of data/map/landforms.json's "towers"

## x, z, how high the cone stood, how wide at the water (radius), how far it reached (m)
const ROCKS := [
	[-2477, -763, 18.5, 11.8, 15.6], [-2466, -668, 11.4, 6.5, 8.4], [-2456, -635, 17.8, 11.5, 17.4],
	[-2448, -691, 11.8, 6.4, 6.9], [-2446, -1002, 22.8, 8.6, 10.5], [-2444, -668, 17.8, 13.7, 15.7],
	[-2439, -984, 13.9, 7, 7.3], [-2428, -1003, 18.1, 6.1, 7.4], [-2397, -1139, 14.2, 8.4, 13.9],
	[-2389, -1170, 17.8, 9.1, 12.4], [-2379, -1144, 20.5, 8.5, 10.3], [-2378, -1303, 9.3, 6.9, 14.4],
	[-2320, -1353, 10.6, 8.1, 10.7], [-2293, -1367, 10, 4.2, 4.1], [-2014, 723, 14.9, 5.4, 5.7],
	[-2003, 733, 12, 5.4, 6], [-1933, 810, 11.6, 8.1, 11.6], [-1897, 829, 24.7, 10.6, 16.3],
	[-1893, 810, 17.9, 5.5, 5.4], [-1875, 809, 14.4, 3.9, 4.6], [-1871, 830, 22.9, 10.1, 12.4],
	[-1854, 833, 8.3, 5.6, 6], [-1671, 749, 14.3, 7, 7.5], [-1656, 724, 24.8, 13.5, 17], [-1637, 741, 35.9, 14, 17.6],
	[-1052, -1308, 19.8, 11.6, 13.6], [-1046, -1341, 11.7, 7.7, 9.9], [-1024, -1319, 36, 15.3, 17.9],
	[-994, -1321, 12.6, 5.3, 6.4], [-990, -1343, 32.2, 15.1, 16.9], [-707, -1362, 13.7, 7.5, 11.7],
	[-698, -1333, 17.9, 10.1, 11.5], [-693, -1308, 17, 5.4, 6.6], [-680, -1338, 26.6, 8.4, 9.2],
	[-671, -1308, 29.5, 13, 16.4], [1864, 925, 11, 3.7, 4.1], [1880, 939, 85.4, 18.6, 28.4],
	[1936, 935, 24.3, 6.6, 7.4], [2054, 970, 48.3, 18.1, 25.9], [2075, 983, 16.1, 4.4, 4.7],
	[2130, 813, 15.9, 6.6, 8.6], [2231, -624, 39.8, 15.1, 21.6], [2238, -667, 29.3, 16.1, 27.5],
	[2238, -644, 46.4, 13.4, 20.6], [2242, -691, 16.8, 8, 16.6], [2261, -624, 9, 4.2, 4.5],
]
## x, z, reach: lone cells between them, needles of one point: gone
const CHIPS := [
	[2206, -646, 6], [-2498, -376, 5], [-1994, 690, 6], [-1632, 704, 4], [-1198, -1336, 7], [-654, -1296, 4], [2190, -684, 4],
	[-2310, -1370, 7], [-688, -1294, 4], [-2066, 654, 5], [-2022, 712, 4], [-1612, 748, 4], [2262, -664, 4], [-1012, -1354, 5],
	[2204, -678, 7], [1840, 918, 5], [2202, -650, 4], [2254, -612, 4],
]
## The black needles of the Ink Cove (systems/regions/places/ink_cove.gd): x, z, how high, how wide at the foot (radius)
const NEEDLES := [[-1637.0, -1513.0, 5.6, 2.5], [-1640.5, -1518.0, 8.8, 2.1], [-1634.2, -1517.8, 3.4, 1.5], [-1604.5, -1511.5, 4.9, 2.2],
	[-1601.0, -1516.0, 7.3, 1.9], [-1607.8, -1517.0, 2.4, 1.2]]
const HALF := 2560.0
const STEP := 2.0


static func sink(mp, h: PackedFloat32Array, n: int) -> void:
	for r: Array in ROCKS + CHIPS:
		var reach := float(r[r.size() - 1]) + 4.0
		var bed := 0.0
		for k in 12:
			var a := TAU * k / 12.0
			bed += h[roundi((float(r[1]) + sin(a) * (reach + 3.0) + HALF) / STEP) * n + roundi((float(r[0]) + cos(a) * (reach + 3.0) + HALF) / STEP)] / 12.0
		bed = clampf(bed, -7.0, -1.4)
		var side := int(reach / STEP) * 2 + 1
		var i0 := roundi((float(r[0]) + HALF) / STEP) - side / 2
		var j0 := roundi((float(r[1]) + HALF) / STEP) - side / 2
		var d := PackedFloat32Array()
		d.resize(side * side)
		for j in side:
			for i in side:
				if Vector2(i - side / 2, j - side / 2).length() * STEP <= reach:
					var k := (j0 + j) * n + i0 + i
					d[j * side + i] = minf(0.0, bed + 0.5 * sin(i * 0.9) * cos(j * 1.1) - h[k])
					h[k] += d[j * side + i]
		mp.register_region("stack", i0, j0, side, side, d)


static func towers() -> Array:
	var out := []
	for r: Array in ROCKS:
		var rng := RandomNumberGenerator.new()
		rng.seed = int(r[0]) * 7919 + int(r[1])
		var tall := float(r[2])
		out.append({"kind": "stack", "x": float(r[0]), "z": float(r[1]), "base": -7.0, "top": tall * lerpf(0.92, 0.74, smoothstep(10.0, 45.0, tall)) * rng.randf_range(0.9, 1.05),
			"r": float(r[3]) * rng.randf_range(0.62, 0.84), "taper": rng.randf_range(0.6, 0.86), "sides": rng.randi_range(5, 7), "seed": rng.randi_range(1000, 900000),
			"trees": 1 if tall > 16.0 and rng.randf() < 0.55 else 0, "autumn": false, "plain": true})
	for r: Array in NEEDLES:
		out.append({"kind": "stack", "x": float(r[0]), "z": float(r[1]), "base": -4.0, "top": float(r[2]), "r": float(r[3]), "taper": 0.5, "sides": 5,
			"seed": int(-r[0]) * 31 + int(-r[1]), "trees": 0, "autumn": false, "bald": true})
	return out
