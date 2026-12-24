extends RefCounted
## Dress the existing pane faces. Shared geometry in window-local metres, a MultiMesh for every square of a chunk: whole and
## with its shadow close by, its large bars alone from over the way. Above-ground fittings stay clear of the climbing layer.
const INDEX := "res://data/window_trim.json"
var shops := preload("res://systems/world/shopfront.gd").new()
var street := preload("res://systems/world/street.gd").new()
var fronts := preload("res://systems/world/facades.gd").new()
var afar := preload("res://systems/world/far_town.gd").new()
var rooms := preload("res://systems/world/window_rooms.gd").new()
# Outer gardens behind the nine buildings. The existing tree and hedge
# buffers provide the same foliage tint, wind, seasons and distant models.
const GARDEN := {
	"flora_broad2": [[2209,18,0.88], [2226,12,1.05], [2245,20,0.93], [2257,59,0.88],
		[2201,74,0.85], [2216,82,1.02], [2245,78,0.92]],
	"flora_broad3": [[2247,11,1.09], [2257,34,0.91], [2195,75,0.99], [2204,12,0.81]],
	"flora_bushBerry": [[2226,25,1.78], [2227.2,25.1,1.18], [2228.4,25.7,1.42],
		[2209,20,1.28], [2210.2,19,1.24], [2244,33.9,1.51], [2246,34.3,1.57], [2195.5,72.7,1.27]],
	"flora_bush3": [[2226,23,1.52], [2226,21.5,1.95], [2226,20,1.81], [2226,18.6,1.7],
		[2248,33.5,1.24], [2249,32.6,1.51], [2197,72.3,1.35], [2198.4,73.85,1.47],
		[2199.8,74.55,1.18], [2217.3,80.7,1.46], [2207.6,18.2,1.4]]
}
const HAND := 190.0         # metres from the middle of a chunk (128 to its edge) within which its houses are close
const HASTE := 5000         # microseconds of a frame for the chunks round the camera
const SIDE := 64.0          # metres of a square of the joinery round the windows
const ACROSS := 62.0        # metres off at which it leaves its small parts and its shadow away
const AWAY := 300.0         # and at which it goes
var _rows: Dictionary = {}
var _patterns := {}
var _joiner: Array[ArrayMesh] = []   # a window's joinery, whole and from over the way
var _material: Material
var _cart: ArrayMesh
var _doors: Array[ArrayMesh] = []
var _box := BoxMesh.new()
var _steps: Array[Array] = []        # what the chunks still get: [its node, a call that answers whether it is done]
var _verts: PackedVector3Array
var _normals: PackedVector3Array
var _indices: PackedInt32Array


func _init() -> void:
	if FileAccess.file_exists(INDEX):
		var rows = JSON.parse_string(FileAccess.get_file_as_string(INDEX))
		if rows is Dictionary:
			_rows = rows


func orchard(id: String, buf: PackedFloat32Array, height: Callable) -> void:
	for p in GARDEN.get(id, []):
		var a: float = p[0] * 12.83 + p[1] * 0.86
		var c: float = cos(a) * p[2]
		var s: float = sin(a) * p[2]
		var hue := 0.5 + 0.5 * sin(a * 1.9)
		var y: float = height.call(p[0], p[1])
		buf.append_array(PackedFloat32Array([c,0,s,p[0], 0,p[2],0,y - 0.11, -s,0,c,p[1],
			0.13 + 0.22 * hue, 0.36 + 0.14 * hue, 0.113, 0, 1,1,1,0]))


func _bar(st: SurfaceTool, at: Vector3, size: Vector3, col: Color, roll := 0.0) -> void:
	var basis := Basis(Vector3.BACK, roll)
	var color := col.srgb_to_linear()
	for i in _indices:
		st.set_normal(basis * _normals[i])
		st.set_color(color)
		st.add_vertex(at + basis * (_verts[i] * size))


## What is less than a dot from ACROSS stays out of the second mesh.
func _build(whole: bool) -> ArrayMesh:
	_box.size = Vector3.ONE
	var data := _box.get_mesh_arrays()
	_verts = data[Mesh.ARRAY_VERTEX]
	_normals = data[Mesh.ARRAY_NORMAL]
	_indices = data[Mesh.ARRAY_INDEX]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var stone := Color("efd6af")
	var wood := Color("643f38")
	var brass := Color("efad55")
	var teal := Color("347577")
	# Projecting stepped sill, two corbels and a drip strip. A quiet
	# keystone arch echoes the diamond in the travelling witch's brooch.
	_bar(st, Vector3(0, -0.544, 0.073), Vector3(1.19, 0.065, 0.25), stone)
	_bar(st, Vector3(0, 0.546, 0.094), Vector3(1.22, 0.064, 0.21), wood)
	_bar(st, Vector3(0, 0.582, 0.098), Vector3(1.28, 0.025, 0.24), stone)
	if whole:
		_bar(st, Vector3(0, -0.583, 0.072), Vector3(1.09, 0.025, 0.196), wood)
		_bar(st, Vector3(0, 0.539, 0.204), Vector3(1.16, 0.013, 0.015), brass)
	for side in [-1.0, 1.0]:
		var s: float = side
		_bar(st, Vector3(s * 0.42, -0.632, 0.052), Vector3(0.097, 0.107, 0.14), stone)
		_bar(st, Vector3(s * 0.535, 0, 0.046), Vector3(0.038, 1.02, 0.09), stone)
		_bar(st, Vector3(s * 0.245, 0.623, 0.083), Vector3(0.52, 0.036, 0.115), teal, -s * 0.22)
		if whole:
			_bar(st, Vector3(s * 0.42, -0.696, 0.048), Vector3(0.073, 0.028, 0.106), wood)
			_bar(st, Vector3(s * 0.405, 0.428, 0.068), Vector3(0.238, 0.024, 0.032), wood, -s * 0.67)
			_bar(st, Vector3(s * 0.53, 0.453, 0.093), Vector3(0.055, 0.057, 0.04), brass)
	_bar(st, Vector3(0, 0.578, 0.212), Vector3(0.116, 0.116, 0.053), brass, PI * 0.25)
	if whole:
		_bar(st, Vector3(0, 0.578, 0.246), Vector3(0.068, 0.068, 0.023), teal, PI * 0.25)
	st.index()
	return st.commit()


static func frame(a: Array) -> Transform3D:
	var rot := Basis(Vector3.UP, a[3]).scaled_local(Vector3(a[4], a[5], 1))
	return Transform3D(rot, Vector3(a[0], a[1], a[2]))


func set_hour(h: float) -> void:
	fronts.set_hour(h)
	rooms.set_hour(h)


## Each frame: the next thing the last chunks still get, and what the workers finished. The chunks that come up round the
## camera go first and get as much as fits into HASTE. all: everything now, for a camera at `at`.
func prepare(all := false, at := Vector3.INF) -> void:
	var late := Time.get_ticks_usec() + HASTE
	while not _steps.is_empty():
		var i := 0
		var near := false
		for k in _steps.size():
			if not is_instance_valid(_steps[k][0]) or _at_hand(_steps[k][0]):
				i = k
				near = true
				break
		if not is_instance_valid(_steps[i][0]) or _steps[i][1].call(all):
			_steps.remove_at(i)
		if not all and (not near or Time.get_ticks_usec() > late):
			break
	shops.prepare(all)
	fronts.parts.prepare(all, at)
	if G.camera:
		afar.follow(at if at.is_finite() else G.camera.global_position, all)


func _at_hand(node: Node3D) -> bool:
	if not G.camera or not node.is_inside_tree():
		return false
	var way: Vector3 = (node.global_position - G.camera.global_position).abs()
	return maxf(way.x, way.z) < HAND


## How many things the chunks in the world still wait for.
func pending() -> int:
	return _steps.size() + fronts.parts.pending()


## One thing for the chunk under node, in a frame of its own: a whole chunk of the City at once would hold a frame up.
func _then(node: Node3D, what: Callable) -> void:
	_steps.append([node, func(_all: bool) -> bool:
		what.call()
		return true])


## The outside of a room she can walk into (parts.json, category shell).
func shell(n: Node3D, row: Dictionary, relief: Material) -> void:
	_then(n, street.shell.bind(n, str(row.id), relief))
	for c in n.get_children():
		if c is Node3D and c.name == row.id:
			_fronts(c, {"key": row.id, "centre": [row.transform[9], row.transform[11]], "hash": row.tris}, relief)
			_then(c, rooms.attach.bind(c, str(row.id), row.tris))


## A house chunk that was just put up.
func attach(n: Node3D, chunk: Dictionary, factory: Callable, relief: Material = null) -> void:
	var key := str(chunk.get("key", ""))
	var local := n.get_node_or_null("chunk_" + key) as Node3D
	if not local or not factory.is_valid():
		return
	local.visible = not _at_hand(local)             # nobody shall see houses being dressed
	_fronts(local, chunk, relief)
	_then(local, afar.attach.bind(local, chunk))
	_then(local, rooms.attach.bind(local, key, chunk.get("hash")))
	_then(local, local.set_visible.bind(true))
	var row: Dictionary = _rows.get(key, {})
	if row.is_empty() or row.hash != chunk.get("hash"):
		return
	if row.has("shop_fronts"):
		_then(local, shops.attach.bind(local, row.shop_fronts, relief))
	if row.has("doors") and relief:
		_then(local, _hang_doors.bind(local, row.doors, relief))
	if row.panes.is_empty():
		return
	_then(local, _joinery.bind(local, row.panes, factory))
	if row.has("book_carts") and relief:
		_then(local, _books.bind(local, row.book_carts, relief))
	if G.quality.get("name") != "low":
		_then(local, _gardens.bind(local, row.panes, key))
		if relief:
			_then(local, street.attach.bind(local, key, row.panes, relief))


## The painted fronts take as many frames as they need.
func _fronts(local: Node3D, chunk: Dictionary, relief: Material) -> void:
	_steps.append([local, fronts.attach.bind(local, chunk, relief)])


func _hang_doors(local: Node3D, rows: Array, relief: Material) -> void:
	var entry := Node3D.new()
	entry.name = "DoorLeaves"
	local.add_child(entry)
	preload("res://systems/world/door_leaf.gd").new().attach(entry, rows, relief, _doors)


func _joinery(local: Node3D, panes: Array, factory: Callable) -> void:
	if _joiner.is_empty():
		_joiner = [_build(true), _build(false)]
		_material = factory.call({"type": "MeshToonMaterial", "name": "window_joinery", "vertexColors": true,
			"userData": {"surface": "wood"}})
	if _material == null:
		return
	var squares := {}
	for a: Array in panes:
		squares.get_or_add(Vector2i(floori(a[0] / SIDE), floori(a[2] / SIDE)), []).append(a)
	var n := 0
	for some: Array in squares.values():
		var box: AABB = frame(some[0]) * _joiner[0].get_aabb()
		for a: Array in some:
			box = box.merge(frame(a) * _joiner[0].get_aabb())
		var half := 0.5 * box.size.length()
		for far in 2:
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.use_colors = true
			mm.mesh = _joiner[far]
			mm.instance_count = some.size()
			for i in some.size():
				var a: Array = some[i]
				mm.set_instance_transform(i, frame(a))
				var tone := 0.5 + 0.5 * sin(float(a[0]) * 2.4 + float(a[2]) * 1.7)
				mm.set_instance_color(i, Color(0.81 + 0.19 * tone, 0.86 + 0.11 * tone, 1.0 - 0.22 * tone))
			var inst := MultiMeshInstance3D.new()
			inst.name = "%s_%d" % [["WindowTrim", "WindowTrimFar"][far], n]
			inst.multimesh = mm
			inst.material_override = _material
			inst.custom_aabb = box                  # both change places at one distance
			if far:
				inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				inst.visibility_range_begin = ACROSS + half
				inst.visibility_range_begin_margin = 10.0
			inst.visibility_range_end = [ACROSS, AWAY][far] + half
			inst.visibility_range_end_margin = 10.0
			inst.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
			local.add_child(inst)
		n += 1


## The painted blocks in the bake are 90 mm wide. Add hard covers
## around them, mount the wheels and keep the footpath in front open.
func _books(local: Node3D, rows: Array, relief: Material) -> void:
	if not _cart:
		_cart = preload("res://systems/world/book_cart.gd").new().parked()
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = _cart
	mm.instance_count = rows.size()
	var body := StaticBody3D.new()
	body.name = "ParkedCarts"
	body.collision_mask = 0
	body.set_meta("climb", false)
	var box := BoxShape3D.new()
	box.size = Vector3(0.998, 0.823, 0.584)
	for i in rows.size():
		var at: Array = rows[i]
		var xf := Transform3D(Basis(Vector3.UP, at[3]), Vector3(at[0], at[1], at[2]))
		mm.set_instance_transform(i, xf)
		var hit := CollisionShape3D.new()
		hit.shape = box
		hit.transform = xf.translated_local(Vector3(0, 0.411, 0.035))
		body.add_child(hit)
	var m := MultiMeshInstance3D.new()
	m.name = "Bindings"
	m.multimesh = mm
	m.material_override = relief
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	m.visibility_range_end = 40.0 + 0.5 * mm.get_aabb().size.length()
	m.add_child(body)
	local.add_child(m)


func _gardens(local: Node3D, panes: Array, key: String) -> void:
	var groups := [[], []]
	var floor_y := 50.0 if key == "5_11" else (19.0 if key == "18_10" else 30.0)
	for a in panes:
		var height: float = a[1] - floor_y
		if height < 1.12 or height > 12.5:
			continue
		var seed := 0.5 + 0.5 * sin(a[0] * 2.6 + a[1] * 0.89 + a[2] * 1.3)
		if seed < 0.32:
			groups[0].append(frame(a))
		elif seed > 0.79 and height < 2.45 and height + a[5] * 0.17 > 2.01:
			groups[1].append(frame(a))
	for k in 2:
		var count: int = groups[k].size()
		if not count:
			continue
		if not _patterns.has(k):
			var kit = preload("res://systems/world/atelier_mesh.gd").new()
			_patterns[k] = kit.window_piece(k == 1)
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = _patterns[k]
		mm.instance_count = count
		for i in count:
			mm.set_instance_transform(i, groups[k][i])
		var node := MultiMeshInstance3D.new()
		node.name = "StripedShades" if k else "WindowGardens"
		node.multimesh = mm
		node.material_override = _material
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.visibility_range_end = 96.0 + 0.5 * mm.get_aabb().size.length()
		node.visibility_range_end_margin = 14.0
		node.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
		local.add_child(node)
