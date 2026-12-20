extends RefCounted

const TreeBlocks := preload("res://systems/world/tree_blocks.gd")


func run(t) -> void:
	await t.boot()
	var g = t.root.get_node("G")
	var w = g.sys("world")
	var trees = g.sys("craft").trees
	var sample := PackedFloat32Array()
	var ids := PackedInt32Array()
	for i in 321:
		var x := 20.0 * (i % 12)
		var z := 8.0 * (i / 12)
		ids.append(i * 2 + 5)
		sample.append_array([1, 0, 0, x, 0, 1, 0, i, 0, 0, 1, z, 0, 0, 0, 0, 0, 0, 0, 0])
	var n := 0
	var ok := true
	for group in TreeBlocks.split(sample, ids):
		for j in group[1].size():
			n += 1
			ok = ok and ids[int(group[0][j * 20 + 7])] == group[1][j]
	t.ok(ok and n == 321, "spatial subdivision preserves the sparse indices after road and building cuts")
	# The original correction removed birch 13 and the neighbouring broadleaf
	# collision, but retained both as harvestable and made birch 14 unaddressable.
	var survivors := {}
	for tree in trees._chunk("1_9"):
		survivors[tree.id] = tree
	t.ok(not survivors.has("1_9:flora_birch:13"), "no ghost tree on the cleared footprint")
	t.ok(survivors.has("1_9:flora_birch:14"), "the next tree keeps its saved identity")
	t.ok(survivors.has("1_9:flora_broad5:0"), "the overlapping neighbour survives")
	var xz := Vector2(-2175.242, -218.158)
	var near := false
	var removed := true
	for c in w.placed_cylinders("1_9", _cylinders(w, "1_9")):
		var at := Vector2(c[0], c[3])
		if at.distance_to(xz) < 0.02:
			near = true
		if at.distance_to(Vector2(-2175.68, -218.11)) < 0.02:
			removed = false
	t.ok(near and removed, "only the removed tree lost its collider")
	var garden: Dictionary = trees.find(Vector3(2209, 0, 18), 0.03)
	t.ok(garden.get("id") == "18_10:flora_broad2:25", "the orchard appends after the original stream")
	if not garden.is_empty():
		w.settle(garden.xf.origin)
		t.ok(not trees._mmis(garden).is_empty(), "the orchard is addressable in the streamed meshes")
		var prior: bool = w.flooded
		var house = w._static["18_10"]
		var orchard = w._instances["18_10"]
		var shells = w._part_nodes["18_10"]
		for wet in [not prior, prior]:
			w.set_flooded(wet)
			w.settle(garden.xf.origin)
			var fruit: Dictionary = trees.find(Vector3(2209, 0, 18), 0.03)
			t.eq(fruit.get("id"), garden.id, "same harvest address after a distant flood")
			t.ok(house == w._static["18_10"] and orchard == w._instances["18_10"]
				and shells == w._part_nodes["18_10"], "no blank frame in the village")
			t.ok(shells.has_node("shell_4") and not trees._mmis(garden).is_empty(),
				"the original window fittings and fruit trees remain addressable")
			var solid := false
			for c in w.placed_cylinders("18_10", _cylinders(w, "18_10")):
				if absf(c[0]-2209.0)<0.02 and absf(c[3]-18.0)<0.02:
					solid = true
			t.ok(solid, "the orchard trunk keeps its collider")
	# Frostwatch's last turn had two complete crowns reaching across
	# the stamp. The two trees keep their harvest/save IDs, not only
	# their rendered trunks. Allow for the width of the sprays.
	var sentries := {
		"11_7:flora_pine3:402": 8.2, "11_7:flora_pine2:378": 7.8, "11_7:flora_pine3:350": 3.7,
	}
	var last: PackedVector3Array = g.sys("windbells").routes[1].path
	for tree in trees._chunk("11_7"):
		if not sentries.has(tree.id):
			continue
		var point := Vector2(tree.x, tree.z)
		var below := INF
		for i in range(1, last.size()):
			var start := Vector2(last[i - 1].x, last[i - 1].z)
			var end := Vector2(last[i].x, last[i].z)
			below = minf(below, point.distance_to(Geometry2D.get_closest_point_to_segment(point, start, end)))
		t.ok(below > sentries[tree.id] + 1.0, "daylight over the last snow stakes for " + tree.id)
		t.ok(absf(w.height_at(tree.x, tree.z) - tree.y) < 0.6, "root still in the ground")
		sentries.erase(tree.id)
	t.ok(sentries.is_empty(), "keep the snow trees and their saved identities")
	# Cross-check rendered height against both caps, not just the XZ footprint.
	for key in ["1_9", "3_10", "4_10", "6_7", "10_7", "11_7", "13_9", "18_10"]:
		var occupied := {}
		for c in w.placed_cylinders(key, _cylinders(w, key)):
			if c[5] == w._flora_tag and c[6] == 0:
				occupied[Vector2i(roundi(c[0] * 10), roundi(c[3] * 10))] = c
		var missed := 0
		for tree in trees._chunk(key):
			var c := _closest(occupied, tree)
			if c.is_empty() or absf(c[1] + 1.0 - tree.y) > 0.03 or absf(c[2] - tree.h - tree.y) > 0.03:
				if missed < 2:
					print("[forest] ", tree.id, " ", tree.xf.origin, " ", tree.h, " ", c)
				missed += 1
		t.eq(missed, 0, "tree collider agreement in " + key)
		t.eq(occupied.size(), trees._chunk(key).size(), "no orphan collisions left in " + key)


func _cylinders(w, key: String) -> Array:
	return JSON.parse_string(FileAccess.get_file_as_string(w._col_path(key))).cyls


func _closest(grid: Dictionary, tree: Dictionary) -> Array:
	var cell := Vector2i(roundi(tree.x * 10), roundi(tree.z * 10))
	for i in range(-1, 2):
		for j in range(-1, 2):
			var c: Array = grid.get(cell + Vector2i(i, j), [])
			if not c.is_empty() and Vector2(c[0] - tree.x, c[3] - tree.z).length() < 0.02:
				return c
	return []
