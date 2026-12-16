@tool
extends RefCounted
## Both long capes have a sailor collar and two separate rows of piping.
## They used to cut through the coat at rest, and move with the spine
## instead of the shoulder when the wearer raised her hand.
##
## Cross sections in millimetres, from the front opening over one shoulder
## to the spine. The second control line passes through FOLD at half width.
const ANGLE := [0.36, 0.635, 0.848, 1.07, 1.28, 1.58, 1.91, 2.17, 2.45, 2.76, PI]
const FOLD := [
	Vector3(31, 1269, 87), Vector3(42, 1271, 89), Vector3(57, 1284, 85), Vector3(71, 1303, 70),
	Vector3(84, 1315, 39), Vector3(93, 1321, -2), Vector3(89, 1316, -42), Vector3(80, 1299, -64),
	Vector3(63, 1285, -87), Vector3(44, 1273, -99), Vector3(0, 1264, -108),
]
const EDGE := [
	Vector3(32, 1194, 122), Vector3(47, 1218, 119), Vector3(70, 1260, 105), Vector3(93, 1289, 88),
	Vector3(121, 1314, 55), Vector3(132, 1326, 6), Vector3(127, 1316, -46), Vector3(116, 1278, -79),
	Vector3(102, 1221, -111), Vector3(68, 1183, -128), Vector3(0, 1167, -136),
]
const JOINTS := [&"J_Bip_C_Spine", &"J_Bip_C_UpperChest", &"J_Bip_L_UpperArm", &"J_Bip_R_UpperArm"]


static func lay(part: MeshInstance3D, a: Array, piping: bool) -> bool:
	var skin := part.skin
	var sk := part.get_parent() as Skeleton3D
	if not sk or not skin:
		return false
	var pins := PackedInt32Array([-1, -1, -1, -1])
	for i in skin.get_bind_count():
		var name := skin.get_bind_name(i)
		if name == &"" and skin.get_bind_bone(i) >= 0:
			name = sk.get_bone_name(skin.get_bind_bone(i))
		var slot := JOINTS.find(name)
		if slot >= 0:
			pins[slot] = i
	if pins.has(-1):
		return false
	var p: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var uv: PackedVector2Array = a[Mesh.ARRAY_TEX_UV]
	var b: PackedInt32Array = a[Mesh.ARRAY_BONES]
	var w: PackedFloat32Array = a[Mesh.ARRAY_WEIGHTS]
	if b.size() != p.size() * 4 or w.size() != b.size():
		return false
	for i in p.size():
		var u := uv[i].x
		var v := _binding(p[i], u) if piping else 1.0 - uv[i].y
		if v < 0.0:
			continue
		var q := _cut(u, v)
		# Share the shoulder lift, tapering into the chest at the front
		# ends. Lower rows swing with the same fold as the bodice.
		var arm := clampf((absf(q.x) - 0.069) * 10.0, 0.0, 0.76)
		var lateral := maxf(0.0, absf(q.z) - 0.02)
		arm *= maxf(0.0, 1.0 - 172.0 * lateral * lateral) * 0.956
		var raised := arm > 0.0 and q.y >= 1.229
		var other := arm if raised else clampf((1.23 - q.y) / 0.11, 0.0, 1.0)
		var j := 4 * i
		b[j] = pins[1]
		b[j + 1] = pins[2 if q.x > 0.0 else 3] if raised else pins[0]
		w[j] = 1.0 - other
		w[j + 1] = other
		w[j + 2] = 0.0
		w[j + 3] = 0.0
		if piping:
			# Interpolate on the actual nine segments of the collar.
			var v0 := floorf(v * 9.0) / 9.0
			var lo := _cut(u, v0)
			var hi := _cut(u, v0 + 1.0 / 9.0)
			var across := _cut(minf(1.0, u + 0.002), v) - _cut(maxf(0.0, u - 0.002), v)
			q = lo.lerp(hi, (v - v0) * 9.0) + (hi - lo).cross(across).normalized() * 0.0025
		p[i] = q
	a[Mesh.ARRAY_VERTEX] = p
	a[Mesh.ARRAY_BONES] = b
	a[Mesh.ARRAY_WEIGHTS] = w
	return true


## The piping shares its material with cuffs, stars, skirt hem and cords.
## Identify just the four rings by the original circular chart and height.
static func _binding(p: Vector3, u: float) -> float:
	if p.y < 1.14 or absf(p.x) > 0.165:
		return -1.0
	var a := 0.36 + (TAU - 0.72) * u
	var s := sin(a)
	var c := cos(a)
	var fall := 0.067 + (0.094 if c > 0.0 else 0.045) * c * c
	for v: float in [0.82, 0.846, 0.95, 0.976]:
		var q := Vector3((0.0578 + 0.103 * v) * s, 1.29854 - v * fall, -0.008 + (0.0608 + 0.095 * v) * c)
		if p.distance_squared_to(q) < 0.000001:
			return v
	return -1.0


static func _cut(u: float, v: float) -> Vector3:
	var a := 0.36 + (TAU - 0.72) * minf(u, 1.0 - u)
	var hi := 1
	while hi < ANGLE.size() - 1 and ANGLE[hi] < a:
		hi += 1
	var t := inverse_lerp(ANGLE[hi - 1], ANGLE[hi], a)
	var base := Vector3(44.5 * sin(a), 1312.0, -15.0 + 51.0 * cos(a))
	var mid: Vector3 = FOLD[hi - 1].lerp(FOLD[hi], t)
	var hem: Vector3 = EDGE[hi - 1].lerp(EDGE[hi], t)
	var bend := 2.0 * mid - 0.5 * (base + hem)
	var p := base.lerp(bend, v).lerp(bend.lerp(hem, v), v)
	return Vector3(-p.x if u > 0.5 else p.x, p.y, p.z) * 0.001
