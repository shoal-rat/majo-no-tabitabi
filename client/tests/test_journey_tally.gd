extends RefCounted
## The journey's running totals (save.state.stats): she walks and the metres are counted, a script that moves her is
## not travel, a fall counts once, foes put out are written with the save.

var t
var g
var P
var I
var sv


func run(t_) -> void:
	t = t_
	await t.boot()
	g = t.root.get_node("G")
	P = g.sys("player")
	I = g.sys("input")
	sv = g.sys("save")
	var st0: Dictionary = sv.state.duplicate(true)
	var started0: bool = sv.started
	var disabled0: bool = sv.disabled
	sv.disabled = true
	sv.started = true
	g.mode = "play"
	var O: Vector3 = P.use_arena()
	await _ticks(30)
	sv.state.stats = {"kills": 0.0, "deaths": 0.0, "distance": 0.0}
	P._way = 0.0

	P.teleport(Vector3(O.x - 20, P.ground_y_at(O.x - 20, O.z, 1000.0), O.z))
	await _ticks(4)
	t.ok(_sum() < 1.0, "being placed somewhere is not travel (%.1f m)" % _sum())
	var from: Vector3 = P.pos
	I.sim_move(0.0, 1.0)
	await _ticks(60 * 8)
	I.sim_move(0.0, 0.0)
	await _ticks(20)
	var walked := Vector2(P.pos.x - from.x, P.pos.z - from.z).length()
	t.ok(walked > 20.0, "she walked %.1f m" % walked)
	t.ok(absf(_sum() - walked) < walked * 0.05 + 0.5, "and the tally says so (%.1f m)" % _sum())
	t.ok(float(sv.state.stats.distance) > 0.0, "written to the save's stats in steps of 20 m")

	var god: bool = g.params.has("god")
	g.params.erase("god")
	P.invuln = 0.0
	P.iframes = 0.0
	P.take_damage(9999.0, {})
	t.ok(P.dead, "she falls")
	await _until(func(): return not P.dead, 60 * 6)
	t.eq(float(sv.state.stats.deaths), 1.0, "one fall, counted once")
	if god:
		g.params["god"] = true
	t.eq(P.hp, P.max_hp, "she gets up rested")

	# an old save without the block, or with it broken, does not trip anything
	sv.state.erase("stats")
	P._tally("deaths", 1.0)
	t.eq(float(sv.state.stats.deaths), 1.0, "a save without stats gets them")

	I.sim_release_all()
	P.use_world()
	sv.state = st0
	sv.started = started0
	sv.disabled = disabled0
	await _ticks(4)


func _sum() -> float:
	return float(sv.state.stats.get("distance", 0.0)) + float(P._way)


func _ticks(n: int) -> void:
	for i in n:
		await t.physics_frame


func _until(cond: Callable, n: int) -> void:
	for i in n:
		if cond.call():
			return
		await t.physics_frame
