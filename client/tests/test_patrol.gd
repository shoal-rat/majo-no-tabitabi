extends RefCounted
## Deterministic sight lines, then real shore casts. Only free-roaming groups
## have this pre-combat state. No kill/clear is manufactured when slipping by.
var C
var P
var g
var t
var brains

func _watch(e, seconds: float) -> void:
	for i in roundi(seconds * 60.0):
		C.time += 1.0 / 60.0
		brains.front(e, 1.0 / 60.0)


func run(runner) -> void:
	t = runner
	await t.boot()
	g = t.root.get_node("G")
	g.mode = "play"
	C = g.sys("combat")
	P = g.sys("player")
	var old := [P.pos, P.on_broom, P.speed, P.boosting, C.time, C.calm, C.camps_enabled]
	C.clear()
	C.camps_enabled = false
	C.calm = false
	brains = load("res://systems/combat/types.gd")
	P.speed = 0.0
	P.boosting = false
	P.on_broom = false
	P.body.global_position = Vector3(120, 10, 400)
	var e = C.spawn("wolf", P.pos + Vector3(0, 0, 11), {"yaw": 0.0, "snap": false, "roadside": true})
	e.data["wp"] = {"x": e.home.x, "z": e.home.z, "rest": true}
	e.data["wt"] = 20.0
	_watch(e, 2.0)
	t.ok(e.can_stray() and not e.aggro and e.notice == 0.0, "watch an unsuspecting patrol from behind")
	e.yaw = PI
	_watch(e, 0.48)
	t.ok(e.notice > 0.0 and not e.aggro and e.move == Vector3.ZERO, "the patrol looks before attacking")
	P.body.global_position.z -= 15.0
	_watch(e, 1.0)
	t.ok(not e.aggro and e.notice == 0.0, "there is time to turn away")
	P.body.global_position.z += 15.0
	_watch(e, 1.5)
	t.ok(e.aggro, "remain in plain view and they engage")
	P.body.global_position.z -= 35.0
	_watch(e, 2.0)
	t.ok(not e.aggro, "break contact without killing")
	for key in ["persistent", "elite", "boss"]:
		e.set(key, true)
		t.ok(not e.can_stray(), "%s stays committed" % key)
		e.set(key, false)
	e.wave = "story"
	t.ok(not e.can_stray(), "scripted waves retain their own rules")
	e.wave = null
	e.named = "guardian"
	t.ok(not e.can_stray(), "named fights cannot be drawn off")
	e.named = null
	C.despawn(e)

	P.body.global_position = Vector3(120, 1.3, 400)
	P.on_broom = true
	P.speed = 15.0
	C.skim = C.skimming()
	t.ok(C.skim, "cruising quietly above real water")
	e = C.spawn("moth", Vector3(120, 3.4, 409), {"roadside": true, "yaw": PI, "snap": false})
	e.data["wp"] = {"x": e.home.x, "z": e.home.z, "rest": true}      # it hangs there and looks her way
	e.data["wt"] = 20.0
	_watch(e, 1.7)
	t.ok(not e.aggro and e.notice == 0.0, "the low water route slips past a flying scout")
	t.eq(C.encounters.force_ambush(), null, "no random interception while skimming")
	P.boosting = true
	C.skim = C.skimming()
	_watch(e, 0.9)
	t.ok(not C.skim and e.aggro, "boosting is audible")
	P.boosting = false
	C.skim = C.skimming()
	_watch(e, 2.0)
	t.ok(not e.aggro, "a low glide lets the scout lose her")
	C.despawn(e)
	P.body.global_position = Vector3(120, 9.0, 400)
	C.skim = C.skimming()
	P.yaw = 0.0
	var amb = C.encounters.force_ambush()
	t.ok(amb != null and not amb.engaged, "a patrol ahead, not an instant fight")
	if amb != null:
		for enemy in amb.alive:
			t.ok(enemy.can_stray() and not enemy.aggro, "air patrol can be passed")
		P.body.global_position.z -= 65.0
		C.encounters._update_ambush(4.2, P, false)
		t.ok(C.encounters.ambush == null and not amb.engaged, "a detour ends the encounter silently")
	C.clear()
	P.on_broom = false
	P.speed = 0.0
	P.body.global_position = Vector3(120, 3.0, 400)
	var s = g.sys("spells")
	var o: Vector3 = P.pos + Vector3.UP
	e = C.spawn("moth", o + Vector3(12, 0, 10), {"roadside": true, "snap": false})
	C.calm = false
	g.emit("spell:rustle", {"pos": o + Vector3.RIGHT * 12.0, "source": "other", "radius": 14.0})
	t.eq(e.listen_t, 0.0, "ignore a stray enemy spell")
	s.cast("wind", "small", {"origin": o, "dir": Vector3.RIGHT})
	t.ok(e.listen_t > 4.0 and not e.aggro, "an off-axis gust distracts without damage")
	_watch(e, 0.75)
	t.ok(e.move.z < 0 and not e.aggro, "turn and move towards the rustle")
	_watch(e, 4.2)
	t.ok(e.listen_t == 0.0 and e.data.wp.x == e.home.x, "the patrol heads back")
	C.despawn(e)

	e = C.spawn("moth", Vector3(134.0, 2.0, 407.0), {"roadside": true, "snap": false})
	var dir: Vector3 = o.direction_to(Vector3(134, 0, 400))
	var cast: Dictionary = s.cast("water", "small", {"origin": o, "dir": dir, "target": null})
	t.ok(cast.has("projectile") and e.listen_t == 0.0, "water is quiet until impact")
	for i in 45:
		s.proj.update(1.0 / 60.0)
	t.ok(e.listen_t > 0.0 and e.rustle.x > 128.0 and not e.aggro, "the actual splash is heard at the point of impact")
	C.damage(e, 2.0, {"source": "player"})
	_watch(e, 0.1)
	t.ok(e.aggro and e.listen_t == 0.0, "direct damage preempts investigation")
	C.clear()
	P.on_broom = old[1]
	P.speed = old[2]
	P.boosting = old[3]
	P.teleport(old[0])
	C.time = old[4]
	C.calm = old[5]
	C.camps_enabled = old[6]
	C.skim = C.skimming()
	await t.settle_crowds()
