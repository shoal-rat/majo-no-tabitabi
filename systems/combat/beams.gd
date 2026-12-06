class_name CombatBeams
extends RefCounted
## Beams and the 对波 struggle (web src/spells/beams.js): her 天照 beam (magic starts it with combat.beam_start), foe
## beams (attacks.gd beam_attack), the guard catch (her guard raised into a foe beam answers it with a free beam of
## her own), struggles between opposed beams and the blast on the loser.
##   numbers: reach 42 m, tick 0.12 s, tick damage max(2, 22 × 2.2 × 0.12 × power) at the beam end (r 2.2), her
##   beam drains 22 mana/s unless free or struggling, a foe beam lasts `duration` (default 4 s) and tracks its target
##   at `track`; struggle: v starts at clamp(her reach / distance, .38, .62), push = .55 + .32 × min(mash, 9) for her,
##   strength × (.9 + .25 sin(2.3 t + id·10)) for a foe, v += (pa − pb) × .2 × dt, mash decays ×1.6/s; it ends at
##   v ≥ .985 / ≤ .015: the loser's origin takes a 60-point sun blast (r 4.5).

const LEN := 42.0
const TICK := 0.12
const PER_SEC := 22.0
const SUN := Color("#ffd27a")
const EL_COL := {
	"fire": Color("#ff8a3a"), "water": Color("#58c6ff"), "ice": Color("#bfefff"), "wind": Color("#9ff0c0"),
	"thunder": Color("#c39bff"), "earth": Color("#d6a96a"), "sun": Color("#ffd27a"), "moon": Color("#c8b8ff"),
}

var C
var list: Array = []
var struggle = null       # {a, b, v, mash, t, pos, tick, ball}
var mash := 0.0
var held = null           # the guard's answering beam
var _id := 0


func _init(c) -> void:
	C = c


func _is_her(x) -> bool:
	return x != null and x == C.player


## cfg: {caster, team, power, origin, dir, target, track, duration, strength, color, el, free, mana, len, fixed_origin,
##   dir_locked}; mana false: the caster drains her mana itself (spells' 天照), so the beam does not.
func start(cfg: Dictionary) -> Dictionary:
	var her := _is_her(cfg.get("caster"))
	var origin: Vector3 = cfg.get("origin", Vector3.ZERO)
	var dir: Vector3 = cfg.get("dir", Vector3.FORWARD)
	dir = dir.normalized() if dir.length_squared() > 1e-6 else Vector3.FORWARD
	_id += 1
	var el = cfg.get("el")
	var look_el: String = str(el) if el != null else ("sun" if her else "moon")
	var col: Color = SUN if her else CombatFx.color_of(cfg.get("color", EL_COL.get(look_el, Color("#c87bff"))))
	var power := float(cfg.get("power", 1.0))
	var b := {"id": _id, "caster": cfg.get("caster"), "team": str(cfg.get("team", "player" if her else "enemy")), "power": power,
		"origin": origin, "dir": dir, "to": origin + dir * float(cfg.get("len", LEN)), "len": float(cfg.get("len", LEN)),
		"fixed_origin": origin if cfg.get("fixed_origin", false) else null, "aimed": her and not cfg.get("dir_locked", false),
		"t": 0.0, "tick": 0.0, "alive": true, "duration": INF if her else float(cfg.get("duration", 4.0)),
		"strength": float(cfg.get("strength", 1.0)), "struggling": false, "free": bool(cfg.get("free", false)), "mana": cfg.get("mana", true) != false,
		"target": null if her else cfg.get("target"), "track": float(cfg.get("track", 0.0 if her else 1.1)),
		"el": look_el, "color": col, "phase": randf() * 10.0}
	# the look: the fx system's shader beam (web fx.beam, width 0.8·√power) when it is there, else combat's own cylinder
	var fxs = G.sys("fx")
	if fxs and fxs.has_method("beam"):
		b["fxo"] = fxs.beam({"from": b.origin, "to": b.to, "color": col, "el": look_el, "width": 0.8 * sqrt(power)})
	else:
		b["fx"] = C.fx.beam(b.origin, b.to, 0.42 * sqrt(power) if her else 0.3 * sqrt(maxf(power, 0.2)) + 0.12, col)
	b["glow"] = C.fx.orb(b.origin, 0.9, col)
	C.fx.burst("hit_sun", b.origin, {"scale": 1.4, "color": col})
	C.sfx("cast_sun", {"pos": b.origin, "vol": 1.1})
	list.append(b)
	return b


func stop(b) -> void:
	if not (b is Dictionary) or not b.get("alive", false):
		return
	b.alive = false
	list.erase(b)
	C.fx.release(b.get("fx"))
	var fo = b.get("fxo")
	if fo is Object and fo.has_method("remove"):
		fo.remove()
	b.erase("fxo")
	C.fx.release(b.get("glow"))
	if struggle != null and (struggle.a == b or struggle.b == b):
		_end_struggle(struggle.b if struggle.a == b else struggle.a, "stopped")


func clear() -> void:
	while not list.is_empty():
		stop(list[list.size() - 1])
	struggle = null
	held = null
	_ui_struggle(null)


func mash_once() -> void:
	mash += 1.0


func update(dt: float) -> void:
	if not (dt > 0.0):
		return
	mash = maxf(0.0, mash - mash * 1.6 * dt)
	if list.is_empty():
		held = null
		return
	# her attack presses push the struggle (the web forwarded them from spells; combat owns the struggle here)
	if struggle != null and (_is_her(struggle.a.caster) or _is_her(struggle.b.caster)):
		var inp = G.sys("input")
		if inp and inp.has_method("pressed") and inp.pressed("attack"):
			mash_once()
	var P = C.player
	for i in range(list.size() - 1, -1, -1):
		if i >= list.size():
			continue
		var b: Dictionary = list[i]
		b.t += dt
		var cst = b.caster
		if b.t > b.duration or (cst is Foe and cst.dead):
			stop(b)
			continue
		if _is_her(cst) and not b.free and b.mana and not b.struggling:   # "mana": false = the caster pays (spells)
			if not (P.has_method("spend_mana") and P.spend_mana(PER_SEC * dt)):
				stop(b)
				continue
		b.origin = _origin(b)
		if not b.aimed and not b.struggling and b.target != null and b.track > 0.0:
			var tp = CombatShots._tpos(b.target)
			if tp != null:
				var d: Vector3 = tp - b.origin
				if d.length_squared() > 4.0:
					b.dir = b.dir.lerp(d.normalized(), clampf(dt * b.track, 0.0, 1.0)).normalized()
		if b.aimed and not b.struggling:
			var aim = P.get("aim") if P else null
			var ap = aim.get("point") if aim is Dictionary else null
			if ap is Vector3:
				var d: Vector3 = ap - b.origin
				if d.length_squared() > 4.0:
					b.dir = b.dir.lerp(d.normalized(), clampf(dt * 14.0, 0.0, 1.0)).normalized()
			var lt = C.lock_target
			b.len = clampf((lt.pos as Vector3).distance_to(b.origin) + 4.0, LEN, 75.0) if lt != null and not lt.dead else LEN
		if not b.struggling:
			var L := _ground_len(b.origin, b.dir, b.len)
			L = _first_hostile(b, L)
			b.to = b.origin + b.dir * L
		_draw(b)
		b.glow.mi.global_position = b.origin
		b.tick -= dt
		if b.tick <= 0.0 and not b.struggling:
			b.tick = TICK
			var dmg := maxf(2.0, roundf(PER_SEC * 2.2 * TICK * b.power * 10.0) / 10.0)
			_apply_sun(b, b.to, 2.2, 0.7 * b.power, dmg)
			C.fx.burst("hit_sun", b.to, {"scale": 0.9, "color": b.color})
		# a beam eats the bolts of the other side
		for p in C._shots.list.duplicate():
			if p.team != b.team and p.alive and CombatShots._seg_point_d2(b.origin, b.to, p.pos) < pow(p.radius + 0.6, 2):
				C.fx.burst("clash", p.pos, {"color": b.color})
				C._shots.release(p, "beam")
	_guard_catch()
	_find_struggles()
	if struggle != null:
		_update_struggle(dt)


func _origin(b: Dictionary) -> Vector3:
	var c = b.caster
	if b.fixed_origin != null:
		return b.fixed_origin
	if _is_her(c):
		if c.has_method("hand_pos"):
			return c.hand_pos()
		return c.pos + Vector3(sin(c.yaw) * 0.5, 1.3, cos(c.yaw) * 0.5)
	if c is Foe:
		return Vector3(c.pos.x, c.pos.y + c.height * 0.72, c.pos.z) + b.dir * 0.6
	var p = c.get("pos") if c is Object else null
	if p is Vector3:
		return p + Vector3(0, 1.6 * 0.72, 0) + b.dir * 0.6
	return b.origin


func _ground_len(o: Vector3, d: Vector3, L: float) -> float:
	var P = C.player
	if P and P.has_method("ray"):
		var r = P.ray(o, o + d * L)
		if r is Dictionary and not r.is_empty() and r.has("position"):
			return o.distance_to(r.position)
	var s := 1.0
	while s < L:
		var q := o + d * s
		if q.y < C.land_at(q.x, q.z):
			return maxf(0.5, s - 0.5)
		s += 1.5
	return L


## Where the beam meets the first hostile body (foes for hers, her for theirs).
func _first_hostile(b: Dictionary, L: float) -> float:
	var best := L
	if b.team == "player":
		for e in C.enemies:
			if e.dead or e.dormant or e == b.caster:
				continue
			var w: Vector3 = e.center() - b.origin
			var along := w.dot(b.dir)
			if along > 0.0 and along < best and w.length_squared() - along * along < pow(e.radius + 0.6, 2):
				best = maxf(0.5, along - e.radius * 0.5)
	elif C.player_alive():
		var P = C.player
		var w: Vector3 = P.pos + Vector3(0, 0.9, 0) - b.origin
		var along := w.dot(b.dir)
		if along > 0.0 and along < best and w.length_squared() - along * along < pow(0.45 + 0.6, 2):
			best = maxf(0.5, along - 0.2)
	return best


## The sun element at pos: through elements when it exists (it routes to combat.hit / her take_damage), else direct.
func _apply_sun(b: Dictionary, pos: Vector3, r: float, power: float, dmg: float) -> void:
	var el_sys = G.sys("elements")
	if el_sys and el_sys.has_method("apply"):
		el_sys.apply("sun", pos, r, power, {"source": b.caster, "team": b.team, "damage": dmg, "dir": b.dir, "kind": "beam"})
		return
	if b.team == "player":
		for e in C.within(pos, r + 0.5):
			if absf(e.center().y - pos.y) < e.height + r:
				C.hit(e, {"amount": dmg, "element": "sun", "source": b.caster, "kind": "beam", "dir": b.dir, "power": power})
	elif C.player_alive():
		var P = C.player
		if (P.pos + Vector3(0, 0.9, 0)).distance_to(pos) < r + 0.45:
			P.take_damage(dmg, {"element": "sun", "from": b.origin, "source": b.caster})


func _guard_center() -> Vector3:
	var P = C.player
	return P.pos + Vector3(0, 1.1, 0) + Vector3(sin(P.yaw), 0, cos(P.yaw)) * 0.7


func _guard_catch() -> void:
	var P = C.player
	if held != null and (not held.alive or (not held.struggling and not P.guarding)):
		if held.alive:
			stop(held)
		held = null
	if held != null or struggle != null or P == null or not C.player_alive() or not P.guarding:
		return
	var fwd := Vector3(sin(P.yaw), 0, cos(P.yaw))
	var chest: Vector3 = P.pos + Vector3(0, 1.1, 0)
	for b in list:
		if b.team == "player" or not b.alive or b.struggling:
			continue
		if (b.to as Vector3).distance_to(chest) > 2.6:
			continue
		var d: Vector3 = b.origin - chest
		d.y = 0.0
		if d.length_squared() > 1e-4 and d.normalized().dot(fwd) < -0.1:
			continue
		var gc := _guard_center()
		held = start({"caster": P, "team": "player", "power": 1.0, "origin": gc, "dir": (b.origin - gc).normalized(),
			"dir_locked": true, "free": true, "fixed_origin": true})
		G.emit("beam:guard", {"beam": b})
		return


func _find_struggles() -> void:
	if struggle != null or list.size() < 2:
		return
	for i in list.size():
		for j in range(i + 1, list.size()):
			var a: Dictionary = list[i]
			var b: Dictionary = list[j]
			if a.team == b.team:
				continue
			var tol := 6.0 if (a.dir as Vector3).dot(b.dir) < -0.8 else 1.6
			if _seg_seg_d2(a.origin, a.to, b.origin, b.to) < tol * tol:
				_start_struggle(a, b)
				return


func _start_struggle(a: Dictionary, b: Dictionary) -> void:
	var dab: float = (a.origin as Vector3).distance_to(b.origin)
	var pa: float = (a.origin as Vector3).distance_to(a.to)
	struggle = {"a": a, "b": b, "v": clampf(pa / maxf(1.0, dab), 0.38, 0.62), "mash": 0.0, "t": 0.0, "pos": a.to, "tick": 0.0}
	struggle["ball"] = C.fx.orb(a.to, 2.2, Color("#fff4e0"))
	a.struggling = true
	b.struggling = true
	a.duration = maxf(a.duration, a.t + 30.0)
	b.duration = maxf(b.duration, b.t + 30.0)
	G.emit("beam:struggle", {"state": "start", "a": a.team, "b": b.team})
	C.sfx("hit_heavy", {"pos": a.to})
	C.hitstop(0.08)


func _push(b: Dictionary) -> float:
	if _is_her(b.caster):
		return 0.55 + 0.32 * minf(mash, 9.0)
	return b.strength * (0.9 + 0.25 * sin(C.time * 2.3 + b.phase))


func _update_struggle(dt: float) -> void:
	var s = struggle
	s.t += dt
	var a: Dictionary = s.a
	var b: Dictionary = s.b
	s.v = clampf(s.v + (_push(a) - _push(b)) * 0.2 * dt, 0.0, 1.0)
	s.mash = mash
	s.pos = (a.origin as Vector3).lerp(b.origin, s.v)
	a.to = s.pos
	b.to = s.pos
	a.dir = (s.pos - a.origin).normalized()
	b.dir = (s.pos - b.origin).normalized()
	_draw(a)
	_draw(b)
	s.ball.mi.global_position = s.pos
	s.ball.mi.scale = Vector3.ONE * (2.0 + 0.4 * sin(C.time * 23.0))
	s.tick -= dt
	if s.tick <= 0.0:
		s.tick = 0.16
		C.fx.burst("clash", s.pos, {"color": a.color if randf() < 0.5 else b.color, "scale": 1.0 + randf() * 0.4})
		C.fx.shake(0.08, 0.16)
	var side := "a" if _is_her(a.caster) else ("b" if _is_her(b.caster) else "")
	_ui_struggle({"value": 1.0 - s.v if side == "b" else s.v})
	if s.v >= 0.985:
		_end_struggle(a, "push")
	elif s.v <= 0.015:
		_end_struggle(b, "push")


func _end_struggle(winner: Dictionary, why: String) -> void:
	var s = struggle
	if s == null:
		return
	struggle = null
	var loser: Dictionary = s.b if s.a == winner else s.a
	C.fx.release(s.get("ball"))
	s.a.struggling = false
	s.b.struggling = false
	_ui_struggle(null)
	var lp: Vector3 = loser.origin
	if why != "stopped":
		_apply_sun(winner, lp, 4.5, 2.5 * winner.power, 60.0)
		C.fx.flash(lp, winner.color, 16.0, 0.45, 30.0)
		C.fx.burst("explosion", lp, {"scale": 2.0, "color": winner.color})
		C.fx.starburst(lp, {"color": winner.color, "radius": 3.0, "dur": 0.35})
		C.sfx("explosion_large", {"pos": lp})
		C.fx.shake(0.75, 0.5)
		C.hitstop(0.08)
		if _is_her(winner.caster):
			C.toast(G.t("spells.msg.struggleWin"))
		elif _is_her(loser.caster):
			C.toast(G.t("spells.msg.struggleLose"))
	G.emit("beam:struggle", {"state": "end", "winner": winner.team, "loser": loser.team, "why": why})
	if why != "stopped":
		stop(loser)


func _ui_struggle(d) -> void:
	var u = G.sys("ui")
	if u and u.has_method("struggle"):
		u.struggle(d if d != null else {})


static func _seg_seg_d2(p1: Vector3, q1: Vector3, p2: Vector3, q2: Vector3) -> float:
	var d1 := q1 - p1
	var d2 := q2 - p2
	var r := p1 - p2
	var a := d1.dot(d1)
	var e := d2.dot(d2)
	var f := d2.dot(r)
	var s := 0.0
	var t := 0.0
	if a <= 1e-8 and e <= 1e-8:
		return r.length_squared()
	if a <= 1e-8:
		t = clampf(f / e, 0.0, 1.0)
	else:
		var c := d1.dot(r)
		if e <= 1e-8:
			s = clampf(-c / a, 0.0, 1.0)
		else:
			var bb := d1.dot(d2)
			var den := a * e - bb * bb
			s = clampf((bb * f - c * e) / den, 0.0, 1.0) if den != 0.0 else 0.0
			t = (bb * s + f) / e
			if t < 0.0:
				t = 0.0
				s = clampf(-c / a, 0.0, 1.0)
			elif t > 1.0:
				t = 1.0
				s = clampf((bb - c) / a, 0.0, 1.0)
	return (p1 + d1 * s).distance_squared_to(p2 + d2 * t)


## Move a beam's look to its ends (fx system beam or combat's cylinder).
func _draw(b: Dictionary) -> void:
	var fo = b.get("fxo")
	if fo is Object:
		fo.set_ends(b.origin, b.to)
	elif b.get("fx") is Dictionary:
		C.fx.set_beam(b.fx, b.origin, b.to)
