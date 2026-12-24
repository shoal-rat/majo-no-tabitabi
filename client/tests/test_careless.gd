extends RefCounted
## The careless reader: she takes something up and does something else in the middle of it (tests/careless/acts.gd says what), and
## still has to be able to finish it. The suite plays three quests with the acts that end a run and begin it anew. The sweeps, each
## an hour of the game or more, with a line "CARELESS …" for every fault (`--only=careless --file-timeout=9000 …`):
##   --careless=<acts, comma separated, or all>   what she does; `all` is one pass for each act
##   --byways=<ids> | all | none                   in the middle of which byways; --mirror: she comes from the other side,
##                                                 --rush: she gives the first answer to everything
##   --story=<quest>[:<from>[:<to>]],…             in the middle of the chapters (apprentice, mages, flowers)
##   --cut                                         instead of the acts she leaves in the middle of every conversation, once written
##                                                 there and once not; what she is paid must stay what it is
##   --prompts[=<part of a verb>] [--stage=open,done]   every "press E" of the island once
##   --trace                                       and what took how long

const Reader := preload("res://tests/careless/reader.gd")
const Teller := preload("res://tests/careless/teller.gd")
const Prompts := preload("res://tests/careless/prompts.gd")
const Lanes := preload("res://tests/byways/lanes.gd")
const Play := preload("res://tests/byways/play.gd")
const FILE_TIMEOUT := 3000.0

var t
var g
var B
var H
var paid := {}             # id: [nodes, what she had more of at the end], played without a fault


func run(t_) -> void:
	t = t_
	await t.boot()
	g = t.root.get_node("G")
	B = g.sys("byways")
	var acts := str(g.params.get("careless", "load,away,die")).split(",", false)
	var tale := str(g.params.get("story", ""))
	if g.params.has("prompts"):
		await _prompts()
	var ids := str(g.params.get("byways", "none" if tale != "" or g.params.has("prompts") else "crossroad_soup,walking_stones,lantern_load"))
	var cut: bool = g.params.has("cut")
	if ids != "none":
		await _sweep(ids, [[]] if cut else Reader.Acts.ALL.map(func(a): return [a]) if acts[0] == "all" else [Array(acts)], [["leave", 0], ["kill", 1]] if cut else [])
	if tale != "":
		await _story(tale.split(","), [] if cut else acts, [["leave", 1], ["kill", 3]] if cut else [])


func _sweep(ids: String, passes: Array, cuts := []) -> void:
	H = Reader.new(t)
	H.A.cuts = cuts
	await H.begin()
	H.mirror = g.params.has("mirror")
	H.rush = g.params.has("rush")
	H.trace = g.params.has("trace")
	if not cuts.is_empty():                  # what an undisturbed reader is paid: nobody gets more for leaving
		H.A.cuts = []
		await _byways(ids, [])
		H.A.cuts = cuts
	for acts in passes:
		await _byways(ids, acts)
	await H.finish()


## Everything she owns, one number a thing.
func _purse() -> Dictionary:
	var out := {}
	for k in g.sys("save").state.inventory:
		out[k] = float(g.sys("save").state.inventory[k])
	return out


## Every prompt of the island once: at the beginning, and when all three chapters and every byway are behind her.
func _prompts() -> void:
	var sv = g.sys("save")
	var kept := [sv.dir, sv.disabled]
	sv.dir = "user://test_careless/"
	sv.disabled = false
	sv.erase()
	await sv.flow.start_journey("new")
	g.params["god"] = true
	var only := str(g.params.prompts)
	for stage in str(g.params.get("stage", "open,done")).split(","):
		if stage == "done":
			var Q = g.sys("quests")
			var n: int = Q.defs.flowers.steps.size()
			Q.debug_skip_to("flowers", n - 1)
			Q._exit("flowers")
			Q._quests()["flowers"] = {"state": "done", "step": n, "vars": {}}
			g.sys("story").apply_world()
			Q.refresh()
			await t.frames(30)
			var over := {}
			for id in B.order:
				var ends: Array = B.quests[id].get("ends", {}).keys()
				over[id] = {"s": "done", "end": ends[0] if ends.size() else "", "n": "", "t": 0.0, "runs": 1, "vars": {}, "log": []}
			sv.state["byways"] = {"list": over}
			B.start()
			await t.frames(60)
		var W := Prompts.new(t)
		W.trace = g.params.has("trace")
		await W.walk("" if only in ["", "1", "true"] else only)
		t.ok(W.faults.is_empty(), "%s: %d prompts pressed, %d faults" % [stage, W.pressed, W.faults.size()])
		print("  careless: prompts, %s: %d pressed, %d faults" % [stage, W.pressed, W.faults.size()])
	g.params.erase("god")
	sv.erase()
	sv.dir = kept[0]
	sv.disabled = kept[1]


func _story(parts: Array, acts: Array, cuts := []) -> void:
	var sv = g.sys("save")
	var kept := [sv.dir, sv.disabled]
	sv.dir = "user://test_careless/"
	sv.disabled = false
	sv.erase()
	await sv.flow.start_journey("new")
	g.params["god"] = true
	var T := Teller.new(t)
	T.todo = acts
	T.A.cuts = cuts
	T.trace = g.params.has("trace")
	for part in parts:
		var x: Array = str(part).split(":")
		var n: int = T.R.skipped.size() + T.A.faults.size()
		var t0: float = T.R.game_time()
		await T.play(x[0], x[1] if x.size() > 1 else "", x[2] if x.size() > 2 else "")
		var bad: int = T.R.skipped.size() + T.A.faults.size() - n
		t.ok(bad == 0, "%s with %s in the middle of every step, %s in the middle of the words: %d faults" % [part, acts, cuts, bad])
		print("  careless: %s %s %s, %d faults, %.0f s of the game, now at %s/%s, acts %s, she owns %s" % [part, acts, cuts, bad, T.R.game_time() - t0, T.R.Q.tracked_id(), T.R.step(), T.A.count, _purse()])
	g.sys("input").sim_release_all()
	g.params.erase("god")
	sv.erase()
	sv.dir = kept[0]
	sv.disabled = kept[1]


## b holds more of something than a.
static func _less(a: Dictionary, b: Dictionary) -> bool:
	return b.keys().any(func(k): return b[k] > float(a.get(k, 0.0)) + 0.01)


func _byways(ids: String, acts: Array) -> void:
	H.todo = acts
	var tale: Array = []
	for row in Lanes.ROWS:
		if not (row.get("suite", false) if ids == "all" else ids.split(",").has(str(row.id)) and row.get("suite", false)):
			continue
		if row.get("story", tale) != tale:
			tale = row.story
			H.R.Q.debug_skip_to(tale[0], tale[1])
			await H.R.wait(2.0)
		elif tale.is_empty():
			tale = [H.R.quest(), H.R.step()]
		var before := {}
		for id in row.get("before", {}):
			before[id] = {"s": "done", "end": row.before[id], "n": "", "t": 0.0, "runs": 1, "vars": {}, "log": []}
		g.sys("save").state["byways"] = {"list": before}
		H.errands(row.get("errands", []))
		B.start()
		await H.set_hour(row.hour)
		var n0: int = H.stuck.size() + H.A.faults.size()
		var t0: float = H.R.game_time()
		var m0 := Time.get_ticks_msec()
		var had := _purse()
		var got: Dictionary = await H.play(row.id, row.plan)
		await H.R.until(func(): return not B.marks.held and B._queue.is_empty() and not B.talking, 20.0)
		var over: bool = B.is_done(row.id) and not B.runs.has(row.id)
		var gain := _purse()
		for k in gain:
			gain[k] -= had.get(k, 0.0)
		if acts.is_empty() and H.A.cuts.is_empty():
			paid[row.id] = [got.nodes, gain]
		elif paid.has(row.id) and paid[row.id][0] == got.nodes and _less(paid[row.id][1], gain):
			H._say("%s with %s: paid %s, undisturbed %s" % [row.id, acts, gain, paid[row.id][1]])
		g.sys("save").state["byways"] = {}
		B.start()
		await H.R.f(4)
		await H.R.until(func(): return Play.strays(B).is_empty(), 1.0)
		var left := Play.strays(B)
		var bad: Array = H.stuck.slice(-(H.stuck.size() + H.A.faults.size() - n0)) if H.stuck.size() + H.A.faults.size() > n0 else []
		t.ok(over and bad.is_empty() and left.is_empty(), "%s with %s in the middle of everything: %s, left standing %s" % [row.id, acts, "done" if over else "not done", left])
		print("  careless: %s %s → %s, %d faults, %.0f s of the game in %.0f s; %s" % [row.id, acts, got.end, H.stuck.size() + H.A.faults.size() - n0, H.R.game_time() - t0,
			(Time.get_ticks_msec() - m0) / 1000.0, ", ".join(got.nodes)])
		H.R.soft.clear()
