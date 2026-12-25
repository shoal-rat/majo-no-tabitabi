extends RefCounted
## What crosses her way in the sky (systems/winds/sky.gd, crossings/): each of the six is flown through with real keys by a
## pilot who wants what it has to give, and once by somebody who does not care; the day's purse; when nothing may come.

var t
var g
var P
var S
var W
var sv
var I
var cam
var held := {}


func run(t_) -> void:
	t = t_
	await t.boot()
	g = t.root.get_node("G")
	P = g.sys("player")
	S = g.sys("winds")
	W = g.sys("world")
	sv = g.sys("save")
	I = g.sys("input")
	cam = g.sys("camera")
	await sv.flow.start_journey("new")
	await t.frames(4)
	sv.started = true
	g.mode = "play"
	g.params["god"] = true
	S.sky.rng.seed = 20261                # the same sky each time
	sv.state.abilities["broom"] = true
	for f in ["majo_named", "majo_repaired", "majo_finished"]:
		sv.set_flag(f, true)
	sv.state.quests = {"apprentice": {"state": "done", "step": 99, "vars": {}}, "mages": {"state": "done", "step": 99, "vars": {}}, "flowers": {"state": "done", "step": 99, "vars": {}}}
	for k in S.sky.SCRIPTS:
		t.ok(g.has_text("winds.met.%s.text" % k) and g.has_text("winds.met.%s.title" % k), "the journal has a page for " + k)
	_purse()
	await _geese()
	await _sparks()
	await _kite()
	await _courier()
	await _letter()
	await _storm()
	await _left_alone()
	await _make_way()
	await _in_the_middle()
	await _never()
	for a in held:
		I.sim_up(a)
	I.sim_move(0, 0)
	await t.frames(40)
	t.eq(S.sky.root.get_child_count(), 0, "nothing of it is left behind")
	var rows: Array = S.journal()
	t.ok(rows.size() >= 6, "the journal has its pages (%d)" % rows.size())


func fair(hour: float, o := {}) -> void:
	g.sys("sky").set_hour(hour)
	var f := {"cover": 0.2, "rain": 0.0, "wind": 1.0}
	f.merge(o, true)
	g.sys("weather").force(f)
	await t.frames(3)


## On her broom over the meadows west of home, going west.
func up(x := 1880.0, z := -60.0, over := 46.0, yaw := -PI * 0.5) -> void:
	S.sky.stop()
	for a in held:
		I.sim_up(a)
	held.clear()
	I.sim_move(0, 0)
	if P.on_broom:
		P.broom.dismount("dive")
	var p := Vector3(x, maxf(W.height_at(x, z), 0.0) + over, z)
	P.teleport(p)
	P.body.global_position = p
	P.yaw = yaw
	P.vel = Vector3(sin(yaw), 0, cos(yaw)) * 12.0
	P.set_state("air")
	P.mount_broom()
	P.broom.speed = 14.0
	P.mana = P.max_mana
	cam.yaw = yaw + PI
	cam.pitch = -0.2
	I.sim_move(0, 1)
	for i in 50:
		await t.physics_frame


func hold(a: String, on: bool) -> void:
	if on and not held.has(a):
		held[a] = true
		I.sim_down(a)
	elif not on and held.has(a):
		held.erase(a)
		I.sim_up(a)


func steer(q: Vector3, boost := false, eager := 0.16) -> void:
	var to: Vector3 = q - P.pos
	cam.yaw = lerp_angle(cam.yaw, atan2(to.x, to.z) + PI, eager)
	I.sim_move(0, 1)
	hold("jump", to.y > 1.0)
	hold("descend", to.y < -1.0)
	hold("sprint", boost)


func start(kind: String) -> bool:
	var ok := false
	for i in 12:                       # a place with room for it: some want level ground, some a goal
		ok = S.sky.start(kind, P.pos, P.vel)
		if ok:
			break
		for k in 30:
			await t.physics_frame
	t.ok(ok, kind + " finds room")
	return ok


func _purse() -> void:
	var sky = S.sky
	S.wstate().sky.clear()
	t.eq(sky.pay(15, P.pos), 15, "the kite's fifteen")
	t.eq(sky.pay(40, P.pos), 40, "and forty")
	t.eq(sky.pay(20, P.pos), 5, "sixty a day and no more")
	t.eq(sky.pay(3, P.pos), 0, "not one after that")
	S.wstate().sky["day"] = -5
	t.eq(sky.pay(20, P.pos), 20, "another day, another purse")
	S.wstate().sky.clear()


func _geese() -> void:
	await fair(10.0)
	await up()
	if not await start("geese"):
		return
	var c = S.sky.now
	P.mana = 20.0
	t.ok(c.slot.distance_to(P.pos) > 35.0, "they come from behind")
	var n := 0
	var near := 999.0
	while S.sky.now == c and n < 60 * 14 and c._by < 2.0:       # she does nothing about it: they come up beside her
		steer(P.pos + Vector3(-60, 0, 0))
		await t.physics_frame
		near = minf(near, c.slot.distance_to(P.pos))
		n += 1
	var there := n / 60.0
	t.ok(c._by >= 2.0 and there < 13.0, "beside her within 13 s (%.1f)" % there)
	t.ok(near > 5.0 and near < 12.0, "and her place a lean away, not on top of her (%.1f m)" % near)
	t.ok(c._at[0].y > P.pos.y + 3.0, "the first of them stands against the sky")
	n = 0
	while S.sky.now == c and c.along < 0.0 and n < 60 * 14:
		steer(c.slot + P.vel * 0.8)
		await t.physics_frame
		n += 1
	print("SAY geese: beside her after ", snappedf(there, 0.1), " s, with them ", snappedf(n / 60.0, 0.1), " s later; mana ", snappedf(P.mana, 1.0), " goal ", c.goal)
	t.ok(c.along >= 0.0 and n < 60 * 12, "whoever leans over is one of them within 12 s (%.1f)" % (n / 60.0))
	t.ok(P.mana > 32.0, "and has her mana back by and by (%.0f)" % P.mana)
	t.eq(S.met_n("geese"), 1, "met them")
	var d0: float = Vector2(c.goal.x - P.pos.x, c.goal.z - P.pos.z).length() if c.goal.is_finite() else 0.0
	var with_them := 0
	for i in 60 * 14:
		if S.sky.now != c:
			break
		steer(c.slot + c._v * 0.9)
		await t.physics_frame
		with_them += 1 if c.slot.distance_to(P.pos) < c.HOLD else 0
	print("SAY geese: with them for ", snappedf(with_them / 60.0, 0.1), " of 14 s, ", snappedf(d0, 1.0), " m to go before, ", snappedf(Vector2(c.goal.x - P.pos.x, c.goal.z - P.pos.z).length(), 1.0), " after")
	t.ok(with_them > 60 * 10, "one can keep one's place (%.1f of 14 s)" % (with_them / 60.0))
	if c.goal.is_finite() and d0 > 200.0:
		t.ok(Vector2(c.goal.x - P.pos.x, c.goal.z - P.pos.z).length() < d0 - 60.0, "they lead her to a place she has not found")
	S.sky.stop()


func _sparks() -> void:
	await fair(23.5, {"cover": 0.1})
	await up()
	if not await start("sparks"):
		return
	var c = S.sky.now
	var n := 0
	while S.sky.now == c and n < 60 * 45:
		var best = null
		for s in c._live:
			if s.t >= 0.0 and (best == null or s.way.y < best.way.y):
				best = s
		if best:
			steer(best.way + best.v * minf(3.0, best.way.distance_to(P.pos) / 16.0), false, 0.3)
		await t.physics_frame
		n += 1
	print("SAY sparks: ", c.got, " of 5 in ", snappedf(n / 60.0, 0.1), " s")
	t.ok(c.got >= 3, "three of the five can be met by flying to them (%d)" % c.got)
	t.eq(int(S.wstate().sky.dust), c.got * 3, "three stardust each")
	t.ok(n < 60 * 36, "over within half a minute or so (%.0f s)" % (n / 60.0))


func _kite() -> void:
	await fair(11.0)
	S.wstate().sky.clear()
	await up()
	if not await start("kite"):
		return
	var c = S.sky.now
	var n := 0
	while S.sky.now == c and c.state == 0 and n < 60 * 50:
		steer(c._p + c._v * 0.5 - Vector3(0, 2, 0), c._p.distance_to(P.pos) > 40.0, 0.3)
		await t.physics_frame
		n += 1
	print("SAY kite: state ", c.state, " after ", snappedf(n / 60.0, 0.1), " s, hunt ", snappedf(c._hunt, 0.1))
	t.eq(c.state, 1, "the string can be caught in time")
	if c.state != 1:
		S.sky.stop()
		return
	n = 0
	while S.sky.now == c and c.state == 1 and n < 60 * 60:
		steer(c._home + Vector3(0, 5.0, 0), false, 0.3)
		await t.physics_frame
		n += 1
	print("SAY kite: home after ", snappedf(n / 60.0, 0.1), " s more")
	t.eq(c.state, 2, "and brought back to the child")
	t.eq(int(S.wstate().sky.get("dust", 0)), 15, "fifteen stardust")
	t.ok(sv.state.byways.rumours.size() > 0, "and what the child knows")
	S.sky.stop()


func _courier() -> void:
	await fair(10.0)
	await up(1700.0, -200.0)
	S.wstate().sky.clear()
	if not await start("courier"):
		return
	var c = S.sky.now
	var n := 0
	while S.sky.now == c and c.state < 3 and n < 60 * 110:
		if c.state < 2:
			I.sim_move(0, 1)
		else:
			steer(c.goal + Vector3(0, 6, 0), P.mana > 12.0)
		await t.physics_frame
		n += 1
	print("SAY courier: state ", c.state, " won ", c.won, " after ", snappedf(n / 60.0, 0.1), " s to ", c._name)
	t.eq(c.state, 3, "both are there")
	t.ok(c.won, "whoever spends her mana on the way is first")
	S.sky.stop()


func _letter() -> void:
	await fair(15.0)
	await up()
	sv.state.byways.rumours.clear()
	if not await start("letter"):
		return
	var c = S.sky.now
	var n := 0
	while S.sky.now == c and c._i < 4 and n < 60 * 80:
		steer(c._p, false, 0.3)
		await t.physics_frame
		n += 1
	print("SAY letter: ", c._i, " pieces in ", snappedf(n / 60.0, 0.1), " s: ", c._parts)
	t.eq(c._i, 4, "four pieces")
	for s in c._parts:
		t.ok(s != "" and not c.MARKS.contains(s[0]), "torn between two words: %s" % s)
	t.eq("".join(c._parts), c._tale.get("text", "".join(c._parts)), "together they are the sentence")
	t.ok(sv.state.byways.rumours.has(c._tale.get("id", "?")), "its place is on the map")
	S.sky.stop()


func _storm() -> void:
	await fair(15.5, {"cover": 0.5})
	await up()
	S.wstate().sky.clear()
	if not await start("storm"):
		return
	var c = S.sky.now
	var n := 0
	var hits := 0
	var hp: float = P.hp
	g.params.erase("god")
	var wettest := 0.0
	while S.sky.now == c and not c._drops.is_empty() and n < 60 * 70:
		wettest = maxf(wettest, float(g.sys("weather").state.rain))
		var best = c._drops[0]
		for d in c._drops:
			if d.p.distance_to(P.pos) < best.p.distance_to(P.pos):
				best = d
		var to: Vector3 = best.p
		if c._fuse >= 0.0:                 # she turns away from where the feelers come down
			var off := Vector3(P.pos.x - c._mark.x, 0, P.pos.z - c._mark.z)
			if (P.pos + P.vel * (c.WARN - c._fuse)).distance_to(c._mark) < c.HIT + 3.0:
				to = P.pos + (off if off.length() > 1.0 else Vector3(P.vel.z, 0, -P.vel.x)).normalized() * 40.0
		steer(to, false, 0.3)
		await t.physics_frame
		if P.hp < hp - 10.0:
			hits += 1
		hp = P.hp
		n += 1
	print("SAY storm: ", c.got, " drops, ", hits, " hits in ", snappedf(n / 60.0, 0.1), " s")
	t.ok(c.got >= 3, "its glass can be had (%d)" % c.got)
	t.ok(wettest > 0.4, "under it the weather is its own (rain %.2f)" % wettest)
	t.ok(hits <= 2, "whoever watches the feelers is seldom hit (%d)" % hits)
	t.eq(int(S.wstate().sky.dust), c.got * c.WORTH, "four stardust a drop")
	# whoever stays where it is going to strike is
	P.hp = P.max_hp
	P.iframes = 0.0
	P.invuln = 0.0
	c._inside = true
	c._mark = P.pos
	c._fuse = c.WARN - 0.02
	hp = P.hp
	for i in 4:
		await t.physics_frame
	t.ok(absf(hp - P.hp - 18.0) < 0.6, "eighteen for whoever stays under it (%.1f)" % (hp - P.hp))
	g.params["god"] = true
	S.sky.stop()
	for i in 60 * 12:
		await t.physics_frame
	t.ok(float(g.sys("weather").state.rain) < 0.1, "and when it is gone the land has its own weather again (rain %.2f)" % float(g.sys("weather").state.rain))


## Somebody who has other things to do: she flies on, and each of them ends by itself.
func _left_alone() -> void:
	for k in S.sky.SCRIPTS:
		await fair(23.5 if k == "sparks" else 14.0, {"cover": 0.1 if k == "sparks" else 0.3})
		await up(1880.0, 60.0, 60.0)
		if not await start(k):
			continue
		var n := 0
		while S.sky.now != null and n < 60 * 130:
			await t.physics_frame
			n += 1
		print("SAY alone: ", k, " gone after ", snappedf(n / 60.0, 1.0), " s")
		t.ok(S.sky.now == null, k + " ends by itself")
		await t.frames(40)
		t.eq(S.sky.root.get_child_count(), 0, k + " leaves nothing behind")


## A sleeping wind bell or a race: what is about to cross her way goes as it would go by itself, not between two pictures. The
## kite she has by its string stays with her.
func _make_way() -> void:
	for k in S.sky.SCRIPTS:
		await fair(23.5 if k == "sparks" else 14.0, {"cover": 0.1 if k == "sparks" else 0.3})
		await up(1880.0, 60.0, 60.0)
		if not await start(k):
			continue
		for i in 60 * 5:
			await t.physics_frame
		var n := 0
		while S.sky.now != null and n < 60 * 25:
			S.calm = true
			await t.physics_frame
			n += 1
		print("SAY makes way: ", k, " gone after ", snappedf(n / 60.0, 0.1), " s")
		t.ok(S.sky.now == null, k + " makes way")
		t.ok(k == "sparks" or n > 60, "%s takes its leave (%.1f s)" % [k, n / 60.0])
		await t.frames(40)
		t.eq(S.sky.root.get_child_count(), 0, k + " leaves nothing behind")
	await fair(11.0)
	await up()
	if await start("kite"):
		S.sky.now._caught()
		for i in 60:
			S.calm = true
			await t.physics_frame
		t.ok(S.sky.now != null and S.sky.now.state == 1, "the kite in her hand stays in her hand")
		S.sky.stop()
	# by night there are two that can come, and they take turns
	await fair(23.5, {"cover": 0.1})
	await up()
	S.sky._last = "sparks"
	S.sky._since = 0.0
	S.sky._wait = 0.0
	for i in 60 * 14:
		await t.physics_frame
		if S.sky.now != null:
			break
	t.eq(S.sky.kind, "geese", "after the sparks not the sparks again")
	S.sky.stop()


## A journal written while she has the kite by its string: what she has met and what the purse gave is in it, the kite is not,
## and nothing of it hangs about when it is opened again.
func _in_the_middle() -> void:
	await fair(11.0)
	await up()
	if not await start("kite"):
		return
	S.sky.now._caught()
	S.sky.pay(15, P.pos)
	await t.frames(5)
	var met: int = S.met_n("kite")
	var left: int = S.sky.left()
	var back: Dictionary = sv.sanitize_merge(sv.default_state(), JSON.parse_string(JSON.stringify(sv.state)))
	t.ok(back.has("winds"), "the journal keeps the page")
	sv.state.winds = back.winds
	S.start(true)
	await t.frames(4)
	t.ok(S.sky.now == null and S.sky.root.get_child_count() == 0, "opened again there is no kite in the air")
	t.eq(S.met_n("kite"), met, "she has met it as often as before")
	t.eq(S.sky.left(), left, "and the day's purse is as light as it was")
	S.sky.rng.seed = 20261


func _never() -> void:
	await fair(14.0)
	await up()
	t.ok(S.sky._room(P.pos), "up here something may come")
	t.ok(not S.sky._room(Vector3(P.pos.x, W.height_at(P.pos.x, P.pos.z) + 5.0, P.pos.z)), "not low over the grass")
	t.ok(not S.sky._room(Vector3(-2160, W.height_at(-2160, -560) + 30.0, -560)), "not in the streets of the City")
	await start("geese")
	g.mode = "talk"
	S._look_t = 0.0
	for i in 40:
		await t.physics_frame
	t.ok(S.sky.now == null, "a scene sends everything away")
	g.mode = "play"
