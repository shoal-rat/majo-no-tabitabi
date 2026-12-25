extends RefCounted
## A room behind every pane of the baked houses: the villages, the farms, the inns and the City's shop floors. The bake gave
## them flat blue panes; here the ones that look into the open (data/window_rooms.json, tools/world/window_rooms.py) are drawn
## again a few millimetres before those, one mesh per chunk, by render/window_room.gdshader. Beyond REACH the bake's show.
## See docs/systems/districts.md "Windows".
const DATA := "res://data/window_rooms.json"
const SHADER := preload("res://render/window_room.gdshader")
const REACH := {"low": 0.0, "med": 110.0, "high": 190.0, "ultra": 260.0}
const DRY := 1 << 17                # left out of the water's mirror

var material: ShaderMaterial
var _rows: Dictionary = {}
var _hour := 12.0


func _init() -> void:
	var doc = JSON.parse_string(FileAccess.get_file_as_string(DATA)) if FileAccess.file_exists(DATA) else null
	if doc is Dictionary:
		_rows = doc


func set_hour(h: float) -> void:
	_hour = h
	if material:
		material.set_shader_parameter("hour", h)


## Behind the panes of a chunk or a shell, whose node stands at the origin the rows are measured from.
func attach(local: Node3D, key: String, stamp) -> void:
	var row = _rows.get(key)
	var reach: float = REACH.get(str(G.quality.get("name")), REACH.high)
	if row == null or row.hash != stamp or reach == 0.0:
		return
	if material == null:
		material = ShaderMaterial.new()
		material.shader = SHADER
		material.set_shader_parameter("wall_tex", load("res://render/tex/wall.png"))
		material.set_shader_parameter("hour", _hour)
	var node := MeshInstance3D.new()
	node.name = "Rooms"
	node.mesh = _mesh(row.w)
	node.material_override = material
	node.layers = DRY
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.visibility_range_end = reach + 0.5 * node.mesh.get_aabb().size.length()
	node.visibility_range_end_margin = 8.0
	local.add_child(node)


## Rows: middle and floor, yaw, half width, sill, head, outlines of its panes.
static func _mesh(rows: Array) -> ArrayMesh:
	var p := PackedVector3Array()
	var n := PackedVector3Array()
	var uv := PackedVector2Array()
	var size := PackedVector2Array()
	var own := PackedColorArray()
	var tri := PackedInt32Array()
	for w: Array in rows:
		var b := Basis(Vector3.UP, w[3])
		var at := Vector3(w[0], w[1], w[2])
		var h := hash(Vector3i((at * 8.0).round()))
		var r := Color8(h & 255, h >> 8 & 255, h >> 16 & 255, h >> 24 & 255)
		for g: Array in w[7]:
			var base := p.size()
			for k in range(0, g.size(), 2):
				p.append(at + b * Vector3(g[k], g[k + 1], 0.0))
				n.append(b.z)
				uv.append(Vector2(g[k], g[k + 1]))
				size.append(Vector2(w[4], w[6]))
				own.append(r)
			for k in range(1, g.size() / 2 - 1):
				tri.append_array(PackedInt32Array([base, base + k + 1, base + k]))
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = p
	a[Mesh.ARRAY_NORMAL] = n
	a[Mesh.ARRAY_TEX_UV] = uv
	a[Mesh.ARRAY_TEX_UV2] = size
	a[Mesh.ARRAY_COLOR] = own
	a[Mesh.ARRAY_INDEX] = tri
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
	return mesh
