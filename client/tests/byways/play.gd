extends RefCounted
## play — a byway played by scripted hands (tests/test_byways_play_*.gd and the timing run): she goes to the giver, talks
## with the real keys, does every objective with her feet, her broom, her spells and her thread, and answers as the plan
## says, up to an end. Not a test file itself (the runner loads tests/test_*.gd only).
##
##   var H = Play.new(t); await H.begin()            # a journey of its own past the two episodes' apprentice part
##   var got = await H.play("loose_pages", {"pick": {"loose_pages_torn": "salt"}, "how": {"wait": "wind"}})
##   got = {end, nodes, kinds, sec (game seconds of doing), metres, chars, lines, slept (hours), minutes}
##   await H.finish()
##
## plan: pick {script: goto label | [labels]} (else "yes", "sit", the first) · how {row's `as` | its node: a way to play it}
## (see each kind below; default: well) · way {node: the `as` of the row taken in an `any` node} · cards {slot: card}
## · path {node: [Vector2, …]} (sneaking). Long ways are not walked: she is set down near the goal and the metres are
## counted (on foot below 70 m, else on the broom at its cruise); everything within reach of a goal is really played.

const Route := preload("res://tests/story/route.gd")
const KitRoute := preload("res://tests/story/kit_route.gd")
const Places := preload("res://systems/byways/places.gd")
const Cond := preload("res://systems/byways/cond.gd")

const WALK := 5.5
const FLY := 15.0
const NEAR := 16.0            # the last metres of a way are walked
const READ := 7.0             # characters a second a player reads
const LIMIT := 150.0          # game seconds one objective may take
const LIMIT_HERD := 340.0

## What hangs under the byways' root, without the people and their paper slips (there while she is near, whoever has asked
## for what).
static func hanging(B) -> Array:
	var folk: Array = B.people.npcs.list.map(func(x): return x.holder) + B.paper._slips.values()
	return B.root.get_children().filter(func(n): return not n.is_queued_for_deletion() and not folk.has(n))


## … and is not a mark that stands: nothing, once every run is over.
static func strays(B) -> Array:
	var marks: Array = B.marks.live.values().reduce(func(all, pieces): return all + pieces.map(func(p): return p.root), [])
	return hanging(B).filter(func(n): return not marks.has(n)).map(func(n): return "%s %s" % [n.name, n.get_children().map(func(c): return str(c.name))])


## How many nodes hang there.
static func built(B) -> int:
	return hanging(B).reduce(func(k, n): return k + 1 + _all(n), 0)


static func _all(n: Node) -> int:
	var k := 0
	for c in n.get_children():
		if not c.is_queued_for_deletion():
			k += 1 + _all(c)
	return k


var o_wall := Vector3.ZERO      # the middle of the fold
var t
var g
var R
var B
var P
var W
var sv
var ui
var inp
var cam
var C
var sp
var plan := {}
var out := {}
var trace := false            # print what she does
var _line = null
var _kept := {}


func _init(tt) -> void:
	t = tt
	R = Route.new(t)
	g = R.g
	P = R.P
	sv = R.sv
	ui = R.ui
	inp = R.inp
	cam = R.cam
	B = g.sys("byways")
	W = g.sys("world")
	C = g.sys("craft")
	sp = g.sys("spells")


# ---- the journey it plays in -----------------------------------------------------------------------------------------

## A journey past "apprentice" (her elements and the thread as the story gives them), dry weather, nothing written to disk.
func begin(quest := "mages", step := "") -> void:
	_kept = {"state": sv.state.duplicate(true), "pos": P.pos, "started": sv.started, "disabled": sv.disabled, "god": g.params.get("god")}
	sv.disabled = true
	sv.started = true
	g.mode = "play"
	g.params["god"] = true
	sv.state["byways"] = {}
	sv.set_flag("addenda", -1)      # a journey of today: no page about what is new opens (systems/onboarding/addenda.gd)
	R.Q.debug_skip_to(quest, step if step != "" else str(R.Q.defs[quest].steps[0].id))
	B.start()
	dry()
	await R.f(3)


func dry() -> void:
	g.sys("weather").force({"cover": 0.3, "rain": 0.0, "warmth": 0.4, "wind": 1.0})


func finish() -> void:
	inp.sim_release_all()
	Engine.time_scale = 1.0
	if P.on_broom:
		P.dismount_broom("ground")
	if cam:
		cam.release()
	g.sys("weather").force(null)
	sv.state = _kept.state
	sv.started = _kept.started
	sv.disabled = _kept.disabled
	if _kept.god == null:
		g.params.erase("god")
	B.start()
	P.teleport(_kept.pos)
	g.mode = "play"
	await R.f(3)


## These errands are done, no other.
func errands(done: Array) -> void:
	var E = g.sys("errands")
	for id in E.by_id:
		E.estate().list.erase(id)
	for id in done:
		E.estate().list[id] = {"s": "done"}


## The hour of the day, without the byways' clock noticing.
func set_hour(h: float) -> void:
	B._run_day(true)
	await R.f(2)
	B._set_offset(float(sv.flags().get("journey_sun_offset", 0.0)) + fposmod(h - B.hour(), 24.0) * 60.0)
	await R.f(3)


# ---- one byway -------------------------------------------------------------------------------------------------------

func play(id: String, how := {}) -> Dictionary:
	plan = how.duplicate()
	out = {"id": id, "end": "", "nodes": [], "kinds": [], "sec": 0.0, "metres": 0.0, "far": 0.0, "chars": 0, "lines": 0, "slept": 0.0, "minutes": 0.0}
	var home: Vector3 = B.people.home_of(str(B.quests[id].giver))
	await go(home, {"free": true})
	await go(beside(home), {"free": true})
	var clock0: float = B.bstate().slept
	var t0: float = R.game_time()
	if not B.runs.has(id):
		await take(id)
	if not B.runs.has(id):
		R.ok(false, "%s: taken up (offer %s, open %s)" % [id, B.offer_state(id), B._open])
		return out
	for n in 40:
		if not B.runs.has(id):
			break
		if not await node(B.runs[id]):
			break
	out.end = str(B.rec(id).get("end", ""))
	say("end %s, vars %s" % [out.end, B.rec(id).get("vars")])
	await read(func(): return not talking() and B._queue.is_empty(), 20.0)
	out.sec = R.game_time() - t0
	out.slept = (float(B.bstate().slept) - clock0) / 60.0
	out.minutes = snappedf((out.sec + out.far + out.chars / READ) / 60.0, 0.1)
	inp.sim_release_all()
	return out


## Go to its giver, hear them out and say yes (sit out the hours before it when they offer that).
func take(id: String) -> void:
	var who := str(B.quests[id].giver)
	if B.quests[id].has("job"):
		await _from_board(id)
		return
	for k in 3:
		await go(beside(B.people.home_of(who)))
		await R.until(func(): return B._open.get(id, "") != "" and B.people.is_present(who), 6.0)
		await speak_to(who)
		if B.runs.has(id):
			return


## Day work: on the day when the board has the paper that is wanted (plan.today) she reads it and tears that one off.
func _from_board(id: String) -> void:
	for k in 9:
		if B.jobs.way(id) == str(plan.today) and B.jobs.open(id):
			break
		B.bstate().slept = float(B.bstate().slept) + B.DAY
	plan["paper"] = g.t("byways.%s.paper.%s" % [id, plan.today])
	var who := str(B.quests[id].giver)
	var face := 0.0                      # it is read from its own side only
	for d: Dictionary in g.data("byways/marks", {}).get(who, {}).get("pieces", []):
		if d.k == "board":
			face = float(d.get("face", 0.0))
	await go(B.people.home_of(who) + Vector3(sin(face), 0, cos(face)) * 1.5)
	await R.f(20)
	if await use("the board"):
		await read(func(): return B.runs.has(id), 20.0)
	plan.erase("paper")


## Everything there is to do at the run's node. → false when nothing moved.
func node(r) -> bool:
	var n: String = r.node
	(out.nodes as Array).append(n)
	say("node %s %s" % [n, "(waits for %s)" % r.waiting if r.waiting != "" else ""])
	if r.waiting != "":
		await sit_out(r)
	var rows: Array = r.objs.duplicate()
	if r.def.has("any"):
		var want := str(plan.get("way", {}).get(n, ""))
		rows = rows.filter(func(o): return not o.over and (want == "" or str(o.d.get("as", "")) == want)).slice(0, 1)
	for o in rows:
		var i: int = o.index
		for k in 3:
			if r.closed or r.node != n or r.objs[i].over:
				break
			var now = r.objs[i]
			var kind := str(now.d.k)
			if not (out.kinds as Array).has(kind):
				out.kinds.append(kind)
			say("  %s %s" % [kind, str(now.d.get("as", ""))])
			var t0: float = R.game_time()
			await call("_k_" + kind, r, now, str(plan.get("how", {}).get(str(now.d.get("as", n)), "")))
			inp.sim_move(0.0, 0.0)
			say("    %.1f s, %s" % [R.game_time() - t0, "done" if now.over else ("elsewhere" if r.closed or r.node != n else "still open: " + now.progress())])
			if R.game_time() - t0 >= LIMIT and not now.over:
				break                  # the hands are stuck: two more tries would only cost time
	await read(func(): return r.closed or r.node != n, 12.0)
	var on: bool = r.closed or r.node != n
	R.ok(on, "%s/%s: played, it goes on (open: %s)" % [r.id, n, r.objs.filter(func(o): return not o.over).map(func(o): return "%s %s" % [o.d.k, o.progress()])])
	return on


## The node waits for an hour, or for hours to pass: the one who asked lets her sit it out.
func sit_out(r) -> void:
	await speak_to(str(B.quests[r.id].giver))
	if r.waiting != "" and r.hours_to_go() > 0.0:
		await B.rest(r.hours_to_go())
	await R.until(func(): return r.waiting == "", 5.0)


# ---- hands and feet --------------------------------------------------------------------------------------------------

func say(what: String) -> void:
	if trace:
		print("%7.1f  %s   she %s" % [R.game_time(), what, P.pos.snapped(Vector3.ONE * 0.1)])


func flat(p: Vector3) -> float:
	return Vector2(p.x - P.pos.x, p.z - P.pos.z).length()


func ground(p: Vector3) -> Vector3:
	return Vector3(p.x, maxf(W.height_at(p.x, p.z), R.S.ground(p.x, p.z, p.y + 3.0)) + 0.05, p.z)


## Two steps from p on the same floor: a quay is narrow.
func beside(p: Vector3) -> Vector3:
	for i in 8:
		var q := p + Vector3(1.4, 0, 1.2).rotated(Vector3.UP, i * TAU / 8.0)
		if absf(ground(q).y - p.y) < 0.7:
			return q
	return p


## To p: set down NEAR metres short of it, the rest on foot. o: r (0.7: how near), free (not counted), air (stay on the
## broom at p's height), snap (all the way at once).
func go(p: Vector3, o := {}) -> void:
	await R.f(2)
	await read(func(): return g.mode == "play" and not B.talking, 40.0)
	var dist := flat(p)
	var way := Vector2(dist, maxf(0.0, absf(p.y - P.pos.y) - 6.0)).length()     # up a mountain is a way too
	if not o.get("free", false):
		out.metres += way
	if o.get("air", false):
		if not P.on_broom:
			if not P.mount_broom():
				say("no broom here")
			await R.f(6)
		if dist > NEAR or absf(P.pos.y - p.y) > 6.0:
			_count(way, true, o)
			var from: Vector3 = (P.pos - p).limit_length(6.0)
			P.teleport(p + Vector3(from.x, 0.4, from.z), false)
			await R.f(3)
		await fly_near(p, float(o.get("r", 1.6)))
		return
	if P.on_broom:
		P.dismount_broom("ground")
		await R.f(8)
	if dist > NEAR or o.get("snap", false) or _wet_between(p):
		_count(way, way > 70.0 or dist < NEAR, o)
		var d := Vector3(P.pos.x - p.x, 0, P.pos.z - p.z).normalized() * (0.0 if o.get("snap", false) or dist < NEAR else 7.0)
		if dist > 120.0:
			# from far off: what stands there is built once she is near
			P.teleport(p + Vector3(0, 0.3, 0), true)
			await R.f(45)
		var q := ground(p + d)
		if absf(q.y - p.y) > 3.0:
			q = p + Vector3(0, 0.05, 0)
		P.teleport(q, true)
		P.vel = Vector3.ZERO
		if cam:
			cam.snap()
		await R.f(4)
	if not await walk(p, {"r": float(o.get("r", 0.7)), "sec": 9.0}):
		say("placed at %s (blocked at %s)" % [p, P.pos])
		P.teleport(p + Vector3(0, 0.3, 0), true)
		await R.f(4)


## Water she would have to swim lies on the straight way to p (a short hop on the broom then).
func _wet_between(p: Vector3) -> bool:
	for i in range(1, 8):
		var q: Vector3 = P.pos.lerp(p, i / 8.0)
		if P.world_is_water(q.x, q.z) and R.S.ground(q.x, q.z, q.y + 2.0) < W.water_level_at(q.x, q.z) - 0.9:
			return true
	return false


func _count(dist: float, air: bool, o: Dictionary) -> void:
	if not o.get("free", false):
		out.far += dist / (FLY if air else WALK) + (4.0 if air else 0.0)


## Point her and the camera at p; forward is there from now on.
func turn(p: Vector3) -> void:
	cam.yaw = atan2(p.x - P.pos.x, p.z - P.pos.z) + PI


## Walk to p with the keys. o: r, sec, k (0-1, how far the stick is pushed), sprint, each (Callable: every frame; true stops).
## → is she there?
func walk(p: Vector3, o := {}) -> bool:
	var r := float(o.get("r", 0.7))
	var t0: float = R.game_time()
	var last := flat(p)
	var stuck := 0.0
	if o.get("sprint", false):
		inp.sim_down("sprint")
	while flat(p) > r and R.game_time() - t0 < float(o.get("sec", 30.0)):
		if o.has("each") and o.each.call():
			break
		if g.mode != "play":
			inp.sim_move(0.0, 0.0)
			await read(func(): return g.mode == "play", 30.0)
			continue
		turn(p)
		inp.sim_move(0.0, float(o.get("k", 1.0)))
		await R.f(1)
		stuck = stuck + R.ticker.dt if flat(p) > last - 0.02 else 0.0
		last = minf(last, flat(p))
		if stuck > 0.6:
			inp.sim_tap("jump")
			inp.sim_move(0.8 if int(stuck * 2.0) % 2 else -0.8, 0.6)
			await R.f(12)
			stuck += 0.2
			if stuck > 4.0:
				break
	inp.sim_move(0.0, 0.0)
	inp.sim_up("sprint")
	return flat(p) <= r + 0.15


## The last metres on the broom: towards p at its height, slowly.
func fly_near(p: Vector3, r: float) -> void:
	var t0: float = R.game_time()
	while (flat(p) > r or absf(P.pos.y - p.y) > 1.6) and R.game_time() - t0 < 12.0 and P.on_broom:
		turn(p)
		cam.pitch = -0.1
		P.broom.heading = atan2(p.x - P.pos.x, p.z - P.pos.z)
		P.broom.course = P.broom.heading
		inp.sim_move(0.0, 1.0 if flat(p) > r + absf(P.broom.speed) * 0.5 else 0.0)
		inp.sim_up("jump")
		inp.sim_up("descend")
		if P.pos.y < p.y - 0.8:
			inp.sim_down("jump")
		elif P.pos.y > p.y + 0.8:
			inp.sim_down("descend")
		await R.f(1)
	inp.sim_move(0.0, 0.0)
	inp.sim_up("jump")
	inp.sim_up("descend")
	if flat(p) > r + 1.0:
		say("still %.1f m from %s (broom %s, mode %s, speed %.1f)" % [flat(p), p, P.on_broom, g.mode, P.broom.speed])


## One frame of flight at p, with the keys: she holds back while there is more height to make than way.
func steer(p: Vector3, k := 1.0) -> void:
	turn(p)
	cam.pitch = -0.2
	P.broom.heading = atan2(p.x - P.pos.x, p.z - P.pos.z)
	P.broom.course = P.broom.heading
	var dy: float = p.y - P.pos.y - 0.9
	inp.sim_move(0.0, k if absf(dy) / 7.0 < flat(p) / maxf(4.0, absf(P.broom.speed)) + 0.4 else 0.1)
	for key in [["jump", dy > 0.7], ["descend", dy < -0.7]]:
		if key[1]:
			inp.sim_down(key[0])
		else:
			inp.sim_up(key[0])
	await R.f(1)


func still(sec: float, done := Callable()) -> void:
	inp.sim_move(0.0, 0.0)
	await R.until(func(): return done.is_valid() and done.call(), sec)


## Press interact on what is offered (waits for the prompt). → was there one?
func use(what := "") -> bool:
	if not await R.until(func(): return g.sys("interact").current != null, 5.0):
		R.ok(false, "%s: a prompt at %s" % [what, P.pos])
		return false
	inp.sim_tap("interact")
	await R.f(5)
	return true


func speak_to(who: String) -> void:
	var at = B.people.pos_of(who)
	if not (at is Vector3):
		R.ok(false, "%s is about" % who)
		return
	var n = B.people.traveller(who)
	await go(at + Vector3(sin(n.face), 0, cos(n.face)) * 1.7)
	if absf(P.pos.y - at.y) > 2.0:          # somebody on a roof: up there on the broom, as anybody would
		P.teleport(at + Vector3(sin(n.face), 0.3, cos(n.face)) * 1.4, true)
		await R.f(10)
	await R.until(func(): return B.people.is_present(who), 8.0)
	if await use("words with " + who):
		await read(func(): return not B.talking and not talking(), 90.0)


func talking() -> bool:
	return g.mode == "talk" or (R.S.dialogue != null and R.S.dialogue.active)


## Read with the real keys (Space, a digit at a choice) until cond(), counting what a player reads.
func read(cond: Callable, sec: float) -> void:
	var d = ui.scr("dialogue")
	for k in int(sec * 20.0):
		if cond.call():
			return
		var cur = d.cur if d else null
		if cur != null and not is_same(cur, _line):
			_line = cur
			out.lines = int(out.get("lines", 0)) + 1
			out.chars = int(out.get("chars", 0)) + str(cur.text).length()
			for c in cur.choices:
				out.chars += str(c).length()
		if d and d.choosing:
			if plan.get("pick", {}).get("last", false) and cur.choices[-1] == B.tt("ui.pocket"):
				ui.input.press("Digit%d" % cur.choices.size())
				await R.f(3)
				continue
			ui.input.press("Digit%d" % choice(str(R.S.dialogue.cur.id).trim_prefix("byways.dlg."), cur.choices))
		elif talking():
			ui.input.press("Space")
		await R.f(3)


## Which answer: the plan's label for this script, else yes, else sit, else the first.
func choice(script: String, texts: Array) -> int:
	if plan.has("paper"):
		return texts.find(plan.paper) + 1
	var want = plan.get("pick", {}).get(script, [])
	var labels: Array = want if want is Array else [want]
	for ln in R.S.dialogue.lines("byways.dlg." + script):
		if ln is Dictionary and ln.get("choices") is Array and ln.choices.size() == texts.size() and str(ln.choices[0].text) == str(texts[0]):
			for l in labels + ["yes", "sit"]:
				for i in ln.choices.size():
					if str(ln.choices[i].get("goto", "")) == str(l):
						return i + 1
	return 1


## An element at a point, with its key and hers.
func cast(el: String, at: Vector3) -> void:
	await KitRoute._cast(R, el, at)


func look_free() -> void:
	if cam:
		cam.release()


## Fight whoever is in the list until nobody is left (charms, as fast as they come).
func beat(list: Callable, sec := 60.0) -> void:
	var t0: float = R.game_time()
	while R.game_time() - t0 < sec:
		var foes: Array = list.call()
		if foes.is_empty():
			break
		var e = foes[0]
		for x in foes:
			if x.pos.distance_squared_to(P.pos) < e.pos.distance_squared_to(P.pos):
				e = x
		if e.pos.distance_to(P.pos) > 13.0:
			look_free()
			await walk(e.pos, {"r": 9.0, "sec": 1.2, "sprint": true})
			continue
		await R.aim_at(e.center())
		inp.sim_tap("attack")
		await R.f(8)
	look_free()


# ---- every kind of objective -----------------------------------------------------------------------------------------

func _k_talk(r, o, _how: String) -> void:
	if o.d.has("npc"):
		var who := str(o.d.npc)
		await R.wait(0.7)      # people change place twice a second
		var at = B.people.pos_of(who)
		if not (at is Vector3):
			await R.until(func(): return B.people.pos_of(who) is Vector3, 5.0)
			at = B.people.pos_of(who)
		if not (at is Vector3):
			return
		if o.d.has("auto"):
			await go(at + Vector3(2.0, 0, 1.0))
			await read(func(): return o.over or r.closed, 40.0)
			return
		await R.until(func(): return B.people.is_present(who), 2.0)
		await go(at + Vector3(sin(B.people.traveller(who).face), 0, cos(B.people.traveller(who).face)) * 1.7)
		await R.until(func(): return B.people.is_present(who), 8.0)
	else:
		await go(o.place("at") + Vector3(0.8, 0, 0.8))
	if await use(str(o.d.get("npc", "at"))):
		await read(func(): return (o.over or r.closed or not B.talking) and not talking(), 90.0)


func _k_visit(_r, o, _how: String) -> void:
	await go(o.place("at") + (Vector3(0.9, 0, 0.9) if o.d.has("press") else Vector3.ZERO), {"r": 1.0})
	if o.d.has("press"):
		await use("visit")


## how "wind": a gust instead of patience (it costs what it blows away).
func _k_fight(_r, o, how: String) -> void:
	await go(o.place("at") + Vector3(-9, 0, 5), {"r": 1.5})
	await R.until(func(): return o._foes.size() > 0, 3.0)
	if how == "wind":
		for k in 6:
			if o.over or o._foes.is_empty():
				break
			await cast("wind", o._foes[0].center())
			await R.until(func(): return o.over, 1.0)
		look_free()
	await beat(func(): return [] if o.over else o._foes)


## how "wind" as above · "rash": she runs about under it three times first.
func _k_settle(_r, o, how: String) -> void:
	await go(o.place("at") + Vector3(3, 0, 3), {"r": 1.0})
	if how == "wind":
		for k in 6:
			if o.over:
				break
			await cast("wind", o._pos)
			await R.until(func(): return o.over, 1.2)
		look_free()
	if how == "rash":
		for k in 3:
			await still(6.0, func(): return o._calm > 0.7)
			await walk(o._pos, {"r": 0.6, "sec": 2.0, "sprint": true})
	await still(40.0, func(): return o.over)


## Cut off, not run after: she goes where it will be. how "wind" · "lose": she lets it go.
func _k_chase(r, o, how: String) -> void:
	await go(o._pts[o._seg], {"r": float(o.d.get("shy", 7.0)) * 1.6})
	await R.until(func(): return o.st.get("on", false), 3.0)
	if how == "lose":
		await go(o._pts[0] + Vector3(95, 0, 0), {"snap": true, "free": true})
		await R.until(func(): return o.over or not r.objs.has(o) or r.closed, 60.0)
		return
	var t0: float = R.game_time()
	while not o.over and r.objs.has(o) and not r.closed and R.game_time() - t0 < LIMIT:
		if how == "wind":
			await cast("wind", o._pos)
			await R.f(4)
			look_free()
			continue
		var p := _ahead(o)
		if flat(p) > 0.8:
			await walk(p, {"r": 0.7, "sec": 0.35, "sprint": true})
		else:
			await still(0.3, func(): return o.over)


## Where the thing can be met: the first point of its way she reaches before it does.
func _ahead(o) -> Vector3:
	var hop := float(o.d.get("stay", 0.0))
	var v := float(o.d.get("v", 11.0))
	var n: int = o._pts.size()
	var i: int = o._seg
	var gone: float = (o._rest / 0.35 if o._rest > 0.0 else 0.0) - o._s / v
	for k in n * 2:
		var a: Vector3 = o._pts[(i + k) % n]
		var nxt := (i + k + 1) % n
		if nxt == 0 and not o.d.get("loop", true):
			break
		var b: Vector3 = o._pts[nxt]
		var leg := a.distance_to(b)
		for s in ([1.0] if hop > 0.0 else [0.25, 0.5, 0.75, 1.0]):
			var q: Vector3 = a.lerp(b, s)
			if flat(q) / 8.2 + 0.2 < gone + leg * s / v:
				return q
		gone += leg / v + (hop / 0.35 if hop > 0.0 else 0.0)
	return o._pos


## Walks, and holds the guard up while a gust blows. how "rush": on the broom, as fast as it goes.
func _k_carry(r, o, how: String) -> void:
	var to: Vector3 = o.place("to")
	if how == "rush":
		await go(P.pos + Vector3(0, 5, 0), {"air": true})
		var t0: float = R.game_time()
		inp.sim_down("sprint")
		while not o.over and r.node == "carry" and R.game_time() - t0 < 60.0 and flat(to) > 20.0:
			turn(to)
			cam.pitch = -0.1
			P.broom.heading = atan2(to.x - P.pos.x, to.z - P.pos.z)
			P.broom.course = P.broom.heading
			inp.sim_move(0.0, 1.0)
			await R.f(1)
		inp.sim_release_all()
		await go(to, {"r": 2.0})
		await still(5.0, func(): return o.over)
		return
	var el = g.sys("elements")
	var guard := func() -> bool:
		if el.wind_at(P.pos + Vector3(0, 1.2, 0)).length() > 7.0:
			inp.sim_down("guard")
		else:
			inp.sim_up("guard")
		return o.over or r.closed
	for w in o._winds:
		if flat(to) > Places.flat(w.at, to):
			await walk(ground(w.at + Vector3(0, 0, -3)), {"r": 3.0, "sec": 90.0, "each": guard})
	await walk(to, {"r": float(o.d.to.get("r", 6.0)) * 0.6, "sec": 120.0, "each": guard})
	inp.sim_up("guard")
	await still(5.0, func(): return o.over)


func _k_search(_r, o, _how: String) -> void:
	# a player has to look for them first: half the circle, 14 m to each side
	var a: Dictionary = o.area()
	out.far += PI * a.r * a.r / (2.0 * 14.0) * 0.5 / WALK
	for k in 12:
		if o.over or o._items.is_empty():
			break
		var it: Dictionary = o._items[0]
		for x in o._items:
			if flat(x.pos) < flat(it.pos):
				it = x
		var land: float = W.height_at(it.pos.x, it.pos.z)
		var wet: bool = P.world_is_water(it.pos.x, it.pos.z)
		if wet or it.pos.y - land > 2.4:
			await go(it.pos + Vector3(0, -0.2 if not wet else maxf(0.0, W.water_level_at(it.pos.x, it.pos.z) + 0.9 - it.pos.y), 0), {"air": true, "r": 1.4})
		else:
			await go(it.pos + Vector3(0.7, 0, 0.7))
		var had: int = o._items.size()
		if not await use("something to pick up"):
			break
		R.ok(await R.until(func(): return o.over or o._items.size() < had, 2.0), "search: one more in hand")
	await R.until(func(): return o.over, 2.0)


func _k_put(_r, o, _how: String) -> void:
	for k in 12:
		if o.over:
			break
		var left: Array = o.targets()
		if left.is_empty():
			break
		var p: Vector3 = left[0]
		for x in left:
			if flat(x) < flat(p):
				p = x
		await go(p + Vector3(-0.9, 0, 0.5))
		if not await use("a place to put it"):
			break
		await R.f(10)


func _k_listen(_r, o, how: String) -> void:
	var p: Vector3 = o.place("source")
	if P.world_is_water(p.x, p.z):            # a stone out in the water
		await go(p, {"snap": true, "r": 0.9})
	else:
		await go(p + (P.pos - p).normalized() * 3.0 * Vector3(1, 0, 1), {"r": 1.4})
	if how == "rash":
		for k in 3:
			await still(1.5)
			await walk(P.pos + Vector3(2, 0, 0), {"r": 0.4, "sec": 1.5})
	await still(20.0, func(): return o.over)


## A gust when the sail is too slow, patience when it sings. how "tear": gust after gust.
func _k_spin(r, o, how: String) -> void:
	var i := int(o.d.i)
	await R.until(func(): return o._m() != null and o._m().hub(i) != Vector3.INF, 8.0)
	var m = o._m()
	if m == null:
		return
	var hub: Vector3 = m.hub(i)
	var spot: Vector3 = ground(hub + (P.pos - hub).normalized() * 13.0 * Vector3(1, 0, 1))
	await go(spot, {"r": 1.5})
	var t0: float = R.game_time()
	while not o.over and not r.closed and r.objs.has(o) and R.game_time() - t0 < LIMIT:
		if how == "tear" or m.state(i) < 0:
			await cast("wind", hub)
			await R.f(2)
		else:
			await R.f(4)
	look_free()


## A shepherd's walk: behind the farthest one, then all of them before her towards the gate. how "poor": she stands.
func _k_herd(r, o, how: String) -> void:
	await go(o.place("pen") + Vector3(0, 0, 50), {"r": 3.0})
	await R.until(func(): return o._f != null and o._f.g != null, 6.0)
	var f = o._f
	if f == null:
		return
	if how == "poor":
		Engine.time_scale = 4.0
		await R.until(func(): return o.over or r.closed, 400.0)
		Engine.time_scale = 1.0
		return
	var t0: float = R.game_time()
	var t1 := t0 - 9.0
	while not o.over and not r.closed and R.game_time() - t0 < LIMIT_HERD:
		await R.f(1)
		if f.g == null:                      # she was far off for a while: the fold stands there anew
			await R.until(func(): return o._f != null and o._f.g != null, 6.0)
			f = o._f if o._f else f
			continue
		if trace and R.game_time() - t1 > 15.0:
			t1 = R.game_time()
			var c := Vector2.ZERO
			var m := 0
			for i in f.g.agents.size():
				if not f.inside[i]:
					c += Vector2(f.g.agents[i].x, f.g.agents[i].z)
					m += 1
			c /= maxi(1, m)
			var e := 0.0
			for i in f.g.agents.size():
				if not f.inside[i]:
					e = maxf(e, c.distance_to(Vector2(f.g.agents[i].x, f.g.agents[i].z)))
			say("      out %d at %s spread %.1f, %.1f from the gate %s; cloud %s in %s" % [m, c.snapped(Vector2.ONE), e, c.distance_to(Vector2(f.gate(0).x, f.gate(0).z)), f.gate(0).snapped(Vector3.ONE), o._cp.snapped(Vector3.ONE), o._cin])
		await _drive(o, o._f if o._f else f)
	look_free()


func _drive(o, f) -> void:
	if f.g == null:
		return
	var gate: Vector3 = f.gate(2.0)
	o_wall = f.pen.c
	var packs := _packs(f)
	if packs.is_empty():
		# the cloud last
		await _behind(o._cp, gate, 4.0)
		return
	if packs.size() > 1:
		# the smallest one over to the nearest other
		packs.sort_custom(func(x, y): return x.n < y.n)
		var one: Dictionary = packs.pop_front()
		var to: Dictionary = packs[0]
		for q in packs:
			if q.mid.distance_to(one.mid) < to.mid.distance_to(one.mid):
				to = q
		await _behind(_tail(one, to.mid), to.mid, 3.6 + one.n * 0.4)
		return
	var it: Dictionary = packs[0]
	var most := 0.0
	var far: Vector3 = it.mid
	for a in it.all:
		var at := Vector3(a.x, 0, a.z)
		if at.distance_to(it.mid) > most:
			most = at.distance_to(it.mid)
			far = at
	if most > 6.0 + it.n * 0.4:
		await _behind(far, it.mid, 4.0)
	else:
		await _behind(_tail(it, gate), gate, 4.0 + it.n * 0.4)


## Between the middle of a pack and the one of them that is last on the way to `to`.
func _tail(q: Dictionary, to: Vector3) -> Vector3:
	var last: Vector3 = q.mid
	for a in q.all:
		var at := Vector3(a.x, 0, a.z)
		if at.distance_to(to) > last.distance_to(to):
			last = at
	return q.mid.lerp(last, 0.6)


## Those still outside, by who stands within 11 m of whom: [{all, n, mid}].
func _packs(f) -> Array:
	var left := []
	for i in f.g.agents.size():
		if not f.inside[i]:
			left.append(f.g.agents[i])
	var out := []
	while left.size():
		var all := [left.pop_back()]
		var k := 0
		while k < all.size():
			for i in range(left.size() - 1, -1, -1):
				if Vector2(left[i].x - all[k].x, left[i].z - all[k].z).length() < 11.0:
					all.append(left.pop_at(i))
			k += 1
		var mid := Vector3.ZERO
		for a in all:
			mid += Vector3(a.x, 0, a.z)
		out.append({"all": all, "n": all.size(), "mid": mid / all.size()})
	return out


## Stand on the far side of p seen from `to`, `d` metres off it, going round it when she is on the wrong side; there, walk at it.
func _behind(p: Vector3, to: Vector3, d: float) -> void:
	var u := Vector3(p.x - to.x, 0, p.z - to.z).normalized()
	var me := Vector3(P.pos.x - p.x, 0, P.pos.z - p.z)
	if me.normalized().dot(u) < 0.55:
		# round it, wide enough not to push it the wrong way
		var side := u.cross(Vector3.UP)
		if side.dot(me) < 0.0:
			side = -side
		await walk(p + (side * 0.6 + u * 0.8).normalized() * (d + 8.0), {"r": 1.2, "sec": 0.6, "sprint": me.length() > 14.0})
	else:
		var was: Vector3 = P.pos
		await walk(p + u * 1.4, {"r": 0.6, "sec": 0.4, "k": 0.7 if me.length() < 9.0 else 1.0})
		if flat(was) < 0.1 and me.length() > 3.0:
			await go(P.pos + (P.pos - o_wall).normalized() * 9.0, {"r": 2.0})     # the wall of the fold is between them


# ---- the star thread -------------------------------------------------------------------------------------------------

## Beams from the pile over the gap. how "firm": two of them; else one is enough (unless the row wants a broad way).
func _k_build(r, o, how: String) -> void:
	var a: Vector3 = o.place("a")
	var b: Vector3 = o.place("b")
	var side := (b - a).cross(Vector3.UP).normalized()
	var beams: Array = r.things.filter(func(x): return is_instance_valid(x) and x.type == "bw_beam")
	var want := 2 if how == "firm" or o.d.get("firm", false) else 1
	var n := 0
	for part in beams:
		if o.over or n >= want or not is_instance_valid(part):       # (the journey was loaded under her hands: the step begins anew)
			break
		n += 1
		if _across(part, a, b) < 2.0:
			continue
		await _lay(part, _beside(part, beams, a, b, side) if want > 1 else a.lerp(b, 0.5), a)
	await still(6.0, func(): return o.over)
	if want > 1 and not o.over and not r.closed:     # one on top of the other: the upper one goes beside the lower
		beams = r.things.filter(func(x): return is_instance_valid(x) and x.type == "bw_beam" and _across(x, a, b) < 2.0)
		if beams.size() > 1:
			var up = beams[0] if beams[0].global_position.y > beams[1].global_position.y else beams[1]
			await _lay(up, _beside(up, beams, a, b, side), a)
			await still(6.0, func(): return o.over)


## How far the middle of a beam lies from the middle of the gap.
func _across(part, a: Vector3, b: Vector3) -> float:
	return Vector2(part.global_position.x - a.lerp(b, 0.5).x, part.global_position.z - a.lerp(b, 0.5).z).length()


## Where the second beam goes: a hand's breadth beside the one that lies there, on the side of the middle.
func _beside(part, beams: Array, a: Vector3, b: Vector3, side: Vector3) -> Vector3:
	var mid := a.lerp(b, 0.5)
	for x in beams:
		if is_instance_valid(x) and x != part and _across(x, a, b) < 2.0:
			var off: float = (x.global_position - mid).dot(side)
			return mid + side * (off + (0.45 if off < 0.0 else -0.45))
	return mid + side * 0.45


## One long beam: lifted at the pile, carried to the edge along its own line, let down over the gap.
func _lay(part, to: Vector3, edge: Vector3) -> void:
	var u := Vector3(to.x - edge.x, 0, to.z - edge.z).normalized()
	var stand := edge - u * 2.2
	for k in 3:
		if not is_instance_valid(part):
			return
		await go(part.global_position + u.cross(Vector3.UP) * -1.5 - u * 1.5, {"r": 0.6, "snap": k > 0})
		if P.state == "swim":                # it hangs over the edge: her thread reaches it from the quay as well
			await go(stand, {"r": 0.6, "snap": true})
		turn(P.pos + u * 10.0)
		await R.f(3)
		if not is_instance_valid(part) or not await KitRoute._grab(R, part):
			continue
		# lifted clear of the pile first, then along the quay
		await _hold(func(): return part.global_position + Vector3(0, 1.2, 0), 1.0)
		await walk(stand, {"r": 0.7, "sec": 14.0, "k": 0.8, "each": func(): _reach_to(P.pos + u * 4.5 + Vector3(0, 2.0, 0)); return false})
		turn(P.pos + u * 10.0)
		await R.f(3)
		if C.mode == "hold":                 # turned along the gap, however it lay
			C._hold.rel = C._cam_yaw().inverse() * Quaternion(Vector3.UP, atan2(u.x, u.z))
		await _hold(func(): return to + Vector3(0, 0.9, 0), 6.0, part)
		turn(P.pos + u * 10.0)
		await _hold(func(): return to + Vector3(0, 0.22, 0), 1.6)
		C.release(false)
		await R.f(40)
		if not is_instance_valid(part):
			return
		say("    beam at %s (wanted %s)" % [part.global_position, to])
		if Vector2(part.global_position.x - to.x, part.global_position.z - to.z).length() < 1.2 and absf(part.global_position.y - to.y) < 0.8:
			return


## Aim and length of the thread so that what it holds hangs at p.
func _reach_to(p: Vector3) -> void:
	if C.mode != "hold":
		return
	C.set_aim(p)
	C._hold.dist = clampf(C.hand().distance_to(p), 2.4, 13.0)


func _hold(at: Callable, sec: float, until_there = null) -> void:
	var t0: float = R.game_time()
	var p: Vector3 = at.call()
	while R.game_time() - t0 < sec and C.mode == "hold":
		_reach_to(p)
		await R.f(1)
		if is_instance_valid(until_there) and Vector2(until_there.global_position.x - p.x, until_there.global_position.z - p.z).length() < 0.3 and until_there.linear_velocity.length() < 0.6:
			return


## Over the timber with something in her arms. how "fly": first by the air, which does not count.
func _k_cross(r, o, how: String) -> void:
	var a: Vector3 = o.place("a")
	var b: Vector3 = o.place("b")
	var u := Vector3(b.x - a.x, 0, b.z - a.z).normalized()
	var there: Vector3 = b + u * (float(o.num("past", 2.2)) + 0.7)
	if how == "fly":
		await go(there, {"air": true, "free": true})
		P.dismount_broom("ground")
		await R.f(40)
		R.ok(not o.over and flat(there) < 4.0, "cross: by the air it does not count (%.1f m from there)" % flat(there))
	for k in 4:
		if o.over or r.closed or not r.objs.has(o):
			return
		await go(a - u * 3.0, {"r": 0.5, "snap": k > 0 or how == "fly"})
		await walk(there, {"r": 0.5, "sec": 14.0, "k": 0.62, "each": func(): return o.over or not r.objs.has(o)})
		await still(0.5, func(): return o.over)


func _k_load(r, o, _how: String) -> void:
	await go(o._node.global_position + Vector3(0, 0.1, 0), {"r": 1.4})
	if await use("the barrow"):
		await R.until(func(): return o.over or r.closed or not r.objs.has(o), 40.0)


## The slow oven first; what is right comes out, in whatever oven. how "early": she looks too soon once · "burn": she lets
## every one burn.
func _k_bake(r, o, how: String) -> void:
	var t0: float = R.game_time()
	var early := how == "early"
	while not o.over and not r.closed and r.objs.has(o) and R.game_time() - t0 < LIMIT:
		await R.f(1)
		var pick = null
		for v in o._ovens:
			if v.s == 0 and int(o.st.dough) > 0 and (pick == null or v.t > pick.t):
				pick = v
		var best := INF
		for v in o._ovens:
			if v.s == 0:
				continue
			var left: float = v.t - v.age      # until it is right
			if early and v.s == 1 and left > 4.0:
				pick = v
				best = -1.0
				early = false
			elif v.s == 3 or (how != "burn" and left < flat(v.at) / 5.0 + 1.5 and left < best):
				pick = v
				best = -99.0 if v.s != 3 else -1.0
		if pick == null:
			# nothing to do yet: over to the one that is next
			for v in o._ovens:
				if v.s != 0 and v.t - v.age < best:
					best = v.t - v.age
					pick = v
			if pick:
				await go(pick.at + pick.b * Vector3(0, 0, 1.5), {"r": 0.5})
				await still(0.2)
			continue
		var was: int = pick.s
		await go(pick.at + pick.b * Vector3(0, 0, 1.5), {"r": 0.5})
		if was == 1 and best < -1.0:
			await R.until(func(): return pick.s == 2, 12.0)
		await use("an oven")
		await R.f(6)


## Up on the broom, from one to the next.
func _k_rise(_r, o, _how: String) -> void:
	await go(o.place("at") + Vector3(0, 4.0, 0), {"air": true, "r": 4.0})
	for k in 40:
		if o.over or o._i >= o._notes.size():
			break
		var n: Dictionary = o._notes[o._i]
		await fly_near(n.p + Vector3(0, -0.9, 0), 2.0)
	await still(2.0, func(): return o.over)
	P.dismount_broom("ground")
	await go(o.place("at"), {"snap": true, "free": true})


## Out to the bell, down to the water, then home a length ahead of the oars.
func _k_guide(_r, o, _how: String) -> void:
	out.far += 12.0      # s until a player has found the bell in the dark
	await go(o._p + Vector3(0, 5.0, 0), {"air": true, "r": 9.0})
	var t0: float = R.game_time()
	var to: Vector3 = o.place("to")
	while not o.over and o._dock < 0.0 and R.game_time() - t0 < LIMIT:
		var gap: float = flat(o._p)
		var u := Vector3(to.x - P.pos.x, 0, to.z - P.pos.z).normalized()
		turn(P.pos + u * 20.0)
		cam.pitch = -0.1
		P.broom.heading = atan2(u.x, u.z)
		P.broom.course = P.broom.heading
		inp.sim_move(0.0, 1.0 if gap < 10.0 or (gap < 17.0 and P.broom.speed < 4.0) else 0.0)
		inp.sim_up("jump")
		inp.sim_up("descend")
		if P.pos.y < o._p.y + 3.5:
			inp.sim_down("jump")
		elif P.pos.y > o._p.y + 7.5:
			inp.sim_down("descend")
		await R.f(1)
	inp.sim_release_all()
	await still(8.0, func(): return o.over)


## Beside him, rubbing her eyes when they fall shut; how "nod": the first time she does not.
func _k_tally(r, o, how: String) -> void:
	await go(o.place("at"), {"r": 2.0})
	var t0: float = R.game_time()
	while not o.over and not r.closed and R.game_time() - t0 < LIMIT:
		await R.f(2)
		if o._sleep > 0.6 and o._nap <= 0.0 and (how != "nod" or int(o.st.get("miss", 0)) > 0):
			await use("her eyes")


## Through the rings as they light up. how "slow": at a walk, so that the other one is home before her.
func _k_race(r, o, how: String) -> void:
	await go(o.place("start") + Vector3(0, 2.5, 0), {"air": true, "r": 4.0})
	inp.sim_release_all()
	await R.until(func(): return o._t >= o.COUNT or o.over, 12.0)
	var t0: float = R.game_time()
	if how != "slow":
		inp.sim_down("sprint")
	while not o.over and not r.closed and r.objs.has(o) and R.game_time() - t0 < LIMIT and P.on_broom:
		if o._i < o._gates.size():
			await steer(o._gates[o._i].p, 0.55 if how == "slow" else 1.0)
		else:
			await R.f(1)
	inp.sim_release_all()
	if P.on_broom:
		P.dismount_broom("ground")
	await go(o.place("start"), {"snap": true, "free": true})


func _k_call(_r, o, _how: String) -> void:
	for k in 8:
		if o.over or o._i >= o._pts.size():
			break
		out.far += 14.0      # s until a player has the direction
		await go(o._pts[o._i] + Vector3(1.2, 0, 1.2), {"r": 1.0})
		await still(1.0)
	await still(2.0, func(): return o.over)


# ---- looking and thinking --------------------------------------------------------------------------------------------

func _k_sketch(_r, o, _how: String) -> void:
	await go(o.place("from") if o.d.has("from") else o.place("target") + Vector3(12, 0, 0), {"r": 1.2})
	var at: Vector3 = o.place("target")
	await R.until(func():
		var v: Vector3 = at - g.camera.global_position
		cam.yaw = atan2(-v.x, -v.z)
		cam.pitch = clampf(atan2(v.y, Vector2(v.x, v.z).length()), -0.6, 0.4)
		return o.over, 12.0)


func _k_meet(_r, o, how: String) -> void:
	await go(o.place("at"), {"r": 1.5})
	if o.d.has("wait") and await R.until(func(): return g.sys("interact").current != null, 2.0):
		await use("a place to wait")
		await R.until(func(): return not B.talking, 6.0)
	if how == "rash":
		for k in 3:
			await still(3.0)
			await walk(P.pos + Vector3(1.6, 0, 0), {"r": 0.3, "sec": 1.5})
	await still(30.0, func(): return o.over)


func _k_trail(_r, o, how: String) -> void:
	for p in o._pts:
		if o.over:
			break
		await go(p, {"r": 1.2})
		if how == "lost" and p == o._pts[1]:
			for k in 3:
				await go(p + Vector3(45, 0, 0), {"snap": true})
				await R.f(20)
				await go(p, {"snap": true})
				await R.f(20)
	await R.until(func(): return o.over, 3.0)


## The thinking board with its keys. how "wrong": the first slot is tried with a card that does not fit.
func _k_deduce(_r, o, how: String) -> void:
	await go((o.place("at") if o.d.has("at") else B.people.pos_of(str(o.d.npc))) + Vector3(-1.5, 0, 1.5))
	if not await use("the board"):
		return
	var pg = null
	if await R.until(func(): return ui.screens.get("board") != null and ui.screens.board.is_open, 4.0):
		pg = ui.screens.board
	R.ok(pg != null, "deduce: the board opens")
	if pg == null:
		return
	await R.until(func(): return float(pg.get("_age")) > 0.3, 5.0)
	await R.f(2)
	for i in pg._slots.size():
		var row: Dictionary = pg._slots[i]
		var id := str(row.id)
		var want := str(plan.get("cards", {}).get(id, row.get("card", (row.get("any", [""]) as Array)[0])))
		if how == "wrong" and i == 0:
			await _lay_card(pg, i, str(o.d.cards.filter(func(c): return c != want)[0]))
			await read(func(): return not talking(), 10.0)
		await _lay_card(pg, i, want)
		R.eq(str(o.st.placed.get(id, "")), want, "deduce: %s lies in %s" % [want, id])
	await R.f(10)
	ui.input.press("Enter")
	await R.until(func(): return not pg.is_open, 5.0)
	await R.until(func(): return o.over, 3.0)


func _lay_card(pg, slot: int, card: String) -> void:
	for k in 12:
		if pg.cur_slot == slot:
			break
		ui.input.press("ArrowDown")
		await R.f(3)
	for k in 16:
		if pg._cards.size() == 0 or str(pg._cards[pg.cur_card]) == card:
			break
		ui.input.press("ArrowRight")
		await R.f(3)
	ui.input.press("Enter")
	await R.f(4)


# ---- magic -----------------------------------------------------------------------------------------------------------

func _k_cast(_r, o, _how: String) -> void:
	await go(o.place("at") + Vector3(4, 0, 3), {"r": 1.0})
	var el := str((o.d.spell as Array)[0]) if o.d.spell is Array else str(o.d.spell)
	for k in 8:
		if o.over:
			break
		await cast(el, o.place("at") + Vector3(0, 0.4, 0))
		await R.until(func(): return o.over, 0.8)
	look_free()


func _k_combo(_r, o, _how: String) -> void:
	await go(o.place("at") + Vector3(5, 0, -3), {"r": 1.0})
	var at: Vector3 = o.place("at") + Vector3(0, 0.1, 0)
	for k in 6:
		if o.over:
			break
		await cast("water", at)
		await R.until(func(): return o.over, 0.7)
		if o.over:
			break
		await cast("fire", at)
		await R.until(func(): return o.over, 1.2)
	look_free()


func _k_restore(_r, o, _how: String) -> void:
	await go(o.place("at") + Vector3(3, 0, 3), {"r": 1.0})
	var rw = C.rewind
	for k in 3:
		if o.over:
			break
		await R.until(func(): return rw.run.is_empty(), 6.0)
		await KitRoute._mana(R, P.max_mana * 0.5)
		rw.toggle(true)
		await R.f(2)
		rw.restore_at(o.place("at") + Vector3(0, 0.2, 0))
		await R.until(func(): return o.over, 6.0)
	rw.toggle(false)
	C.clear_aim()


## The cloud over each bed in turn: a gust from the far side sends it there, a gust against it holds it over the bed.
## how "one": she lets it empty itself over the first beds.
func _k_tend(r, o, how: String) -> void:
	await go(o.place("cloud") + Vector3(0, 0, 9), {"r": 1.5})
	await R.until(func(): return o._garden() != null, 4.0)
	var t0: float = R.game_time()
	while not o.over and not r.closed and R.game_time() - t0 < 260.0:
		var G2 = o._g
		var best = null
		var least := INF
		for i in G2.beds.size():
			var want: bool = i == 0 if how == "one" else (i < 3 and G2.state(i) != 2) if how == "flood" else G2.state(i) == 0
			var gap := Places.flat(G2.beds[i].at, o._p)
			if want and gap < least:
				least = gap
				best = G2.beds[i].at
		if best == null:
			if how == "one":
				break
			await R.f(10)
			continue
		await _send_cloud(o, best)
	if how == "one":
		Engine.time_scale = 4.0
		await R.until(func(): return o.over or r.closed, 200.0)
		Engine.time_scale = 1.0
	look_free()


func _send_cloud(o, bed: Vector3) -> void:
	var to := Vector3(bed.x - o._p.x, 0, bed.z - o._p.z)
	var v: Vector3 = Vector3(o._v.x, 0, o._v.z)
	# where it will come to rest by itself
	var end: Vector3 = to - v / 0.42
	if (to.length() < 2.0 and v.length() < 1.2) or (o._on and end.length() < 2.2):
		await R.f(6)
		return
	# stand behind it, seen from where it should go
	var u := end.normalized()
	var at := ground(Vector3(o._p.x, o._p.y - 4.0, o._p.z) - u * 6.0)
	if flat(at) > 2.5:
		await walk(at, {"r": 1.6, "sec": 2.5, "sprint": true})
	await cast("wind", o._p)
	look_free()
	await R.f(8)


# ---- somebody beside her ---------------------------------------------------------------------------------------------

## how "leave": she lets the wolves have their way.
func _k_escort(r, o, how: String) -> void:
	await go(o._n.pos + Vector3(2.5, 0, 0), {"r": 1.0})
	var t0: float = R.game_time()
	while not o.over and not r.closed and r.objs.has(o) and R.game_time() - t0 < 300.0:
		if how == "leave":
			await go(o._n.pos + Vector3(9, 0, 0), {"r": 1.0, "free": true})
			await still(2.0, func(): return not r.objs.has(o))
			continue
		if not o._foes.is_empty():
			await beat(func(): return [] if o.over or not r.objs.has(o) else o._foes, 20.0)
			continue
		if flat(o._n.pos) > 3.2:
			await walk(o._n.pos, {"r": 2.4, "sec": 0.6})
		else:
			await still(0.3)
	look_free()


## how "leave": she watches it being torn up.
func _k_defend(r, o, how: String) -> void:
	await go(o.place("at") + Vector3(1.5, 0, 2), {"r": 0.8})
	if how == "leave":
		await R.until(func(): return o.over or r.closed or not r.objs.has(o), 120.0)
		return
	var t0: float = R.game_time()
	while not o.over and not r.closed and r.objs.has(o) and R.game_time() - t0 < LIMIT:
		if o._foes.is_empty():
			await still(0.4)
		else:
			await beat(func(): return [] if o.over or not r.objs.has(o) else o._foes, 15.0)


## Along the plan's path (world x, z), on foot. how "caught": straight at them.
func _k_sneak(r, o, how: String) -> void:
	var z: Vector3 = o.place("zone")
	if how == "caught":
		await go(z + Vector3(0, 0, 12), {"r": 2.0})
		await R.until(func(): return not r.objs.has(o) or r.closed, 60.0)
		return
	var way: Array = plan.get("path", {}).get(r.node, [])
	for i in way.size():
		var p := ground(Vector3(way[i].x, z.y + 20.0, way[i].y))
		if i == 0:
			await go(p, {"r": 1.0})
		else:
			await walk(p, {"r": 1.2, "sec": 40.0, "each": func(): return not r.objs.has(o) or o.over})
	await walk(o.place("to"), {"r": 3.0, "sec": 60.0, "each": func(): return not r.objs.has(o) or o.over})
	await still(4.0, func(): return o.over or not r.objs.has(o))


# ---- patience --------------------------------------------------------------------------------------------------------

## She stands where it is drawn from, sits out the hours, calls the rain, and puts it on paper when the line has run
## round the frame. how "early": once too soon.
func _k_moment(r, o, how: String) -> void:
	var when: Dictionary = o.d.get("when", {})
	await go(o.place("from"), {"r": 1.5})
	if when.has("hour") and not Cond.test({"hour": when.hour}, r):
		await use("a place to wait")
		await read(func(): return Cond.test({"hour": when.hour}, r) and not B.talking, 30.0)
	var at: Vector3 = o.place("target")
	var early := how == "early"
	var t0: float = R.game_time()
	while not o.over and not r.closed and r.objs.has(o) and R.game_time() - t0 < LIMIT:
		if o.d.has("call") and not Cond.test(when, r):
			await cast(str(o.d.call), at)
			await R.wait(1.0)
			continue
		await R.aim_at(at + Vector3(0, float(o.d.get("up", 0.0)), 0))
		if o._ready_now() and o._age > o.num("every", 13.0) - (2.0 if early else 0.0):
			inp.sim_tap("interact")
			early = false
			await R.f(4)
	look_free()


## The one who waits comes over the water: "" on the broom, slowly · "fast": first too fast · "ice": a path of ice · "raft":
## on a log that hangs on her thread.
func _k_ferry(r, o, how: String) -> void:
	var a: Vector3 = o.place("from")
	var b: Vector3 = o.place("to")
	if how == "ice":
		var n := ceili(a.distance_to(b) / 2.6)
		await go(ground(b), {"r": 1.0})
		for k in 3:
			for i in range(1, n):
				var p: Vector3 = a + o._u * (2.6 * i)
				if o.over or W.height_at(p.x, p.z) > 0.0:
					break
				if not o._solid(p):
					await cast("ice", Vector3(p.x, W.water_level_at(p.x, p.z), p.z))
					await R.f(12)
			look_free()
			say("    ice: %d floes, %s" % [g.sys("elements").floes.floes.size(), o._how])
			await still(4.0, func(): return o.over)
		await still(30.0, func(): return o.over)
		return
	if how == "raft":
		var logs: Array = r.things.filter(func(x): return is_instance_valid(x) and x.type == "log")
		var part = logs[0]
		await go(a + Vector3(0, 1.0, 0) + o._u.cross(Vector3.UP) * 0.8, {"air": true, "r": 0.5})
		P.dismount_broom("ground")
		await still(0.8)
		for k in 3:
			if o._how != "raft" and is_instance_valid(part) and await KitRoute._grab(R, part):
				await _hold(func(): return a + o._u * 2.4 + Vector3(0, 0.2, 0), 6.0, part)
				C.release(false)
				await still(2.0, func(): return o._how == "raft")
		if not is_instance_valid(part):
			return
		say("    raft: %s, the log %.1f m off" % [o._how, flat(part.global_position)])
		if await KitRoute._grab(R, part):      # out as far as the thread is long, then from the other side
			await _hold(func(): return a + o._u * 12.5, 7.0)
			C.release(false)
		look_free()
		await go(ground(b), {"r": 1.0, "air": true})
		P.dismount_broom("ground")
		await still(0.8)
		if is_instance_valid(part) and await KitRoute._grab(R, part):
			await _hold(func(): return ground(b) - o._u * 2.6, 20.0)
		look_free()
		return
	await go(a + Vector3(0, 1.0, 0) - o._u * 1.6, {"air": true, "r": 1.6})
	await still(2.0, func(): return P.broom.speed < 3.0)
	if not await use("take them on"):
		return
	var t0: float = R.game_time()
	var top: float = o.num("scream", 9.0) * (1.6 if how == "fast" else 0.8)
	while not o.over and not r.closed and R.game_time() - t0 < 60.0:
		if o.st.get("miss", 0) > 0:
			top = o.num("scream", 9.0) * 0.8
		await steer(b + Vector3(0, 1.4, 0), 1.0 if P.broom.speed < minf(top, flat(b) * 0.9 + 1.0) else 0.0)
	inp.sim_release_all()


## The beast: beaten until the thorn shows, then fire on it · "fell": beaten to the end · "night": softly, with warm hands.
func _k_hunt(r, o, how: String) -> void:
	var at: Vector3 = o.place("at")
	if how == "night":
		await set_hour(23.0)
		await go(at + Vector3(14, 0, 14), {"r": 1.5})
		await R.until(func(): return o._e != null, 5.0)
		R.ok(o._asleep, "hunt: at night it lies asleep")
		while o._e != null and flat(o._e.pos) > 2.0 and o._asleep:
			await walk(o._e.pos, {"r": 1.8, "sec": 3.0})
		await still(0.6)
		if await use("the thorn"):
			await still(9.0, func(): return o.st.has("how"))
	else:
		await go(at + Vector3(16, 0, 10), {"r": 2.0})
		await R.until(func(): return o._e != null, 5.0)
		var t0: float = R.game_time()
		while o._e != null and not o.over and not r.closed and R.game_time() - t0 < 150.0:
			var e = o._e
			P.hp = maxf(P.hp, P.max_hp * 0.5)           # what is played here is the hunt, not her footwork
			if e.pos.distance_to(P.pos) > 14.0:
				look_free()
				await walk(e.pos, {"r": 9.0, "sec": 1.2, "sprint": true})
				continue
			if o._open and how != "fell":
				await cast("fire", e.center())
			else:
				await R.aim_at(e.center())
				inp.sim_tap("attack")
				await R.f(8)
		look_free()
	await R.until(func(): return o.over, 40.0)


## Her back to the water until something touches it. how "peek": she looks round twice.
func _k_shy(r, o, how: String) -> void:
	var stand: Vector3 = o.place("stand")
	await go(stand, {"r": 1.2})
	if not is_instance_valid(o._node):
		return
	var off: Vector3 = stand + (stand - o._node.global_position).normalized() * 20.0
	var t0: float = R.game_time()
	var peeks := 2 if how == "peek" else 0
	while not o.over and not r.closed and r.objs.has(o) and R.game_time() - t0 < LIMIT:
		if peeks > 0 and o._s > o._all * (0.7 - 0.3 * peeks):
			peeks -= 1
			turn(o._node.global_position)
			var s0: float = o._s
			await R.wait(2.0)
			R.ok(o._s - s0 < 1.4, "shy: looked at, it stands still (%.1f m in 2 s)" % (o._s - s0))
		turn(off)
		await R.f(2)


## Read the bee as a player would: from close by, where her run begins and ends and how often she wags; then find the sun,
## go that far at that angle, and look into the hollow tree that stands nearest.
func _k_dance(_r, o, how: String) -> void:
	B.marks.need(str(o.d.mark))
	var pane = B.marks.piece(str(o.d.mark), "comb")
	R.ok(pane != null, "dance: the pane stands there")
	if pane == null:
		return
	await go(pane._n.to_global(Vector3(0, 0, 1.3)), {"r": 0.5})
	if not await use("the pane") or not is_instance_valid(pane._n):
		return
	R.ok(pane.close, "dance: she is close to it")
	var bee: Node3D = pane._n.get_node("Dancer")
	var wags := 0
	var from := Vector3.INF
	var to := Vector3.INF
	var t0: float = R.game_time()
	while R.game_time() - t0 < 30.0 and not (wags > 0 and pane._wag == 0 and from != Vector3.INF):
		var was: int = pane._wag
		await R.f(1)
		if not is_instance_valid(bee):
			return
		if was == 0 and pane._wag == 1:
			from = bee.position
			wags = 0
		if from != Vector3.INF and pane._wag > 0:
			wags = pane._wag
			to = bee.position
	inp.sim_move(0.0, -1.0)
	await R.f(8)
	inp.sim_move(0.0, 0.0)
	if not is_instance_valid(pane._n):
		return
	R.ok(not pane.close and P.control, "dance: a step takes her back")
	var sun: Vector3 = g.sys("sky").sun_dir
	var yaw := atan2(sun.x, sun.z) - atan2(to.x - from.x, to.y - from.y)
	var goal: Vector3 = pane._n.global_position + Vector3(sin(yaw), 0, cos(yaw)) * 50.0 * wags
	var best := 0
	for i in o.d.trees.size():
		if o.Places.flat(o.Places.at(o.d.trees[i].at), goal) < o.Places.flat(o.Places.at(o.d.trees[best].at), goal):
			best = i
	R.ok(best == int(o.d.right), "dance: %d wags at %.0f° of the sun lead to tree %d (%.0f m off)" % [wags, rad_to_deg(yaw), best, o.Places.flat(o.Places.at(o.d.trees[best].at), goal)])
	var way: Array = [best]
	if how == "lost":
		way = range(o.d.trees.size()).filter(func(i): return i != best) + [best]
	for i in way:
		var p: Vector3 = o.Places.at(o.d.trees[i].at)
		await go(p + Vector3(0, 0, 2.2), {"r": 0.8})
		await use("the hole in the tree")
		await R.f(20)


## Go along with what knows the way, or let it come after her.
func _k_follow(r, o, _how: String) -> void:
	if o.d.get("behind", false):
		await go(ground(o._n.global_position) + Vector3(3.0, 0, 0), {"r": 1.5})
		await R.until(func(): return o.st.get("on", false), 4.0)
		var to: Vector3 = o.place("to")
		if not P.on_broom:
			P.mount_broom()
		var t0: float = R.game_time()
		while not o.over and r.objs.has(o) and not r.closed and R.game_time() - t0 < LIMIT_HERD:
			var sat: bool = o.st.get("sat", false)
			var goal: Vector3 = o._n.global_position if sat else to
			var high: float = W.height_at(P.pos.x, P.pos.z) + 7.0
			var slow: bool = P.broom.speed > o.num("v", 9.0) * 0.8 or flat(o._n.global_position) > o.num("wait", 24.0) * 0.6 or flat(to) < 3.0
			await steer(Vector3(goal.x, high, goal.z), 1.0 if sat or not slow else 0.0)
		inp.sim_move(0.0, 0.0)
		inp.sim_up("jump")
		inp.sim_up("descend")
		return
	var t1: float = R.game_time()
	while not o.over and r.objs.has(o) and not r.closed and R.game_time() - t1 < LIMIT:
		var p: Vector3 = o._n.global_position
		if flat(p) > 9.0:
			await walk(p, {"r": 6.0, "sec": 1.0, "sprint": true})
		else:
			await still(0.3, func(): return o.over)


## Work the shutter: short and long as the word wants it ("wrong": the first light is one of the other kind), then watch
## the answer to its end.
func _k_signal(r, o, how: String) -> void:
	await go(o.place("stand") + Vector3(0, 0.05, 0), {"r": 0.6})
	if not await use("the lamp"):
		return
	R.ok(o._phase != "" and not P.control, "signal: she stands at the lamp")
	var slip := how == "wrong"
	var t0: float = R.game_time()
	while not o.over and r.objs.has(o) and not r.closed and R.game_time() - t0 < LIMIT:
		if o._phase == "":
			R.ok(false, "signal: she has left the lamp")
			return
		if o._phase != "send" or not o._armed:
			await R.f(2)
			continue
		var long: bool = (o._sign()[o._mark] == "-") != slip
		var had: int = o._mark
		inp.sim_down("interact")
		await still(0.8 if long else 0.2)
		inp.sim_up("interact")
		await still(0.25)
		if slip:
			R.ok(o._mark == 0 and had == 0 and int(o.st.get("miss", 0)) == 1, "signal: a wrong light starts the word again")
			slip = false


## Fish in the mist: wait for the peal, pull, and keep the strain between the ticks ("clumsy": first too early, then too hard).
func _k_fish(r, o, how: String) -> void:
	B.marks.need(str(o.d.mark))
	var rod = B.marks.piece(str(o.d.mark), "angle")
	R.ok(rod != null, "fish: the rod is there")
	if rod == null:
		return
	await go(rod._n.global_position - rod._n.global_basis.z * 1.4, {"r": 0.8})
	await R.until(func(): return not rod.rows.is_empty(), 2.0)
	if not await use("the rod"):
		return
	var slips := ["early", "torn"] if how == "clumsy" else []
	var t0: float = R.game_time()
	while not o.over and r.objs.has(o) and not r.closed and R.game_time() - t0 < LIMIT:
		var lost: int = rod.lost + int(o.st.get("miss", 0))
		match rod.state:
			"wait":
				if slips.has("early"):
					inp.sim_tap("interact")
					await R.f(6)
					R.ok(rod.lost + int(o.st.get("miss", 0)) > lost, "fish: pulled at a nibble, and it is gone")
					slips.erase("early")
			"bite":
				await still(0.35)
				inp.sim_tap("interact")
				await R.f(4)
			"reel":
				if slips.has("torn") or rod.strain < 0.52:
					inp.sim_down("interact")
				else:
					inp.sim_up("interact")
			"":
				if not await R.until(func(): return o.over, 1.5):
					await use("the rod again")
		if slips.has("torn") and rod.state == "cast" and lost > 1:
			slips.erase("torn")
		if rod.state != "reel":
			inp.sim_up("interact")
		await R.f(1)
	inp.sim_up("interact")


## Coax each thing out with the element it likes and pick it. how "wrong": the wrong element first, on each.
func _k_forage(_r, o, how: String) -> void:
	var other := {"water": "fire", "fire": "wind", "wind": "water"}
	for i in o._n.size():
		if o._has("got", i):
			continue
		if not is_instance_valid(o._n[i]):       # the journey was loaded under her hands (careless reader): the step begins anew
			return
		var p: Vector3 = o._n[i].global_position
		var by := str(o.d.beds[i].by)
		await go(p + Vector3(3.2, 0, 2.0), {"r": 0.8})
		if how == "wrong":
			var lost := int(o.st.get("miss", 0))
			await cast(other[by], p + Vector3(0, 0.3, 0))
			await R.until(func(): return int(o.st.get("miss", 0)) > lost, 1.5)
			R.ok(not o._has("up", i) and int(o.st.get("miss", 0)) > lost, "forage: %s does nothing for what wants %s" % [other[by], by])
		for k in 6:
			if o._has("up", i):
				break
			await cast(by, p + Vector3(0, 0.3, 0))
			await R.until(func(): return o._has("up", i), 0.9)
		look_free()
		R.ok(o._has("up", i), "forage: %s brings it out" % by)
		await still(1.0)
		await walk(p, {"r": 1.3, "sec": 5.0})
		await use("what has come up")
		await R.f(6)


## Something out of her bag (pick "last": the pocket).
func _k_trade(r, o, _how: String) -> void:
	await go(o.place("at") + Vector3(1.6, 0, 1.2), {"r": 0.7})
	var had: Dictionary = sv.state.inventory.duplicate()
	if await use("the pot"):
		await read(func(): return o.over and not talking(), 60.0)
	var got := str(r.vars.get(str(o.d.get("var", "")), ""))
	R.ok(got == "pocket" and had == sv.state.inventory or sv.item_count(got) == int(had.get(got, 0)) - 1, "trade: %s is hers no more" % got)


## Fan the fire and leave it: into the middle of the marks. how "boil": too much of it at first.
func _k_cook(r, o, how: String) -> void:
	await go(o.place("stand"), {"r": 0.8})
	if not await use("the pot"):
		return
	await R.f(4)
	var boils := 2 if how == "boil" else 0
	var t0: float = R.game_time()
	while not o.over and r.objs.has(o) and not r.closed and R.game_time() - t0 < LIMIT:
		if not o._on:
			await use("the pot again")
		var s: Dictionary = o.d.steps[o._step()]
		var lost := int(o.st.get("miss", 0))
		if lost < boils and o._in == null:
			inp.sim_down("interact")
		elif o._heat < (maxf(0.0, float(s.lo)) + float(s.hi)) * 0.5 - 0.03 and float(s.lo) > 0.0:
			inp.sim_down("interact")
		else:
			inp.sim_up("interact")
		await R.f(1)
	inp.sim_up("interact")
	R.ok(int(o.st.get("miss", 0)) >= boils, "cook: it boiled over when it was asked to")


## On the beat. how "deaf": the first round goes by with nobody conducting.
func _k_perform(r, o, how: String) -> void:
	await go(o.place("stand"), {"r": 0.7})
	if not await use("the baton"):
		return
	await R.f(4)
	var t0: float = R.game_time()
	while not o.over and r.objs.has(o) and not r.closed and R.game_time() - t0 < LIMIT:
		if not (how == "deaf" and int(o.st.get("miss", 0)) == 0):
			for due in o._due:
				if due != INF and absf(due - o._t) < 0.03:
					inp.sim_tap("interact")
					await R.f(3)
					break
		await R.f(1)
	R.ok(how != "deaf" or int(o.st.get("miss", 0)) > 0, "perform: nobody conducted, so from the top")


func _k_scene(r, o, _how: String) -> void:
	await go(o.place("at") + Vector3(1.0, 0, 0.6), {"r": 1.6})
	await read(func(): return (o.over or r.closed) and not talking(), 60.0)


func _k_fetch(r, o, _how: String) -> void:
	B.marks.need(str(o.d.mark))
	var g0 = B.marks.piece(str(o.d.mark), "dog")
	R.ok(g0 != null, "fetch: the dog is about")
	if g0 == null:
		return
	await go(g0._b.global_position + Vector3(3.0, 0, 3.0), {"r": 1.0})
	for k in 8:
		if o.over or r.closed:
			break
		await R.until(func(): return g0._state == "heel", 8.0)
		await walk(P.pos + Vector3(sin(k * 2.0), 0, cos(k * 2.0)) * 2.5, {"r": 0.4, "sec": 1.5})
		var had: int = g0.brought
		if await use("the stick"):
			await R.until(func(): return g0.brought > had or o.over, 14.0)
	await R.f(4)


## Lead the light to a goal and let it rest there. how: which goal (its `as`).
func _k_beam(r, o, how: String) -> void:
	await go(o.place("stand"), {"r": 0.8})
	await R.until(func(): return o._mirror() != null and o._mirror().sunny(), 8.0)
	if not await use("the mirror"):
		return
	var goal: Dictionary = o.d.goals[0]
	for x in o.d.goals:
		if str(x.get("as", "")) == how:
			goal = x
	var at := Places.at(goal.at, r)
	var e: Array = o.d.eye
	var f := -Vector2(float(e[0]), float(e[2])).normalized()
	var t0: float = R.game_time()
	while not o.over and r.objs.has(o) and not r.closed and R.game_time() - t0 < LIMIT:
		var to: Vector2 = Vector2(at.x, at.z) - o._p - o._v * 0.35
		var push: Vector2 = (to * 0.35).limit_length(1.0)
		inp.sim_move(push.dot(Vector2(-f.y, f.x)), push.dot(f))
		await R.f(1)
	inp.sim_move(0.0, 0.0)


## Three rounds of tea under the broom: gently, or (rough) with a jerk now and then, as somebody in a hurry would.
func _k_tray(r, o, how: String) -> void:
	for k in 9:
		if o.over or r.closed:
			return
		if o._t.is_empty():
			await go(o.place("from") + Vector3(1.0, 0.0, 0.6))
			if not await use("the tray"):
				return
			await R.f(4)
		var to: Vector3 = o.targets()[0]
		if not P.on_broom:
			P.mount_broom()
			await R.f(20)
		# up out of the lane first, across the roofs, down into the street before the window, and up to it
		var out_: Vector3 = _street_side(to)
		for via in [Vector3(P.pos.x, maxf(P.pos.y, 78.0), P.pos.z), Vector3(out_.x, maxf(to.y, 78.0), out_.z), out_, to]:
			var was: int = o._i
			var t0: float = R.game_time()
			while P.on_broom and P.pos.distance_to(via) > 2.6 and R.game_time() - t0 < 40.0 and not o._t.is_empty() and o._i == was:
				var gap: float = P.pos.distance_to(via)
				await steer(via, clampf(gap * 0.03, 0.12, 0.6) if how != "rough" else (1.0 if fmod(R.game_time(), 2.0) < 1.0 else 0.0))
			if o._i != was or o._t.is_empty():
				break
			inp.sim_move(0.0, 0.0)
			await R.f(10)
		if not o._t.is_empty() and P.pos.distance_to(to) < 3.3:      # else once more, from where she got to
			await use("a window")
	inp.sim_release_all()


## A place in the air some metres off a window from which one sees it, open to the sky.
func _street_side(to: Vector3) -> Vector3:
	var space: PhysicsDirectSpaceState3D = W.root.get_world_3d().direct_space_state
	for far in [9.0, 6.5, 4.5]:
		for i in 24:
			var u := Vector3.RIGHT.rotated(Vector3.UP, TAU * i / 24.0)
			var p: Vector3 = to + u * far
			var free := true
			for side in [-0.9, 0.0, 0.9]:        # as wide as she is on her broom
				var off := u.rotated(Vector3.UP, PI / 2) * float(side)
				free = free and space.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(p.x, maxf(to.y, 78.0), p.z) + off, p + off, 1)).is_empty() \
					and space.intersect_ray(PhysicsRayQueryParameters3D.create(p + off, to + u * 1.3 + off, 1)).is_empty()
			if free:
				return p
	return to


## On foot, slowly, to each of them; `rush` runs at the first one. In the dark she sends a small light first.
func _k_geckos(r, o, how: String) -> void:
	for k in 14:
		if o.over or r.closed or o._g.is_empty():
			return
		var gk: Dictionary = o._g[0]
		var at: Vector3 = gk.at
		var up: Vector3 = gk.up
		var stand := at + Vector3(up.x, 0.0, up.z).normalized() * 1.1 if absf(up.y) < 0.8 else at + Vector3(0.9, 0, 0)
		stand.y = g.sys("world").height_at(stand.x, stand.z)
		await go(stand + Vector3(up.x, 0.0, up.z) * 4.0)
		if o.d.get("dark", false):
			await cast("fire", at)
			await R.until(func(): return gk.lit > 0.0, 4.0)
		if how == "rush" and k == 0:
			inp.sim_down("sprint")
			await walk(stand)
			inp.sim_up("sprint")
			await R.f(40)
			continue
		await walk(stand, {"slow": true})
		if o._g.has(gk) and gk.at.distance_to(P.pos) < 2.4:
			await use("a gecko")
			await R.f(10)


## Give the stones their elements in the order the verse tells ("wrong": the last one first, six times, so that the paper helps).
func _k_stones(r, o, how: String) -> void:
	await go(o._p + Vector3(1.2, 0, 2.6), {"r": 0.8})
	await still(6.0)                        # the verse wants to be read
	for k in (6 if how == "wrong" else 0):
		await cast(str(o._order[-1] if k % 2 else o._order[2]), o._p)
		await R.until(func(): return int(o.st.get("miss", 0)) > k, 1.6)
	for k in 24:
		if o.over or o._i >= o._order.size():
			break
		var n: int = o._i
		await cast(str(o._order[n]), o._p)
		await R.until(func(): return o.over or o._i != n, 1.6)
	await R.until(func(): return o.over or r.closed, 6.0)
	look_free()
