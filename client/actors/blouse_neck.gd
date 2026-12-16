@tool
extends RefCounted
## The cropped shirt ended at y = 1.255, below the open neckline of the
## coat. Continue its actual top row to a folded stand around the neck.
## Keep a single surface and the original four influences at each seam.
const STEPS := 48
const PROFILE := [
	Vector3(0.080, 1.281, 0.068), Vector3(0.047, 1.302, 0.047),
	Vector3(0.045, 1.312, 0.045), Vector3(0.035, 1.310, 0.036),
]


static func close(a: Array) -> bool:
	var p: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var n: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
	var uv: PackedVector2Array = a[Mesh.ARRAY_TEX_UV]
	var b: PackedInt32Array = a[Mesh.ARRAY_BONES]
	var w: PackedFloat32Array = a[Mesh.ARRAY_WEIGHTS]
	var tri: PackedInt32Array = a[Mesh.ARRAY_INDEX]
	var tangents := PackedFloat32Array()
	if a[Mesh.ARRAY_TANGENT] != null:
		tangents = a[Mesh.ARRAY_TANGENT]
	if b.size() != p.size() * 4 or w.size() != b.size():
		return false
	var rim := PackedInt32Array()
	rim.resize(STEPS + 1)
	rim.fill(-1)
	for i in p.size():
		if absf(p[i].y - 1.255) < 0.0002 and uv[i].y > 0.999:
			rim[roundi(uv[i].x * STEPS)] = i
	if rim.has(-1):
		return false
	for j in PROFILE.size():
		var section: Vector3 = PROFILE[j]
		var first := p.size()
		for i in rim.size():
			var k := rim[i]
			var angle := TAU * float(i) / STEPS
			var side := Vector3(sin(angle), 0.0, cos(angle))
			var rise := 0.0 if j in [1, 2] else 0.57
			var up := side.lerp(Vector3.UP, rise).normalized()
			if j == 3:
				up = -side
			p.append(Vector3(section.x * side.x, section.y, -0.009 + section.z * side.z))
			uv.append(uv[k])
			n.append(up)
			for h in 4:
				b.append(b[4 * k + h])
				w.append(w[4 * k + h])
				if not tangents.is_empty():
					tangents.append(tangents[4 * k + h])
			if i > 0:
				var l := first + i - 1
				tri.append_array(PackedInt32Array([l, l + 1, rim[i - 1], l + 1, k, rim[i - 1]]))
		for i in rim.size():
			rim[i] = first + i
	a[Mesh.ARRAY_VERTEX] = p
	a[Mesh.ARRAY_NORMAL] = n
	a[Mesh.ARRAY_TEX_UV] = uv
	a[Mesh.ARRAY_BONES] = b
	a[Mesh.ARRAY_WEIGHTS] = w
	a[Mesh.ARRAY_INDEX] = tri
	if not tangents.is_empty():
		a[Mesh.ARRAY_TANGENT] = tangents
	return true
