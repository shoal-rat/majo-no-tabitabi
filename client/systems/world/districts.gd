extends "res://systems/world/terraces.gd"
## Town plan in local metres. draw, structure, collision and flight clearance
## are derived from the same frontages, parapets and crossings.
const Kit := preload("res://systems/world/townhouse.gd")
const U := Vector3.UP
const R := Vector3.RIGHT
const F := Vector3.BACK
const COLS := [Kit.TEAL, Kit.RED, Kit.SLATE, Kit.MOSS]
## What the houses are built of (facades.gd RECIPES): the timbered ones and the others.
const CRAFTS := {"East": [["frame_plaster", "frame_brick", "frame_stone"], ["burgher", "palazzo", "brick", "painted", "tower", "slate", "burgher", "lodge", "brick"]],
	"Home": [["frame_plaster", "frame_stone", "frame_plaster"], ["cottage", "mews", "cottage", "brick", "mews", "slate"]],
	"Vine": [["frame_stone", "frame_plaster"], ["mews", "lodge", "tower", "burgher"]], "Rose": [["frame_stone", "frame_plaster"], ["mews", "lodge", "tower", "burgher"]]}
var counts := {}
var counters: Array = []
var routes: Array = []
var landings := PackedVector3Array()
var _root: Node3D
var _minute := -1
var _mat: ShaderMaterial
var _body: StaticBody3D
var _base: Vector3
var _city: String
var _blocks: Dictionary = {}
var _meshes: Dictionary = {}
var _crowns: Dictionary = {}
var _batch: Kit
var _low := false
var _seed := 0
var _chimneys := PackedVector3Array()
var _smoke: ShaderMaterial
var _trim: RefCounted        # window_trim.gd: every window of the land keeps one clock
var _fronts: RefCounted      # its facades.gd: the City of Magic's house fronts and these ones
var _rows: Array = []        # every house built, as facades.gd reads it
var _busy := PackedVector3Array()    # what stands about: x, radius, z


func setup(w) -> void:
	Look.wall_brush(preload("res://render/ornament.gdshader"))
	if not active:
		return
	var start := Time.get_ticks_msec()
	_smoke = ShaderMaterial.new()
	_smoke.shader = preload("res://systems/life/ambient_smoke.gdshader")
	_root = Node3D.new()
	_root.name = "Districts"
	w.root.add_child(_root)
	_mat = w.details.material()
	_trim = w.trim
	_fronts = _trim.fronts
	_low = G.quality.get("name") == "low"
	_begin("East", CAPITAL, 30)
	_east()
	_finish()
	_begin("North", CAPITAL, 46)
	_north()
	_finish()
	_begin("West", CAPITAL, 30)
	_west()
	_finish()
	_begin("Home", HOME, 19)
	_home()
	_finish()
	_begin("Vine", CROWN, 47)
	_vine()
	_finish()
	_begin("Rose", CROWN, 39)
	_rose()
	_finish()
	w._lamps.register_districts(_root)
	_dress(w)
	chart.build()
	_meshes.clear()
	_crowns.clear()
	_body = null
	_batch = null
	print("[districts] ", counts, ", ", routes.size(), " routes in ", Time.get_ticks_msec() - start, " ms")


func _begin(label: String, centre: Vector2, y: float) -> void:
	_city = label
	counts[label] = 0
	_base = Vector3(centre.x, y, centre.y)
	_body = StaticBody3D.new()
	_body.name = label
	_body.position = _base
	_body.set_meta("surface", "stone")
	_batch = Kit.new()


func _finish() -> void:
	var solid := MeshInstance3D.new()
	var contacts := _batch.contact
	_batch.contact = PackedVector3Array()
	solid.mesh = _batch.build()
	solid.material_override = _mat
	solid.visibility_range_end = 1800
	_body.add_child(solid)
	for key: String in _blocks:
		var pieces: Array = _blocks[key]
		var near := key in ["tea", "bench", "lantern"] or key.begins_with("joinery") \
			or key.begins_with("stall") or key.begins_with("festival")
		var multi := MultiMesh.new()
		multi.transform_format = MultiMesh.TRANSFORM_3D
		multi.mesh = _meshes[key]
		multi.instance_count = pieces.size()
		var local: PackedVector3Array = multi.mesh.get_meta("contact", PackedVector3Array())
		for i in pieces.size():
			multi.set_instance_transform(i, pieces[i])
			if _crowns.has(key):
				_leaves(_crowns[key], pieces[i])
			if not local.is_empty():
				var xf: Transform3D = pieces[i]
				contacts.append_array(xf * local)
		var node := MultiMeshInstance3D.new()
		node.layers = preload("res://systems/world/room_portal.gd").GARDEN
		node.name = key
		node.multimesh = multi
		# The headless renderer discards MultiMesh transforms. Retain them only
		# there so the same contact probes can run without a graphics context.
		if DisplayServer.get_name() == "headless":
			node.set_meta("placements", pieces)
		node.material_override = _mat
		var hung: PackedVector3Array = multi.mesh.get_meta("lamps", PackedVector3Array())
		var sizes: PackedFloat32Array = multi.mesh.get_meta("lamp_sizes", PackedFloat32Array())
		if key == "lantern":
			hung = [Vector3(0, 3.02, 0)]
			sizes = [1.7]
		elif key.begins_with("joinery"):
			hung = [Vector3(-1.61, 2.20, 5.29)]
			sizes = [1.6]
		if not hung.is_empty():
			var lamps := PackedVector3Array()
			var each := PackedFloat32Array()
			for xf: Transform3D in pieces:
				lamps.append_array(xf * hung)
				each.append_array(sizes)
			node.set_meta("lanterns", lamps)
			node.set_meta("lamp_sizes", each)
		if near:
			node.visibility_range_end = (130 if _low else 226) + multi.get_aabb().size.length() * 0.37
			node.visibility_range_end_margin = 14
			node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		else:
			node.visibility_range_end = 1800
		_body.add_child(node)
	# One BVH for the district, separate from the primitive compound. Keep
	# doorways and arch openings hollow and accept underside approaches.
	if not contacts.is_empty():
		var detail := StaticBody3D.new()
		detail.name = "ArchitecturalContacts"
		detail.set_meta("surface", "stone")
		var shape := ConcavePolygonShape3D.new()
		shape.backface_collision = true
		shape.set_faces(contacts)
		detail.shape_owner_add_shape(detail.create_shape_owner(detail), shape)
		_body.add_child(detail)
	_add_smoke()
	_blocks.clear()
	# Build the compound before it enters Jolt's space.
	_root.add_child(_body)


func _instance(key: String, xf: Transform3D) -> void:
	if not _blocks.has(key):
		_blocks[key] = []
	_blocks[key].append(xf)
	var at := _base + xf.origin
	match key.rstrip("0123456789"):
		"lantern": _busy.append(Vector3(at.x, 0.6, at.z))
		"stall", "tree", "tea", "bench": _busy.append(Vector3(at.x, 2.4, at.z))
		"festival":
			for s: float in [-6.3, 6.3]:
				var pole := _base + xf * Vector3(s, 0, 0)
				_busy.append(Vector3(pole.x, 0.5, pole.z))


## Fronts for the walls of every house (facades.gd dress): what they are made of, how far each third of a wall looks before
## the next house, storey by storey, and on which side of the door there is room for things under the shop window.
func _dress(w) -> void:
	for h: Dictionary in _rows:
		var c := Vector2(h.p[0], h.p[1])
		var near := _rows.filter(func(o): return o != h and absf(o.p[0] - c.x) < 29.0 and absf(o.p[1] - c.y) < 29.0)
		var free := []
		for f in 4:
			var n := Vector2.from_angle(PI * 0.5 - h.yaw - f * PI * 0.5)
			var half: float = (h.a[1] if f % 2 == 0 else h.a[0]) * 0.5
			var third: Vector2 = Vector2(n.y, -n.x) * (h.a[0] if f % 2 == 0 else h.a[1]) / 3.0
			var row := ""
			for s in int(h.b[2]) + 1:
				var up: float = h.y + (1.8 if s == 0 else h.low + (s - 0.5) * h.tall)
				for part in [-1, 0, 1]:
					var gap := 12.0
					for o: Dictionary in near:
						if o.y + o.low + o.b[2] * o.tall > up:
							gap = minf(gap, _gap(c + n * half + third * part, n, o))
					row += _fronts.DIGITS[int(gap * 2.0)]
			free.append(row)
		h.free = free
		var ahead := Vector2.from_angle(PI * 0.5 - h.yaw)
		h.put = 0
		for bit in [1, 2]:
			var spot: Vector2 = c + ahead * (h.a[1] * 0.5 + 0.4) + Vector2(ahead.y, -ahead.x) * (h.a[0] * (0.333 if bit == 2 else -0.333))
			var clear: bool = _fronts.open_at(free[0], 0, -1 if bit == 1 else 1) > 3.0
			for q in _busy:
				clear = clear and Vector2(q.x, q.z).distance_to(spot) > q.y + 0.9
			for way in routes:                       # nobody's path to work leads through a stack of crates
				var path: PackedVector3Array = way.points
				for i in range(1, path.size()):
					var on := Geometry2D.get_closest_point_to_segment(spot, Vector2(path[i - 1].x, path[i - 1].z), Vector2(path[i].x, path[i].z))
					clear = clear and on.distance_to(spot) > 2.6
			h.put |= bit * int(clear)
	var fronts := Node3D.new()
	fronts.name = "DistrictFronts"
	w.root.add_child(fronts)
	_fronts.dress(fronts, _rows, _mat)
	_rows = []
	_busy.clear()


## Metres from a point along a way to a house, in plan; 12 where it is not met.
static func _gap(from: Vector2, way: Vector2, h: Dictionary) -> float:
	var d := from - Vector2(h.p[0], h.p[1])
	var f := Vector2.from_angle(PI * 0.5 - h.yaw)
	var r := Vector2(f.y, -f.x)
	var o := Vector2(d.dot(r), d.dot(f))
	var v := Vector2(way.dot(r), way.dot(f))
	var lo := 0.0
	var hi := 12.0
	for k in 2:
		var half: float = h.a[k] * 0.5
		if absf(v[k]) < 0.0001:
			if absf(o[k]) > half:
				return 12.0
			continue
		var a := (-half - o[k]) / v[k]
		var b := (half - o[k]) / v[k]
		lo = maxf(lo, minf(a, b))
		hi = minf(hi, maxf(a, b))
	return lo if lo <= hi else 12.0


func _solid(p: Vector3, b: Basis, shape: Shape3D) -> void:
	var id := _body.create_shape_owner(_body)
	_body.shape_owner_set_transform(id, Transform3D(b, p))
	_body.shape_owner_add_shape(id, shape)


func _box(p: Vector3, size: Vector3, b := Basis.IDENTITY) -> void:
	var box := BoxShape3D.new()
	box.size = size
	_solid(p, b, box)
	var ext := (b.x.abs() * size.x + b.y.abs() * size.y + b.z.abs() * size.z) * 0.5
	skyline(p + _base, Vector2(ext.x, ext.z), ext.y)


func _cylinder(p: Vector3, radius: float, h: float) -> void:
	var col := CylinderShape3D.new()
	col.radius = radius
	col.height = h
	_solid(p + U * h * 0.5, Basis.IDENTITY, col)
	skyline(p + _base, Vector2(radius, radius), h)


func _p(a: Vector2) -> Vector3:
	return Vector3(a.x, 0, a.y)


func _house(p: Vector3, yaw: float, style: int, sx: float, sz: float, sy: float) -> void:
	counts[_city] += 1
	var b := Basis(U, yaw)
	var xf := Transform3D(b.scaled_local(Vector3(sx, sy, sz)), p)
	var key := "shell%d" % style
	var detail := "joinery%d" % style
	if not _meshes.has(key):
		_meshes[key] = Kit.new().shell(style)
		_meshes[detail] = Kit.new().joinery(style)
	var storeys := floori(style / 6.0) + 1
	var low := Kit.SHOP * sy
	var wide := 10.0 * sx
	var trade: Array = CRAFTS.get(_city, CRAFTS.East)[int(not Kit.timbered(style))]
	_rows.append({"p": [_base.x + p.x, _base.z + p.z], "y": _base.y + p.y, "yaw": yaw, "j": 0.0, "low": low,
		"tall": (Kit.height(style) * sy - low) / storeys, "a": [wide, 9.0 * sz, 1, 6], "b": [wide, 9.0 * sz, storeys, clampi(roundi(wide / 2.1), 3, 6)],
		"roof": ["side" if Kit.timbered(style) else "hip", Kit.rise(style) * sy, (5.54 - Kit.hip(style)) * sx],
		"tim": int(Kit.timbered(style)), "as": trade[(counts[_city] * 7 + floori(counts[_city] / 3.0)) % trade.size()],
		"over": [[0.0, _fronts.FLOOR, (4.7 if style % 3 == 0 else 8.4) * sx]]})
	chart.roof(_base + p, xf.basis, Kit.ROOFS[style % 6])
	_instance(key, xf)
	_instance(detail, xf)
	paving(_base + p + b.z * 1.12, b, 5.5 * sx, 5.8 * sz)
	if counts[_city] % (6 if _low else 3) == 1:
		var outlet := Vector3(2.86 if style % 2 else -2.86, Kit.height(style) + Kit.rise(style) + 1.44, -1.67)
		_chimneys.append(xf * outlet)
	var h := Kit.height(style) * sy
	var tall := Kit.rise(style) * sy
	_box(p + U * (h - 0.42) * 0.5, Vector3(sx * 10, h + 0.42, sz * 9), b)
	var verts := PackedVector3Array()
	for s: int in [-1, 1]:
		for t: int in [-1, 1]:
			verts.append(Vector3(5.47 * s * sx, -0.13, t * 4.99 * sz))
		verts.append(Vector3((5.54 - Kit.hip(style)) * s * sx, tall + 0.085, 0))
	var slope := ConvexPolygonShape3D.new()
	slope.points = verts
	_solid(p + U * h, b, slope)
	skyline(p + _base, Vector2(7.8 * sx, 7.8 * sz), h + tall + 1.53)
	landings.append(p + _base + U * (h + tall))


## Direction of a frontage sets which way the shops open. Pitch and depth
## vary by block, not by a random number generator at load.
func _row(x: float, z: float, tx: float, tz: float, n: int, level := 1, depth := 1.0) -> void:
	var step := Vector3(tx - x, 0, tz - z) / n
	var f := step.normalized().cross(U)
	var angle := atan2(f.x, f.z)
	for i in n:
		_seed += 1
		var j := _seed
		var style := (j * 5 + floori(j / 4.0)) % 6
		if _city == "Home" and j % 3 == 0:
			style = 3
		if _city == "Rose" or _city == "Vine":
			style = [0, 3, 4, 5][j % 4]
		var tier := clampi(level + (1 if j % 7 == 1 else (-1 if j % 5 == 1 else 0)), 0, 2)
		var p := Vector3(x, 0, z) + step * (i + 0.5) + f * (sin(j * 4.3) * 0.63)
		_house(p, angle + sin(j * 7.77) * 0.032, style + tier * 6,
			step.length() * 0.086, depth * (0.97 + 0.058 * sin(j * 2.5)), 1.0 + 0.066 * cos(j * 3.9))


func _spire(x: float, z: float, k: int, sy := 1.0, sx := 1.0) -> void:
	var key := "spire%d" % k
	var p := Vector3(x, 0, z)
	if k == 2 or (k == 3 and sy > 1.0):
		_clocks(p, sy, sx)
	if not _meshes.has(key):
		_meshes[key] = Kit.new().spire(k)
	_instance(key, Transform3D(Basis.from_scale(Vector3(sx, sy, sx)), p))
	chart.disc(_base + p, 5.2 * sx, chart.WALL)
	chart.disc(_base + p, 3.49 * sx, Kit.TEAL if k in [1, 2] else Kit.GILT)
	paving(_base + p, Basis.IDENTITY, sx * 4.4, sx * 4.4)
	_cylinder(p - U * 4, 4.14 * sx, 16 * sy + 4)
	_cylinder(p + U * 15.4 * sy, 4.69 * sx, 0.6 * sy)
	_cylinder(p + U * 16 * sy, 1.98 * sx, 4.83 * sy)
	_cylinder(p + U * 20.62 * sy, 3.67 * sx, 0.21 * sy)
	skyline(p + _base, Vector2(4.9, 4.9) * sx, 32 * sy)


func _lamp(x: float, z: float, yaw := 0.0) -> void:
	if not _meshes.has("lantern"):
		_meshes.lantern = Kit.new().lantern()
	_instance("lantern", Transform3D(Basis(U, yaw), Vector3(x, 0, z)))


func _stall(x: float, z: float, yaw: float, k: int) -> void:
	var key := "stall%d" % k
	if not _meshes.has(key):
		_meshes[key] = Kit.new().stall(k)
	var p := Vector3(x, 0, z)
	counters.append({"city": _city, "p": _base + p + U * 0.05, "front": Basis(U, yaw).z, "open": k != 0})
	_instance(key, Transform3D(Basis(U, yaw), p))
	_box(p + U * 0.5, Vector3(3.93, 1, 1.49), Basis(U, yaw))


func _flags(x: float, z: float, yaw: float, span: float, k: int) -> void:
	var key := "festival%d" % k
	if not _meshes.has(key):
		_meshes[key] = Kit.new().festival(COLS[k])
	var b := Basis(U, yaw).scaled_local(Vector3(span / 12.6, 1, 1))
	_instance(key, Transform3D(b, Vector3(x, 0, z)))


func _route(path: Array, pairs: int, service := false) -> void:
	var points := PackedVector3Array()
	for p in path:
		points.append(_base + _p(p) + U * 0.062)
	routes.append({"city": _city, "points": points, "pairs": pairs, "service": service})


func _along(a: Vector3, b: Vector3) -> Basis:
	var v := (b - a).normalized()
	return Basis(v, U, v.cross(U))


func _lane(path: Array, w := 6.0) -> void:
	for i in range(1, path.size()):
		var a := _p(path[i - 1])
		var b := _p(path[i])
		var frame := _along(a, b)
		var span := a.distance_to(b)
		var c := (a + b) * 0.5
		chart.strip(_base + a, _base + b, w)
		paving(_base + c, frame, span * 0.5, w * 0.5 + 1.65)
		_batch.block(c, Vector3(span + 0.24, 0.082, w), Kit.PAVERS, frame, Kit.PAVE)
		for s: int in [-1, 1]:
			var edge := c + frame.z * s * w * 0.5
			_batch.block(edge, Vector3(span, 0.173, 0.37), Kit.STONE, frame, Kit.ASHLAR)
			_batch.block(edge - frame.z * s * 0.34, Vector3(span, 0.098, 0.26), Kit.DRAIN, frame, Kit.PAVE)


func _wall(path: Array, h: float, towers := true, k := 0) -> void:
	for i in path.size():
		var a := _p(path[i])
		if towers:
			_spire(a.x, a.z, k, (h + 1.58) / 16, 1.12 if k == 0 else 0.79)
		if i == 0:
			continue
		var b := _p(path[i - 1])
		var c := (a + b) * 0.5
		var frame := _along(a, b)
		var span := a.distance_to(b)
		chart.strip(_base + a, _base + b, 4.3, true)
		var size := Vector3(span + 0.8, h + 7, 4.3)
		var centre := c + U * (h - 7) * 0.5
		_batch.block(centre, size, Kit.STONE if k == 0 else Kit.RUBBLE, frame, Kit.ASHLAR)
		_box(centre, size, frame)
		var parapet := _batch.mark()
		_batch.block(c + U * (h - 1.34), Vector3(span, 0.55, 4.73), Kit.BASEMENT, frame)
		_batch.block(c + U * (h - 0.28), Vector3(span, 0.52, 4.72), Kit.CREAM, frame)
		var n := ceili(span / 3)
		for side: int in [-1, 1]:
			var p := c + U * (h + 0.27) + frame.z * side * 2.04
			_batch.block(p, Vector3(span, 0.55, 0.51), Kit.STONE, frame)
			for j in n:
				_batch.block(p + frame.x * span * ((j + 0.5) / n - 0.5) + U * 0.52, Vector3(1.45, 0.67, 0.53), Kit.CREAM, frame)
		for j in range(1, ceili(span / 12.0)):
			var p := a.lerp(b, float(j) / ceili(span / 12.0))
			_batch.block(p + U * (h - 10) * 0.5, Vector3(1.48, h + 8, 5.38), Kit.STONE, frame, Kit.ASHLAR)
		_batch.keep(parapet)


## The vault springs above a clear pedestrian path. Parapet and deck
## share the exact frame and endpoints of the two adjoining towers.
func _link(a: Vector3, b: Vector3, h: float, w: float, cut_a := 0.0, cut_b := 0.0) -> void:
	var basis := _along(a, b)
	var c := (a + b) * 0.5 + U * h
	var length := a.distance_to(b)
	chart.strip(_base + a, _base + b, w, true)
	var deck := Vector3(length + 0.32, 1.13, w)
	_batch.block(c - U * 0.565, deck, Kit.STONE, basis, Kit.ASHLAR)
	_box(c - U * 0.565, deck, basis)
	var vault := _batch.mark()
	for side: int in [-1, 1]:
		var p := c + basis.z * side * (w * 0.5 - 0.15)
		var rail := p + basis.x * (cut_a - cut_b) * 0.5
		var span := length - cut_a - cut_b
		_batch.block(rail + U * 0.39, Vector3(span, 0.78, 0.35), Kit.STONE, basis, Kit.ASHLAR)
		_batch.block(rail + U * 0.82, Vector3(span, 0.15, 0.44), Kit.CREAM, basis)
		_batch.block(p - U * 0.93, Vector3(length, 0.29, 0.53), Kit.BASEMENT, basis)
		for i in 20:
			var a0 := i * PI / 20
			var a1 := (i + 1) * PI / 20
			var q := p + basis.z * side * 0.21 - U * 5.2
			var s := q + basis.x * (length * 0.5 * cos(a0)) + U * 3.94 * sin(a0)
			var t := q + basis.x * (length * 0.5 * cos(a1)) + U * 3.94 * sin(a1)
			_batch.beam(s, t, 0.49, Kit.CREAM)
			_batch.face(s, t, t + U * (-1.02 - t.y + c.y), s + U * (-1.02 - s.y + c.y), Kit.STONE, Kit.ASHLAR)
	_batch.keep(vault)


func _court(x: float, z: float, radius: float, fountain: bool) -> void:
	var p := Vector3(x, 0, z)
	chart.disc(_base + p, radius, chart.PAVING)
	if fountain:
		chart.disc(_base + p, 2.34, Kit.WATER)
	paving(_base + p, Basis.IDENTITY, radius * 0.88, radius * 0.88)
	_batch.lathe(p, PackedVector2Array([Vector2(radius, 0.065), Vector2(0, 0.065)]), Kit.STONE, 32, Kit.PAVE)
	for i in 2:
		_batch.hoop(p + U * 0.055, radius - 0.48 - 0.42 * i, 0.087, Kit.BASEMENT, Basis.IDENTITY, 32)
	for i in 12:
		var d := _batch.radial(TAU * i / 12)
		var t := d.cross(U) * 0.57
		var q := p + U * 0.078 + d * radius * 0.64
		_batch.face(q - d * radius * 0.17, q - t, q + d * radius * 0.21, q + t, Kit.INLAY, Kit.PAVE)
	if not fountain:
		return
	_cylinder(p, 2.21, 0.64)
	_cylinder(p, 0.56, 3.05)
	var basin := _batch.mark()
	_batch.lathe(p, PackedVector2Array([Vector2(2.28, 0), Vector2(2.07, 0.47), Vector2(2.33, 0.64),
		Vector2(2.27, 0.79), Vector2(2, 0.79), Vector2(1.91, 0.56)]), Kit.CREAM, 16)
	_batch.lathe(p, PackedVector2Array([Vector2(2, 0.61), Vector2(0, 0.61)]), Kit.WATER, 16, Kit.SPRAY)
	_batch.lathe(p, PackedVector2Array([Vector2(0.62, 0.61), Vector2(0.28, 1.37), Vector2(1.12, 1.82),
		Vector2(1.24, 2.06), Vector2(0.19, 2.06), Vector2(0.15, 3)]), Kit.STONE)
	_batch.bead(p + U * 3.17, 0.36, 0.47, Kit.JADE, Kit.LAMP)
	_batch.keep(basin)
	for j in 3:
		_batch.hoop(p + U * 3.2, 0.79 + 0.1 * j, 0.034, Kit.GILT, Basis(U, j * 1.03) * Basis(R, PI * 0.29), 24)
	_batch.hoop(p + U * 0.7, 2.3, 0.063, Kit.GILT, Basis.IDENTITY, 16)
	for i in 16:
		var rot := Basis(U, TAU * (i + 0.5) / 16)
		var q := p + rot.z * 2.23 + U * 0.35
		_batch.block(q, Vector3(0.83, 0.36, 0.13), Kit.TEAL, rot)
		_batch.block(q + rot.z * 0.075, Vector3(0.21, 0.21, 0.041), Kit.SEAM, rot * Basis(F, PI / 4), Kit.BRASS)
	for i in 8:
		var d := _batch.radial(i * TAU / 8)
		for j in 8:
			var a := j / 8.0
			var b := (j + 1) / 8.0
			_batch.beam(p + d * (1.19 + a * 0.57) + U * (2.09 - 1.5 * a * a),
				p + d * (1.19 + b * 0.57) + U * (2.09 - 1.5 * b * b), 0.087, Kit.WATER, Kit.SPRAY)


# Keep each planter's small detail independent of the district's much larger
# AABB. Share the base transform, material and exterior visibility mask.
func _leaves(parts: Array, xf: Transform3D) -> void:
	var scale := xf.basis.x.length()
	for layer in [1, 2]:
		var node := MeshInstance3D.new()
		node.name = "Spray" if layer == 1 else "Blossom"
		node.layers = preload("res://systems/world/room_portal.gd").GARDEN
		node.mesh = parts[layer]
		node.material_override = _mat
		node.transform = xf
		var distance := (88.0 if _low else 144.0) if layer == 1 else (35.0 if _low else 64.0)
		node.visibility_range_end = distance * scale
		node.visibility_range_end_margin = distance * 0.09
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_body.add_child(node)


func _garden(x: float, z: float, s: float, k: int) -> void:
	var p := Vector3(x, 0, z)
	chart.disc(_base + p, 2.74 * s, chart.GREEN)
	var key := "tree%d" % k
	if not _meshes.has(key):
		_crowns[key] = preload("res://systems/world/planter_tree.gd").new().grow(k)
		_meshes[key] = _crowns[key][0]
	_instance(key, Transform3D(Basis(U, sin(x * z) * 3).scaled(Vector3.ONE * s), p))
	_cylinder(p, 1.38 * s, 0.53 * s)
	_cylinder(p, 0.35 * s, 4 * s)
	skyline(_base + p, Vector2(3, 3) * s, 8 * s)


func _east() -> void:
	# The inner curtain is left intact. Two public gates, one on the
	# approach viaduct and one on the orchard side.
	_wall([Vector2(217, -128), Vector2(266, -170), Vector2(322, -215), Vector2(400, -228),
		Vector2(478, -198), Vector2(521, -142), Vector2(538, -103)], 14.4)
	_wall([Vector2(545, -81), Vector2(550, -67), Vector2(528, -16), Vector2(460, 10), Vector2(377, 16)], 14.4)
	_wall([Vector2(355, 17), Vector2(292, 20), Vector2(205, 10)], 14.4)
	_link(Vector3(538, 0, -103), Vector3(545, 0, -81), 14.4, 4.4)
	_link(Vector3(355, 0, 17), Vector3(377, 0, 16), 14.4, 5.5)
	_batch.banner(Vector3(361, 13, 19.52), 2.25, 5.72, Kit.TEAL)
	_batch.banner(Vector3(371, 13, 19.05), 2.25, 5.72, Kit.TEAL)
	_approach()
	_route([Vector2(0, 49), Vector2(0, 12), Vector2(3, 7), Vector2(3, -5), Vector2(0, -19)], 6, true)
	_lane([Vector2(366, 20), Vector2(366, -184)], 9)
	_lane([Vector2(245, -92), Vector2(540, -92)], 8)
	_lane([Vector2(257, -48), Vector2(460, -48), Vector2(509, -66)], 5)
	_lane([Vector2(304, 9), Vector2(304, -132), Vector2(350, -182), Vector2(417, -181), Vector2(453, -146)], 6)
	_lane([Vector2(430, 2), Vector2(430, -143), Vector2(292, -143)], 5)
	_lane([Vector2(492, -40), Vector2(492, -128), Vector2(430, -143)], 5)
	_court(366, -92, 17.6, true)
	_court(304, -48, 9.7, false)
	_court(430, -143, 10.5, false)
	# Southern booksellers and cloth market. Long back gardens between
	# rows open onto the smaller lanes.
	_row(245, 1, 247, -39, 3)
	_row(291, 4, 293, -38, 3)
	_row(316, -38, 314, 5, 3)
	_row(351, 5, 353, -40, 4, 2)
	_row(379, -40, 380, 5, 4, 1)
	_row(418, 0, 417, -39, 3)
	_row(442, -39, 439, 0, 3, 0)
	_row(510, -20, 454, -2, 4, 0)
	_row(455, -36, 494, -44, 3)
	_row(250, -62, 292, -58, 3, 2)
	_row(290, -80, 243, -80, 4)
	_row(315, -59, 346, -63, 2)
	_row(341, -79, 315, -79, 2, 2)
	_row(387, -60, 419, -60, 3, 2)
	_row(419, -81, 391, -78, 2)
	_row(442, -60, 476, -60, 3)
	_row(481, -80, 441, -80, 3)
	_row(503, -80, 526, -80, 2, 0)
	# Upper wards turn with the wall and keep their own sloping lanes.
	_row(247, -104, 291, -104, 4)
	_row(292, -132, 264, -132, 2, 2)
	_row(317, -104, 341, -104, 2, 2)
	_row(352, -131, 352, -111, 2)
	_row(316, -113, 316, -133, 2)
	_row(392, -105, 419, -105, 2)
	_row(421, -132, 388, -132, 3, 2)
	_row(441, -104, 481, -104, 3, 2)
	_row(479, -122, 443, -131, 3)
	_row(501, -104, 524, -104, 2)
	_row(501, -134, 501, -114, 2, 0)
	_row(270, -156, 303, -156, 3, 1)
	_row(302, -175, 336, -204, 4, 1)
	_row(324, -149, 347, -174, 3)
	_row(326, -167, 313, -151, 2, 0)
	_hall(366, -201)
	_row(390, -166, 414, -166, 2, 1)
	_row(424, -205, 469, -188, 4, 2)
	_row(439, -176, 482, -145, 4, 0)
	_row(466, -179, 497, -143, 3, 2)
	_spire(366, -201, 1, 1.94, 2.1)
	_spire(377, -154, 0, 1.16, 1.03)
	_spire(354, -154, 0, 1.16, 1.03)
	_link(Vector3(354, 0, -154), Vector3(377, 0, -154), 18.56, 4.8)
	_spire(266, -21, 1, 1.45, 1.39)
	_spire(398, -20, 0, 1.22, 1.18)
	_spire(251, -127, 0, 1.14)
	_spire(466, -20, 1, 0.81)
	_spire(332, -125, 1, 1.22, 1.5)
	for side: int in [-1, 1]:
		for z: int in [-12, -39, -66, -115, -137]:
			_lamp(366 + side * 5.64, z)
		for z: int in [-69, -79, -105, -115]:
			_stall(366 + side * 10, z, -side * PI * 0.5, (z + 120) % 3)
		for z: int in [-19, -32]:
			_stall(366 + side * 5.58, z, -side * PI * 0.5, (3 - side) / 2)
		for x: int in [285, 314, 405, 456, 516]:
			_lamp(x, -92 + side * 5.16, PI * 0.5)
		for z: int in [-77, -107]:
			_garden(366 + side * 16, z, 1.34, 0 if side < 0 else 1)
	for z: int in [-8, -26, -38, -63, -122]:
		_flags(366, z, 0, 15.5, 0 if z % 3 == 0 else 1)
	for x: int in [268, 292, 330, 405, 461]:
		_flags(x, -92, PI * 0.5, 15.4, 2)
	for p: Vector2 in [Vector2(278, 0), Vector2(332, -22), Vector2(395, -37), Vector2(417, -149),
		Vector2(311, -167), Vector2(290, -116), Vector2(472, -69), Vector2(504, -53),
		Vector2(517, -58), Vector2(454, -26), Vector2(385, -196), Vector2(459, -160)]:
		_garden(p.x, p.y, 1.54, 1)
	_east_courts()
	_route([Vector2(366, 17), Vector2(366, -80), Vector2(361, -89), Vector2(361, -95),
		Vector2(366, -106), Vector2(366, -137)], 11)
	_route([Vector2(246, -92), Vector2(355, -92), Vector2(364, -97), Vector2(371, -97),
		Vector2(380, -92), Vector2(531, -92)], 10, true)
	_route([Vector2(304, 7), Vector2(304, -126), Vector2(304, -48), Vector2(430, -48),
		Vector2(430, -135), Vector2(430, -48), Vector2(430, 1)], 9)
	_route([Vector2(366, -184), Vector2(366, -114), Vector2(371, -95), Vector2(371, -86), Vector2(366, -66)], 5, true)
	_route([Vector2(348, -90), Vector2(362, -86), Vector2(373, -86), Vector2(385, -90)], 4)


func _approach() -> void:
	for i in range(1, APPROACH.size()):
		var a := _p(APPROACH[i - 1])
		var b := _p(APPROACH[i])
		var spans := ceili(a.distance_to(b) / 20)
		for j in spans:
			var s := a.lerp(b, float(j) / spans)
			var t := a.lerp(b, float(j + 1) / spans)
			# Stop the coping where the two road edges meet the 6 m circular landing.
			# A full rail across either bend blocks the footpath through the other.
			var cut_a := 4.7 if j == 0 and i > 1 else 0.0
			var cut_b := 4.7 if j == spans - 1 and i < APPROACH.size() - 1 else 0.0
			_link(s, t, 0.04, 7.8, cut_a, cut_b)
			_batch.block(t - U * 8, Vector3(2.4, 15.95, 7.84), Kit.STONE, _along(a, b), Kit.ASHLAR)
			_box(t - U * 8, Vector3(2.4, 15.95, 7.84), _along(a, b))
			if j % 2 == 0:
				for sign_: int in [-1, 1]:
					var p := t + _along(a, b).z * sign_ * 3.64 - _along(a, b).x * cut_b
					_lamp(p.x, p.z)
		if i < APPROACH.size() - 1:
			_batch.lathe(b, PackedVector2Array([Vector2(6, -15), Vector2(6, 0.06), Vector2(0, 0.06)]), Kit.STONE, 12, Kit.ASHLAR)
			_cylinder(b - U * 15, 6, 15.06)
	_route(APPROACH, 5, true)


func _north() -> void:
	_wall([Vector2(-137, -259), Vector2(-157, -284), Vector2(-110, -324), Vector2(-31, -334),
		Vector2(46, -345), Vector2(108, -313), Vector2(121, -259)], 10.9)
	_lane([Vector2(-124, -283), Vector2(98, -283)], 7.0)
	_lane([Vector2(6, -266), Vector2(6, -318)], 7.0)
	_court(6, -283, 11, false)
	_row(-128, -293, -78, -298, 4)
	_row(-112, -311, -42, -321, 5, 2)
	_row(-74, -296, -23, -294, 4, 2)
	_row(-22, -306, -22, -324, 2)
	_row(30, -327, 72, -315, 3, 2)
	_row(24, -297, 96, -294, 6)
	_row(99, -267, 27, -272, 6)
	_row(-9, -271, -121, -267, 9, 1)
	_spire(6, -327, 1, 2.16, 2.18)
	_hall(6, -327)
	_row(-137, -276, -138, -295, 2, 0, 0.81)
	_row(109, -278, 104, -300, 2, 0, 0.84)
	for x in [-108, -85, -48, -28, 39, 68, 92]:
		_garden(x, -258, 1.14, 0)
	for x in [-89, -41, 49, 73]:
		_seat(x, -278, PI)
		_garden(x + 4, -288, 0.86, 1)
	_spire(-34, -310, 0, 1.41)
	_spire(91, -309, 1, 1.35)
	for x: int in [-116, -68, -24, 28, 67, 94]:
		_lamp(x, -279)
		_flags(x, -283, PI * 0.5, 18.8, 2)
	_garden(-6, -291, 1.17, 0)
	_garden(19, -291, 1.38, 3)
	# Ramp onto the existing walk between two of the original turrets.
	_ramp(Vector3(6, 8, -242), Vector3(6, 0, -270), 6.1)
	_route([Vector2(-127, -283), Vector2(96, -283)], 5)
	_route([Vector2(6, -270), Vector2(6, -313)], 2, true)


func _ramp(a: Vector3, b: Vector3, w: float) -> void:
	chart.strip(_base + a, _base + b, w, true)
	var v := (b - a).normalized()
	var side := v.cross(U).normalized()
	var basis := Basis(v, side.cross(v), side)
	var length := a.distance_to(b)
	var p := (a + b) * 0.5 - basis.y * 0.28
	var size := Vector3(length + 0.22, 0.6, w)
	_batch.block(p, size, Kit.STONE, basis, Kit.PAVE)
	_box(p, size, basis)
	var edge := _batch.mark()
	for s: int in [-1, 1]:
		_batch.block(p + side * s * (w * 0.5 - 0.17) + U * 0.65, Vector3(length, 0.94, 0.34), Kit.STONE, basis, Kit.ASHLAR)
		_batch.block(p + side * s * (w * 0.5 - 0.17) + U * 1.16, Vector3(length, 0.12, 0.42), Kit.BASEMENT, basis)
	_batch.keep(edge)


func _west() -> void:
	_wall([Vector2(-222, -150), Vector2(-243, -152), Vector2(-268, -126),
		Vector2(-269, -49), Vector2(-244, -19)], 13.8)
	_link(Vector3(-244, 0, -19), Vector3(-219, 0, -24), 13.8, 4.13)
	_lane([Vector2(-247, -38), Vector2(-233, -30), Vector2(-231, -19), Vector2(-224, -5)], 4.4)
	_lane([Vector2(-247, -130), Vector2(-247, -38)], 5.0)
	_row(-258, -49, -258, -122, 6, 2, 0.91)
	_row(-236, -122, -236, -54, 6, 1, 0.82)
	_spire(-246, -135, 1, 1.32, 1.5)
	_garden(-237, -39, 1.18, 3)
	for z: int in [-61, -86, -111]:
		_flags(-247, z, 0, 15, 0)
		_lamp(-250, z)
	_route([Vector2(-247, -122), Vector2(-247, -44)], 3)


func _home() -> void:
	# Leave the family square, woods entrance and lighthouse approach free.
	_lane([Vector2(-64, 69), Vector2(9, 69), Vector2(76, 57), Vector2(109, 57)])
	_lane([Vector2(6, 34), Vector2(6, 114)])
	_lane([Vector2(76, 101), Vector2(76, -53)], 7.0)
	_lane([Vector2(33, 4), Vector2(106, 4)])
	_lane([Vector2(-47, -55), Vector2(74, -55)])
	_court(76, 57, 11.7, true)
	_court(6, 69, 9, false)
	_court(21, -55, 9, false)
	_row(-61, 57, -25, 52, 3, 0)
	_row(-21, 49, -4, 48, 2, 1, 0.9)
	_row(20, 51, 62, 43, 4, 0)
	_row(-9, 83, -63, 85, 5, 0)
	_row(-53, 99, -11, 106, 4, 1)
	_row(61, 73, 21, 80, 4, 1)
	_row(22, 106, 58, 105, 3, 0)
	_row(91, 93, 109, 73, 2)
	_row(88, 41, 88, 16, 2, 0)
	_row(101, 16, 102, 45, 2)
	_row(64, 39, 64, 14, 2)
	_row(48, 14, 48, 37, 2, 0)
	_row(64, -6, 64, -40, 3, 0)
	_row(48, -35, 48, -8, 2, 0)
	_row(88, -44, 88, -7, 3)
	_row(101, -9, 100, -41, 3, 0)
	_row(-43, -66, 7, -71, 4, 1)
	_row(28, -69, 54, -69, 2, 0)
	_row(32, -43, -35, -43, 6, 0, 0.91)
	_spire(21, -70, 2, 1.67, 1.38)
	_spire(6, 100, 2, 1.08, 1.17)
	_spire(106, 56, 3, 0.94, 0.97)
	for x: int in [-44, -15, 31, 57]:
		_lamp(x, 65 - maxf(x - 6, 0) * 0.177)
	for z: int in [-32, -17, 22, 36, 78]:
		_lamp(81, z)
		_flags(76, z, 0, 17.5, 1)
	for x: int in [-46, -33, 41, 56]:
		_stall(x, 75 - maxf(x - 6, 0) * 0.177, PI, 2)
	for p: Vector2 in [Vector2(-51, -51), Vector2(-12, -60), Vector2(61, -48), Vector2(94, -52),
		Vector2(43, -1), Vector2(56, 12), Vector2(-36, 49), Vector2(-62, 64),
		Vector2(-35, 97), Vector2(-18, 98), Vector2(30, 92), Vector2(53, 89),
		Vector2(59, 54), Vector2(70, 67), Vector2(84, 67), Vector2(95, 46)]:
		_garden(p.x, p.y, 1.19, 2 if p.x > 55 else 0)
	_row(-29, 117, 1, 117, 3, 0, 0.9)
	_row(44, 91, 23, 93, 2, 0)
	_row(94, 102, 69, 106, 2, 0)
	_row(-72, 72, -71, 56, 2, 0, 0.84)
	for x in [-50, -33, 36, 57]:
		_seat(x, 63 - maxf(x - 6, 0) * 0.18, 0, true)
	for p: Vector2 in [Vector2(70, -39), Vector2(93, 9), Vector2(42, 26), Vector2(104, 69),
		Vector2(94, 76), Vector2(46, 33), Vector2(-14, 37), Vector2(-58, 91), Vector2(16, 86),
		Vector2(-29, 109), Vector2(59, 99), Vector2(84, 84), Vector2(47, 67), Vector2(-34, -60)]:
		_garden(p.x, p.y, 1.15, 2 if p.y > 63 else 1)
	_route([Vector2(-62, 69), Vector2(6, 69), Vector2(62, 60), Vector2(71, 52), Vector2(81, 52), Vector2(91, 55)], 6, true)
	_route([Vector2(76, 95), Vector2(76, 67), Vector2(81, 57), Vector2(76, 46), Vector2(76, -53)], 6)
	_route([Vector2(-43, -55), Vector2(76, -55), Vector2(76, 4), Vector2(36, 4)], 5, true)
	_route([Vector2(6, 34), Vector2(6, 90)], 2)


func _vine() -> void:
	_gate_road(VINE_ROAD)
	_house(Vector3(115, 0, 75), -0.48, 6, 0.83, 0.74, 0.92)
	_garden(119, 73, 0.96, 2)
	_garden(69, 32, 1.12, 3)
	_garden(121, 8, 1.37, 2)
	_seat(95, 43, PI)
	_seat(82, 30, 0, true)
	_wall([Vector2(123, 75), Vector2(134, 35), Vector2(110, -9), Vector2(86, -6)], 6.1, false, 3)
	_spire(125, 72, 3, 0.91)
	_spire(109, -8, 3, 0.92)
	_lane([Vector2(71, -3), Vector2(89, 36), Vector2(89, 85)], 5)
	_lane([Vector2(54, 36), Vector2(128, 36)], 6)
	_court(89, 36, 9, false)
	_row(75, 26, 63, 5, 2, 1, 0.82)
	_row(85, 4, 96, 25, 2, 0)
	_row(113, 24, 104, 4, 2, 1)
	_row(75, 73, 78, 46, 2, 1)
	_row(101, 46, 101, 74, 3, 0)
	_row(116, 64, 116, 45, 2, 1)
	_spire(67, 60, 3, 1.1)
	_garden(67, 46, 1.29, 3)
	_garden(104, 33, 1.06, 2)
	_garden(83, 79, 1.32, 3)
	_flags(89, 61, 0, 17, 1)
	for x: int in [61, 84, 116]:
		_lamp(x, 32)
	_route([Vector2(71, 0), Vector2(89, 36), Vector2(89, 82)], 4)
	_route([Vector2(56, 36), Vector2(125, 36)], 3, true)


func _rose() -> void:
	_gate_road(ROSE_ROAD)
	_house(Vector3(-119, 0, 30), 1.3, 9, 0.96, 0.89, 1.14)
	_garden(-113, 21, 1.21, 2)
	_garden(-82, 16, 1.05, 3)
	_garden(-101, 78, 1.22, 3)
	_seat(-103, 50, PI, true)
	_seat(-86, 48, PI)
	_wall([Vector2(-96, 87), Vector2(-129, 72), Vector2(-131, 33), Vector2(-109, 4)], 5.9, false, 3)
	_lane([Vector2(-85, 0), Vector2(-96, 34), Vector2(-95, 82)], 5)
	_lane([Vector2(-125, 43), Vector2(-60, 43)], 6)
	_row(-74, 5, -83, 31, 2, 1)
	_row(-105, 31, -99, 11, 2, 0)
	_row(-108, 72, -108, 54, 2, 1)
	_row(-83, 53, -83, 73, 2, 1)
	_row(-69, 77, -69, 52, 2, 0)
	_spire(-120, 58, 3, 1.04)
	_spire(-68, 29, 3, 0.88)
	_court(-95, 43, 10, false)
	_garden(-110, 38, 1.19, 2)
	_garden(-68, 10, 1.06, 3)
	_garden(-83, 80, 1.12, 2)
	for x: int in [-117, -91, -75]:
		_lamp(x, 47)
	_flags(-95, 66, 0, 17, 1)
	_route([Vector2(-85, 0), Vector2(-96, 34), Vector2(-95, 81)], 4)
	_route([Vector2(-122, 43), Vector2(-62, 43)], 3, true)


func _seat(x: float, z: float, yaw: float, cafe := false) -> void:
	var key := "tea" if cafe else "bench"
	if not _meshes.has(key):
		_meshes[key] = Kit.new().tea() if cafe else Kit.new().bench()
	var p := Vector3(x, 0, z)
	var b := Basis(U, yaw)
	_instance(key, Transform3D(b, p))
	_box(p + U * 0.38, Vector3(2.58, 0.76, 1.22 if cafe else 0.62), b)
	paving(_base + p, b, 1.6, 1.37)


func _clocks(p: Vector3, sy: float, sx: float) -> void:
	if not _meshes.has("clock"):
		_meshes.clock = Kit.new().dial()
	for i in 4:
		var b := Basis(U, PI * i * 0.5)
		var q := p + U * 8.4 * sy + b.z * 4.39 * sx
		_instance("clock", Transform3D(b.scaled(Vector3.ONE * sx), q))


func _add_smoke() -> void:
	if _chimneys.is_empty():
		return
	var n := 3 if _low else 6
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE
	mm.mesh = quad
	mm.instance_count = _chimneys.size() * n
	for i in mm.instance_count:
		var p := _chimneys[i / n]
		mm.set_instance_transform(i, Transform3D(Basis.IDENTITY, p))
		mm.set_instance_custom_data(i, Color(float(i % n) / n + fposmod(p.x * 0.41, 1), 0, 0, 0))
	var node := MultiMeshInstance3D.new()
	node.multimesh = mm
	node.material_override = _smoke
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.extra_cull_margin = 9
	node.visibility_range_end = 430
	_body.add_child(node)
	_chimneys.clear()


func tick(sky) -> void:
	var hour: float = sky.hour()
	var minute := floori(hour * 60)
	_smoke.set_shader_parameter("u_time", sky.time)
	_smoke.set_shader_parameter("u_light", clampf(float(sky.weather.get("sunlight", 1.0)), 0.02, 1.0))
	if minute != _minute:
		_mat.set_shader_parameter("local_hour", hour)
		_trim.set_hour(hour)
		_minute = minute


## The reading hall joins the observatory to its two library wings.
func _hall(x: float, z: float) -> void:
	var p := Vector3(x, 0, z)
	for s: int in [-1, 1]:
		var wing := p + R * s * 13.6
		_house(wing, 0, 15, 1.11, 1.34, 1.21)
		var col := p + R * s * 7.1 + F * 11.5
		_spire(col.x, col.z, 0, 0.77, 0.68)
		var b := p + F * 13.85 + R * s * 3.05
		_batch.banner(b + U * 11.6, 1.27, 4.12, Kit.TEAL)
	_link(p + Vector3(-7.1, 0, 11.5), p + Vector3(7.1, 0, 11.5), 12.3, 3.69)
	_batch.hoop(p + Vector3(0, 10.38, 13.7), 1.12, 0.126, Kit.GILT, Basis(R, PI * 0.5))
	_batch.bead(p + Vector3(0, 10.38, 13.7), 0.54, 0.52, Kit.JADE, Kit.LAMP)


func _east_courts() -> void:
	# Shorter buildings behind the formal shop fronts. Irregular courts,
	# trees and outward-facing roof ridges break up the street grid.
	_house(Vector3(265, 0, -4), -0.16, 1, 1.24, 1.19, 1.02)
	_house(Vector3(274, 0, -35), 0.12, 6, 1.23, 0.93, 1.13)
	_house(Vector3(335, 0, -4), 0.19, 9, 1.37, 1.1, 1.06)
	_house(Vector3(330, 0, -36), PI - 0.22, 0, 1.11, 0.99, 1.11)
	_house(Vector3(395, 0, -4), 0.0, 2, 1.29, 0.97, 1.19)

	_house(Vector3(267, 0, -119), 2.4, 8, 1.13, 0.91, 0.91)

	_house(Vector3(519, 0, -55), -0.15, 13, 1.22, 1.11, 1.24)
	_house(Vector3(530, 0, -69), 1.01, 7, 0.83, 0.89, 1.21)
	_row(388, -204, 411, -200, 2, 1)
	_row(449, -149, 471, -135, 2, 1)
	_row(409, -156, 393, -156, 2, 0)
	_row(387, -123, 387, -112, 1, 0)
	for p: Vector2 in [Vector2(280, -27), Vector2(263, -39), Vector2(248, -43), Vector2(323, -11),
		Vector2(343, -35), Vector2(345, -31), Vector2(407, -33), Vector2(453, -7),
		Vector2(463, -29), Vector2(510, -41), Vector2(524, -38), Vector2(284, -138),
		Vector2(295, -140), Vector2(311, -106), Vector2(305, -154), Vector2(341, -161),
		Vector2(387, -141), Vector2(425, -164), Vector2(475, -109), Vector2(291, -65),
		Vector2(246, -72), Vector2(297, -11), Vector2(310, -14), Vector2(424, -7)]:
		_garden(p.x, p.y, 0.95 + 0.46 * sin(p.x), 0 if int(p.x) % 3 else 3)
	for s: int in [-1, 1]:
		for z in [-55, -61]:
			_seat(366 + s * 8.9, z, -s * PI * 0.5, true)
		for z in [-81, -101]:
			_seat(366 + s * 16, z, -s * PI * 0.5)
		for z in [-11, -40]:
			_seat(366 + s * 6.86, z, -s * PI * 0.5)
		for x in [278, 411, 458]:
			_seat(x, -92 + s * 6.86, PI if s > 0 else 0)
		_garden(366 + s * 8.38, -48 + s * 5.12, 0.89, 2)
		_garden(366 + s * 8.8, -34, 0.75, 0)


func _gate_road(path: Array) -> void:
	for i in range(1, path.size()):
		var a: Vector3 = path[i - 1]
		var b: Vector3 = path[i]
		_ramp(a, b, 5.6)
		var spans := ceili(a.distance_to(b) / 11)
		for j in spans:
			var q := a.lerp(b, float(j) / spans)
			_batch.lathe(q, PackedVector2Array([Vector2(1.76, -17), Vector2(1.56, -1.8),
				Vector2(2.65, -0.81), Vector2(2.65, -0.41)]), Kit.STONE, 10, Kit.ASHLAR)
			_cylinder(q - U * 16, 1.55, 15.61)
		if i < path.size() - 1:
			_batch.lathe(b, PackedVector2Array([Vector2(3.49, -14), Vector2(3.51, -0.54), Vector2(3.89, -0.18),
				Vector2(3.89, 0.05), Vector2(0, 0.05)]), Kit.STONE, 14, Kit.ASHLAR)
			_cylinder(b - U * 14, 3.87, 14.05)
			var post := b + F * 3.14
			_batch.block(post + U * 1.64, Vector3(0.26, 3.38, 0.26), Kit.DARK)
			_batch.lamp(post + U * 3.58, 1.67)
