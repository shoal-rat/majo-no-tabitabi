extends RefCounted
## One shared, opaque far mesh per baked tree species. Its crown envelope,
## trunk, rotation, tint and distribution all come from the same world data.
## Clusters retain a full 3D silhouette when the broom flies over the canopy.

const SHADER := preload("res://render/canopy.gdshader")
const SIDES := 7
var meshes := {}
var compact := false
var _material: ShaderMaterial
var _shade: ShaderMaterial
var _verts := PackedVector3Array()
var _normals := PackedVector3Array()
var _uv := PackedVector2Array()
var _indices := PackedInt32Array()


func _point(p: Vector3, n: Vector3, kind: float, shade: float) -> void:
	_verts.append(p)
	_normals.append(n.normalized())
	_uv.append(Vector2(kind, shade))


# The belt has a crown above it and a dark underside. Offset and vary the
# lip on each lobe, so neighbouring treetops don't read as rows of spheres.
func _lobe(c: Vector3, r: Vector3, seed: float, kind: float, lift: float) -> void:
	var start := _verts.size()
	_point(c + Vector3(0.13 * r.x, r.y, 0), Vector3.UP, kind, lift)
	_point(c - Vector3.UP * r.y * (0.18 if kind == 1.0 else 0.72), Vector3.DOWN, kind, 0.32)
	for i in SIDES:
		var a := TAU * float(i) / SIDES + seed
		var d := Vector3(cos(a), 0.0, sin(a))
		var y := 0.22 * sin(3.0 * a + seed) - (0.16 if kind == 1.0 and i % 2 == 0 else 0.0)
		var p := c + r * (d * (0.96 + 0.14 * sin(2.0 * a + seed) + 0.064 * cos(3.0 * a - seed)) + Vector3.UP * y)
		_point(p, d + Vector3.UP * (0.28 + y), kind, (0.72 + y) * lift)
		var j := start + 2 + i
		var k := start + 2 + (i + 1) % SIDES
		_indices.append_array(PackedInt32Array([start, j, k, start + 1, k, j]))


func _build(row: Dictionary) -> ArrayMesh:
	_verts.clear()
	_normals.clear()
	_uv.clear()
	_indices.clear()
	var crown: Dictionary = row.crown
	var c := Vector3(crown.cx, crown.cy, crown.cz)
	var r := Vector3(crown.rx, crown.ry, crown.rz)
	var phase := float(hash(row.id) % 1207) * 0.01
	var trunk := float(row.def.get("trunkR", 0.25))
	# Three-sided tapered stem with its tip inside the crown.
	for i in 3:
		var a := TAU * i / 3.0
		var d := Vector3(cos(a), 0, sin(a))
		_point(d * trunk * 1.14 - Vector3.UP * 0.14, d, 0.0, 0.75)
		_point(c + d * trunk * 0.48, d, 0.0, 1.0)
		var j := 2 * i
		var k := 2 * ((i + 1) % 3)
		_indices.append_array(PackedInt32Array([j, k, j + 1, k, k + 1, j + 1]))
	# Four seven-sided lobes plus the three-sided trunk use 62 triangles.
	# Match the close silhouette before the forest takes over at distance.
	if row.def.far == "cone":
		for i in 4:
			var width := 1.0 - i * 0.213
			var off := Vector3(0.049 * sin(i + phase), -0.77 + i * 0.43, 0.047 * cos(i + phase))
			_lobe(c + r * off, r * Vector3(width, 0.63 - i * 0.037, width),
				phase + i * 1.71, 1.0, 0.69 + i * 0.138)
	else:
		var willow: bool = row.id.begins_with("flora_willow")
		var column: bool = row.id.contains("ginkgo") or row.id == "flora_birch"
		var spread: bool = row.id in ["flora_oak", "flora_beech", "flora_broad3", "flora_apple"]
		var width := 0.66 if column else 0.94 if spread else 0.81
		_lobe(c + Vector3.UP * (r.y * 0.17), r * Vector3(width, 0.91, width), phase, 2.0, 1.13)
		for i in 3:
			var a := phase + TAU * i / 3
			var outward := 0.31 if column else 0.59 if spread else 0.47
			var drop := -0.39 if willow else -0.11 + 0.29 * sin(3.7 * a)
			var off := Vector3(outward * cos(a), drop, outward * sin(a))
			var deep := 0.94 if willow else 0.43 if spread else 0.68
			_lobe(c + off * r, r * Vector3(0.58, deep, 0.52), a, 2.0, 0.84 + 0.17 * cos(a))
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = _verts
	arr[Mesh.ARRAY_NORMAL] = _normals
	arr[Mesh.ARRAY_TEX_UV] = _uv
	arr[Mesh.ARRAY_INDEX] = _indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return mesh


## The material gate makes the final per-tree decision. Entire batches
## beyond the largest hand-off need no leaf-card shadow submissions.
## Never use a height or camera-facing test here. The sun can be low.
class Casters:
	var volume: MultiMeshInstance3D
	var detail: Array[MultiMeshInstance3D] = []
	var minimum: Vector2
	var maximum: Vector2
	var detailed := true
	var distant := true

	func _init(block: MultiMeshInstance3D, buffer: PackedFloat32Array) -> void:
		volume = block
		# Compare the same origins the shader receives. AABB readback can
		# be empty during import and includes large, leaning crowns.
		minimum = Vector2.INF
		maximum = -Vector2.INF
		for i in buffer.size() / 20:
			var spot := Vector2(buffer[i * 20 + 3], buffer[i * 20 + 11])
			minimum = minimum.min(spot)
			maximum = maximum.max(spot)

	func follow(p: Vector2, reach: float, reset: bool) -> void:
		var near2 := p.distance_squared_to(p.clamp(minimum, maximum))
		# A 2 m margin covers the world's 1 m update stride. The shader
		# tests a 32 m cell for the shadow limit, hence the extra diagonal.
		var close := near2 <= 48.0 * 48.0
		var extent := (p - minimum).abs().max((p - maximum).abs())
		var far := extent.length_squared() >= 26.0 * 26.0 and near2 <= (reach + 48.0) * (reach + 48.0)
		if reset or detailed != close:
			detailed = close
			var mode := GeometryInstance3D.SHADOW_CASTING_SETTING_ON if close else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			for source in detail:
				source.cast_shadow = mode
		if reset or distant != far:
			distant = far
			volume.visible = far


## Use the same MultiMesh, down to the hidden slots of felled trees.
## This sibling has no camera pass and no separate copy of the transforms.
func shade(holder: Node3D, far: MultiMeshInstance3D, buffer: PackedFloat32Array) -> Casters:
	if not _shade:
		_shade = ShaderMaterial.new()
		_shade.shader = preload("res://render/grove_shadow.gdshader")
		_shade.set_shader_parameter("mv_cast_kind", 1.0)
	var node := MultiMeshInstance3D.new()
	node.name = "Shade_" + str(far.name)
	node.layers = far.layers
	node.material_override = _shade
	node.multimesh = far.multimesh
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
	node.set_meta("grove_shadow", true)
	# Visibility range is in 3D while the gate is horizontal. Let the
	# chunk's own shadow culling handle high flight and low sunlight.
	holder.add_child(node)
	var pair := Casters.new(node, buffer)
	if not holder.has_meta("grove_casters"):
		holder.set_meta("grove_casters", [])
	var list: Array = holder.get_meta("grove_casters")
	list.append(pair)
	return pair


func add(holder: Node3D, row: Dictionary, buf: PackedFloat32Array, count: int, reach: float, shadow: float) -> MultiMeshInstance3D:
	if row.get("kind") != "flora" or not row.has("crown") or not (row.get("def") is Dictionary) \
			or row.def.get("kind") != "tree" or not row.def.get("far") in ["cone", "blob"] \
			or row.has("source") or row.id == "flora_ancient" or reach < 370.0:
		return null
	if not meshes.has(row.id):
		meshes[row.id] = _build(row)
	if not _material:
		_material = ShaderMaterial.new()
		_material.shader = SHADER
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.use_custom_data = true
	mm.mesh = meshes[row.id]
	mm.instance_count = count
	mm.buffer = buf
	var block := MultiMeshInstance3D.new()
	block.layers = preload("res://systems/world/room_portal.gd").GARDEN
	block.name = "canopy_" + str(row.id)
	block.multimesh = mm
	block.material_override = _material
	block.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Visibility uses the batch centre. Include the horizontal half-diagonal
	# of the batch to keep even its nearest tree inside the shadow budget.
	var s := block.get_aabb().size
	var radius := 0.5 * Vector2(s.x, s.z).length()
	var first := maxf(shadow + 31.0, 104.0) if compact else maxf(shadow + 42.0, 186.0)
	block.visibility_range_begin = first + radius
	block.visibility_range_begin_margin = 16.0 if compact else 26.0
	block.visibility_range_end = reach
	block.visibility_range_end_margin = reach * 0.08
	block.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DEPENDENCIES
	holder.add_child(block)
	return block
