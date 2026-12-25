extends RefCounted
## Chapter one's client scenes (docs/story/scripts/ep1-01 … ep1-08.md) played from a new journey to the road out through
## the real interact, dialogue and spell paths: the results and the corsage, the pinwheel (one gust too close: the head
## comes off and is handed back), the boast, the window and the page, the promise over tea and the first note; the jar
## (one smashed), the weathervane held north, the fountain (one interruption, then heard through); the butterfly trail and
## the meeting; the month at Fran's: breakfasts, the woodpile tied with the star thread, five geckos (one under a plank),
## the spider out of the window, greens (one look-alike refused), the back-pounding on the beat and the drill; the clap,
## Fran's storm, the crown of weeds stepped aside from, the hearth; the year: the bottle (one gust too close: it falls and
## Fran shows hers), the rain cloud (pushed off, rained out as hail, pushed off), the leaf fire and its sparks, the four
## porch answers (one wrong element first), the chase behind Fran's broom; the trial; the trunk tied on, the glade (the
## butterflies lifted, a wave), breakfast and the three promises, the purse, the mirror, the door, the road out.
## Saves and continues from the title at every scene boundary. The test places her by teleport where a player would walk
## or fly; its times are route timings (what the route needs), never human play time.
##   route hook: `await load("res://tests/test_story_x_ep1.gd").route_step(R, id)` plays one c_e1_* step.
##   while writing a scene: `EP1_FROM=<step id> tools/test.sh --only=test_story_x_ep1` starts there (no ledger checks).

const Route = preload("res://tests/story/route.gd")
const KitRoute = preload("res://tests/story/kit_route.gd")
const Stage = preload("res://systems/story/client/ep1_stage.gd")
const TEST_DIR := "user://test_story_x_ep1/"
const RouteEp1 = preload("res://tests/story/route_ep1.gd")
const Book = preload("res://systems/spells/book.gd")
## save, continue and check at the start of each scene (ep1-01 … ep1-08, the trial, the road out) and at the storm
const BOUNDS := {"c_e1_results": "ep1-01", "refusal": "ep1-02", "c_e1_forest": "ep1-03", "chores": "ep1-04",
	"invitation": "ep1-05", "c_e1_spring": "ep1-06", "c_e1_night": "ep1-09", "practice": "the trial", "c_e1_walkBack": "ep1-07", "c_e1_home": "ep1-08",
	"promise": "the road out"}
const SAVES := ["storm"]

var t
var g
var S
var R
var sv
var _old_dir := ""
var _home := Vector3.ZERO
var _corsage_at_storm := false


func run(tt) -> void:
	t = tt
	await t.boot()
	g = t.root.get_node("G")
	S = g.sys("story")
	sv = g.sys("save")
	if S == null or sv == null or S.layer == null:
		t.fail("story missing")
		return
	R = Route.new(t)
	_home = g.sys("player").pos
	_old_dir = sv.dir
	sv.dir = TEST_DIR
	sv.disabled = false
	sv.erase()
	await sv.flow.start_journey("new")
	await t.frames(10)
	_order()
	var from := OS.get_environment("EP1_FROM")
	if from != "":
		t.ok(g.sys("quests").debug_skip_to("apprentice", from), "started at %s (EP1_FROM)" % from)
		await t.frames(10)
	await _chapter()
	if from == "":
		_ledger()
	# leave the game quiet for the files that follow
	Engine.time_scale = 1.0
	g.sys("input").sim_release_all()
	var cam = g.sys("camera")
	if cam:
		cam.release()
	sv.erase()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_DIR))
	sv.dir = _old_dir
	sv.disabled = true
	sv.started = false
	g.mode = "play"
	# her back where she stood (the storm's weather cue holds the sky round Fran's meadow)
	var P = g.sys("player")
	P.teleport(_home, true)
	if cam:
		cam.snap()
	await t.frames(3)


## The chapter's client steps sit where the scripts put them.
func _order() -> void:
	var ids: Array = []
	for st in g.sys("quests").defs.apprentice.steps:
		ids.append(str(st.id))
	var want := ["book", "c_e1_results", "c_e1_walkHome", "c_e1_pinwheel", "c_e1_dinner", "c_e1_room", "c_e1_tea",
		"refusal", "c_e1_herbs", "c_e1_vane", "c_e1_gossip", "c_e1_forest", "c_e1_butterflies", "request", "chores",
		"c_e1_day1", "c_e1_logs", "c_e1_day4", "c_e1_geckos", "c_e1_day9", "c_e1_spider", "c_e1_day15", "c_e1_greens",
		"c_e1_day22", "c_e1_day29", "invitation", "c_e1_clap", "storm", "c_e1_breakdown", "honest", "c_e1_hearth", "c_e1_cook",
		"c_e1_kettle", "c_e1_stove", "c_e1_weeds",
		"c_e1_spring", "c_e1_springThaw", "c_e1_summer", "c_e1_summerIce", "c_e1_autumn", "c_e1_autumnSteam",
		"c_e1_winter", "c_e1_theory1", "c_e1_theory2", "c_e1_theory3",
		"c_e1_theory4", "c_e1_theory5", "c_e1_theory6", "c_e1_eave", "c_e1_winterRime", "c_e1_chase", "c_e1_chaseRun",
		"c_e1_night", "c_e1_nightFly",
		"c_e1_nightSky", "practice", "duel", "invest", "c_e1_walkBack",
		"c_e1_packing", "c_e1_trunk", "c_e1_turn",
		"c_e1_glade", "c_e1_home", "c_e1_pack", "c_e1_mirror", "c_e1_door", "c_e1_roadBread", "c_e1_roadCool",
		"c_e1_roadGarden", "c_e1_roadWater", "c_e1_roadPin", "promise"]
	t.eq(ids.slice(0, want.size()), want, "chapter one's steps in order")


func _chapter() -> void:
	var n := 0
	var t0: float = R.game_time()
	var scene := "ep1-01 (book)"
	var E1 = RouteEp1.new()
	E1.R = R
	var B0 = Stage.of(S)
	var on_impact := func(_e = null): E1.impacts += 1   # the spar's meteor (route_ep1 counts it in play())
	g.on("journey:trial-impact", on_impact)
	while R.quest() == "apprentice" and n < 90:
		n += 1
		var id: String = R.step()
		var bound := BOUNDS.has(id) or SAVES.has(id)
		if bound and not R.checkpoints.any(func(c): return c.step == id):
			if BOUNDS.has(id):
				print("  route timing %s: %.0f game s" % [scene, R.game_time() - t0])
				t0 = R.game_time()
				scene = BOUNDS[id]
			await R.checkpoint("chapter one, " + id)
		if id == "storm":
			_corsage_at_storm = B0.props.corsage != null and B0.props.corsage.visible
		if id.begins_with("c_e1_"):
			await route_step(R, id)
		else:
			match id:
				"storm":
					await E1._storm()
				"practice":
					await E1._practice()
				"duel":
					await R.outfit(id)
					await E1._bout()
				_:
					if id in ["book", "promise"]:
						await R.outfit(id)
					await R.talk(id)
					if id == "invest":
						E1._invest()
						await R.f(3)
						R.ok(absf(E1._brooch() - 1.0) < 0.01, "the brooch shows on her (%s)" % E1._brooch())
		if R.stuck(id):
			break
	g.off("journey:trial-impact", on_impact)
	print("  route timing %s: %.0f game s" % [scene, R.game_time() - t0])
	t.ok(R.Q.is_done("apprentice"), "chapter one played through to the road out (%s/%s)" % [R.quest(), R.step()])


func _ledger() -> void:
	var B = Stage.of(S)
	t.eq(B.lget("ep1_corsage"), true, "the corsage is hers")
	t.eq(str(B.lget("ep1_boast")), "easy", "the boast (first option)")
	t.eq(str(B.lget("ep1_refused")), "next", "the answer to mother (first option)")
	t.eq(int(B.lget("ep1_jars")), 1, "one jar smashed")
	t.eq(int(B.lget("ep1_goHome")), 0, "she stayed")
	t.eq(int(B.lget("ep1_endured")), 4, "four breakfasts went along with")
	t.eq(str(B.lget("ep1_back")), "good", "the back-pounding on the beat")
	t.ok(sv.flag("c_e1_corsage_easy"), "the journal's first note")
	t.ok(S.layer.notes().any(func(x): return str(x.id) == "c_e1_corsage_easy"), "the note shows in the journal")
	t.ok(_corsage_at_storm, "the bellflower was on her chest through the month at Fran's")
	t.ok(B.props.corsage == null or not B.props.corsage.visible, "the brooch took its place at the naming")
	# ep1-05 … ep1-08
	t.eq(str(B.lget("ep1_crown")), "dodged", "the crown of weeds stepped aside from")
	t.eq(str(B.lget("ep1_outburst")), "effort", "the outburst (first option)")
	t.eq(str(B.lget("ep1_breakfast")), "weeds", "the bitter weeds picked and served")
	t.eq(int(B.lget("ep1_bottle")), 2, "the bottle on the second gust")
	t.eq(str(B.lget("ep1_sheets")), "pushed", "the first cloud pushed off")
	t.eq(int(B.lget("ep1_theory")), 1, "one porch answer wrong first")
	t.eq(str(B.lget("ep1_lift")), "lifted", "the butterflies lifted")
	t.eq([str(B.lget("ep1_argue")), str(B.lget("ep1_p1")), str(B.lget("ep1_p2")), str(B.lget("ep1_p3"))],
		["promise", "run", "humble", "back"], "breakfast's argument and the three promises (first options)")
	t.eq(str(B.lget("ep1_volume")), "nicole", "the travel story packed (first option)")
	t.ok(sv.flag("c_e1_robe"), "the robe from the mirror on")
	t.eq(str(B.lget("ep1_pin")), "first", "the pinwheel on the road out, first gust")
	t.eq(str(B.lget("ep1_stars")), "broom", "the seven stars named (first option)")


# ---- one step (also the route hook) -----------------------------------------------------------------------------------

static func route_step(R, id: String) -> void:
	var B = Stage.of(R.S)
	match id:
		"c_e1_walkHome":
			await R.go(R.S.anchor("c_e1_corner") + Vector3(0, 0, -4.0), {"walk": true, "r": 1.0})
			await R.until(func(): return R.step() != id, 3.0)
		"c_e1_forest":
			await R.go(R.S.anchor("c_e1_forestEdge"), {"walk": true, "r": 2.0})
			await R.until(func(): return R.step() != id, 3.0)
		"c_e1_pinwheel":
			await _pinwheel(R, B)
		"c_e1_room":
			await _room(R, B)
		"c_e1_herbs":
			await _herbs(R, B)
		"c_e1_vane":
			await _vane(R, B)
		"c_e1_gossip":
			await _gossip(R, B)
		"c_e1_butterflies":
			await _butterflies(R, B)
		"c_e1_logs":
			await _logs(R, B)
		"c_e1_geckos":
			await _geckos(R, B)
		"c_e1_spider":
			await _spider(R, B)
		"c_e1_greens":
			await _greens(R, B)
		"c_e1_day22":
			await _back(R, B)
		"c_e1_day29":
			await _drill(R, B)
		"c_e1_breakdown":
			await _breakdown(R, B)
		"c_e1_eave":
			await _eave(R, B)
		"c_e1_spring":
			await _bottle(R, B)
		"c_e1_summer":
			await _rain(R, B)
		"c_e1_autumn":
			await _leaves(R, B)
		"c_e1_theory1", "c_e1_theory2", "c_e1_theory3", "c_e1_theory4", "c_e1_theory5", "c_e1_theory6", "c_e1_kettle", "c_e1_stove":
			await _theory(R, B, id)
		"c_e1_cook":
			await _cook(R, B)
		"c_e1_chaseRun":
			await _chase(R, B)
		"c_e1_nightFly":
			await _led(R, B, "c_e1_nightFly", 21, "night flight")
		"c_e1_nightSky":
			await _night_sky(R, B)
		"c_e1_trunk":
			await _trunk(R, B)
		"c_e1_glade":
			await _glade(R, B)
		"c_e1_mirror":
			await _mirror(R, B)
		"c_e1_walkBack":
			await _walk_back(R, B)
		"c_e1_roadCool":
			await _road_cast(R, B, id, "c_e1_markBread", "ice", "wind")
		"c_e1_roadWater":
			await _road_cast(R, B, id, "c_e1_markBed", "water", "")
		"c_e1_roadPin":
			await _road_pin(R, B)
		_:
			# the talks and choices: results, dinner, tea, the breakfasts, the clap, the hearth, the weeds, the packing,
			# the turn, home, the purse, the door (Space takes the first option); the kit's route driver plays them
			await KitRoute.step(R, id)
	if R.cam:
		R.cam.release()


## Go to the step's interact, press it and read until the task is live (or the step moved on).
static func _start(R, id: String, live: Callable, off := Vector3(0, 0, 1.6)) -> bool:
	await R.dismount()
	var p: Vector3 = R.S.target(R.S.current())
	await R.go(p + off, {"walk": true, "r": 1.0})
	var I = R.g.sys("interact")
	var story_hot := func(): return I.current != null and int(I.current.get("priority", 0)) >= 8
	var offered: bool = await R.until(story_hot, 4.0)
	if not offered:
		await R.place(p + Vector3(0.6, 0.0, 0.6))
		offered = await R.until(story_hot, 2.0)
	R.ok(offered, "%s: interact offered at %s (she is at %s)" % [id, p, R.P.pos])
	R.inp.sim_tap("interact")
	await R.f(3)
	await R.read(func(): return live.call() or R.step() != id)
	R.ok(live.call(), "%s: the task is on (%s)" % [id, B_task(R)])
	return live.call()


static func B_task(R) -> String:
	return str(Stage.of(R.S).task)


static func _task_on(R, kind: String) -> Callable:
	return func(): return not R.S.dialogue.active and B_task(R) == kind


## Stand at `at` (on the ground), aim at `target`, cast the small wind and let it land.
static func _gust(R, at: Vector3, target: Vector3, r := 0.6) -> void:
	await _element(R, "wind")
	await R.go(Vector3(at.x, R.S.ground(at.x, at.z, at.y + 3.0) + 0.03, at.z), {"walk": true, "r": r})
	await _calm(R)
	await R.aim_at(target)
	R.inp.sim_tap("cast")
	await R.f(12)
	var sp = R.g.sys("spells")
	if sp:
		await R.until(func(): return sp.cooldown("wind", "small") <= 0.0, 2.0)


## Read whatever the gust started until the task waits for the next gust (or the step moved on).
static func _settle(R, id: String, kind: String) -> void:
	await R.f(6)
	await R.read(func(): return R.step() != id or (not R.S.dialogue.active and (Stage.of(R.S)._wind.on or Stage.of(R.S)._prec.on)
		and B_task(R) == kind))


## The kit's verdict on the last gust a K2 precision prop took ("" before any).
static func _verdict(pr) -> String:
	var rows: Array = pr.log_rows() if pr else []
	return str(rows[-1].verdict) if rows.size() else ""


static func _last_t(pr) -> float:
	var rows: Array = pr.log_rows() if pr else []
	return float(rows[-1].t) if rows.size() else -1.0


static func _flat_from(target: Vector3, toward: Vector3, d: float) -> Vector3:
	var v := toward - target
	v.y = 0.0
	return target + v.normalized() * d


static func _pinwheel(R, B) -> void:
	var id := "c_e1_pinwheel"
	var live0: bool = await _start(R, id, _task_on(R, "wind"))
	if not live0:
		return
	var pin: Vector3 = B.props.at("pinwheel")
	# too close: the head comes off; she picks it up and hands it back
	await _gust(R, _flat_from(pin, R.P.pos, 1.4), pin)
	await R.until(func(): return B.props.at("pinhead") != null, 3.0)
	var head = B.props.at("pinhead")
	R.ok(head is Vector3, "pinwheel: a gust from 1.4 m tears the head off")
	if head is Vector3:
		await R.until(func(): return float(B.props._pin.fly) < 0.0, 3.0)
		head = B.props.at("pinhead")
		await R.go(head + Vector3(0.6, 0, 0.3), {"walk": true, "r": 0.5})
		await R.until(func(): return R.g.sys("interact").current != null, 3.0)
		R.inp.sim_tap("interact")
	await _settle(R, id, "wind")
	R.ok(B.props.at("pinhead") == null, "pinwheel: the head is back on the stick")
	pin = B.props.at("pinwheel")
	await _gust(R, _flat_from(pin, R.P.pos + Vector3(0.01, 0, 0), 4.5), pin)
	await R.read(func(): return R.step() != id)
	R.ok(R.step() != id, "pinwheel: a gust from 4.5 m spins it and the step moves on")


static func _room(R, B) -> void:
	var id := "c_e1_room"
	var live0: bool = await _start(R, id, _task_on(R, "wind"), Vector3(0, 0, -1.0))
	if not live0:
		return
	await R.until(func(): return B.props.page_floating(), 3.0)
	var page: Vector3 = B.props.at("page")
	var sill: Vector3 = B.props.at("sill")
	await _gust(R, _flat_from(page, page + (page - sill), 4.0), page)
	await R.read(func(): return R.step() != id)
	R.ok(R.step() != id, "room: the page blown back onto the sill (%s)" % R.step())


static func _herbs(R, B) -> void:
	var id := "c_e1_herbs"
	var live0: bool = await _start(R, id, _task_on(R, "wind"))
	if not live0:
		return
	var jar: Vector3 = B.props.at("jar")
	var out: Vector3 = jar + Vector3(10, 0, 0)
	await _gust(R, _flat_from(jar, out, 2.0), jar)
	await _settle(R, id, "wind")
	R.eq(int(B.lget("ep1_jars")), 1, "herbs: a gust from 2 m smashes the jar (ep1_jars)")
	await R.until(func(): return not B.props.jar_busy(), 5.0)
	jar = B.props.at("jar")
	await _gust(R, _flat_from(jar, out, 5.5), jar)
	await R.read(func(): return R.step() != id)
	R.ok(R.step() != id, "herbs: from 5.5 m it floats down and the step moves on")


static func _vane(R, B) -> void:
	var id := "c_e1_vane"
	var live0: bool = await _start(R, id, func(): return not R.S.dialogue.active and B_task(R) == "vane", Vector3(0, 0, -1.6))
	if not live0:
		return
	var v: Vector3 = B.props.at("vane")
	var at := Vector3(v.x, 0, v.z - 6.0)
	var n := 0
	while B_task(R) == "vane" and n < 24:
		n += 1
		await _gust(R, at, v)
		await R.wait(0.35)
		await R.read(func(): return not R.S.dialogue.active)
	await R.read(func(): return R.step() != id)
	R.ok(R.step() != id, "vane: held toward the north hills for the count (%d gusts)" % n)


static func _gossip(R, B) -> void:
	var id := "c_e1_gossip"
	var live0: bool = await _start(R, id, func(): return B_task(R) == "listen")
	if not live0:
		return
	Engine.time_scale = 3.0
	await R.wait(4.0)
	# one interruption: a cast near them stops the talk; standing back a few seconds starts it again from the top
	R.inp.sim_tap("cast")
	var stopped: bool = await R.until(func(): return int(B._listen.stops) >= 1, 3.0)
	R.ok(stopped, "gossip: a cast beside them stops the talk")
	var n := 0
	while B_task(R) == "listen" and R.step() == id and n < 2000:
		n += 1
		if R.S.dialogue.active:
			R.ui.input.press("Space")
		await R.f(3)
	Engine.time_scale = 1.0
	await R.read(func(): return R.step() != id)
	R.ok(R.step() != id, "gossip: heard through, the step moves on")


static func _butterflies(R, B) -> void:
	var id := "c_e1_butterflies"
	var live0: bool = await _start(R, id, func(): return not R.S.dialogue.active and B_task(R) == "trail")
	if not live0:
		return
	var n := 0
	while B_task(R) == "trail" and n < 30:
		n += 1
		var c: Vector3 = B.props._cloud.pos
		await R.go(_flat_from(c, R.P.pos, 2.5), {"walk": true, "r": 0.8})
		await R.wait(3.0)
	R.eq(int(B._trail.scatter), 0, "butterflies: walked after, never scattered")
	await R.read(func(): return R.step() != id)
	R.ok(R.step() != id, "butterflies: the trail to Fran and the meeting (%d rests)" % n)


## The star thread (the craft API, as tests/test_craft.gd drives it): three logs of the woodpile tied into one.
static func _logs(R, B) -> void:
	var id := "c_e1_logs"
	var live0: bool = await _start(R, id, _task_on(R, "logs"))
	if not live0:
		return
	var C = R.g.sys("craft")
	var site: Vector3 = R.S.anchor("c_e1_woodpile")
	await R.until(func(): return C.parts_near(site, 16.0).size() >= 3, 6.0)
	var logs: Array = C.parts_near(site, 16.0)
	R.ok(logs.size() >= 3, "logs: the woodpile has logs (%d)" % logs.size())
	if logs.size() < 3:
		return
	await R.go(logs[0].global_position + Vector3(3.0, 0, 0), {"walk": true, "r": 0.6})
	# two ties make the stack; like a player, keep at it (six tries) when a log rolls off or a tie does not take
	for k in 6:
		R.P.mana = R.P.max_mana
		# the woodpile's parts as they are now (a part the world rebuilt since the last look is a new node)
		logs = C.parts_near(site, 16.0).filter(func(o): return is_instance_valid(o))
		if logs.size() < 3:
			# mid-rebuild (the walk up can bring the woodpile's chunk in again): wait for its logs to be back
			await R.until(func(): return C.parts_near(site, 16.0).filter(func(o): return is_instance_valid(o)).size() >= 3, 6.0)
			logs = C.parts_near(site, 16.0).filter(func(o): return is_instance_valid(o))
		logs.sort_custom(func(x, y): return C.assembly_of(x).size() > C.assembly_of(y).size())
		if logs.size() < 3:
			print("  logs: only %d at the woodpile" % logs.size())
			break
		var stack: Array = C.assembly_of(logs[0])
		var loose: Array = logs.filter(func(o): return not stack.has(o))
		if loose.is_empty() or stack.size() >= 3 or R.step() != id:
			break
		var a = loose[0]
		C.set_aim(a.global_position, a)
		C.grab(a)
		# hold it beside a log of the stack until the knots show, then let go
		var tied := false
		for b in stack:
			if not is_instance_valid(b):
				continue
			for off in [Vector3(0, 0, 0.72), Vector3(0, 0, -0.72), Vector3(0.72, 0, 0), Vector3(-0.72, 0, 0)]:
				if not is_instance_valid(b):
					break
				var want: Vector3 = b.global_position + off
				if C.holding:
					C._hold.dist = C.hand().distance_to(want)
				C.set_aim(want)
				var seen := 0
				for i in 40:
					await R.f(1)
					seen = maxi(seen, int(C.stats_row().preview))
				if seen > 0:
					tied = C.release(true) > 0
					break
			if tied:
				break
		if not tied:
			C.release(false)
		print("  logs try %d: tied %s, stack %d" % [k + 1, tied, stack.size() + (1 if tied else 0)])
		await R.f(30)
	C.clear_aim()
	await R.read(func(): return R.step() != id)
	var most := 0
	for o in C.parts_near(site, 16.0):
		most = maxi(most, C.assembly_of(o).size())
	R.ok(R.step() != id, "logs: three tied into one stack (%d in it)" % most)


static func _geckos(R, B) -> void:
	var id := "c_e1_geckos"
	var live0: bool = await _start(R, id, _task_on(R, "geckos"))
	if not live0:
		return
	var P = B.props
	var C = R.g.sys("craft")
	for i in P.gecko_count():
		if not P.gecko_free(i) and P.geckos[i].kind == "plank" and C and P.plank:
			# lift the plank off the fifth with the thread
			await R.go(P.plank.global_position + Vector3(3.0, 0, 0), {"walk": true, "r": 0.6})
			C.set_aim(P.plank.global_position, P.plank)
			C.grab(P.plank)
			C.set_aim(C.hand() + Vector3(0, 2.5, -3.0))
			await R.f(60)
			C.release(false)
			C.clear_aim()
			await R.f(60)
		# as a player would: land beside it, stand still (a landing or a long frame reads as hurrying and it darts),
		# then reach for it; when it darted, go to where it is now (five darts and it stays put, so this is bounded)
		var offered := false
		for k in 8:
			if not P.geckos[i].free:
				break
			await _calm(R)
			var gp: Vector3 = P.gecko_pos(i)
			R.P.teleport(gp + Vector3(0.5, 0.3, 0.5), true)
			await R.until(func(): return not B.hurrying(), 3.0)
			await R.f(3)
			await _calm(R)
			if P.gecko_pos(i).distance_to(gp) > 0.3:
				continue
			var on: bool = await R.until(func(): return R.g.sys("interact").current != null and not B.hurrying(), 3.0)
			if not on or P.gecko_pos(i).distance_to(gp) > 0.3:
				continue
			offered = true
			R.inp.sim_tap("interact")
			await R.until(func(): return not P.geckos[i].free, 1.0)
			await R.read(func(): return not R.S.dialogue.active)
		R.ok(offered, "geckos: gecko %d (%s) offered" % [i, P.geckos[i].kind])
		R.ok(not P.geckos[i].free, "geckos: gecko %d (%s) caught (%d darts)" % [i, P.geckos[i].kind, int(P.geckos[i].darts)])
	await R.read(func(): return R.step() != id)
	R.ok(R.step() != id, "geckos: five caught, the step moves on")


static func _spider(R, B) -> void:
	var id := "c_e1_spider"
	var live0: bool = await _start(R, id, _task_on(R, "wind"))
	if not live0:
		return
	var sp: Vector3 = B.props.at("spider")
	await _gust(R, B.props.shed.to_global(Vector3(1.9, 0, -0.25)), sp)
	await R.read(func(): return R.step() != id)
	R.ok(R.step() != id, "spider: blown out through the window from the doorway")


static func _greens(R, B) -> void:
	var id := "c_e1_greens"
	var live0: bool = await _start(R, id, _task_on(R, "greens"))
	if not live0:
		return
	var P = B.props
	for k in ["lily", "garlic", "sorrel", "chick"]:
		var p: Vector3 = P.plant_pos(k)
		R.P.teleport(p + Vector3(0.7, 0, 0.4), true)
		await R.f(4)
		await R.until(func(): return R.g.sys("interact").current != null, 3.0)
		R.inp.sim_tap("interact")
		await R.f(4)
		await R.read(func(): return not R.S.dialogue.active)
		if k == "lily":
			R.ok(P.plant_there("lily"), "greens: the look-alike stays (lily of the valley)")
	await R.read(func(): return R.step() != id)
	R.ok(R.step() != id, "greens: three picked, the step moves on")


static func _back(R, B) -> void:
	var id := "c_e1_day22"
	var live0: bool = await _start(R, id, func(): return not R.S.dialogue.active and B_task(R) == "rhythm")
	if not live0:
		return
	for k in 8:
		await R.until(func(): return B.hum_pulse() > 0.85, 2.0)
		R.inp.sim_tap("interact")
		await R.f(8)
	await R.read(func(): return R.step() != id)
	R.ok(R.step() != id, "back: eight taps, the step moves on")


static func _drill(R, B) -> void:
	var id := "c_e1_day29"
	var live0: bool = await _start(R, id, _task_on(R, "drill"))
	if not live0:
		return
	var P = B.props
	for i in P.branches.size():
		var b: Dictionary = P.branches[i]
		if not b.marked:
			continue
		var tip: Vector3 = (b.node as Node3D).to_global(Vector3(0, 0.6, 0))
		var at: Vector3 = P.trunk.to_global(Vector3((b.node as Node3D).position.x, 0, 5.0))
		await _gust(R, at, tip)
		await _settle(R, id, "drill")
		R.ok(b.cut, "drill: marked branch %d cut" % i)
	await R.read(func(): return R.step() != id)
	R.ok(R.step() != id, "drill: four branches, the step moves on")


# ---- ep1-05 … ep1-08 ----------------------------------------------------------------------------------------------------

## Wait until the game is hers again (no line open, mode play) for a few frames: a tap that lands in the gap between
## two lines of a scene is dropped, like a player's.
static func _calm(R) -> void:
	var calm := 0
	for k in 600:
		if R.g.mode == "play" and not R.S.dialogue.active:
			calm += 1
			if calm >= 4:
				return
		else:
			calm = 0
			if R.S.dialogue.active and k % 3 == 0:
				R.ui.input.press("Space")
		await R.f(1)


## The element on the book (Digit1 … Digit8 in the book's order).
static func _element(R, e: String) -> void:
	var sp = R.g.sys("spells")
	if sp == null or str(sp.get("selected")) == e:
		return
	for k in 4:
		await _calm(R)
		R.inp.sim_tap("el%d" % (Book.ELEMENT_ORDER.find(e) + 1))
		await R.f(4)
		if str(sp.get("selected")) == e:
			break
	R.eq(str(sp.get("selected")), e, "%s on the book" % e)


## Stand at `at` (on the ground), aim at `target`, cast the small form of `e` and let it land.
static func _cast(R, at: Vector3, target: Vector3, e: String) -> void:
	await _element(R, e)
	await R.go(Vector3(at.x, R.S.ground(at.x, at.z, at.y + 3.0) + 0.03, at.z), {"walk": true, "r": 0.6})
	await _calm(R)
	await R.aim_at(target)
	R.inp.sim_tap("cast")
	await R.f(12)
	var sp = R.g.sys("spells")
	if sp:
		await R.until(func(): return sp.cooldown(e, "small") <= 0.0, 2.0)


static func _breakdown(R, B) -> void:
	var id := "c_e1_breakdown"
	var Y = B.year
	var live0: bool = await _start(R, id, func(): return not R.S.dialogue.active and (bool(Y._ice.on) or bool(Y._crown.on)))
	if not live0:
		return
	# the ice butterfly circles her: reach for it
	if bool(Y._ice.on):
		await R.until(func(): return R.g.sys("interact").current != null, 2.0)
		R.inp.sim_tap("interact")
		await R.until(func(): return not bool(Y._ice.on), 2.0)
		R.ok(bool(Y._ice.caught), "breakdown: the ice butterfly caught")
		await R.read(func(): return (not R.S.dialogue.active and bool(Y._crown.on)) or R.step() != id)
	# the crown of weeds is in the air (2.6 s): a step aside
	var side: Vector3 = R.P.pos + Vector3(2.4, 0, 0.8)
	await R.go(Vector3(side.x, R.S.ground(side.x, side.z) + 0.03, side.z), {"walk": true, "r": 0.5})
	await R.read(func(): return R.step() != id)
	R.ok(R.step() != id, "breakdown: the crown stepped aside from, the step moves on (%s)" % R.step())


static func _bottle(R, B) -> void:
	var id := "c_e1_spring"
	var Y = B.year
	var live0: bool = await _start(R, id, _task_on(R, "wind"), Vector3(0, 0, -1.6))
	if not live0:
		return
	var top: Vector3 = Y.bottle_top(0)
	var b0 = Y._bottle(0)
	var b1 = Y._bottle(1)
	R.ok(b0 != null and b1 != null, "bottle: both bottles are the kit's K2 precision props")
	if b0 == null or b1 == null:
		return
	# too close: it falls, and the first fall brings Fran's own
	await _gust(R, _flat_from(top, R.P.pos, 2.0), top)
	R.ok(_verdict(b0) == "hard", "bottle: a gust from 2 m knocks it over (%s, %s)" % [_verdict(b0), b0.state])
	await _settle(R, id, "wind")
	R.ok(_verdict(b1) == "good", "bottle: Fran's own rattles and stands (%s)" % _verdict(b1))
	await R.until(func(): return b0.state == "still", 4.0)
	await _gust(R, _flat_from(top, R.P.pos + Vector3(0.01, 0, 0), 6.0), top)
	await R.until(func(): return _verdict(b0) == "good" and b0.state == "still", 3.0)
	R.ok(_verdict(b0) == "good" and b0.state == "still", "bottle: a gust from 6 m rattles it and it stands (%s)" % _verdict(b0))
	# then Fran's bottle again, from the broom as she flies by: standing on the ground is not a pass
	await _settle(R, id, "wind")
	var top1: Vector3 = Y.bottle_top(1)
	var t1 := _last_t(b1)
	await _gust(R, _flat_from(top1, top1 + Vector3(0, 0, 6.0), 6.0), top1)
	# the kit sends rattled once the bottle has rocked and stood again; Fran's line comes after that
	await R.until(func(): return b1.state == "still", 4.0)
	await R.f(20)
	await R.read(func(): return not R.S.dialogue.active)
	R.ok(_last_t(b1) > t1, "bottle pass: the gust from the ground reached Fran's bottle (%s)" % _verdict(b1))
	R.ok(R.step() == id and Y.pass_speed == 0.0, "bottle pass: a gust from the ground is not a pass")
	await _settle(R, id, "wind")
	var u := top1 - top
	u.y = 0.0
	u = u.normalized()
	var south := Vector3(-u.z, 0, u.x)
	if south.z > 0.0:
		south = -south   # the meadow side of the stumps (Fran stands on the other)
	var start := top1 - u * 10.0 + south * 2.0 + Vector3(0, 0.3, 0)      # on the far side a stone of the circle is in her way
	await R.go(start, {"air": true})
	var Pl = R.P
	Pl.broom.heading = atan2(u.x, u.z)
	Pl.broom.speed = 12.0
	if R.cam:
		R.cam.yaw = Pl.broom.heading - PI   # the broom steers where the camera looks
		R.cam.pitch = -0.2
	R.inp.sim_move(0.0, 1.0)
	var t_end := Time.get_ticks_msec() + 4000
	while Time.get_ticks_msec() < t_end and Vector2(Pl.pos.x - top1.x, Pl.pos.z - top1.z).length() > 7.0:
		await R.f(1)
	var tp := _last_t(b1)
	await R.aim_at(top1)
	R.inp.sim_tap("cast")
	await R.f(6)
	R.inp.sim_move(0.0, 0.0)
	# the throw lets the gust go a moment after the tap: wait for it before reading on
	await R.until(func(): return _last_t(b1) > tp, 1.5)
	R.ok(_last_t(b1) > tp, "bottle pass: the gust from the broom reached Fran's bottle (%s)" % _verdict(b1))
	await R.read(func(): return R.step() != id)
	R.ok(R.step() != id and Y.pass_speed >= 4.0,
		"bottle pass: a gust from the broom at %.1f m/s rattles Fran's bottle (%s)" % [Y.pass_speed, R.step()])


## The woodpile lean-to: first straight at the middle run (the thin icicle beside it takes too much and drops; Fran
## freezes it back), then from the deep end along the eave, which takes the rest and leaves every icicle.
static func _eave(R, B) -> void:
	var id := "c_e1_eave"
	var Y = B.year.roof
	var live0: bool = await _start(R, id, _task_on(R, "wind"))
	if not live0:
		return
	var KP = Stage.of(R.S).kit_props()
	R.ok(KP != null and KP.precise(Y.EAVE[0]) != null and KP.precise(Y.EAVE_ICE[2]) != null, "eave: the six K2 props are up")
	if KP == null:
		return
	# 5.9 m out from the icicles (her hand ~0.45 m nearer): the middle run clears, its own icicle holds, the thin one goes
	var mid: Vector3 = KP.center(Y.EAVE[1])
	var ice_x: float = KP.center(Y.EAVE_ICE[1]).x
	await _gust(R, Vector3(ice_x + 5.9, mid.y, mid.z), mid, 0.25)
	await R.until(func(): return str(Y.teeth[0].state) != "hang", 1.0)
	R.ok(str(Y.teeth[0].state) != "hang" and str(Y.teeth[1].state) == "hang",
		"eave: straight at the middle, the thin icicle beside it drops (%s, %s)" % [Y.teeth[0].state, Y.teeth[1].state])
	R.ok(not bool(Y.runs[1].on), "eave: and the middle run is off")
	await R.read(func(): return not R.S.dialogue.active)
	await R.until(func(): return str(Y.teeth[0].state) == "hang", 5.0)
	R.ok(str(Y.teeth[0].state) == "hang", "eave: Fran froze it back")
	# from the deep end, along the eave
	var deep: Vector3 = KP.center(Y.EAVE[2])
	for k in 3:
		if Y.left() == 0 or R.step() != id:
			break
		await _settle_eave(R, id)
		var t: Vector3 = deep if bool(Y.runs[2].on) else KP.center(Y.EAVE[0])
		var at: Vector3 = deep + Vector3(4.3, 0, -2.7) if bool(Y.runs[2].on) else t + Vector3(8.0, 0, 0)
		await _gust(R, at, t, 0.25)
		await R.f(10)
	await R.read(func(): return R.step() != id)
	R.ok(R.step() != id, "eave: all three runs off, the step moves on (%s)" % R.step())
	R.eq(int(B.lget("ep1_eave")), 1, "eave: one icicle dropped on the way")


static func _settle_eave(R, id: String) -> void:
	await R.f(4)
	await R.read(func(): return R.step() != id or (not R.S.dialogue.active and B_task(R) == "wind"))


static func _rain(R, B) -> void:
	var id := "c_e1_summer"
	var Y = B.year
	var live := func(): return not R.S.dialogue.active and bool(Y._rain.on)
	var live0: bool = await _start(R, id, live)
	if not live0:
		return
	var line: Vector3 = Y._line_center()
	var how := ["wind", "ice", "wind"]   # pushed off, rained out as hail, pushed off
	var shots := 0
	for k in 14:
		await R.read(func(): return live.call() or R.step() != id)
		if R.step() != id:
			break
		var e: String = how[mini(int(Y._rain.i), 2)]
		var c: Vector3 = Y._rain.pos
		var at := _flat_from(line, c, 4.0)   # between the sheets and the cloud
		await _element(R, e)
		await R.go(Vector3(at.x, R.S.ground(at.x, at.z) + 0.03, at.z), {"walk": true, "r": 0.6})
		await R.aim_at(Y._rain.pos)
		R.inp.sim_tap("cast")
		shots += 1
		await R.until(func(): return not bool(Y._rain.on), 8.0 if e == "ice" else 1.6)
		var sp = R.g.sys("spells")
		if sp:
			await R.until(func(): return sp.cooldown(e, "small") <= 0.0, 2.0)
	await R.read(func(): return R.step() != id)
	R.ok(R.step() != id, "rain: three clouds off the sheets in %d casts (%s)" % [shots, R.step()])


static func _leaves(R, B) -> void:
	var id := "c_e1_autumn"
	var Y = B.year.autumn
	var live0: bool = await _start(R, id, func(): return not R.S.dialogue.active and bool(Y._rake.on))
	if not live0:
		return
	var c: Vector3 = Y.ring_pos()
	# rake: each drift gusted toward the ring from 3 m behind it (the first from 1 m: it scatters)
	for k in Y.drifts.size():
		for tries in 5:
			var q = Y.drift_pos(k)
			if q == null:
				break
			var back: Vector3 = q - c
			back.y = 0.0
			var d := 1.0 if k == 0 and tries == 0 else 3.0
			await _gust(R, q + back.normalized() * d, c + Vector3(0, 0.3, 0))
			await R.until(func(): return float(Y.drifts[k].t) < 0.0, 2.0)
			await R.f(4)
			if k == 0 and tries == 0:
				R.ok(int(Y._rake.misses) >= 1, "leaves: a gust from 1 m scatters the drift")
	R.eq(int(Y._rake.n), Y.drifts.size(), "leaves: three drifts gusted into the ring")
	await R.read(func(): return R.step() != id or (bool(Y._leaves.on) and not R.S.dialogue.active))
	await _cast(R, _flat_from(c, R.P.pos, 5.0), c, "fire")
	await R.until(func(): return bool(Y._leaves.lit), 2.0)
	R.ok(bool(Y._leaves.lit), "leaves: fire into the ring lights the pile")
	await _element(R, "water")
	var E = R.g.sys("elements")
	var sp = R.g.sys("spells")
	var put := 0
	var sparks := 0
	var wall := Time.get_ticks_msec() + 120000
	while R.step() == id and Time.get_ticks_msec() < wall:
		sparks = maxi(sparks, int(Y._leaves.sparks))
		if R.S.dialogue.active:
			R.ui.input.press("Space")
			await R.f(3)
			continue
		if bool(Y._leaves.on) and not bool(Y._leaves.lit):
			# Fran swept a runaway fire and piled new leaves: light them again
			await _cast(R, _flat_from(c, R.P.pos, 5.0), c, "fire")
			await _element(R, "water")
			continue
		var tgt = null
		for cell in E.fire.cells.values():
			var d := Vector2(float(cell.x) - c.x, float(cell.z) - c.z).length()
			if d >= 1.7 and d <= 12.0:
				tgt = Vector3(float(cell.x), R.S.ground(float(cell.x), float(cell.z)), float(cell.z))
				break
		if tgt == null:
			await R.f(6)
			continue
		await R.aim_at(tgt)
		R.inp.sim_tap("cast")
		put += 1
		await R.f(12)
		if sp:
			await R.until(func(): return sp.cooldown("water", "small") <= 0.0, 2.0)
	R.ok(sparks >= 3, "leaves: three sparks flew (%d)" % sparks)
	R.ok(R.step() != id, "leaves: the pile burned down, the sparks put out with %d casts of water (%s)" % [put, R.step()])


const THEORY := {"c_e1_kettle": ["c_e1_markKettle", "water"], "c_e1_stove": ["c_e1_markBowl", "fire"],
	"c_e1_theory1": ["c_e1_markBowl", "fire"], "c_e1_theory2": ["c_e1_markCup", "ice"],
	"c_e1_theory3": ["c_e1_markEmber", "water"], "c_e1_theory4": ["c_e1_markSmoke", "wind"],
	"c_e1_theory5": ["c_e1_markIcicle", "fire"], "c_e1_theory6": ["c_e1_markSeat", "wind"]}

static func _theory(R, B, id: String) -> void:
	var a: Array = THEORY[id]
	var mark: Vector3 = R.S.anchor(a[0])
	var stand := mark + Vector3(0, 0, 5.0)
	await R.read(func(): return not R.S.dialogue.active)
	if id == "c_e1_theory1":
		# the wrong element first: Fran's line, the step waits
		await _cast(R, stand, mark, "wind")
		await R.until(func(): return int(B.lget("ep1_theory")) >= 1, 3.0)
		R.eq(int(B.lget("ep1_theory")), 1, "theory: wind at the bowl is a miss")
		await R.read(func(): return not R.S.dialogue.active)
		R.eq(R.step(), id, "theory: the step waits for the right element")
	await _cast(R, stand, mark, a[1])
	var Y = B.year
	if id == "c_e1_theory5":
		var top: float = mark.y
		await R.until(func(): return Y.winter_set.icicle.position.y < top - 1.0, 3.0)
		R.ok(Y.winter_set.icicle.position.y < top - 1.0, "theory5: the warmed icicle dropped into the drift")
	elif id == "c_e1_theory6":
		await R.until(func(): return not Y.winter_set.seat_snow.visible, 3.0)
		R.ok(not Y.winter_set.seat_snow.visible, "theory6: the gust blew the snow off the bench")
	await R.read(func(): return R.step() != id)
	R.ok(R.step() != id, "%s: %s at the mark answers it" % [id, a[1]])


## Home beside Fran after the naming: she walks ahead on foot (K4 leader stand-in) and talks; keep 2.5 m behind her.
static func _walk_back(R, B) -> void:
	var C = R.g.sys("cast")
	var start = C.pos_of("fran")
	var t0: float = R.game_time()
	R.eq(R.S._homeward_lines().size(), 0, "walk back: the last words are not printed early")
	await _led(R, B, "c_e1_walkBack", 12, "walk back")
	var lines: Array = R.S._homeward_lines()
	R.eq(lines.size(), 11, "walk back: all eleven lines can be read again under the brooch")
	if lines.size() == 11:
		R.eq(lines[1][0], G.t("story.name.elaina"), "walk back: the reply has her name")
		R.eq(lines[10][1], G.t("story.ep1.lead.walk11"), "walk back: the final goodbye is kept")
	var f = C.pos_of("fran")
	if f is Vector3:
		R.ok(f.distance_to(B.place("c_e1_packFran")) < 0.35, "walk back: teacher has reached the trunk before the handover")
	var moved: float = Vector2(f.x - start.x, f.z - start.z).length() if f is Vector3 and start is Vector3 else 0.0
	R.ok(moved > 40.0, "walk back: Fran walked her home (%.0f m in %.0f game s)" % [moved, R.game_time() - t0])


## A goodbye on the road out: a wrong element first when `wrong` is set (the line, the step waits), then the right one.
static func _road_cast(R, B, id: String, mark_id: String, e: String, wrong: String) -> void:
	var mark: Vector3 = R.S.anchor(mark_id)
	await R.read(func(): return not R.S.dialogue.active)
	var stand := _flat_from(mark, R.P.pos, 3.0)
	if wrong != "":
		await _cast(R, stand, mark, wrong)
		await R.f(30)
		await R.read(func(): return not R.S.dialogue.active)
		R.eq(R.step(), id, "%s: %s is not it, the step waits" % [id, wrong])
	await _cast(R, stand, mark, e)
	await R.read(func(): return R.step() != id)
	R.ok(R.step() != id, "%s: %s at the mark" % [id, e])
	if id == "c_e1_roadWater":
		R.ok(float(B.year._bloom.to) >= 1.0, "road: the flowers lift their heads")


static func _road_pin(R, B) -> void:
	var id := "c_e1_roadPin"
	var live0: bool = await _start(R, id, _task_on(R, "wind"))
	if not live0:
		return
	var pin = B.props.at("pinwheel")
	R.ok(pin is Vector3, "road: the child holds the pinwheel")
	if not (pin is Vector3):
		return
	await _gust(R, _flat_from(pin, R.P.pos + Vector3(0.01, 0, 0), 4.5), pin)
	await R.read(func(): return R.step() != id)
	R.ok(R.step() != id, "road: one gust from 4.5 m and the step moves on")


static func _chase(R, B) -> void:
	await _led(R, B, "c_e1_chaseRun", 37, "chase")


## Fran leads (the kit's K4 leader): the kit's route driver keeps her a little behind Fran on Fran's line; every
## point's caption shows on the way.
static func _led(R, B, id: String, n: int, what: String) -> void:
	var st = R.S.current()
	var pts: Array = Array(R.S.layer.kit._points(st))
	R.eq(pts.size(), n, "%s: %d points" % [what, n])
	var want := 0
	for p in st.get("points", []):
		if p is Dictionary:
			want += int(str(p.get("bark", "")) != "") + int(str(p.get("line", "")) != "")
	await R.f(4)
	var K = R.S.layer.kit.companions
	R.eq(str(K.state("fran").mode), "leader", "%s: Fran leads (the kit's K4 leader)" % what)
	if id == "c_e1_nightFly" and int(K.state("fran").at) == 0:
		var hover: Vector3 = B.place("c_e1_nightLaunch")+Vector3.UP*1.2
		var cast = R.g.sys("cast")
		R.ok(cast.pos_of("fran").distance_to(hover)<0.20, "night flight: teacher hovers in the clearing")
	await KitRoute.step(R, id)
	R.ok(R.step() != id, "%s: behind Fran to the end (%s)" % [what, R.step()])
	R.eq(int(B.year.cap_shown), want, "%s: her captions on the way" % what)
	await R.dismount()


## The night sky: point at the broom's head when Fran asks for the watch star (a miss, her line), then the watch star,
## the broom's head, the name (first option), and the light that is not a star (the porch lamp).
static func _night_sky(R, B) -> void:
	var id := "c_e1_nightSky"
	var N = B.night
	var asking := func(what: String): return not R.S.dialogue.active and bool(N._ask.on) and str(N._ask.name) == what
	var live0: bool = await _start(R, id, func(): return asking.call("watch"))
	if not live0:
		return
	R.ok(N.dome.visible and N.lamp.visible, "night sky: the stars and the porch lamp are up")
	var Q = R.g.sys("quests")
	Q.markers_dirty = true
	Q._sync_ui(0.0)
	R.ok(not str(Q._marker_key).contains("q_apprentice_") and not Q.targets("apprentice").is_empty(), "night sky: no pin on the lens, map intact")
	R.ok(N.framing.seated and R.P._on_grass and R.P.actor.current == "sit_ground", "night sky: a seat out of the rocks")
	R.ok(N.post_body.process_mode != Node.PROCESS_MODE_DISABLED, "night sky: the lantern is solid")
	# Project against the HUD basis, independently of the stage's own answer checker.
	var north: Vector3 = N.target("watch") - N.dome.global_position
	var west: Vector3 = N.target("head") - N.dome.global_position
	R.ok(north.z < 0 and absf(atan2(north.x, -north.z)) < deg_to_rad(15), "night sky: watch is in the north on the HUD")
	R.ok(west.z < 0 and west.x < north.x and west.y < north.y, "night sky: the broom is left of and below the watch")
	R.ok(R.S.layer.kit.time.season == "spring", "night sky: snow has thawed for the meadow")
	for step_id in N.STEPS:
		var cue: Array = R.S.layer.weather_cue(step_id)
		R.ok(cue.size() == 4 and cue[0].rain == 0 and cue[0].cover < 0.2, "night sky: clear evening at " + step_id)
	await _point(R, N.target("head"))
	await R.read(func(): return asking.call("watch") or R.step() != id)
	R.ok(asking.call("watch") and R.step() == id, "night sky: the broom's head for the watch star is a miss")
	for what in ["watch", "head", "lamp"]:
		await R.read(func(): return asking.call(what) or R.step() != id)
		if R.step() != id:
			break
		await _point(R, N.target(what))
		if what != "lamp":
			R.ok(N.framing._age >= 0.0 and R.P.actor.reach.R != null, "night sky: the wand aims at " + what)
		await R.until(func(): return not asking.call(what), 2.0)
		R.ok(not asking.call(what), "night sky: %s pointed out" % what)
	await R.read(func(): return R.step() != id)
	R.ok(R.step() != id, "night sky: done, morning (%s)" % R.step())
	R.ok(not N.framing.seated and not R.P._on_grass and R.P.actor.reach.R == null, "night sky: free hands and feet at dawn")


static func _point(R, target: Vector3) -> void:
	await _calm(R)
	await R.aim_at(target)
	R.inp.sim_tap("interact")
	await R.f(8)


static func _trunk(R, B) -> void:
	var id := "c_e1_trunk"
	var kit = R.S.layer.kit
	var C = R.g.sys("craft")
	await R.until(func(): return kit.props.node("c_e1_franTrunk") != null and kit.props.node("c_e1_franBroom") != null, 4.0)
	var a = kit.props.node("c_e1_franTrunk")
	var b = kit.props.node("c_e1_franBroom")
	R.ok(a != null and b != null, "trunk: the trunk and her broom are out")
	if a == null or b == null:
		return
	var spot: Vector3 = b.global_position
	var tied := false
	var tries: Array = []
	# a player keeps trying (the kit hints after 3 misses): five tries, each logged for a failure message. She stands
	# to the side of the trunk and the broom and moves the trunk by hand: up, over, down to just above the broom, the
	# hold point 3 cm a frame (the thread drives a part at up to 26 m/s: a hold point jumped onto the broom rams it)
	for k in 5:
		a = kit.props.node("c_e1_franTrunk")
		b = kit.props.node("c_e1_franBroom")
		if a == null or b == null or not is_instance_valid(a) or not is_instance_valid(b) or R.step() != id:
			tries.append("gone")
			break
		R.P.mana = R.P.max_mana
		R.inp.sim_release_all()
		await R.dismount()
		var a0: Vector3 = a.global_position
		var b0: Vector3 = b.global_position
		var why := "trunk %.1f m from broom, broom %.1f m off its spot, %.0f / %.0f kg" % [a0.distance_to(b0), b0.distance_to(spot),
			float(a.mass), float(b.mass)]
		var seen := 0
		var held := false
		if is_instance_valid(a) and is_instance_valid(b):
			var bb: Vector3 = b.global_position
			await _stand_beside(R, a.global_position, bb)
			C.set_aim(a.global_position, a)
			held = C.grab(a)
			if held:
				# never pressed onto the broom: a light plank squeezed between the trunk and the ground shoots out
				var top: float = bb.y + float(b.half.y) + float(a.half.y) + 0.12
				seen = await _ease_hold(R, C, a, [a.global_position + Vector3(0, 1.0, 0), Vector3(bb.x, top + 0.9, bb.z),
					Vector3(bb.x, top, bb.z)], true)
				var me := Vector3(R.P.pos.x - bb.x, 0, R.P.pos.z - bb.z).normalized()
				for dir in [me, Vector3(-me.z, 0, me.x), Vector3(me.z, 0, -me.x), -me]:
					if seen > 0 or not C.holding or not is_instance_valid(b):
						break
					bb = b.global_position
					var o: float = _extent(b, dir) + _extent(a, dir) + 0.1
					var rest: float = bb.y - float(b.half.y) + float(a.half.y) + 0.05
					seen = await _ease_hold(R, C, a, [Vector3(bb.x, top + 0.9, bb.z) + dir * o, Vector3(bb.x, rest, bb.z) + dir * o], true)
				if seen > 0 and C.holding:
					tied = C.release(true) > 0
		var ok_ab: bool = is_instance_valid(a) and is_instance_valid(b)
		tries.append("grab %s knots %d gap %s (%s; trunk moved %s, broom moved %s)" % [held, seen,
			("%.2f m" % a.global_position.distance_to(b.global_position)) if ok_ab else "?",
			why, ("%.1f m" % a.global_position.distance_to(a0)) if is_instance_valid(a) else "freed",
			("%.1f m" % b.global_position.distance_to(b0)) if is_instance_valid(b) else "freed"])
		print("  trunk try %d: %s" % [k + 1, tries[-1]])
		if tied:
			break
		C.release(false)
		await R.read(func(): return not R.S.dialogue.active)
		await R.f(20)
	C.clear_aim()
	await R.read(func(): return R.step() != id)
	R.ok(R.step() != id, "trunk: tied onto her broom (%s; %s)" % [R.step(), " | ".join(PackedStringArray(tries))])


## How far a part reaches from its centre along a level direction (its half extents turned with it).
static func _extent(p, dir: Vector3) -> float:
	var bs: Basis = p.global_basis.orthonormalized()
	var h: Vector3 = p.half
	return absf(dir.dot(bs.x)) * h.x + absf(dir.dot(bs.y)) * h.y + absf(dir.dot(bs.z)) * h.z


## Stand on foot 3.5 m to the side of the line from p to q, level with its middle (never on it, never across it).
static func _stand_beside(R, p: Vector3, q: Vector3) -> void:
	var d := Vector3(q.x - p.x, 0, q.z - p.z)
	var side := Vector3(-d.z, 0, d.x).normalized() if d.length() > 0.01 else Vector3.RIGHT
	var at: Vector3 = (p + q) * 0.5 + side * 3.5
	if R.P.pos.distance_to(at) > 1.0:
		await R.go(at, {"walk": true, "r": 0.6})
	await R.f(4)


## Move the held part's hold point along the points, 3 cm a frame, as a hand does; with look, stop as soon as the
## knots show and return how many.
static func _ease_hold(R, C, a, pts: Array, look: bool) -> int:
	var seen := 0
	for q in pts:
		if not C.holding or not is_instance_valid(a):
			return seen
		var from: Vector3 = C.hand() + C.aim.dir * float(C._hold.get("dist", 2.4))
		var want: Vector3 = q
		var n := int(clampf(from.distance_to(want) / 0.03, 1.0, 600.0))
		for i in n + 20:
			if not C.holding or not is_instance_valid(a):
				return seen
			var at: Vector3 = from.lerp(want, minf(1.0, float(i + 1) / float(n)))
			C._hold.dist = C.hand().distance_to(at)
			C.set_aim(at)
			await R.f(1)
			if look:
				seen = maxi(seen, int(C.stats_row().preview))
				if seen > 0:
					return seen
	return seen


static func _glade(R, B) -> void:
	var id := "c_e1_glade"
	var live0: bool = await _start(R, id, _task_on(R, "wind"))
	if not live0:
		return
	var at: Vector3 = B.props._cloud.pos
	await _gust(R, _flat_from(at, R.P.pos + Vector3(0.01, 0, 0), 5.0), at)
	# the butterflies go up round her; then she waves while Fran flies off
	var I = R.g.sys("interact")
	var wave_txt: String = R.g.t("story.prompt.c_e1_wave")
	var waved := false
	var wall := Time.get_ticks_msec() + 60000
	while R.step() == id and Time.get_ticks_msec() < wall:
		var c = I.current
		if not waved and c != null and c.get("prompt") is Callable and str(c.prompt.call()) == wave_txt:
			R.inp.sim_tap("interact")
			waved = true
		elif R.S.dialogue.active:
			R.ui.input.press("Space")
		await R.f(3)
	R.ok(waved, "glade: she waved")
	R.ok(R.step() != id, "glade: Fran gone over the trees, the step moves on (%s)" % R.step())


static func _mirror(R, B) -> void:
	var id := "c_e1_mirror"
	var Y = B.year
	var live0: bool = await _start(R, id, func(): return not R.S.dialogue.active and bool(Y._turn.on), Vector3(0, 0, 1.0))
	if not live0:
		return
	R.ok(R.sv.flag("c_e1_robe"), "mirror: the robe on")
	# a turn in front of it: the stick sweeps round, 0.08 s a step
	for k in 36:
		if not bool(Y._turn.on):
			break
		var ang := k * PI / 6.0
		R.inp.sim_move(cos(ang) * 0.35, sin(ang) * 0.35)
		await R.wait(0.08)
	R.inp.sim_move(0, 0)
	await R.read(func(): return R.step() != id)
	R.ok(R.step() != id, "mirror: a turn round in front of it (%.0f deg)" % rad_to_deg(float(Y._turn.sum)))


## Breakfast her way: the three bitter clumps by the meadow edge (the first taken decides: weeds).
static func _cook(R, B) -> void:
	var id := "c_e1_cook"
	var Y = B.year
	var live0: bool = await _start(R, id, func(): return not R.S.dialogue.active and bool(Y._cook.on))
	if not live0:
		return
	var I = R.g.sys("interact")
	for k in 6:
		var left: Array = Y.weed_clumps.filter(func(n): return n.visible)
		if left.is_empty() or not bool(Y._cook.on):
			break
		var w: Vector3 = (left[0] as Node3D).global_position
		await R.go(w + Vector3(0.3, 0, 0.3), {"walk": true, "r": 0.3})
		await R.until(func(): return I.current != null and not R.S.dialogue.active, 2.0)
		R.inp.sim_tap("interact")
		await R.f(4)
	await R.read(func(): return R.step() != id)
	R.ok(R.step() != id, "cook: three bitter clumps picked (%s)" % R.step())
