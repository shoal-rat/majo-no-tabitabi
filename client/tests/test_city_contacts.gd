extends RefCounted
## Physical queries on the streamed world, including the camera's own lens sweep.
const DOME := Vector3(-2160.0, 94.43, -685.075)
const U := Vector3.UP
var space: PhysicsDirectSpaceState3D
var excluded: Array[RID] = []


func _hit(a: Vector3, b: Vector3) -> Dictionary:
	return space.intersect_ray(PhysicsRayQueryParameters3D.create(a, b, 1, excluded))


func _top(x: float, z: float) -> float:
	var p := Vector3(x, 0, z)
	return _hit(p + U * 156, p).get("position", Vector3.ZERO).y


func run(t) -> void:
	await t.boot()
	var g = t.root.get_node("G")
	var w = g.sys("world")
	var p = g.sys("player")
	var cam = g.sys("camera")
	var start: Vector3 = p.pos
	space = w.root.get_world_3d().direct_space_state
	excluded.append(p.body.get_rid())
	p.teleport(DOME + U * 50, false)
	w.settle(DOME)
	await t.frames(3)
	var sides := 0
	var lens := 0
	var capsule := 0
	var crowns := 0
	for j in 24:
		var dir := Vector3(cos(j * TAU / 24), 0.0, sin(j * TAU / 24))
		var target := DOME + U * 4.0
		var a := target + dir * 15.0
		var hit := _hit(a, target)
		if not hit.is_empty() and absf(hit.position.distance_to(target) - 8.53) < 0.49:
			sides += 1
		var d: float = cam._sweep(a, -dir, 15.0)
		if d > 4.0 and d < 7.3:
			lens += 1
		var xf: Transform3D = p.body.global_transform
		xf.origin = a - U * 0.8
		var contact := KinematicCollision3D.new()
		if p.body.test_move(xf, -dir * 13.0, contact) and contact.get_travel().length() < 7.5:
			capsule += 1
		var q := DOME + dir * 5.3
		if absf(_top(q.x, q.z) - 102.22) < 0.49:
			crowns += 1
	print("[contacts] dome / lens / rider / landing: ", [sides, lens, capsule, crowns])
	t.eq(sides, 24, "closed dome from all sides")
	t.eq(lens, 24, "orbit camera stays outside the dome")
	t.eq(capsule, 24, "character sweep catches the dome at speed")
	t.eq(crowns, 24, "support follows the dome curvature")
	for x: float in [-2175.37, -2144.63]:
		var y := _top(x + 1.0, -663.18)
		t.ok(y > 116.0 and y < 131.0, "octagonal spire on both bell towers %.2f" % y)
	t.ok(_top(-2159, DOME.z) > 112.0, "lantern rises above the dome")
	_in_pieces(t, w)
	t.ok(_top(-2137.4, -572) > 84.0, "spire above the clock")
	t.ok(_top(-2164, -700.7) > 75.0, "conical roof of the apse")
	t.ok(_top(-2145, -681) < 71.0, "no invisible platform over the side aisle")
	t.ok(_top(-2145, -681) > 65.0, "the side aisle itself supports landing")
	t.ok(_hit(Vector3(-2160, 32, -439), Vector3(-2160, 32, -480)).is_empty(), "gate remains open")
	t.ok(_hit(Vector3(-2119, 31.3, -502.5), Vector3(-2119, 31.3, -506.5)).is_empty(), "inn doorway remains open")
	var desk := Vector3(-2114, 36, -521.2)
	for row: Array in [[desk, 30.9, "the desk of the night board is solid"], [desk + Vector3(0.6, 0, 0), 30.0, "night board interaction resolves to the inn floor"]]:
		var hit := _hit(row[0], row[0] - U * 7.0)
		t.ok(not hit.is_empty() and absf(hit.position.y - row[1]) < 0.2, row[2])
	_tight_space(t, cam, p)
	_extensions(t, w.districts)
	await _baked(t, w, p)
	p.teleport(start, false)
	w.settle(start)
	await t.frames(12)


func _tight_space(t, cam, p) -> void:
	# Facing the edge of the church dome. A near surface is
	# closer than the old 90 cm camera minimum.
	var outside := DOME + Vector3(15, 3.5, 0)
	var hit := _hit(outside, DOME + U * 3.5)
	if hit.is_empty():
		t.fail("missing curved wall for lens test")
		return
	var near: Vector3 = hit.position + Vector3.RIGHT * 0.52
	var eye: Vector3 = cam._safe_follow(near, near + Vector3.LEFT * 1.1)
	t.ok(eye.x > hit.position.x + 0.12 and eye.x <= near.x, "close lens and shake cannot cross a wall")
	# Clean vertical tower face. Compare the same sweep on foot, nose first
	# and tail first, then dismount. This uses the rider's actual compound.
	var xf: Transform3D = p.body.global_transform
	xf.origin = Vector3(-2175.37, 89.2, -651)
	var distances := []
	var prior: String = p.state
	for mode in ["air", "broom", "broom", "air"]:
		p.set_state(mode)
		if p.on_broom:
			p._ride_contact(PI if distances.size() == 1 else 0.0, 0.0)
		var contact := KinematicCollision3D.new()
		if p.body.test_move(xf, Vector3.FORWARD * 44.0, contact):
			distances.append(contact.get_travel().length())
	p.set_state(prior)
	print("[contacts] foot / nose / tail / foot: ", distances)
	t.ok(distances.size() == 4 and distances[0] - distances[1] > 0.22 and distances[1] - distances[2] > 0.23
		and absf(distances[0] - distances[3]) < 0.01, "broom clearance follows heading and mount state")


func _extensions(t, districts) -> void:
	var checked := 0
	var missing := []
	var towers := 0
	var stalls := 0
	for body in districts._root.get_children():
		for node in body.get_children():
			if not node is MultiMeshInstance3D:
				continue
			var key := str(node.name)
			var mm: MultiMesh = node.multimesh
			var placements: Array = node.get_meta("placements", [])
			for i in mm.instance_count:
				var xf: Transform3D = node.global_transform * (mm.get_instance_transform(i) if placements.is_empty() else placements[i])
				if key.begins_with("shell"):
					var style := key.substr(5).to_int()
					var h: float = districts.Kit.height(style) + districts.Kit.rise(style)
					var top := xf * Vector3(2.86 if style % 2 else -2.86, h + 1.455, -1.67)
					if _hit(top + U * 0.18, top - U * 0.17).is_empty():
						missing.append(top)
					checked += 1
				elif key.begins_with("spire"):
					var top := xf * (U * (20.81 + (6.6 if key == "spire1" else 8.1) + 0.48))
					if _hit(top + Vector3.RIGHT * 1.3, top).is_empty():
						missing.append(top)
					towers += 1
				elif key.begins_with("stall"):
					var top := xf * Vector3(0.45, 2.87, 0.27)
					if _hit(top + U * 0.28, top - U * 0.28).is_empty():
						missing.append(top)
					stalls += 1
	print("[contacts] chimneys / finials / awnings: ", [checked,towers,stalls])
	t.ok(checked >= 270 and towers >= 20 and stalls >= 16, "test the whole generated city")
	t.eq(missing.size(), 0, "exposed district features %s" % str(missing.slice(0, 5)))


## Go there: what settle() loads is only held for a moment, and the ground stays loaded where she is.
func _visit(t, w, p, at: Vector3, frames: int) -> void:
	p.teleport(at, false)
	w.settle(at)
	await t.frames(frames)


## A town's shell goes up in pieces: nothing of it is lost, no surface is cut in two, and a frame that has no time left
## does one short step. Until all of it stands, the ground there does not count as ready.
func _in_pieces(t, w) -> void:
	var key := "1_7"
	var data: Dictionary = w._parse_cols(key, w._col_path(key))
	var corners := 0
	var most := 0
	var torn := 0
	var home := {}
	for i in data.shell.size():
		corners += data.shell[i].size()
		most = maxi(most, data.shell[i].size() / 3)
		for at: Vector3 in data.shell[i]:
			torn += int(home.get_or_add(at, i) != i)
	t.eq(corners, data.contacts.size(), "the pieces hold every triangle of the shell")
	t.eq(torn, 0, "no surface is cut between two pieces")
	t.ok(most < w.SHELL + 300, "no piece is much larger than it should be (%d triangles)" % most)
	var shapes: int = data.slabs.size() + data.cyls.size()
	var pieces: int = data.shell.size()
	w._drop_body(key)
	w._build_colliders(key, data)
	var steps := 0
	var worst := 0
	var early := 0
	while not w._raising.is_empty():
		early += int(w.is_loaded("colliders", key))
		var t0 := Time.get_ticks_usec()
		w._raise(t0 + 1)
		worst = maxi(worst, Time.get_ticks_usec() - t0)
		steps += 1
	print("[contacts] %d shapes and %d pieces went up in %d steps, the longest %.1f ms" % [shapes, pieces, steps, worst / 1000.0])
	t.ok(steps >= pieces + shapes / 32, "a town goes up step by step (%d)" % steps)
	t.eq(early, 0, "not ready before it stands")
	t.ok(w.is_loaded("colliders", key) and w._city_shells[key].size() == pieces, "then all of it is there")


func _baked(t, w, p) -> void:
	# Test through the actual streamed broadphase on both sides of tile seams.
	# Each old roof strip contributes an independent vertical landing probe.
	var checked := 0
	var missed := []
	_rocks.clear()
	var tested := {}
	for point: Vector3 in [Vector3(-2230, 85, -610), Vector3(-1970, 76, -583),
			Vector3(-1250, 72, 434), Vector3(2210, 40, 45)]:
		await _visit(t, w, p, point, 2)
		if point.x < -2200:
			_stack(t, -2119, -515, 8, 10.5, 50.175)
		elif point.x == -1250:
			_stack(t, -1266, 459, 8, 10.5, 70.175)
		elif point.x == 2210:
			_stack(t, 2220, 48, 7.75, 8, 29.375)
			await _visit(t, w, p, Vector3(2055, 36, -35), 2)
			_stack(t, 2055, -35, 7.7, 8, 37.525)
		for key in w._city_shells:
			if not tested.has(key) and FileAccess.file_exists(_contacts(w._col_path(key))):     # (the country's shells have no strips)
				tested[key] = true
				checked += _check_strips(w._col_path(key), missed)
	print("[contacts] old strip probes: ", checked, " misses: ", missed.size(), " ", missed.slice(0, 6))
	t.eq(_rocks.size(), 11, "rock cylinders share the tile and are counted separately")
	t.eq(checked, 2239, "loaded all town clusters including four cutaway roofs")
	t.eq(missed.size(), 0, "landings above former strips")
	# Inspect the actual restored save point. A ray at the centre of
	# a deleted cylinder can fall between two halves of a split rock.
	await _visit(t, w, p, Vector3(2103, 26, -85), 3)
	var rider = p
	for cap in _rocks:
		var safe: Vector3 = w.clear_room_spawn(rider,cap)
		var surface := _hit(safe+U*0.12,safe-U*0.19)
		var stance: Transform3D = rider.body.global_transform
		stance.origin = safe
		t.ok(not surface.is_empty() and surface.normal.y >= 0.79 and not rider.body.test_move(stance,Vector3.ZERO,null,0.001,true),
			"a stable foothold under a former cap at %s (got %s)" % [cap,safe])
		t.ok(safe.distance_to(cap)<2.3 and w.clear_room_spawn(rider,safe).distance_to(safe)<0.026,"nearby save remains stable")
	var east := "18_10"
	for flooded in [true, false]:
		var previous: Array = w._city_shells.get(east, [])
		w.set_flooded(flooded)
		await _visit(t, w, p, Vector3(2210, 40, 45), 2)
		t.ok(w._city_shells.has(east) and previous != w._city_shells[east], "replace shell with water variant")
		var path: String = w._col_path(east)
		t.eq(path.contains("/flooded/"), flooded, "use the matching contact file")
		var gaps := []
		t.eq(_check_strips(path, gaps), 72, "all eastern roofs loaded")
		t.eq(gaps.size(), 0, "roofs after flood transition")


func _stack(t, x: float, z: float, width: float, depth: float, height: float) -> void:
	for offset in [-0.275, 0.275]:
		var y := _top(x + width * 0.51 + offset, z - depth * 0.56)
		t.ok(absf(y - height) < 0.08, "chimney at (%.1f, %.1f) reaches %.2f, got %.2f" % [x, z, height, y])


var _rocks: Array[Vector3] = []


static func _contacts(path: String) -> String:
	return path.replace("/colliders/", "/contacts/").get_basename() + ".bin"


func _check_strips(path: String, missed: Array) -> int:
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path))
	var rows: Array = data.plats
	var file := FileAccess.open(_contacts(path), FileAccess.READ)
	var n := file.get_32()
	var strips := 0
	# Signed complement indices replace cylinders, independently of
	# the platform strips that a roof replaces in the same file.
	for index in file.get_buffer(4*n).to_int32_array():
		if index < 0:
			var rock: Array = data.cyls[~index]
			_rocks.append(Vector3(rock[0],rock[2],rock[3]))
			continue
		strips += 1
		var v: Array = rows[index]
		var at := Vector3(v[0], v[2], v[3])
		if _hit(at + U * 2.5, at - U * 0.55).is_empty():
			missed.append(at)
	return strips
