extends RefCounted
## c2_lib — helpers for capture group C, part 2 (chapter three in the hilltop country: the gate, the town, the lamps).
## Copied from group B's b_lib.gd (start / read / cast / tick / fly_to / pilot / fast / npc) plus the chapter's own parts.
##   var L = preload("res://tools/trailer/shots/c2_lib.gd").new()
##   L.X() the ep3 module (town, plaza …) · L.cast(R, "fire", point) + L.tick(R) in drive · L.fast(R, on) in setup

const Book := preload("res://systems/spells/book.gd")
const STEP := 1.0 / 60.0

var _pend: Array = []     # casts waiting for the throw's release: {t, el, form, point}


## The chapter-three stage module (ep3_stage.gd): X().town, X().plaza, X().key, X().vars() …
func X():
	var S = G.sys("story")
	return S.layer.module("ep3") if S and S.get("layer") else null


func S(R):
	return R.story_sys


func talking(R) -> bool:
	var s = S(R)
	return s != null and s.dialogue.active


## Press on through the lines (Space) until cond() or n presses.
func read(R, cond: Callable, n := 400) -> void:
	for k in n:
		if cond.call():
			return
		R.ui.input.press("Space")
		await R.frames(3)


## Cast `el` at `point` as she would: the element on the book, the throw (she turns to the point), the effect at the
## throw's release. Call tick(R) every physics tick (from drive) or wait in setup with cast_now.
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


## The throw's delay before the effect lands (s), for timing a cast onto a beat.
func delay_of(el: String, form := "small") -> float:
	var sp = G.sys("spells")
	if sp == null:
		return 0.0
	var def: Dictionary = Book.BOOK.get(el, {})
	var f: Dictionary = def.get(form, def.get("small", {}))
	if not f.has("anim"):
		return 0.0
	return float(sp._plan(el, form, def, f).get("delay", 0.0))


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


## In setup (untimed): cast and let it land.
func cast_now(R, el: String, point, form := "small") -> void:
	cast(R, el, point, form)
	for k in 40:
		tick(R)
		await R.frames(1)
		if _pend.is_empty():
			break


## On the broom along `pts` (Vector3s, in order) at about `speed` m/s: steers at the next point, which counts once she
## is within `reach` m (flat); holds each point's height. Returns the index of the point she is heading for.
var pilot_i := 0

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
	var eta: float = maxf(0.35, d.length() / sp)
	var vy_want := clampf((aim.y - P.pos.y) / eta * 1.2, -9.0, 9.0)
	var pitch := asin(clampf(vy_want / (sp * 0.6), -0.84, 0.71)) - 0.2
	R.steer(head, pitch)
	var fwd := 1.0 if float(P.broom.speed) < speed else 0.0
	R.move(0.0, fwd)
	R.hold("jump", fwd <= 0.0 and vy_want > 1.0)
	R.hold("descend", fwd <= 0.0 and vy_want < -1.0)
	return pilot_i


## Long untimed setup runs: the rig force-draws every frame, setup included; with the root viewport inactive those
## draws cost nothing. Switch it back on before setup ends (the preroll settles TAA and the exposure).
func fast(R, on: bool) -> void:
	var vp: Viewport = R.get_viewport()
	if vp:
		RenderingServer.viewport_set_active(vp.get_viewport_rid(), not on)


## The pos of a cast member (null when not staged).
func npc(id: String):
	var C = G.sys("cast")
	return C.pos_of(id) if C else null


func anchor(R, name: String) -> Vector3:
	return S(R).anchor(name)


## A point's ground height under roofs and walls (the topmost surface), for placing a camera or a cast.
func top(R, x: float, z: float, from := 200.0) -> float:
	return float(R.P.ground_y_at(x, z, from))


## Jump to a chapter-three step with the viewport off (untimed), let the step's hour fade (a black dip of ~1.6 s) and
## any opening line play out (read through), and leave the viewport off: the shot calls fast(R, false) at the end.
func jump(R, step: String) -> void:
	fast(R, true)
	await R.story("flowers", step)
	for k in 3:
		await R.frames(40)
		await read(R, func(): return not talking(R), 80)


## Walk up to the current step's target (placed `off` from it, facing it) and take the interact (a talk / object step
## starts its scene). Does not read the lines. True when a line is up.
func interact(R, off := Vector3(0, 0, -1.6)) -> bool:
	var s = S(R)
	var p: Vector3 = s.target(s.current())
	await R.place(p + off, atan2(-off.x, -off.z))
	var I = G.sys("interact")
	var hot := func(): return I.current != null and int(I.current.get("priority", 0)) >= 8
	if not await R.until(hot, 4.0):
		await R.place(p + Vector3(0.6, 0.0, -0.6), atan2(-0.6, 0.6))
		await R.until(hot, 2.0)
	R.tap("interact")
	await R.frames(6)
	R.note("interact at %s: talking %s, step %s" % [p, talking(R), s.current_id()])
	return talking(R)
