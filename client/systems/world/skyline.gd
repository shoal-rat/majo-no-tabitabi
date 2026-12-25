extends RefCounted
## The outer ring of forest is one MultiMesh per 256 m cell. Read only the
## tree blocks, applying the same tree fixes as the near pass. No grass,
## colliders or near scene instances are pulled into memory at this distance.
const SHADER := preload("res://render/skyline.gdshader")
const TreeKit := preload("res://systems/world/tree_kit.gd")
const SIDES := 6
const STRIDE := 20
var cells := {}
var queue: Array[String] = []
var _mesh: ArrayMesh
var _material: ShaderMaterial
var _outer := 0.0
var _inner := 0.0


## Not on phones, nor where no worker threads read the plots (the web): there the woods end with the grove.
func setup(reach: float, q: Dictionary) -> void:
	if reach < 450.0 or q.get("compact_world", false) or OS.has_feature("nothreads"):
		return
	_inner = reach
	_outer = reach * float({"low": 2.2, "med": 1.51}.get(q.get("name"), 1.82))
	_mesh = _crown([[0.60, 0.78, 1.0], [0.0, 1.0, 0.74]] if reach < 800.0 else [[0.0, 1.0, 0.77]])
	_material = ShaderMaterial.new()
	_material.shader = SHADER
	_material.set_shader_parameter("skyline", Vector2(_inner, _outer))


func drop(key: String) -> void:
	if cells.has(key):
		if cells[key]:
			cells[key].queue_free()
		cells.erase(key)
	queue.erase(key)


func consider(key: String, d: float) -> void:
	if _outer <= 0.0:
		return
	if d > _outer + 126.0 or d < _inner - 684.0:
		drop(key)
	elif d < _outer and d > _inner - 604.0 and not cells.has(key) and not queue.has(key):
		queue.append(key)


## rings: [height, radius, shade] from the crown's shoulder down to its belt. Two of them round it off where the hulls begin
## nearer than 800 m (30 triangles a tree instead of 18).
func _crown(rings: Array) -> ArrayMesh:
	# Two peaks over and under irregular belts. The shader reshapes the
	# peaks and shifts the belts down for conifers. The lower stem is tapered.
	var pos := PackedVector3Array([Vector3(0.14, 1.0, -0.08), Vector3(-0.07, -0.82, 0.04)])
	var norms := PackedVector3Array([Vector3.UP, Vector3.DOWN])
	var uv := PackedVector2Array([Vector2(2, 1.14), Vector2(2, 0.42)])
	var ids := PackedInt32Array()
	for r in rings.size():
		for i in SIDES:
			var a := (i + 0.5 * r) * TAU / SIDES
			var d := Vector3(cos(a), 0.0, sin(a))
			pos.append(d * (float(rings[r][1]) * (0.98 + 0.13 * sin(i * 3.73))) + Vector3.UP * (float(rings[r][0]) + 0.24 * float(rings[r][1]) * sin(2.42 * i) * (1.0 if rings.size() == 1 else 0.5)))
			norms.append((d + Vector3.UP * (0.28 + float(rings[r][0]))).normalized())
			uv.append(Vector2(2, float(rings[r][2]) + 0.13 * cos(2.73 * i)))
			var j := 2 + r * SIDES + i
			var k := 2 + r * SIDES + (i + 1) % SIDES
			if r == 0:
				ids.append_array(PackedInt32Array([0, j, k]))
			else:
				ids.append_array(PackedInt32Array([j - SIDES, j, k - SIDES, k - SIDES, j, k]))
			if r == rings.size() - 1:
				ids.append_array(PackedInt32Array([1, k, j]))
	var foot := pos.size()
	for i in 3:
		var d := Vector3(cos(i * TAU / 3), 0, sin(i * TAU / 3))
		for y in [0.0, 1.0]:
			pos.append(d * (0.25 - 0.10 * y) + Vector3.UP * y)
			norms.append(d)
			uv.append(Vector2(0, 0.82))
		var j := foot + i * 2
		var k := foot + ((i + 1) % 3) * 2
		ids.append_array(PackedInt32Array([j, k, k + 1, j, k + 1, j + 1]))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = pos
	arrays[Mesh.ARRAY_NORMAL] = norms
	arrays[Mesh.ARRAY_TEX_UV] = uv
	arrays[Mesh.ARRAY_INDEX] = ids
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	# Account for the shader-driven envelope during frustum culling.
	mesh.custom_aabb = AABB(Vector3(-8, -1, -8), Vector3(16, 26, 16))
	return mesh


## A chunk's far crowns as instance rows, on any thread (systems/world/plots.gd).
func pack(world, key: String, row: Dictionary, path: String) -> PackedFloat32Array:
	var packed := PackedFloat32Array()
	var data := FileAccess.open(path, FileAccess.READ)
	if not data:
		return packed
	for batch in row.blocks:
		var proto: Dictionary = world._protos.get(str(batch.proto), {})
		if batch.stride != STRIDE or proto.get("kind") != "flora" or not proto.has("crown") or proto.has("source"):
			continue
		var def = proto.get("def")
		if not (def is Dictionary) or def.get("kind") != "tree" or not def.get("far") in ["cone", "blob"] or proto.id == "flora_ancient":
			continue
		data.seek(int(batch.offset))
		var buf := data.get_buffer(int(batch.count) * STRIDE * 4).to_float32_array()
		buf = world.fix_block(key, str(batch.proto), buf, STRIDE)
		var c: Dictionary = proto.crown
		var species := TreeKit.species_of(proto.id)
		if TreeKit.has(species):   # the crown the near passes draw
			var body := TreeKit.row(species)
			c = {"rx": body.R[0], "ry": body.R[1], "rz": body.R[2], "cy": body.C[1]}
		var cy: float = -c.cy if def.far == "cone" else c.cy
		for i in range(0, buf.size(), STRIDE):
			var tint := TreeKit.leaf(species, buf[i + 3], buf[i + 11], Vector3(buf[i + 12], buf[i + 13], buf[i + 14]))
			buf[i + 12] = tint.x
			buf[i + 13] = tint.y
			buf[i + 14] = tint.z
			buf[i + 16] = c.rx
			buf[i + 17] = c.ry
			buf[i + 18] = c.rz
			buf[i + 19] = cy
		packed.append_array(buf)
	return packed


func hang(world, key: String, packed: PackedFloat32Array) -> void:
	cells[key] = null
	if packed.is_empty():
		return
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.use_custom_data = true
	mm.mesh = _mesh
	mm.instance_count = packed.size() / STRIDE
	mm.buffer = packed
	var node := MultiMeshInstance3D.new()
	node.name = "Skyline_" + key
	node.multimesh = mm
	node.material_override = _material
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.visibility_range_begin = maxf(0.0, _inner - 404.0)
	node.visibility_range_end = _outer + 210.0
	world.root.add_child(node)
	cells[key] = node
