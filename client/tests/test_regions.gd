extends RefCounted
## The nine regions' places (systems/regions, docs/systems/regions.md): what stands in them stands on the ground, costs
## what it may, and can be done and saved.


func run(t) -> void:
	await t.boot()
	var g = t.root.get_node("G")
	var R = g.sys("regions")
	t.ok(R != null and R.ready_ok, "the regions system is up")
	if R == null:
		return
	R.settle()
	R.set_process(false)      # she stays at home while the checks go from place to place: nothing is put away behind their backs
	t.ok(R.places.size() >= 1, "places are built (%d)" % R.places.size())
	for r: Dictionary in R.rows:
		var id := str(r.id)
		t.ok(g.has_text("regions.name." + id) and g.has_text("regions.sub." + id), id + " has a name and a line under it")
		t.eq(R.at(float(r.centre[0]), float(r.centre[1])), id, id + ": its centre is its own ground")
	for id: String in R.places:
		var p = R.places[id]
		var c: Array = p.row.centre
		R.settle(Vector3(float(c[0]) + 2400.0 * (1.0 if float(c[0]) < 0.0 else -1.0), 60.0, float(c[1])))      # the last visit may have been next door
		var before: Vector2i = Vector2i(p.draws, p.tris)
		t.ok(p.draws <= 6 and p.tris <= 60000, "%s from afar: %d draws, %d triangles" % [id, p.draws, p.tris])
		R.settle(Vector3(float(c[0]), 60.0, float(c[1])))
		t.ok(p.near_state == 2 and p.awake, id + " wakes when she comes")
		var fixed := 0
		var most := 0
		for mi in p.near_root.get_children():
			if mi is MeshInstance3D and mi.mesh and mi.mesh.get_surface_count() > 0:
				fixed += 1
				most += mi.mesh.surface_get_array_index_len(0) / 3
		t.ok(fixed <= 20 and most <= (190000 if id == "organ_shore" else 170000),        # 650 m of cliff in eleven pieces, half of them out of sight
			 "%s up close: %d single meshes, %d triangles" % [id, fixed, most])
		t.ok(p.tris <= (400000 if id == "sky_stair" else 250000), "%s: %d triangles in %d draws round her with all that is sown" % [id, p.tris, p.draws])
		_sown(t, id, p, Vector3(float(c[0]), 60.0, float(c[1])))
		var shapes := 0
		for b in p.near_root.find_children("*", "CollisionShape3D", true, false):
			shapes += 1
		t.ok(shapes > 0, "%s has solid ground and walls (%d shapes)" % [id, shapes])
		if p.near_root.has_node("talus"):
			_slope(t, g, id, p.near_root.get_node("talus").mesh.surface_get_arrays(0))
		R.settle(Vector3(float(c[0]) + 2400.0 * (1.0 if float(c[0]) < 0.0 else -1.0), 60.0, float(c[1])))
		t.ok(p.near_state == 0 and p.near_root == null, id + " goes when she has left")
		t.eq(Vector2i(p.draws, p.tris), before, id + " leaves nothing behind")
	_pay(t, g, R)
	_airs(t, g, R)
	if R.places.has("sky_stair"):
		_stair(t, g, R)
	for s: Dictionary in R.sites:
		var id := str(s.id)
		if bool(s.get("named", false)):
			t.ok(g.has_text("regions.name." + id) and g.has_text("regions.sub." + id), id + " has a name and a line under it")
			t.eq(R.at(float(s.centre[0]), float(s.centre[1])), id, id + ": its centre is its own ground")
	if R.places.has("mirror_lake"):
		_lake(t, g, R)
	if R.places.has("rain_bridge"):
		await _rain(t, g, R)
	if R.places.has("gorge_bridge"):
		await _gorge(t, g, R)
	if R.places.has("blue_spring"):
		_spring(t, g, R)
	for id: String in ["home_cove", "lighthouse_cove", "west_cove", "cedar_cove", "silver_cove", "blossom_cove", "amber_cove", "downs_cove"]:
		if R.places.has(id):
			_beach(t, g, R, id)
			call("_" + id.trim_suffix("_cove"), t, g, R.places[id])
			R.places[id].state().clear()
			R.places[id].begin()
	R.set_process(true)


## A place's own task pays once, by its size; all of them together stay a side income.
func _pay(t, g, R) -> void:
	var sv = g.sys("save")
	var told: Array = []
	var fn := func(e): told.append(e)
	g.on("region:done", fn)
	var all := 0
	for row: Dictionary in R.rows + R.sites:
		var n: int = R.PAY["land" if not row.has("site") else ("site" if row.get("named", false) else "small")]
		all += int(row.get("pay", n))
	t.ok(all > 900 and all < 1200, "all places together pay %d stardust" % all)
	for id: String in ["hay_coast" if R.places.has("hay_coast") else str(R.rows[0].id), "blue_spring"]:
		if not R.places.has(id):
			continue
		var p = R.places[id]
		var was: Dictionary = p.state().duplicate(true)
		p.state().erase("done")
		var had: int = sv.item_count("stardust")
		p.done()
		p.done()
		var want: int = R.PAY.site if p.row.has("site") else R.PAY.land
		t.eq(sv.item_count("stardust") - had, want, id + ": its task pays once")
		t.ok(not told.is_empty() and told.back().id == id and int(told.back().pay) == want, id + ": and says so")
		sv.add_item("stardust", -want)
		p.state().clear()
		p.state().merge(was)
	g.off("region:done", fn)


## Of the sown plants only those stand in the world that can be seen from where the eye is.
func _sown(t, id: String, p, eye: Vector3) -> void:
	if p._cells.is_empty():
		return
	var wrong := []
	var up := 0
	for at: Vector3 in [eye, eye + Vector3(140, 0, 0), eye]:
		p.open_cells(at)
		up = 0
		for q: Array in p._cells:
			var off: float = at.distance_to(q[3])
			up += 1 if q[4] else 0
			if (off < float(q[2].to) + 24.0 and q[4] == null) or (off > float(q[2].to) + 48.0 and q[4] != null):
				wrong.append("%s %.0f m" % [q[0], off])
	t.ok(wrong.is_empty(), "%s: what is sown stands only within sight (%d of %d cells; %s)" % [id, up, p._cells.size(), wrong.slice(0, 3)])


## What lies at the walls' feet (systems/regions/talus.gd) leans on them: nothing hangs across a gap or stands free in the air.
func _slope(t, g, id: String, a: Array) -> void:
	var W = g.sys("world")
	var at: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var tri: PackedInt32Array = a[Mesh.ARRAY_INDEX]
	var free := []
	for i in range(0, tri.size(), 3):
		var m := (at[tri[i]] + at[tri[i + 1]] + at[tri[i + 2]]) / 3.0
		var held: bool = W.terrain_top_at(m.x, m.z) > m.y - 1.0
		for e in 16:
			if held:
				break
			var d := Vector2.from_angle(TAU * e / 8.0) * (0.8 if e < 8 else 1.8)
			held = W.terrain_top_at(m.x + d.x, m.z + d.y) > m.y - 1.0
		if not held:
			free.append(m.snappedf(0.1))
	t.ok(tri.size() > 300 and free.is_empty(), "%s: the slope leans on its walls (%d triangles, %d do not: %s)" % [id, tri.size() / 3, free.size(), free.slice(0, 4)])


## Each land has its air, thicker or clearer than the country's, and it stays behind when she leaves.
func _airs(t, g, R) -> void:
	var her: Node3D = g.sys("player").body
	var home := her.global_position
	var here: String = R.here
	for q in [["lampwick_fen", 1.5], ["cinder_crown", 1.4], ["hollow_cedars", 1.3], ["sky_stair", 0.7]]:
		var c: Array = R.places[q[0]].row.centre
		her.global_position = Vector3(float(c[0]), 60.0, float(c[1]))
		R._process(0.01)
		t.ok(R.here == q[0] and absf(R.breath.x - q[1]) < 0.01, "%s: air %.2f times as thick" % [q[0], R.breath.x])
		if q[0] == "lampwick_fen":
			t.ok(R.breath.w > R.breath.y + 0.03, "blue over the fen %s" % R.breath)
		elif q[0] == "cinder_crown":
			t.ok(R.breath.y > R.breath.w + 0.03, "warm grey round the crown %s" % R.breath)
	her.global_position = home
	R._process(0.01)
	t.ok(R.breath.is_equal_approx(R.air.get(R.here, Vector4.ONE)), "and the land's own at home again")
	R.settle(home)
	R.here = here


func _stair(t, g, R) -> void:
	var p = R.places.sky_stair
	var W = g.sys("world")
	var c := Vector3(-868, 90, 78)
	R.settle(c)
	var T = p.T
	t.ok(T.hi - T.lo >= 22, "the stair has its rows of paddies (%d)" % (T.hi - T.lo + 1))
	# the ground stays under every paddy that is cut in full
	var bad := []
	for j in range(2, T.nz - 2, 3):
		for i in range(2, T.nx - 2, 3):
			if T.w[j * T.nx + i] < 0.98:
				continue
			var x: float = T.x0 + i * T.C
			var z: float = T.z0 + j * T.C
			var floor: float = T.floor_at(x, z)
			if W.terrain_top_at(x, z) > floor - 0.1:
				bad.append("%d,%d %.2f" % [int(x), int(z), W.terrain_top_at(x, z) - floor])
			if absf(W.height_at(x, z) - floor) > 0.01:
				bad.append("%d,%d stands %.2f off" % [int(x), int(z), W.height_at(x, z) - floor])
	t.ok(bad.is_empty(), "no ground shows through the paddies, and who asks for the ground gets the paddy (%s)" % [bad.slice(0, 5)])
	for a: Array in p._axles:
		t.ok(a[0].y - a[1] < p._deck(a[0].x, a[0].z) + 0.5, "a wheel reaches down into its basin")
	_dams(t, W, p)
	t.eq(p.gates.size(), 5, "five sluices stand on the stair")
	# the water can be brought to stand full everywhere, and stays
	var full := 0
	for q in 5:
		full += 1 if p.course_full(q) else 0
	t.ok(full < 5, "it begins with empty courses (%d of 5 full)" % full)
	for q in [1, 2, 3]:
		p.turn_sluice(q)
	t.ok(bool(p.state().done), "three sluices fill all five courses")
	p.turn_sluice(0)
	for q in 5:
		t.ok(p.course_full(q), "course %d stays full" % q)
	p.state().erase("done")
	p.state().erase("turned")


## The country's footpaths go on across the paddies: on dams, out of the water, by steps she can climb.
func _dams(t, W, p) -> void:
	var long := 0.0
	var wet := []
	var steep := []
	var hollow := []
	for deck: PackedVector3Array in p._dams:
		long += deck.size() * 0.5
		for i in range(1, deck.size()):
			var d := deck[i]
			if p.T.w_at(d.x, d.z) > 0.5 and d.y < W.height_at(d.x, d.z) + p.T.BRIM:
				wet.append(d.snappedf(0.1))
			if absf(d.y - deck[i - 1].y) > 0.33:
				steep.append(d.snappedf(0.1))
			if i % 4 == 0 and absf(_floor(W, d.x, d.z, d.y + 1.5) - d.y) > 0.12:
				hollow.append("%s meets %.1f" % [d.snappedf(0.1), _floor(W, d.x, d.z, d.y + 1.5)])
	t.ok(long > 450.0, "dams carry the footpaths over the paddies (%d, %d m)" % [p._dams.size(), long])
	t.ok(wet.is_empty(), "they stand over the water (%s)" % [wet.slice(0, 3)])
	t.ok(steep.is_empty(), "no step on them is too high (%s)" % [steep.slice(0, 3)])
	t.ok(hollow.is_empty(), "they bear her (%d: %s)" % [hollow.size(), hollow.slice(0, 3)])
	var high := []
	for deck: PackedVector3Array in p._dams:                # and come down to the footpath they are part of
		for e: Array in [[deck[0], deck[1]], [deck[-1], deck[-2]]]:
			var out: Vector3 = ((e[0] - e[1]) * Vector3(1, 0, 1)).normalized()
			var on: Vector3 = e[0] + out * 0.6
			var next: float = maxf(W.height_at(on.x, on.z), _floor(W, on.x, on.z, e[0].y + 1.5))      # the ground, or the long stair or another dam
			for other: PackedVector3Array in p._dams:       # (at a bend the next dam begins beside this one)
				if other != deck:
					for q in other:
						if Vector2(q.x - e[0].x, q.z - e[0].z).length() < 1.6 and absf(q.y - e[0].y) < 0.36:
							next = q.y
			if absf(next - e[0].y) > 0.36:
				high.append("%s goes on at %.2f" % [e[0].snappedf(0.1), next])
	t.ok(high.is_empty(), "no edge where they begin and end (%s)" % [high.slice(0, 3)])


## The lake: its jetty and landing stand over water, a good throw runs far and a poor one does not, five bells make it hers.
func _lake(t, g, R) -> void:
	var p = R.places.mirror_lake
	var W = g.sys("world")
	R.settle(Vector3(p.BEACH.x, 2.0, p.BEACH.y))
	t.ok(W.height_at(p._jetty_end().x, p._jetty_end().z) < -2.5, "the jetty reaches deep water (%.1f m)" % W.height_at(p._jetty_end().x, p._jetty_end().z))
	t.ok(W.height_at(p._landing().x, p._landing().z) < 0.3, "the landing is at the water's edge")
	t.ok(p._floor() < 9.0 and p._floor() > 4.0, "the temple stands on the isle")
	for b: Array in p.bells:
		t.ok(W.height_at(b[0].x, b[0].z) < -0.4, "a bell floats at %d, %d" % [int(b[0].x), int(b[0].z)])
	p.state().erase("best")
	var long := _skip(p, 1.0, 0.0)
	var short := _skip(p, 0.0, 0.0)
	t.ok(long >= 11 and long <= 20 and short >= 3 and short < long - 4, "a stone let go in time skips %d times, a careless one %d" % [long, short])
	t.eq(int(p.state().best), long, "the best throw is kept")
	var from := Vector3(p.BEACH.x, p.ground(p.BEACH.x, p.BEACH.y) + 1.05, p.BEACH.y)
	var off := 0.0
	for spin: float in [0.2, 0.6, 1.0]:                     # the glints lie where the stone will touch
		var shown: PackedVector3Array = p.touches(from, p._aim(), 0.05, spin)
		p.throw(from, p._aim(), 0.05, spin)
		var had := 0
		while p.phase == 2:
			p.fly(1.0 / 60.0)
			if p.hops > had and p.hops <= shown.size():
				off = maxf(off, p._pos.distance_to(shown[p.hops - 1]) / shown[p.hops - 1].distance_to(from))
			had = p.hops
		t.ok(mini(p.hops, p.GLINTS) == shown.size(), "%d glints for %d touches" % [shown.size(), p.hops])
	t.ok(off < 0.05, "the glints on the water show where it will touch (%.1f %% of the way off)" % (off * 100.0))
	var rng := RandomNumberGenerator.new()
	rng.seed = 24
	for i in p.BELLS.size():                                # who aims 6 degrees and 15 % beside the mark rings it all the same
		var won := 0
		for turn in 20:
			for q in 6:
				p.bells[i][2] = false
				p.state()["bells"] = []
				_skip(p, 1.0 - absf(rng.randf_range(-0.15, 0.15)) * p.HOLD / 0.30, p.BELLS[i][1] + deg_to_rad(rng.randf_range(-6.0, 6.0)), rng.randf_range(0.03, 0.12))
				if p.bells[i][2]:
					won += 1
					break
		t.ok(won >= 18, "bell %d: an unsteady hand rings it within six throws, %d times of 20" % [i, won])
	p.state()["bells"] = []
	p.begin()
	var tries := 0
	for i in p.BELLS.size():                    # aimed straight at each bell some speed brings the stone down beside it
		var hit := false
		for q in 40:
			tries += 1
			_skip(p, 0.35 + 0.65 * (q % 14) / 13.0, p.BELLS[i][1], 0.03 + 0.05 * (q / 14))
			hit = p.bells[i][2]
			if hit:
				break
		t.ok(hit, "bell %d can be rung" % i)
	t.ok(bool(p.state().get("done", false)), "all five bells make the lake hers (%d throws)" % tries)
	for key in ["done", "bells", "best"]:
		p.state().erase(key)


func _skip(p, spin: float, off: float, up := 0.05) -> int:
	var d: Vector2 = p._aim().rotated(off)
	p.throw(Vector3(p.BEACH.x, p.ground(p.BEACH.x, p.BEACH.y) + 1.05, p.BEACH.y), d, up, spin)
	var n := 0
	while p.phase == 2 and n < 2000:
		n += 1
		p.fly(1.0 / 60.0)
	return p.hops


## What her feet meet at x, z coming down from `from`.
func _floor(W, x: float, z: float, from: float) -> float:
	var q := PhysicsRayQueryParameters3D.create(Vector3(x, from, z), Vector3(x, from - 90.0, z), 1)
	var hit: Dictionary = W.get_viewport().world_3d.direct_space_state.intersect_ray(q)
	return hit.position.y if hit else -1e9


## The roofed bridge: its walk is even from bank to bank and meets the ground at both; the pictures tell two stories.
func _rain(t, g, R) -> void:
	var p = R.places.rain_bridge
	var W = g.sys("world")
	W.set_process(false)   # she stands elsewhere: the banks may not be put away again while the rays go down
	R.settle(Vector3(p.X, p.DECK, 416.0))
	W.settle(Vector3(p.X, p.DECK, 416.0))
	for i in 3:
		await t.physics_frame
	var worst := 0.0
	var step := 0.0
	var last := 0.0
	for i in 101:
		var z: float = p.Z0 - 6.0 + (p.Z1 - p.Z0 + 12.0) * i / 100.0
		var y := _floor(W, p.X, z, p.DECK + 2.2 + maxf(0.0, maxf(p.Z0 - z, z - p.Z1)) * 0.6)
		if z > p.Z0 and z < p.Z1:
			worst = maxf(worst, absf(y - p.DECK))
		if i:
			step = maxf(step, absf(y - last))
		last = y
	t.ok(worst < 0.12, "the walk is even (%.2f m)" % worst)
	t.ok(step < 1.0, "and meets both banks (largest step in 1 m: %.2f m)" % step)
	W.set_process(true)
	for i in p.PIERS.size():
		var low := 1e9
		for x in [-2.6, 0.0, 2.6]:
			low = minf(low, W.height_at(p.X + x, p.PIERS[i]))
		t.ok(low > float(p.FEET[i]) - 1.5, "pier %d stands on the ground (%.1f, its foot %.1f)" % [i, low, float(p.FEET[i]) - 1.5])
	var st: Dictionary = p.state()
	for key in ["done", "south", "north"]:
		st.erase(key)
	p.begin()
	for i in [0, 1, 2, 3, 2, 3, 4, 5, 6]:
		p._pass(i)
	t.ok(not st.get("south", false), "turning back on the way is not the whole story")
	for i in range(6, -1, -1):
		p._pass(i)
	t.ok(st.get("north", false) and not st.get("done", false), "from south to north it is one story")
	for i in 7:
		p._pass(i)
	t.ok(st.get("south", false) and st.get("done", false), "from north to south the other, and the colours come back")
	t.ok(p.near_root.get_node("bright").visible and not p.near_root.get_node("faded").visible, "the pictures are bright now")
	for key in ["done", "south", "north"]:
		st.erase(key)


## The hanging bridge: the walk follows its curve, both ends lie on the rim, nothing of the gorge reaches into it.
func _gorge(t, g, R) -> void:
	var p = R.places.gorge_bridge
	var W = g.sys("world")
	var mid: Vector3 = p.at(0.5)
	R.settle(mid)
	W.settle(mid)
	for i in 3:
		await t.physics_frame
	var worst := 0.0
	var low := 1e9
	for i in range(1, 60):
		var q: Vector3 = p.at(i / 60.0)
		worst = maxf(worst, absf(_floor(W, q.x, q.z, q.y + 0.9) - q.y))
		for s in [-1.0, 0.0, 1.0]:
			var e: Vector3 = q + p.side * s * p.HALF
			low = minf(low, q.y - W.height_at(e.x, e.z))
	t.ok(worst < 0.16, "its walk is where it is drawn (%.2f m)" % worst)
	t.ok(low > 0.02, "no rock comes up through it (%.2f m)" % low)
	t.ok(mid.y - W.height_at(mid.x, mid.z) > 25.0, "the gorge is deep under it (%.0f m)" % (mid.y - W.height_at(mid.x, mid.z)))
	var st: Dictionary = p.state()
	for key in ["done", "tied"]:
		st.erase(key)
	p.begin()
	t.ok(not p.near_root.get_node("hers").visible, "her thread is not there yet")
	p._tie()
	t.ok(st.has("tied") and st.get("done", false) and p.near_root.get_node("hers").visible, "then it hangs in the knot")
	for key in ["done", "tied"]:
		st.erase(key)


## A cove's edge is a shoreline: water before it, sand behind it, all along the part things stand on.
func _beach(t, g, R, id: String) -> void:
	var p = R.places[id]
	var W = g.sys("world")
	R.settle(Vector3(float(p.row.centre[0]), 20.0, float(p.row.centre[1])))
	var bad := 0
	var n := 0
	var used: Vector2 = p.USED if "USED" in p else Vector2(-0.73, 0.73)
	for i in range(8, 53):
		var u := i / 30.0 - 1.0
		if u < used.x or u > used.y:
			continue
		var mouth: Array = p.row.get("mouth", [])
		if mouth.size() == 2 and u > mouth[0] - 0.05 and u < mouth[1] + 0.05:
			continue
		var wet: Vector2 = p.flat(u, -5.0)
		var dry: Vector2 = p.flat(u, 5.0)
		n += 1
		if W.height_at(wet.x, wet.y) > 0.3 or W.height_at(dry.x, dry.y) < 0.0:
			bad += 1
	t.ok(bad <= n / 10, "%s: its water's edge is found (%d of %d off)" % [id, bad, n])
	p.state().clear()
	p.begin()


func _run_for(p, seconds: float, her: Vector3) -> void:
	for i in int(seconds * 30.0):
		p.tick(1.0 / 30.0, her)


func _home(t, _g, p) -> void:
	for i in 3:
		var h: Array = p.hulls[i]
		t.ok(h[0].position.y > 0.4, "boat %d lies on the sand" % i)
		var from: Vector3 = p.beach(p.BOATS[i].u, p.HIGH + 4.0)
		p._cast({"spell": "wind", "pos": from, "dir": Vector3(p.inland.x, 0, p.inland.y), "form": "", "team": "player"})
		t.ok(h[3] < 0.01, "a wind from the sea does not move it")
		for n in 8:
			from = h[0].position + Vector3(p.inland.x, 0, p.inland.y) * 3.0
			p._cast({"spell": "wind", "pos": from, "dir": Vector3(-p.inland.x, 0, -p.inland.y), "form": "", "team": "player"})
			_run_for(p, 3.0, from)
		_run_for(p, 20.0, h[0].position)
		t.ok(h[2] >= 1.0 and h[0].position.y < 0.1, "blown seaward it floats (%.2f, y %.2f)" % [h[2], h[0].position.y])
	t.ok(p.state().get("done", false), "three boats out: done")


func _lighthouse(t, g, p) -> void:
	var W = g.sys("world")
	for l: Array in p.levels:
		t.ok(l[1] > W.height_at(l[0].x, l[0].z) - 0.1 and l[1] < W.height_at(l[0].x, l[0].z) + 0.7, "a basin stands on the beach (%.2f over it)" % (l[1] - W.height_at(l[0].x, l[0].z)))
	for what in ["whelk", "moon"]:
		p._take(what)
		p._give()
		_run_for(p, 7.0, p.crab_at)
		t.eq(p._home(), "thimble", "the %s is not for it" % what)
	p._take("turret")
	p._give()
	_run_for(p, 7.0, p.crab_at)
	t.ok(p._home() == "turret" and p.state().get("done", false), "the right shell is its home")


func _west(t, g, p) -> void:
	for i in 6:
		p._take(i)
		if i == 2 or i == 5:
			p._fit()
	t.ok(p._fitted().size() == 6 and p.state().got.is_empty() and p.state().get("done", false), "six panes are in")
	var sky = g.sys("sky")
	var was: Vector3 = sky.sun_dir
	sky.sun_dir = (p.frame.basis.z + Vector3.UP * 0.35).normalized()
	p._wait = 0.0
	p.tick(0.1, p.frame.origin)
	t.ok(p._patch.get_surface_count() == 1, "the evening sun lays their colours on the sand")
	if p._patch.get_surface_count() == 1:
		var box: AABB = p._patch.get_aabb()
		var c: Vector3 = box.get_center()
		t.ok((c - p.frame.origin).dot(p.frame.basis.z) < -1.0, "on the side away from the sun")
	sky.sun_dir = (-p.frame.basis.z + Vector3.UP * 0.35).normalized()
	p._wait = 0.0
	p.tick(0.1, p.frame.origin)
	t.ok(p._patch.get_surface_count() == 0, "and in the morning there are none")
	sky.sun_dir = was


func _cedar(t, _g, p) -> void:
	var n := 0
	while p._stack().size() < p.PILE.size() and n < 60:
		n += 1
		var i: int = p._stack().size()
		for step in 2000:
			p.tick(1.0 / 60.0, p._foot)
			var under: float = float(p._stack()[-1]) if i else 0.0
			if p._fall.is_empty() and absf(p._hand(i) - under) < p._allowed(i) * 0.4:
				break
		p._drop()
	t.ok(p._stack().size() == p.PILE.size() and p.state().get("done", false), "seven stones stand (%d tries)" % n)
	p.state()["stones"] = [0.0]
	for step in 2000:
		p.tick(1.0 / 60.0, p._foot)
		if absf(p._hand(1)) > p._allowed(1) * 1.3:
			break
	p._drop()
	t.ok(p._stack().size() == 1 and not p._fall.is_empty(), "let go too far out, a stone rolls off")


func _silver(t, g, p) -> void:
	var P = g.sys("player")
	var was: float = P.speed
	P.speed = 3.0
	p._up = true
	p._phase = 1.4
	_run_for(p, 0.9, p._heart)
	t.ok(p._gone >= 0.0, "they go when she walks under the old one's eyes")
	P.speed = 0.0
	_run_for(p, 45.0, p._heart)
	t.ok(p._gone < 0.0, "and come back when all is still")
	p._up = false
	p._phase = 4.0
	P.speed = P.WALK
	_run_for(p, 2.5, p._heart)
	t.ok(p._gone < 0.0 and p._warn < 0.1, "a walk is not heard while the old one's head is down")
	P.speed = 0.0
	_run_for(p, 3.0, p._heart)
	_run_for(p, 9.0, p._heart)
	p._sit_down()
	_run_for(p, 9.0, p._heart)
	t.ok(p.state().get("done", false) and p._gone < 0.0, "whoever sits still among them is let be")
	P.speed = was


func _blossom(t, g, p) -> void:
	var st = g.sys("save").state
	var was = st.get("playTime", 0.0)
	st["playTime"] = 100.0
	for r in 3:
		t.ok(p._may_write(), "round %d: there is a line to write" % (r + 1))
		p._write(r)
		t.ok(not p._may_write(), "one at a time")
		st["playTime"] = float(st["playTime"]) + 800.0
		p.begin()
		t.ok(p._answered() and p._theirs.visible and not p._hers.visible, "half a day later there is an answer")
		p._read()
	t.ok(p.state().get("done", false) and not p._may_write(), "after three it is done")
	st["playTime"] = was


func _amber(t, _g, p) -> void:
	for i in p.PIECES.size():
		var at: Vector3 = p.beach(p.PIECES[i][0], p.PIECES[i][1])
		p._cast({"spell": "wind", "pos": at + Vector3(3, 0, 0), "dir": Vector3(1, 0, 0), "team": "player"})
		t.ok(p._rise[i] == 0.0, "a wind the other way leaves the sand")
		p._cast({"spell": "wind", "pos": at + Vector3(3, 0, 0), "dir": Vector3(-1, 0, 0), "team": "player"})
		_run_for(p, 2.0, at)
		t.ok(p._rise[i] >= 1.0, "piece %d comes up" % i)
		p._look(i)
	t.ok(p.state().get("done", false), "four pieces: done")


func _downs(t, _g, p) -> void:
	for i in [0, 1, 1, 2, 3, 4, 0]:
		p._add(i)
	p._add(2)
	t.eq(p._layers(), [0, 1, 1, 2, 3, 4, 0], "seven layers in her order, and no more")
	p._cork()
	t.ok(p._shelf().size() == 1 and p._layers().is_empty() and p.state().get("done", false), "corked, it goes on the plank")


## The Ink Spring: the boat has deep water and a way past everything, comes to rest where something holds it, moves on
## with a push, reaches the bridge.
func _spring(t, g, R) -> void:
	var W = g.sys("world")
	var p = R.places.blue_spring
	R.settle(Vector3(1400, 3, 530))
	p.state().clear()
	p.begin()
	t.ok(p._end > 480.0 and p._end < 600.0, "%d m from the spring to the bridge" % int(p._end))
	t.ok(W.terrain_top_at(p.WELL.x, p.WELL.y) < -11.0, "the well is deep (%.1f m)" % W.terrain_top_at(p.WELL.x, p.WELL.y))
	var dry := []
	var shut := []
	for s in range(6, int(p._end)):
		var c: Vector2 = p.at_course(s, 0.0)
		if W.terrain_top_at(c.x, c.y) > -0.5:
			dry.append("%d (%.0f, %.0f) %.1f" % [s, c.x, c.y, W.terrain_top_at(c.x, c.y)])
		var open := 0
		var h: float = p.half(s) - p.MARGIN
		for i in int(h * 4.0):
			var q := -h + 0.5 * i
			var way: bool = W.terrain_top_at(p.at_course(s, q).x, p.at_course(s, q).y) < -0.12
			for o: Array in p.SNAGS:
				way = way and Vector2(s - o[0], q - o[1]).length() > o[2] + 0.35
			open += 1 if way else 0
		if open < 4:
			shut.append(s)
	t.ok(dry.is_empty(), "water all the way (%d: %s)" % [dry.size(), ", ".join(dry.slice(0, 4))])
	t.ok(shut.is_empty(), "two metres of open water beside everything (%s)" % str(shut.slice(0, 8)))
	# left alone it comes to rest somewhere, in the water
	p.launch()
	var time := 0.0
	while p.boat.held == 0 and not p.boat.home and time < 600.0:
		p.sail(0.05)
		time += 0.05
	var at: Vector2 = p.at_course(p.boat.s, p.boat.q)
	t.ok(p.boat.held != 0 and p.boat.s < p._end - 60.0, "alone it is caught (after %d m, %d s)" % [int(p.boat.s), int(time)])
	t.ok(W.terrain_top_at(at.x, at.y) < 0.1, "and still afloat")
	# her wind frees it; a wind beside it does not
	var d: Vector2 = p.way(p.boat.s)
	var side := Vector2(-d.y, d.x)
	p._cast({"spell": "wind", "pos": Vector3(at.x, 1, at.y) + Vector3(side.x, 0, side.y) * 9.0, "dir": Vector3(d.x, 0, d.y), "team": "player"})
	t.ok(p.boat.held != 0, "a gust that misses it changes nothing")
	p._cast({"spell": "wind", "pos": Vector3(at.x - d.x * 6.0, 1, at.y - d.y * 6.0), "dir": Vector3(d.x, 0, d.y), "team": "player"})
	t.ok(p.boat.held == 0, "a gust from behind frees it")
	# seen down the brook by somebody who looks ahead
	p.launch()
	time = 0.0
	var pushes := 0
	var rest := 0.0
	var home := false
	while not home and time < 900.0:
		rest -= 0.05
		if rest <= 0.0:
			var aim := _open_way(p, p.boat.s + 9.0, p.boat.q)
			if absf(aim - p.boat.q) > 1.1 or p.boat.held != 0:
				var w: Vector2 = p.way(p.boat.s)
				p.push((Vector2(-w.y, w.x) * signf(aim - p.boat.q) + w * 0.5).normalized(), p.PUSH * 0.6)
				pushes += 1
				rest = 1.6
		home = p.sail(0.05)
		time += 0.05
	t.ok(home and time > 150.0 and time < 480.0, "seen down to the bridge in %d s with %d gusts" % [int(time), pushes])
	p.boat.s = p._end - 0.5
	p.boat.held = 0
	R._her = Vector3(p.BRIDGE_X + 8.0, 2.0, 420.0)
	p.drift(1.0)
	t.ok(p.boat.home and int(p.state().sent) == 1 and p.state().get("done", false) and p._lit.size() == 1, "it rings the bells, a lantern is lit")
	p.launch()
	for i in 40:
		p.sail(0.25)
	var s0: float = p.boat.s
	p.begin()                                                # (the boat is the save's own record: no hand has to write it down)
	t.ok(p.boat.on and s0 > 1.0 and absf(p.boat.s - s0) < 0.2, "a boat under way is saved (%.1f m)" % s0)
	p.state().clear()
	p.begin()


## The free place nearest to q across the brook at s.
func _open_way(p, s: float, q: float) -> float:
	var h: float = p.half(s) - p.MARGIN - 0.8
	var best := 0.0
	var least := INF
	for i in 41:
		var x := lerpf(-h, h, i / 40.0)
		var way := true
		for o: Array in p.SNAGS:
			way = way and Vector2(s - o[0], x - o[1]).length() > o[2] + 1.0 and Vector2(s + 5.0 - o[0], x - o[1]).length() > o[2] + 1.0
		if way and absf(x - q) + absf(x) * 0.25 < least:
			least = absf(x - q) + absf(x) * 0.25
			best = x
	return best
