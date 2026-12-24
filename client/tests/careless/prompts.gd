extends RefCounted
## prompts — every "press E" of the world once (tests/test_careless.gd `--prompts[=<part of a verb>]`): she walks up to each one,
## presses, and looks whether anything answers. Faults: a prompt that is never offered where it stands because another is in
## front of it, one that does nothing, one after which the game is not hers again; and on a second round, after a reload,
## one that stands there twice (somebody has gone and left his behind).

const Acts := preload("res://tests/careless/acts.gd")
const STILL := 2.5             # s: an answer comes within this
const REACH := 460.0           # m round a stop: what is built there

var R
var A
var g
var P
var I
var ui
var B
var seen := {}
var faults: Array = []
var pressed := 0
var trace := false


func _init(tt) -> void:
	R = Acts.Hands.new(tt)
	A = Acts.new(R)
	g = R.g
	P = R.P
	I = g.sys("interact")
	ui = R.ui
	B = g.sys("byways")


static func flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


func say(what: String) -> void:
	faults.append(what)
	print("  CARELESS " + what)


## Where she has to go so that everything is built once: the lands, the small places, the people, and what stands all the time.
func stops() -> Array:
	var out: Array = []
	var reg = g.sys("regions")
	for r: Dictionary in reg.rows + reg.sites:
		out.append(Vector3(r.centre[0], 0, r.centre[1]))
	for id in B.people.defs:
		var at = B.people.pos_of(id)
		if at is Vector3:
			out.append(at)
	for it in I.list:
		var p = I.pos_of(it)
		if p is Vector3 and out.all(func(q): return flat(p, q) > 150.0):
			out.append(p)
	return out


func walk(only := "") -> void:
	await _off("the start")
	var left := stops()
	while not left.is_empty():
		left.sort_custom(func(a, b): return flat(a, P.pos) < flat(b, P.pos))      # the nearest first: less to load
		var s: Vector3 = left.pop_front()
		await _down(s)
		await A.wait(1.0)
		for k in 60:                                          # one after the other: the list changes under her hands
			var it = _fresh(s, only)
			if it == null:
				break
			await press(it)
	await A.act("load", "the way round")
	for s in stops():
		await _down(s)
		await A.wait(1.0)
		_twice()


func _twice() -> void:
	var n := {}
	for it in I.list:
		var p = I.pos_of(it)
		if p is Vector3 and _on(it):
			var k := _name(it, p)
			n[k] = int(n.get(k, 0)) + 1
			if n[k] == 2 and not seen.has("2 x " + k):
				seen["2 x " + k] = true
				say("'%s' at %s stands there twice" % [_verb(it), p.snapped(Vector3.ONE * 0.1)])


func _verb(it: Dictionary) -> String:
	var v = it.get("prompt", "")
	return str(v.call() if v is Callable else v)


func _on(it: Dictionary) -> bool:
	return not it.has("enabled") or bool(it.enabled.call())


## The same prompt is built anew every time she comes by.
func _name(it: Dictionary, p: Vector3) -> String:
	return "%s %s" % [_verb(it), Vector2i(roundi(p.x), roundi(p.z))]


func _fresh(s: Vector3, only: String):
	var best = null
	var least := INF
	for it in I.list:
		if int(it.priority) <= -10 or it.get("seen_by", false):
			continue
		var p = I.pos_of(it)
		if not (p is Vector3) or flat(p, s) > REACH or flat(p, P.pos) > least or seen.has(_name(it, p)):
			continue
		if only != "" and not _verb(it).contains(only):
			continue
		if not _on(it) and flat(p, P.pos) < 6.0:
			it.seen_by = true
			continue
		best = it
		least = flat(p, P.pos)
	return best


func _down(at: Vector3) -> void:
	var y: float = at.y if at.y > 0.5 else A.W.height_at(at.x, at.z)
	P.teleport(Vector3(at.x, maxf(y, 0.3) + 0.2, at.z), true)
	R.cam.snap()
	await A.frames(24)


## Firm ground beside p, at its height if there is a floor.
func _beside(p: Vector3, d: float, i: int) -> Vector3:
	var a := TAU * i / 8.0
	var q := p + Vector3(sin(a), 0, cos(a)) * d
	var y: float = P.ground_y_at(q.x, q.z, p.y + 0.6)
	if absf(y - p.y) > 2.4:
		y = A.W.height_at(q.x, q.z)
	q.y = (y if absf(y - p.y) < 3.0 else p.y - 0.9) + 0.1
	return q


func press(it: Dictionary) -> void:
	it.seen_by = true
	var p = I.pos_of(it)
	if not (p is Vector3):
		return
	seen[_name(it, p)] = true
	var name := "'%s' at %s" % [_verb(it), p.snapped(Vector3.ONE * 0.1)]
	if g.mode != "play" or R.t.paused:
		await _off(name)
	var front := {}
	for i in 18:
		if i == 9:
			if g.mode == "play":
				break
			await _off(name)                                  # a word came in between (what she has just learnt, a stranger): once more
		P.teleport(_beside(p, 0.0 if i % 9 == 8 else minf(1.3, float(it.radius) * 0.6), i), true)
		P.vel = Vector3.ZERO
		await A.frames(20 if i == 0 else 5)
		if not I.list.has(it) or not _on(it):
			return
		p = I.pos_of(it)
		if not (p is Vector3):
			return
		if I.current == it:
			break
		if I.current != null:
			front[_verb(I.current)] = int(I.current.priority)
	if I.current != it and it.broom and P.mount_broom():             # it hangs in a crown: from the saddle
		await A.frames(6)
		P.teleport(p + Vector3(1.4, -0.4, 0), false)
		await A.frames(4)
	if I.current != it:
		say("%s (priority %d, r %.1f) is never offered: in front of it %s, she at %s %s, mode %s, paused %s" % [name, int(it.priority), float(it.radius), front, P.pos.snapped(Vector3.ONE * 0.1), P.state, g.mode, R.t.paused])
		return
	name = "'%s' at %s" % [_verb(it), p.snapped(Vector3.ONE * 0.1)]
	pressed += 1
	var was := _look()
	var sounds := _heard()
	R.inp.sim_tap("interact")
	var got: bool = await A.until(func(): return _look() != was, STILL)
	if not got:
		say("%s does nothing%s" % [name, " but sound" if _heard() != sounds else ""])
	elif trace:
		print("    %s" % name)
	await _off(name)


## Everything that could be an answer, in one string.
func _look() -> String:
	var stage = ui.screens.get("stage")
	var slips: Array = stage.toasts.get_children().map(func(n): return n.name) if stage and stage.get("toasts") else []
	return str([g.mode, ui.is_open, P.control, P.state, P.pos.snapped(Vector3.ONE * 0.5), hash(JSON.stringify(R.sv.state)), _verb(I.current) if I.current else "", slips.size(),
		R.S.busy, B.runs.keys(), Engine.time_scale, I.list.size()])


func _heard() -> int:
	var a = g.sys("audio")
	return hash(str(a._last)) if a else 0


## Out of whatever it was: every word read, every page closed, whatever carries her left.
func _off(name: String) -> void:
	var t0: float = R.game_time()
	var words = ui.scr("dialogue")
	while R.game_time() - t0 < 45.0:
		var fine: bool = g.mode == "play" and P.control and not P.dead and not ui.is_open and not R.S.dialogue.active and not R.t.paused and P.state in ["ground", "air", "swim"]
		if fine:
			break
		if R.S.dialogue.active or g.mode == "talk":
			ui.input.press("Digit1")
			await A.frames(2)
			ui.input.press("Space")
		elif ui.is_open:
			await A._key("Escape")
		elif words.choosing:                     # at a fire: the last of what she may do is to get up
			ui.input.press("Digit%d" % words.cur.choices.size())
		elif R.game_time() - t0 > 6.0:
			R.inp.sim_move(0.0, -1.0)
			R.inp.sim_tap("jump")
			await A.frames(6)
			R.inp.sim_move(0.0, 0.0)
			if R.game_time() - t0 > 12.0:
				R.inp.sim_tap("interact")
				await A.frames(4)
				R.inp.sim_tap("broom")
		await A.frames(8)
	R.inp.sim_release_all()
	if g.mode != "play" or P.dead or not P.control or ui.is_open or R.t.paused:
		say("%s: the game is not hers again after 45 s: mode %s, control %s, state %s, page %s, paused %s, words %s" % [name, g.mode, P.control, P.state, ui.is_open,
			R.t.paused, R.S.dialogue.cur.id if R.S.dialogue.active else "-"])
		await A._sane(name, "out")
	for id in B.runs.keys():
		B.leave(id)
	if P.on_broom:
		P.dismount_broom("ground")
	await A.frames(4)
