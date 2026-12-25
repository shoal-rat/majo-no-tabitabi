extends RefCounted
## Where the trees stand (systems/world/woods.gd, tools/map/gen-woods.mjs): every stem has one collider and one number,
## nothing grows on a road, in a story place, in water or on a cliff, woods are stands and not a mixture, and a planted
## tree can be felled and brought back like any other.

const Woods := preload("res://systems/world/woods.gd")
const TreeKit := preload("res://systems/world/tree_kit.gd")
const SAMPLE := ["2_8", "4_8", "5_9", "7_9", "8_11", "9_8", "11_9", "12_9", "13_11", "14_8", "15_10", "17_8", "19_11", "6_12"]


func run(t) -> void:
	await t.boot()
	var g = t.root.get_node("G")
	var w = g.sys("world")
	var plan = w.woods
	t.ok(plan.ok and plan._chunks.size() > 100, "the plan is laid over the bake")
	var floor := Woods.floor_image()
	t.ok(floor != null and floor.get_width() == int(Woods._head.n), "with its forest floor")
	_colliders(t, w, g.sys("craft").trees)
	_ground(t, w, plan)
	_stands(t, w, plan)
	_felling(t, w, g.sys("craft").trees, plan)


func _colliders(t, w, trees) -> void:
	var odd := []
	var seen := 0
	for key: String in SAMPLE:
		if not w._cols.has(key):
			continue
		var stems := {}
		for c in w.placed_cylinders(key, JSON.parse_string(FileAccess.get_file_as_string(w._col_path(key))).cyls):
			if c[5] == w._flora_tag and c[6] == 0:
				stems[Vector2i(roundi(c[0] * 100), roundi(c[3] * 100))] = c
		var ids := {}
		for tree in trees._chunk(key):
			ids[tree.id] = true
			seen += 1
			var c: Array = []
			for i in [0, -1, 1]:
				for j in [0, -1, 1]:
					if c.is_empty():
						c = stems.get(Vector2i(roundi(tree.x * 100) + i, roundi(tree.z * 100) + j), [])
			if c.is_empty() or absf(c[1] + 1.0 - tree.y) > 0.03 or absf(c[2] - tree.h - tree.y) > 0.03:
				odd.append(tree.id)
		if stems.size() != trees._chunk(key).size() or ids.size() != stems.size():
			odd.append("%s: %d stems, %d trees, %d numbers" % [key, stems.size(), trees._chunk(key).size(), ids.size()])
	t.ok(seen > 2000 and odd.is_empty(), "each of %d trees has its own collider and number (%s)" % [seen, ", ".join(odd.slice(0, 4))])


func _ground(t, w, plan) -> void:
	var ways := []
	var falls := []
	var n := 0
	var field: PackedByteArray = FileAccess.get_file_as_bytes("res://assets/world/" + str(w._json("world.json", {}).terrain.data.file))
	var stems: PackedVector2Array = []
	for key: String in plan._chunks:
		for proto: String in plan._chunks[key]:
			for p: Vector3 in plan._rows(w, key, proto):
				if is_nan(p.z):
					continue
				n += 1
				var at := Vector2(p.x, p.z)
				if not Woods.BUSH.has(proto):
					stems.append(at)
				var k := (int((p.z + 2560.0) / 2.0) * 2560 + int((p.x + 2560.0) / 2.0)) * 8
				if field.decode_half(k + 2) < 3.6:
					ways.append(at)
				# firs and pines hold on to the mountains' flanks, broad crowns want a gentler slope
				var firm := 0.52 if TreeKit.row(TreeKit.species_of(proto)).get("evergreen", false) else 0.66
				if w.height_at(p.x, p.z) < 0.5 or (w.ground_normal(p.x, p.z) as Vector3).y < firm:
					falls.append(at)
	t.ok(n > 20000 and n < 75000 and ways.is_empty(), "%d plants keep off the roads (%s)" % [n, ways.slice(0, 3)])
	t.ok(falls.size() < n / 400, "and off cliffs and water (%d: %s)" % [falls.size(), falls.slice(0, 3)])
	var rows: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/regions.json"))
	var inside := []
	for id: String in rows:
		var r = rows[id]
		if r is Dictionary and r.has("open") and r.has("site") and not r.has("trees"):
			var at := Vector2(float(r.site[0]), float(r.site[1]))
			for q in stems:
				if q.distance_to(at) < float(r.open) * 0.8:
					inside.append(id)
	t.ok(inside.is_empty(), "and out of the circles that sites keep clear (%s)" % [inside.slice(0, 5)])
	var cells := {}
	for p in stems:
		cells.get_or_add(Vector2i((p / 8.0).floor()), []).append(p)
	var crowded := []
	for id: String in w._anchors:
		var a: Dictionary = w._anchors[id]
		var at := Vector2(float(a.x), float(a.z))
		var c := Vector2i((at / 8.0).floor())
		for i in range(-1, 2):
			for j in range(-1, 2):
				for p: Vector2 in cells.get(c + Vector2i(i, j), []):
					if p.distance_to(at) < 4.0:
						crowded.append(id)
	t.ok(crowded.is_empty(), "no planted stem stands in a story place (%s)" % ", ".join(crowded.slice(0, 4)))


## Twenty metres round a tree in a wood mostly hold its own kind; the bake's mixture gave a third.
func _stands(t, w, plan) -> void:
	var same := 0
	var all := 0
	for key: String in ["4_8", "5_8", "9_8", "12_9", "14_8", "3_9"]:
		var rows := []
		for proto: String in plan._chunks.get(key, {}):
			if not Woods.BUSH.has(proto):
				for p: Vector3 in plan._rows(w, key, proto):
					if not is_nan(p.z):
						rows.append([Vector2(p.x, p.z), TreeKit.species_of(proto).rstrip("0123456789")])
		for i in range(0, rows.size(), 9):
			for r in rows:
				if r[0] != rows[i][0] and (r[0] as Vector2).distance_squared_to(rows[i][0]) < 400.0:
					all += 1
					same += int(r[1] == rows[i][1])
	t.ok(all > 2000 and same > all * 0.5, "woods grow in stands (%d of %d neighbours alike)" % [same, all])


func _felling(t, w, trees, plan) -> void:
	var mine := {}
	for key: String in ["12_9", "13_9", "14_9", "9_9"]:
		for tree in trees._chunk(key):
			if int(str(tree.id).get_slice(":", 2)) >= Woods.OWN and tree.proto in ["flora_poplar", "flora_oak", "flora_broad5"]:
				mine = tree
				break
		if not mine.is_empty():
			break
	t.ok(not mine.is_empty(), "a planted tree is known to the axe")
	if mine.is_empty():
		return
	w.settle(mine.xf.origin)
	var now: Dictionary = trees.drawn(mine)
	t.ok(not now.is_empty() and (now.xf as Transform3D).is_equal_approx(mine.xf), "it is drawn where it can be felled")
	trees._hide(mine, true)
	t.ok((trees.drawn(mine).xf as Transform3D).basis.get_scale().y < 0.01, "it goes when it falls")
	trees._hide(mine, false)
	t.ok((trees.drawn(mine).xf as Transform3D).is_equal_approx(mine.xf), "and comes back when time turns")
