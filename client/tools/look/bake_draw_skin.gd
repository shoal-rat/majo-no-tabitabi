extends SceneTree
## tools/godot.sh --headless --path . -s tools/look/bake_draw_skin.gd -- --nosave --check
## Replace --check with --write after modifying the fitted shapes.
const Models := preload("res://tools/look/bake_actor_light.gd")
const Shape := preload("res://actors/skin_shapes.gd")
const Sheet := preload("res://systems/look/actor_light.gd")
var _keys := {}
var _blocks := {}
var _instances := 0
var _writing := false


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	_writing = args.has("--write")
	if not args.has("--nosave") or _writing == args.has("--check"):
		push_error("Use --nosave and one of --check or --write")
		quit(1)
		return
	var bank := {} if _writing else Shape.read(FileAccess.get_file_as_bytes(Shape.FILE))
	var actor = load("res://actors/actor.gd")
	var ok := true
	for tag in Models.CAST + Models.OTHERS:
		var journey: bool = tag in Models.CAST
		var path := "res://assets/web/models/%s/%s.glb" % ["journey" if journey else "chars", tag]
		for tier in ["low", "high"]:
			root.get_node("G").quality = {"name": tier}
			var body = actor.create("char_" + tag if journey else tag, path)
			if not body or not body.skeleton:
				ok = false
			else:
				for item in body.skeleton.get_children():
					if item is MeshInstance3D and item.skin and item.mesh.get_blend_shape_count():
						if not _panel(item, bank):
							push_error("Unexpected morph data: %s/%s (%s)" % [tag, item.name, tier])
							ok = false
			if body:
				body.free()
			if not ok:
				break
		if not ok:
			break
	if ok and _writing:
		ok = _write()
	elif ok:
		ok = _keys == bank.get("keys") and _blocks.size() == bank.get("blocks", {}).size()
	if ok:
		print("[skin] ", "wrote " if _writing else "verified ", _instances,
			" panels, ", _keys.size(), " layouts, ", _blocks.size(), " shared sheets")
	await process_frame
	quit(0 if ok else 1)


func _panel(mi: MeshInstance3D, bank: Dictionary) -> bool:
	var key := Shape.key(mi)
	if key.is_empty():
		return false
	var rows := _offsets(mi.mesh)
	var bytes := var_to_bytes(rows)
	var id := Sheet.digest(bytes)
	if _keys.get(key, id) != id:
		return false
	_keys[key] = id
	_instances += 1
	if not _writing:
		if bank.get("keys", {}).get(key, "") != id or Shape.unpack(bank, id) != rows:
			return false
		_blocks[id] = true
	elif not _blocks.has(id):
		var entry := PackedByteArray()
		entry.resize(4)
		entry.encode_u32(0, bytes.size())
		entry.append_array(bytes.compress(FileAccess.COMPRESSION_ZSTD))
		_blocks[id] = entry
	return true


func _write() -> bool:
	if _keys.is_empty() or _blocks.is_empty():
		return false
	var bytes := var_to_bytes({"rev": Shape.REV, "keys": _keys, "blocks": _blocks})
	var f := FileAccess.open(Shape.FILE, FileAccess.WRITE)
	if not f:
		return false
	var ok := f.store_buffer(Sheet.digest(bytes).hex_decode()) and f.store_buffer(bytes)
	f.close()
	return ok


# Image.convert can truncate normal half-floats toward zero. Round before
# converting so even a long (>25 cm) coat displacement stays within 0.25 mm.
static func _half(x: float) -> float:
	if absf(x) < 0.00006103515625:
		return x
	var step := pow(2.0, floorf(log(absf(x)) / log(2.0)) - 10.0)
	return roundf(x / step) * step


# Each nonzero term takes two half-float texels. Keep a term count and
# an offset for each vertex so unchanged brows/eyes cost no extra reads.
static func _offsets(shape: ArrayMesh) -> Array:
	var all := []
	var payload := PackedColorArray()
	for s in shape.get_surface_count():
		var streams := shape.surface_get_arrays(s)
		var p: PackedVector3Array = streams[Mesh.ARRAY_VERTEX]
		var n: PackedVector3Array = streams[Mesh.ARRAY_NORMAL]
		var deltas := shape.surface_get_blend_shape_arrays(s)
		var table := PackedFloat32Array()
		table.resize(p.size() * 2)
		for j in p.size():
			var prev := payload.size()
			for slot in deltas.size():
				var dp: Vector3 = deltas[slot][Mesh.ARRAY_VERTEX][j] - p[j]
				var dn: Vector3 = deltas[slot][Mesh.ARRAY_NORMAL][j] - n[j]
				if dp.length_squared() < 1e-12 and dn.length_squared() < 1e-8:
					continue
				payload.append(Color(_half(dp.x), _half(dp.y), _half(dp.z), slot))
				payload.append(Color(_half(dn.x), _half(dn.y), _half(dn.z), 0.0))
			table[2 * j] = prev / 2
			table[2 * j + 1] = (payload.size() - prev) / 2
		all.append(table)
	var rows := maxi(1, (payload.size() + Shape.WIDTH - 1) / Shape.WIDTH)
	payload.resize(Shape.WIDTH * rows)
	var im := Image.create_from_data(Shape.WIDTH, rows, false, Image.FORMAT_RGBAF, payload.to_byte_array())
	im.convert(Image.FORMAT_RGBAH)
	all.append(im.get_data())
	return all
