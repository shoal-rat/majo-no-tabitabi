extends "res://systems/world/atelier_mesh.gd"
## Stone underfoot on both the lee stair and the wide pass road.
## Each change of direction is one mitred cross-section shared by
## its neighbours. Seats and posts are separate from walkable treads.
const BED := Color("655d58")
const FOOT := Color("82858d")
const SUN := Color("d3bf99")
const SEA := Color("b9b3a5")
const RISER := 0.146
const JOINT := 0.022
const EDGE := 0.013
const BEDROCK := 7
const PAVING := 17

var _world
var _hill := false
var _width := 1.12
var _stone := SEA
var _rng := RandomNumberGenerator.new()
var _grit := RandomNumberGenerator.new()
var _faces := PackedVector3Array()
var _last := PackedVector3Array()


static func _tangent(line: PackedVector3Array, i: int) -> Vector3:
	return ((line[i + 1] - line[i]) * Vector3(1, 0, 1)).normalized()


static func _mitre(d: Vector3, n: Vector3) -> Vector3:
	var t := (d + n).normalized()
	return t.cross(U) / maxf(0.52, d.dot(t))


func _profile(p: Vector3, across: Vector3) -> PackedVector3Array:
	var center: float = _world.terrain_top_at(p.x, p.z)
	var row := PackedVector3Array()
	var n := 8 if _hill else 6
	# Seat a pair of broad slabs nearly level across the walking line.
	# Let a draining course on either side settle back into the bank.
	var probe := across * (_width * 0.39)
	var left: float = _world.height_at(p.x - probe.x, p.z - probe.z)
	var right: float = _world.height_at(p.x + probe.x, p.z + probe.z)
	var crown := maxf(maxf(left, right) - center, 0.0)
	var lip := across * _width
	var fall_l: float = center + crown - _world.height_at(p.x - lip.x, p.z - lip.z)
	var fall_r: float = center + crown - _world.height_at(p.x + lip.x, p.z + lip.z)
	for j in range(-1, n + 2):
		var step := (2.0 * clampi(j, 0, n) / n - 1.0) * _width
		if j < 0:
			step -= 0.173
		elif j > n:
			step += 0.173
		var v := p + across * step
		v.y = _world.terrain_top_at(v.x, v.z)
		# On a bank the outside rests on retaining stones. The inner
		# edge follows the living rock, avoiding a lip of bare terrain.
		var grade := absf(step) / _width
		var edge := clampf((grade - 0.25) / 0.75, 0.0, 1.0)
		var drop := clampf((fall_l if step < 0.0 else fall_r) - 0.048, 0.0, 0.75 * _width)
		v.y = maxf(v.y, center + crown - 0.041 * absf(step) - drop * edge) + 0.084
		row.append(v)
	return row


func _collision(a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
	_faces.append_array(PackedVector3Array([a, c, b, a, d, c]))


func _riser(front: PackedVector3Array, back: PackedVector3Array, n: int, wall: Color) -> void:
	var delta := front[0] - back[0]
	if absf(delta.y) < 0.0003:
		return
	for i in n:
		var a := front[i]
		var b := front[i + 1]
		var c := back[i + 1]
		var d := back[i]
		_collision(a, b, c, d)
		gradient(a, b, c, d, wall.darkened(0.153 if delta.y < 0.0 else 0.015),
			wall.darkened(0.015 if delta.y < 0.0 else 0.153), PAVING)


func _cheek(a: Vector3, b: Vector3, col: Color) -> void:
	# Sink only to just below the hillside, including the low outside
	# corners of the bend. Retain the same edge in the collision mesh.
	var c := Vector3(b.x, _world.height_at(b.x, b.z) - 0.26, b.z)
	var d := Vector3(a.x, _world.height_at(a.x, a.z) - 0.26, a.z)
	_collision(a, b, c, d)
	gradient(a, b, c, d, col.darkened(0.14), FOOT, BEDROCK)


## A coping stone is actually wide enough for a foot. Leave a dressed,
## solid bed where a few stones have worn down to the mortar.
func _verge(a: Vector3, b: Vector3, c: Vector3, d: Vector3, k: int) -> void:
	_collision(a, b, c, d)
	var tone := _stone.lerp(FOOT, _grit.randf_range(0.26, 0.93))
	gradient(a, b, c, d, tone.darkened(0.32), FOOT, BEDROCK)
	if k % 21 not in [5, 6] and _grit.randf() > 0.09:
		var chip := _grit.randf_range(0.038, 0.196)
		var lip := U * _grit.randf_range(0.022, 0.048)
		var x := a.lerp(b, 0.025) + lip
		var y := b.lerp(a, 0.034) + lip
		var m := c.lerp(d, chip) + lip * 0.773
		var n := d.lerp(c, 0.066) + lip * 0.921
		var out := (c + d - a - b).normalized() * 0.013
		n += out
		m += out
		var bit := U * 0.124
		gradient(x, y, m, n, tone.lightened(0.097), tone, PAVING)
		face(x, x - bit, y - bit, y, tone)
		face(y, y - bit, m - bit, m, tone.darkened(0.166), BEDROCK)
		face(m, m - bit, n - bit, n, tone.darkened(0.073), BEDROCK)
		face(n, n - bit, x - bit, x, tone.darkened(0.285), BEDROCK)
	if k % 21 == 5 or _grit.randf() < 0.08:
		var p := c.lerp(d, 0.51) + (c - b) * 0.41
		p.y = _world.height_at(p.x, p.z) - 0.027
		for i in 7:
			var s := radial(2.4 * i + k)
			var span := _grit.randf_range(0.095, 0.181)
			var tip := p + s * span + U * span
			var side := U.cross(s) * span * 0.23
			var h := p.lerp(tip, 0.53) + U * span * 0.38
			gradient(p, h - side, tip, h + side, MOSS, LEAF if _hill else LIME, GREEN)


func _paver(a: Vector3, b: Vector3, c: Vector3, d: Vector3, color: Color, l: bool, r: bool) -> void:
	_collision(a, b, c, d)
	# Opposing bevels leave a dark, shallow joint with no gap to the
	# void. The collision remains continuous across individual stones.
	var across := (b - a).normalized()
	var left := (d - a).normalized() * minf(JOINT, d.distance_to(a) * 0.082)
	var right := (c - b).normalized() * minf(JOINT, c.distance_to(b) * 0.082)
	var start := across * (_rng.randf_range(0.013, 0.025) if l else 0.0)
	var end := across * (_rng.randf_range(0.012, 0.023) if r else 0.0)
	var tl := a + start + left
	var tr := b - end + right
	var br := c - end - right
	var bl := d + start - left
	var gap := U * EDGE
	gradient(tl, tr, br, bl, color, color.darkened(0.047), PAVING)
	face(a - gap, b - gap, tr, tl, color.lightened(0.276))
	face(bl, br, c - gap, d - gap, color.darkened(0.37))
	if l:
		face(a - gap, tl, bl, d - gap, color.darkened(0.33))
	if r:
		face(tr, b - gap, c - gap, br, color.darkened(0.19))


func _tread(lo: PackedVector3Array, hi: PackedVector3Array, index: int) -> void:
	var n := lo.size() - 1
	var mid := n >> 1
	var delta := hi[mid] - lo[mid]
	var slope := absf(delta.y) / Vector2(delta.x, delta.z).length()
	# A boot landing on a steep ramp should never find a square curb
	# directly in front of it. Shorten the nosing above a 1:3 grade.
	var height := RISER * (1.0 - smoothstep(0.305, 0.482, slope))
	var gain := clampf(delta.y, -height, height)
	if absf(gain) < 0.034:
		gain = 0.0
	for i in n + 1:
		lo[i].y += maxf(gain, 0.0)
		hi[i].y -= minf(gain, 0.0)
	if _last.is_empty():
		var toe := lo.duplicate()
		for i in n + 1:
			toe[i].y = _world.height_at(toe[i].x, toe[i].z) - 0.29
		_riser(toe, lo, n, FOOT)
	else:
		_riser(_last, lo, n, _stone)
	_last = hi
	_cheek(lo[0], hi[0], _stone)
	_cheek(hi[n], lo[n], _stone)
	_verge(lo[1], hi[1], hi[0], lo[0], index)
	_verge(hi[n - 1], lo[n - 1], lo[n], hi[n], index + 10)
	var cut := 2 + (index % 2)
	if index % 8 == 3:
		cut = 2
	if _rng.randf() < 0.14:
		cut += 1
	var paint := BED
	for i in range(1, n - 1):
		var edge := i == 1 or i == cut or i == cut + 2
		if edge:
			paint = _stone.lerp(FOOT, _rng.randf_range(0.02, 0.39))
			paint = paint.lerp(SUN, _rng.randf() * 0.2)
		_paver(lo[i], lo[i + 1], hi[i + 1], hi[i], paint, edge, i == n - 2 or i + 1 == cut or i + 1 == cut + 2)


func _place(root: Node3D, step: int) -> void:
	var piece := MeshInstance3D.new()
	piece.name = ("Pass" if _hill else "Lee") + "Stair" + str(step)
	piece.mesh = build()
	piece.material_override = _world.details.material()
	piece.visibility_range_end = 286.0 if _hill else 218.0
	piece.visibility_range_end_margin = 19.0
	var shell := ConcavePolygonShape3D.new()
	shell.set_faces(_faces)
	var body := StaticBody3D.new()
	body.name = "StoneTreads"
	body.collision_mask = 0
	var hull := CollisionShape3D.new()
	hull.shape = shell
	body.add_child(hull)
	piece.add_child(body)
	root.add_child(piece)
	_p.clear()
	_n.clear()
	_uvs.clear()
	_colors.clear()
	_tri.clear()
	_faces.clear()


func lay(root: Node3D, world, path: PackedVector3Array, hill: bool) -> void:
	_world = world
	_hill = hill
	_rng.seed = 198 if hill else 823
	_grit.seed = 50231 if hill else 53113
	if hill:
		_stone = Color("c2b49e")
		_width = 1.57
	var start := 0
	for i in path.size() - 1:
		var d := _tangent(path, i)
		var prev := _tangent(path, i - 1) if i > 0 else d
		var next := _tangent(path, i + 1) if i < path.size() - 2 else d
		var first := _mitre(prev, d)
		var last := _mitre(d, next)
		var run := (path[i + 1] - path[i]).dot(d)
		var count := ceili(run / (0.54 if hill else 0.57))
		var low := _profile(path[i], first)
		for j in count:
			var s := run * (j + 1) / count
			if j < count - 1:
				s += 0.117 * sin(j * 0.531 + i * 0.377) + _rng.randf_range(-0.031, 0.031)
			var across := first.lerp(d.cross(U), smoothstep(0.0, 3.8, s))
			across = across.lerp(last, 1.0 - smoothstep(0.0, 3.8, run - s))
			var p := path[i + 1] if j == count - 1 else path[i] + d * s
			var high := _profile(p, across)
			_tread(low, high.duplicate(), start)
			low = high
			start += 1
		if i == path.size() - 2:
			var ground := _last.duplicate()
			for k in ground.size():
				ground[k].y = _world.height_at(ground[k].x, ground[k].z) - 0.29
			_riser(_last, ground, ground.size() - 1, FOOT)
		_place(root, i)
