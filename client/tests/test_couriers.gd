extends RefCounted
## Check the actual package, including triangles from the simplified hem.
const Bodies := preload("res://systems/life/city_bodies.gd")

var atlas: PackedFloat32Array
var pos: PackedVector3Array
var uv: PackedVector2Array
var idx: PackedFloat32Array
var weights: PackedFloat32Array


func run(t) -> void:
	atlas = Bodies.People.unpack(Bodies.People.MOTION).to_float32_array()
	for i in Bodies.IDS.size():
		var b := Bodies.People.read(Bodies.IDS[i], i, Bodies.STATES)
		if b.is_empty() or b.rows * b.n_bones * 12 != atlas.size():
			t.fail("Missing motion for " + Bodies.IDS[i])
			continue
		for lod in 3:
			var a: Array = b.layers[lod]
			pos = a[Mesh.ARRAY_VERTEX]
			uv = a[Mesh.ARRAY_TEX_UV]
			idx = a[Mesh.ARRAY_CUSTOM0]
			weights = a[Mesh.ARRAY_CUSTOM1]
			_side(t, b, a[Mesh.ARRAY_INDEX], lod)
			if i >= 3:
				continue
			if lod == 0:
				_hands(t, b)
			_coat(t, b, a[Mesh.ARRAY_INDEX], lod)


func _at(v: int, row: int) -> Vector3:
	var p := pos[v]
	var q := -Broom.SEAT
	for i in 4:
		var k := 4 * v + i
		if weights[k] == 0.0:
			continue
		var o := 12 * (row + roundi(idx[k]))
		for d in 3:
			q[d] += weights[k] * (Vector3(atlas[o], atlas[o + 1], atlas[o + 2]).dot(p) + atlas[o + 3])
			o += 4
	return q


## Sample the actual reduced fingers and uploaded matrix layout. During a
## greeting the back hand stays on the branch and the front hand lifts away.
func _hands(t, b: Dictionary) -> void:
	var hand := PackedInt32Array()
	for v in pos.size():
		if roundi(uv[v].x) == Bodies.P_KEEP and absf(pos[v].x) > 0.51 and pos[v].y > 1.1:
			hand.append(v)
	var worst := 0.0
	var loose := 0.0
	var deepest := 1.0
	var shaft := preload("res://actors/ride_pose.gd").new()
	for clip in [Bodies.RIDE, Bodies.BOOST, Bodies.RWAVE]:
		for f in b.frames[clip]:
			var row: int = (b.row0[clip] + f) * b.n_bones
			var nearest := Vector2(1.0, 1.0)
			for v in hand:
				var p := pos[v]
				var q := _at(v, row)
				var side := 0 if p.x > 0 else 1
				if q.z * signf(p.x) < -0.07 and absf(q.z) < 0.44:
					nearest[side] = minf(nearest[side], q.distance_to(shaft._axis(q.z)))
			if clip == Bodies.RWAVE:
				loose = maxf(loose, nearest.y)
				nearest.y = nearest.x
			worst = maxf(worst, maxf(nearest.x, nearest.y))
			deepest = minf(deepest, minf(nearest.x, nearest.y))
	t.ok(worst < 0.024 and deepest > 0.009 and loose > 0.20,
		"%s holds stem in flight and through greeting, %.1f..%.1f mm from axis" % [b.id, deepest * 1000, worst * 1000])


## Track the centre line and its immediate neighbourhood in the plane
## perpendicular to the shaft. A wide triangle can cross it even when all
## three vertices are outside. Sample just the waist-to-hem panels.
func _coat(t, b: Dictionary, tris: PackedInt32Array, lod: int) -> void:
	var panel := PackedInt32Array()
	var used := {}
	var stick := -1
	for v in pos.size():
		if roundi(uv[v].x) == Bodies.P_BROOM:
			stick = roundi(idx[v * 4])
			break
	for j in range(0, tris.size(), 3):
		var i := tris[j]
		if roundi(uv[i].x) == Bodies.P_ROBE and minf(pos[i].y, minf(pos[tris[j + 1]].y, pos[tris[j + 2]].y)) < 0.94:
			for k in 3:
				panel.append(tris[j + k])
				used[tris[j + k]] = true
	if stick < 0 or panel.is_empty():
		t.fail("No broom or hem for " + b.id)
		return
	var cloth := PackedVector2Array()
	cloth.resize(pos.size())
	var worst := 1.0
	var active := 0
	for clip in [Bodies.RIDE, Bodies.BOOST, Bodies.RWAVE, Bodies.MOUNT, Bodies.DISMOUNT]:
		var count: int = b.frames[clip]
		for half in count * 2:
			var f := half / 2
			var next := (f + 1) % count if Bodies.STATES[clip][4] else mini(f + 1, count - 1)
			var row: int = (b.row0[clip] + f) * b.n_bones
			var to: int = (b.row0[clip] + next) * b.n_bones
			var mix := 0.5 if half % 2 == 1 else 0.0
			var scale := lerpf(atlas[12 * (row + stick)], atlas[12 * (to + stick)], mix)
			if scale < 0.001:
				continue
			active += 1
			for v in used:
				var p := _at(v, row)
				if mix > 0.0:
					# Half rows include the shader's full-strength hem flutter.
					p = p.lerp(_at(v, to), mix)
					var breeze := clampf((0.95 - pos[v].y) / 0.75, 0.0, 1.0)
					var phase: float = float(half) * 1.356 + pos[v].y * 9.0 + pos[v].x * 6.0
					p += Vector3(sin(phase) * 0.03, sin(phase * 1.37) * 0.018, 0.0) * breeze * breeze
				cloth[v] = Vector2(p.x, p.y)
			for j in range(0, panel.size(), 3):
				var a := cloth[panel[j]]
				var c := cloth[panel[j + 1]]
				var d := cloth[panel[j + 2]]
				var ac := a.cross(c)
				var cd := c.cross(d)
				var da := d.cross(a)
				if minf(ac, minf(cd, da)) > 0.0 or maxf(ac, maxf(cd, da)) < 0.0:
					worst = 0.0
					break
				var u := Geometry2D.get_closest_point_to_segment(Vector2.ZERO, a, c)
				var v := Geometry2D.get_closest_point_to_segment(Vector2.ZERO, c, d)
				var w := Geometry2D.get_closest_point_to_segment(Vector2.ZERO, d, a)
				worst = minf(worst, minf(u.length(), minf(v.length(), w.length())) / scale)
	var msg := "%s LOD%d, %d poses, minimum %.1f mm" % [b.id, lod, active, 1000 * worst]
	print("[hem] ", msg)
	t.ok(active > 2 * (b.frames[Bodies.RIDE] + b.frames[Bodies.BOOST] + b.frames[Bodies.RWAVE]) and worst > 0.028, msg)

## Stage the fitted, reduced fingers against the actual skirt triangles.
## Checking rest vertices alone misses a lining spanning half the torso.
func _side(t, b: Dictionary, tris: PackedInt32Array, lod: int) -> void:
	var hand := PackedInt32Array()
	var panel := PackedInt32Array()
	var used := {}
	for k in range(0, tris.size(), 3):
		var i := tris[k]
		var p := (pos[i] + pos[tris[k + 1]] + pos[tris[k + 2]]) / 3.0
		var part := roundi(uv[i].x)
		var skin := part == Bodies.P_KEEP and absf(p.x) > 0.5
		if not skin and (part != Bodies.P_ROBE or p.y >= 1.07 or p.y <= 0.05):
			continue
		for d in 3:
			var v := tris[k + d]
			if skin:
				hand.append(v)
			else:
				panel.append(v)
			used[v] = true
	var pose := PackedVector3Array()
	pose.resize(pos.size())
	var free := not hand.is_empty() and not panel.is_empty()
	for clip in [Bodies.IDLE, Bodies.WALK, Bodies.LOOKUP, Bodies.WAVE, Bodies.CARRY]:
		for phase in [0.18, 0.46, 0.72]:
			var row: int = (b.row0[clip] + int(phase * b.frames[clip])) * b.n_bones
			for v in used:
				pose[v] = _at(v, row)
			if _cuts_panel(pose, hand, panel):
				free = false
				break
	t.ok(free, "%s LOD%d fingers clear of skirt and lining" % [b.id, lod])


func _cuts_panel(q: PackedVector3Array, hand: PackedInt32Array, panel: PackedInt32Array) -> bool:
	if hand.is_empty():
		return true
	var box := AABB(q[hand[0]], Vector3.ZERO)
	for v in hand:
		box = box.expand(q[v])
	for j in range(0, panel.size(), 3):
		var a := q[panel[j]]
		var b := q[panel[j + 1]]
		var c := q[panel[j + 2]]
		var f := AABB(a, Vector3.ZERO).expand(b).expand(c)
		if not f.intersects(box):
			continue
		for k in range(0, hand.size(), 3):
			var x := q[hand[k]]
			var y := q[hand[k + 1]]
			var z := q[hand[k + 2]]
			if not f.intersects(AABB(x, Vector3.ZERO).expand(y).expand(z)):
				continue
			if _cross(x, y, z, a, b, c) or _cross(a, b, c, x, y, z):
				return true
	return false


func _cross(x: Vector3, y: Vector3, z: Vector3, a: Vector3, b: Vector3, c: Vector3) -> bool:
	return (Geometry3D.segment_intersects_triangle(x, y, a, b, c) != null
		or Geometry3D.segment_intersects_triangle(y, z, a, b, c) != null
		or Geometry3D.segment_intersects_triangle(z, x, a, b, c) != null)
