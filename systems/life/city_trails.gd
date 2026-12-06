extends RefCounted
## city_trails — faint additive broom trails behind fast flyers, ONE draw (web life/city-flyers.js makeTrails).
##   set(i, from, dir, len, alpha, colour) for i < cap, then commit(n) once a frame (one buffer upload).

const SHADER := preload("res://systems/life/city_trail.gdshader")

var node: MultiMeshInstance3D
var mm: MultiMesh
var buf := PackedFloat32Array()
var cap := 120
var n := 0


func _init(root: Node3D, capacity := 120) -> void:
	cap = capacity
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = PackedVector3Array([Vector3(0, -1, 0), Vector3(0, 1, 0), Vector3(1, 1, 0), Vector3(0, -1, 0), Vector3(1, 1, 0), Vector3(1, -1, 0)])
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
	mm = MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = mesh
	mm.instance_count = cap
	mm.visible_instance_count = 0
	var mat := ShaderMaterial.new()
	mat.shader = SHADER
	mat.render_priority = 5
	node = MultiMeshInstance3D.new()
	node.name = "city_broom_trails"
	node.multimesh = mm
	node.material_override = mat
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.custom_aabb = AABB(Vector3(-1e5, -1e4, -1e5), Vector3(2e5, 2e4, 2e5))
	node.top_level = true
	node.visible = false
	root.add_child(node)
	buf.resize(cap * 16)


## Trail i: from the brush end (x, y, z) along (dx, dy, dz) (unit) for len m.
func set_trail(i: int, x: float, y: float, z: float, dx: float, dy: float, dz: float, len: float, alpha: float, col: Color) -> void:
	var o := i * 16
	buf[o] = dx * len; buf[o + 1] = 0.0; buf[o + 2] = 1.0; buf[o + 3] = x
	buf[o + 4] = dy * len; buf[o + 5] = 1.0; buf[o + 6] = 0.0; buf[o + 7] = y
	buf[o + 8] = dz * len; buf[o + 9] = 0.0; buf[o + 10] = 0.0; buf[o + 11] = z
	buf[o + 12] = col.r; buf[o + 13] = col.g; buf[o + 14] = col.b; buf[o + 15] = alpha


func commit(count: int) -> void:
	n = count
	if n > 0:
		RenderingServer.multimesh_set_buffer(mm.get_rid(), buf)
	mm.visible_instance_count = n
	node.visible = n > 0
