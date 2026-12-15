extends RefCounted
## The 3D bake addresses a tree by source index. The collision bake
## doesn't have that index or the species, only its millimetre centre.
## Link both at load with the centimetre coordinates in world_fixes.
const EPS := 0.02
var _tiles := {}


func add(key: String, row: Dictionary) -> void:
	var p := Vector2(row.at[0], row.at[1])
	var grid: Dictionary = _tiles.get_or_add(key, {})
	# An anchor on a cell edge must match from either side after rounding.
	for x in range(floori(p.x - EPS), floori(p.x + EPS) + 1):
		for z in range(floori(p.y - EPS), floori(p.y + EPS) + 1):
			grid.get_or_add(Vector2i(x, z), []).append(row)


func has(key: String) -> bool:
	return _tiles.has(key)


func _find(grid: Dictionary, x: float, z: float, proto := "") -> Dictionary:
	var rows = grid.get(Vector2i(floori(x), floori(z)))
	if rows:
		for f in rows:
			if not proto.is_empty() and f.proto != proto:
				continue
			if Vector2(x - f.at[0], z - f.at[1]).length_squared() <= EPS * EPS:
				return f
	return {}


func displacement(W, f: Dictionary) -> Vector3:
	var d := Vector3(f.offset[0], f.offset[1], f.offset[2])
	if f.get("ground", false):
		d.y += W.height_at(f.at[0] + d.x, f.at[1] + d.z) - W.height_at(f.at[0], f.at[1])
	return d


## Compact in place, carrying stable indices past any earlier patch drops.
func place(W, key: String, proto: String, buf: PackedFloat32Array, stride: int, ids: PackedInt32Array) -> void:
	var grid: Dictionary = _tiles[key]
	var n := 0
	for i in ids.size():
		var o := i * stride
		var f := _find(grid, buf[o + 3], buf[o + 11], proto)
		if not f.is_empty():
			if not f.has("offset"):
				continue
			var d := displacement(W, f)
			buf[o + 3] += d.x
			buf[o + 7] += d.y
			buf[o + 11] += d.z
		if n != i:
			for j in stride:
				buf[n * stride + j] = buf[o + j]
			ids[n] = ids[i]
		n += 1
	ids.resize(n)
	buf.resize(n * stride)


func collider(W, key: String, c: Array) -> Array:
	var f := _find(_tiles[key], c[0], c[3])
	if f.is_empty():
		return c
	if not f.has("offset"):
		return []
	var d := displacement(W, f)
	var out := c.duplicate()
	out[0] += d.x
	out[1] += d.y
	out[2] += d.y
	out[3] += d.z
	return out
