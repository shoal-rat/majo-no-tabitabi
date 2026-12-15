extends RefCounted
## Dense tree blocks used to span the full 256 m stream tile. A single
## crown inside the frustum submitted the entire tile into several sun
## cascades. Partition only heavy blocks and keep original, sorted indices
## so felling, charring and rewind always address the same tree.
const MIN_TREES := 120
const STRIDE := 20


static func split(buf: PackedFloat32Array, source_ids := PackedInt32Array()) -> Array:
	var count := buf.size() / STRIDE
	if count < MIN_TREES or count * STRIDE != buf.size():
		return []
	var lo := Vector2(INF, INF)
	var hi := Vector2(-INF, -INF)
	for i in count:
		var q := Vector2(buf[i * STRIDE + 3], buf[i * STRIDE + 11])
		lo = lo.min(q)
		hi = hi.max(q)
	var span := hi - lo
	var bins := 4 if count >= 540 else (3 if count >= 270 else 2)
	var nx := mini(bins, maxi(1, floori(span.x / 48.0)))
	var nz := mini(bins, maxi(1, floori(span.y / 48.0)))
	if nx == 1 and nz == 1:
		return []
	var scale := Vector2(nx, nz) / span.max(Vector2.ONE)
	var groups: Array[PackedInt32Array] = []
	for i in nx * nz:
		groups.append(PackedInt32Array())
	for i in count:
		var x := mini(nx - 1, int((buf[i * STRIDE + 3] - lo.x) * scale.x))
		var z := mini(nz - 1, int((buf[i * STRIDE + 11] - lo.y) * scale.y))
		groups[z * nx + x].append(i)
	var out := []
	for ids in groups:
		if ids.is_empty():
			continue
		var data := PackedFloat32Array()
		for j in ids.size():
			var start := ids[j] * STRIDE
			data.append_array(buf.slice(start, start + STRIDE))
			if not source_ids.is_empty():
				ids[j] = source_ids[ids[j]]
		out.append([data, ids])
	return out


## The stream index is stable even if Godot renames same-name siblings.
static func slot(node: MultiMeshInstance3D, total: int, index: int) -> int:
	if not node.has_meta("tree_ids"):
		return index if node.multimesh.instance_count == total else -1
	if int(node.get_meta("tree_count")) != total:
		return -1
	var ids: PackedInt32Array = node.get_meta("tree_ids")
	var i := ids.bsearch(index)
	return i if i < ids.size() and ids[i] == index else -1


static func tag(node: MultiMeshInstance3D, ids: PackedInt32Array, total: int) -> void:
	if not ids.is_empty():
		node.set_meta("tree_count", total)
		node.set_meta("tree_ids", ids)
