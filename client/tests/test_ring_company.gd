extends RefCounted
## ring_company — what a ring course has for someone who holds a medal on it (systems/trials/ring_company.gd):
##   before    without a medal nothing of it shows: no blue ring, no letter carrier, no ghost
##   ghost     the best run is kept as a short trace and flies again on the next one; a slower run does not replace it
##   night     the last ring lights up, the course goes backwards from it, its record and its times are its own
##   rival     she waits by day, is asked, flies the whole course; first and second are told apart; no pay beyond the day's purse
##   way       on all three courses the letter carrier keeps above the land and still goes through the rings
## The rings are crossed by moving her through them, as tests/test_trials.gd does.

const COURSE := "rc_heart"

var t
var g
var T
var R
var P
var B
var sv
var ends: Array = []
var paid := 0                  # stardust for the last flight


func run(t_) -> void:
	t = t_
	await t.boot()
	g = t.root.get_node("G")
	T = g.sys("trials")
	P = g.sys("player")
	B = g.sys("byways")
	sv = g.sys("save")
	R = T.rings
	g.on("race:finish", func(ev): ends.append(ev))
	var kept: Dictionary = sv.state.duplicate(true)
	var pos: Vector3 = P.pos
	var off: bool = sv.disabled
	sv.disabled = true
	sv.started = true
	g.mode = "play"
	g.params["trials"] = true
	g.params["god"] = true
	sv.state["abilities"]["broom"] = true
	sv.state["byways"] = {}
	sv.state.wilds["rings"] = {}
	B.start()
	T.start()
	await _before()
	await _ghost()
	await _night()
	await _rival()
	_way()
	await _course_clear()
	if P.on_broom:
		P.dismount_broom()
	sv.state = kept
	sv.disabled = off
	B.start()
	T.start()
	P.teleport(pos)
	g.params.erase("trials")
	g.params.erase("god")


func _ticks(n: int) -> void:
	for i in n:
		await t.process_frame


func _hour(h: float) -> void:
	B._run_day(true)
	B._set_offset(float(sv.flags().get("journey_sun_offset", 0.0)) + fposmod(h - B.hour(), 24.0) * 60.0)
	R.company._t = 0.0
	await _ticks(4)


func _to(p: Vector3) -> void:
	P.teleport(p, false)
	P.vel = Vector3.ZERO
	await _ticks(2)


func _through(r: Dictionary, dir := 1.0) -> void:
	await _to(r.pos - r.normal * 2.5 * dir)
	await _to(r.pos + r.normal * 2.5 * dir)


## To the ring a run begins with, on the broom, the pause after the last run gone by.
func _line_up(r: Dictionary, dir := 1.0) -> void:
	if R.run != null:
		R.finish(false, "far")
	await _to(r.pos - r.normal * 9.0 * dir)
	if not P.on_broom:
		P.mount_broom()
		await _ticks(3)
	R._last_end = R.time - 4.0


func _fly(rings: Array, dir := 1.0, secs := 0.0) -> Dictionary:
	var n := ends.size()
	for i in rings.size():
		var last: bool = i == rings.size() - 1
		if last and secs > 0.0:
			R.run.t = secs
		var dust: int = sv.item_count("stardust")
		await _through(rings[i], dir)
		paid = sv.item_count("stardust") - dust if last else 0
	return ends.back() if ends.size() > n else {}


func _before() -> void:
	var c: Dictionary = R.course(COURSE)
	await _line_up(c.rings[0])
	await _hour(22.0)
	t.ok(not c.rings.back().node.visible, "no medal yet: the last ring stays dark at night")
	await _hour(10.0)
	t.ok(R.company._rival == null, "… and nobody waits by the first one")
	var gold := float(c.def.medals[0])
	var end := await _fly(c.rings, 1.0, gold - 2.0)
	t.eq(str(end.get("kind", "?")), "", "the first run is a plain one")
	var row: Dictionary = sv.state.wilds.rings[COURSE]
	t.ok(int(row.medal) == 0 and row.get("trace", []).size() >= 3 and row.trace.size() <= 360 and row.trace.size() % 3 == 0, "a medal, and the way she flew is kept (%d numbers)" % row.get("trace", []).size())
	t.ok(R.company._ghost == null, "the ghost is not there between runs")


func _ghost() -> void:
	var c: Dictionary = R.course(COURSE)
	var kept: Array = sv.state.wilds.rings[COURSE].trace.duplicate()
	await _line_up(c.rings[0])
	await _through(c.rings[0])
	t.ok(R.company._ghost != null, "the second time her best run flies with her")
	if R.company._ghost:
		var a: Vector3 = R.company._ghost.global_position
		R.run.t += 4.0 * float(sv.state.wilds.rings[COURSE].get("dt", 0.5))
		await _ticks(4)
		t.ok(R.company._ghost.global_position.distance_to(a) > 0.5, "… along the way she took (%.1f m on)" % R.company._ghost.global_position.distance_to(a))
	var end := await _fly(c.rings.slice(1), 1.0, float(c.def.medals[1]) - 0.5)
	t.eq(str(end.get("medal")), "silver", "a slower run")
	t.eq(sv.state.wilds.rings[COURSE].get("trace"), kept, "… does not replace it")
	t.ok(R.company._ghost == null, "gone when the run is over")


func _night() -> void:
	var c: Dictionary = R.course(COURSE)
	var last: Dictionary = c.rings.back()
	await _line_up(last, -1.0)
	await _hour(22.0)
	t.ok(last.node.visible and last.glow.material_override == R.company._moon, "at night the last ring is lit, in another colour")
	t.ok(not c.rings[1].node.visible, "… the ones between are not")
	var back: Array = c.rings.duplicate()
	back.reverse()
	var slow := await _fly(back, -1.0, float(c.def.medals[2]) * 1.12 + 4.0)
	t.ok(str(slow.get("kind")) == "night" and slow.get("medal") == null, "too slow for a medal by night")
	t.eq(paid, 10, "… that is ten, the forty wait")
	t.ok(last.glow.material_override == R.company._moon, "the last ring is blue again at once: she may turn round and try it once more")
	await _line_up(last, -1.0)
	await _hour(22.2)
	var end := await _fly(back, -1.0, float(c.def.medals[0]) * 1.12 - 1.0)
	t.eq(str(end.get("kind", "?")), "night", "through it the course goes backwards")
	t.eq(str(end.get("medal")), "gold", "its times are a little longer")
	t.ok(sv.state.wilds.rings.has(COURSE + ":night") and int(sv.state.wilds.rings[COURSE].medal) == 0, "it has a record of its own")
	t.eq(paid, 40, "paid as a piece of day work")
	B.jobs.purse()["dust"] = 0
	await _line_up(last, -1.0)
	await _hour(22.5)
	await _fly(back, -1.0, 60.0)
	t.eq(paid, 10, "the second time it is ten")
	await _hour(12.0)
	t.ok(not last.node.visible, "by day it hangs dark again")


func _rival() -> void:
	var c: Dictionary = R.course(COURSE)
	var K = R.company
	await _line_up(c.rings[0])
	await _hour(9.0)
	t.ok(K._rival != null, "a letter carrier waits by the first ring")
	if K._rival == null:
		return
	t.ok(K._rival.global_position.distance_to(c.rings[0].pos) < 6.0, "… beside it")
	var end := await _fly(c.rings)
	t.eq(str(end.get("kind", "?")), "", "she flies nowhere unasked")
	await _line_up(c.rings[0])
	await _hour(9.5)
	K._ask()
	t.eq(K.asked, COURSE, "asked, she comes along")
	await _through(c.rings[0])
	t.eq(str(R.run.kind) if R.run else "-", "rival", "this run is a race")
	var end2 := await _fly(c.rings.slice(1))
	t.ok(str(end2.get("medal")) == "gold", "home before her is first")
	var home := P.pos as Vector3
	await _line_up(c.rings[0])
	await _hour(10.0)
	t.ok(K._rival != null and K.asked == "", "she is back, and has to be asked again")
	K._ask()
	await _through(c.rings[0])
	R.run.t = 10.0
	K._s = K._way.get_baked_length() - 0.5
	await _ticks(20)
	t.ok(K.ahead and K._rival.global_position.distance_to(c.rings.back().pos) < 8.0, "left alone she flies the course to its end (%.1f m off)" % K._rival.global_position.distance_to(c.rings.back().pos))
	var end3 := await _fly(c.rings.slice(1))
	t.ok(str(end3.get("kind")) == "rival" and end3.get("medal") == null, "home after her is second")
	t.ok(int(sv.state.wilds.rings[COURSE + ":rival"].medal) == 0, "… the first win stays in the book")
	t.ok(home.is_finite() and int(B.jobs.purse().dust) <= 60, "all of it within the day's sixty")
	var rows: Array = R.journal().filter(func(r): return str(r.id).contains(":"))
	t.eq(rows.size(), 2, "the journal has a row for each")
	t.eq(rows[0].medals, c.def.medals.map(func(x): return snappedf(x * 1.12, 0.1)), "… by night with its own times")
	t.ok(rows[1].medals.is_empty() and str(rows[1].word) != "", "… a race has a first and a second, no medals")
	await _to(c.rings[3].pos)
	await _ticks(260)
	var gap: float = K._rival.global_position.distance_to(K._place(c)) if K._rival else -1.0
	t.ok(gap > 8.0, "she is on her way home …")
	await _ticks(60)
	t.ok(K._rival != null and K._rival.global_position.distance_to(K._place(c)) < gap - 10.0, "… by air, not in a blink")


## Her line from ring to ring, with what she rises over the hills in between.
func _way() -> void:
	var K = R.company
	var W = g.sys("world")
	for c in R.courses:
		K._set_off(c.rings.map(func(r): return r.pos))
		var low := INF
		var off := 0.0
		while K._s < K._way.get_baked_length():
			var on: Vector3 = K._way.sample_baked(K._s, true)
			var up: float = K._hop(1.0 / 30.0)
			low = minf(low, on.y + up - maxf(W.height_at(on.x, on.z), W.water_level_at(on.x, on.z)))
			if c.rings.any(func(r): return (r.pos as Vector3).distance_to(on) < 1.0):
				off = maxf(off, up)
			K._s += float(K.d.rival.speed[str(c.def.id)]) / 30.0
		t.ok(low > 1.2, "%s: the letter carrier flies over the hills (%.1f m above them at the least)" % [c.def.id, low])
		t.ok(off < float(c.def.radius), "%s: … and through the rings (%.1f m off)" % [c.def.id, off])


## Nothing of it is left when she goes away.
func _course_clear() -> void:
	await _to(R.course(COURSE).rings[0].pos + Vector3(600, 80, 0))
	R.company._t = 0.0
	await _ticks(6)
	t.ok(R.company._rival == null and R.company._ghost == null and R.run == null, "nobody waits where she is not")
