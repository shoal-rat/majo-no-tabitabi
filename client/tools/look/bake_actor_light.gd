extends SceneTree
## Run from client/ using tools/godot.sh as documented in docs/systems/look.md.
## Author on a compute-capable desktop. The same verification works headless.
const Sheet := preload("res://systems/look/actor_light.gd")
const CAST := ["elaina", "elaina_apprentice", "elaina_swim_a", "elaina_swim_b",
	"elaina_mother", "elaina_father", "exam_witch", "innkeeper", "fran", "saya", "elaina_voile"]
const OTHERS := ["char_town_a", "char_villager_a", "char_villager_b", "char_villager_c",
	"char_himawari", "char_kokonoe", "char_naru", "char_oboroyo", "char_rikka"]
var _buffer := PackedByteArray()
var _figures := {}
var _surfaces := 0
var _look
var _actor


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var writing := args.has("--write-light")
	if not args.has("--nosave") or writing == args.has("--check-light") \
			or (writing and not args.has("--offscreen")):
		push_error("Use --nosave with --check-light or --offscreen --write-light")
		quit(1)
		return
	_look = load("res://systems/look/look.gd")
	_actor = load("res://actors/actor.gd")
	var ok := true
	for tag in CAST + OTHERS:
		var journey: bool = tag in CAST
		var id: String = "char_" + tag if journey else tag
		var path: String = "res://assets/web/models/%s/%s.glb" % ["journey" if journey else "chars", tag]
		for tier in ["high", "low"]:
			root.get_node("G").quality = {"name": tier}
			if not _process_model(path, id, writing, tier == "high"):
				push_error("Character lighting failed for %s on %s" % [id, tier])
				ok = false
				break
		if not ok:
			break
	_look.CHAR_AO.release()
	if ok and writing:
		ok = _write() and _figures.size() == CAST.size() + OTHERS.size()
	if ok:
		print("[crease] ", "baked" if writing else "verified", " ", CAST.size() + OTHERS.size(),
			" models, ", _surfaces, " shaded surfaces, ", _buffer.size() if writing else Sheet._data.size(), " bytes")
	await process_frame
	quit(0 if ok else 1)


static func _geometry(meshes: Array) -> String:
	var hash_state := HashingContext.new()
	hash_state.start(HashingContext.HASH_SHA256)
	for mi: MeshInstance3D in meshes:
		for i in mi.mesh.get_surface_count():
			var data := mi.mesh.surface_get_arrays(i)
			for attr in [Mesh.ARRAY_VERTEX, Mesh.ARRAY_NORMAL, Mesh.ARRAY_TEX_UV, Mesh.ARRAY_INDEX]:
				if data[attr] != null and data[attr].size() > 0:
					hash_state.update(data[attr].to_byte_array())
	return hash_state.finish().hex_encode()


func _process_model(path: String, id: String, writing: bool, shaded: bool) -> bool:
	if not ResourceLoader.exists(path):
		return false
	var scene := load(path) as PackedScene
	var m := scene.instantiate() as Node3D
	_actor.fit_rest_mesh(m, id)
	var meshes := m.find_children("*", "MeshInstance3D", true, false)
	var rows: Dictionary = _figures if writing else Sheet._index
	var same: bool = not shaded and Sheet.layout(meshes) == rows[id].layout
	var ok := true
	if same:
		ok = _geometry(meshes) == rows[id].geometry
	else:
		ok = _bake(meshes, id, shaded) if writing else _verify(meshes, id, shaded)
	m.free()
	return ok


func _bake(meshes: Array, id: String, shaded: bool) -> bool:
	var images: Dictionary = _look._char_ao(meshes) if shaded else {}
	if shaded and images.is_empty():
		return false
	var head: Vector3 = _look._head_centre(meshes)
	var panels := []
	var start := _buffer.size()
	for j in meshes.size():
		var mi := meshes[j] as MeshInstance3D
		for i in mi.mesh.get_surface_count():
			var key := "%d:%d" % [mi.mesh.get_instance_id(), i]
			var mat := mi.get_active_material(i)
			var cloth: bool = _look.kind_of(mat.resource_name if mat else "") == "cloth"
			var uv: float = _look._uv_metres(mi.mesh, i) if cloth else 0.0
			if not images.has(key) and not cloth:
				continue
			var count := 0
			if images.has(key):
				count = (mi.mesh as ArrayMesh).surface_get_array_len(i)
				var img: Image = images[key].get_image()
				if not img or img.get_format() != Image.FORMAT_R8 or img.get_width() != Sheet.WIDTH:
					return false
				var data := img.get_data()
				if data.size() < count:
					return false
				_buffer.append_array(_look.CHAR_AO.even(data.slice(0, count), mi.mesh.surface_get_arrays(i)))
				_surfaces += 1
			panels.append([j, i, count, uv])
	var record := {"head": [head.x, head.y, head.z], "layout": Sheet.layout(meshes),
		"geometry": _geometry(meshes), "panels": panels, "start": start, "length": _buffer.size() - start}
	if shaded:
		_figures[id] = record
	else:
		_figures[id].low = record
	return not record.layout.is_empty() and (record.length > 0 or not shaded)


func _verify(meshes: Array, id: String, shaded: bool) -> bool:
	var sheet := Sheet.find(id, meshes, shaded)
	if sheet.is_empty() or (sheet.atlas != null) != shaded:
		return false
	var record: Dictionary = Sheet._index[id] if shaded else Sheet._index[id].low
	if record.geometry != _geometry(meshes):
		return false
	if not sheet.head.is_equal_approx(_look._head_centre(meshes)):
		return false
	for mi: MeshInstance3D in meshes:
		for i in mi.mesh.get_surface_count():
			var key := "%d:%d" % [mi.mesh.get_instance_id(), i]
			var mat := mi.get_active_material(i)
			var props: Dictionary = _look._base(mat)
			var kind: String = _look.kind_of(mat.resource_name if mat else "")
			var expected: bool = shaded and kind in ["skin", "cloth"] and not props.blend and float(props.alpha) <= 0.01
			var panel = sheet.panel.get(key)
			if (panel != null and panel[1] >= 0) != expected:
				return false
			if kind == "cloth" and (panel == null or not is_equal_approx(panel[0], _look._uv_metres(mi.mesh, i))):
				return false
			_surfaces += int(expected)
	return true


func _write() -> bool:
	if _figures.size() != CAST.size() + OTHERS.size():
		return false
	var encoded := JSON.stringify({"revision": Sheet.REV, "figures": _figures}, "", true, true).to_utf8_buffer()
	var bytes := PackedByteArray()
	bytes.resize(4)
	bytes.encode_u32(0, encoded.size())
	bytes.append_array(encoded)
	bytes.append_array(_buffer)
	var f := FileAccess.open(Sheet.PATH, FileAccess.WRITE)
	if not f:
		return false
	var ok := f.store_buffer(Sheet.digest(bytes).hex_decode()) and f.store_buffer(bytes)
	f.close()
	return ok
