@tool
extends RefCounted
## The supporting cast combines several swept pieces into each material.
## Recover the separate panels without using the importer's vertex order.
static func labels(n: int, index: PackedInt32Array) -> PackedInt32Array:
	var parent := PackedInt32Array()
	parent.resize(n)
	for i in parent.size():
		parent[i] = i
	for j in range(0, index.size(), 3):
		var root := _root(parent, index[j])
		parent[_root(parent, index[j + 1])] = root
		parent[_root(parent, index[j + 2])] = root
	for i in n:
		parent[i] = _root(parent, i)
	return parent


static func panels(a: Array) -> Array:
	var tag := labels(a[Mesh.ARRAY_VERTEX].size(), a[Mesh.ARRAY_INDEX])
	var groups := {}
	for i in tag.size():
		if not groups.has(tag[i]):
			groups[tag[i]] = []
		groups[tag[i]].append(i)
	return groups.values()


static func _root(parent: PackedInt32Array, i: int) -> int:
	while parent[i] != i:
		i = parent[i]
	return i
