extends SceneTree
## Bake and verify with tools/godot.sh --headless --path . -s
## res://tools/life/bake_people.gd -- --nosave --write-people (or --check-people).
const SIMPLIFIER := "res://tools/life/people_lod.mjs"
var _cast
var _pack
var _tracks: Array[PackedFloat32Array] = []
var _columns := {}
var _rows := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var write := args.has("--write-people")
	if not args.has("--nosave") or write == args.has("--check-people") or not OS.has_feature("editor"):
		quit(2)
		return
	_pack = load("res://systems/life/people_pack.gd")
	_cast = load("res://systems/life/city_bodies.gd")
	root.get_node("G").quality = {"name": "high"}
	var bodies := []
	for i in _cast.IDS.size():
		var b: Dictionary = await _cast.sample(i, root, true)
		var levels: Array = _reduce(i, b) if not b.is_empty() else []
		if levels.is_empty():
			push_error("No fitted mesh for " + _cast.IDS[i])
			quit(1)
			return
		var town: Dictionary = _cast.prepare(i, b, levels)
		if (_rows > 0 and town.rows != _rows) or town.frames.size() != _cast.STATES.size():
			push_error("Incompatible animation rows for " + town.id)
			quit(1)
			return
		_rows = town.rows
		_occupied(town)
		bodies.append(town)
	var poses := _atlas()
	var atlas_id: String = _pack.digest(poses).hex_encode()
	var output := {}
	if write:
		output[_pack.MOTION] = poses
	elif poses != _pack.unpack(_pack.MOTION):
		push_error("Stale town animation atlas")
		quit(1)
		return
	for town in bodies:
		town.atlas = atlas_id
		town.n_bones = _columns.size()
		var bytes := var_to_bytes(town)
		if write:
			output[_pack.path(town.id)] = bytes
		elif bytes != var_to_bytes(_pack.read(town.id, town.index, _cast.STATES)):
			push_error("Stale or missing people data for " + town.id)
			quit(1)
			return
		print("[travellers] ", town.id, " ", town.tris, " ", town.n_bones, " joints, ", town.rows, " frames")
	for path in output:
		if not _write(path, output[path]):
			push_error("Could not write " + path)
			quit(1)
			return
	quit(0)


func _write(path: String, bytes: PackedByteArray) -> bool:
	if DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(_pack.DIR)) != OK:
		return false
	var packed := bytes.compress(FileAccess.COMPRESSION_ZSTD)
	if packed.is_empty() or packed.size() + 36 > _pack.LIMIT or bytes.size() > _pack.LIMIT:
		return false
	var f := FileAccess.open(path, FileAccess.WRITE)
	if not f:
		return false
	return f.store_32(bytes.size()) and f.store_buffer(_pack.digest(packed)) and f.store_buffer(packed)


func _reduce(i: int, b: Dictionary) -> Array:
	# One pose with bent hips, one walking stride, one raised hand.
	var frames: Array = []
	for spec in [["ride", 0.16], ["walk", 0.5], ["wave", 0.55]]:
		var clip: Dictionary = b.clips[spec[0]]
		frames.append(int(clip.row0) + roundi(clip.frames * spec[1]))
	var meta := {"role": i, "bones": b.n_bones, "names": b.names, "rows": b.rows, "frames": frames}
	var file := FileAccess.create_temp(FileAccess.READ_WRITE, "folk_", "mesh")
	if not file:
		return []
	for key in [Mesh.ARRAY_VERTEX, Mesh.ARRAY_NORMAL, Mesh.ARRAY_TEX_UV, Mesh.ARRAY_CUSTOM0, Mesh.ARRAY_CUSTOM1, Mesh.ARRAY_INDEX]:
		var data: PackedByteArray = b.arrays[key].to_byte_array()
		file.store_32(data.size())
		file.store_buffer(data)
	var matrices: PackedByteArray = b.matrices.to_byte_array()
	file.store_32(matrices.size())
	file.store_buffer(matrices)
	file.store_string(JSON.stringify(meta))
	file.flush()
	var args := PackedStringArray([ProjectSettings.globalize_path(SIMPLIFIER), file.get_path_absolute()])
	var result := []
	if OS.execute("node", args, result, true) != 0:
		push_error("Mesh reduction failed: " + str(result).left(500))
		return []
	var rows = JSON.parse_string("".join(result))
	if not rows is Array or rows.size() != 3:
		return []
	var out := []
	for row in rows:
		var indices := Marshalls.base64_to_raw(row).to_int32_array()
		if indices.is_empty() or indices.size() % 3:
			return []
		var limit: int = b.arrays[Mesh.ARRAY_VERTEX].size()
		for id in indices:
			if id < 0 or id >= limit:
				return []
		out.append(indices)
	return out


## The original rig includes expression, cloth and helper joints. Carry
## only matrices addressed by a positive weight at any detail level.
func _occupied(body: Dictionary) -> void:
	var matrices: PackedFloat32Array = body.poses.to_float32_array()
	var remap := {}
	for surface in body.layers:
		var idx: PackedFloat32Array = surface[Mesh.ARRAY_CUSTOM0]
		var weights: PackedFloat32Array = surface[Mesh.ARRAY_CUSTOM1]
		for k in idx.size():
			if weights[k] <= 0.0:
				idx[k] = 0.0
				continue
			var before := int(idx[k])
			if not remap.has(before):
				remap[before] = _column(matrices, before, body.n_bones)
			idx[k] = float(remap[before])
	body.erase("poses")


## Intern by the complete track, including the inverse bind pose. Even
## identically named bones can have different transforms in another rig.
func _column(matrices: PackedFloat32Array, bone: int, stride: int) -> int:
	var track := PackedFloat32Array()
	track.resize(_rows * 12)
	for row in _rows:
		var src := (row * stride + bone) * 12
		for k in 12:
			track[row * 12 + k] = matrices[src + k]
	var id: String = _pack.digest(track.to_byte_array()).hex_encode()
	if not _columns.has(id):
		_columns[id] = _tracks.size()
		_tracks.append(track)
	return _columns[id]


func _atlas() -> PackedByteArray:
	var result := PackedFloat32Array()
	result.resize(_rows * _tracks.size() * 12)
	for j in _tracks.size():
		var track := _tracks[j]
		for row in _rows:
			var dst := (row * _tracks.size() + j) * 12
			for k in 12:
				result[dst + k] = track[row * 12 + k]
	return result.to_byte_array()
