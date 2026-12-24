extends RefCounted
## The small things beside the paths (systems/regions/wayside.gd, docs/systems/regions.md "Waysides"): six kinds, four of
## each, and eight fires. They stand on even ground, cost little, and each can be done and stays done.

const KINDS := {"kite": 4, "scarecrow": 4, "season_door": 4, "old_sky": 4, "hum_stone": 4, "milestone": 4, "fireside": 8}
const Sitting := preload("res://systems/campfire/sitting.gd")


func run(t) -> void:
	await t.boot()
	var g = t.root.get_node("G")
	var R = g.sys("regions")
	t.ok(R != null and R.ready_ok, "the regions system is up")
	if R == null:
		return
	R.settle()
	R.set_process(false)                                     # she stays at home: nothing may be put away behind her back
	await _waysides(t, g, R)
	R.set_process(true)


## As the game does each frame: what moves even from afar, then what lives when she is near.
func _live(R, p, seconds: float, her: Vector3) -> void:
	R._her = her
	for i in int(seconds * 30.0):
		p.drift(1.0 / 30.0)
		p.tick(1.0 / 30.0, her)


func _floor(W, x: float, z: float, from: float) -> float:
	var q := PhysicsRayQueryParameters3D.create(Vector3(x, from, z), Vector3(x, from - 90.0, z), 1)
	var hit: Dictionary = W.get_viewport().world_3d.direct_space_state.intersect_ray(q)
	return hit.position.y if hit else -1e9


func _waysides(t, g, R) -> void:
	var W = g.sys("world")
	var kinds := {}
	var far_tris := 0
	for id: String in R.places:
		var p = R.places[id]
		if not KINDS.has(p.tongue):                          # (others that share the base have tests of their own)
			continue
		if not kinds.has(p.tongue):
			kinds[p.tongue] = []
			kinds[p.tongue].resize(KINDS[p.tongue])
		kinds[p.tongue][p.k_] = p
		far_tris += p.tris
	t.eq(kinds.size(), KINDS.size(), "every kind of small thing beside the paths is there")
	t.ok(far_tris < 330000, "all of them from afar: %d triangles in the whole land" % far_tris)
	for kind: String in kinds:
		var four: Array = kinds[kind]
		t.ok(not four.has(null), "%s: %d of them" % [kind, four.size()])
		t.ok(g.has_text("regions.%s.meet" % kind) and g.has_text("regions.%s.all" % kind), kind + " has its first and its last line")
		var bad: Array = []
		for p in four:
			R.settle(p.foot + Vector3(0, 0, 1400.0))
			var seen := Vector2i(p.draws, p.tris)
			R.settle(p.foot)
			var fixed := 0
			var most := 0
			for mi in p.near_root.get_children():
				if mi is MeshInstance3D and mi.mesh:
					fixed += 1
					most += mi.mesh.surface_get_array_index_len(0) / 3
			var rise := 0.0
			for i in 12:
				var a := TAU * i / 12.0
				rise = maxf(rise, absf(W.height_at(p.foot.x + cos(a) * 2.0, p.foot.z + sin(a) * 2.0) - p.foot.y))
			if p.near_state != 2 or not p.awake or seen.x > 4 or seen.y > 12000 or fixed > 14 or most > 60000 or p.tris - seen.y - most > 26000 or rise > 0.9 or p.foot.y < 1.0 or absf(p.foot.y - W.height_at(p.foot.x, p.foot.z)) > 0.02:
				bad.append("%s far %d/%d near %d/%d all %d rise %.2f y %.1f" % [p.id, seen.x, seen.y, fixed, most, p.tris, rise, p.foot.y])
			p.state().clear()
			p.begin()
		t.ok(bad.is_empty(), "%s: on even ground, small and light (%s)" % [kind, "; ".join(bad)])
		await call("_" + kind, t, g, R, four)
		for p in four:
			p.state().clear()
			p.begin()


func _kite(t, _g, R, four: Array) -> void:
	for p in four:
		R.settle(p.foot)
		t.eq(p.mode, p.STUCK, p.id + " hangs in its tree")
		t.ok(p._hot[0].o.broom and p._hot[0].o.pos.distance_to(p._caught) < 0.1, "from the saddle she can take it out of the crown")
		var from: Vector3 = p.foot + Vector3(0, 1, 0)
		var to := Vector2(p._caught.x - from.x, p._caught.z - from.z).normalized()
		p._cast({"spell": "wind", "pos": from, "dir": Vector3(-to.x, 0, -to.y), "team": "player"})
		t.ok(p._shook == 0.0, "a gust the other way does nothing")
		for i in 2:
			p._cast({"spell": "wind", "pos": from, "dir": Vector3(to.x, 0, to.y), "team": "player"})
		t.eq(p.mode, p.FALLING, "two gusts from the post shake it loose")
		_live(R, p, 3.3, p.foot)
		t.ok(p.mode == p.LOOSE and p.pos.distance_to(p.foot) < 2.6, "it comes down beside the post")
		p._launch()
		_live(R, p, 6.8, p.foot)
		t.ok(p.mode == p.FLYING and p.state().get("done", false), "it is up")
		var least := INF
		var most := 0.0
		for i in 240:
			_live(R, p, 0.25, p.foot)
			least = minf(least, p.pos.y - R.W.height_at(p.pos.x, p.pos.z))
			most = maxf(most, p.pos.distance_to(p.foot))
		t.ok(least > 14.0 and most < float(p.HIGH[p.k_]) + 7.0, "it stays aloft (%.1f m over the ground at least, %.1f m of string at most)" % [least, most])
		p._tug()
		_live(R, p, 1.3, p.foot)
		t.ok(p._loop > 0.0, "a pull makes it loop")
		_live(R, p, 2.0, p.foot)
		p.begin()
		t.eq(p.mode, p.FLYING, "it is still up another day")


func _scarecrow(t, _g, R, four: Array) -> void:
	for p in four:
		R.settle(p.foot)
		var d: float = p.lies.distance_to(p.foot)
		t.ok(d > 30.0 and d < 62.0 and p.lies.y > 1.0, "%s: its thing lies %d m away" % [p.id, int(d)])
		_live(R, p, 8.0, p.foot + Vector3(3, 0, 0))
		var arm: Vector3 = p._figure.transform.basis.x
		t.ok(Vector2(arm.x, arm.z).normalized().dot(Vector2(p.lies.x - p.foot.x, p.lies.z - p.foot.z).normalized()) > 0.985, "its arm points there")
		p._pick()
		t.eq(p.mode, p.CARRIED, "picked up")
		_live(R, p, 1.0, p.foot)
		p._give()
		t.ok(p.mode == p.WORN and p.state().get("done", false), "and given back")
		_live(R, p, 0.5, p.foot)
		t.ok(p._thing.transform.origin.distance_to(p.foot) < 2.4, "it wears it")
	t.eq(four[0].kin(), 4, "all four are dressed")
	t.ok(four[0]._brother() == Vector3.INF, "and point at nobody any more")


## The view the place has in mind is free, something grows there at its hour, two a day, and her map knows the fire.
func _fireside(t, g, R, eight: Array) -> void:
	var F = g.sys("campfire")
	F.start()
	var W = g.sys("world")
	var sky = g.sys("sky")
	var sv = g.sys("save")
	var B = g.sys("byways")
	var P = g.sys("player")
	var was := [P.pos, sky.hour(), float(B.bstate().slept)]
	for p in eight:
		P.teleport(p.foot + Vector3(1.7, 0.2, -2.6))
		await W.settle(P.pos)
		R.settle(p.foot)
		for i in 20:
			await t.physics_frame
		var here: Array = F.spots.filter(func(s): return s.id == p.id)
		t.eq(here.size(), 1, p.id + ": she can sit down at it")
		t.ok(p.k_ == 0 or g.has_text("regions.fireside.meet.%d" % p.k_), p.id + ": it has a first line of its own")
		if here.is_empty():
			continue
		var S = Sitting.new(F, here[0])
		S._choose()
		t.ok(absf(angle_difference(S.b.get_euler().y, float(p.row.yaw))) < 0.01 and S._side == 1.0 and W.fit(S.seat, 0.35, 1.3) and S._eye[0].distance_to(p.foot) > 4.4,
			"%s: the seat and the view are free (turned %.2f, the camera %.1f m off)" % [p.id, angle_difference(S.b.get_euler().y, float(p.row.yaw)), S._eye[0].distance_to(p.foot)])
		var what := "sunseed" if p.k_ % 2 else "glowshroom"
		sky.set_hour(12.0 if p.k_ % 2 == 0 else 23.0)
		await _light(t)
		t.ok(not p._ripe(), "%s: at the wrong hour there is nothing to pick" % p.id)
		sky.set_hour(23.0 if p.k_ % 2 == 0 else 12.0)
		await _light(t)
		var had: int = sv.item_count(what)
		p._gather()
		t.eq(sv.item_count(what), had + 2, "%s: two of %s" % [p.id, what])
		p._gather()
		t.eq(sv.item_count(what), had + 2, "%s: not twice a day" % p.id)
		B.bstate().slept = float(B.bstate().slept) + 1440.0
		t.ok(p._ripe(), "%s: they grow again" % p.id)
		sv.add_item(what, -2)
		p.state()["met"] = true
		t.ok(g.sys("wilds").markers().any(func(m): return m.get("icon") == "fire" and is_equal_approx(m.x, p.foot.x)), p.id + ": her map knows it")
		g.emit("campfire:sit", {"id": p.id, "kind": "wayside"})
		t.ok(p.state().get("done", false), p.id + ": sat down at")
	t.eq(eight[0].kin(), 8, "all eight")
	B.bstate().slept = was[2]
	sky.set_hour(was[1])
	P.teleport(was[0])


func _light(t) -> void:
	for i in 4:
		await t.process_frame


func _season_door(t, _g, R, four: Array) -> void:
	for p in four:
		R.settle(p.foot)
		for z: float in [1.2, 0.4, -0.4, -1.2]:
			p.tick(0.1, p.foot + p.b * Vector3(1.6, 0.0, z))
		t.ok(p._left <= 0.0, p.id + ": going round it does nothing")
		for z: float in [1.2, 0.4, -0.4, -1.2]:
			p.tick(0.1, p.foot + p.b * Vector3(0.1, 0.1, z))
		t.ok(p._left > 0.0 and p.state().get("done", false), "going through it does")
		R._her = p.foot
		p.drift(0.1)
		t.ok(p._with != null and p._with.visible and int(p._with.material_override.get_shader_parameter("season")) == p.k_, "its season comes along")
		for i in 3:
			p.settle_shape()
			await t.physics_frame
		var clear: float = _floor(R.W, p.foot.x, p.foot.z, p.foot.y + 1.5) - p.foot.y
		t.ok(clear > 0.05 and clear < 0.2, "nothing stands in the opening but the sill (%.2f m)" % clear)
	_live(R, four[3], 50.0, four[3].foot + Vector3(30, 0, 0))
	t.ok(not four[3]._with.visible, "and leaves her in the end")


func _old_sky(t, _g, R, four: Array) -> void:
	for p in four:
		R.settle(p.foot)
		var out: Array = []
		for i in 24:
			var a := TAU * i / 24.0
			var r: float = p.WIDE[p.k_]
			if R.W.height_at(p.foot.x + cos(a) * (r + 0.6), p.foot.z + sin(a) * (r + 0.6)) < p.level - 0.75:
				out.append(i)
		t.ok(out.size() < 3, "%s: the bank holds the water (%d of 24 low)" % [p.id, out.size()])
		p._touch()
		_live(R, p, 5.0, p.foot + Vector3(0, 0, 4))
		t.ok(p.state().get("done", false) and p._star < 0.0, "a star comes up to her")


func _hum_stone(t, _g, R, four: Array) -> void:
	for p in four:
		R.settle(p.foot)
		var z: Vector3 = p.b.z
		var x: Vector3 = p.b.x
		p._cast({"spell": "wind", "pos": p.hole + x * 6.0, "dir": -x, "team": "player"})
		t.ok(p._song < 0.0, p.id + ": a gust against its edge does nothing")
		p._cast({"spell": "wind", "pos": p.hole + z * 8.0 + x * 4.0, "dir": -z, "team": "player"})
		t.ok(p._song < 0.0, "nor one that goes past it")
		p._cast({"spell": "wind", "pos": p.hole + z * 8.0, "dir": -z, "team": "player"})
		t.ok(p._song >= 0.0, "through the hole it sings")
		_live(R, p, p.Song.seconds(p.k_) + 2.0, p.foot)
		t.ok(p.state().get("done", false) and p._song < 0.0, "its line, and it is woken")
	var last = four[2]
	R.settle(last.foot)
	last._listen()
	var time := 0.0
	var heard := {}
	while last._song >= 0.0 and time < 60.0:
		heard[last._line] = true
		_live(R, last, 0.25, last.foot)
		time += 0.25
	t.ok(heard.size() == 4 and time > 14.0 and time < 24.0, "when all four are woken each sings the whole tune (%d lines, %.1f s)" % [heard.size(), time])


func _milestone(t, g, R, four: Array) -> void:
	for p in four:
		R.settle(p.foot)
		var said: Array = p.talk()
		var raw: Array = []
		var labels := {"end": true}
		for l: Dictionary in said:
			if l.has("label"):
				labels[l.label] = true
		for l: Dictionary in said:
			if str(l.text) == "" or str(l.text).contains("regions.") or str(l.text).contains("{"):
				raw.append(l.text)
			if l.has("goto") and not labels.has(l["goto"]):
				raw.append("no " + str(l["goto"]))
			for c: Dictionary in l.get("choices", []):
				if str(c.text).contains("regions.") or not labels.has(c["goto"]):
					raw.append(c.text)
		t.ok(raw.is_empty() and said.size() >= 10, "%s has something to say (%d lines; %s)" % [p.id, said.size(), ", ".join(raw)])
		t.ok(g.has_text("story.name.milestone_%d" % p.k_), "and a name")
		var n: Dictionary = p.unseen()
		var r: Array = p.road()
		t.ok(not n.is_empty() and str(n.what) != "" and r.size() == 2, "it knows what is near (%s %s %s) and where the road goes (%s, %s)" % [n.get("dir"), n.get("n"), n.get("what"), r[0].what if r.size() else "", r[1].what if r.size() > 1 else ""])
	var one = four[0]
	t.eq(one._way_to(Vector2(one.foot.x + 75.0, one.foot.z)).dir, "东", "east is east")
	t.eq(one._way_to(Vector2(one.foot.x - 300.0, one.foot.z - 300.0)).dir, "西北", "north-west is north-west")
	t.eq(one._mail(), -1, "nobody has a word for it yet")
	one.state()["sent"] = true
	t.eq(four[1]._mail(), 0, "the eldest's word is for the second")
	var greeted: Array = four[1].talk()
	t.ok(str(greeted[0].who) == "elaina" and str(greeted[1].text) == g.t("regions.milestone.got0"), "she passes it on before she asks")
	one.state()["asked"] = one._today()
	t.ok(one.talk().is_empty(), "one answer a day")
	one.state()["asked"] = one._today() - 1
	t.ok(one.talk().size() > 5, "and another the next")
