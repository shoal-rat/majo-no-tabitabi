extends SceneTree
## tools/godot.sh --headless --path . -s res://tools/world/mesh_notes.gd
## Writes data/mesh_notes.bin (systems/world/mesh_notes.gd): what the game needs to know of the imported chunks and parts, so
## that it need not read a mesh back. Run it after a world bake, after tools/world/cut_runs.gd, and after a change to how moss
## is strewn or lanterns are found; tests/test_bake_fixes.gd says when it is out of date.
const Notes := preload("res://systems/world/mesh_notes.gd")
const Fixes := preload("res://systems/world/bake_fixes.gd")
const Lamps := preload("res://systems/world/lamps.gd")
const Moss := preload("res://systems/world/moss.gd")


func _initialize() -> void:
	var fixes := Fixes.new()
	fixes.setup(_json("res://data/world_fixes.json"))
	var rows := table(fixes)
	var f := FileAccess.open_compressed(Notes.FILE, FileAccess.WRITE, FileAccess.COMPRESSION_ZSTD)
	f.store_var(rows)
	f.close()
	print("[mesh_notes] %d scenes, %d bytes" % [rows.size(), FileAccess.get_file_as_bytes(Notes.FILE).size()])
	quit()


static func _json(path: String):
	return JSON.parse_string(FileAccess.get_file_as_string(path))


## scene file -> {node: notes}
static func table(fixes: Fixes) -> Dictionary:
	var mats = _json(Notes.DIR + "materials.json")
	if mats is Dictionary:
		mats = mats.materials
	var wet: Dictionary = _json(Notes.DIR + "flooded/flooded.json")
	var out := {}
	var moss := Moss.new()
	for row: Dictionary in _json(Notes.DIR + "chunks.json").chunks:
		_scene(str(row.file), str(row.key), Transform3D.IDENTITY, fixes, moss, mats, out)
	for row: Dictionary in wet.get("chunks", []):
		_scene("flooded/" + str(row.file), str(row.key), Transform3D.IDENTITY, fixes, moss, mats, out)
	for row: Dictionary in _json(Notes.DIR + "parts.json").parts:
		_scene(str(row.file), "", _xf(row.transform), fixes, moss, mats, out)
	for row: Dictionary in wet.get("parts", []):
		_scene("flooded/" + str(row.file), "", _xf(row.transform), fixes, moss, mats, out)
	return out


static func _xf(a: Array) -> Transform3D:
	return Transform3D(Vector3(a[0], a[1], a[2]), Vector3(a[3], a[4], a[5]), Vector3(a[6], a[7], a[8]), Vector3(a[9], a[10], a[11]))


static func _scene(file: String, key: String, to: Transform3D, fixes: Fixes, moss: Moss, mats: Array, out: Dictionary) -> void:
	if not ResourceLoader.exists(Notes.DIR + file):
		return
	# (as it lies on the disk: a running world lays the fields' meshes on its ground)
	var scene: Node3D = (ResourceLoader.load(Notes.DIR + file, "PackedScene", ResourceLoader.CACHE_MODE_IGNORE) as PackedScene).instantiate()
	if key != "":
		fixes.cut(key, scene)
	else:
		scene.transform = to
	var rows := {}
	_gather(scene, scene, Transform3D.IDENTITY, moss, mats, rows)
	if not rows.is_empty():
		out[file] = rows
	scene.free()


static func _gather(scene: Node, n: Node, to: Transform3D, moss: Moss, mats: Array, rows: Dictionary) -> void:
	if n is Node3D:
		to *= (n as Node3D).transform
	var mi := n as MeshInstance3D
	for s in (mi.mesh.get_surface_count() if mi and mi.mesh else 0):
		var m := mi.mesh.surface_get_material(s)
		var name: String = m.resource_name if m else String(mi.name)
		var id := int(name.substr(2)) if name.begins_with("wm") else -1
		if id < 0 or id >= mats.size():
			continue
		var row: Dictionary = mats[id]
		var notes: Dictionary = rows.get(str(scene.get_path_to(mi)), {})
		if str(row.get("name", "")) == "flora-fields" and mi.mesh.get_surface_count() == 1:
			notes["parcel"] = mi.mesh.surface_get_arrays(0)
		elif Moss.grows_on(row):
			notes.get_or_add("moss", {})[s] = moss.scatter(mi.mesh.surface_get_arrays(s))
		elif Lamps.is_lamp_row(row):
			notes.get_or_add("lantern_spots", {})[s] = Lamps.spots(mi.mesh.surface_get_arrays(s)[Mesh.ARRAY_VERTEX], to)
			notes["spotted_from"] = to.origin
		if not notes.is_empty():
			rows[str(scene.get_path_to(mi))] = notes
	for c in n.get_children():
		_gather(scene, c, to, moss, mats, rows)
