extends RefCounted
## The footpaths (systems/world/trails.gd, tools/map/gen-trails.mjs): they stay on dry land and off cliffs, hang together
## with the road, wear the ground under them, and no tree stands in the way.

const Woods := preload("res://systems/world/woods.gd")


func run(t) -> void:
	await t.boot()
	var g = t.root.get_node("G")
	var w = g.sys("world")
	var T = w._mp.trails
	var total := 0.0
	var wet := []
	var steep := []
	var points: PackedVector2Array = []
	for l: Dictionary in T.lines:
		total += l.len
		if l.over:
			continue
		var pts: PackedVector2Array = l.pts
		for i in range(1, pts.size()):
			var n := ceili(pts[i - 1].distance_to(pts[i]) / 4.0)
			for q in n:
				var p := pts[i - 1].lerp(pts[i], float(q) / n)
				points.append(p)
				if w.terrain_top_at(p.x, p.y) < 0.25:
					wet.append("%s %s" % [l.id, p])
				if (w.ground_normal(p.x, p.y) as Vector3).y < 0.62:
					steep.append("%s %s" % [l.id, p])
	t.ok(T.lines.size() > 60 and total > 20000.0, "%d footpaths, %.1f km" % [T.lines.size(), total / 1000.0])
	t.ok(wet.is_empty(), "they stay out of the water (%s)" % ", ".join(wet.slice(0, 4)))
	t.ok(steep.size() < points.size() / 100, "and off the cliffs (%d of %d: %s)" % [steep.size(), points.size(), ", ".join(steep.slice(0, 3))])
	# what the ground shaders read under them
	var img: Image = w._data_tex.get_image()
	var worn := 0
	for p in points:
		worn += int(img.get_pixel(int((p.x + 2560.0) / 2.0), int((p.y + 2560.0) / 2.0)).g < 2.2)   # 0.2 + half a texel's diagonal + what the lines are simplified by
	t.ok(worn == points.size(), "the ground under them is worn (%d of %d)" % [worn, points.size()])
	_joined(t, T)
	# no trunk stands in one
	var cells := {}
	for p in points:
		cells.get_or_add(Vector2i((p / 8.0).floor()), []).append(p)
	var stood := []
	for key: String in w.woods._chunks:
		for proto: String in w.woods._chunks[key]:
			if Woods.BUSH.has(proto):
				continue
			for p: Vector3 in w.woods._rows(w, key, proto):
				if is_nan(p.z):
					continue
				var at := Vector2(p.x, p.z)
				var c := Vector2i((at / 8.0).floor())
				for i in range(-1, 2):
					for j in range(-1, 2):
						for q: Vector2 in cells.get(c + Vector2i(i, j), []):
							if q.distance_to(at) < 1.3 and not stood.has(at):
								stood.append(at)
	t.ok(stood.size() < 12, "no planted trunk stands in the way (%d: %s)" % [stood.size(), stood.slice(0, 3)])
	_furniture(t, g, w, T, points)



## Every piece leads, over other pieces, to the road.
func _joined(t, T) -> void:
	var near := func(p: Vector2, pts: PackedVector2Array, reach: float) -> bool:
		for i in range(1, pts.size()):
			if Geometry2D.get_closest_point_to_segment(p, pts[i - 1], pts[i]).distance_to(p) < reach:
				return true
		return false
	var rows: Array = T.lines
	var seen := {}
	var open := []
	var W = JSON.parse_string(FileAccess.get_file_as_string("res://assets/world/anchors.json"))
	for r: Dictionary in W.roads:
		var pts: PackedVector2Array = []
		for q in r.pts:
			pts.append(Vector2(q[0], q[1]) if q is Array else Vector2(q.x, q.z))
		for i in rows.size():
			if not seen.has(i) and (near.call(rows[i].pts[0], pts, 12.0) or near.call(rows[i].pts[rows[i].pts.size() - 1], pts, 12.0)):
				seen[i] = true
				open.append(i)
	while open.size():
		var i: int = open.pop_back()
		var a: PackedVector2Array = rows[i].pts
		for k in rows.size():
			if seen.has(k):
				continue
			var b: PackedVector2Array = rows[k].pts
			if near.call(b[0], a, 26.0) or near.call(b[b.size() - 1], a, 26.0) or near.call(a[0], b, 26.0) or near.call(a[a.size() - 1], b, 26.0):
				seen[k] = true
				open.append(k)
	var lost := []
	for i in rows.size():
		if not seen.has(i):
			lost.append(rows[i].id)
	t.ok(lost.size() <= 3, "they hang together with the road (%s)" % ", ".join(lost))


## Finger posts and steps (systems/regions/paths.gd).
func _furniture(t, g, w, T, points: PackedVector2Array) -> void:
	var R = g.sys("regions")
	R.settle()
	var P = R.paths
	t.ok(P.posts.size() > 40, "%d finger posts" % P.posts.size())
	var off := []
	var mute := []
	for p: Dictionary in P.posts:
		var near := 1e9
		for q in points:
			near = minf(near, q.distance_to(Vector2(p.x, p.z)))
		var over := 1e9                                   # beside a walk of boards it may stand in the wet
		for l: Dictionary in w._mp.trails.lines:
			if l.over:
				for i in range(1, l.pts.size()):
					over = minf(over, Geometry2D.get_closest_point_to_segment(Vector2(p.x, p.z), l.pts[i - 1], l.pts[i]).distance_to(Vector2(p.x, p.z)))
		if over > 1.0 and over < 6.0:
			continue
		if near < 1.0 or near > 9.0 or w.terrain_top_at(p.x, p.z) < 0.4:
			off.append("(%.0f, %.0f) %.1f m" % [p.x, p.z, near])
		for b: Array in p.boards:
			var said: String = P.words(b)
			if said.contains("regions.") or said.contains("gameplay.") or said.length() > 13:
				mute.append(said)
	t.ok(off.is_empty(), "beside a path, out of the way (%s)" % ", ".join(off.slice(0, 4)))
	t.ok(mute.is_empty(), "every board has a name and a distance (%s)" % ", ".join(mute.slice(0, 4)))
	t.eq(P._numeral(1200), "一千二百", "numbers as carved")
	t.eq(P._numeral(350), "三百五十", "numbers as carved, two places")
	t.ok(P.steps > 100 and P.steps < 9000, "%d steps on the steep parts" % P.steps)
	var one: Dictionary = P.posts[0]
	P._t = 0.0
	P.tick(0.1, Vector3(one.x + 2.0, 0.0, one.z))
	var lit := 0
	for n: Label3D in P._labels:
		if n.visible and n.global_position.distance_to(Vector3(one.x, w.height_at(one.x, one.z) + 1.8, one.z)) < 1.6:
			lit += 1
	t.eq(lit, one.boards.size() * 2, "the post beside her can be read from both sides")
