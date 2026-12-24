extends SceneTree
## tools/godot.sh --headless --path . -s res://tools/world/cut_runs.gd
## Writes data/cut_runs.json: which triangles of the imported chunks the cuts of data/world_fixes.json take away, by number,
## so that the game need not read a mesh back to find them (systems/world/bake_fixes.gd). Run it after a world bake and after a
## change to the cuts; tests/test_bake_fixes.gd says when it is out of date.
const Fixes := preload("res://systems/world/bake_fixes.gd")


func _initialize() -> void:
	var fixes := Fixes.new()
	fixes.setup(JSON.parse_string(FileAccess.get_file_as_string("res://data/world_fixes.json")))
	var file := FileAccess.open(Fixes.RUNS, FileAccess.WRITE)
	file.store_string(JSON.stringify(table(fixes), "", true) + "\n")
	file.close()
	print("[cut_runs] ", FileAccess.get_file_as_string(Fixes.RUNS).length(), " bytes")
	quit()


## chunk -> {mesh: {of: how many indices it has, runs: [[first index, how many], ...], shade: the same in its shadow mesh}}
static func table(fixes: Fixes) -> Dictionary:
	var out := {}
	for key: String in fixes._cuts:
		var chunk: Node3D = (load("res://assets/world/chunks/%s.glb" % key) as PackedScene).instantiate()
		var rows := {}
		_gather(chunk, chunk.transform, fixes._cuts[key], rows)
		out[key] = rows
		chunk.free()
	return out


static func _gather(n: Node, to: Transform3D, mats: Dictionary, rows: Dictionary) -> void:
	var mi := n as MeshInstance3D
	var m := mi.mesh.surface_get_material(0) if mi and mi.mesh else null
	var id := int(m.resource_name.substr(2)) if m and m.resource_name.begins_with("wm") else -1
	if mats.has(id):
		rows[str(mi.name)] = {"of": mi.mesh.surface_get_array_index_len(0), "runs": Fixes.taken(mi.mesh.surface_get_arrays(0), to, mats[id]),
			"shade": Fixes.taken(_welded(mi.mesh.shadow_mesh), to, mats[id])}
	for c in n.get_children():
		if c is Node3D:
			_gather(c, to * (c as Node3D).transform, mats, rows)


## The welded mesh the engine draws a shadow from has an order of its own, and surface_get_arrays() does not read it: its
## points lie in 16 bits a side of its box.
static func _welded(mesh: ArrayMesh) -> Array:
	var raw := RenderingServer.mesh_get_surface(mesh.get_rid(), 0)
	var bytes: PackedByteArray = raw.vertex_data
	var points := PackedVector3Array()
	for v in range(0, bytes.size(), 8):
		points.append(raw.aabb.position + Vector3(bytes.decode_u16(v), bytes.decode_u16(v + 2), bytes.decode_u16(v + 4)) / 65535.0 * raw.aabb.size)
	assert(points.size() == int(raw.vertex_count))
	var index := PackedInt32Array()
	bytes = raw.index_data
	for i in int(raw.index_count):
		index.append(bytes.decode_u16(i * 2) if points.size() <= 65536 else bytes.decode_u32(i * 4))
	var out := []
	out.resize(Mesh.ARRAY_MAX)
	out[Mesh.ARRAY_VERTEX] = points
	out[Mesh.ARRAY_INDEX] = index
	return out
