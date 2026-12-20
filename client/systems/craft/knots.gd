class_name CraftKnots
extends MultiMeshInstance3D
## Star knots 「结星」 (web src/craft/knots.js): small four-pointed gold glints where tied parts meet, and brighter,
## pulsing ones where a held part would tie. One MultiMesh of camera-facing quads; the star is drawn in the shader.
## Positions are written each frame into the preallocated buffer (no allocation).

var max_n := 100
var count := 0
var _buf := PackedFloat32Array()


## Three camera-facing strips in one mesh. VERTEX.z encodes the winding
## direction, VERTEX.y is the axial position in the unit-length local frame.
static func strands() -> ArrayMesh:
	var data := []
	data.resize(Mesh.ARRAY_MAX)
	var points := PackedVector3Array()
	var uv := PackedVector2Array()
	var indices := PackedInt32Array()
	for winding in [0, -1, 1]:
		for i in 49:
			var t := i / 48.0
			var start := points.size()
			for side in 2:
				points.append(Vector3(0.20 * (2 * side - 1), t - 0.5, 0.20 * winding))
				uv.append(Vector2(side, t))
			if i < 48:
				indices.append_array(PackedInt32Array([start, start + 1, start + 2, start + 1, start + 3, start + 2]))
	data[Mesh.ARRAY_VERTEX] = points
	data[Mesh.ARRAY_TEX_UV] = uv
	data[Mesh.ARRAY_INDEX] = indices
	var out := ArrayMesh.new()
	out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, data)
	return out


func _init(n: int = 100) -> void:
	max_n = n
	name = "craft_knots"
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	var q := QuadMesh.new()
	q.size = Vector2(0.42, 0.42)
	mm.mesh = q
	mm.instance_count = n
	mm.visible_instance_count = 0
	multimesh = mm
	var m := ShaderMaterial.new()
	m.shader = load("res://systems/craft/knot.gdshader")
	material_override = m
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	extra_cull_margin = 16384.0
	_buf.resize(n * 16)


func begin() -> void:
	count = 0


## One glint at p, brightness k (0..1.6).
func add(p: Vector3, k: float, contact := false, age := 1.0) -> void:
	if count >= max_n:
		return
	var i := count * 16
	_buf[i] = 1.0
	_buf[i + 1] = 0.0
	_buf[i + 2] = 0.0
	_buf[i + 3] = p.x
	_buf[i + 4] = 0.0
	_buf[i + 5] = 1.0
	_buf[i + 6] = 0.0
	_buf[i + 7] = p.y
	_buf[i + 8] = 0.0
	_buf[i + 9] = 0.0
	_buf[i + 10] = 1.0
	_buf[i + 11] = p.z
	_buf[i + 12] = k
	_buf[i + 13] = 1.0 if contact else 0.0
	_buf[i + 14] = clampf(age, 0.0, 1.0)
	_buf[i + 15] = 1.0
	count += 1


func finish() -> void:
	if count > 0:
		multimesh.buffer = _buf
	multimesh.visible_instance_count = count
	visible = count > 0
