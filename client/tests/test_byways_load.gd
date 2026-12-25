extends RefCounted
## byways, a journey gone on with through the real Continue (systems/save/flow.gd), as from the title of a program that has
## only just been started:
##   hour      the sky has the saved hour before a node asks whether its own has come
##   beside    whoever stood beside her stands there again at once, whether she was busy with them or not
##   road      the postman stands where he stood, before his first waypoint too, and walks on with her
##   barrow    the baker holds the handles of the barrow
##   ovens     a loaf in an oven is still in there, and as far as it was
## Written under user://test_byways_load/, never the player's save.

const Play := preload("res://tests/byways/play.gd")
const Places := preload("res://systems/byways/places.gd")
const TEST_DIR := "user://test_byways_load/"
const FILE_TIMEOUT := 1200.0

var t
var g
var H
var B
var P
var sv


func run(t_) -> void:
	t = t_
	await t.boot()
	g = t.root.get_node("G")
	B = g.sys("byways")
	P = g.sys("player")
	sv = g.sys("save")
	H = Play.new(t)
	var folder: String = sv.dir
	var disabled: bool = sv.disabled
	await H.begin()
	sv.dir = TEST_DIR
	sv.disabled = false
	await _hour()
	await _beside()
	await _road()
	await _barrow()
	await _beams()
	await _ovens()
	sv.erase()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_DIR))
	sv.dir = folder
	sv.disabled = disabled
	await H.finish()


## Saved, and gone on with. The sky of a program just started stands at its first second until a journey tells it the hour.
func _again() -> void:
	sv.write(true)
	var sky = g.sys("sky")
	g.sys("weather")._offset_applied = null
	sky.clock_offset = 0.0
	sky.set_time(0.0)
	await sv.flow.start_journey("continue")
	await H.R.f(3)


## No byway, h o'clock (the hour comes last: a journey without byways still has the story's held afternoon).
func _none(h := 12.0) -> void:
	sv.state["byways"] = {}
	B._queue.clear()
	B.start()
	await H.set_hour(h)


## One byway at one of its nodes at h o'clock, she two steps from p.
func _at(id: String, node: String, p: Vector3, h: float, vars := {}):
	await _none(h)
	await H.go(p + Vector3(1.6, 0, 1.0), {"snap": true, "free": true})
	B.accept(id)
	var r = B.runs[id]
	r.vars.merge(vars, true)
	if r.node != node:
		r.go(node)
	return r


func _hour() -> void:
	var stand: Vector3 = Places.at(B.quests.borrowed_sun.nodes.top.all[0].stand)
	await _at("borrowed_sun", "top", stand, 21.0)
	t.eq(B.runs.borrowed_sun.waiting, "hour", "by night the mirror waits for the sun")
	var words: String = B.runs.borrowed_sun.objective_text()
	await _again()
	t.ok(absf(B.hour() - 21.0) < 0.3, "the saved hour is the sky's (%.2f)" % B.hour())
	t.eq(B.runs.borrowed_sun.waiting, "hour", "gone on with by night it still waits")
	t.eq(B.runs.borrowed_sun.objective_text(), words, "… and the tracker says so")
	await _at("borrowed_sun", "top", stand, 12.0)
	t.eq(B.runs.borrowed_sun.waiting, "", "at noon it does not")
	await _again()
	t.ok(B.runs.borrowed_sun.waiting == "" and B.runs.borrowed_sun.objs.size() == 1, "… nor when the journey is gone on with")


func _beside() -> void:
	await _none()
	var at: Vector3 = B.people.home_of("bw_mona")
	await H.go(at + Vector3(0.6, 0, -1.6), {"snap": true, "free": true})
	t.ok(await H.R.until(func(): return B.people.is_present("bw_mona"), 8.0), "the baker is at her side of the brook")
	await _again()
	t.ok(await H.R.until(func(): return B.people.is_present("bw_mona"), 3.0), "whoever stood beside her is there when the journey goes on")
	t.ok(B.people._held.is_empty(), "… and nobody waited for her to look away (%s)" % B.people._held)


func _road() -> void:
	var row: Dictionary = B.quests.fog_post.nodes
	for n in ["wood", "hill"]:
		var from: Vector3 = B.people.home_of("bw_pepin") if n == "wood" else Places.at(row.wood.all[0].pts[-1])
		await _at("fog_post", "wood", from, 5.0)
		var man = B.people.npcs.get_npc("bw_pepin")
		if n == "hill":
			B.people._put(man, from, 0.0, "idle")
			B.runs.fog_post.go("hill")
		await H.R.wait(1.5)
		var was: Vector3 = man.pos
		t.ok(B.runs.fog_post.node == n and int(B.runs.fog_post.objs[0].st.i) == 0 and Places.flat(was, from) < 6.0, "%s: he is on his way to the first waypoint (%s)" % [n, was])
		await _again()
		var r = B.runs.get("fog_post")
		t.ok(r != null and r.node == n and r.waiting == "", "%s: the journey goes on on that road" % n)
		if r == null:
			continue
		t.ok(Places.flat(man.pos, was) < 6.0 and absf(man.pos.y - was.y) < 3.0, "%s: he stands where he stood (%s, was %s)" % [n, man.pos, was])
		t.ok(r.targets().all(func(p): return Places.flat(p, was) < 8.0), "%s: … and the pin with him (%s)" % [n, r.targets()])
		t.ok(await H.R.until(func(): return B.people.is_present("bw_pepin"), 4.0), "%s: there he is" % n)
		var there: Vector3 = man.pos
		await H.R.wait(2.0)
		t.ok(Places.flat(man.pos, there) > 1.0 and Places.flat(man.pos, Places.at(row[n].all[0].pts[0])) < Places.flat(there, Places.at(row[n].all[0].pts[0])), "%s: and walks on with her" % n)
		# a save of before that remembered no place: from where his story has him
		B.runs.fog_post.objs[0].st.erase("at")
		await _again()
		t.ok(B.people.npcs.get_npc("bw_pepin").homed and Places.flat(man.pos, from) < 8.0, "%s: an older save finds him as well (%s)" % [n, man.pos])


func _barrow() -> void:
	var at: Vector3 = Places.at(B.quests.two_bakers.nodes.cross.all[0].a)
	await _at("two_bakers", "cross", at, 12.0, {"first": "mona", "firm": 1.0})
	var o = B.runs.two_bakers.objs[0]
	t.ok(await H.R.until(func(): return B.people.is_present("bw_mona"), 8.0), "the baker is at her barrow")
	await _again()
	var r = B.runs.get("two_bakers")
	t.ok(r != null and r.node == "cross", "gone on with before the barrow is over")
	if r == null:
		return
	o = r.objs[0]
	t.ok(await H.R.until(func(): return B.people.is_present("bw_mona"), 4.0), "the baker is at her barrow again")
	t.ok(Places.flat(B.people.npcs.get_npc("bw_mona").pos, o._node.global_position) < 2.5, "… with her hands on it")


## What a swinging beam flings against the quay breaks, and the craft throws the pieces away: the bakers' pile is whole again
## before she needs it.
func _beams() -> void:
	var row: Dictionary = B.quests.two_bakers.nodes.span.all[0]
	await _at("two_bakers", "span", Places.at(row.a), 12.0)
	var r = B.runs.two_bakers
	var kinds := func() -> Array: return r.things.filter(func(p): return is_instance_valid(p)).map(func(p): return p.type)
	t.ok(kinds.call().count("bw_beam") == 2 and kinds.call().count("bw_deck") == 6, "two beams and six planks lie ready (%s)" % [kinds.call()])
	for lot in [[0, 1, 7], [1, 2, 3]]:       # the ones on top; and those the others lie on
		for p in lot.map(func(i): return r.things[i]):
			g.sys("craft").remove_part(p)
		var fast := 0.0
		for k in 30:
			await H.R.wait(0.1)
			for p in r.things:
				fast = maxf(fast, p.linear_velocity.length() if is_instance_valid(p) else 0.0)
		t.ok(kinds.call().count("bw_beam") == 2 and kinds.call().count("bw_deck") == 6, "… also after some of them broke (%s)" % [kinds.call()])
		var far := 0.0
		for p in r.things:
			far = maxf(far, Places.flat(p.global_position, Places.at(row.pile)))
		t.ok(far < 6.0 and fast < 12.0, "… on their pile (the farthest %.1f m from it), nothing flies about (%.1f m/s at most)" % [far, fast])
	B.leave("two_bakers")
	await H.R.wait(0.5)


func _ovens() -> void:
	var at: Vector3 = Places.at(B.quests.loose_pages.nodes.bake.all[0].ovens[0].at)
	await _at("loose_pages", "bake", at, 12.0)
	var o = B.runs.loose_pages.objs[0]
	o._hand(o._ovens[0])
	await H.R.wait(4.0)
	o._hand(o._ovens[1])
	await H.R.wait(0.5)
	var ages: Array = o._ovens.map(func(x): return x.age)
	t.ok(int(o.st.dough) == 3 and ages[0] > 4.0 and ages[1] > 0.3, "two loaves are in the ovens (%s)" % [ages])
	await _again()
	o = B.runs.loose_pages.objs[0]
	t.eq(int(o.st.dough), 3, "three pieces of dough are left")
	t.ok(o._ovens[0].s != o.EMPTY and o._ovens[1].s != o.EMPTY and o._ovens[2].s == o.EMPTY, "what was in the ovens is still in there")
	t.ok(absf(o._ovens[0].age - ages[0]) < 1.5 and absf(o._ovens[1].age - ages[1]) < 1.5, "… and as far as it was (%s, was %s)" % [o._ovens.map(func(x): return x.age), ages])
	t.ok(o._ovens[0].loaf != null and o._ovens[0].em != null, "one sees the loaf and its steam")
	o._ovens[0].age = o._ovens[0].t + 1.0
	await H.R.f(3)
	o._hand(o._ovens[0])
	t.ok(int(o.st.got) == 1 and o._ovens[0].s == o.EMPTY, "it comes out golden")
	await _again()
	o = B.runs.loose_pages.objs[0]
	t.ok(o._ovens[0].s == o.EMPTY and o._ovens[1].s != o.EMPTY and int(o.st.got) == 1, "… and does not come back")
	await _none()
