extends RefCounted
## byways, what a player does that no plan of tests/byways/lanes.gd does:
##   along     something goes with her although she follows another quest (a swarm, a string of lanterns, a light in her hand)
##   walls     a day's work taken up from far off: the lizards sit on walls that were not there yet
##   once      one mistake counts once: a step while she listens, a run at the shy boat, a fire left alone that still is hot
##   glints    whoever has looked into both wrong trees is led to the right one
##   ride      somebody speaks to her in the boat: afterwards she still sits in it
##   ice       ice that begins a step off the rock does not throw the traveller into the water
##   hours     the sun leaves the mirror, the night is already there, the lamps are lit at dusk
##   catch     the day's catch is the day's catch as soon as it is landed
##   leave     whoever speaks at the end of the soup is there

const Play := preload("res://tests/byways/play.gd")
const Places := preload("res://systems/byways/places.gd")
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
	await H.begin("flowers", "woods")          # the coast's own marks and people are there after the second episode
	H.out = {"metres": 0.0, "far": 0.0}
	await _along()
	await _walls()
	await _once()
	await _glints()
	await _ride()
	await _ice()
	await _hours()
	await _lamps()
	await _catch()
	await _leave()
	await _none()
	await H.finish()


func _none(h := 12.0) -> void:
	sv.state["byways"] = {}
	B._queue.clear()
	B.start()
	await H.set_hour(h)


## One byway at one of its nodes at h o'clock, she beside p (snap: right there).
func _at(id: String, node: String, p: Vector3, h := 12.0, vars := {}, o := {"snap": true, "free": true}):
	await _none(h)
	await H.go(p, o)
	B.accept(id)
	B._queue.clear()
	var r = B.runs[id]
	r.vars.merge(vars, true)
	if r.node != node:
		r.go(node)
		B._queue.clear()
	return r


func _misses(o) -> int:
	return int(o.st.get("miss", 0))


func _along() -> void:
	# the swarm for the box, 250 m from either end of its way, while she follows the main story
	var r = await _at("hive_ledger", "box", Vector3(-1660, 40, 70), 12.0)
	var o = r.objs[0]
	B.follow("main")
	o.st["on"] = true
	o._n.global_position = P.pos + Vector3(3, 2, 0)
	await H.R.wait(0.6)
	t.ok(Places.flat(P.pos, o.place("to")) > 225.0 and Places.flat(P.pos, o.place("from")) > 225.0, "she is far from both ends of the way")
	await H.go(P.pos + Vector3(0, 0, 14), {"free": true})
	await H.R.wait(2.5)
	t.ok(H.flat(o._n.global_position) < 8.0, "the swarm comes along whatever she follows (%.1f m off)" % H.flat(o._n.global_position))
	# six lanterns from the farm well, taken up far from the pier
	r = await _at("lantern_load", "carry", Vector3(2100, 30, 302), 17.0)
	o = r.objs[0]
	B.follow("main")
	t.ok(Places.flat(P.pos, o.place("to")) > 225.0, "the pier is far")
	await H.R.wait(1.0)
	B.start()                      # as after a load: a new string at her hand
	o = B.runs.lantern_load.objs[0]
	await H.R.wait(0.5)
	await H.go(P.pos + Vector3(16, 0, 1), {"free": true})
	t.ok(o.alive() == 6 and o._nodes.all(func(n): return H.flat(n.global_position) < 7.0), "six lanterns on the string behind her (%d alight, %s m off)" % [o.alive(), o._nodes.map(func(n): return snappedf(H.flat(n.global_position), 0.1))])
	await H.go(Vector3(2160, 30, 306), {"snap": true, "free": true})
	await H.R.wait(0.5)
	t.eq(o.alive(), 6, "… and all alight closer to the pier")
	# the light for the rower: in her hand by the bay, nowhere else
	r = await _at("lantern_load", "guide", Vector3(2060, 30, 250), 22.0, {"where": "pier"})
	o = r.objs[0]
	B.follow("main")
	await H.R.wait(5.0)
	t.ok(o._light == null and not o._lamp.visible, "far from the bay she carries no light")
	await H.go(Vector3(2346, 20, 380), {"snap": true, "free": true})
	await H.R.wait(1.2)
	t.ok(o._light != null and o._lamp.visible and H.flat(o._lamp.global_position) < 2.5, "by the bay it is in her hand")


func _walls() -> void:
	var spot := Vector3(2234, 20, 34)
	var r = await _at("job_geckos", "noon", spot)
	await H.R.f(30)
	B.start()
	var there: Array = B.runs.job_geckos.objs[0]._g.map(func(x): return absf(x.up.y) < 0.8)
	t.ok(there.has(true), "lizards on walls (%s)" % [there])
	await H.go(Vector3(700, 60, -300), {"snap": true, "free": true})
	await H.R.f(60)
	B.start()                      # loaded far away
	await H.go(spot, {"snap": true, "free": true})
	await H.R.wait(4.0)
	var after: Array = B.runs.job_geckos.objs[0]._g.map(func(x): return absf(x.up.y) < 0.8)
	t.eq(after, there, "loaded from afar they sit where they sit for whoever is there")


func _once() -> void:
	# listening on the stones off the river's mouth
	var r = await _at("tide_choir", "ear", Vector3(-233.4, 4, 797.6))
	var o = r.objs[0]
	var p: Vector3 = o.place("source")
	P.teleport(p + Vector3(0, 0.4, 0), true)
	t.ok(await H.R.until(func(): return o._t > 1.4, 8.0), "she stands and listens (%s, %s)" % [P.pos, o._t])
	H.inp.sim_move(0.0, 1.0)
	await H.R.wait(0.7)
	H.inp.sim_move(0.0, 0.0)
	await H.R.wait(1.0)
	t.eq(_misses(o), 1, "one step is one mistake")
	# the fire is left alone for the last thing in the pot
	r = await _at("crossroad_soup", "cook", Places.at(B.quests.crossroad_soup.nodes.cook.all[0].stand), 12.0, {"gift": "bread"})
	o = r.objs[0]
	o.st["step"] = o.d.steps.size() - 1
	await H.R.f(10)
	o._sit()
	o._heat = 0.84
	t.ok(await H.R.until(func(): return o.over, 14.0), "the last thing is done by itself")
	t.eq(_misses(o), 0, "… and the pot has not boiled over")
	# at the boat that is shy
	r = await _at("shy_boat", "wait", Places.at({"p": [-1186, 584]}))
	o = r.objs[0]
	o._s = 14.0
	o._put(0.0)
	var at: Vector3 = o._node.global_position
	P.teleport(at + Vector3(0, 3.0, 6.5), true)
	P.mount_broom()
	await H.R.until(func(): return o._s <= 0.5, 12.0)
	t.ok(o._s < 6.0, "it backs off (%.1f m come)" % o._s)
	t.ok(_misses(o) <= 1, "going at it once is one mistake (%d)" % _misses(o))
	if P.on_broom:
		P.dismount_broom("ground")


func _glints() -> void:
	var r = await _at("hive_ledger", "dance", Vector3(-1735, 40, -130))
	var o = r.objs[0]
	o._peek(1)
	await H.R.wait(0.3)
	t.ok(o._t <= 0.0, "one wrong tree: she goes on looking")
	o._peek(2)
	await H.R.wait(0.3)
	t.ok(o._t > 0.0, "both wrong ones: glints lead to the last")


func _ride() -> void:
	await _none()
	B.marks.put("shy_boat", 1, "loose")
	await H.go(Places.at({"p": [-1190, 591.4]}), {"snap": true, "free": true})
	t.ok(await H.R.until(func(): return B.marks.piece("shy_boat", "boat") != null, 8.0), "the boat lies at the landing")
	var b = B.marks.piece("shy_boat", "boat")
	b._board()
	await H.R.wait(1.0)
	var said := [false]
	(func():
		await g.sys("story").dialogue.play([{"who": "narrator", "text": "……"}], {"id": "test_ride"})
		said[0] = true).call()
	t.ok(await H.R.until(func():
		g.sys("ui").input.press("Enter")
		return said[0], 8.0), "a line is said on the way")
	await H.R.wait(0.5)
	t.ok(b._riding and not P.control and g.mode == "play", "she still sits: no step, no broom in mid-water (control %s)" % P.control)
	b._leave(false)
	t.ok(P.control and not b._riding, "ashore she has her legs again")
	B.marks.drop("shy_boat")


func _ice() -> void:
	var row: Dictionary = B.quests.shy_boat.nodes.over.all[0]
	var a := Places.at(row.from)
	var r = await _at("shy_boat", "over", Places.at(row.to))
	var o = r.objs[0]
	var el = g.sys("elements")
	await H.R.wait(0.5)
	t.ok(o._solid(a), "the rock carries her")
	el.add_floe(a + o._u * 4.6, 2.5, 60.0)
	await H.R.wait(1.5)
	t.ok(_misses(o) == 0 and Places.flat(o._n.pos, a) < 1.6, "ice a step off the rock: she stays where she is (%d baths, %.1f m)" % [_misses(o), Places.flat(o._n.pos, a)])
	var k := 1.8
	while k < Places.flat(a, o.place("to")):
		el.add_floe(a + o._u * k, 2.6, 90.0)
		k += 2.4
	t.ok(await H.R.until(func(): return o.over, 40.0), "with ice all the way she walks over (%.1f m from the rock, %s)" % [Places.flat(o._n.pos, a), o._how])
	t.ok(str(B.runs.shy_boat.vars.get("way")) == "ice" and _misses(o) == 0, "… and stays dry (%d)" % _misses(o))


func _hours() -> void:
	var stand := Places.at(B.quests.borrowed_sun.nodes.top.all[0].stand)
	var r = await _at("borrowed_sun", "top", stand, 15.1)
	t.ok(r.waiting == "" and await H.R.until(func(): return r.objs[0]._mirror() != null and r.objs[0]._mirror().sunny(), 4.0), "a late yes: there is still sun on the mirror")
	await H.set_hour(15.4)
	await H.R.wait(1.2)
	t.eq(r.waiting, "hour", "it is gone before she has turned it: the quest waits for the next one")
	t.ok(r.objective_text().contains("个小时") and not r.objective_text().contains("{"), "… and says how long (%s)" % r.objective_text())
	# Greta lets her sit it out
	H.plan = {"pick": {"borrowed_sun_on": "sit"}}
	await H.speak_to("bw_greta")
	t.ok(await H.R.until(func(): return r.waiting == "", 6.0) and B.hour() > 9.0 and B.hour() < 9.4, "she may sit it out in the yard (%.2f)" % B.hour())
	# clouds: the mirror is there to be touched, and there is a word
	await H.go(stand, {"snap": true, "free": true})
	g.sys("weather").force({"cover": 0.95, "rain": 0.0, "warmth": 0.4, "wind": 1.0})
	await H.R.until(func(): return r.objs[0]._mirror() != null and not r.objs[0]._mirror().sunny(), 12.0)
	t.ok(not r.objs[0]._mirror().sunny() and r.objs[0]._hots[0].o.enabled.call(), "under the clouds the mirror can still be touched")
	r.objs[0]._sit()
	t.ok(not r.objs[0]._on and g.has_text("byways.borrowed_sun.dark"), "… and she is told why nothing comes")
	H.dry()
	# Vera at eleven at night
	r = await _at("walking_stones", "night", Vector3(198, 30, -227), 23.0)
	t.eq(r.hours_to_go(), 0.0, "no hours are left when the night is there")
	H.plan = {"pick": {"walking_stones_on_night": "sit"}}
	await H.speak_to("bw_vera")
	t.ok(B.hour() > 22.9 and B.hour() < 23.6, "she does not sleep a whole day away (%.2f)" % B.hour())
	H.plan = {}


func _lamps() -> void:
	await _none(18.55)
	B.bstate().list["lantern_load"] = {"s": "done", "end": "bright", "n": "last", "t": 0.0, "runs": 1, "vars": {}}
	B.marks.put("pier_lamps", 6, "slope")
	await H.go(Vector3(2331, 20, 344), {"snap": true, "free": true})
	var lamps = B.marks.piece("pier_lamps", "lamps")
	t.ok(lamps != null, "the lanterns by the pier")
	if lamps == null:
		return
	var h := 18.55
	while lamps._lights.is_empty() and h < 20.0:
		h += 0.04
		await H.set_hour(h)
		await H.R.wait(1.1)
	var dusk: float = lamps._lights[0].l.energy if lamps._lights.size() else -1.0
	await H.set_hour(23.0)
	await H.R.wait(2.2)
	t.ok(dusk > 0.0 and dusk < 1.2, "lit while it is still half light (%.2f at %.2f)" % [dusk, h])
	t.ok(lamps._lights.size() > 0 and lamps._lights.all(func(x): return absf(x.l.energy - 1.6) < 0.05), "by night they give their whole light (%s)" % [lamps._lights.map(func(x): return x.l.energy)])


func _catch() -> void:
	await _none()
	B.marks.put("yesterday_rod", 1, "keep")
	await H.go(Vector3(675.6, 60, -1009.9), {"snap": true, "free": true})
	var rod = B.marks.piece("yesterday_rod", "angle")
	t.ok(rod != null and rod._today(), "something hangs on the cliff's rod today")
	if rod == null:
		return
	var dust: int = sv.item_count("stardust")
	rod._start()
	rod._row = rod._today_s()
	rod.state = "reel"
	rod._strip = load("res://systems/byways/strip.gd").new()
	B.root.add_child(rod._strip)
	rod.way = 0.999
	rod.strain = (rod.LO + rod.HI) * 0.5
	await H.R.f(3)
	t.eq(rod.state, "show", "it is landed")
	t.ok(sv.item_count("stardust") > dust and not rod._today(), "paid, and that was the day's catch")
	g.emit("player:damaged", {"n": 1.0})
	await H.R.f(3)
	t.ok(not rod._today(), "… also when she is hit before she has looked at it")


func _leave() -> void:
	var at: Vector3 = B.people.home_of("bw_tobias")
	var r = await _at("crossroad_soup", "fork", at + Vector3(1.6, 0, 1.2))
	await H.R.until(func(): return B.people.is_present("bw_tobias"), 6.0)
	r.vars["way"] = "leave"
	r.settle(r.objs[0])
	t.ok(await H.R.until(func(): return B.talking, 6.0), "somebody comes to the pot")
	t.ok(B.people.is_present("bw_hanne") and not B.people.is_present("bw_tobias"), "… and it is Hanne, Tobias has gone (%s, %s)" % [B.people.is_present("bw_hanne"), B.people.is_present("bw_tobias")])
	await H.read(func(): return not B.talking and not H.talking() and B._queue.is_empty(), 30.0)
