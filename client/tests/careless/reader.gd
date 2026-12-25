extends "res://tests/byways/play.gd"
## reader — a byway played by somebody who does not attend (tests/test_careless.gd): in the middle of every objective she does
## something else first (tests/careless/acts.gd, one after the other out of `todo`), then the hands of tests/byways/play.gd go on.
## Whatever is still open after that many tries is a fault, and is settled by hand so that the rest of the quest is played too.

const Acts := preload("res://tests/careless/acts.gd")
const SHORT := ["talk", "visit", "scene", "trade", "put", "cast", "combo", "meet", "deduce"]     # over in a moment: she must be quick

const LONG := 240.0            # s of the game at one node: the hands get no further

var A
var todo: Array = []
var mirror := false            # she comes from the other side
var rush := false              # the first answer to everything
var stuck: Array = []
var _id := ""
var _key := ""
var _left: Array = []
var _next := 0.0
var _busy := false


func _init(tt) -> void:
	super(tt)
	R = Acts.Hands.new(tt)
	R.hook = _hook
	A = Acts.new(R)


func play(id: String, how := {}) -> Dictionary:
	_id = id
	_key = ""
	var got: Dictionary = await super(id, how)
	_id = ""
	A.drop_extra()
	return got


func choice(script: String, texts: Array) -> int:
	return 1 if rush and not plan.has("paper") else super(script, texts)


func go(p: Vector3, o := {}) -> void:
	if mirror and not o.get("snap", false) and p.is_finite() and flat(p) > NEAR:
		var u := Vector3(p.x - P.pos.x, 0, p.z - P.pos.z).normalized()
		var q := p + u * NEAR * 1.4
		P.teleport(Vector3(q.x, maxf(p.y, W.height_at(q.x, q.z)) + 0.3, q.z), not P.on_broom)
		await R.f(2)
	await super(p, o)


func node(r) -> bool:
	var n: String = r.node
	var id: String = r.id
	out.nodes.append(n)
	if out.nodes.count(n) > 3:
		_say("%s goes in a circle: %s" % [id, ", ".join(out.nodes)])
		B.leave(id)
		return false
	var t0: float = R.game_time()
	for k in 3 + todo.size():
		r = B.runs.get(id)
		if r == null or r.node != n or R.game_time() - t0 > LONG:
			break
		if r.waiting != "":
			await sit_out(r)
			continue
		var rows: Array = r.objs.filter(func(o): return not o.over)
		if r.def.has("any"):
			var want := str(plan.get("way", {}).get(n, ""))
			rows = rows.filter(func(o): return want == "" or str(o.d.get("as", "")) == want).slice(0, 1)
		for o in rows:
			if r.closed or r.node != n or B.runs.get(id) != r or not r.objs.has(o):
				break
			say("  %s %s" % [o.d.k, o.d.get("as", "")])
			await call("_k_" + str(o.d.k), r, o, str(plan.get("how", {}).get(str(o.d.get("as", n)), "")))
			inp.sim_release_all()
			look_free()
		await read(func(): return B.runs.get(id) != r or r.node != n, 6.0)
	r = B.runs.get(id)
	if r and r.node == n:
		var open: Array = r.objs.filter(func(o): return not o.over)
		_say("%s/%s cannot be finished after %s: %s, waits for '%s', she at %s %s, seen: %s" % [id, n, todo, open.map(func(o): return "%s %s %s" % [o.d.k, o.progress(), JSON.stringify(o.st)]),
			r.waiting, P.pos.snapped(Vector3.ONE * 0.1), P.state, R.soft.slice(-3)])
		if r.waiting != "":
			r.waiting = ""
			r._begin(false)
		for o in r.objs.duplicate():
			if B.runs.get(id) == r and not r.closed and r.node == n:
				r.settle(o)
		await read(func(): return B._queue.is_empty() and not talking(), 20.0)
	if trace:
		print("    %s/%s %.0f s" % [id, n, R.game_time() - t0])
	return true


func _say(what: String) -> void:
	stuck.append(what)
	print("  CARELESS " + what)


## Between two frames of whatever the hands do: is she in the middle of it, and has something else come to her mind?
func _hook() -> void:
	if not _busy and _id != "" and g.mode == "talk" and not A.cuts.is_empty():
		_busy = true
		await A.inside(_id)
		_busy = false
		return
	if _busy or todo.is_empty() or _id == "" or g.mode != "play" or P.dead:
		return
	var r = B.runs.get(_id)
	if r == null or r.closed or r.waiting != "":
		return
	var o = r.current()
	if o == null:
		return
	var key := "%s/%s/%d" % [_id, r.node, o.index]
	if key != _key:
		_key = key
		_left = todo.duplicate()
		_next = R.game_time() + (0.1 if SHORT.has(str(o.d.k)) else 1.5)
	if _left.is_empty() or R.game_time() < _next or r.distance(P.pos) > 30.0 and R.game_time() < _next + 5.0:
		return
	_busy = true
	var a: String = _left[0]
	var at: Array = r.targets()
	if await A.act(a, key + " " + str(o.d.k), _id, at[0] if at.size() and Places.flat(at[0], P.pos) < 14.0 else Vector3.INF):
		_left.pop_front()
	elif R.game_time() > _next + 20.0:
		_left.pop_front()             # bent over it all the time
	_busy = false
	_next = maxf(_next, R.game_time() + 0.6)
