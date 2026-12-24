extends RefCounted
## acts — what a careless player does in the middle of something (tests/test_careless.gd). Each one takes her out of what she
## was about and puts her back to where she stood, as if she had found her way back; whoever plays then goes on.
##
##   pages  every page once, by its key        broom  on the broom, up and off it again (off it and on again in the air)
##   away   300 m off for a while              load   what the autosave keeps, read again as after a quit
##   leave  the same in the middle of words    kill   the game is gone: what was written last is read
##   die    dead, and up again                 hours  eleven game hours pass
##   other  another byway is taken up          aside  the byway is set aside and taken up again
##   giver  back to the one who asked          chat   a word with somebody else
##   wild   every element once, right there    mash   every key there is, for two seconds
##   wind   a round in the nearest warm air  camp   a fire two steps on: she sits down, sleeps till the next hour, gets up
##
## After each: mode, control, time scale, pause, her health and her place must be those of a player who can go on. What is
## not goes into `faults` as "<where>, <act>: <what>", and is set right, so that the sweep goes on.

const Lens := preload("res://systems/byways/lens.gd")
const KitRoute := preload("res://tests/story/kit_route.gd")
const MvInput := preload("res://systems/ui/mv_input.gd")
const PAGES := ["KeyM", "KeyJ", "KeyB", "Escape"]
const MASH := ["jump", "dodge", "attack", "interact", "guard", "lock", "heal", "summon", "interact", "thread", "rewind", "wheel",
	"attack", "cast", "ultimate", "descend", "interact", "jump"]
const BESIDE := ["mill_song", "loose_pages", "two_bakers", "crossroad_soup", "unseen_dog"]
const ALL := ["pages", "broom", "away", "load", "die", "hours", "other", "aside", "giver", "chat", "wild", "mash", "wind", "camp"]
const ANY_TIME := ["pages", "load", "leave", "kill", "die", "mash"]     # these need no free hands


## The story route's hands (tests/story/route.gd) with a hook: whenever they wait a frame, something else may happen. What the
## hands complain about after an interruption is no fault by itself, only what can no longer be finished is: it goes to `soft`.
class Hands extends "res://tests/story/route.gd":
	var hook := Callable()
	var soft: Array = []

	func _init(tt) -> void:
		super(tt)
		patience = 20.0

	func f(n := 1) -> void:
		await t.frames(n)
		if hook.is_valid():
			await hook.call()

	func game_until(cond: Callable, game_sec: float, wall_sec := 900.0) -> bool:
		var g0 := ticker.total
		var end := Time.get_ticks_msec() + int(wall_sec * 1000.0)
		while not cond.call():
			if ticker.total - g0 > game_sec or Time.get_ticks_msec() > end:
				return false
			await t.process_frame
			if hook.is_valid():
				await hook.call()
		return true

	func ok(cond: bool, what: String) -> void:
		if not cond:
			soft.append(what)

	func eq(a, b, what: String) -> void:
		ok(a == b, "%s (got %s, want %s)" % [what, str(a), str(b)])


var R
var g
var P
var B
var W
var sv
var ui
var inp
var cam
var dir := "user://test_careless/"
var faults: Array = []
var extra := ""            # the byway taken up beside the one she is about
var count := {}
var _lost := {}            # id: things of a byway that are no more (what she builds with)
var cuts: Array = []       # [[act, lines], …] for inside(): "leave" (it is written there) | "kill" (what was written last)
var _pace := 1.0           # a route plays a long fight at three times the speed
var _in := ""              # the conversation or scene she is in, the line, how many before it, since when, what was cut already
var _line := ""
var _lines := 0
var _since := 0.0
var _cut := {}


func _init(hands) -> void:
	R = hands
	g = R.g
	P = R.P
	sv = R.sv
	ui = R.ui
	inp = R.inp
	cam = R.cam
	B = g.sys("byways")
	W = g.sys("world")


func frames(n: int) -> void:
	await R.t.frames(n)


func wait(sec: float) -> void:
	var t0: float = R.game_time()
	while R.game_time() - t0 < sec:
		await R.t.process_frame


func until(cond: Callable, sec: float) -> bool:
	var t0: float = R.game_time()
	while not cond.call():
		if R.game_time() - t0 > sec:
			return false
		await R.t.process_frame
	return true


func hands_free() -> bool:
	return g.mode == "play" and P.control and not P.dead and not Lens.open()


## → false when it cannot be done just now (she is bent over something and does not get up).
func act(a: String, where: String, id := "", at := Vector3.INF) -> bool:
	inp.sim_release_all()
	_pace = Engine.time_scale
	if not (a in ANY_TIME) and not hands_free():
		inp.sim_move(0.0, -1.0)
		await frames(10)
		inp.sim_move(0.0, 0.0)
		if not await until(hands_free, 1.0):
			return false
	count[a] = int(count.get(a, 0)) + 1
	var was: Vector3 = P.pos
	match a:
		"giver":
			await _giver(id)
		"aside":
			if B.runs.has(id):
				B.put_aside(id)
				await wait(1.0)
				if not B.take_up(id):
					_fault(where, a, "it cannot be taken up again")
		"wild":
			await _wild(at if at != Vector3.INF else P.pos + Vector3(sin(P.yaw), 0.4, cos(P.yaw)) * 4.0)
		_:
			await call("_" + a)
	await _sane(where, a)
	if P.pos.distance_to(was) > 6.0:
		await _back(was)
		await _sane(where, a)
	return true


## In the middle of the words, or of a scene (call it every frame of one): the journey is left there and taken up again, once for
## each of `cuts`, after so many lines (a scene without words: after so many seconds, and only by "kill"). → true: it was.
func inside(where: String) -> bool:
	var d = R.S.dialogue
	var id := "%s %s" % [where, d.cur.id if d.active else "scene"]
	var words = ui.scr("dialogue")
	var line: String = str(words.cur.text) if d.active and words and words.cur != null else ""
	if id != _in:
		_in = id
		_lines = 0
		_since = R.game_time()
	elif line != _line and line != "" and _line != "":
		_lines += 1
	_line = line
	if d.active and line == "":
		return false
	for c in cuts:
		var name := "%s after %d %s" % [id, c[1], "lines" if d.active else "s"]
		if _cut.has(c[0] + name) or (_lines < int(c[1]) if d.active else R.game_time() - _since < float(c[1]) or c[0] == "leave"):
			continue
		_cut[c[0] + name] = true
		_in = ""
		await act(c[0], name)
		return true
	return false


func _fault(where: String, a: String, what: String) -> void:
	var row := "%s, %s: %s" % [where, a, what]
	faults.append(row)
	print("  CARELESS " + row)


## She has the game back within a few seconds, whatever she did.
func _sane(where: String, a: String) -> void:
	await R.t.process_frame
	var since: float = R.game_time()
	var shut := [""]
	var fine := func() -> bool:
		if g.mode == "talk" or R.S.dialogue.active or ui.ceremony_active:     # a new art has its page when it is quiet, also now
			ui.input.press("Space")
		elif ui.is_open and R.game_time() - since > 3.0:                      # whatever she opened by mistake she closes
			if shut[0] != _page():
				shut[0] = _page()
				print("    %s, %s: she closes %s" % [where, a, shut[0]])
			ui.input.press("Escape")
		return g.mode == "play" and not P.dead and (P.control or Lens.open()) and Engine.time_scale in [1.0, _pace] and not R.t.paused and not ui.is_open
	# a scene that begins again is read to its end, however long: what counts is that it goes on
	var words = ui.scr("dialogue")
	var well := false
	for k in 12:
		var seen := "%s %s" % [R.step(), words.cur.text if words and words.cur != null else ""]
		well = await until(fine, 40.0)
		if well or seen == "%s %s" % [R.step(), words.cur.text if words and words.cur != null else ""]:
			break
	if not well:
		_fault(where, a, "the game is not hers again after 40 s: mode %s, control %s, dead %s, time %.2f, page %s, words %s, story busy %s" % [g.mode, P.control, P.dead,
			Engine.time_scale, _page(), R.S.dialogue.cur.id if R.S.dialogue.active else "-", R.S.busy])
		if ui.is_open:
			ui.close_menu()
			ui._discard_modals()
		R.S.dialogue.reset()
		R.t.paused = false
		Engine.time_scale = 1.0
		g.mode = "play"
		P.set_control(true)
		if P.dead:
			P.revive()
		await frames(10)
	for r in B.runs.values():
		if r.things.any(func(p): return not is_instance_valid(p)):
			await wait(1.5)                    # what broke lies on its pile again soon
		var lost: int = r.things.filter(func(p): return not is_instance_valid(p)).size()
		if lost > int(_lost.get(r.id, 0)):
			_fault(where, a, "%d of the %d things of %s are gone" % [lost, r.things.size(), r.id])
		_lost[r.id] = lost
	if P.pos.y < W.height_at(P.pos.x, P.pos.z) - 1.5 and not P.world_is_water(P.pos.x, P.pos.z):
		_fault(where, a, "under the ground at %s (land %.1f)" % [P.pos.snapped(Vector3.ONE * 0.1), W.height_at(P.pos.x, P.pos.z)])


## The page that lies open, by its name.
func _page() -> String:
	var m = ui.top_modal()
	for k in ui.screens:
		if m != null and ui.screens[k].get("modal") is Dictionary and is_same(ui.screens[k].modal, m):
			return "%s %s" % [k, ui.screens[k].get("cur")]
	return str(m.get("node", m.keys())) if m != null else "-"


func _back(was: Vector3) -> void:
	P.teleport(was + Vector3(0, 0.1, 0), not P.on_broom)
	P.vel = Vector3.ZERO
	cam.snap()
	await frames(20)


func _key(code: String) -> void:
	for down in [true, false]:
		var e = MvInput.code_to_event(code)
		e.pressed = down
		ui._input(e)
		await frames(2)


func _pages() -> void:
	for k in PAGES:
		await _key(k)
		await frames(10)
		for i in 5:
			if not ui.is_open:
				break
			await _key("Escape")
			await frames(14)


func _mash() -> void:
	for k in MASH:
		inp.sim_down(k)
		inp.sim_move(sin(count.size() + float(R.game_time())), cos(float(R.game_time())))
		await frames(4)
		inp.sim_up(k)
		await frames(3)
	inp.sim_release_all()
	await frames(6)
	for i in 5:
		if not ui.is_open:
			break
		await _key("Escape")
		await frames(14)
	# the thread or the back-light in her hand: put away by its own key, else no spell goes off
	var C = g.sys("craft")
	for k in ["thread", "rewind"]:
		if C and (C.mode != "off" if k == "thread" else C.rewind.mode != "off"):
			inp.sim_tap(k)
			await frames(8)
			if C.mode != "off" or C.rewind.mode != "off":
				_fault("anywhere", "mash", "the %s does not go out of her hand by its key" % k)
	await wait(1.5)


func _broom() -> void:
	inp.sim_tap("broom")
	await wait(0.5)
	inp.sim_down("jump")
	await wait(0.8)
	inp.sim_up("jump")
	inp.sim_tap("broom")
	await until(func(): return P.on_broom or P.grounded or P.state == "swim", 8.0)


## A dry place 300 m off, no cliff.
func far(d := 300.0) -> Vector3:
	var p: Vector3 = P.pos
	for i in 16:
		var a := TAU * i / 16.0 + 0.3
		var q := p + Vector3(sin(a), 0, cos(a)) * d
		q.y = W.height_at(q.x, q.z)
		if q.y > 1.5 and absf(q.y - p.y) < 70.0 and absf(q.x) < 2350.0 and absf(q.z) < 2350.0 and absf(W.height_at(q.x + 3.0, q.z) - q.y) < 1.5:
			return q
	return p + Vector3(0, 60, 0)


func _away() -> void:
	P.teleport(far() + Vector3(0, 0.2, 0), not P.on_broom)
	cam.snap()
	await wait(3.5)


func _leave() -> void:
	await _load()


func _kill() -> void:
	await _load(false)


func _load(written := true) -> void:
	var was: Array = [sv.dir, sv.disabled]
	sv.dir = dir
	sv.disabled = false
	if written or not sv.exists():
		sv.write(true)
	await sv.flow.start_journey("continue")
	sv.disabled = was[1]
	sv.dir = was[0]
	await frames(12)


func _die() -> void:
	var god = g.params.get("god")
	g.params.erase("god")
	P.invuln = 0.0
	P.iframes = 0.0
	P.take_damage(99999.0, {"dot": true})
	await frames(4)
	if P.dead:
		await until(func(): return not P.dead, 30.0)
	if god != null:
		g.params["god"] = god
	await wait(1.2)


func _hours() -> void:
	await B.rest(11.0)
	await frames(20)


func _other() -> void:
	if extra != "" and B.runs.has(extra):
		return
	for id in BESIDE:
		if B.rec(id).is_empty() and not B.runs.has(id) and B.runs.size() < B.MAX_ACTIVE:
			B.accept(id)
			extra = id
			break
	await wait(1.0)


## What was taken up beside is let go before the next quest.
func drop_extra() -> void:
	if extra != "" and B.runs.has(extra):
		B.leave(extra)
	extra = ""


func _talk_to(who: String) -> void:
	var at = B.people.pos_of(who)
	if not (at is Vector3):
		return
	var n = B.people.traveller(who)
	P.teleport(at + Vector3(sin(n.face), 0.1, cos(n.face)) * 1.6, true)
	cam.snap()
	if not await until(func(): return B.people.is_present(who) and g.sys("interact").current != null, 8.0):
		return
	inp.sim_tap("interact")
	await frames(6)


func _giver(id: String) -> void:
	var who := str(B.quests.get(id, {}).get("giver", ""))
	if who != "" and not B.quests[id].has("job"):
		await _talk_to(who)


func _chat() -> void:
	var best := ""
	var least := INF
	for who in B.people.defs:
		var at = B.people.pos_of(who)
		if at is Vector3 and at.distance_to(P.pos) > 8.0 and at.distance_to(P.pos) < least:
			least = at.distance_to(P.pos)
			best = who
	if best != "":
		await _talk_to(best)


func _wild(at: Vector3) -> void:
	for el in ["fire", "ice", "wind", "thunder", "earth", "water"]:
		if int(sv.state.spells.get(el, 0)) > 0 and hands_free():
			P.mana = P.max_mana
			await KitRoute._cast(R, el, at)
			await wait(0.5)
	cam.release()
	await wait(1.0)


func _wind() -> void:
	var w = g.sys("winds")
	var best = null
	for s in w.spots if w else []:
		if best == null or s.at.distance_squared_to(P.pos) < best.at.distance_squared_to(P.pos):
			best = s
	if best == null:
		return
	if not P.on_broom:
		P.mount_broom()
		await frames(6)
	P.teleport(best.at + Vector3(best.r * 0.3, 30, 0), false)
	cam.snap()
	inp.sim_move(0.6, 1.0)
	await wait(4.0)
	inp.sim_move(0.0, 0.0)
	P.dismount_broom("ground")


## A flame of her own kept, whatever the ground is like: down, "rest", the first of the hours, up.
func _camp() -> void:
	var F = g.sys("campfire")
	if F == null or P.on_broom or not P.grounded:
		return
	var h = F.add({"id": "careless", "kind": "own", "pos": P.pos + Vector3(sin(P.yaw), 0.0, cos(P.yaw)) * 2.0})
	await frames(4)
	if F.can_sit(h.spot):
		var words = ui.scr("dialogue")
		F.sit(h.spot)
		for pick in ["Digit1", "Digit1", ""]:
			if not await until(func(): return words.choosing or F.sitting.is_empty(), 20.0) or F.sitting.is_empty():
				break
			ui.input.press(pick if pick != "" else "Digit%d" % words.cur.choices.size())
			await wait(0.6)
		if not await until(func(): return F.sitting.is_empty(), 20.0):
			_fault("a fire", "camp", "she does not get up again: %s" % [words.cur.choices if words.cur else "-"])
	h.remove()
