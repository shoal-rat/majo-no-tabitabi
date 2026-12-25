extends RefCounted
## kit_route — one client story step (`c_…`) played with real inputs, for the chapter route tests (EXPANSION §3 K0).
## Drives the story kit's ten kinds (systems/story/kit/kinds.gd: cast_at, combo, carry_to, tie, rewind, choose, lead,
## follow_trail, listen, deduce) and the layer's own (talk, object, reach, visit, flag) through tests/story/route.gd:
## her feet or broom (R.go), interact and the dialogue keys, the element keys and her cast, the star thread (the craft's
## own grab / release: headless frames can run between physics ticks, where a held key stays consumed), the back-light.
## It plays a step right the first time (a precise prop's gust from the distance its model calls good); the tests that
## want misses and fail-forward drive those themselves (tests/test_story_kit.gd). A calendar card is put away.
## Not a test file (the runner loads tests/test_*.gd only).
##
##   const KitRoute = preload("res://tests/story/kit_route.gd")
##   if id.begins_with("c_ep1_"): await KitRoute.step(R, id)
##
## A board page a chapter's beat opens itself (kit.board.open in a scene): `await KitRoute.board(R)` → solved.
##
## step_def: the tracked step's id, or its Dictionary. opts.pick: a choose step's choice, 1-based (default the step's
## `route_pick`, else 1). Returns once the step moved on, or after its kind's time limit (the route's R.stuck(id) then
## fails it).

const Book = preload("res://systems/spells/book.gd")

const CAST_D := 6.0        # m from a plain cast target
const TRIES := 3           # thread and back-light attempts


static func step(R, step_def, opts := {}) -> void:
	var st = R.S.current() if step_def is String else step_def
	if not (st is Dictionary) or (step_def is String and str(st.get("id", "")) != step_def):
		R.ok(false, "kit_route: %s is not the tracked step (now %s)" % [str(step_def), R.step()])
		return
	var id := str(st.id)
	var kind := str(st.get("kind", "object"))
	await _card(R, st)
	await R.until(func(): return not R.S.busy, 10.0)
	await R.f(4)   # the kit stages the step's props on its next tick
	match kind:
		"talk", "object":
			await R.talk(id)
			return   # R.talk reads it through and checks the step moved on
		"choose":
			await _choose(R, st, int(opts.get("pick", st.get("route_pick", 1))))
		"cast_at":
			await _cast_at(R, st)
		"combo":
			await _combo(R, st)
		"carry_to":
			await _carry_to(R, st)
		"tie":
			await _tie(R, st)
		"rewind":
			await _rewind(R, st)
		"follow_trail":
			await _follow(R, st)
		"lead":
			await _lead(R, st)
		"listen":
			await _listen(R, st)
		"deduce":
			await _deduce(R, st)
		"reach", "visit", "flag":
			await _travel(R, st)
		_:
			R.ok(false, "kit_route: %s has no driver for kind %s" % [id, kind])
			return
	await _through(R, id, 30.0)
	R.ok(R.step() != id, "%s (%s): driven through, the step moved on (now %s)" % [id, kind, R.step()])


# ---- helpers ---------------------------------------------------------------------------------------------------------

static func _kit(R):
	return R.S.layer.kit if R.S.layer else null


static func _v(R) -> Dictionary:
	var v = R.S.vars()
	return v if v is Dictionary else {}


static func _ground(R, p: Vector3) -> Vector3:
	return Vector3(p.x, R.S.ground(p.x, p.z, p.y + 6.0) + 0.03, p.z)


## A spot `d` m from `at` on her side of it (flat), on the ground.
static func _beside(R, at: Vector3, d: float) -> Vector3:
	var u := Vector3(R.P.pos.x - at.x, 0.0, R.P.pos.z - at.z)
	u = u.normalized() if u.length() > 1.0 else Vector3(0, 0, 1)
	return _ground(R, at + u * d)


static func _talking(R) -> bool:
	return R.g.mode == "talk" or (R.S.dialogue != null and R.S.dialogue.active)


## Read lines (Space; at a choice the digit `pick`) until cond() or ~`sec` s of frames (a line up may stop the game
## clock, so frames are counted, 3 a press); keys only while a line is up.
static func _read(R, cond: Callable, sec: float, pick := 0) -> void:
	var d = R.ui.scr("dialogue")
	for k in int(sec * 20.0):
		if cond.call():
			break
		if _talking(R):
			if pick > 0 and d and d.get("choosing"):
				R.ui.input.press("Digit%d" % pick)
			else:
				R.ui.input.press("Space")
		await R.f(3)


## The step is done once its lines are read: read them, and stop when the step moved on.
static func _through(R, id: String, sec: float) -> void:
	await _read(R, func(): return R.step() != id, sec)


## A calendar card (K7) on its way or up: wait for it and put it away (Enter, after the card's own short guard).
static func _card(R, st: Dictionary) -> void:
	var K = _kit(R)
	var T = K.get("time") if K else null
	if T == null or not (st.get("card") is Dictionary or T.showing):
		return
	var cal = func(): return R.ui.screens.get("calendar") if R.ui.get("screens") is Dictionary else null
	if not await R.until(func(): return cal.call() != null and cal.call().is_open, 25.0 if T.showing else 3.0):
		return
	await R.wait(1.0)
	R.ui.input.press("Enter")
	await R.until(func(): return not cal.call().is_open, 5.0)


static func _mana(R, need: float) -> void:
	await R.until(func(): return R.P.mana >= minf(need, R.P.max_mana), 30.0)


# ---- combo -----------------------------------------------------------------------------------------------------------

## The first of the two elements onto the spot, then the other while the first still lies there.
static func _combo(R, st: Dictionary) -> void:
	var id := str(st.id)
	var at: Vector3 = _ground(R, R.S.target(st))
	await R.dismount()
	await R.go(_beside(R, at, 5.0), {"walk": true, "r": 1.0})
	for k in TRIES:
		for el in st.element:
			if R.step() != id:
				return
			await _mana(R, 30.0)
			await _cast(R, str(el), at + Vector3(0, 0.1, 0))
			await R.wait(1.2)
		await R.until(func(): return R.step() != id, 3.0)


# ---- choose ----------------------------------------------------------------------------------------------------------

static func _choose(R, st: Dictionary, pick: int) -> void:
	var id := str(st.id)
	var p: Vector3 = R.S.target(st)
	await R.dismount()
	await R.go(p + Vector3(0.0, 0.0, 1.6), {"walk": true, "r": 1.2, "done": R._story_offered})
	var I = R.g.sys("interact")
	if not await R.until(func(): return I.current != null, 4.0):
		await R.place(p + Vector3(0.6, 0.0, 0.6))
	R.ok(await R.until(func(): return I.current != null, 2.0), "%s: interact offered at %s" % [id, p])
	R.inp.sim_tap("interact")
	await R.f(4)
	await _read(R, func(): return R.step() != id, 60.0, maxi(1, pick))


# ---- cast_at (K1; a precise prop: K2) ---------------------------------------------------------------------------------

static func _element(st: Dictionary) -> String:
	var e = st.get("element")
	if e is Array and e.size():
		return str(e[0])
	return str(e) if e is String and e != "" else "wind"


## Her element selected (its number key), its cooldown over, a little mana; aim at `at` and cast.
static func _cast(R, el: String, at: Vector3) -> void:
	var sp = R.g.sys("spells")
	var k := Book.ELEMENT_ORDER.find(el)
	if sp and str(sp.get("selected")) != el and k >= 0:
		R.inp.sim_tap("el%d" % (k + 1))
		await R.f(3)
	if sp:
		await R.until(func(): return sp.cooldown(el, "small") <= 0.0, 5.0)
	await _mana(R, 25.0)
	await R.aim_at(at)
	R.inp.sim_tap("cast")
	await R.f(6)


## A precise prop: the distance whose wind gust its model calls good (want rattled) or hard (want toppled).
static func _gust_d(pr, want: String) -> float:
	var ok_d: Array = []
	var aim := "hard" if want == "toppled" else "good"
	var cm: Dictionary = pr.get_script().get_script_constant_map()
	var push := float(cm.get("WIND_PUSH", 19.0))
	var reach := float(cm.get("WIND_R", 14.0))
	var d := 2.0
	while d <= reach - 0.5:
		if pr.verdict(push * (1.0 - d / reach)) == aim:
			ok_d.append(d)
		d += 0.5
	return float(ok_d[ok_d.size() / 2]) if ok_d.size() else CAST_D


static func _cast_at(R, st: Dictionary) -> void:
	var id := str(st.id)
	var K = _kit(R)
	var el := _element(st)
	var sp = R.g.sys("spells")
	R.ok(sp == null or sp.knows(el), "%s: she knows %s" % [id, el])
	var pid := str(st.get("prop", ""))
	var at: Vector3 = K.props.center(pid) if pid != "" else R.S.anchor(str(st.get("anchor", "")))
	var pr = K.props.precise(pid) if pid != "" and K.props.has_method("precise") else null
	var d := _gust_d(pr, str(st.get("want", "rattled"))) if pr != null and el == "wind" else CAST_D
	await R.dismount()
	await R.go(_beside(R, at, d), {"walk": true, "r": 0.8})
	for k in int(st.get("times", 1)) + 4:
		if R.step() != id:
			break
		if _talking(R):
			await _read(R, func(): return not _talking(R) or R.step() != id, 30.0)
			continue
		if pr != null:
			await R.until(func(): return pr.state == "still", 6.0)
		var h0 := int(_v(R).get("hits", 0))
		var m0 := int(_v(R).get("miss", 0))
		await _cast(R, el, at)
		await R.until(func(): return R.step() != id or _talking(R) or int(_v(R).get("hits", 0)) > h0 or int(_v(R).get("miss", 0)) > m0, 4.0)
	if R.cam:
		R.cam.release()


# ---- the star thread: carry_to, tie -----------------------------------------------------------------------------------

static func _grab(R, part) -> bool:
	var C = R.g.sys("craft")
	if C.mode == "hold":
		C.release(false)
	C.set_aim(part.global_position, part)
	await R.f(2)
	var ok: bool = is_instance_valid(part) and C.grab(part)
	await R.f(2)
	return ok and C.mode == "hold"


static func _let_go(R) -> void:
	R.g.sys("craft").release(true)
	await R.f(4)


## The thread holds the part its hold distance out along her aim: stand so `dest` is that far from her hand, aim
## there, then step by the error until the part hangs over dest.
static func _hold_at(R, dest: Vector3, tie_to = null) -> void:
	var C = R.g.sys("craft")
	var P = R.P
	var d: float = float(C._hold.get("dist", 4.0)) if C._hold is Dictionary else 4.0
	var hoff: Vector3 = C.hand() - P.pos
	var flat := Vector3(dest.x - P.pos.x, 0, dest.z - P.pos.z)
	var u := flat.normalized() if flat.length() > 0.1 else Vector3(0, 0, 1)
	var dy: float = (P.pos.y + hoff.y) - dest.y
	var h := sqrt(maxf(0.25, d * d - dy * dy))
	await R.place(_ground(R, dest - u * h - Vector3(hoff.x, 0, hoff.z)))
	C.set_aim(dest)
	if await _settle(R, C, tie_to, 40):
		return
	for k in 4:
		var b = C._hold.get("body") if C._hold is Dictionary else null
		if b == null or not is_instance_valid(b):
			return
		var err := Vector3(dest.x - b.global_position.x, 0, dest.z - b.global_position.z)
		if err.length() < 0.35:
			return
		await R.place(_ground(R, P.pos + err))
		C.set_aim(dest)
		if await _settle(R, C, tie_to, 30):
			return


## A knot can appear before both loose logs settle. Release on its visible cue:
## a fixed wait at 30 Hz lets the other log roll away before letting go.
static func _settle(R, C, tie_to, frames: int) -> bool:
	if tie_to == null:
		await R.f(frames)
		return false
	for i in frames:
		await R.f()
		for j in C._preview_n:
			if C._preview[j].b == tie_to:
				return true
	return false


static func _thread_ready(R, id: String) -> bool:
	var C = R.g.sys("craft")
	var ok: bool = C != null and C.has_method("grab") and (not C.has_method("knows") or C.knows("thread"))
	R.ok(ok, "%s: she has the star thread" % id)
	return ok


static func _carry_to(R, st: Dictionary) -> void:
	var id := str(st.id)
	var K = _kit(R)
	if not _thread_ready(R, id):
		return
	var dest: Vector3 = R.S.anchor(str(st.get("anchor", "")))
	await R.until(func(): return K.props.node(str(st.get("prop", ""))) != null, 3.0)
	await R.dismount()
	for k in TRIES:
		var part = K.props.node(str(st.get("prop", "")))
		if part == null or R.step() != id:
			break
		await R.go(_beside(R, part.global_position, 4.0), {"walk": true, "r": 0.8})
		if not await _grab(R, part):
			continue
		await _hold_at(R, dest + Vector3(0, 0.45, 0))
		await _let_go(R)
		if await R.until(func(): return R.step() != id or _talking(R), 6.0):
			break
	R.g.sys("craft").drop()


static func _tie(R, st: Dictionary) -> void:
	var id := str(st.id)
	var K = _kit(R)
	var ids: Array = st.get("props", [])
	if not _thread_ready(R, id) or ids.size() < 2:
		return
	await R.until(func(): return K.props.node(str(ids[0])) != null and K.props.node(str(ids[1])) != null, 3.0)
	await R.dismount()
	for k in TRIES:
		var a = K.props.node(str(ids[0]))
		var b = K.props.node(str(ids[1]))
		if a == null or b == null or R.step() != id:
			break
		await R.go(_beside(R, a.global_position, 3.0), {"walk": true, "r": 0.8})
		if not await _grab(R, a):
			continue
		await _hold_at(R, b.global_position + Vector3(0, 0.34, 0), b)
		await _let_go(R)
		if await R.until(func(): return R.step() != id or _talking(R), 4.0):
			break
	R.g.sys("craft").drop()


# ---- rewind (溯光) -----------------------------------------------------------------------------------------------------

static func _rewind(R, st: Dictionary) -> void:
	var id := str(st.id)
	var K = _kit(R)
	var C = R.g.sys("craft")
	var rw = C.get("rewind") if C else null
	R.ok(rw != null and (not C.has_method("knows") or C.knows("rewind")), "%s: she has the back-light" % id)
	if rw == null:
		return
	var pid := str(st.get("prop", ""))
	var at: Vector3 = K.props.pos(pid) if pid != "" else K._offer_pos(st)
	await R.dismount()
	await R.go(_beside(R, at, 6.0), {"walk": true, "r": 0.8})
	for k in TRIES:
		if R.step() != id:
			break
		await R.until(func(): return rw.run.is_empty(), 6.0)
		await _mana(R, R.P.max_mana * 0.5)
		rw.toggle(true)
		await R.f(2)
		if pid == "" and K.get("_offer") is Dictionary:
			at = Vector3(float(K._offer.x), float(K._offer.y), float(K._offer.z))   # a person moves
		rw.restore_at(at + Vector3(0, 0.2, 0))
		if await R.until(func(): return R.step() != id or _talking(R), 6.0):
			break
	rw.toggle(false)
	C.clear_aim()


# ---- follow_trail / lead (K1 points; with an npc: K4 companions) -------------------------------------------------------

static func _points(R, st: Dictionary) -> Array:
	var out: Array = []
	for p in st.get("points", []):
		var at: Vector3 = R.S.anchor(str(p.get("at", "")) if p is Dictionary else str(p))
		if p is Dictionary and p.has("y"):
			at.y += float(p.y)
		out.append(at)
	return out


static func _npc_pos(R, st: Dictionary):
	var n = st.get("npc")
	var nid := str(n[0]) if n is Array and n.size() else str(n if n != null else "")
	var C = R.g.sys("cast")
	return C.pos_of(nid) if nid != "" and C else null


static func _go_pt(R, st: Dictionary, p: Vector3) -> void:
	var air: bool = bool(st.get("broom", false))
	await R.go(p if air else _ground(R, p), {"air": air, "walk": not air, "r": minf(float(st.get("r", 3.0)) * 0.5, 2.0)})


static func _follow(R, st: Dictionary) -> void:
	var id := str(st.id)
	if _npc_pos(R, st) == null:
		# footprints: the points in order
		var pts := _points(R, st)
		for i in range(int(_v(R).get("next", 0)), pts.size()):
			if R.step() != id:
				break
			await _go_pt(R, st, pts[i])
			await R.until(func(): return int(_v(R).get("next", 0)) > i or R.step() != id or _talking(R), 3.0)
			if _talking(R):
				await _read(R, func(): return not _talking(R), 30.0)
		return
	# a guide (K4 leader): keep a little behind her, on her line, until the step is done
	var g0: float = R.game_time()
	var lim := float(st.get("wait", 20.0)) + 120.0
	while R.step() == id and R.game_time() - g0 < lim:
		if _talking(R):
			await _read(R, func(): return not _talking(R), 30.0)
			continue
		var lp = _npc_pos(R, st)
		if lp is Vector3:
			var back := Vector3(R.P.pos.x - lp.x, 0.0, R.P.pos.z - lp.z)
			back = back.normalized() if back.length() > 0.5 else Vector3(0, 0, 1)
			await _go_pt(R, st, lp + back * 2.0)
		await R.wait(0.4)


## She leads (K4 follower): the points in short hops, waiting for the companion to keep up.
static func _lead(R, st: Dictionary) -> void:
	var id := str(st.id)
	var pts := _points(R, st)
	var gap := float(st.get("gap", 2.5))
	var r := float(st.get("r", 3.0))
	var goals: Array = []
	for i in range(int(_v(R).get("next", 0)), pts.size()):
		goals.append([pts[i], i])
	var dest = R.S.anchor(str(st.get("anchor", ""))) if str(st.get("anchor", "")) != "" else null
	if dest is Vector3 and dest != Vector3.INF:
		goals.append([dest, -1])
	for gl in goals:
		var p: Vector3 = gl[0]
		var near := minf(r * 0.5, 2.0)
		for hop in 80:
			if R.step() != id or Vector2(R.P.pos.x - p.x, R.P.pos.z - p.z).length() < near:
				break
			var u := Vector3(p.x - R.P.pos.x, 0.0, p.z - R.P.pos.z)
			await _go_pt(R, st, _around(R, st, R.P.pos, R.P.pos + u.limit_length(3.0)))
			await R.until(func():
				var np = _npc_pos(R, st)
				return not (np is Vector3) or (np as Vector3).distance_to(R.P.pos) <= gap * 1.6, 4.0)
		if int(gl[1]) >= 0:
			await R.until(func(): return int(_v(R).get("next", 0)) > int(gl[1]) or R.step() != id, 4.0)
	await R.until(func(): return R.step() != id or _talking(R), 10.0)


## A hop for a lead step that keeps her own line (the follower's) clear of the step's bump points: a hop passing
## within bump_r + 2 m of one ends beside it instead; from beside it the next hop goes on round the ring toward the
## goal (at most a quarter turn: the chord stays > bump_r + 0.9 m off), so she rounds it and never stalls there.
static func _around(R, st: Dictionary, from: Vector3, to: Vector3) -> Vector3:
	var br := float(st.get("bump_r", 1.6)) + 2.0
	var f2 := Vector2(from.x, from.z)
	for b in st.get("bumps", []):
		var q = R.S.anchor(str(b)) if b is String else b
		if not (q is Vector3) or q == Vector3.INF:
			continue
		var q2 := Vector2(q.x, q.z)
		var seg := Vector2(to.x - from.x, to.z - from.z)
		# the closest point of the hop to q (a hop along the ring or away from it is clear: 5 cm of slack)
		var k := clampf((q2 - f2).dot(seg) / maxf(seg.length_squared(), 1e-4), 0.0, 1.0)
		if (f2 + seg * k).distance_to(q2) >= br - 0.05:
			continue
		var side := Vector2(-seg.y, seg.x).normalized()
		if side.dot(f2 - q2) < 0.0:
			side = -side
		var out := q2 + side * br
		if out.distance_to(f2) < 0.5:
			# already beside it: half way round toward the goal's side of the ring
			var g := (Vector2(to.x, to.z) - q2).normalized()
			if (side + g).length() < 0.1:
				return to
			out = q2 + (side + g).normalized() * br
		return Vector3(out.x, to.y, out.y)
	return to


# ---- listen ----------------------------------------------------------------------------------------------------------

static func _listen(R, st: Dictionary) -> void:
	var id := str(st.id)
	var K = _kit(R)
	var at: Vector3 = K._listen_pos(st)
	await R.dismount()
	await R.go(_beside(R, at, minf(float(st.get("r", 7.0)) * 0.5, 4.0)), {"walk": true, "r": 0.8})
	var L = R.S.dialogue.lines(str(st.get("dlg", id))) if R.S.dialogue else null
	var n: int = L.size() if L is Array else 4
	await R.until(func(): return R.step() != id or _talking(R), 8.0 * n + 20.0)


# ---- deduce (K3 board) -----------------------------------------------------------------------------------------------

static func _deduce(R, st: Dictionary) -> void:
	var id := str(st.id)
	var K = _kit(R)
	var B = K.get("board") if K else null
	var bid := str(st.get("board", ""))
	var d = B.def(bid) if B else null
	R.ok(d is Dictionary, "%s: the board %s is known" % [id, bid])
	if not (d is Dictionary):
		return
	await R.dismount()
	var p: Vector3 = R.S.anchor(str(st.get("anchor", "")))
	await R.go(_ground(R, p + Vector3(0.6, 0.0, 1.0)), {"walk": true, "r": 1.0, "done": R._story_offered})
	var I = R.g.sys("interact")
	R.ok(await R.until(func(): return I.current != null, 4.0), "%s: the board's spot is offered" % id)
	R.inp.sim_tap("interact")
	var page = func(): return R.ui.screens.get("board") if R.ui.get("screens") is Dictionary else null
	R.ok(await R.until(func(): return page.call() != null and page.call().is_open, 4.0), "%s: interact opens the board" % id)
	var pg = page.call()
	if pg == null or not pg.is_open:
		return
	R.ok(await _solve(R, pg), "%s: every slot holds its card" % id)


## A board page a chapter's own beat opens (`kit.board.open(board)` in a scene, not a deduce step): read the lines up to
## it, set each slot's card with the real keys, close it. Returns whether the board was solved; false when no page
## opened within `sec` game s. The caller reads what follows (the beat's own lines).
static func board(R, sec := 40.0) -> bool:
	var page = func(): return R.ui.screens.get("board") if R.ui.get("screens") is Dictionary else null
	await _read(R, func(): return page.call() != null and page.call().is_open, sec)
	var pg = page.call()
	if pg == null or not pg.is_open:
		return false
	return await _solve(R, pg)


## The open page: every slot, up / down to it, left / right to its card, Enter; then Enter closes the solved page.
static func _solve(R, pg) -> bool:
	var B = pg.B
	var bid := str(pg.board)
	# the page takes no keys in its first 0.3 s (real time): a key before that is lost and its slot stays empty
	await R.until(func(): return float(pg.get("_age")) > 0.3, 5.0)
	await R.f(2)
	for i in pg._slots.size():
		var row: Dictionary = pg._slots[i]
		if B.placed(bid).has(str(row.get("id", ""))):
			continue
		for k in 12:
			if pg.cur_slot == i:
				break
			R.ui.input.press("ArrowDown")
			await R.f(3)
		var want := str(row.get("card", ""))
		for k in 16:
			if pg._cards.size() == 0 or str(pg._cards[pg.cur_card]) == want:
				break
			R.ui.input.press("ArrowRight")
			await R.f(3)
		R.ui.input.press("Enter")
		await R.f(4)
	var ok: bool = B.solved(bid)
	await R.f(10)
	R.ui.input.press("Enter")
	await R.until(func(): return not pg.is_open, 4.0)
	return ok


# ---- the layer's own: reach / visit / flag ----------------------------------------------------------------------------

static func _travel(R, st: Dictionary) -> void:
	var id := str(st.id)
	match str(st.kind):
		"reach":
			if bool(st.get("broom", false)):
				await R.mount()
			await _go_pt(R, st, R.S.anchor(str(st.get("anchor", ""))))
		"visit":
			for a in st.get("points", []):
				if R.step() != id:
					break
				var seen = _v(R).get("visited", {})
				if seen is Dictionary and seen.has(str(a)):
					continue
				await _go_pt(R, st, R.S.anchor(str(a)))
				await R.wait(0.5)
		"flag":
			pass   # set by a beat elsewhere: wait and read
	await R.until(func(): return R.step() != id or _talking(R), 8.0)
