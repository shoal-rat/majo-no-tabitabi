extends RefCounted
## The story kit (systems/story/kit/, docs/systems/story.md "Story kit"): the kit sample quest c_kitSample
## (data/story/kit_sample/, switched on with layer.force.kit_sample as --kit_sample does) played with real inputs: a choice
## that writes the ledger, wind cast at a post (missed five times first: the hint, then the wider tolerance), a crate
## carried on the star thread, two logs knotted, a broken jar restored by 「溯光」, a trail of footprints (lost once,
## then skipped ahead), two voices overheard (interrupted once), and a line that reads the ledger; a save and a
## continue in the middle keep the step's counters. The ledger on its own: defaults, writes, dialogue conditions and
## hooks, an old save without it. Saves in user://test_story_kit/; the player's save is never touched.

const Route = preload("res://tests/story/route.gd")
const KitRoute = preload("res://tests/story/kit_route.gd")
const Layer = preload("res://systems/story/layer.gd")
const TEST_DIR := "user://test_story_kit/"
const QUEST := "c_kitSample"
const WAYS := "c_kitWays"

var t
var g
var S
var Q
var sv
var R
var K
var P
var C
var inp
var ui
var _old_dir := ""
var _events: Dictionary = {}
var _restored = null
var _dlg: Array = []       # dialogue ids as they start (+id) and end (-id)
var _shown0 := 0           # cards shown before this file (chapter scenes show theirs too)


func run(tt) -> void:
	t = tt
	await t.boot()
	g = t.root.get_node("G")
	S = g.sys("story")
	Q = g.sys("quests")
	sv = g.sys("save")
	P = g.sys("player")
	C = g.sys("craft")
	inp = g.sys("input")
	ui = g.sys("ui")
	if S == null or Q == null or sv == null or S.layer == null or S.layer.kit == null:
		t.fail("story kit missing")
		return
	K = S.layer.kit
	R = Route.new(t)
	# a menu left open by an earlier file would keep the calendar card from pausing the world
	var depth := int(ui.get("_menu_depth")) if ui.get("_menu_depth") != null else 0
	if depth > 0:
		print("  [story_kit] ui menu depth %d left by an earlier file: unwound" % depth)
		for k in depth:
			ui.leave_menu_mode()
	_old_dir = sv.dir
	sv.dir = TEST_DIR
	sv.disabled = false
	sv.erase()
	Layer.force["kit_sample"] = true
	Q.rebuild()
	g.on("dialogue:start", func(p): _dlg.append("+" + str(p.get("id", "")) if p is Dictionary else "+?"))
	g.on("dialogue:end", func(p): _dlg.append("-" + str(p.get("id", "")) if p is Dictionary else "-?"))
	for ev in ["kit:bump", "kit:miss", "kit:hint", "kit:widen", "ledger:set", "story:season", "clue:earned", "board:placed", "board:solved"]:
		_events[ev] = 0
		g.on(ev, func(_p): _events[ev] = int(_events[ev]) + 1)
	_shown0 = K.time.shown if K.time else 0
	g.on("craft:restored", func(p): _restored = p)
	await sv.flow.start_journey("new")
	await t.frames(10)
	t.ok(Q.is_active(QUEST), "the kit sample starts with the journey when it is switched on")
	t.eq(R.quest(), QUEST, "the kit sample is tracked")
	await _first_card()
	await _module_start()
	_ledger()
	await _prepare()
	await _choose()
	await _cast()
	await _precision_model()
	await _bottle()
	await _carry()
	await _tie()
	await _rewind()
	await _echo()
	await _trail()
	await _listen()
	await _guide()
	await _deduce()
	await _lead()
	await _race_api()
	await _end()
	await _route_driver()
	_off()
	# leave the game quiet for the files that follow
	if K.time:
		K.time.set_season("")
	Layer.force.erase("kit_sample")
	Q.rebuild()
	inp.sim_release_all()
	if C:
		C.clear_aim()
		C.drop()
	if R.cam:
		R.cam.release()
	sv.erase()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_DIR))
	sv.dir = _old_dir
	sv.disabled = true
	sv.started = false
	g.mode = "play"


## The chapter module hook (layer.gd "Chapter modules") on the sample's module systems/story/client/kit_sample_stage.gd.
func _module_start() -> void:
	var L = S.layer
	var M = L.module("kit_sample")
	t.ok(M != null and M is Node and M.get_parent() == L, "module: kit_sample_stage.gd is built once, a child of the layer")
	t.ok(L.module("no_such_chapter") == null, "module: a folder without one has none (null)")
	t.ok(M != null and M.driven, "module: the layer sets driven")
	if M == null:
		return
	await R.f(2)
	t.ok(M.resets.size() >= 1 and M.resets[0] == ["c_kitChoose", false], "module: a new journey resets it at its step, restore = false (%s)" % str(M.resets))
	var n0: int = M.ticks
	await R.f(10)
	t.ok(M.ticks - n0 >= 9 and M.ticks - n0 <= 11, "module: the layer ticks it once a frame (%d)" % (M.ticks - n0))
	t.eq(M.self_ticks, 0, "module: driven, it never ticks itself")
	# every module the layer built: ticked by the layer only (its `driven`, else its own _process off)
	var both: Array = []
	for dir in L.modules:
		var m = L.modules[dir]
		if m is Node and not ("driven" in m) and (m as Node).is_processing():
			both.append(dir)
	t.ok(both.is_empty(), "module: a module without `driven` does not tick itself as well %s" % str(both))


func _vars() -> Dictionary:
	var v = S.vars()
	return v if v is Dictionary else {}


## K6 on its own: defaults from the folder's ledger.json, writes into state.story.ledger, the dialogue's var / set / add.
func _ledger() -> void:
	var L = K.ledger
	var d: Dictionary = L.defaults()
	t.ok(d.has("kit_sample_pace") and not d.has("note"), "ledger defaults come from data/story/kit_sample/ledger.json")
	t.eq(L.get_var("kit_sample_tries"), 0, "an unwritten var reads its default")
	t.ok(not (S.story_state().get("ledger", {}) as Dictionary).has("kit_sample_tries"), "defaults are not written into the save")
	var D = S.dialogue
	t.ok(D._eval_if("var:kit_sample_tries=0", {}) and not D._eval_if("var:kit_sample_tries>=1", {}), "dialogue reads a var (=, >=)")
	D._run_do("add:kit_sample_tries=2", {})
	t.eq(L.get_var("kit_sample_tries"), 2, "do add:var=n adds")
	t.ok(D._eval_if("var:kit_sample_tries>1 & !var:kit_sample_done", {}), "conditions join with & and negate with !")
	D._run_do(["set:kit_sample_pace=slow", "add:kit_sample_tries"], {})
	t.eq(L.get_var("kit_sample_pace"), "slow", "do set:var=value writes text")
	t.eq(L.get_var("kit_sample_tries"), 3, "do add:var adds one")
	t.ok(D._eval_if("var:kit_sample_pace!=quick", {}) and D._eval_if("var:kit_sample_pace", {}), "!= and truthiness")
	t.eq((S.story_state().ledger as Dictionary).get("kit_sample_pace"), "slow", "a write lands in state.story.ledger")
	t.ok(int(_events["ledger:set"]) >= 3, "ledger:set is emitted")
	# an old save (no ledger at all) reads the defaults
	var keep = S.story_state().get("ledger")
	S.story_state().erase("ledger")
	t.eq(L.get_var("kit_sample_pace"), "", "a save without the ledger reads the default")
	t.eq(L.all().get("kit_sample_tries"), 0, "all() is the defaults when nothing was written")
	S.story_state()["ledger"] = keep
	L.set_var("kit_sample_tries", 0)
	L.set_var("kit_sample_pace", "")


func _prepare() -> void:
	S.grant({"spells": {"wind": 1}})
	var sp = g.sys("spells")
	if sp and sp.has_method("learn"):
		sp.learn("wind", 1, true)
	if C:
		C.learn("thread", true)
		C.learn("rewind", true)
	await R.dismount()


func _near(anchor: String, off := Vector3(0, 0, 3.0)) -> Vector3:
	var a: Vector3 = S.anchor(anchor)
	var p := a + off
	return Vector3(p.x, S.ground(p.x, p.z, a.y + 6.0) + 0.03, p.z)


## Read dialogue; at a choice press the digit `pick` (1-based).
func _read(cond: Callable, pick := 0, max_n := 120) -> void:
	for k in max_n:
		if cond.call():
			break
		var d = ui.scr("dialogue")
		if pick > 0 and d and d.get("choosing"):
			ui.input.press("Digit%d" % pick)
		else:
			ui.input.press("Space")
		await R.f(3)


# ---- choose (K1) + the ledger (K6) ----------------------------------------------------------------------------------

func _choose() -> void:
	t.eq(R.step(), "c_kitChoose", "choose: the sample begins with a choice")
	await R.go(_near("c_kitStone", Vector3(0.6, 0, 1.2)), {"walk": true})
	var I = g.sys("interact")
	t.ok(await R.until(func(): return I.current != null, 4.0), "choose: interact is offered at the stone")
	inp.sim_tap("interact")
	await R.f(4)
	await _read(func(): return R.step() != "c_kitChoose", 2)
	t.eq(R.step(), "c_kitCast", "choose: the choice moves the step on")
	t.eq(K.ledger.get_var("kit_sample_pace"), "quick", "choose: the second choice wrote 'quick' (values[1] and do set:)")


# ---- cast_at: misses, hint, wider tolerance, two hits, the done line ------------------------------------------------

func _wind_at(target: Vector3) -> void:
	var sp = g.sys("spells")
	if sp and str(sp.get("selected")) != "wind":
		inp.sim_tap("el4")
		await R.f(3)
	if sp:
		await R.until(func(): return sp.cooldown("wind", "small") <= 0.0, 3.0)
	await R.aim_at(target)
	inp.sim_tap("cast")
	await R.f(6)


func _cast() -> void:
	t.ok(K.props.is_up("c_kitPost"), "cast_at: the post is up for its step")
	var post: Vector3 = K.props.center("c_kitPost")
	await R.go(_near("c_kitPost", Vector3(0, 0, 7.0)), {"walk": true})
	var off := post + Vector3(5.0, 0.0, 0.0)
	for k in 3:
		var m0 := int(_vars().get("miss", 0))
		await _wind_at(off)
		await R.until(func(): return int(_vars().get("miss", 0)) > m0, 3.0)
	t.eq(int(_vars().get("miss", 0)), 3, "cast_at: three casts beside the post are three misses")
	t.ok(_vars().get("hinted") and int(_events["kit:hint"]) == 1, "cast_at: the hint comes after three misses")
	await _read(func(): return not S.dialogue.active)
	await R.checkpoint("kit-cast")
	t.eq(int(_vars().get("miss", 0)), 3, "cast_at: the misses survive a save and a continue")
	var M = S.layer.module("kit_sample")
	var last = M.resets[M.resets.size() - 1] if M and M.resets.size() else []
	t.eq(last, ["c_kitCast", true], "module: a continue resets it at the step with restore = true")
	await R.go(_near("c_kitPost", Vector3(0, 0, 7.0)), {"walk": true})
	for k in 2:
		var m1 := int(_vars().get("miss", 0))
		await _wind_at(off)
		await R.until(func(): return int(_vars().get("miss", 0)) > m1, 3.0)
	t.ok(_vars().get("wide") and int(_events["kit:widen"]) == 1, "cast_at: the tolerance widens after five misses")
	t.eq(K.tol(S.current(), _vars()), 1.6, "cast_at: the wider tolerance is the step's widen")
	await _wind_at(post)
	t.ok(await R.until(func(): return int(_vars().get("hits", 0)) >= 1, 2.0), "cast_at: wind at the post is a hit")
	var tr: Dictionary = Q.tracker()
	t.ok(str(tr.get("progress", "")) != "", "cast_at: the tracker counts the hits (%s)" % str(tr.get("progress", "")))
	await _wind_at(post)
	t.ok(await R.until(func(): return S.dialogue.active, 3.0), "cast_at: the second hit plays the done line")
	await _read(func(): return R.step() != "c_kitCast")
	t.eq(R.step(), "c_kitBottle", "cast_at: two hits finish the step")
	t.eq(K.ledger.get_var("kit_sample_tries"), 1, "the step's add row wrote the ledger when it was done")
	await R.f(3)
	t.ok(not K.props.is_up("c_kitPost"), "the post comes down after its step")
	if R.cam:
		R.cam.release()


# ---- carry_to / tie (the star thread) --------------------------------------------------------------------------------

## Her thread holds the part `d` m out along her aim: stand so that `dest` is that far from her hand, aim there, wait.
func _hold_at(dest: Vector3) -> void:
	var d: float = float(C._hold.get("dist", 4.0)) if C._hold is Dictionary else 4.0
	var hoff: Vector3 = C.hand() - P.pos
	var flat := Vector3(dest.x - P.pos.x, 0, dest.z - P.pos.z)
	var u := flat.normalized() if flat.length() > 0.1 else Vector3(0, 0, 1)
	var dy: float = (P.pos.y + hoff.y) - dest.y
	var h := sqrt(maxf(0.25, d * d - dy * dy))
	var at := dest - u * h - Vector3(hoff.x, 0, hoff.z)
	P.teleport(Vector3(at.x, S.ground(at.x, at.z, dest.y + 6.0) + 0.03, at.z), true)
	await R.f(3)
	C.set_aim(dest)
	await R.f(40)
	# the hold lags and clamps its distance: walk her by the error until the part hangs over dest
	for k in 4:
		var b = C._hold.get("body") if C._hold is Dictionary else null
		if b == null or not is_instance_valid(b):
			return
		var err := Vector3(dest.x - b.global_position.x, 0, dest.z - b.global_position.z)
		if err.length() < 0.35:
			return
		var q: Vector3 = P.pos + err
		P.teleport(Vector3(q.x, S.ground(q.x, q.z, dest.y + 6.0) + 0.03, q.z), true)
		await R.f(3)
		C.set_aim(dest)
		await R.f(30)


## A real key / button press and release of an action's first binding (craft reads its keys once per frame, so the
## one-tick virtual tap is not used for it).
## The thread: its keys go through the craft's own grab/release (headless frames can run between physics ticks,
## where a held "attack" stays consumed; the craft tests drive it the same way).
func _grab(part) -> bool:
	if C.mode == "hold":
		C.release(false)
	C.set_aim(part.global_position, part)
	await R.f(2)
	var ok: bool = C.grab(part)
	await R.f(2)
	return ok and C.mode == "hold"


func _let_go() -> void:
	C.release(true)
	await R.f(4)


func _carry() -> void:
	await R.f(3)
	var crate = K.props.node("c_kitCrate")
	t.ok(crate != null and crate.type == "crate_small", "carry_to: the crate is a real craft part")
	if crate == null:
		return
	await R.go(crate.global_position + Vector3(0, 0, 4.0), {"walk": true})
	t.ok(await _grab(crate), "carry_to: the thread catches the crate")
	var pile: Vector3 = S.anchor("c_kitPile")
	await _hold_at(pile + Vector3(9.0, 0.5, 0.0))
	await _let_go()
	t.eq(int(_vars().get("miss", 0)), 1, "carry_to: let go far from the place is a miss")
	await R.f(30)
	await R.go(crate.global_position + Vector3(0, 0, 4.0), {"walk": true})
	t.ok(await _grab(crate), "carry_to: caught again")
	await _hold_at(pile + Vector3(0, 0.45, 0))
	await _let_go()
	var done: bool = await R.until(func(): return R.step() != "c_kitCarry", 6.0)
	var cn = K.props.node("c_kitCrate")
	t.ok(done, "carry_to: let go on the place, it settles and the step is done (%s)" % (
		"%.2f m off, held %s, v %s" % [Vector2(cn.global_position.x - pile.x, cn.global_position.z - pile.z).length(), cn.held, _vars()] if cn else "no crate"))
	C.drop()


func _tie() -> void:
	await R.f(3)
	var a = K.props.node("c_kitLogA")
	var b = K.props.node("c_kitLogB")
	t.ok(a != null and b != null, "tie: both logs are up as parts")
	if a == null or b == null:
		return
	await R.go(a.global_position + Vector3(-3.0, 0, 0.6), {"walk": true})
	t.ok(await _grab(a), "tie: the thread catches the first log")
	await _hold_at(a.global_position + Vector3(0.0, 0.6, -4.0))   # away from the other log (it lies at +z)
	await _let_go()
	t.eq(int(_vars().get("miss", 0)), 1, "tie: a let-go away from the other log ties nothing: a miss (%.2f m apart, tied %s, step %s, kit %s)" % [
		a.global_position.distance_to(b.global_position), C.assembly_of(a).has(b), R.step(), K.debug()])
	await R.f(30)
	await R.go(a.global_position + Vector3(-3.0, 0, 0.6), {"walk": true})
	t.ok(await _grab(a), "tie: caught again")
	await _hold_at(b.global_position + Vector3(0, 0.34, 0))
	await _let_go()
	t.ok(await R.until(func(): return R.step() != "c_kitTie", 3.0), "tie: set on the other log, the knot ties them and the step is done")
	C.drop()


# ---- K7 story time ---------------------------------------------------------------------------------------------------

func _flat_d(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


func _cal():
	return ui.screens.get("calendar") if ui and ui.get("screens") is Dictionary else null


func _shown(id: String) -> bool:
	var u = K.props.up.get(id)
	return u is Dictionary and u.holder != null and is_instance_valid(u.holder) and (u.holder as Node3D).visible


## The first step's card (day 4 of 30, spring) shows once the journey is in play and fades back on its own.
func _first_card() -> void:
	t.ok(K.time != null, "story time: kit.time is up")
	if K.time == null:
		return
	t.ok(await R.until(func(): return _cal() != null and _cal().is_open, 8.0), "story time: the first step's calendar card shows (mode %s, busy %s, talk %s, showing %s)" % [
		g.mode, S.busy, S.dialogue.active if S.dialogue else false, K.time.showing])
	t.eq(K.time.shown - _shown0, 1, "story time: one card so far")
	t.eq(K.time.season, "spring", "story time: the step's season is set")
	t.eq((S.story_state().get("kit", {}) as Dictionary).get("season"), "spring", "story time: the season is saved")
	t.eq(int(_events.get("story:season", 0)), 1, "story time: story:season is emitted")
	t.ok(_shown("c_kitBlossom"), "story time: the blossom's spring row shows it")
	t.eq(g.mode, "menu", "story time: the card pauses the world")
	t.ok(await R.until(func(): return not _cal().is_open, 8.0), "story time: with no key the card fades back on its own")
	t.eq(g.mode, "play", "story time: play resumes after the card")


## The trail step's card (day 5, summer, a line) is put away with Enter; the season turns the blossom's tint.
func _second_card() -> void:
	if K.time == null:
		return
	t.ok(await R.until(func(): return _cal() != null and _cal().is_open, 6.0), "story time: the trail step's card shows")
	t.eq(K.time.shown - _shown0, 2, "story time: the second card")
	await R.wait(1.0)
	ui.input.press("Enter")
	t.ok(await R.until(func(): return not _cal().is_open, 3.0), "story time: Enter puts the card away")
	t.eq(K.time.season, "summer", "story time: the trail step turns the season to summer")
	var u = K.props.up.get("c_kitBlossom")
	var m = u.mats[0] if u is Dictionary and u.mats.size() else null
	var col = m.get_shader_parameter("albedo") if m is ShaderMaterial else (m.albedo_color if m else null)
	t.ok(col is Color and (col as Color).is_equal_approx(Color("#9cc47a")), "story time: the summer row tints the blossom (%s)" % str(col))
	await R.checkpoint("kit-trail")
	t.eq(K.time.shown - _shown0, 2, "story time: a load rebuilds the step without its card")
	t.eq(K.time.season, "summer", "story time: the season comes back from the save")
	# a card a scene shows at once; a journey starting under it puts it away
	K.time.card({"day": 9, "of": 30})
	t.ok(await R.until(func(): return _cal().is_open, 2.0) and g.mode == "menu", "story time: a scene's card shows at once")
	K.time.start(false)
	await R.f(2)
	t.ok(not _cal().is_open and not K.time.showing and g.mode == "play", "story time: a journey start puts an open card away (%s)" % g.mode)


# ---- K2 precision prop -------------------------------------------------------------------------------------------------

## The model on its own (a bottle that is no step's prop): soft / good / hard, the same gust gives the same rocking,
## a topple lies down and stands again, widened it takes more, a breaking one shatters, the window mode, the log.
func _precision_model() -> void:
	var PR = load("res://systems/story/kit/precision.gd")
	var h := Node3D.new()
	K.add_child(h)
	var b := Node3D.new()
	h.add_child(b)
	var pr = PR.new("kit_test_bottle", h, b, Vector3(0.09, 0.28, 0.09), "bottle", {})
	h.add_child(pr)
	var rat: Array = []
	var top: Array = []
	var res: Array = []
	g.on("prop:rattled", func(e): if str(e.get("id", "")).begins_with("kit_test_"): rat.append(e))
	g.on("prop:toppled", func(e): if str(e.get("id", "")).begins_with("kit_test_"): top.append(e))
	g.on("prop:reset", func(e): if str(e.get("id", "")).begins_with("kit_test_"): res.append(e))
	t.ok(absf(pr.topple_deg() - 17.8) < 0.3, "precision: a bottle topples past ~18° (its shape) (%.1f°)" % pr.topple_deg())
	t.eq([pr.verdict(1.5), pr.verdict(4.5), pr.verdict(12.0)], ["soft", "good", "hard"], "precision: 1.5 m/s soft, 4.5 good, 12 hard")
	t.eq(pr.push(4.5, Vector3(1, 0, 0)), "good", "precision: a good gust")
	t.ok(await R.until(func(): return pr.state == "still", 4.0) and rat.size() == 1, "precision: it rocks and settles: prop:rattled")
	var p1: float = float(rat[0].peak) if rat.size() else -1.0
	t.ok(p1 > pr.rattle_deg() and p1 < pr.topple_deg(), "precision: its peak lies between rattle and topple (%.1f°)" % p1)
	t.ok(b.transform.is_equal_approx(Transform3D.IDENTITY), "precision: upright again")
	pr.push(4.5, Vector3(1, 0, 0))
	await R.until(func(): return pr.state == "still", 4.0)
	t.ok(rat.size() == 2 and is_equal_approx(float(rat[1].peak), p1), "precision: the same gust gives the same peak")
	pr.push(1.5, Vector3(0, 0, 1))
	await R.until(func(): return pr.state == "still", 3.0)
	t.eq(rat.size(), 2, "precision: a soft gust sends nothing")
	t.eq(pr.push(12.0, Vector3(0, 0, 1)), "hard", "precision: a hard gust")
	t.ok(await R.until(func(): return top.size() == 1, 2.0), "precision: prop:toppled")
	t.ok(await R.until(func(): return pr.state == "down", 2.0), "precision: it lies down")
	t.ok((b.transform.basis.y as Vector3).dot(Vector3.UP) < 0.1, "precision: on its side")
	t.eq(pr.push(4.5, Vector3(1, 0, 0)), "", "precision: no gust takes a prop lying down")
	t.ok(await R.until(func(): return res.size() == 1 and pr.state == "still", 3.0), "precision: after reset s it stands again: prop:reset")
	pr.set_wide(true)
	t.ok(absf(pr.topple_deg() - 17.8 * 1.5) < 0.5 and absf(pr.rattle_deg() - 2.4) < 0.01, "precision: widened, topple × 1.5, rattle × 0.6")
	t.eq(pr.verdict(12.0), "good", "precision: widened, the 12 m/s gust only rattles it")
	pr.set_wide(false)
	var rows: Array = pr.log_rows()
	t.eq(rows.size(), 4, "precision: every gust it takes is logged")
	t.ok(rows.size() and rows[0].has_all(["t", "element", "strength", "dist", "verdict"]), "precision: a log row {t, element, strength, dist, verdict}")
	for i in 6:
		pr._log.append({"t": 0.0, "element": "wind", "strength": 0.1, "dist": 0.0, "verdict": "soft"})
	pr.push(0.5, Vector3(1, 0, 0))
	t.eq(pr.log_rows().size(), 8, "precision: the log keeps the last 8")
	# breaks: it shatters, a fresh one stands there after reset s
	var hb := Node3D.new()
	K.add_child(hb)
	var bb := StaticBody3D.new()
	hb.add_child(bb)
	var brk = PR.new("kit_test_glass", hb, bb, Vector3(0.09, 0.28, 0.09), "bottle", {"breaks": true, "reset": 0.6})
	hb.add_child(brk)
	brk.push(14.0, Vector3(1, 0, 0))
	t.ok(await R.until(func(): return brk.state == "down", 2.0) and not bb.visible and bb.collision_layer == 0, "precision: a breaking one shatters (hidden, no collision)")
	t.ok(await R.until(func(): return brk.state == "still", 2.0) and bb.visible and bb.collision_layer == 1, "precision: a fresh one stands after reset s")
	# window: no tilt, the strength alone
	var hw := Node3D.new()
	K.add_child(hw)
	var bw := Node3D.new()
	hw.add_child(bw)
	var win = PR.new("kit_test_web", hw, bw, Vector3(0.5, 0.5, 0.5), "sphere", {"mode": "window", "soft": 4, "hard": 10})
	hw.add_child(win)
	var n_r := rat.size()
	var n_t := top.size()
	t.eq([win.push(3.0, Vector3.FORWARD), win.push(6.0, Vector3.FORWARD), win.push(11.0, Vector3.FORWARD)], ["soft", "good", "hard"], "precision window: under soft / soft..hard / over hard")
	await R.f(3)
	t.ok(rat.size() == n_r + 1 and top.size() == n_t + 1, "precision window: one prop:rattled, one prop:toppled")
	t.ok(bw.transform.is_equal_approx(Transform3D.IDENTITY), "precision window: it never tilts")
	win.set_wide(true)
	t.eq([win.verdict(3.0), win.verdict(14.0)], ["good", "good"], "precision window: widened, soft × 0.6 and hard × 1.5")
	for n in [h, hb, hw]:
		n.queue_free()


## The sample's bottle on the table, with real wind casts: from 4.5 m the gust knocks it over (a miss, the toppled
## line), from 10 m it rattles (the step is done).
func _bottle() -> void:
	await R.f(3)
	t.eq(R.step(), "c_kitBottle", "precision: the bottle step is next")
	var pr = K.props.precise("c_kitBottle")
	t.ok(pr != null and pr.mode == "tilt", "precision: the bottle is a tilt precision prop")
	t.ok(K.props.precise("c_kitWeb") != null and K.props.precise("c_kitWeb").mode == "window", "precision: the web is a window prop")
	if pr == null:
		return
	P.add_mana(500.0)
	var at: Vector3 = K.props.center("c_kitBottle")
	await R.go(_near("c_kitTable", Vector3(0, 0, 4.5)), {"walk": true})
	var d0 := _dlg.size()
	await _wind_at(at)
	t.ok(await R.until(func(): return int(_vars().get("miss", 0)) == 1, 3.0), "precision: a gust from 4.5 m topples the bottle: a miss")
	t.eq(K.last_gust_verdict(), "hard", "precision: the gust is logged hard (dialogue gust:hard)")
	# the line starts with the miss (kit line → dialogue:start); wait on that start, not on it still being up: in a
	# loaded full run something may close it before a poll sees it
	t.ok(await R.until(func(): return _dlg.slice(d0).has("+c_kitBottleTop"), 3.0),
		"precision: the step's toppled line plays (dialogues since the gust %s, now %s)" % [str(_dlg.slice(d0)),
		str(S.dialogue.cur.get("id")) if S.dialogue.active and S.dialogue.cur is Dictionary else "none"])
	await _read(func(): return not S.dialogue.active)
	t.ok(await R.until(func(): return pr.state == "still", 4.0), "precision: the bottle stands again")
	P.add_mana(500.0)
	await R.go(_near("c_kitTable", Vector3(0, 0, 10.0)), {"walk": true})
	await _wind_at(at)
	t.ok(await R.until(func(): return int(_vars().get("hits", 0)) == 1 or R.step() != "c_kitBottle", 4.0), "precision: a gust from 10 m rattles it: a hit")
	var rows: Array = pr.log_rows()
	t.eq(str(rows[rows.size() - 1].verdict) if rows.size() else "", "good", "precision: logged good (%s, her %.1f m off)" % [str(rows), _flat_d(P.pos, at)])
	await _read(func(): return R.step() != "c_kitBottle")
	t.ok(R.step() != "c_kitBottle", "precision: the bottle step is done")


# ---- rewind (溯光) -----------------------------------------------------------------------------------------------------

func _rewind() -> void:
	await R.f(6)
	var jar_at: Vector3 = S.anchor("c_kitJar")
	t.ok(K.props.node("c_kitJar") == null, "rewind: the jar lies broken when its step begins")
	# something else broken nearby, to rewind by mistake
	var other = C.spawn("crate_small", jar_at + Vector3(12.0, 0.4, 0.0), {"persistent": true})
	await R.f(3)
	other.break_apart({"by": "test"})
	await R.f(3)
	P.add_mana(500.0)
	await R.go(jar_at + Vector3(6.0, 0, 3.0), {"walk": true})
	C.rewind.toggle(true)
	t.ok(C.rewind.restore_at(jar_at + Vector3(12.0, 0.2, 0.0)), "rewind: the back-light takes the other broken thing")
	t.ok(await R.until(func(): return int(_vars().get("miss", 0)) == 1, 4.0), "rewind: the back-light on the wrong thing is a miss")
	await R.until(func(): return C.rewind.run.is_empty(), 6.0)
	P.add_mana(500.0)
	t.ok(C.rewind.restore_at(jar_at + Vector3(0, 0.2, 0)), "rewind: the back-light takes the jar")
	t.ok(await R.until(func(): return R.step() != "c_kitRewind", 6.0), "rewind: the jar re-forms and the step is done")
	t.ok(K.props.node("c_kitJar") != null, "rewind: the re-formed jar is the prop again")
	C.rewind.toggle(false)
	C.clear_aim()


## rewind with its own target (craft rewind.offer): no prop; the scan picks it like a remembered break, the light
## plays, the world is left as it is, craft:restored carries the kind and the rec; leaving the step withdraws it.
func _echo() -> void:
	await R.f(4)
	t.eq(R.step(), "c_kitEcho", "offer: the echo step is next")
	var rw = C.rewind
	var at: Vector3 = S.anchor("c_kitEcho")
	t.ok(rw.offers.size() == 1 and str(rw.offers[0].get("offer", "")) == "kit_echo", "offer: the step offers its own target on enter")
	if rw.offers.size() != 1:
		return
	var rec: Dictionary = rw.offers[0]
	var tg: Array = Q.targets(QUEST)
	t.ok(tg.size() == 1 and _flat_d(tg[0], at) < 0.1, "offer: the marker stands on it (%s)" % str(tg))
	await R.go(at + Vector3(5.0, 0, 2.0), {"walk": true})
	t.ok(rw.scan(at + Vector3(0, 0.4, 0)) and rw.T.kind == "kit_echo" and is_same(rw.T.rec, rec), "offer: the scan picks it like a remembered break")
	var nb: int = rw.broken.size() + rw.sites.size()
	P.add_mana(500.0)
	var m0: float = P.mana
	_restored = null
	t.ok(rw.restore_at(at + Vector3(0, 0.3, 0)), "offer: the back-light takes it")
	t.ok(P.mana < m0, "offer: it costs mana like any rewind (%.0f → %.0f)" % [m0, P.mana])
	t.ok(await R.until(func(): return _restored != null, 4.0), "offer: craft:restored")
	t.ok(_restored is Dictionary and str(_restored.get("kind", "")) == "kit_echo" and is_same(_restored.get("rec"), rec), "offer: … with its kind and rec")
	t.eq(rw.broken.size() + rw.sites.size(), nb, "offer: nothing in the world changed")
	t.ok(await R.until(func(): return R.step() != "c_kitEcho", 4.0) or S.dialogue.active, "offer: the step is done (its done line)")
	await _read(func(): return R.step() != "c_kitEcho")
	t.eq(rw.offers.size(), 0, "offer: leaving the step withdraws it")
	t.ok(not rw.scan(at + Vector3(0, 0.4, 0)) or rw.T.kind != "kit_echo", "offer: withdrawn, the scan finds it no more")
	var r2 = rw.offer("kit_test", at, 0.5, 1.0)
	rw.withdraw(r2)
	rw.withdraw(r2)
	t.eq(rw.offers.size(), 0, "offer: withdraw twice is a no-op")


# ---- follow_trail (footprints) ---------------------------------------------------------------------------------------

func _trail() -> void:
	await _second_card()
	await R.f(4)
	t.ok(K.trail != null and K.trail.count > 0, "follow_trail: footprints lead to the next points (%d marks)" % (K.trail.count if K.trail else 0))
	var n0: int = K.trail.count if K.trail else 0
	await R.go(_near("c_kitT1", Vector3.ZERO), {"walk": true})
	t.ok(await R.until(func(): return int(_vars().get("next", 0)) == 1, 2.0), "follow_trail: the first point is reached")
	await R.go(_near("c_kitT1", Vector3(0, 0, 42.0)), {"walk": true})
	t.ok(await R.until(func(): return int(_vars().get("miss", 0)) == 1, 2.0), "follow_trail: wandering off the trail is a miss")
	await R.go(_near("c_kitT3", Vector3.ZERO), {"walk": true})
	t.ok(await R.until(func(): return int(_vars().get("next", 0)) == 3, 2.0), "follow_trail: a later point counts the ones before it")
	t.ok(K.trail.count <= n0, "follow_trail: the marks follow her along")
	await R.go(_near("c_kitT4", Vector3.ZERO), {"walk": true})
	t.ok(await R.until(func(): return R.step() != "c_kitTrail", 2.0), "follow_trail: the last point finishes the step")
	t.ok(K.trail.count == 0, "follow_trail: the marks are gone after it")


# ---- listen ----------------------------------------------------------------------------------------------------------

func _listen() -> void:
	t.eq(R.step(), "c_kitListen", "listen: the overheard talk is next")
	var coach = ui.scr("coach")
	await R.go(_near("c_kitBench", Vector3(0, 0, 20.0)), {"walk": true})
	await R.wait(2.0)
	t.eq(int(_vars().get("heard", 0)), 0, "listen: nothing is heard from 20 m")
	await R.go(_near("c_kitBench", Vector3(0, 0, 4.0)), {"walk": true})
	t.ok(await R.until(func(): return coach and coach.vis, 2.0), "listen: the first line shows as an overheard subtitle")
	t.ok(g.mode == "play", "listen: she keeps control (no dialogue box)")
	P.add_mana(500.0)
	await _wind_at(S.anchor("c_kitBench") + Vector3(4.0, 1.0, 0.0))
	t.ok(await R.until(func(): return int(_vars().get("miss", 0)) == 1, 2.0), "listen: a cast beside them interrupts (a miss) (kit %s)" % [K.debug()])
	if R.cam:
		R.cam.release()
	t.ok(await R.until(func(): return R.step() != "c_kitListen", 40.0), "listen: every line heard finishes the step")
	t.ok(K.board == null or K.board.has("c_kitClueTalk"), "listen: the step's clue card is earned")


# ---- K4 leader (follow_trail + npc) -----------------------------------------------------------------------------------

## Fran leads on her broom: she flies the points ahead, waits when Elaina falls 22 m behind, goes on when she comes
## within 0.6 × 22 m; Elaina's points count as on any trail; no marks; after the step the cast has Fran back.
func _guide() -> void:
	await R.f(4)
	t.eq(R.step(), "c_kitGuide", "leader: the guided flight is next")
	var CO = K.companions
	t.ok(CO != null, "leader: kit.companions is up")
	if CO == null:
		return
	t.eq(CO.state("fran").mode, "leader", "leader: fran leads")
	var cast = g.sys("cast")
	var n = cast.get_npc("fran")
	await R.f(2)
	t.ok(n != null and n.air, "leader: on the broom (the cast's air pose)")
	var p0 = cast.pos_of("fran")
	t.ok(p0 is Vector3 and _flat_d(p0, P.pos) < 66.0, "leader: she starts near her (%s)" % str(p0))
	t.eq(K.trail.count if K.trail else 0, 0, "leader: no marks when an npc leads")
	t.ok(await R.until(func(): return CO.state("fran").waiting, 10.0), "leader: fran waits when Elaina falls 22 m behind")
	var pw: Vector3 = cast.pos_of("fran")
	t.ok(_flat_d(pw, P.pos) > 22.0, "leader: … 22 m on (%.1f m)" % _flat_d(pw, P.pos))
	await R.wait(1.0)
	t.ok(_flat_d(cast.pos_of("fran"), pw) < 0.2, "leader: waiting, she hovers")
	var near := Vector3(pw.x + 3.0, 0, pw.z)
	P.teleport(Vector3(near.x, S.ground(near.x, near.z, pw.y) + 0.03, near.z), true)
	t.ok(await R.until(func(): return not CO.state("fran").waiting, 2.0), "leader: within 0.6 × 22 m she goes on")
	await R.wait(0.5)
	t.ok(_flat_d(cast.pos_of("fran"), pw) > 1.0, "leader: and flies on")
	var g1: Vector3 = S.anchor("c_kitG1")
	P.teleport(g1 + Vector3(0, 0.03, 0), true)
	t.ok(await R.until(func(): return int(_vars().get("next", 0)) >= 1, 2.0), "leader: her first point counts")
	var g3: Vector3 = S.anchor("c_kitG3")
	P.teleport(g3 + Vector3(0, 0.03, 0), true)
	t.ok(await R.until(func(): return R.step() != "c_kitGuide", 3.0), "leader: the last point finishes the step")
	await R.f(3)
	t.eq(CO.state("fran").mode, "", "leader: the companion is let go")
	t.ok(n == null or not n.air, "leader: the cast stands fran where her step puts her")


## The API on its own: a race leader never waits; its state.
func _race_api() -> void:
	var CO = K.companions
	if CO == null:
		return
	var a: Vector3 = P.pos + Vector3(30, 0, 0)
	CO.leader("fran", [a, a + Vector3(10, 0, 0)], {"broom": true, "race": true})
	await R.wait(2.5)
	t.ok(not CO.state("fran").waiting, "leader race: never waits")
	t.ok(await R.until(func(): return CO.state("fran").done, 4.0), "leader race: reaches the last point (13 m/s)")
	CO.stop("fran")
	t.eq(CO.state("fran").mode, "", "leader: stop() lets her go")
	await _far_from_the_way(CO)
	# At a right-angle bend the distance to the teacher need not
	# mean the pupil is behind. Walking away on another path still does.
	var walk: Dictionary = CO._new("fran", "leader", false)
	walk.pts = PackedVector3Array([Vector3(3,0,0), Vector3(3,0,14)])
	walk.pos = Vector3.ZERO
	walk.stops = [0.0, 0.0]
	walk.speeds = [0.0, 0.0]
	walk.speed = 1.5
	walk.pace = 1.5
	walk.wait = 8.0
	var pupil := {"pos": Vector3(-11,0,0)}
	CO._lead(walk, pupil, 0.05)
	t.ok(walk.waiting and not walk.moving, "a pupil left behind can catch up")
	pupil.pos = Vector3(17,0,4)
	CO._lead(walk, pupil, 0.05)
	t.ok(walk.waiting, "a detour off the path does not summon her through the woods")
	pupil.pos = Vector3(3,0,11)
	for j in 35:
		var prev: Vector3 = walk.pos
		CO._lead(walk, pupil, 0.05)
		t.ok(prev.distance_to(walk.pos) <= 0.3, "the last half metre of a turn is walked, too")
	t.ok(not walk.waiting and walk.i == 1 and walk.running, "around the bend she runs after the pupil")
	pupil.pos = Vector3(3,0,-12)
	CO._lead(walk, pupil, 0.05)
	t.ok(walk.waiting and not walk.moving, "doubling back makes her wait again")
	# The two outside children used to circle the first turn at 30 Hz.
	for hz in [20, 30, 60]:
		for side in [-1.4, 1.4]:
			var child: Dictionary = CO._new("fran", "leader", true)
			child.pts = PackedVector3Array([a, a + Vector3(-44, 12, -14), a + Vector3(-39, 8, 24)])
			child.pos = a
			child.stops = [0.0, 0.0, 0.0]
			child.speeds = [0.0, 0.0, 0.0]
			child.speed = CO.RACE_SPEED
			child.race = true
			child.side = side
			for i in 10 * hz:
				CO._lead(child, P, 1.0 / hz)
				if child.done:
					break
			t.ok(child.done, "outside rider reaches the belfry at %d Hz, lane %s" % [hz, side])


## The step is continued in another country: who leads waits where the way begins. They used to join her there, set out across
## the map at their own pace, be outflown, and stand out there for good.
func _far_from_the_way(CO) -> void:
	var kids := ["e2KidA", "e2KidB", "e2KidC"]
	var a: Vector3 = P.pos + Vector3(900, 40, 0)
	var way := [a, a + Vector3(0, 0, 40)]
	CO.begin_leader({"npc": kids, "broom": true, "points": way}, {}, PackedVector3Array(way))
	await R.wait(1.0)
	for i in 3:
		var c: Dictionary = CO._c[kids[i]]
		t.ok(c.waiting and _flat_d(c.pos, a) < 3.0, "leader: she is far away, he waits where the way begins (%.1f m from it)" % _flat_d(c.pos, a))
		t.ok(_flat_d(c.pos, CO._c[kids[(i + 1) % 3]].pos) > 1.0, "leader: side by side, not in one another")
	var pupil := {"pos": a + Vector3(6, 0, 0)}
	for k in 30:
		CO._lead(CO._c[kids[0]], pupil, 0.05)
	t.ok(int(CO._c[kids[0]].i) == 1, "leader: she comes, and he goes on")
	for id in kids:
		CO.stop(id)
	CO.leader("fran", [P.pos + Vector3(90, 0, 0)], {"broom": true})
	t.ok(_flat_d(CO._c["fran"].pos, P.pos) < 66.0, "leader: a way that begins near her is led from her side as ever")
	CO.stop("fran")


# ---- K3 thinking board (deduce) ----------------------------------------------------------------------------------------

func _page():
	return ui.screens.get("board") if ui and ui.get("screens") is Dictionary else null


## Move the page's card pick to `card` with the arrow keys (real ui input).
func _pick_card(card: String) -> bool:
	var page = _page()
	for k in 12:
		if page == null or str(page._cards[page.cur_card]) == card:
			break
		ui.input.press("ArrowRight")
		await R.f(3)
	return page != null and str(page._cards[page.cur_card]) == card


## The board at the guide's last point: the cards she earned (the carry step's decoy too) are journal notes; the page
## opens from the step's hotspot; a wrong card is a miss with the doubt line; the right two solve it; the board's done
## line, then the step. The save keeps the placed cards and solved.
func _deduce() -> void:
	await R.f(3)
	t.eq(R.step(), "c_kitDeduce", "board: the deduce step is next")
	var B = K.board
	t.ok(B != null, "board: kit.board is up")
	if B == null:
		return
	t.eq(B.cards(), ["c_kitClueStone", "c_kitClueCrate", "c_kitClueTalk"], "board: her cards in the order earned")
	var ids: Array = S.layer.notes().map(func(n): return str(n.get("id", "")))
	t.ok(ids.has("clue_c_kitClueStone") and ids.has("clue_c_kitClueTalk"), "board: her cards are journal notes")
	t.eq(B.progress("c_kitBoard"), [0, 2], "board: the tracker counts the slots (0/2)")
	await R.go(_near("c_kitG3", Vector3(0.6, 0, 1.0)), {"walk": true})
	var I = g.sys("interact")
	t.ok(await R.until(func(): return I.current != null, 3.0), "board: the step's hotspot is offered")
	inp.sim_tap("interact")
	t.ok(await R.until(func(): return _page() != null and _page().is_open, 3.0), "board: interact opens the page")
	var page = _page()
	if page == null or not page.is_open:
		return
	t.eq(g.mode, "menu", "board: the page pauses the world")
	await R.f(30)
	t.eq(page.cur_slot, 0, "board: the first empty slot is picked")
	t.ok(await _pick_card("c_kitClueCrate"), "board: → picks the next card")
	ui.input.press("Enter")
	await R.f(4)
	t.eq(int(_vars().get("miss", 0)), 1, "board: a wrong card is a miss")
	t.ok(str(page.line).contains("木箱"), "board: … with the slot's doubt line (%s)" % page.line)
	t.ok(not B.placed("c_kitBoard").has("lack"), "board: the wrong card does not stay")
	t.ok(await _pick_card("c_kitClueTalk"), "board: picks the right card")
	ui.input.press("Enter")
	await R.f(4)
	t.eq(str(B.placed("c_kitBoard").get("lack", "")), "c_kitClueTalk", "board: the right card stays")
	t.eq(page.cur_slot, 1, "board: the next empty slot is picked")
	t.ok(await _pick_card("c_kitClueStone"), "board: picks the last card")
	ui.input.press("Enter")
	await R.f(4)
	t.ok(B.solved("c_kitBoard"), "board: every slot right: solved")
	t.ok(str(page.line) != "", "board: the board's end line shows")
	t.eq(int(_events.get("board:solved", 0)), 1, "board: board:solved")
	t.eq(int(_events.get("board:placed", 0)), 3, "board: board:placed for every card set")
	ui.input.press("Enter")
	t.ok(await R.until(func(): return not page.is_open, 2.0), "board: Enter closes the solved page")
	t.ok(await R.until(func(): return S.dialogue.active, 2.0), "board: the board's done line plays")
	await _read(func(): return R.step() != "c_kitDeduce")
	t.ok(R.step() != "c_kitDeduce", "board: the deduce step is done")
	var ks: Dictionary = S.story_state().get("kit", {})
	t.eq(int(ks.get("boards", {}).get("c_kitBoard", {}).get("solved", 0)), 1, "board: solved is saved (state.story.kit.boards)")
	t.eq(int(ks.get("clues", {}).size()), 3, "board: the cards are saved (state.story.kit.clues)")
	t.ok(int(_events.get("clue:earned", 0)) >= 3, "board: clue:earned for each card")


# ---- K4 follower (lead + npc) ------------------------------------------------------------------------------------------

## Elaina leads Fran on foot: Fran walks 2.5 m behind along Elaina's own path; where that path passes under the awning
## she bumps (a miss, kit:bump); at the stone with Fran beside her the step is done. Then a broom follower on its own.
func _lead() -> void:
	await R.f(4)
	t.eq(R.step(), "c_kitLead", "follower: the lead step is next")
	var CO = K.companions
	if CO == null:
		return
	t.eq(CO.state("fran").mode, "follower", "follower: fran follows")
	var cast = g.sys("cast")
	await R.go(_near("c_kitL1", Vector3.ZERO), {"walk": true})
	var p1: Vector3 = P.pos
	# a dodge, a hit or a respawn while fran comes moves her off her point: the walk below starts from wherever she
	# stands, and the log says what moved her
	var moved: Array = []
	var hooks := {}
	for ev in ["player:dodge", "player:damaged", "player:respawn"]:
		hooks[ev] = func(pl): moved.append("%s %s at %s" % [ev, str(pl).left(60), P.pos])
		g.on(ev, hooks[ev])
	t.ok(await R.until(func(): return int(_vars().get("next", 0)) == 1, 2.0), "follower: her point counts")
	# staged at her door ~45 m off, she runs to Elaina first
	t.ok(await R.until(func():
		var q = cast.pos_of("fran")
		return q is Vector3 and _flat_d(q, P.pos) < 4.0, 14.0), "follower: from her door fran runs up to her")
	await R.wait(2.0)
	for ev in hooks:
		g.off(ev, hooks[ev])
	if _flat_d(P.pos, p1) > 1.0:
		print("  [kit lead] she was moved %.1f m off her point while fran came: %s" % [_flat_d(P.pos, p1), moved])
	var fp = cast.pos_of("fran")
	var d := _flat_d(fp, P.pos) if fp is Vector3 else 99.0
	t.ok(d > 1.5 and d < 5.0, "follower: on foot fran keeps ~2.5 m behind (%.1f m)" % d)
	t.ok(cast.get_npc("fran") != null and not cast.get_npc("fran").air, "follower: on foot")
	# At the final stop a normal gap may leave the follower beyond the radius.
	var stop: Vector3 = S.anchor("c_kitStone")
	var sample := {"st": {"anchor": "c_kitStone", "points": ["c_kitL1"], "r": 6.0}, "v": {"next": 1}, "gap": 2.5}
	var gap: float = CO._foot_gap(sample, stop + Vector3(0, 0, 4))
	t.ok(gap > 1.2 and gap + 4.0 < 6.0, "last few strides close ranks without overlapping")
	t.eq(CO._foot_gap(sample, stop + Vector3(0, 0, 8)), 2.5, "walk at the normal distance on approach")
	sample.v.next = 0
	t.eq(CO._foot_gap(sample, stop + Vector3(0, 0, 4)), 2.5, "passing the end before the last waypoint keeps the gap")
	# she walks (small steps) under the awning and on to the stone: fran, on her line, bumps into it. The walk passes
	# the awning itself from wherever she stands, so her line crosses it whatever moved her since her point.
	var a: Vector3 = P.pos
	var aw: Vector3 = _near("c_kitAwning", Vector3.ZERO)
	var b: Vector3 = _near("c_kitStone", Vector3(0, 0, 2.0))
	for leg in [[a, aw], [aw, b]]:
		var n := maxi(2, ceili(_flat_d(leg[0], leg[1]) / 0.85))
		for k in range(1, n + 1):
			var q: Vector3 = (leg[0] as Vector3).lerp(leg[1], float(k) / n)
			P.teleport(Vector3(q.x, S.ground(q.x, q.z, q.y + 2.0) + 0.03, q.z), true)
			await R.f(6)
	var bumped: bool = await R.until(func(): return int(_events.get("kit:bump", 0)) >= 1, 4.0)
	t.ok(bumped, "follower: under the awning she bumps (kit:bump) (fran started at %s, her walk %s → %s → %s, now %s)"
		% [fp, a, aw, b, CO.state("fran")])
	t.ok(int(_vars().get("bumps", 0)) >= 1 and int(_vars().get("miss", 0)) >= 1, "follower: a bump is a miss (vars bumps)")
	t.ok(await R.until(func(): return R.step() != "c_kitLead", 8.0), "follower: at the stone with fran beside her, the step is done")
	await R.f(3)
	t.eq(CO.state("fran").mode, "", "follower: the companion is let go")
	await _broom_follower()


## A broom follower through the API: Elaina's path replayed `delay` s later, to the side; a bump point on her line.
func _broom_follower() -> void:
	var CO = K.companions
	var cast = g.sys("cast")
	var start: Vector3 = P.pos
	var bump_at: Vector3 = start + Vector3(0, 0, 10.0)
	var n0 := int(_events.get("kit:bump", 0))
	CO.follower("fran", {"broom": true, "delay": 1.0, "bumps": [bump_at], "bump_r": 1.6})
	await R.go(start + Vector3(0, 0, 20.0), {"walk": true})
	t.ok(cast.get_npc("fran").air, "follower broom: in the air")
	t.ok(await R.until(func(): return int(_events.get("kit:bump", 0)) > n0, 3.0), "follower broom: her line over the bump point: a bump")
	t.eq(CO.state("fran").bumps, 1, "follower broom: state counts it")
	await R.wait(2.5)   # the 0.9 s bump, then her path played on, 1 s late
	var fp = cast.pos_of("fran")
	t.ok(fp is Vector3 and _flat_d(fp, P.pos) < 4.0, "follower broom: then by her side (%.1f m)" % (_flat_d(fp, P.pos) if fp is Vector3 else -1.0))
	await R.wait(1.0)
	fp = cast.pos_of("fran")
	t.ok(fp is Vector3 and absf(_flat_d(fp, P.pos) - 1.4) < 0.2, "hovering preserves the flying companion's side")
	CO.stop("fran")
	await R.f(2)


func _end() -> void:
	var M = S.layer.module("kit_sample")
	var tg: Array = Q.targets(QUEST)
	t.ok(tg.size() == 1 and (tg[0] as Vector3).is_equal_approx(S.anchor("c_kitStone") + Vector3(1, 0, 0)), "module: its targets(c) place the step's marker (%s)" % str(tg))
	await R.go(_near("c_kitStone", Vector3(0.6, 0, 1.2)), {"walk": true})
	var I = g.sys("interact")
	await R.until(func(): return I.current != null, 4.0)
	inp.sim_tap("interact")
	await R.f(4)
	await _read(func(): return not Q.is_active(QUEST))
	t.ok(Q.is_done(QUEST), "the kit sample is done")
	t.eq(M.played if M else [], ["c_kitEnd"], "module: handles(id) → it played the step itself")
	t.ok(M != null and M.resets.has(["c_kitTie", false]) and M.resets.has(["c_kitEnd", false]), "module: every step change resets it (restore = false)")
	t.eq(K.ledger.get_var("kit_sample_done"), true, "the last step's set row wrote the ledger")
	t.eq(K.ledger.get_var("kit_sample_tries"), 2, "the closing line's do add:var counted once more")


# ---- the route driver (tests/story/kit_route.gd) ------------------------------------------------------------------------

## The chapter route tests' driver on the sample: the layer's own kinds (a second sample quest), then the whole kit
## sample again from a new journey, every step played by KitRoute.step alone.
func _route_driver() -> void:
	t.ok(Q.start(WAYS, {"silent": true}), "kit_route: the ways quest starts")
	S.story_state()["tracked"] = WAYS
	await R.f(4)
	var ways: Array = []
	for k in 8:
		if not Q.is_active(WAYS):
			break
		var id: String = R.step()
		ways.append(id)
		await KitRoute.step(R, id)
		if R.stuck(id):
			break
	t.ok(Q.is_done(WAYS), "kit_route: reach, visit, talk and flag driven through (%s)" % str(ways))
	# a board page a scene left open (a stuck beat, quit to the title): the next journey's start puts it away
	var pg = ui.screens.get("board") if ui.get("screens") is Dictionary else null
	var let_go := [false]
	(func():
		await K.board.open("c_kitBoard")
		let_go[0] = true).call()
	t.ok(await R.until(func():
		pg = ui.screens.get("board")
		return pg != null and pg.is_open, 3.0), "board: a scene opens the page")
	K._line_t = K.clock   # a miss line just played on this journey
	sv.erase()
	await sv.flow.start_journey("new")
	await t.frames(10)
	t.ok(K.clock - K._line_t >= K.LINE_GAP, "kit: a new journey's first miss line is not held by the last journey's")
	t.ok(pg != null and not pg.is_open, "board: a journey starting under an open page puts it away")
	t.ok(let_go[0], "board: … and lets the scene that opened it go on")
	var cal = ui.screens.get("calendar")
	var card_up: int = 1 if cal != null and cal.is_open else 0   # the new journey's first card holds its own
	t.eq(int(ui.get("_menu_depth")) - card_up, 0, "board: … its menu mode left (only a new card's own remains)")
	await _prepare()
	t.eq(R.quest(), QUEST, "kit_route: a new journey starts the kit sample again")
	var seen: Array = []
	var m0 := int(_events["kit:miss"])
	for k in 40:
		if not Q.is_active(QUEST):
			break
		var id: String = R.step()
		seen.append(id)
		await KitRoute.step(R, id)
		if R.stuck(id):
			break
	t.ok(Q.is_done(QUEST), "kit_route: the whole kit sample played by kit_route alone (%s)" % str(seen))
	t.eq(int(_events["kit:miss"]) - m0, 0, "kit_route: every step right the first time (no misses)")
	# a board page a chapter's own beat opens (kit.board.open in a scene): KitRoute.board(R) solves it with the keys
	var ks: Dictionary = S.story_state().get("kit", {})
	if ks.get("boards") is Dictionary:
		ks.boards.erase("c_kitBoard")
	var opened := [null]
	(func(): opened[0] = await K.board.open("c_kitBoard")).call()
	t.ok(await KitRoute.board(R), "kit_route: board(R) solves a page a scene opens")
	t.ok(await R.until(func(): return opened[0] == true, 3.0), "kit_route: … and the scene's open() returns solved (%s)" % str(opened[0]))


## Switched off: the sample quest is not in the definitions.
func _off() -> void:
	Layer.force["kit_sample"] = false
	Q.rebuild()
	t.ok(not Q.defs.has(QUEST), "the kit sample is off without its switch")
