extends RefCounted
## Side saddle for the three instanced city riders. Their ankle length outer
## panels originally had two weights (hips and one thigh). Give each panel a
## fitted fold in the *same* four-weight skin. No second draw or runtime solver.
##
## On foot, three copies of the pelvis track sum to the original hip weight.
## In the air those three columns span a triangle in the side plane. Its
## barycentric coordinates place each point on the fitted arc. The fourth
## column keeps the existing thigh weight, reproduced exactly on foot.
const PARTS := ["blouse", "coat", "lining", "skirt", "edge", "metal", "sash"]
const PINS := [Vector3(-2.4, -1, 0), Vector3(2.4, -1, 0), Vector3(0, 2.6, 0)]
const ROOT := Vector3(0.0, 0.887, 0.0)
const SEATED := Vector3(0.0, 0.52, 0.024)
const TURN := [0.42, 1.30, 0.14, 0.08]
const PER := 5
# Bind height, distance across seat, height in saddle, turn of the cloth.
const ARC := [
	Vector4(0.96, 0.00, 0.594, 0.00), Vector4(0.90, 0.028, 0.551, 0.59),
	Vector4(0.82, 0.112, 0.505, 1.22), Vector4(0.750, 0.180, 0.496, 1.52),
	Vector4(0.606, 0.305, 0.490, 1.36), Vector4(0.50, 0.338, 0.465, 0.81),
	Vector4(0.40, 0.348, 0.396, 0.32), Vector4(0.25, 0.333, 0.260, 0.10),
	Vector4(0.15, 0.315, 0.164, -0.03), Vector4(0.05, 0.292, 0.084, -0.11),
]


static func _point(p: Vector3) -> Vector2:
	var a: Vector4 = ARC[0]
	for i in range(1, ARC.size()):
		var b: Vector4 = ARC[i]
		if p.y >= b.x:
			a = a.lerp(b, clampf(inverse_lerp(a.x, b.x, p.y), 0.0, 1.0))
			break
		a = b
	var roll := smoothstep(0.12, 0.66, p.y)
	var radius := (p.z + 0.014) * lerpf(0.62, 0.86, roll)
	var target := Vector2(a.y + cos(a.w) * radius, a.z + sin(a.w) * radius)
	# Raise the concave underside clear of the shaft. Keep a soft seam
	# where the long outer layer folds from lap to shin.
	var near := 1.0 - smoothstep(0.09, 0.20, target.x)
	target.y = lerpf(target.y, maxf(target.y, 0.425), near)
	return target


static func _seat(band: int) -> Transform3D:
	var basis := Basis(Vector3.BACK, TURN[band]) * Basis(Vector3.UP, PI * 0.5)
	basis.x *= [0.78, 0.89, 0.80, 0.49][band]
	return Transform3D(basis, SEATED - basis * ROOT)


static func bake(data: Dictionary, sk: Skeleton3D, weights: PackedFloat32Array) -> void:
	var hip := sk.find_bone("J_Bip_C_Hips")
	var spine := sk.find_bone("J_Bip_C_Spine")
	var left := sk.find_bone("J_Bip_L_UpperLeg")
	var right := sk.find_bone("J_Bip_R_UpperLeg")
	if mini(mini(hip, spine), mini(left, right)) < 0:
		return
	var old: int = data.n_bones
	var a: Array = data.arrays
	var p: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var uv: PackedVector2Array = a[Mesh.ARRAY_TEX_UV]
	var bi: PackedFloat32Array = a[Mesh.ARRAY_CUSTOM0]
	var bw: PackedFloat32Array = a[Mesh.ARRAY_CUSTOM1]
	var allowed := []
	for name in data.names:
		allowed.append(name.get_slice("_", 2) in PARTS)
	var seat := [_seat(0), _seat(1), _seat(2), _seat(3)]
	var short: bool = data.names.has("cloth_saya_skirt")
	for i in p.size():
		var o := i * 4
		if p[i].y >= 1.046 or bi[o] != hip or bw[o + 2] > 0.0:
			continue
		var face := int(uv[i].x) >> 4
		if not allowed[face]:
			continue
		var blouse: bool = data.names[face].ends_with("_blouse")
		if p[i].y >= 0.955 and not blouse:
			continue
		var leg := int(bi[o + 1])
		if bw[o + 1] > 0.0 and (leg != spine if blouse else leg != left and leg != right):
			continue
		var band := 0 if p[i].y > 0.865 else (1 if p[i].y > 0.49 else 2)
		var target := _point(p[i])
		if blouse:
			band = 3
			target = Vector2(p[i].z * 0.39, p[i].y - 0.355)
		elif short:
			# Give the knee-length panel a softer lip over both legs.
			var fold := (1.0 - smoothstep(0.76, 0.92, p[i].y)) * smoothstep(-0.11, 0.08, p[i].z)
			target.x += 0.166 * fold
			if data.names[face].ends_with("_skirt"):
				target.y -= 0.067 * fold
		var offset := old + band * PER
		var raw: Vector3 = seat[band] * p[i]
		var pelvis := bw[o]
		var shift := (target - Vector2(raw.x, raw.y)) / pelvis
		var top := inverse_lerp(PINS[0].y, PINS[2].y, shift.y)
		var end := 0.5 * (1.0 - top + shift.x / PINS[1].x)
		assert(minf(minf(top, end), 1.0 - top - end) >= 0.0)
		bi[o + 3] = offset + (3 if leg == left else 4)
		bw[o + 3] = bw[o + 1]
		bi[o] = offset
		bi[o + 1] = offset + 1
		bi[o + 2] = offset + 2
		bw[o] = pelvis * (1.0 - top - end)
		bw[o + 1] = pelvis * end
		bw[o + 2] = pelvis * top
	a[Mesh.ARRAY_CUSTOM0] = bi
	a[Mesh.ARRAY_CUSTOM1] = bw
	var src: PackedFloat32Array = data.matrices
	var count := old + PER * TURN.size()
	var out := PackedFloat32Array()
	out.resize(count * 12 * weights.size())
	for row in weights.size():
		var first := row * old * 12
		var at := row * count * 12
		for k in 12 * old:
			out[at + k] = src[first + k]
		at += old * 12
		for group in seat.size():
			var xf: Transform3D = seat[group]
			var source := spine if group == 3 else right
			for pin in PER:
				var o := first + 12 * (hip if pin < 3 else (left if pin == 3 else source))
				var origin: Vector3 = xf.origin + (PINS[pin] if pin < 3 else Vector3.ZERO)
				for d in 3:
					for c in 4:
						var seated: float = origin[d] if c == 3 else xf.basis[c][d]
						out[at] = lerpf(src[o], seated, weights[row])
						at += 1
						o += 1
	data.n_bones = count
	data.matrices = out


## A two-sided hem without switching off culling for the whole crowd.
## Reverse the exact same triangles after reduction at each distance so
## there can be no simplifying cracks between the facing and the outside.
static func line(ids: PackedInt32Array, levels: Array, p, n, col, uv, bi, bw) -> void:
	var mirror := {}
	for v in ids:
		mirror[v] = p.size()
		p.append(p[v])
		n.append(-n[v])
		col.append(col[v])
		uv.append(Vector2(uv[v].x, uv[v].y * 0.42))
		for k in range(v * 4, v * 4 + 4):
			bi.append(bi[k])
			bw.append(bw[k])
	for tris: PackedInt32Array in levels:
		var count := tris.size()
		for j in range(0, count, 3):
			if mirror.has(tris[j]) and mirror.has(tris[j + 1]) and mirror.has(tris[j + 2]):
				tris.append(mirror[tris[j]])
				tris.append(mirror[tris[j + 2]])
				tris.append(mirror[tris[j + 1]])
