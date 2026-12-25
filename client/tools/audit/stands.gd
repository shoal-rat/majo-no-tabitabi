extends RefCounted
## Every place of the island a player is sent to or drawn to: regions and their spots, sites, byways' people and things, camps,
## finger posts, anchors, waysides, landmarks, where the wind has signs. For the audits that go from place to place
## (wander.gd, things.gd, lens.gd): [[name, Vector2, radius], …], none nearer than 6 m to one before it, always in the same order.


static func places(g, W) -> Array:
	var got := []
	var seen := {}
	var put := func(what: String, x: float, z: float, r: float) -> void:
		var cell := Vector2i(roundi(x / 6.0), roundi(z / 6.0))
		if seen.has(cell) or absf(x) > 2540.0 or absf(z) > 2540.0:
			return
		seen[cell] = true
		got.append([what, Vector2(x, z), r])
	var R = g.sys("regions")
	for row: Dictionary in R.rows:
		for s: Dictionary in row.get("spots", []):
			put.call("region.%s.%s" % [row.id, s.id], s.x, s.z, 14.0)
		for tr: Dictionary in row.get("trails", []):
			var pts: Array = tr.get("pts", tr.get("points", []))
			for k in 4:
				if pts.size():
					var q = pts[int((k + 0.5) / 4.0 * pts.size())]
					put.call("region.%s.trail" % row.id, q[0], q[1], 10.0)
		for k in 5:
			var a: float = TAU * k / 5.0 + 0.4
			put.call("region.%s.%d" % [row.id, k], row.centre[0] + cos(a) * row.r * 0.55, row.centre[1] + sin(a) * row.r * 0.55, 24.0)
		put.call("region.%s.middle" % row.id, row.centre[0], row.centre[1], 20.0)
	for s: Dictionary in R.sites:
		put.call("site." + str(s.id), s.centre[0], s.centre[1], clampf(s.r * 0.8, 10.0, 34.0))
	for id: String in W.anchor_names():
		var a: Vector3 = W.anchor(id)
		put.call("anchor." + id, a.x, a.z, 14.0)
	var E = g.sys("combat").encounters
	for c in E.camps + E.elites:
		put.call("camp." + str(c.id), c.x, c.z, 14.0)
	for way: Dictionary in g.data("waysides", {}).get("WAYSIDES", []):
		put.call("way." + str(way.id), way.x, way.z, 14.0)
	var LM = g.sys("wilds").LM
	for id in LM:
		if LM[id] is Dictionary and LM[id].has("x"):
			put.call("lm." + str(id), LM[id].x, LM[id].z, 16.0)
	var Places = load("res://systems/byways/places.gd")
	for pack in ["people", "marks", "city", "coast", "middle", "west", "jobs"]:
		_dig(g.data("byways/" + pack, {}), "byway." + pack, Places, put)
	for sg: Dictionary in _json("res://data/map/trails.json").get("signs", []):
		put.call("post", sg.x, sg.z, 9.0)
	for tr: Dictionary in _json("res://data/map/trails.json").get("trails", []):
		var pts: Array = tr.pts
		for k in range(12, pts.size() - 6, 26):
			put.call("trail." + str(tr.id), pts[k][0], pts[k][1], 9.0)
	for sp in _json("res://data/winds.json").get("spots", []):
		if sp is Dictionary and sp.has("x"):
			put.call("wind", sp.x, sp.z, 14.0)
	return got


static func _json(path: String) -> Dictionary:
	var v = JSON.parse_string(FileAccess.get_file_as_string(path))
	return v if v is Dictionary else {}


## Every {p: …} | {lm: …} | {way: …} in the byways' data is a place somebody will go to.
static func _dig(v, what: String, Places, put: Callable) -> void:
	if v is Dictionary:
		if v.get("p") is Array or v.get("lm") is String or v.get("way") is String:
			var at: Vector3 = Places.at(v)
			if at.is_finite():
				put.call(what, at.x, at.z, 9.0)
			return
		for k in v:
			var id := str(v.id) if v.get("id") is String else str(k)
			_dig(v[k], what + "." + id if what.count(".") < 2 else what, Places, put)
	elif v is Array:
		for w in v:
			_dig(w, what, Places, put)


## What a query has hit, so that the place can be found again: node path, or whose body of the world it is, and the shape.
static func name_of(g, h: Dictionary) -> String:
	var W = g.sys("world")
	var c = h.get("collider")
	var s := ""
	if c is Node:
		s = str(c.get_path()).trim_prefix("/root/").right(80)
	elif c != null:
		s = str(c)
	var rid = h.get("rid")
	if rid is RID and rid.is_valid():
		if s == "":
			for table in [["bake ", W._bodies], ["low walls ", W._low], ["shell ", W._city_shells]]:
				for k in table[1]:
					var own = table[1][k]                    # one body, or the pieces of a town's shell
					if rid in own if own is Array else own == rid:
						s = table[0] + str(k)
			for k in W._tiles:
				if W._tiles[k].body == rid:
					s = "land"
		var i := int(h.get("shape", 0))
		if s != "land" and i < PhysicsServer3D.body_get_shape_count(rid):
			s += " #%d:%d" % [i, PhysicsServer3D.shape_get_type(PhysicsServer3D.body_get_shape(rid, i))]
	return s
