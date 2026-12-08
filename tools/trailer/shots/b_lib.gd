extends RefCounted
## b_lib — helpers for capture group B (chapters one and two): start a step's beat like a player (interact, the lines
## read through with the box hidden), cast at a point (the raw spells.cast with the cast animation, so the story's own
## listeners take it like any of her casts: the shot camera is not her aim), and fly toward a moving point.
##   var L = preload("res://tools/trailer/shots/b_lib.gd").new()
##   await L.start(R, func(): return …live…)  ·  L.cast(R, "wind", point)  ·  L.tick(R) in drive  ·  L.fly_to(R, p, speed)

const Book := preload("res://systems/spells/book.gd")
const STEP := 1.0 / 60.0

var _pend: Array = []     # casts waiting for the throw's release: {t, el, form, point}
var _fwd := 0.0           # the stick's forward, smoothed


func S(R):
	return R.story_sys


## Press on through the lines (Space) until cond() or n lines.
func read(R, cond: Callable, n := 400) -> void:
	for k in n:
		if cond.call():
			return
		R.ui.input.press("Space")
		await R.frames(3)


func talking(R) -> bool:
	var s = S(R)
	return s != null and s.dialogue.active


## Walk up to the current step's target (placed `off` from it, facing it), take the interact, read the lines until
## live() (the task is on) or the step moved on.
func start(R, live: Callable, off := Vector3(0, 0, 1.6)) -> bool:
	var s = S(R)
	var id: String = s.current_id()
	var p: Vector3 = s.target(s.current())
	fast(R, true)
	await R.place(p + off, atan2(-off.x, -off.z))
	var I = G.sys("interact")
	var hot := func(): return I.current != null and int(I.current.get("priority", 0)) >= 8
	if not await R.until(hot, 4.0):
		await R.place(p + Vector3(0.6, 0.0, 0.6), PI * 1.25)
		await R.until(hot, 2.0)
	R.tap("interact")
	await R.frames(3)
	await read(R, func(): return live.call() or s.current_id() != id)
	fast(R, false)
	R.note("start %s: live %s, step now %s" % [id, live.call(), s.current_id()])
	return live.call()


## Talk through a talk step (interact, every line) until the step moves on.
func talk_through(R) -> void:
	var s = S(R)
	var id: String = s.current_id()
	await start(R, func(): return s.current_id() != id)


## Cast `el` at `point` as she would: the element on the book, the throw (she turns to the point), the effect at the
## throw's release. Call tick(R) every physics tick (from drive) or wait in setup with flush(R).
func cast(R, el: String, point, form := "small") -> void:
	var sp = G.sys("spells")
	if sp == null:
		return
	sp.select(el)
	var def: Dictionary = Book.BOOK.get(el, {})
	var f: Dictionary = def.get(form, def.get("small", {}))
	var plan: Dictionary = sp._plan(el, form, def, f) if f.has("anim") else {"delay": 0.0}
	if str(plan.get("anim", "")) != "":
		var ao := {"face": point.call() if point is Callable else point}
		if plan.has("from"):
			ao.from = plan.from
		R.P.play_action(plan.anim, ao)
	_pend.append({"t": float(plan.get("delay", 0.0)), "el": el, "form": form, "point": point})


func tick(_R) -> void:
	for i in range(_pend.size() - 1, -1, -1):
		var c: Dictionary = _pend[i]
		c.t = float(c.t) - STEP
		if float(c.t) <= 0.0:
			_pend.remove_at(i)
			var sp = G.sys("spells")
			if sp:
				var q: Vector3 = c.point.call() if c.point is Callable else c.point
				sp.cast(c.el, c.form, {"caster": "player", "team": "player", "point": q})


## In setup (untimed): cast and let it fly.
func cast_now(R, el: String, point, form := "small") -> void:
	cast(R, el, point, form)
	for k in 40:
		tick(R)
		await R.frames(1)
		if _pend.is_empty():
			break


## On the broom: steer toward p (a moving point is fine) at about `speed` m/s; the pitch holds p's height.
func fly_to(R, p: Vector3, speed := 14.0, min_h := 1.5) -> void:
	var P = R.P
	if not P.on_broom:
		return
	var d := Vector3(p.x - P.pos.x, 0.0, p.z - P.pos.z)
	var head: float = atan2(d.x, d.z) if d.length() > 0.3 else float(P.broom.course)
	var sp: float = maxf(4.0, absf(float(P.broom.speed)))
	var g: float = R.ground(P.pos.x, P.pos.z)
	var want_y := maxf(p.y, g + min_h)
	var vy_want := clampf((want_y - P.pos.y) * 1.8, -8.0, 8.0)
	var pitch := asin(clampf(vy_want / (sp * 0.6), -0.84, 0.71)) - 0.2
	R.steer(head, pitch)
	var want := 1.0 if float(P.broom.speed) < speed else 0.0
	_fwd = want
	R.move(0.0, _fwd)


## On the broom behind a moving cast member, on its own line (pure pursuit along the path it flew): she steers at the
## point `look` m further along that path than the point of it nearest her (never past the leader), forward while more
## than `gap` m behind it along the path, off the stick inside that, braking inside 0.6 × gap. Call every physics tick
## (setup or timeline); `delay` is kept for the callers and unused.
var _trail: Array = []

func _record(p: Vector3) -> void:
	if _path.is_empty() or p.distance_to(_path[-1][0]) > 0.05:
		var cum: float = 0.0 if _path.is_empty() else float(_path[-1][1]) + p.distance_to(_path[-1][0])
		_path.append([p, cum])
		if _path.size() > 3000:
			_path.pop_front()


func follow(R, id: String, _delay := 0.45, gap := 6.0, look := 6.0) -> void:
	var p = npc(id)
	if not (p is Vector3):
		return
	_record(p)
	var P = R.P
	if not P.on_broom:
		return
	# the path point nearest her (from the recent end back)
	var best := _path.size() - 1
	var bd := INF
	for i in range(_path.size() - 1, maxi(-1, _path.size() - 900), -1):
		var d2: float = P.pos.distance_squared_to(_path[i][0])
		if d2 < bd:
			bd = d2
			best = i
	var cum0: float = float(_path[best][1])
	var behind: float = float(_path[-1][1]) - cum0 + sqrt(bd) * 0.3
	var aim: Vector3 = p
	for i in range(best, _path.size()):
		if float(_path[i][1]) >= cum0 + look:
			aim = _path[i][0]
			break
	var d := Vector3(aim.x - P.pos.x, 0.0, aim.z - P.pos.z)
	var head: float = atan2(d.x, d.z) if d.length() > 0.4 else float(P.broom.course)
	var sp: float = maxf(4.0, absf(float(P.broom.speed)))
	var eta: float = maxf(0.3, d.length() / sp)
	var vy_want := clampf((aim.y - P.pos.y) / eta, -9.0, 9.0)
	var pitch := asin(clampf(vy_want / (sp * 0.6), -0.84, 0.71)) - 0.2
	R.steer(head, pitch)
	var fwd := 1.0 if behind > gap else (0.0 if behind > gap * 0.6 else -1.0)
	R.move(0.0, fwd)
	# off the stick there is no pitch climb: the keys hold the height
	R.hold("jump", fwd <= 0.0 and aim.y - P.pos.y > 0.4)
	R.hold("descend", fwd <= 0.0 and aim.y - P.pos.y < -0.4)


## On the broom along `pts` (Vector3s, in order) at about `speed` m/s: steers at the next point, which counts once she
## is within `reach` m (flat); holds each point's height. Returns the index of the point she is heading for (pts.size()
## when through). Call every physics tick; pilot_i resets with pilot_reset().
var pilot_i := 0

func pilot_reset() -> void:
	pilot_i = 0


func pilot(R, pts: Array, speed := 14.0, reach := 4.0) -> int:
	var P = R.P
	if not P.on_broom or pts.is_empty():
		return pilot_i
	while pilot_i < pts.size() - 1 and Vector2(pts[pilot_i].x - P.pos.x, pts[pilot_i].z - P.pos.z).length() < reach:
		pilot_i += 1
	var aim: Vector3 = pts[mini(pilot_i, pts.size() - 1)]
	var d := Vector3(aim.x - P.pos.x, 0.0, aim.z - P.pos.z)
	var head: float = atan2(d.x, d.z) if d.length() > 0.4 else float(P.broom.course)
	var sp: float = maxf(4.0, absf(float(P.broom.speed)))
	# the height: toward the point's, eased by the distance left (so a climb starts early)
	var eta: float = maxf(0.35, d.length() / sp)
	var vy_want := clampf((aim.y - P.pos.y) / eta * 1.2, -9.0, 9.0)
	var pitch := asin(clampf(vy_want / (sp * 0.6), -0.84, 0.71)) - 0.2
	R.steer(head, pitch)
	var fwd := 1.0 if float(P.broom.speed) < speed else 0.0
	R.move(0.0, fwd)
	R.hold("jump", fwd <= 0.0 and vy_want > 1.0)
	R.hold("descend", fwd <= 0.0 and vy_want < -1.0)
	return pilot_i


## A clear patch of grass `r` m from `c`: on the terrain (no rock, roof or prop under her) and within `dy` m of c's
## ground; tries angles round `pref` (rad, 0 = +z) outward both ways. Falls back to `pref`.
func open_spot(R, c: Vector3, r: float, pref: float, dy := 1.0) -> Vector3:
	var gc: float = R.ground(c.x, c.z)
	for k in 24:
		var a := pref + (1 if k % 2 == 0 else -1) * ceili(k / 2.0) * 0.2
		var x := c.x + sin(a) * r
		var z := c.z + cos(a) * r
		var gt: float = R.ground(x, z)
		var top: float = R.P.ground_y_at(x, z, gt + 60.0)
		if absf(top - gt) < 0.25 and absf(gt - gc) < dy:
			return Vector3(x, gt, z)
	return Vector3(c.x + sin(pref) * r, R.ground(c.x + sin(pref) * r, c.z + cos(pref) * r), c.z + cos(pref) * r)


## Long untimed setup runs (a flight to the take's start): the rig force-draws every frame, setup included; with
## the root viewport inactive those draws cost nothing. Switch it back on before setup ends (the preroll settles TAA
## and the exposure).
func fast(R, on: bool) -> void:
	var vp: Viewport = R.get_viewport()
	if vp:
		RenderingServer.viewport_set_active(vp.get_viewport_rid(), not on)


## Untimed setup only: follow() a leader, and when she has fallen more than 2.2 × gap behind (a trunk in the way, or
## the leader started far off) put her back on the leader's own line `gap` m (by path) behind it, heading on.
var _path: Array = []     # the leader's line: [pos, metres so far]

func shadow(R, id: String, gap := 8.0) -> void:
	var p = npc(id)
	if not (p is Vector3):
		return
	_record(p)
	var P = R.P
	if P.on_broom and P.pos.distance_to(p) > gap * 2.2 and _path.size() > 2 and float(_path[-1][1]) - float(_path[0][1]) > gap:
		var want: float = float(_path[-1][1]) - gap
		var q: Vector3 = _path[0][0]
		var nx: Vector3 = p
		for i in _path.size():
			if float(_path[i][1]) <= want:
				q = _path[i][0]
				nx = _path[mini(i + 1, _path.size() - 1)][0]
		var h := atan2(nx.x - q.x, nx.z - q.z) if nx.distance_to(q) > 0.01 else atan2(p.x - q.x, p.z - q.z)
		P.teleport(q, false)
		P.yaw = h
		P.broom.heading = h
		P.broom.course = h
		P.broom.speed = 12.0
		R.cam.set_behind(h)
		_trail.clear()
	follow(R, id, 0.45, gap)


## The pos of a cast member (null when not staged).
func npc(id: String):
	var C = G.sys("cast")
	return C.pos_of(id) if C else null


func anchor(R, name: String) -> Vector3:
	return S(R).anchor(name)
