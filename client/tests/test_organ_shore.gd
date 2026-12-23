extends RefCounted
## The Organ Shore (docs/systems/regions.md): the cliff and causeway of columns, the stair down through it, the hall where
## the sea plays, the Fan, the quarrymen's hanging stones, the birds.

const Shore := preload("res://systems/regions/shore.gd")
const SeaOrgan := preload("res://systems/audio/sea_organ.gd")
const STEP := 0.55                       # m she walks up without a jump (systems/player/player.gd)


func run(t) -> void:
	await t.boot()
	var g = t.root.get_node("G")
	var R = g.sys("regions")
	t.ok(R != null and R.ready_ok, "the regions system is up")
	if R == null:
		return
	R.settle()
	R.set_process(false)
	var W = g.sys("world")
	for id in ["organ_shore", "stone_bothy", "bird_ledges"]:
		var p = R.place(id)
		t.ok(p != null, "%s is there" % id)
		if p == null:
			continue
		var c := Vector3(float(p.row.centre[0]), 0, float(p.row.centre[1]))
		c.y = maxf(W.height_at(c.x, c.z), 0.0) + 1.0
		R.settle(c + Vector3(3000, 0, 0))
		var seen := Vector2i(p.draws, p.tris)
		R.settle(c)
		t.ok(p.near_state == 2 and p.awake, "%s is built" % id)
		t.ok(seen.x <= 6 and seen.y < 60000, "%s from afar: %d draws, %d triangles" % [id, seen.x, seen.y])
		var single := 0
		var most := 0
		for mi in p.near_root.get_children():
			if mi is MeshInstance3D:
				single += 1
				most += mi.mesh.surface_get_array_index_len(0) / 3
		t.ok(most < 190000 and single <= 20, "%s near by: %d single meshes, %d triangles" % [id, single, most])
		t.ok(p._body != null and p._body.get_child_count() > 0, "%s is solid" % id)
		match id:
			"organ_shore":
				await _ground(t, g, W, p)
				_hall(t, g, p)
				_small(t, g, p)
			"stone_bothy": _stones(t, g, R, p)
			"bird_ledges": _birds(t, R, p)
		p.state().clear()
		p.begin()
	R.set_process(true)


func _down(g, from: Vector3, long := 6.0) -> Dictionary:
	var q := PhysicsRayQueryParameters3D.create(from, from - Vector3.UP * long)
	return g.sys("world").root.get_world_3d().direct_space_state.intersect_ray(q)


func _line(row: Dictionary, id: String, gap: float) -> PackedVector3Array:
	var out := PackedVector3Array()
	for tr: Dictionary in row.trails:
		if str(tr.id) != id:
			continue
		for i in range(1, tr.pts.size()):
			var a := Vector3(tr.pts[i - 1][0], tr.pts[i - 1][1], tr.pts[i - 1][2])
			var b := Vector3(tr.pts[i][0], tr.pts[i][1], tr.pts[i][2])
			var n := maxi(1, ceili(a.distance_to(b) / gap))
			for q in n:
				out.append(a.lerp(b, q / float(n)))
	return out


## The highest single step along a line, and the number of places without a floor.
func _walk(g, way: PackedVector3Array, over := 2.2) -> Array:
	var last := -99.0
	var most := 0.0
	var holes := 0
	var at := Vector3.ZERO
	for p in way:
		var hit := _down(g, p + Vector3.UP * over, over + 3.0)
		if hit.is_empty():
			holes += 1
			continue
		var y: float = hit.position.y
		if last > -90.0 and absf(y - last) > most:
			most = absf(y - last)
			at = hit.position
		last = y
	return [most, holes, at]


func _ground(t, g, W, p) -> void:
	for i in 120:
		if not p.settle_shape():
			break
	for i in 4:
		await t.physics_frame
	# down through the cliff, along the causeway, to the gate
	for q: Array in [["column_stair", 0.0], ["column_stair", 1.4], ["column_stair", -1.4], ["causeway", 0.0], ["causeway", 1.2], ["gate_way", 0.0]]:
		var way := _line(p.row, q[0], 0.4)
		var beside := PackedVector3Array()
		for i in way.size() - 1:
			var d := way[i + 1] - way[i]
			beside.append(way[i] + Vector3(-d.z, 0, d.x).normalized() * float(q[1]))
		var r := _walk(g, beside)
		t.ok(r[0] <= STEP and r[1] == 0, "%s, %.1f m aside: no step over %.2f m (at %s), %d holes" % [q[0], q[1], r[0], str(r[2].round()), r[1]])
	var bar := PackedVector3Array()
	for i in 110:
		bar.append(Vector3(1914.0 + i * 0.4, 3.5, -926.0))
	var b := _walk(g, bar, 2.5)
	t.ok(b[0] <= STEP and b[1] == 0, "over the bar across the channel: no step over %.2f m (at %s), %d holes" % [b[0], str(b[2].round()), b[1]])
	var way := _line(p.row, "column_stair", 1.0)
	t.ok(way[0].y > 56.0 and way[-1].y < 3.4, "from the top of the cliff to the sea (%.0f to %.0f m)" % [way[0].y, way[-1].y])
	var poke := 0
	for i in range(0, way.size(), 2):
		var hit := _down(g, way[i] + Vector3.UP * 3.0, 6.0)
		if not hit.is_empty() and W.height_at(way[i].x, way[i].z) > hit.position.y + 0.02:
			poke += 1
	t.eq(poke, 0, "the ground never comes through the stair")
	# over the stepping stones to the islet
	var over := PackedVector3Array()
	for i in 60:
		over.append(Vector3(p.HALL.x, 1.0, -926.0 + i * 0.38))
	var r := _walk(g, over, 1.6)
	t.ok(r[0] <= STEP and r[1] == 0, "stones lead to the islet: steps of %.2f m at most, %d holes" % [r[0], r[1]])
	var seat := _down(g, Vector3(p.HALL.x, 4.0, p.HALL.y), 6.0)
	t.ok(not seat.is_empty() and absf(seat.position.y - p.ISLET) < 0.15, "the islet lies above the water")
	# the Fan: she can fly through it, and it is stone all round
	var f: Dictionary = p.row.fan
	var c := Vector3(f.x, 0, f.z)
	var out := Vector3(f.nx, 0, f.nz)
	var along := Vector3(f.nz, 0, -f.nx)
	var space: PhysicsDirectSpaceState3D = W.root.get_world_3d().direct_space_state
	for q: Vector2 in [Vector2(0, 3), Vector2(0, 9), Vector2(-6, 5), Vector2(6, 5)]:
		var a := c + along * q.x + Vector3.UP * q.y
		t.ok(space.intersect_ray(PhysicsRayQueryParameters3D.create(a - out * 30.0, a + out * 30.0)).is_empty(), "the gate is open (%d m aside, %d m up)" % [q.x, q.y])
	var shut := 0
	for q: Vector2 in [Vector2(0, 24), Vector2(0, 50), Vector2(24, 12), Vector2(-24, 12), Vector2(20, 30)]:
		var a := c + along * q.x + Vector3.UP * q.y
		shut += 0 if space.intersect_ray(PhysicsRayQueryParameters3D.create(a - out * 30.0, a + out * 30.0)).is_empty() else 1
	t.eq(shut, 5, "and closed all round it")


func _hall(t, g, p) -> void:
	p.state().clear()
	p.begin()
	var isle := Vector3(p.HALL.x, p.ISLET, p.HALL.y)
	# a spell goes to the row it is sent at, from anywhere on the islet
	for i in p.ROWS.size():
		for off: Vector2 in [Vector2.ZERO, Vector2(2.5, 1.0), Vector2(-2.0, -2.5)]:
			var from := isle + Vector3(off.x, 1.2, off.y)
			var to: Vector2 = p._toward(p.ROWS[i][0], 21.6)
			var d := Vector3(to.x - from.x, 0, to.y - from.z).normalized()
			t.eq(p.aimed({"spell": "wind", "pos": from, "dir": d}), i, "row %d hears what is sent at it" % i)
	t.eq(p.aimed({"spell": "wind", "pos": isle + Vector3(0, 1, 0), "dir": Vector3(0, 0, -1)}), -1, "out to sea it is lost")
	t.eq(p.aimed({"spell": "wind", "pos": isle + Vector3(90, 1, 0), "dir": Vector3(0, 0, 1)}), -1, "and from far away")
	for q: Array in p.PHRASES:
		for i: int in q:
			t.ok(i >= 0 and i < p.ROWS.size(), "every note has a row")
	# the sea plays, she answers
	var seen := false
	for i in 40 * 30:
		p.tick(1.0 / 30.0, isle)
		seen = seen or p.playing >= 0
		if seen and p.playing < 0:
			break
	t.ok(seen and p.playing < 0, "the swell plays a phrase and stops")
	t.ok(p._loud[3] > 0.0 or p._loud[5] > 0.0, "the pipes that sounded shine")
	p.answer(0)
	t.ok(p.heard.is_empty() and p.solved == 0, "a wrong note does not count")
	p.answer(p.PHRASES[0][0])
	p.answer(p.PHRASES[0][0])
	t.eq(p.heard.size(), 1, "the first note again is a new beginning")
	p.heard.clear()
	for k in p.PHRASES.size():
		t.eq(p.solved, k, "phrase %d comes next" % (k + 1))
		p.playing = -1
		for i: int in p.PHRASES[k]:
			p.answer(i)
	t.ok(p.solved == 3 and p.state().get("done", false), "three phrases, and the hall is hers")
	p._sent.clear()
	p._timed.clear()
	var line: int = p.line
	p.play_line()
	t.eq(p.line, (line + 1) % 4, "then the sea plays the tune line by line")
	t.eq(p._timed.size(), SeaOrgan.StoneSong.LINES[line].size(), "with a light for every note")
	for l: Array in SeaOrgan.StoneSong.LINES:
		for n: Array in l:
			t.ok(SeaOrgan.row_of(int(n[0])) >= 0, "a row for every note of it")
	for i in 5:
		t.eq(SeaOrgan.row_of(int(SeaOrgan.NOTES[i])), i, "row %d plays its own note" % i)
	p.begin()
	t.ok(p.solved == 3, "and it stays so")


func _small(t, g, p) -> void:
	for s in p.TIDE_ROWS:
		var z: float = -(p.TIDE_FIRST + s) * p.WIDE / p.Columns.ROOT3 * 1.5
		t.eq(p._tide_row(Vector2(p.TIDE.x, z)), s, "the tide steps are counted from the top")
		var hit := _down(g, Vector3(p.TIDE.x + 1.0, 4.0, z), 8.0)
		t.ok(not hit.is_empty() and absf(hit.position.y - (2.35 - 0.36 * s)) < 0.3, "step %d lies where it should (%.2f)" % [s, hit.get("position", Vector3.ZERO).y])
	t.ok(p._perch.size() > 90 and p._perch.size() < 420, "birds sit on the ledges (%d)" % p._perch.size())
	t.ok(p._surf.size() > 12, "the swell breaks along it (%d places)" % p._surf.size())
	for s: Vector3 in p._perch:
		if s.y < 9.0:
			t.ok(false, "a bird sits too low (%.1f)" % s.y)
			break
	p.startle(Vector3(1610, 40, -940), 60.0)
	for i in 10:
		p._birds(0.1, Vector3(1900, 5, -900))
	t.ok(p._scares.size() == 1 and p._scares[0].w > 0.9, "and go up when they are frightened")
	for i in 300:
		p._birds(0.1, Vector3(1900, 5, -900))
	t.ok(p._scares.is_empty(), "and are back after a while")


func _stones(t, g, R, p) -> void:
	p.state().clear()
	p.sleep()
	p.wake()
	for l: Array in SeaOrgan.StoneSong.LINES:
		for n: Array in l:
			t.ok(p.SCALE.has(int(n[0])), "a stone for every note of the tune")
	t.eq(p._hang.size(), 8, "eight stones hang")
	for i in 8:
		var low: float = p._hang[i].y - p._long(i)
		t.ok(low > p.ground(p._hang[i].x, p._hang[i].z) + 0.25, "stone %d hangs clear of the ground" % i)
	for i in 4:
		t.eq(p._line, i, "line %d comes next" % (i + 1))
		for n in SeaOrgan.StoneSong.LINES[i].size():
			p.strike()
	t.ok(bool(p.state().get("done", false)) and p._line == 0, "four lines, and it begins again")
	t.ok(p._reply > 0.0 or R.place("organ_shore").solved < 3 or not R.place("organ_shore").awake, "the sea answers once the hall is hers")
	p._cast({"spell": "wind", "pos": p._hang[3] + Vector3(0, -1, 4), "dir": Vector3(0, 0, -1)})
	t.ok(p._sway[3] > 0.3, "a gust sets them swinging")
	for i in 30:
		p.tick(0.1, Vector3.ZERO)
	t.ok(p._sway[3] < 0.2, "for a while")


func _birds(t, R, p) -> void:
	p.state().clear()
	var organ = R.place("organ_shore")
	var before: int = organ._scares.size()
	p.blow()
	if organ.awake:
		t.eq(organ._scares.size(), before + 1, "at the whistle the birds go up")
	for i in 180:
		p.tick(0.1, Vector3.ZERO)
	t.ok(bool(p.state().get("done", false)) and p._back <= 0.0, "and come back")
