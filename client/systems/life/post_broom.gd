extends RefCounted
## Distant riders use the same shaft profile and winding as the player's
## broom. Pack the bristles and the removable mail satchel into the body
## draw. The harness and clasps disappear with the bag.
const STRAW := ["a36742", "c78143", "825035", "e8b163", "ad7644", "c78a50"]


static func branch(near: bool) -> Array:
	var b := {"p": [], "c": [], "i": []}
	var profile := BroomMesh.shaft_rows()
	var stem := []
	for i in ([1, 5, 7, 9, 12, 15, 18, 19, 22, 25, 27, 28] if near else [1, 12, 24, 27]):
		stem.append(profile[i])
	BroomMesh.sweep(b, stem, BroomMesh.SHAFT, 7 if near else 4)
	# A tapered heart with a scattering of curved, individually coloured
	# sheaves. Keep a forked silhouette in the skyline mesh.
	BroomMesh.sweep(b, [[0, 0, -0.46, 0.021], [0, 0, -0.69, 0.067],
			[0, 0.027, -0.89, 0.103], [0.015, 0.084, -1.10, 0.012]], "9d6339", 7 if near else 5)
	var count := 12 if near else 3
	for i in count:
		var angle := 2.399963 * i + 1.61
		var x := cos(angle)
		var y := sin(angle)
		var z := -1.116 - 0.068 * cos(angle * 3.0)
		var blade := [[0.026 * x, 0.021 * y, -0.52, 0.014]]
		if near:
			blade.append([0.064 * x, 0.051 * y + 0.006, -0.698, 0.030])
		blade.append([x * 0.122, y * 0.086 + 0.025, -0.90, 0.033 if near else 0.054])
		if near:
			blade.append([x * 0.146, y * 0.108 + 0.05, z + 0.098, 0.019])
		blade.append([x * 0.163 + 0.009 * sin(angle * 3.0), y * 0.117 + 0.111, z, 0.001])
		BroomMesh.sweep(b, blade, STRAW[i % STRAW.size()], 3)
	BroomMesh.sweep(b, [[0, 0, -0.484, 0.034], [0, 0, -0.564, 0.050]], "632f28", 7 if near else 4)
	if near:
		for z in [-0.49, -0.548]:
			var r := 0.038 if z > -0.5 else 0.051
			BroomMesh.sweep(b, [[0, 0, z, r], [0, 0, z - 0.011, r]], "e9b95c", 7)
		BroomMesh.sweep(b, [[0.002, -0.003, 0.574, 0.020], [0.003, -0.004, 0.588, 0.022]], "dea556", 7)
	return BroomMesh.arrays(b)


static func satchel(near: bool) -> Array:
	var b := {"p": [], "c": [], "i": []}
	if near:
		BroomMesh.sweep(b, [[0, 0.028, 0, 0.115], [0, 0.058, 0, 0.145],
				[0, 0.195, 0, 0.144], [0, 0.240, 0, 0.11]], "9b4832", 8)
	else:
		BroomMesh.sweep(b, [[0, 0.025, 0, 0.14], [0, 0.222, 0, 0.13]], "a04a2f", 6)
	# The fold sits over the top of the leather, with a tie underneath the
	# bundle. The tie, not the bottom of the pouch, goes around the straw.
	if near:
		BroomMesh.sweep(b, [[0, 0.155, 0, 0.148], [0, 0.20, 0, 0.149],
				[0, 0.244, 0, 0.112]], "c67241", 8)
	for i in b.p.size():
		var pt: Vector3 = b.p[i]
		var ease := 1.0 + 0.25 * absf(sin(atan2(pt.x, pt.z) * 2.0))
		b.p[i] = Vector3(pt.x * ease, pt.y, 0.64 * pt.z * ease)
	# Harness, then the two brass clasps. They can be seen from the street.
	BroomMesh.sweep(b, [[0, 0.103, -0.019, 0.159], [0, 0.103, 0.019, 0.159]], "562d32", 8 if near else 5)
	if near:
		for side in [-1.0, 1.0]:
			BroomMesh.sweep(b, [[side * 0.147, 0.132, 0, 0.029],
					[side * 0.166, 0.132, 0, 0.022]], "f2bb5f", 5)
	for i in b.p.size():
		b.p[i].z -= 0.622
	return BroomMesh.arrays(b)
