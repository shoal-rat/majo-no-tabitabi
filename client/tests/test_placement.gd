extends RefCounted
## She is set down safely wherever she has not walked to (player.gd put, rest_place; world.gd fit, reach): the roof she left is
## under her again after the water or a lost fight far away, a journey that was saved in a wall, in the air or on her back goes on
## from firm ground, and the houses are there when the picture comes back.

const SCRATCH := "user://test_placement/"

var t
var g
var P
var W
var sv
var meadow := Vector3.INF     # open level ground, far from houses and trees
var _shape := CapsuleShape3D.new()
var _query := PhysicsShapeQueryParameters3D.new()


func run(tt) -> void:
	t = tt
	await t.boot()
	g = t.root.get_node("G")
	P = g.sys("player")
	W = g.sys("world")
	sv = g.sys("save")
	g.sys("combat").camps_enabled = false
	P.damage_floor = null
	var old_dir: String = sv.dir
	var old_off: bool = sv.disabled
	sv.dir = SCRATCH
	sv.disabled = true
	await sv.flow.start_journey("new")
	meadow = _meadow(Vector3(600.0, 0.0, 200.0))
	t.ok(meadow.is_finite(), "an open meadow %s" % meadow)
	var roof := _roof(Vector3(-2173.0, 0.0, -481.0))
	t.ok(roof.is_finite(), "a flat roof over a closed house in the city %s" % roof)
	if roof.is_finite():
		await _back_from_far(roof)
		await _broken_saves(roof)
	await _saved_in_the_air()
	await _saved_when_down()
	await _raft_gone()
	_in_a_post()
	await _over_the_trees()
	await _fallen_out()
	await _continue_far_away()
	await _on_the_terraces()
	await _set_up_from_afar()
	await _fit()
	await _dark()
	sv.disabled = false
	sv.erase()
	sv.dir = old_dir
	sv.disabled = old_off
	W.settle(P._spawn())
	P.teleport(P._spawn())
	await t.settle_crowds()


# ---- helpers: the tests' own look at the world, whatever the game's functions do ------------------------------------

func _room(feet: Vector3) -> bool:
	_shape.radius = 0.34
	_shape.height = 1.5
	_query.shape = _shape
	_query.collision_mask = 1
	_query.transform.origin = feet + Vector3(0.0, 0.86, 0.0)
	return P.body.get_world_3d().direct_space_state.intersect_shape(_query, 1).is_empty()


## The nearest place to `at` with nothing on 6 m round it but the land itself, nearly level.
func _meadow(at: Vector3) -> Vector3:
	W.settle(Vector3(at.x, W.height_at(at.x, at.z), at.z))
	for r in range(0, 160, 5):
		for i in (16 if r > 0 else 1):
			var x := at.x + sin(TAU * i / 16.0) * r
			var z := at.z + cos(TAU * i / 16.0) * r
			var land: float = W.height_at(x, z)
			var fine: bool = not P.world_is_water(x, z) and land > 2.0
			for k in 25:
				var q := Vector3(x + (k % 5 - 2) * 3.0, 0.0, z + (k / 5 - 2) * 3.0)
				q.y = W.height_at(q.x, q.z)
				fine = fine and absf(q.y - land) < 1.5 and absf(P.ground_y_at(q.x, q.z, q.y + 30.0) - q.y) < 0.1
			if fine:
				return Vector3(x, land, z)
	return Vector3.INF


## The first flat roof near `at` with nothing but wall under it at the height of the street.
func _roof(at: Vector3) -> Vector3:
	W.settle(Vector3(at.x, W.height_at(at.x, at.z), at.z))
	for r in range(0, 60, 3):
		for i in (12 if r > 0 else 1):
			var x := at.x + sin(TAU * i / 12.0) * r
			var z := at.z + cos(TAU * i / 12.0) * r
			var land: float = W.height_at(x, z)
			var hit: Dictionary = P.ray(Vector3(x, land + 60.0, z), Vector3(x, land + 6.0, z))
			if not hit.is_empty() and hit.normal.y > 0.95 and _room(hit.position) and not _room(Vector3(x, land + 0.05, z)):
				return hit.position
	return Vector3.INF


## Deep water at least `far` metres from `from`, as near as it comes.
func _deep(from: Vector3, far: float) -> Vector3:
	for r in range(int(far), 2400, 40):
		for i in 16:
			var x := from.x + sin(TAU * i / 16.0) * r
			var z := from.z + cos(TAU * i / 16.0) * r
			if absf(x) < 2700.0 and absf(z) < 2700.0 and P.world_is_water(x, z) and W.height_at(x, z) < P.water_surface_at(x, z) - 4.0:
				return Vector3(x, P.water_surface_at(x, z), z)
	return Vector3.INF


func _stand(at: Vector3) -> void:
	W.settle(at)
	P.teleport(at + Vector3.UP * 0.02, false)
	P.hp = P.max_hp
	P.invuln = 0.0
	for i in 40:
		await t.physics_frame


func _ticks(sec: float) -> void:
	for i in int(sec * 60.0):
		await t.physics_frame


## The lowest she gets in `sec` seconds, and how often she is put somewhere else meanwhile.
func _watch(sec: float) -> Dictionary:
	var out := {"low": P.pos.y, "jumps": 0}
	var last: Vector3 = P.pos
	for i in int(sec * 60.0):
		await t.physics_frame
		out.low = minf(out.low, P.pos.y)
		if P.pos.distance_to(last) > 3.0:
			out.jumps += 1
		last = P.pos
	return out


# ---- the way back --------------------------------------------------------------------------------------------------

func _back_from_far(roof: Vector3) -> void:
	var sea := _deep(roof, 420.0)
	t.ok(sea.is_finite(), "deep water far from it %s" % sea)
	for how in ["drowned", "beaten"]:
		await _stand(roof)
		t.ok(P.grounded and P.safe.distance_to(roof) < 1.0, "%s: she stands on the roof (%s)" % [how, P.pos])
		P.teleport(sea, false)
		g.sys("camera").snap()
		var n := 0
		while n < 900 and (n < 200 or W._scan_part < 4):   # the world follows her and lets the city go
			await t.frames(1)
			n += 1
		if how == "drowned":
			P._drown()
		else:
			P.invuln = 0.0
			P.take_damage(9999.0, {"source": "test"})
			t.ok(P.dead, "beaten: down")
			await _ticks(2.9)
		var seen := await _watch(5.0)
		t.ok(P.pos.distance_to(roof) < 1.2 and P.grounded and seen.jumps == 0,
			"%s far away she is back on the roof and stays there: at %s, roof %s, lowest %.1f, put back %d times" % [how, P.pos, roof, seen.low, seen.jumps])
		t.ok(P.hp > P.max_hp - 8.5, "%s: it costs no more than the water takes (hp %.0f)" % [how, P.hp])


## A journey saved while she fell through a closed house for ever (older versions could): heals when it is loaded.
func _broken_saves(roof: Vector3) -> void:
	var land: float = W.height_at(roof.x, roof.z)
	for y in [land - 2.0, land, land + 1.0]:
		sv.reset()
		sv.state.player.x = roof.x
		sv.state.player.y = y
		sv.state.player.z = roof.z
		sv.state.player.hp = 60.0
		sv.restore_player()
		var seen := await _watch(4.0)
		t.ok(P.grounded and seen.low > land - 0.3 and seen.jumps == 0 and _room(P.pos + Vector3.UP * 0.04) and P.hp >= 60.0,
			"saved inside the house at %.1f (land %.1f) she stands free: %s, lowest %.1f, hp %.0f" % [y, land, P.pos, seen.low, P.hp])


# ---- what is saved -------------------------------------------------------------------------------------------------

func _saved_in_the_air() -> void:
	var x := meadow.x
	var z := meadow.z
	var land := meadow.y
	for state in ["air", "glide", "climb"]:
		W.settle(Vector3(x, land, z))
		P.teleport(Vector3(x, land + 60.0, z), false)
		P.set_state(state)
		var st := {}
		sv._collect_player(st)
		var under: float = P.ground_y_at(st.player.x, st.player.z, land + 60.0)
		t.ok(absf(st.player.y - under) < 0.1 and Vector2(st.player.x - x, st.player.z - z).length() < 9.0,
			"%s: the save holds the ground below, not %.0f m up (%.1f, ground %.1f)" % [state, P.pos.y - land, st.player.y, under])
	# an older save, made in the air
	sv.reset()
	sv.state.player.x = x
	sv.state.player.y = land + 60.0
	sv.state.player.z = z
	sv.state.player.hp = 50.0
	sv.disabled = false
	sv._write_text(sv.save_path(), JSON.stringify(sv.state))
	await sv.flow.start_journey("continue")
	sv.disabled = true
	await _ticks(4.0)
	t.ok(P.grounded and not P.dead and P.hp >= 50.0, "an old save made 60 m up: she stands on the ground unhurt (hp %.0f, %s)" % [P.hp, P.pos])


func _saved_when_down() -> void:
	var bank := Vector3(2220.0, 0.0, 50.0)
	bank.y = W.height_at(bank.x, bank.z)
	await _stand(bank)
	var safe: Vector3 = P.safe
	P.teleport(P.pos + Vector3(6.0, 0.5, 0.0), false)
	P.safe = safe
	P.invuln = 0.0
	P.mana = 3.0
	P.take_damage(9999.0, {"source": "test"})
	var st := {}
	sv._collect_player(st)
	var at := Vector3(st.player.x, st.player.y, st.player.z)
	t.ok(P.dead and at.distance_to(safe) < 0.1 and st.player.hp == P.max_hp and st.player.mana >= P.max_mana * 0.59,
		"saved while she lies there: the journey goes on as she would have got up (%s, hp %.0f, mana %.0f)" % [at, st.player.hp, st.player.mana])
	await _ticks(3.6)
	t.ok(not P.dead, "and she gets up")
	var sea := _deep(bank, 60.0)
	W.settle(sea)
	P.teleport(sea, false)
	P.safe = safe
	P.stam.winded = true
	P.stam.value = 0.0
	await _ticks(1.2)
	st = {}
	sv._collect_player(st)
	at = Vector3(st.player.x, st.player.y, st.player.z)
	t.ok(P.state == "swim" and P.sink_t > 0.0 and at.distance_to(safe) < 0.1, "saved while she sinks: the last bank (%s, %s)" % [at, P.state])
	# saved afloat with breath: she goes on there, and the water still knows its way back to the bank
	P.stam.fill()
	P.sink_t = 0.0
	st = {}
	sv._collect_player(st)
	t.ok(absf(st.player.y - P.water_surface_at(P.pos.x, P.pos.z)) < 0.4, "saved afloat: at the surface (%.2f)" % st.player.y)
	sv.reset()
	sv.state.player.merge(st.player, true)
	P.safe = Vector3(0.0, W.height_at(0.0, 0.0), 0.0)
	sv.restore_player()
	await _ticks(0.3)
	t.ok(P.state == "swim" and P.safe.distance_to(safe) < 0.1, "and after loading it (%s, bank %s, kept %s)" % [P.state, safe, P.safe])


## A place inside a lamp post at the foot of a house: the street beside it, not the roof over it.
func _in_a_post() -> void:
	for id: String in ["c_e3_lamp4", "c_e3_lamp6", "c_e3_lamp9"]:
		var at: Vector3 = g.sys("story").anchor(id)
		P.put(at)
		t.ok(absf(P.pos.y - at.y) < 0.8 and P.pos.distance_to(at) < 12.0 and _room(P.pos), "%s: she stands on the street at %s" % [id, P.pos - at])


## The last firm ground may be something that is gone when the water gives her back: she does not fall from where it was.
func _raft_gone() -> void:
	await _stand(meadow)
	P.safe = meadow + Vector3.UP * 40.0
	P.hp = P.max_hp
	P.put(P.safe)
	await _ticks(3.0)
	t.ok(P.grounded and P.pos.distance_to(meadow) < 9.0 and P.hp == P.max_hp and P.safe.distance_to(P.pos) < 0.5,
		"what she stood on 40 m up is gone: on the ground below, unhurt (%s, hp %.0f)" % [P.pos, P.hp])
	# and what comes under her a moment later (a stage of the story) keeps her
	var stage := StaticBody3D.new()
	var box := CollisionShape3D.new()
	box.shape = BoxShape3D.new()
	box.shape.size = Vector3(6.0, 1.0, 6.0)
	stage.add_child(box)
	P.put(meadow + Vector3.UP * 40.0)
	await _ticks(0.2)
	g.world_root.add_child(stage)
	stage.global_position = meadow + Vector3.UP * 38.4
	await _ticks(2.0)
	t.ok(P.grounded and absf(P.pos.y - meadow.y - 38.9) < 0.2, "a stage built under her a moment later holds her (%.1f m up)" % (P.pos.y - meadow.y))
	stage.queue_free()
	await _stand(meadow)


## Saved in flight over a wood: the ground beside the trunk, not the top of it.
func _over_the_trees() -> void:
	var trunk := Vector3.INF
	for c: Vector2 in [Vector2(-900.0, 120.0), Vector2(1400.0, -300.0), Vector2(600.0, 200.0), Vector2(1800.0, 300.0), Vector2(-300.0, -500.0)]:
		var land: float = W.height_at(c.x, c.y)
		W.settle(Vector3(c.x, land, c.y))
		for i in 6000:
			var x := c.x + (i % 80 - 40) * 1.5
			var z := c.y + (i / 80 - 37) * 1.5
			land = W.height_at(x, z)
			var top: float = P.ground_y_at(x, z, land + 40.0)
			if top > land + 3.0 and P.ground_normal.y > 0.9 and P.ground_y_at(x + 0.9, z, land + 40.0) < land + 1.0 \
					and P.ground_y_at(x - 0.9, z, land + 40.0) < land + 1.0 and P.ground_y_at(x, z + 0.9, land + 40.0) < land + 1.0:
				trunk = Vector3(x, top, z)
				break
		if trunk.is_finite():
			break
	t.ok(trunk.is_finite(), "a trunk with a top to stand on %s" % trunk)
	if not trunk.is_finite():
		return
	P.teleport(trunk + Vector3.UP * 25.0, false)
	P.set_state("broom")
	var st := {}
	sv._collect_player(st)
	P.set_state("air")
	var at := Vector3(st.player.x, st.player.y, st.player.z)
	t.ok(at.y < W.height_at(at.x, at.z) + 1.0 and at.distance_to(Vector3(trunk.x, at.y, trunk.z)) < 9.0 and _room(at),
		"saved over a tree: on the ground beside it (%s, trunk %s)" % [at, trunk])


## Slipped under the land: back within a second or so, not after sixty metres of fall.
func _fallen_out() -> void:
	await _stand(meadow)
	var safe: Vector3 = P.safe
	P.set_pos(meadow + Vector3.DOWN * 12.0)
	P.set_state("air")
	var n := 0
	while n < 600 and P.pos.distance_to(safe) > 1.0:
		await t.physics_frame
		n += 1
	t.ok(n < 90 and P.pos.distance_to(safe) < 1.0, "fallen under the land she is back after %.1f s" % (n / 60.0))
	await _ticks(1.0)


# ---- the houses are there ------------------------------------------------------------------------------------------

## As in the window: the world loads on threads and looks round from the lens, which stands behind the title at her home.
func _continue_far_away() -> void:
	var place := Vector3(-2160.0, 31.0, -480.0)
	await _stand(place)
	sv.disabled = false
	sv.write(true)
	sv.disabled = true
	await sv.flow.start_journey("new")
	W.settle(P.pos)
	await t.frames(120)
	W._sync_loads = false
	sv.disabled = false
	await sv.flow.start_journey("continue")
	sv.disabled = true
	var least := 1.0
	for i in 60:
		var have := 0
		var all := 0
		for key in W._chunks:
			if W._box_dist(P.pos, W._chunks[key].aabb) < 400.0:
				all += 1
				have += 1 if W._static.get(key) is Node3D else 0
		least = minf(least, float(have) / maxf(1.0, all))
		await t.frames(1)
	W._sync_loads = true
	t.ok(P.pos.distance_to(place) < 6.0 and least == 1.0,
		"continued far from home: every house round her stands from the first frame on (at least %.0f %%, %s)" % [least * 100.0, P.pos])


## A region's own ground is built when she comes near; a journey saved on it starts on top of it.
func _on_the_terraces() -> void:
	var lands = g.sys("regions")
	var stair = lands.place("sky_stair") if lands else null
	if stair == null:
		return
	var c: Array = stair.row.centre
	lands.settle(Vector3(c[0], 0.0, c[1]))
	W.settle(Vector3(c[0], W.height_at(c[0], c[1]), c[1]))
	var top: float = P.ground_y_at(c[0], c[1], 1000.0)
	var up := Vector3(c[0], top, c[1])
	if top < W.height_at(c[0], c[1]) + 2.0:
		return
	await _stand(up)
	var stood: Vector3 = P.pos
	var st := {}
	sv._collect_player(st)
	P.teleport(P._spawn())
	await t.frames(60)
	t.ok(stair.near_state == 0, "the hill is gone when she is far away")
	sv.reset()
	sv.state.player.merge(st.player, true)
	sv.restore_player()
	var seen := await _watch(2.0)
	t.ok(seen.low > stood.y - 0.5 and P.pos.distance_to(stood) < 1.0, "saved on the terraces: she never sinks into the hill (lowest %.1f, stood at %s, now %s)" % [seen.low, stood, P.pos])


## A step begun far from its place: only the bare land is known there. Its people and things stand on the roof, the bed and
## the wall all the same when she comes.
func _set_up_from_afar() -> void:
	var Q = g.sys("quests")
	var S = g.sys("story")
	var C = g.sys("cast")
	var home: Vector3 = P._spawn()
	W.settle(home)
	P.teleport(home, true)
	await _ticks(0.5)
	Q.debug_skip_to("mages", "repair")
	W.settle(home)
	P.teleport(home, true)
	C.stage(true)
	await _ticks(0.5)
	await _stand(S.anchor("roof"))
	await _ticks(0.5)
	var saya: Vector3 = C.get_npc("saya").pos
	t.ok(saya.y > W.height_at(saya.x, saya.z) + 3.0 and absf(saya.y - P.ground_y_at(saya.x, saya.z, saya.y + 1.0)) < 0.05,
		"Saya waits on the broken roof (%s, the land %.1f)" % [saya, W.height_at(saya.x, saya.z)])
	W.settle(home)
	P.teleport(home, true)
	var t0 := Time.get_ticks_msec()
	while W.ground_ready(saya.x, saya.z) and Time.get_ticks_msec() - t0 < 20000:
		await t.process_frame
	await t.frames(10)   # the houses go a few frames after the land
	C.stage(true)
	C.get_npc("saya").pos += Vector3(0.4, 0.0, 0.0)   # as the baker's boy goes along his counter
	var moved: Vector3 = C.get_npc("saya").pos
	await _stand(S.anchor("roof"))
	await _ticks(0.5)
	t.ok(moved.y < saya.y - 3.0 and C.get_npc("saya").pos == moved, "somebody who has been moved meanwhile stays there")
	W.settle(home)
	P.teleport(home, true)
	Q.debug_skip_to("flowers", "c_e3_lamps")
	await _ticks(0.5)
	await _stand(S.anchor("c_e3_brazier"))
	await _ticks(0.5)
	var lamps: Array = S.layer.module("ep3").town.lamps
	var low := lamps.filter(func(l): return absf(l.node.position.y - P.ground_y_at(l.node.position.x, l.node.position.z, 80.0)) > 2.2)
	t.ok(lamps.size() == 10 and low.is_empty(), "the ten lamps stand on the town's wall (%d of %d do not)" % [low.size(), lamps.size()])


# ---- is there room --------------------------------------------------------------------------------------------------

func _fit() -> void:
	if not W.has_method("fit"):
		t.fail("the world can say whether a body has room")
		return
	var at := meadow
	W.settle(at)
	t.ok(W.fit(at), "open ground has room")
	t.ok(not W.fit(at - Vector3.UP * 0.6), "half in the land has none")
	var body := StaticBody3D.new()
	var box := CollisionShape3D.new()
	box.shape = BoxShape3D.new()
	box.shape.size = Vector3(4.0, 0.4, 4.0)
	body.add_child(box)
	g.world_root.add_child(body)
	body.global_position = at + Vector3.UP * 1.9
	await t.physics_frame
	t.ok(W.fit(at, 0.4, 1.6), "a shelf at 1.7 m leaves room for her")
	t.ok(not W.fit(at, 0.4, 2.4), "but not for something taller")
	body.global_position = at + Vector3(2.0 + 0.8, 1.0, 0.0)
	await t.physics_frame
	t.ok(W.fit(at, 0.4, 1.6), "a wall at arm's length leaves room for her")
	t.ok(not W.fit(at, 1.2, 1.6), "but not for something broader")
	body.queue_free()


# ---- the dark moment -----------------------------------------------------------------------------------------------

func _dark() -> void:
	var at := meadow
	await _stand(at)
	P.safe = at
	P.teleport(at + Vector3(30.0, 0.0, 0.0))
	P.safe = at
	var veil: ColorRect = g.sys("ui").screens.stage.fade_rect
	t.ok(veil.modulate.a < 0.01, "the picture is clear")
	P.invuln = 0.0
	P.take_damage(9999.0, {"source": "test"})
	var before := 1.0
	var n := 0
	while P.dead and n < 400:
		before = veil.modulate.a
		await t.physics_frame
		n += 1
	t.ok(absf(n / 60.0 - 2.8) < 0.1, "she lies there as long as ever (%.2f s)" % (n / 60.0))
	t.ok(before > 0.95, "the picture is dark when she is carried back (%.2f)" % before)
	await _ticks(0.9)
	t.ok(veil.modulate.a < 0.01, "and clear again before she can move (%.2f)" % veil.modulate.a)
	# a fade of the story goes on beside it
	var ui = g.sys("ui")
	ui.fade(1.0, 0.0)
	ui.dip(true)
	await t.frames(30)
	ui.dip(false)
	await t.frames(60)
	t.ok(veil.modulate.a > 0.99, "a fade of the story is not ended by it (%.2f)" % veil.modulate.a)
	ui.fade(0.0, 0.0)
