@tool
extends RefCounted
## The long cut originally rotated from root to tip as one rigid head.
## Dress the curtain behind the mantle and let the two curls pass in
## front. Near the shoulder, the upper chest carries most of the weight.
enum Lock { CROWN, BACK, BANG, CURL, SIDE, OUTER }


static func fit(part: MeshInstance3D, a: Array) -> bool:
	var skin := part.skin
	var sk := part.get_parent() as Skeleton3D
	if not sk or not skin:
		return false
	var head := -1
	var chest := -1
	for i in skin.get_bind_count():
		var label := skin.get_bind_name(i)
		if label == &"" and skin.get_bind_bone(i) >= 0:
			label = sk.get_bone_name(skin.get_bind_bone(i))
		if label == &"J_Bip_C_Head":
			head = i
		elif label == &"J_Bip_C_UpperChest":
			chest = i
	var p: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var b: PackedInt32Array = a[Mesh.ARRAY_BONES]
	var w: PackedFloat32Array = a[Mesh.ARRAY_WEIGHTS]
	if mini(head, chest) < 0 or b.size() != p.size() * 4 or w.size() != b.size():
		return false
	var short := part.name.begins_with("saya_")
	var pinned := part.name.begins_with("exam_")
	var cuts := PackedByteArray() if short or pinned else _locks(p, a[Mesh.ARRAY_INDEX])
	for i in p.size():
		var q := p[i]
		# Ease the high roots into the opening, leaving the fringe, side
		# volume and the crown of the skull alone.
		if q.y > 1.473:
			var radial := Vector2(q.x, q.z + 0.013)
			var radius := radial.length()
			var target := minf(radius, 0.035 + 0.355 * radius)
			var root := radial.limit_length(lerpf(radius, target, smoothstep(1.473, 1.509, q.y)))
			q.x = root.x
			q.z = root.y - 0.013
			p[i] = q
		if q.y >= 1.487 or (not cuts.is_empty() and cuts[i] == Lock.CROWN):
			continue
		var carry := 1.0 - smoothstep(1.300, 1.416, q.y)
		var lower := 1.0 - smoothstep(1.140, 1.284, q.y)
		var weight := 0.95 * carry * (1.0 - 0.105 * lower)
		if pinned:
			var tip := (1.0 - smoothstep(-0.078, -0.033, q.z)) * (1.0 - smoothstep(1.320, 1.43, q.y))
			q.y += 0.017 * tip
			weight = tip * 0.26
		elif short:
			# Keep the plait, tie and glint on the same field as the bob.
			var tip := 1.0 - smoothstep(1.267, 1.406, q.y)
			var front := smoothstep(0.032, 0.066, q.z)
			q.y += 0.054 * tip * (1.0 - front * 0.52)
			q.z += 0.018 * tip * front
			weight = tip * 0.5
		elif cuts[i] == Lock.BACK:
			# Swing around the shoulder in polar coordinates. Interpolating
			# straight across the shoulder made a sharp kink below the ears.
			var bend := 1.0 - smoothstep(1.257, 1.487, q.y)
			var angle := atan2(q.x, -q.z - 0.012) * (1.0 - 0.482 * bend)
			var radius := Vector2(q.x, q.z + 0.012).length()
			var depth := radius - 0.10 - 0.055 * (1.0 - smoothstep(1.182, 1.398, q.y))
			var reach := lerpf(radius, 0.173 + 0.019 * lower + 0.84 * depth, bend)
			q.x = sin(angle) * reach
			q.z = -0.012 - cos(angle) * reach - 0.065 * bend * sin(angle) * sin(angle)
		elif cuts[i] == Lock.BANG:
			var tip := 1.0 - smoothstep(1.282, 1.417, q.y)
			q.y += 0.045 * tip
			q.z += 0.012 * tip
			weight = 0.95 * 0.55 * tip
		elif cuts[i] == Lock.SIDE or cuts[i] == Lock.OUTER:
			var turn := 1.0 - smoothstep(1.229, 1.436, q.y)
			var lift := 0.066 if cuts[i] == Lock.SIDE else 0.079
			q.x *= 1.0 - 0.32 * turn
			q.z += turn * (lift + 0.024 * sin((q.y - 1.103) * 11.0))
			q.y += 0.119 * (1.0 - smoothstep(1.083, 1.407, q.y))
		else:
			var turn := 1.0 - smoothstep(1.207, 1.425, q.y)
			q.z += turn * (0.040 + 0.016 * sin((q.y - 1.083) * 10.0))
			q.x *= 1.0 - 0.25 * turn
			q.y += 0.082 * (1.0 - smoothstep(1.11, 1.384, q.y))
		p[i] = q
		b[4 * i] = head
		b[4 * i + 1] = chest
		w[4 * i] = 1.0 - weight
		w[4 * i + 1] = weight
		w[4 * i + 2] = 0.0
		w[4 * i + 3] = 0.0
	a[Mesh.ARRAY_VERTEX] = p
	a[Mesh.ARRAY_BONES] = b
	a[Mesh.ARRAY_WEIGHTS] = w
	return true


## The glints and locks are separate sweeps, with distinct root and end
## heights. Identify connected sweeps without depending on import order.
static func _locks(p: PackedVector3Array, index: PackedInt32Array) -> PackedByteArray:
	var parent := preload("res://actors/cloth_islands.gd").labels(p.size(), index)
	var lo := PackedFloat32Array()
	var hi := PackedFloat32Array()
	var root_z := PackedFloat32Array()
	root_z.resize(p.size())
	lo.resize(p.size())
	hi.resize(p.size())
	lo.fill(INF)
	for i in parent.size():
		var root := parent[i]
		lo[root] = minf(lo[root], p[i].y)
		if hi[root] < p[i].y:
			hi[root] = p[i].y
			root_z[root] = p[i].z
	var result := PackedByteArray()
	result.resize(p.size())
	for i in p.size():
		var r := parent[i]
		if hi[r] > 1.518:
			result[i] = Lock.BACK if lo[r] < 1.330 else Lock.CROWN
			if lo[r] < 1.330 and root_z[r] > 0.015:
				result[i] = Lock.SIDE if root_z[r] > 0.025 else Lock.OUTER
		else:
			result[i] = Lock.CURL if lo[r] < 1.240 else Lock.BANG
	return result
