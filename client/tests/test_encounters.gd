extends RefCounted
## Where foes stand and what they can see: every spawner finds open ground (no trunk, no wall), flyers stop at walls and
## still reach her, an elite notices her by sight, a blink lands in the open, a camp beaten unseen counts as beaten.

var t
var g
var C
var P
var E
var W
var home := Vector3.ZERO


func run(t_) -> void:
	t = t_
	await t.boot()
	g = t.root.get_node("G")
	C = g.sys("combat")
	P = g.sys("player")
	W = g.sys("world")
	E = C.encounters
	var before := [g.mode, C.camps_enabled, C.force_armed, C.story_calm, g.params.get("god")]
	g.mode = "play"
	C.camps_enabled = false
	C.force_armed = true
	C.story_calm = false
	g.params["god"] = true
	await _ticks(4)
	C.clear()
	var start: Vector3 = P.pos
	home = Vector3(1240.0, C.land_at(1240.0, -120.0), -120.0)      # open grass
	P.teleport(home)
	await W.settle(home)
	await _wings()
	await _sight()
	await _unseen()
	await _night()
	await _ground()
	C.clear()
	E.load_state({})
	P.teleport(start)
	await W.settle(start)
	g.mode = before[0]
	C.camps_enabled = before[1]
	C.force_armed = before[2]
	C.story_calm = before[3]
	if before[4] == null:
		g.params.erase("god")


func _ticks(n: int) -> void:
	for i in n:
		await t.physics_frame


func _wall(at: Vector3, size: Vector3) -> StaticBody3D:
	var b := StaticBody3D.new()
	b.collision_mask = 0
	var shape := BoxShape3D.new()
	shape.size = size
	var cs := CollisionShape3D.new()
	cs.shape = shape
	b.add_child(cs)
	g.world_root.add_child(b)
	b.global_position = at
	return b


func _clear_of_solids(e: Foe) -> bool:
	return W.fit(e.pos, e.radius, e.height)


## The places where foes used to stand inside trunks or on top of them.
func _ground() -> void:
	for id in ["pass_ruin_s", "wilds_den", "antique_quarry", "whitecrown"]:
		var c: Dictionary = {}
		for list in [E.camps, E.elites]:
			for row in list:
				if row.id == id:
					c = row
		var at := Vector3(float(c.x), C.land_at(float(c.x), float(c.z)), float(c.z))
		P.teleport(at + Vector3(0, 0.5, 30.0))
		await W.settle(at)
		for i in 40:
			if W.ground_ready(at.x, at.z):
				break
			await _ticks(3)
		t.ok(W.ground_ready(at.x, at.z), id + ": the solids are in")
		var n := 0
		var bad := 0
		var high := 0
		for k in 8:
			if c.has("affixes"):
				E.spawn_elite(c)
			else:
				E.spawn_camp(c)
			for e: Foe in c.alive:
				n += 1
				if not _clear_of_solids(e):
					bad += 1
				if absf(e.pos.y - (e.hover if e.fly else 0.0) - C.land_at(e.pos.x, e.pos.z)) > 1.1:
					high += 1
			E.despawn_group(c)
		t.ok(n >= 8 and bad == 0, "%s: %d foes set down, %d inside a solid" % [id, n, bad])
		t.eq(high, 0, id + ": nobody stands on a trunk")
		if id == "wilds_den":
			var spots := 0
			var stuck := 0
			var wolf: Foe = C.spawn("wolf", E.place("wolf", at.x, at.z))
			P.teleport(at + Vector3(0, 0.3, 0))
			for k in 60:
				var to: Vector3 = CombatWards.blink_spot(C, wolf)
				if to.is_finite():
					spots += 1
					if not W.fit(to, wolf.radius, wolf.height):
						stuck += 1
			t.ok(spots > 40 and stuck == 0, "a blink lands in the open (%d of 60 places, %d in a solid)" % [spots, stuck])
			C.clear()


func _wings() -> void:
	var spot := home
	var wall := _wall(spot + Vector3(5.0, 8.0, 0), Vector3(0.3, 18.0, 60.0))
	await _ticks(3)
	for type in ["raider", "moth", "paper"]:
		var e: Foe = C.spawn(type, spot + Vector3(9.0, 1.5, 0), {"aggro": true, "snap": false})
		e.ignore_calm = true
		e.cd = 0.4
		if e.data.has("swoop_cd"):
			e.data.swoop_cd = 0.6
		var least := 1e9
		var hit := false
		for i in 300:
			await t.physics_frame
			least = minf(least, e.pos.x - spot.x)
			hit = hit or e.data.get("hit", false) or e.data.get("bit", false)
		t.ok(least > 5.0 and not hit, "%s: a wall keeps it on its side (nearest %.1f m)" % [type, least])
		C.clear()
	wall.queue_free()
	await _ticks(3)
	for type in ["raider", "moth"]:
		var e: Foe = C.spawn(type, spot + Vector3(9.0, 1.5, 0), {"aggro": true, "snap": false})
		e.ignore_calm = true
		e.cd = 0.4
		e.data["trick_t"] = 99.0              # its wings are the matter here, not its hook
		if e.data.has("swoop_cd"):
			e.data.swoop_cd = 0.6
			e.data.cd = 9.0
			e.data.big_cd = 9.0
		var hit := false
		for i in 1000:                        # time for a second swoop
			await t.physics_frame
			hit = hit or e.data.get("hit", false) or e.data.get("bit", false)
			if hit:
				break
		t.ok(hit, type + ": still reaches her over open ground")
		C.clear()
	# a raider lured into a wall leaves his broom
	wall = _wall(spot + Vector3(4.0, 6.0, 0), Vector3(0.4, 14.0, 12.0))
	await _ticks(3)
	var r: Foe = C.spawn("raider", spot + Vector3(10.0, 1.0, 0), {"aggro": true, "snap": false})
	r.ignore_calm = true
	CombatRogues._swoop_go(r)
	for i in 90:
		await t.physics_frame
		if r.data.down:
			break
	t.ok(int(r.data.down) > 0 and r.exposed_t > 1.0 and r.pos.x > spot.x + 4.0, "a swoop into a wall ends in the grass beside the broom")
	C.clear()
	wall.queue_free()
	await _ticks(2)


func _sight() -> void:
	var wall := _wall(home + Vector3(4.0, 2.0, 0), Vector3(0.3, 7.0, 14.0))
	await _ticks(3)
	var e: Foe = C.spawn("golem", home + Vector3(8.0, 0.5, 0), {"yaw": -PI * 0.5})
	C.make_elite(e, ["bulwark"])
	e.data["wt"] = 99.0
	e.data["wp"] = {"x": e.pos.x, "z": e.pos.z, "rest": true}
	await _ticks(90)
	t.ok(not e.aggro, "an elite behind a wall does not know she is there")
	wall.queue_free()
	var n := 0
	while not e.aggro and n < 90:
		await t.physics_frame
		n += 1
	t.ok(e.aggro, "it notices her once the wall is gone (%d ticks)" % n)
	C.clear()


## After dark the roadside has its other foes. And a band whose time comes while she stands by does not appear before her.
func _night() -> void:
	var sky = g.sys("sky")
	var hour: float = sky.hour()
	var spot := {"id": "t_spot", "x": home.x + 20.0, "z": home.z, "r": 6.0, "day": "blob", "night": "wisp", "alive": [], "spawned": false}
	for row in [[13.0, "blob"], [23.5, "wisp"]]:
		sky.set_hour(row[0])
		await _ticks(4)
		t.eq(E._spot_kind(spot), row[1], "at %d:00 the roadside has its %s" % [int(row[0]), row[1]])
	sky.set_hour(hour)
	await _ticks(2)
	var c: Dictionary = E.make_group({"id": "t_due", "x": home.x + 30.0, "z": home.z, "r": 6.0, "kinds": [["blob_small", 1]], "respawn": 99.0, "plain": true})
	var cam = g.sys("camera")
	E.camps.append(c)
	E.state.cleared["t_due"] = E.now()
	C.camps_enabled = true
	cam.set_behind(PI * 0.5)            # she looks at the place
	cam.snap()
	await _ticks(50)
	E.state.cleared["t_due"] = E.now() - 120.0
	await _ticks(90)
	t.ok(not c.spawned, "its time has come, and she is looking: nobody steps out of the air")
	cam.set_behind(-PI * 0.5)
	cam.snap()
	await _ticks(90)
	t.ok(c.spawned, "she looks away: they are there")
	E.despawn_group(c)
	E.camps.erase(c)
	E.state.cleared.erase("t_due")
	C.camps_enabled = false


func _unseen() -> void:
	var seen: Array = []
	var fn := func(ev): seen.append(ev.id)
	g.on("combat:campCleared", fn)
	for by_her in [true, false]:
		var c: Dictionary = E.make_group({"id": "t_quiet_%s" % by_her, "x": home.x + 10.0, "z": home.z, "r": 6.0, "kinds": [["blob_small", 1]], "respawn": 99.0, "plain": true})
		E.camps.append(c)
		E.spawn_camp(c)
		t.eq(c.alive.size(), 1, "a quiet camp of one")
		var e: Foe = c.alive[0]
		if by_her:
			C.damage(e, 9999.0, {"source": P, "element": "sun"})
		else:
			C.kill(e, "storm")
		await _ticks(45)
		t.eq(c.spawned, false, "the camp is over")
		E.camps.erase(c)
	g.off("combat:campCleared", fn)
	t.eq(seen, ["t_quiet_true"], "a camp she beat before it saw her counts; one the storm took does not")
