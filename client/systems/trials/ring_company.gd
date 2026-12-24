extends RefCounted
## ring_company — who else is on a ring course (rings.gd), once it has been flown for a medal (data/ring_variants.json):
##   the ghost   her own best run flies again beside her, a pale shape on a pale broom. A run is kept as at most TRACE points.
##   by night    the last ring lights up of its own accord, blue; through it the course goes backwards ("<id>:night", the times × slack).
##   the rival   by day a letter carrier waits by the first ring. Spoken to, she flies along on the next run at a speed of her own
##               ("<id>:rival"); whoever is through the last ring first has won.
## The variants are paid as day work (systems/byways/jobs.gd): 40 the first time, 10 after that, 60 a game day with the boards' jobs.

const Rider := preload("res://systems/byways/rider.gd")
const Race := preload("res://systems/byways/objectives/race.gd")
const TRACE := 120
const STEP := 0.5              # s between two points of a trace (doubled as often as it takes)
const SEE := 150.0             # m: the rival is there when she is this near
const BESIDE := Vector3(3.2, 0.4, 0.0)   # where the rival waits, in the first ring's frame
const HEAD := 3.0              # s of start she gives
const HOME := 24.0             # m/s: on her way back to her place, or off for the night
const AHEAD := 14              # so many steps of 2 m along her line the rival looks for hills, rocks and roofs
const OVER := 3.0              # m she keeps above them
const HOP := 15.0              # m/s: no faster up or down than this

var R                          # rings.gd
var d: Dictionary
var asked := ""                # the course the letter carrier will fly along on
var dark := false
var ahead := false             # the rival is home before her
var _ghost
var _rival
var _course := ""              # whose first ring the rival waits at
var _way: Curve3D
var _s := 0.0
var _lift := 0.0               # m the rival flies above her line just now
var _seen := 0.0               # m of her line she has looked at
var _need := PackedFloat32Array()        # m she has to be above it, each 2 m from just behind her to there
var _trace: Array = []         # [Vector3] of this run
var _dt := STEP
var _at := 0.0
var _old: Array = []           # the best run, as it was saved
var _old_dt := STEP
var _t := 0.0
var _off := false              # her day is over
var _hot
var _moon: ShaderMaterial


func _init(rings) -> void:
	R = rings
	d = G.data("ring_variants", {})
	if d.is_empty():
		return
	_moon = TrialSculpt.glow_material(Color(str(d.night.moon)), 1.0, {"additive": true, "vertex_color": true})
	var I = G.sys("interact")
	if I:
		_hot = I.add({"get_pos": func(_o): return _rival.global_position if _rival and R.run == null and asked == "" else null, "radius": 4.5, "priority": 3, "broom": true,
			"enabled": func(): return G.mode == "play", "prompt": func(): return G.t("byways.rings.ask"), "on_interact": _ask})


static func _hour() -> float:
	var B = G.sys("byways")
	return B.hour() if B else 12.0


static func _within(h: float, span: Array) -> bool:
	return (h >= float(span[0]) and h < float(span[1])) if float(span[0]) <= float(span[1]) else (h >= float(span[0]) or h < float(span[1]))


## Has she a medal on this course by day?
func _known(c: Dictionary) -> bool:
	var r = R.rec(str(c.def.id))
	return r != null and int(r.get("medal", 3)) < 3


## Does the last ring hang there lit?
func lit(c: Dictionary) -> bool:
	return dark and _known(c)


func slack(kind: String) -> float:
	return float(d.night.slack) if kind == "night" else 1.0


func tint(rec: Dictionary, on: bool) -> void:
	if rec.glow and _moon:
		rec.glow.material_override = _moon if on else R._glow_material()


func _ask() -> void:
	asked = _course
	R.T.toast(G.t("byways.rings.asked"), {"icon": "flag", "dur": 5.0})
	R.T.sfx("bell_small", {"vol": 0.7})


# ---- a run -----------------------------------------------------------------------------------------------------------

func begin(run: Dictionary) -> void:
	if d.is_empty():
		return
	_trace.clear()
	_dt = STEP
	_at = 0.0
	ahead = false
	if run.kind == "night":
		for r in run.seq:
			tint(r, true)
	if run.kind == "rival":
		_set_off(run.seq.map(func(r): return r.pos))
	elif _rival:
		_part()
	var old = R.rec(run.key)
	if run.kind != "rival" and old and old.get("trace") is Array and old.trace.size() >= 6 and str(G.quality.get("name", "high")) != "mobile":
		_old = old.trace
		_old_dt = float(old.get("dt", STEP))
		var P = G.sys("player")
		var o: Dictionary = P.wardrobe.by_id(P.outfit) if P and P.wardrobe else {}
		if not o.is_empty():
			_ghost = Rider.make({"asset": o.asset, "file": o.file, "pale": "#d4e4ff"})
			R._root.add_child(_ghost)
			_ghost.global_position = _point(0.0)


## The point of the saved run after t seconds.
func _point(t: float) -> Vector3:
	var n := _old.size() / 3
	var f := clampf(t / _old_dt, 0.0, n - 1.0)
	var i := mini(int(f), n - 1)
	var j := mini(i + 1, n - 1)
	var a := Vector3(_old[i * 3], _old[i * 3 + 1], _old[i * 3 + 2])
	return a.lerp(Vector3(_old[j * 3], _old[j * 3 + 1], _old[j * 3 + 2]), f - i)


func fly(run: Dictionary, p: Vector3, dt: float) -> void:
	if d.is_empty():
		return
	if run.t >= _at:
		_at += _dt
		_trace.append(p)
		if _trace.size() >= TRACE * 2:
			for i in range(_trace.size() / 2):
				_trace[i] = _trace[i * 2]
			_trace.resize(_trace.size() / 2)
			_dt *= 2.0
			_at = _trace.size() * _dt
	if _ghost:
		var a := _point(run.t)
		_ghost.fly(a, (_point(run.t + 0.25) - a) / 0.25, dt)
		_ghost.visible = a.distance_to(p) > 1.6      # never in her own face
	if run.kind == "rival" and _rival and run.t > HEAD:
		var all := _way.get_baked_length()
		if _s < all:
			_s = minf(all, _s + float(d.rival.speed[str(run.c.def.id)]) * dt)
			var to := _way.sample_baked(_s, true) + Vector3(0, _hop(dt) + 0.5 * sin(run.t * 2.6), 0)
			_rival.fly(to, (to - _rival.global_position) / maxf(dt, 1e-4), dt)
			if _s >= all:
				ahead = true
				R.T.toast(G.t("byways.rings.first"), {"icon": "flag", "dur": 3.0})
		else:
			_rival.wait(_rival.global_position, p, dt)


func _set_off(pts: Array) -> void:
	_way = Race.course(pts)
	_s = 0.0
	_lift = 0.0
	_seen = 0.0
	_need.clear()


## The line from ring to ring runs through a hill here and there: how much higher the rival has to fly just now. She sees
## what stands on it before she is there and stays up until she is past it.
func _hop(dt: float) -> float:
	while _seen < _s + AHEAD * 2.0:
		var to := _way.sample_baked(minf(_seen, _way.get_baked_length()), true)
		var on := _way.sample_baked(minf(maxf(0.0, _seen - 2.0), _way.get_baked_length()), true)
		var post: Dictionary = G.sys("player").ray(on, to) if G.sys("player") else {}     # slimmer than her step
		_need.append(maxf(_rise(to), 0.0 if post.is_empty() else _rise(post.position + 0.1 * on.direction_to(to))))
		_seen += 2.0
		if _need.size() > AHEAD + 2:
			_need.remove_at(0)
	var high := 0.0
	for m in _need:
		high = maxf(high, m)
	_lift = move_toward(_lift, lerpf(_lift, high, 1.0 - exp(-dt * 4.0)), HOP * dt)
	return _lift


func _rise(q: Vector3) -> float:
	var W = G.sys("world")
	var P = G.sys("player")
	var top: float = W.height_at(q.x, q.z) if W else -INF
	var hit: Dictionary = P.ray(q + Vector3(0, 40, 0), q - Vector3(0, OVER, 0)) if P else {}
	if not hit.is_empty():
		top = maxf(top, hit.position.y)
	return maxf(0.0, top + OVER - q.y)


## The run is over: what of it is kept when it was the best so far.
func trace() -> Dictionary:
	while _trace.size() > TRACE:
		var half: Array = []
		for i in range(0, _trace.size(), 2):
			half.append(_trace[i])
		_trace = half
		_dt *= 2.0
	var flat: Array = []
	for p: Vector3 in _trace:
		flat.append_array([snappedf(p.x, 0.1), snappedf(p.y, 0.1), snappedf(p.z, 0.1)])
	return {"trace": flat, "dt": _dt}


func end(run: Dictionary) -> void:
	if _ghost:
		_ghost.queue_free()
		_ghost = null
	if run.kind == "night":
		for r in run.seq:
			tint(r, false)
		_beckon()
	if run.kind == "rival":
		asked = ""
		_t = 6.0            # she stays where she came in for a moment


# ---- between runs ----------------------------------------------------------------------------------------------------

func update(dt: float, p: Vector3) -> void:
	if d.is_empty():
		return
	if _rival and R.run == null:
		_rest(dt, p)
	_t -= dt
	if _t > 0.0 or R.run != null:
		return
	_t = 1.0
	var h := _hour()
	var now := _within(h, d.night.hour)
	if now != dark:
		dark = now
		_beckon()
		R.idle()
	var day := _within(h, d.rival.hour)
	if _rival:
		_off = not day
		if _rival.global_position.distance_to(p) > SEE and (_off or (R.course(_course).rings[0].pos as Vector3).distance_to(p) > SEE * 1.3):
			_part()
		return
	if not day:
		return
	for c in R.courses:
		if _known(c) and (c.rings[0].pos as Vector3).distance_to(p) < SEE:
			_course = str(c.def.id)
			asked = ""
			_off = false
			_rival = Rider.make(d.rival.rider)
			R._root.add_child(_rival)
			_rival.global_position = _place(c)
			return


## At night the ring from which a course she knows is flown backwards is blue.
func _beckon() -> void:
	for c in R.courses:
		tint(c.rings.back(), lit(c))


## Between two runs: she hovers in her place, flies back to it from where the course ended, or away over the land when her
## day is over. She is gone once she is too far off to be seen.
func _rest(dt: float, p: Vector3) -> void:
	var at: Vector3 = _rival.global_position
	var home := _place(R.course(_course))
	if _off:
		home = at + Vector3(at.x - p.x, 0.0, at.z - p.z).normalized() * 60.0 + Vector3(0, 24, 0)
	var gap := at.distance_to(home)
	if gap < 5.0:
		_rival.wait(at.lerp(home, minf(1.0, dt * 2.0)), p, dt)
		return
	if _t > 3.0 and not _off:              # a word with the one who has just come in
		_rival.wait(at, p, dt)
		return
	var v := (home - at) / gap * minf(HOME, gap * 1.2)
	var to := at + v * dt
	var W = G.sys("world")
	if W and gap > 30.0:
		to.y = maxf(to.y, lerpf(at.y, W.height_at(to.x, to.z) + 14.0, minf(1.0, dt * 2.0)))
	_rival.fly(to, v, dt)


func _place(c: Dictionary) -> Vector3:
	return c.rings[0].node.global_transform * BESIDE


func _part() -> void:
	if _rival:
		_rival.queue_free()
	_rival = null
	asked = ""


func reset() -> void:
	_part()
	if _ghost:
		_ghost.queue_free()
		_ghost = null
	dark = false
	_t = 0.0
