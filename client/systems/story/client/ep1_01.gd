extends RefCounted
## ep1-01 · 桔梗胸花 (docs/story/scripts/ep1-01.md): the results, the pinwheel, the boast at the yard table, the window at
## night and the promise over tea. Steps c_e1_results, c_e1_pinwheel, c_e1_dinner, c_e1_room, c_e1_tea (the walk home is
## a plain reach step; its barks are the stage's). Story vars ep1_corsage, ep1_boast, ep1_scorch, ep1_refused.

const Stage := preload("res://systems/story/client/ep1_stage.gd")
const BOASTS := ["easy", "weak", "time"]
const REFUSED := ["next", "regret", "never"]


static func play(S, step: Dictionary, ok: Callable) -> void:
	var B = Stage.of(S)
	match str(step.get("id", "")):
		"c_e1_results":
			await _results(S, B, ok)
		"c_e1_pinwheel":
			await _pinwheel(S, B, ok)
		"c_e1_dinner":
			await _dinner(S, B, ok)
		"c_e1_room":
			await _room(S, B, ok)
		"c_e1_tea":
			await _tea(S, B, ok)


## The examiner reads the one name and pins the bellflower on her.
static func _results(_S, B, ok: Callable) -> void:
	await B.say("c_e1_results")
	if not ok.call():
		return
	B.lset("ep1_corsage", true)
	B.sfx("ui_confirm")


## A gust from the right distance spins the pinwheel; too close tears the head off (she picks it up and hands it back).
static func _pinwheel(_S, B, ok: Callable) -> void:
	await B.say("c_e1_pinwheel")
	if not ok.call():
		return
	var P = B.props
	var said := {"strong": false, "weak": false}
	var on := func(kind: String, _misses: int) -> bool:
		match kind:
			"ok":
				P.pin_spin(16.0)
				if not await B.hold(0.8, ok):
					return false
				await B.say("c_e1_pinwheelOk", {"insert": P._pin.detail()})
				return true
			"strong":
				if not await B.recover_pin(ok):
					return false
				if not said.strong:
					said.strong = true
					await B.say("c_e1_pinwheelSnap")
				else:
					B.toast(G.t("story.ep1.strong"))
				return false
			_:
				P.pin_spin(2.5)
				if not said.weak:
					said.weak = true
					await B.say("c_e1_pinwheelWeak")
				else:
					B.toast(G.t("story.ep1.weak"))
				return false
	var done: bool = await B.wind_task(ok, {"get": func(): return P.at("pinwheel"), "a": 2.5, "b": 7.0, "r": 1.2,
		"wide": [1.2, 12.0], "task": "story.ep1.task.pinwheel", "hint": "c_e1_pinwheelHint", "on": on})
	if done and ok.call():
		await B.say("c_e1_pinwheelEnd")


## The yard table under the lamp: the boast (her choice is which flavour of pride), the look her parents exchange.
static func _dinner(_S, B, ok: Callable) -> void:
	var supper = B.props.supper
	var seated: bool = supper.seat(B.P())
	var r: Dictionary = await B.say("c_e1_dinner", {"perform": supper.serve})
	if not ok.call():
		return
	var c: int = clampi(int(r.get("choice", 2) if r.get("choice") != null else 2), 0, 2)
	B.lset("ep1_boast", BOASTS[c])
	await B.say("c_e1_boast%d" % c)
	if not ok.call():
		return
	await B.say("c_e1_dinnerEnd")
	if not ok.call():
		return
	await B.fade_cut(0.6)
	if ok.call():
		supper.clear()
		if seated:
			B.P().stage_seat()


## The window at night: the five volumes (any one is enough), then the loose page out over the garden, blown back onto
## the sill (a gentle gust toward the window; a strong one throws it up to the eaves). Scorch and notice are optional
## looks (the stage's hotspots).
static func _room(_S, B, ok: Callable) -> void:
	var read := 0
	while read < 5:
		var r: Dictionary = await B.say("c_e1_volMenu", {"insert": B.props.close_up("volumes")})
		if not ok.call():
			return
		var c = r.get("choice")
		if c == null or int(c) >= 5:
			break
		await B.say("c_e1_vol%d" % (int(c) + 1), {"insert": B.props.close_up("shelf")})
		if not ok.call():
			return
		read += 1
		if int(c) == 4:
			break
	var P = B.props
	P.page_start()
	B.sfx("ui_page")
	if not await B.hold(1.2, ok):
		return
	var said := {"strong": false, "weak": false}
	var on := func(kind: String, _misses: int) -> bool:
		match kind:
			"ok":
				P.page_back()
				B.coach({})
				if not await B.hold(1.4, ok):
					return false
				G.sys("save").set_flag("c_e1_page", true)
				B.sfx("ui_page")
				await B.say("c_e1_pageOk", {"insert": P.close_up("page"), "leaf": "c_e1_page"})
				return true
			"strong":
				P.page_eaves()
				if not said.strong:
					said.strong = true
					await B.say("c_e1_pageEaves")
				else:
					B.toast(G.t("story.ep1.strong"))
				await B.hold(2.6, ok)
				return false
			_:
				P.page_wobble()
				if not said.weak:
					said.weak = true
					await B.say("c_e1_pageWeak")
				else:
					B.toast(G.t("story.ep1.weak"))
				return false
	await B.wind_task(ok, {"get": func(): return P.at("page") if P.page_floating() else null, "a": 1.5, "b": 7.0,
		"r": 1.0, "wide": [1.0, 11.0], "dir_to": P.at("sill"), "dot": 0.3, "task": "story.ep1.task.page",
		"hint": "c_e1_pageHint", "on": on})


## Mother on the bench under the window: the question she does not ask outright, Elaina's answer (ep1_refused), the
## first journal note, the light deep in the forest, and the next morning.
static func _tea(S, B, ok: Callable) -> void:
	var r: Dictionary = await B.say("c_e1_tea")
	if not ok.call():
		return
	var c: int = clampi(int(r.get("choice", 2) if r.get("choice") != null else 2), 0, 2)
	B.lset("ep1_refused", REFUSED[c])
	await B.say("c_e1_refused%d" % c)
	if not ok.call():
		return
	await B.say("c_e1_teaEnd")
	if not ok.call():
		return
	var sv = G.sys("save")
	if sv:
		sv.set_flag("c_e1_corsage_" + str(B.lget("ep1_boast")))
	B.props.light_in_forest(true)
	await B.look_at(B.props.forest_light.global_position, 3.0, B.place("c_e1_teaView"))   # over the roofs between
	B.props.light_in_forest(false)
	if not ok.call():
		return
	await B.fade_cut(0.8, "morning")
	if S and ok.call():
		B.toast(G.t("story.notes.c_e1_corsage_%s.title" % str(B.lget("ep1_boast"))))
