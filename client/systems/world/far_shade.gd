extends RefCounted
## The shadow of a town from further off. Close to the camera every baluster and tile of the bake draws its own shadow; a
## sub-mesh that lies NEAR metres away hands over to a few thousand large faces and one solid per roof
## (data/far_shade.*, tools/world/far_shade.py), which cost a twentieth. See docs/systems/districts.md "City fronts".

const INDEX := "res://data/far_shade.json"
const FACES := "res://data/far_shade.bin"
const NEAR := {"low": 14.0, "med": 20.0, "high": 30.0, "ultra": 48.0}
const STEP := 2.0           # metres the camera moves before the sub-meshes are looked at again

var _index: Dictionary = {}
var _near := 30.0
var _held: Array = []       # [MeshInstance3D, its box in the world, casting now]
var _eye := Vector3.INF
var _paint: StandardMaterial3D


func _init() -> void:
	var doc = JSON.parse_string(FileAccess.get_file_as_string(INDEX)) if FileAccess.file_exists(INDEX) else null
	if doc is Dictionary:
		_index = doc.chunks


func attach(local: Node3D, chunk: Dictionary) -> void:
	var row: Dictionary = _index.get(str(chunk.get("key", "")), {})
	if row.is_empty() or row.hash != chunk.get("hash"):
		return
	if _paint == null:
		_near = NEAR.get(str(G.quality.get("name")), NEAR.high)
		_paint = StandardMaterial3D.new()
		_paint.cull_mode = BaseMaterial3D.CULL_DISABLED
	var file := FileAccess.open(FACES, FileAccess.READ)
	file.seek(int(row.at))
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = file.get_buffer(int(row.size)).decompress(int(row.raw), FileAccess.COMPRESSION_DEFLATE).to_vector3_array()
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
	var node := MeshInstance3D.new()
	node.name = "FarShade"
	node.mesh = mesh
	node.position.y = row.floor
	node.material_override = _paint
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
	local.add_child(node)
	_held = _held.filter(func(h): return is_instance_valid(h[0]))
	var at := Vector3(chunk.centre[0], 0.0, chunk.centre[1])
	for c in local.get_children():
		if c is MeshInstance3D and str(c.name) in row.hand:
			var box: AABB = c.transform * c.get_aabb()
			_held.append([c, AABB(box.position + at, box.size), true])
	_eye = Vector3.INF


## Each frame.
func follow(eye: Vector3) -> void:
	if eye.distance_squared_to(_eye) < STEP * STEP:
		return
	_eye = eye
	for h in _held:
		if is_instance_valid(h[0]):
			var box: AABB = h[1]
			var on: bool = eye.distance_squared_to(eye.clamp(box.position, box.end)) < _near * _near
			if on != h[2]:
				h[2] = on
				h[0].cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if on else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
