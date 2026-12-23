extends "res://actors/costume_detail.gd"
## Raised binding stitched to the imported fabric. Work from the player's
## re-skinned mesh, after the coat has been hung on its spring chains.
const PEARL := Color("fff3db")
const PLUM := Color("944863")
const INDIGO := Color("473763")
const PETAL := Color("ff9ba5")
const TIDE := Color("50c3c0")
const IRIS := Color("aa98e3")
const ROSE := [Color("ecaec4"), Color("b4708f")]         # her pipings: the cord on top, where it meets the cloth
const SEAM := [Color("7d5673"), Color("4a3047")]         # a line of stitching in the plum cloth
const LINEN := [Color("fdf6ea"), Color("cdbbb4")]
const BRASS := [Color("e7a85c"), Color("8a5a45")]
static var _patterns := {}
var _sk: Skeleton3D
var _source_keys: Array = []
var _shifts: Array[PackedVector3Array] = []
var _turned: Array[PackedVector3Array] = []
var _key_names: Array[StringName] = []
var _slot := PackedInt32Array()
var _seams := 0
var _adj := {}
var _fabric_cache := {}


static func sew(sk: Skeleton3D, id: String) -> MeshInstance3D:
	if not sk or G.quality.get("name") == "low" or id not in ["char_elaina",
			"char_elaina_apprentice", "char_elaina_swim_a", "char_elaina_swim_b", "char_elaina_voile"]:
		return null
	var source := sk.get_node_or_null("akari_hair") as MeshInstance3D
	if not source or not source.skin:
		return null
	if not _patterns.has(id):
		var work = new()
		work._sk = sk
		work._skin = source.skin
		_patterns[id] = work._cut(id)
	if not _patterns[id]:
		return null
	return _attach(sk, source, _patterns[id])


static func _attach(sk: Skeleton3D, source: MeshInstance3D, pattern: ArrayMesh) -> MeshInstance3D:
	var part := MeshInstance3D.new()
	part.name = "GarmentRelief"
	part.mesh = pattern
	part.skin = source.skin
	part.skeleton = source.skeleton
	part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	part.visibility_range_end = 10.0 if G.quality.get("name") == "med" else 18.0
	part.visibility_range_end_margin = 1.0
	sk.add_child(part)
	return part


func _cut(id: String) -> ArrayMesh:
	if id == "char_elaina" or id == "char_elaina_apprentice":
		for side in [-1, 1]:
			_piping("elaina_ankle", 0, 1.0, 0.0022, ROSE, side)
		_piping("traveller_skirt", 1, 0.679, 0.0014, ROSE)
		_piping("traveller_skirt", 1, 0.640, 0.0007, SEAM)
		_piping("traveller_blouse", 0, 0.2397, 0.0009, LINEN)
		if id == "char_elaina":
			for side in [-1, 1]:
				_inner_cuff(side)
			_piping("traveller_satchel", 5, 0.4246, 0.0011, BRASS)
			_piping("traveller_satchel", 5, 0.5133, 0.0009, BRASS)
			for sleeve in [1, 5]:
				_piping("traveller_sleeves", sleeve, 0.565, 0.0024, ROSE)
				_piping("traveller_sleeves", sleeve, 0.865, 0.0014, ROSE)
			_piping("elaina_overcoat", 0, 0.0, 0.0044, ROSE)
			_piping("elaina_overcoat", 0, 0.143, 0.0009, SEAM)
		else:
			for side in [-1, 1]:
				_piping("apprentice_blouse", 0, 0.3333, 0.0009, LINEN, side)
				_piping("apprentice_blouse", 0, 0.6667, 0.0009, LINEN, side)
			_pin(PLUM, PETAL, ENAMEL, 0.74)
	elif id == "char_elaina_voile":
		_nightdress()
	elif id == "char_elaina_swim_a":
		_pin(Color("c33650"), Color("ffabb0"), TIDE, 1.04)
		_binding("akari_skirt", 0, 0.675, 0.005, PETAL, PLUM, 12)
		_binding("akari_skirt", 0, 0.547, 0.002, GOLD, PLUM, 0)
		var garland := _row(0.419)
		_scallop(garland, 12, 0.013, 0.0065, Color("dc7896"), PEARL)
		if garland.size() >= 25:
			for j in 12:
				var i: int = garland[roundi((j + 0.5) * (garland.size() - 1) / 12)]
				_motif(i, 0.014, 5, PETAL, GOLD, 0.016)
		for surface in [0, 2, 4]:
			if _fabric("akari_beach_shirt", surface):
				var hem := _edge(surface == 4)
				_festival(hem, surface == 4)
				_sew(hem, 0.008 if surface == 4 else 0.0045, PLUM, PETAL, 10 if surface == 4 else 6)
	else:
		_pin(INDIGO, IRIS, TIDE, 1.0)
		_evening_tide()
		_binding("akari_swim_waist", 0, 0.746, 0.003, PEARL, INDIGO, 14)
		_binding("akari_swim_waist", 1, 0.996, 0.0026, GOLD, IRIS, 0)
		if _fabric("akari_swim_waist", 1):
			_bow(_fastening(), INDIGO, IRIS, 0.057)
		if _use(_sk, "J_Bip_L_LowerArm"):
			var n := Vector3(0, 0.38, 0.93).normalized()
			_badge(Vector3(0.488, 1.232, 0.058), n, 0.025, TIDE)
	if _tri.is_empty():
		return null
	var mesh := ArrayMesh.new()
	var keys := []
	if _shifts.size():
		mesh.blend_shape_mode = Mesh.BLEND_SHAPE_MODE_NORMALIZED
		# Several patches share the same seat key. Keep the two original
		# cloak keys at their established animation indices.
		var names := _key_names.duplicate()
		const SEAT := preload("res://actors/garment_fit.gd").TUCK
		if names.has(SEAT):
			names.erase(SEAT)
			names.append(SEAT)
		for label in names:
			var k := _key_names.find(label)
			mesh.add_blend_shape(label)
			var shape := []
			shape.resize(Mesh.ARRAY_MAX)
			var pos := _pos.duplicate()
			var normal := _normal.duplicate()
			for i in _shifts[k].size():
				pos[i] += _shifts[k][i]
				if not _turned[k][i].is_zero_approx():
					normal[i] = _turned[k][i]
			shape[Mesh.ARRAY_VERTEX] = pos
			shape[Mesh.ARRAY_NORMAL] = normal
			keys.append(shape)
	_flush(mesh, "cloth_detail_silk", false, keys)
	mesh.set_meta("seams", _seams)
	return mesh


## A folded double bow with a narrow underside and curved tails. Each point
## inherits the weight set at the fastening, including the bag's sway.
func _bow(i: int, tint: Color, lining: Color, size: float) -> void:
	var n: Vector3 = _hair[Mesh.ARRAY_NORMAL][i]
	n = Vector3(n.x, 0.15, n.z).normalized()
	var r := Vector3.UP.cross(n).normalized()
	var u := n.cross(r)
	var p: Vector3 = _hair[Mesh.ARRAY_VERTEX][i] + n * (size * 0.30)
	for s: int in [-1, 1]:
		var edge := r * size * s
		for band in 2:
			var start := _pos.size()
			for j in 17:
				var t := j / 16.0
				var a := t * TAU
				var c := p + edge * (0.50 - 0.5 * cos(a)) + u * (0.20 + 0.25 * sin(a)) * size
				var w := size * (0.11 + 0.18 * sin(PI * t))
				var v := (n + u * sin(a) - r * cos(a) * s * 0.6).normalized()
				var col := tint if cos(a) > -0.7 else lining
				if band:
					c = p + edge * (0.52 * t + sin(3.9 * t) * 0.18) - u * (0.93 + 0.29 * s) * t * size
					w = size * (0.089 + 0.095 * t)
					v = n
					col = lining if j in [13, 14] else tint
				c += n * size * (0.26 * sin(a) if not band else 0.34 * t)
				var lateral := r if band else u
				_stitch(i, c - lateral * w, v - lateral * 0.36, col.darkened(0.23))
				_stitch(i, c + n * w * 0.29, v, col)
				_stitch(i, c + lateral * w * 0.84, v + lateral * 0.22, col.lightened(0.15))
				_stitch(i, c + lateral * w, v + lateral * 0.45, GOLD)
				if j:
					for k in 3:
						var b := start + (j - 1) * 4 + k
						_triangle(b, b + 1, b + 4)
						_triangle(b + 4, b + 1, b + 5)
	_floret(i, p + n * size * 0.25, size * 0.38, lining, GOLD)


func _floret(i: int, c: Vector3, size: float, col: Color, edge: Color) -> void:
	var n: Vector3 = _hair[Mesh.ARRAY_NORMAL][i]
	var right := Vector3.UP.cross(n).normalized()
	var up := n.cross(right)
	for petal in 5:
		var a := TAU * petal / 5 + 0.31
		var d := right * sin(a) + up * cos(a)
		var side := n.cross(d)
		var start := _pos.size()
		_stitch(i, c + n * size * 0.27, n, LIGHT)
		for j in 9:
			var t := j / 8.0
			var w := size * (0.012 + sin(PI * t)) * (0.32 + t * 0.31)
			var p := c + size * (d * t + n * (0.12 + 0.32 * t * t))
			_stitch(i, p - w * side, n - side, col)
			_stitch(i, p + w * n * 0.36, n, col.lightened(0.34))
			_stitch(i, p + w * side, n + side, edge)
			if j:
				for k in 2:
					var v := start + 1 + (j - 1) * 3 + k
					_triangle(v, v + 1, v + 3)
					_triangle(v + 1, v + 4, v + 3)
		_triangle(start, start + 4, start + 6)


func _fastening() -> int:
	# Place the bow on the front-left edge of the peplum in bind space.
	var p: PackedVector3Array = _hair[Mesh.ARRAY_VERTEX]
	var best := -INF
	var idx := 0
	for i in p.size():
		var dot := p[i].dot(Vector3(-0.60, 0.0, 0.80))
		if dot > best:
			best = dot
			idx = i
	return idx


## The same five-petal hair clasp appears in three colourways. Convex petals
## and two free ends give a silhouette even edge-on.
func _pin(base: Color, tip: Color, stone: Color, s: float) -> void:
	if not _use(_sk, "J_Bip_C_Head"):
		return
	var c := Vector3(-0.066, 1.449, 0.071)
	var n := Vector3(-0.76, 0.12, 0.66).normalized()
	var r := -Vector3.UP.cross(n).normalized()
	var u := r.cross(n)
	for j in 5:
		var a := TAU * j / 5 + 0.23
		var d := (u * cos(a) + r * sin(a)) * s
		var v := d.cross(n)
		var b := c + n * 0.006
		_lock(c, b + d * 0.013, b + d * 0.027 + v * 0.008, b + d * 0.039, 0.012, n, base, false)
		_lock(b, b + d * 0.014 + n * 0.004, b + d * 0.021 + v * 0.004, b + d * 0.033, 0.006, n, tip, false)
	for j in 2:
		var end := c + r * (0.025 + 0.021 * j) - u * (0.092 - j * 0.032)
		_lock(c, c + r * 0.035 - u * 0.024, end - r * 0.008, end, 0.0055, n, base, false)
		_jewel(end, n, 0.004, 0.008, LIGHT)
	_badge(c + n * 0.010, n, 0.014, stone)


func _fabric(label: String, surface: int) -> bool:
	var mi := _sk.get_node_or_null(label) as MeshInstance3D
	if not mi or not mi.mesh or mi.mesh.get_surface_count() <= surface:
		return false
	# A pattern often sews several rows on one panel. Retain its arrays
	# only for this cut, including the outward-facing normals below.
	var panel := [label, surface]
	if _fabric_cache.has(panel):
		_hair = _fabric_cache[panel][0]
		_source_keys = _fabric_cache[panel][1]
	else:
		_hair = mi.mesh.surface_get_arrays(surface)
		_source_keys = mi.mesh.surface_get_blend_shape_arrays(surface) if mi.mesh.get_blend_shape_count() else []
		_fabric_cache[panel] = [_hair, _source_keys]
		_orient(label)
	_slot.resize(_source_keys.size())
	for k in _source_keys.size():
		var key: StringName = mi.mesh.get_blend_shape_name(k)
		if not _key_names.has(key):
			_key_names.append(key)
			_shifts.append(PackedVector3Array())
			_turned.append(PackedVector3Array())
		_slot[k] = _key_names.find(key)
	return _hair[Mesh.ARRAY_BONES] != null and _hair[Mesh.ARRAY_BONES].size() == 4 * _hair[Mesh.ARRAY_VERTEX].size()


func _orient(label: String) -> void:
	# Mirrored cuffs and the satchel flap use inward normals. Find the
	# outward side of each closed section before offsetting the stitches.
	if label in ["traveller_sleeves", "traveller_satchel"]:
		var p: PackedVector3Array = _hair[Mesh.ARRAY_VERTEX]
		var normal: PackedVector3Array = _hair[Mesh.ARRAY_NORMAL]
		var center := Vector3.ZERO
		for point in p:
			center += point
		center /= p.size()
		var facing := 0.0
		for i in p.size():
			facing += normal[i].dot(p[i] - center)
		if facing < 0:
			for i in p.size():
				normal[i] = -normal[i]


func _binding(label: String, surface: int, v: float, width: float, edge: Color, shade: Color, repeats: int, side := 0) -> void:
	if not _fabric(label, surface):
		return
	_sew(_row(v, side), width, edge, shade, repeats)


## A plain round cord along a row of the cloth, `thick` in radius, as the painting has it: the lit colour on top, the darker where it
## meets the cloth.
func _piping(label: String, surface: int, v: float, thick: float, tint: Array, side := 0) -> void:
	if not _fabric(label, surface):
		return
	var row := _row(v, side)
	if row.size() < 5:
		return
	_seams += 1
	var pos: PackedVector3Array = _hair[Mesh.ARRAY_VERTEX]
	var normal: PackedVector3Array = _hair[Mesh.ARRAY_NORMAL]
	var last := row.size() - 1
	var shut := pos[row[0]].distance_squared_to(pos[row[last]]) < 1e-6
	var sign_up := _orientation(row)
	var start := _pos.size()
	for j in row.size():
		var i: int = row[j]
		var from := pos[row[last - 1 if shut and j == 0 else maxi(0, j - 1)]]
		var tangent := (pos[row[1 if shut and j == last else mini(last, j + 1)]] - from).normalized()
		var n := normal[i].slide(tangent).normalized()
		var across := n.cross(tangent) * sign_up
		for k in 5:
			var a := -0.25 + (PI + 0.5) * k / 4.0
			var d := across * cos(a) + n * sin(a)
			_stitch(i, pos[i] + d * thick, d, tint[1] if k in [0, 4] else (tint[0] as Color).lightened(0.10 if k == 2 else 0.0))
		if j:
			for k in 4:
				var b := start + (j - 1) * 5 + k
				_triangle(b, b + 1, b + 5)
				_triangle(b + 5, b + 1, b + 6)


func _row(v: float, side := 0) -> Array:
	var uv: PackedVector2Array = _hair[Mesh.ARRAY_TEX_UV]
	var p: PackedVector3Array = _hair[Mesh.ARRAY_VERTEX]
	var row := []
	for i in uv.size():
		if absf(uv[i].y - v) < 0.0015 and (side == 0 or p[i].x * side > 0):
			row.append(i)
	row.sort_custom(func(a, b): return uv[a].x < uv[b].x)
	return row


## The loose overshirt has no UV chart. Find its four corners and walk the
## outer half-edges between them. The importer may reorder any vertices.
func _edge(back: bool) -> Array:
	var tri: PackedInt32Array = _hair[Mesh.ARRAY_INDEX]
	var p: PackedVector3Array = _hair[Mesh.ARRAY_VERTEX]
	_adj.clear()
	var count := {}
	var visits := PackedInt32Array()
	visits.resize(p.size())
	for i in tri.size():
		var a := tri[i]
		var b := tri[i - 2 if i % 3 == 2 else i + 1]
		var key := Vector2i(mini(a, b), maxi(a, b))
		if not count.has(key):
			if not _adj.has(a):
				_adj[a] = []
			if not _adj.has(b):
				_adj[b] = []
			_adj[a].append(b)
			_adj[b].append(a)
		count[key] = count.get(key, 0) + 1
		visits[a] += 1
	var boundary := {}
	for pair in count:
		if count[pair] == 1:
			for a in [pair.x, pair.y]:
				if not boundary.has(a):
					boundary[a] = []
				boundary[a].append(pair.y if a == pair.x else pair.x)
	var best := []
	var score := -INF
	for a in boundary:
		if visits[a] > 2:
			continue
		for b in boundary[a]:
			var row := [a, b]
			var total := p[a] + p[b]
			while visits[row[-1]] > 2 and row.size() <= boundary.size():
				var adj: Array = boundary[row[-1]]
				if adj.size() != 2:
					return []
				var i: int = adj[1] if adj[0] == row[-2] else adj[0]
				row.append(i)
				total += p[i]
			var merit := (-total.y if back else absf(total.x)) / row.size()
			if merit > score:
				score = merit
				best = row
	return best


## Every vertex in a cross-section copies four real skin influences. The
## rider and wall shape deltas are also sampled before the strip is joined.
func _stitch(i: int, p: Vector3, n: Vector3, tint: Color) -> void:
	var j := _pos.size()
	_point(p, n, tint, Vector2.ZERO, i)
	for k in _source_keys.size():
		var anchor: Vector3 = _hair[Mesh.ARRAY_VERTEX][i]
		var moved: Vector3 = _source_keys[k][Mesh.ARRAY_VERTEX][i]
		var rest: Vector3 = _hair[Mesh.ARRAY_NORMAL][i]
		var bent: Vector3 = _source_keys[k][Mesh.ARRAY_NORMAL][i]
		var turn := Quaternion(rest.normalized(), bent.normalized())
		var slot := _slot[k]
		_shifts[slot].resize(j + 1)
		_turned[slot].resize(j + 1)
		_shifts[slot][j] = moved + turn * (p - anchor) - p
		_turned[slot][j] = (turn * _normal[j]).normalized()


func _sew(row: Array, width: float, edge: Color, shade: Color, repeats: int) -> void:
	if row.size() < maxi(5, 2 * repeats + 1):
		return
	_seams += 1
	var pos: PackedVector3Array = _hair[Mesh.ARRAY_VERTEX]
	var normal: PackedVector3Array = _hair[Mesh.ARRAY_NORMAL]
	var last := row.size() - 1
	var start := _pos.size()
	var stride := 5 if repeats else 3
	var sign_up := _orientation(row)
	for j in row.size():
		var i: int = row[j]
		var tangent := (pos[row[mini(last, j + 1)]] - pos[row[maxi(0, j - 1)]]).normalized()
		var n := normal[i].slide(tangent).normalized()
		var side := n.cross(tangent) * sign_up
		var t := float(j) / last
		var wave := 0.5 - 0.5 * cos(TAU * repeats * t)
		var p := pos[i] + n * (0.002 + 0.17 * width)
		_stitch(i, p - side * width * 0.66, n - side, shade.darkened(0.28))
		_stitch(i, p + n * width * 0.43, n, edge)
		if repeats:
			_stitch(i, p + side * width * 0.47 + n * width * 0.42, n, edge.lightened(0.32))
			_stitch(i, p + side * width * (1.0 + wave * 1.6), n, shade)
		_stitch(i, p + side * width * (1.42 + wave * 1.6), n + side, edge)
		if j > 0:
			for h in stride - 1:
				var a := start + (j - 1) * stride + h
				_triangle(a, a + 1, a + stride)
				_triangle(a + stride, a + 1, a + stride + 1)
	for j in repeats:
		var ix := roundi((j + 0.5) * last / repeats)
		var i: int = row[ix]
		var tangent := (pos[row[ix + 1]] - pos[row[ix - 1]]).normalized()
		var n := normal[i].slide(tangent).normalized()
		var up := n.cross(tangent) * sign_up
		var c := pos[i] + n * (0.003 + width * 0.36) + up * width * 3.27
		var knot := _pos.size()
		_stitch(i, c + n * width * 0.93, n, PEARL)
		for h in 8:
			var a := TAU * h / 8.0
			var d := up * cos(a) * 2.45 + tangent * sin(a) * 1.59
			_stitch(i, c + d * width * (1.0 if h % 2 == 0 else 0.29), n + d * 0.48, edge if h % 2 == 0 else GOLD)
		for h in 8:
			_triangle(knot, knot + 1 + h, knot + 1 + (h + 1) % 8)


## A peaked fold and a contrasting return. The rise is measured across
## the cloth, so the trim follows the changing tilt of a hanging cuff.
func _scallop(row: Array, count: int, rise: float, half: float, color: Color, lip: Color, offset := 0.0) -> void:
	if row.size() < 2 * count + 1:
		return
	var p: PackedVector3Array = _hair[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = _hair[Mesh.ARRAY_NORMAL]
	var last := row.size() - 1
	var sign_up := _orientation(row)
	for j in row.size():
		var i: int = row[j]
		var along := (p[row[mini(last, j + 1)]] - p[row[maxi(0, j - 1)]]).normalized()
		var n := normals[i].slide(along).normalized()
		var across := n.cross(along) * sign_up
		var wave := sin(PI * j * count / last)
		var center := p[i] + n * (0.003 + 0.14 * absf(rise)) + across * (offset + rise * wave * wave)
		var w := half * (0.65 + 0.35 * wave * wave)
		var b := _pos.size()
		_stitch(i, center - across * w, n - across, lip)
		_stitch(i, center - across * w * 0.47 + n * 0.0016, n, lip.lightened(0.35))
		_stitch(i, center + across * w * 0.76 + n * 0.001, n, color)
		_stitch(i, center + across * w, n + across, color.darkened(0.26))
		if j:
			for k in 3:
				_triangle(b + k - 4, b + k - 3, b + k)
				_triangle(b + k, b + k - 3, b + k + 1)


## Pick the winding once per row. Testing "up" independently at each vertex
## twisted the tape where a sleeve turned through vertical.
func _orientation(row: Array) -> float:
	var p: PackedVector3Array = _hair[Mesh.ARRAY_VERTEX]
	var middle: Vector3 = p[row[row.size() / 2]]
	var inward := Vector3.UP
	if absf(middle.x) > 0.35 and middle.y > 1.05:
		inward = Vector3.LEFT * signf(middle.x)
	var score := 0.0
	for j in range(1, row.size() - 1):
		var n: Vector3 = _hair[Mesh.ARRAY_NORMAL][row[j]]
		score += n.cross(p[row[j + 1]] - p[row[j - 1]]).dot(inward)
	return -1.0 if score < 0.0 else 1.0


## A faceted silk thread leaf. A fan of these forms a compass rose, a pair
## makes the sprig on the day dress. Keep each small setting on one anchor.
func _leaf(i: int, c: Vector3, n: Vector3, d: Vector3, w: float, color: Color) -> void:
	var side := n.cross(d).normalized()
	var mid := c + d * 0.49
	var b := _pos.size()
	_stitch(i, mid + n * w * 0.58, n, color.lightened(0.4))
	_stitch(i, c, n, color.darkened(0.18))
	_stitch(i, mid + side * w, n + side, color)
	_stitch(i, c + d, n, color.lightened(0.25))
	_stitch(i, mid - side * w, n - side, color.darkened(0.23))
	for k in 4:
		_triangle(b, b + 1 + k, b + 1 + (k + 1) % 4)


func _motif(i: int, radius: float, rays: int, color: Color, center: Color, height := 0.0) -> void:
	var n: Vector3 = _hair[Mesh.ARRAY_NORMAL][i]
	var right := Vector3.UP.cross(n).normalized()
	if right.is_zero_approx():
		right = Vector3.RIGHT
	var up := n.cross(right)
	var c: Vector3 = _hair[Mesh.ARRAY_VERTEX][i] + n * (0.005 + absf(height) * 0.10) + up * height
	for k in rays:
		var angle := TAU * k / rays
		var d := up * cos(angle) + right * sin(angle)
		_leaf(i, c, n, d * radius * (1.0 if k % 2 == 0 else 0.70), radius * 0.18, color)
	var tip := c + n * radius * 0.15
	_leaf(i, tip - up * radius * 0.29, n, up * radius * 0.58, radius * 0.23, center)


func _nightdress() -> void:
	# Two raised hems on the bias beside the printed welts. Exclude the
	# collar and bow which share materials but have separate UV islands.
	var lilac := Color("bd91bd")
	if _fabric("voile_pleats", 0):
		var shell: PackedVector3Array = _hair[Mesh.ARRAY_VERTEX]
		var skirt := func(i): return shell[i].y < 0.30
		_sew(_row(1.0 / 21.0).filter(skirt), 0.0025, PEARL, lilac, 28)
		_sew(_row(3.0 / 21.0).filter(skirt), 0.0016, PEARL, GOLD, 0)
	if _fabric("voile_ribbon", 0):
		var silk: PackedVector3Array = _hair[Mesh.ARRAY_VERTEX]
		var upper := func(i): return absf(silk[i].y - 1.091) < 0.0035 and silk[i].z < 0.103
		_sew(_row(0.75).filter(upper), 0.0016, PEARL, IRIS, 16)


## The bell is open down to the elbow: inside it the blouse's own linen sleeve, gathered into a plain cuff at the actual wrist.
func _inner_cuff(side: int) -> void:
	var hand := "J_Bip_L_Hand" if side > 0 else "J_Bip_R_Hand"
	var lower := "J_Bip_L_LowerArm" if side > 0 else "J_Bip_R_LowerArm"
	if _sk.find_bone(hand) < 0 or not _use(_sk, lower):
		return
	var end := _sk.get_bone_global_rest(_sk.find_bone(hand)).origin
	var fore := _sk.get_bone_global_rest(_sk.find_bone(lower)).origin
	var axis := (end - fore).normalized()
	var up := Vector3.UP.slide(axis).normalized()
	var forward := Vector3.BACK.slide(axis).normalized()
	const N := 28
	const RINGS := [
		[-0.150, 0.0350, 0.0000, 1.0], [-0.105, 0.0385, 0.0011, 0.7], [-0.066, 0.0400, 0.0017, 0.0], [-0.043, 0.0365, 0.0012, 0.3],
		[-0.037, 0.0320, 0.0003, 1.0], [-0.034, 0.0328, 0.0, 0.1], [-0.011, 0.0318, 0.0, 0.0], [-0.009, 0.0280, 0.0, 1.0]]
	for i in RINGS.size():
		var cut: Array = RINGS[i]
		var start := _pos.size()
		for j in N:
			var a := TAU  *  j / N
			var radial := up * cos(a) + forward * sin(a)
			var pleat := sin(9.0 * a + 0.35 * i)
			var radius := float(cut[1]) + float(cut[2]) * pleat
			var n := radial + axis  *  (0.75 if i >= 6 else 0.12)
			var tint: Color = LINEN[0].lerp(LINEN[1], minf(1.0, float(cut[3]) + (0.35 * (1.0 - pleat) if i in [1, 2, 3] else 0.0)))
			var at := end + axis * float(cut[0]) + radial * radius
			_point(at, n.normalized(), tint)
		if i:
			_bridge(start - N, N)


func _evening_tide() -> void:
	if _fabric("akari_swim_neckline", 0):
		_scallop(_row(0.246), 12, 0.008, 0.0048, IRIS, PEARL)
	if _fabric("akari_swim_neckline", 1):
		_scallop(_row(0.496), 12, 0.009, 0.006, Color("5f8cbb"), LIGHT)
	if _fabric("akari_swim_waist", 0):
		_scallop(_row(0.698), 14, 0.008, 0.005, INDIGO, Color("a3d8e6"))
	if _fabric("akari_swim_waist", 1):
		var top := _row(0.851)
		_scallop(top, 14, -0.009, 0.005, Color("7970b7"), PEARL)
		if top.size() >= 29:
			for j in 14:
				var i: int = top[roundi((j + 0.5) * (top.size() - 1) / 14)]
				_motif(i, 0.013, 4, LIGHT, TIDE, -0.009)


## Walk inward on the overshirt's regular grid. A flower fastened to a
## free hem vertex and shifted upward would float when the panel curled.
func _inset(hem: Array, steps: int) -> Array:
	var row := hem
	var used := {}
	for step in steps:
		var rim := {}
		for i in row:
			used[i] = true
		for i in row:
			for j in _adj[i]:
				if not used.has(j):
					rim[j] = true
		if rim.size() != row.size():
			return []
		var next := []
		var first := -1
		for i in _adj[row[0]]:
			if not rim.has(i):
				continue
			var count := 0
			for j in _adj[i]:
				if rim.has(j):
					count += 1
			if count == 1:
				first = i
				break
		while first >= 0 and rim.has(first):
			next.append(first)
			rim.erase(first)
			var previous := first
			first = -1
			for i in _adj[previous]:
				if rim.has(i):
					first = i
					break
		if not rim.is_empty():
			return []
		row = next
	return row


func _festival(hem: Array, back: bool) -> void:
	if hem.size() < 5:
		return
	var ridge := _inset(hem, 2)
	if not back:
		_scallop(ridge, 6, 0.008, 0.005, Color("c85474"), PEARL)
		if ridge.size() >= 16:
			for j in 6:
				var i: int = ridge[roundi((j + 0.5) * (ridge.size() - 1) / 6)]
				_motif(i, 0.012, 5, PETAL, LIGHT)
		return
	_scallop(hem, 10, 0.017, 0.005, Color("d36c8f"), PEARL, 0.021)
	_scallop(ridge, 5, 0.013, 0.0045, Color("83c6cb"), PEARL, 0.008)
	if ridge.size() < 60:
		return
	for ix in [17, 26, 38, 50, 59]:
		var i: int = ridge[ix]
		var n: Vector3 = _hair[Mesh.ARRAY_NORMAL][i]
		var right := Vector3.UP.cross(n).normalized()
		var up := n.cross(right)
		var c: Vector3 = _hair[Mesh.ARRAY_VERTEX][i] + n * 0.004
		var size := 0.023 if ix != 38 else 0.033
		for side in [-1, 1]:
			_leaf(i, c, n, size * (up * 1.12 + right * (1.36 * side)), size * 0.26, Color("57a8a1"))
		_floret(i, c, size, PETAL, PLUM)
		_leaf(i, c + n * (size * 0.32) - up * 0.007, n, up * 0.014, 0.007, LIGHT)
