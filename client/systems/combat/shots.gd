class_name CombatShots
extends RefCounted
## Foe bolts and the mage-duel patterns (web src/combat/patterns.js; the bolts were spells projectiles there). Every
## bolt can be guarded (her guard blocks it; raised within 0.25 s it reflects it at the caster ×1.25 power),
## dodged, and met mid-air by one of her spells (magic.projectiles → magic.clash(proj, shot), or clash_shot()).
##   shot = {id, pos, prev, vel, speed, radius, size, el, team, alive, damage, power, owner, target, turn, gravity,
##           life, age, splash, data, color}
## Patterns take a caster context c = {owner: Foe, team = "enemy", alive: Callable, hand: Callable -> Vector3,
## data, power, dmg_k = 1} and return a handle {dead} (cancel(h) stops the pieces still waiting).

const EL_COL := {
	"fire": Color("#ff8a3a"), "water": Color("#58c6ff"), "ice": Color("#bfefff"), "wind": Color("#9ff0c0"),
	"thunder": Color("#c39bff"), "earth": Color("#d6a96a"), "sun": Color("#ffd27a"), "moon": Color("#c8b8ff"), "star": Color("#ffe9b0"),
}
const ANSWER := {"fire": "water", "water": "thunder", "ice": "fire", "sun": "moon", "moon": "sun", "earth": "wind", "wind": "earth", "thunder": "earth"}
const GUARD_R := 1.45
const PERFECT := 0.25
const HER_R := 0.45
const HER_H := 1.6

var C
var list: Array = []
var _next := 1
var _heads := preload("res://systems/combat/spellhead.gd").new()
var _rock_mesh: Mesh
var _rock_mat: Material
var _rock_pool: Array = []
var _seals: Array[Dictionary] = []
var _evade := Vector3.INF
var _evade_t := 0.0


func _init(c) -> void:
	C = c


# ---- one bolt ------------------------------------------------------------------------------------------------------

func shoot(o: Dictionary) -> Dictionary:
	var el: String = str(o.get("el", "sun"))
	var dir: Vector3 = o.get("dir", Vector3.FORWARD)
	dir = dir.normalized() if dir.length_squared() > 1e-6 else Vector3.FORWARD
	var speed := float(o.get("speed", 15.0))
	var size := float(o.get("size", 0.32))
	var col = o.get("color", EL_COL.get(el, Color("#ffe9b0")))
	var p := {"id": _next, "pos": o.get("origin", Vector3.ZERO), "prev": o.get("origin", Vector3.ZERO), "vel": dir * speed,
		"speed": speed, "size": size, "radius": float(o.get("radius", maxf(0.3, size * 0.8))), "el": el,
		"team": str(o.get("team", "enemy")), "alive": true, "damage": float(o.get("damage", 9.0)), "power": float(o.get("power", 0.8)),
		"owner": o.get("owner"), "target": o.get("target") if float(o.get("turn", 0.0)) > 0.0 else null,
		"turn": float(o.get("turn", 0.0)), "gravity": float(o.get("gravity", 0.0)), "life": float(o.get("life", 3.0)), "age": 0.0,
		"splash": float(o.get("splash", 0.6)), "data": o.get("data", {}).duplicate(), "color": CombatFx.color_of(col), "reflected": false}
	_next += 1
	p["fx"] = C.fx.orb(p.pos, size * 1.56, p.color)
	if o.get("rock", false):
		p.data["rock"] = true
		p["mesh"] = _rock(p.pos, 0.7 + randf() * 0.6)
		p["spin"] = Vector3(randf() * 4.0, randf() * 4.0, randf() * 4.0)
	elif o.get("body") is Mesh:
		# a thing thrown (a ball of mud, a grapnel): its own mesh, tumbling or point first
		p["mesh"] = _thing(p.pos, o.body, o.get("skin"))
		p["aimed"] = bool(o.get("aimed", false))
		p["spin"] = Vector3.ZERO if p.aimed else Vector3(randf() * 5.0, randf() * 5.0, randf() * 5.0)
	else:
		_heads.attach(C.fx, p)
	list.append(p)
	return p


func release(p: Dictionary, why := "") -> void:
	if not p.get("alive", false):
		return
	p.alive = false
	p["end"] = why
	_heads.release(p)
	C.fx.release(p.get("fx"))
	var m = p.get("mesh")
	if m is MeshInstance3D:
		if p.data.get("rock", false):
			if why != "" and why != "expire":
				C.fx.burst("shatter_rock", m.global_position, {"scale": 0.5})
			m.visible = false
			_rock_pool.append(m)
		else:
			m.queue_free()
	list.erase(p)


func clear() -> void:
	end_evade()
	for rune in _seals:
		_retire(rune)
	_seals.clear()
	for p in list.duplicate():
		release(p)
	list.clear()


## Follow the actual path across the space she vacated. Only the first
## crossing per dash earns a beat, even in a fan. No extra physics casts.
func evade_from(at: Vector3) -> void:
	_evade = at
	_evade_t = C.time


func end_evade() -> void:
	_evade = Vector3.INF


## Use one defence per dash, even when a lunge and a fan arrive together.
## Longer forgiveness for the teacher's lesson never grants a combat bonus.
func dodge_origin() -> Vector3:
	var P = C.player
	if not _evade.is_finite() or not P or P.guarding or P.dead or P.iframes <= 0.0:
		return Vector3.INF
	if C.time - _evade_t > PlayerSystem.DODGE_IFRAMES or P.pos.distance_squared_to(_evade) > 130.0:
		return Vector3.INF
	return _evade


func _crossing(p: Dictionary, travel: Vector3, limit: float, impact: bool) -> void:
	var age: float = C.time - _evade_t
	var perfect := dodge_origin().is_finite()
	var lesson: bool = p.data.has("fran_spar") and C.spar.active and C.spar.d.id == p.data.fran_spar
	if not perfect and (not lesson or impact or age - float(p.age) > 0.40):
		return
	var P = C.player
	var to := _evade + Vector3.UP * 0.87 - (p.pos as Vector3)
	if not P or P.guarding or P.dead or P.pos.distance_squared_to(_evade) > 130.0 or travel.dot(to) <= 0.0:
		return
	var radius: float = p.radius + (0.25 if lesson else 0.05)
	if _seg_capsule(p.pos, travel, _evade, HER_R, HER_H, radius) > limit:
		return
	if not perfect and (impact or P.pos.distance_squared_to(_evade) < 1.0):
		return
	var mark := _evade + Vector3.UP * 0.90
	end_evade()
	if perfect:
		C.fx.accents.hit(mark, p.vel, 1.18, Color("7fdcff"), 0.43)
		C.feedback.defense("dodge")
		if not G.params.has("nohitstop"):
			C.guardians.dodge_beat()
		CombatPacing.reward(C, mark, CombatPacing.DODGE_MANA * 0.5)
	if lesson:
		G.emit("spar:evaded", {"perfect": perfect})


func update(dt: float) -> void:
	if not _seals.is_empty():
		_tick_seals(dt)
	if _evade.is_finite() and C.time - _evade_t > 1.68:
		end_evade()
	if list.is_empty():
		return
	var mg = G.sys("magic")
	var mlist = mg.get("projectiles") if mg != null else null
	for i in range(list.size() - 1, -1, -1):
		if i >= list.size():
			continue
		var p: Dictionary = list[i]
		_step(p, dt)
		if p.alive and mlist is Array and not mlist.is_empty():
			_meet_spells(p, mlist, mg)
		if p.alive:
			p.fx.mi.global_position = p.pos
			_heads.move(p)
			var m = p.get("mesh")
			if m is MeshInstance3D:
				m.global_position = p.pos
				if p.get("aimed", false) and p.vel.length_squared() > 0.01:
					m.global_basis = Basis.looking_at(-p.vel.normalized(), Vector3.UP if absf(p.vel.normalized().y) < 0.95 else Vector3.RIGHT)
				else:
					m.rotation += p.spin * dt


func _step(p: Dictionary, dt: float) -> void:
	p.age += dt
	if p.age > p.life:
		C.fx.burst("hit_" + str(p.el) if p.team == "enemy" else "hit_sun", p.pos, {"scale": 0.5})
		release(p, "expire")
		return
	# homing
	var tg = p.target
	if tg != null and p.turn > 0.0:
		if (tg is Object and tg.get("dead") == true) or (tg is Dictionary and not tg.get("alive", true)):
			p.target = null
		else:
			var tp = _tpos(tg)
			if tp != null:
				var d: Vector3 = tp - p.pos
				var dist := d.length()
				if dist > 0.05:
					d *= p.speed / dist
					p.vel = p.vel.lerp(d, clampf(p.turn * dt * (1.0 + 3.0 / maxf(1.0, dist)), 0.0, 1.0))
					var l: float = p.vel.length()
					if l > 0.01:
						p.vel *= p.speed / l
	if p.gravity > 0.0:
		p.vel.y -= p.gravity * dt
	p.prev = p.pos
	var a: Vector3 = p.vel * dt
	var b: Vector3 = p.pos + a
	var P = C.player
	# Clip the segment before testing her guard. This includes thin walls,
	# rooftops and tree trunks that the ground height query cannot see.
	var solid: float = C.solid_fraction(p.pos, a)
	var end: Vector3 = p.pos + a * minf(solid, 1.0)
	if p.team == "enemy" and P != null and P.guarding and _guard_check(p, p.pos, end):
		return
	var hit_t := 2.0
	var foe: Foe = null
	if p.team == "enemy":
		if C.player_alive():
			hit_t = _seg_capsule(p.pos, a, P.pos, HER_R, HER_H, p.radius)
	else:
		var r: Dictionary = C.ray_foe(p.pos, b, p.radius)
		if not r.is_empty() and r.foe != p.owner:
			foe = r.foe
			hit_t = r.dist / maxf(1e-5, a.length())
	# world: ground, water
	var tw := solid
	var g: float = C.ground_at(b.x, b.z, b.y + 0.5)
	if b.y < g:
		tw = minf(tw, clampf((p.pos.y - g) / maxf(1e-4, p.pos.y - b.y), 0.0, 1.0)) if p.pos.y > g else 0.0
	var sl: float = C.water_level(b.x, b.z)
	if b.y < sl and p.pos.y >= sl:
		tw = minf(tw, clampf((p.pos.y - sl) / maxf(1e-4, p.pos.y - b.y), 0.0, 1.0))
	var t := minf(hit_t, tw)
	if _evade.is_finite() and p.team == "enemy" and p.damage > 0.0 and p.power > 0.0:
		_crossing(p, a, minf(t, 1.0), hit_t <= minf(tw, 1.0))
	if t > 1.0:
		p.pos = b
		return
	var at: Vector3 = p.pos + a * t
	if t == solid:
		at -= a.normalized() * 0.024
	p.pos = at
	_impact(p, at, foe if t == hit_t else null, t == hit_t and foe == null and p.team == "enemy")


func _impact(p: Dictionary, at: Vector3, foe: Foe, on_her: bool) -> void:
	var dmg := roundf(p.damage * p.power)
	C.fx.accents.hit(at, p.vel, clampf(p.size * 2.45, 0.55, 1.52), Color("#ffbf47") if p.reflected else p.color)
	if p.team == "enemy":
		var P = C.player
		var hit_her := on_her
		if not hit_her and C.player_alive():
			hit_her = Vector2(P.pos.x - at.x, P.pos.z - at.z).length() <= p.splash + HER_R and at.y > P.pos.y - 0.6 and at.y < P.pos.y + HER_H + p.splash
			if hit_her and C.solid_fraction(at, P.pos + Vector3.UP - at) <= 1.0:
				hit_her = false
		if hit_her and not CombatAttacks.spent(C, p.owner):
			var knock: float = 7.0 * p.power if p.el == "wind" else (5.0 * p.power if p.el == "earth" else 0.0)
			var o = p.owner
			p["struck"] = float(P.take_damage(dmg, {"element": p.el, "from": o.pos if o is Foe else at, "knock": knock, "source": o})) > 0.0
		var el_sys = G.sys("elements")
		if el_sys and el_sys.has_method("apply"):
			el_sys.apply(p.el, at, p.splash, p.power, {"team": "enemy", "damage": 0, "source": p.owner, "no_ground": not p.data.get("ground", false), "quiet": true})
		C.fx.burst("hit_" + str(p.el) if CombatFx.BURSTS.has("hit_" + str(p.el)) else "hit_dark", at, {"scale": 1.6 if p.data.get("big", false) else 0.9})
		C.sfx("hit_dark", {"pos": at, "vol": 0.7})
	else:
		if foe != null:
			C.damage(foe, dmg, {"element": p.el, "source": C.player, "kind": "spell", "dir": p.vel, "power": p.power, "reflected": p.reflected})
		C.fx.burst("hit_sun", at, {"scale": 0.9})
	var cb = p.data.get("on_impact")
	if cb is Callable and cb.is_valid():
		cb.call(p, at)
	release(p, "hit")


## Her guard: a sphere in front of her chest. Raised within 0.25 s it reflects, else it blocks (she takes ×0.2).
func _guard_check(p: Dictionary, a: Vector3, b: Vector3) -> bool:
	var P = C.player
	var fwd := Vector3(sin(P.yaw), 0, cos(P.yaw))
	var center: Vector3 = P.pos + Vector3(0, 1.1, 0) + fwd * 0.7
	var R: float = GUARD_R + p.radius
	if _seg_point_d2(a, b, center) > R * R:
		return false
	if (a - center).dot(fwd) < -0.2:
		return false
	if C.solid_fraction(a, P.pos + Vector3.UP - a) <= 1.0:
		return false
	if C.guard_age() < PERFECT:
		_reflect(p, center, fwd)
	else:
		_block(p, center, fwd)
	return true


func _reflect(p: Dictionary, center: Vector3, fwd: Vector3) -> void:
	var owner = p.owner
	var P = C.player
	if P.has_method("play_action"):
		P.play_action("guard_hit")
	p.team = "player"
	p.owner = P
	p.reflected = true
	p.power *= 1.25
	p.age = 0.0
	p.life = maxf(p.life, 2.5)
	var launch := minf(1.0, C.solid_fraction(center, fwd * 1.6))
	p.pos = center + fwd * maxf(0.0, 1.6 * launch - 0.04)
	var sp := maxf(p.vel.length(), 24.0) * 1.2
	var tp = _tpos(owner) if owner != null else null
	if tp != null:
		p.vel = (tp - p.pos).normalized() * sp
		p.target = owner
		p.turn = maxf(p.turn, 2.5)
		p.gravity = 0.0
	else:
		p.vel = fwd * sp
	p.speed = sp
	var gold := Color("#ffe6a6")
	if p.has("tip"):
		MvDrawParam.put(p.tip, "turned", 1.0)
	MvDrawParam.put(p.fx.mi, "col", gold)
	C.fx.accents.shield(center, fwd, Color("#ffc34f"))
	C.fx.accents.hit(p.pos, p.vel, 1.49, Color("#ffb53c"), 0.52)
	C.fx.burst("clash", p.pos, {"color": gold, "scale": 0.76})
	C.fx.ring(p.pos, 2.4, 0.35, gold)
	C.fx.flash(p.pos, gold, 8.0, 0.2, 14.0)
	C.ctext.text(p.pos, G.t("spells.msg.perfect"), {"kind": "call", "color": gold, "dur": 0.9})
	C.sfx("bell_small", {"pos": p.pos, "pitch": 1.4})
	C.hitstop(0.09)
	C.fx.shake(0.25, 0.25)
	CombatPacing.reward(C, p.pos, CombatPacing.PARRY_MANA * 0.5)
	G.emit("spell:clash", {"pos": p.pos, "a": "guard", "b": p.el, "result": "reflect", "defender": P, "attacker": owner})


func _block(p: Dictionary, center: Vector3, fwd: Vector3) -> void:
	var P = C.player
	var heavy: bool = p.damage * p.power >= 22.0
	if P.has_method("play_action"):
		P.play_action("guard_break" if heavy else "guard_hit")
	var at: Vector3 = center + fwd * 0.5
	C.fx.burst("hit_" + str(p.el) if CombatFx.BURSTS.has("hit_" + str(p.el)) else "hit_sun", at, {"scale": 1.0})
	C.fx.burst("hit_sun", at, {"scale": 0.8})
	C.sfx("hit_heavy", {"pos": at, "vol": 0.6})
	var o = p.owner
	P.take_damage(p.damage * p.power, {"element": p.el, "from": o.pos if o is Foe else null, "source": o})
	C.fx.shake(0.1, 0.2)
	G.emit("spell:clash", {"pos": at, "a": "guard", "b": p.el, "result": "block"})
	release(p, "blocked")


# ---- her spells meeting our bolts ----------------------------------------------------------------------------------

func _meet_spells(p: Dictionary, mlist: Array, mg) -> void:
	for q in mlist:
		if not (q is Dictionary) or not q.get("alive", false) or q.get("team", "player") == p.team:
			continue
		var rr: float = p.radius + float(q.get("radius", 0.4)) + 0.35
		var qp: Vector3 = q.get("pos", Vector3.INF)
		if _seg_point_d2(p.prev, p.pos, qp) > rr * rr:
			continue
		if mg.has_method("clash"):
			mg.clash(q, p)
		else:
			clash_shot(p, str(q.get("el", "sun")), qp, float(q.get("power", 1.0)) * (2.2 if q.get("big", false) else 1.0))
		if not p.alive:
			return


## One of her spells (element el, weight w) meets shot mid-air (web S.clash rules). Returns the result:
## steam | cancel | conduct | a (hers wins) | b (the shot wins). Releases whatever lost.
func clash_shot(p: Dictionary, el: String, pos: Vector3 = Vector3.INF, w := 1.0) -> String:
	if not p.get("alive", false):
		return ""
	var at: Vector3 = (p.pos + pos) * 0.5 if pos != Vector3.INF else p.pos
	var B: String = p.el
	var has := func(x, y): return (el == x and B == y) or (el == y and B == x)
	var res := ""
	var wb: float = p.power
	if has.call("fire", "water"):
		res = "steam"
		C.fx.burst("steam", at, {"scale": 2.2})
		C.sfx("steam_sizzle", {"pos": at, "vol": 1.1})
		release(p, "clash")
	elif has.call("fire", "ice") or has.call("sun", "moon"):
		res = "cancel"
		C.fx.burst("steam" if has.call("fire", "ice") else "clash_big", at, {"scale": 1.2})
		release(p, "clash")
	elif has.call("thunder", "water"):
		res = "conduct"
		if B == "water":
			release(p, "clash")
		else:
			p.power += 0.3
	elif absf(w - wb) < 0.18 * maxf(w, wb):
		res = "cancel"
		C.fx.burst("clash", at, {"color": p.color, "scale": 1.0 + 0.3 * maxf(w, wb)})
		release(p, "clash")
	elif w > wb:
		res = "a"
		C.fx.burst("clash", at, {"color": p.color, "scale": 0.9})
		release(p, "clash")
	else:
		res = "b"
		p.power = maxf(0.2, p.power * (wb - w) / wb)
		C.fx.burst("clash", at, {"color": p.color, "scale": 0.9})
	C.sfx("hit_heavy", {"pos": at, "vol": 0.7})
	C.fx.shake(0.15, 0.2)
	G.emit("spell:clash", {"pos": at, "a": el, "b": B, "result": res})
	return res


# ---- patterns ------------------------------------------------------------------------------------------------------

static func hand_of(c: Dictionary) -> Vector3:
	var h = c.get("hand")
	if h is Callable and h.is_valid():
		return h.call()
	var o = c.owner
	return Vector3(o.pos.x + sin(o.yaw) * 0.5, o.pos.y + float(o.height) * 0.75, o.pos.z + cos(o.yaw) * 0.5)


static func _tpos(target):
	if target == null:
		return null
	if target is Vector3:
		return target
	var p = target.get("pos") if (target is Object or target is Dictionary) else null
	if not (p is Vector3):
		return null
	var h = target.get("height") if target is Object and "height" in target else (target.get("height", 1.6) if target is Dictionary else 1.6)
	return Vector3(p.x, p.y + float(h if h != null else 1.6) * 0.55, p.z)


static func _tvel(target) -> Vector3:
	if target is Object and "vel" in target:
		return target.vel
	return Vector3.ZERO


## Move aim point p to where a target moving at v meets a shot of speed s from `from` (k = how much to trust it).
static func intercept(from: Vector3, p: Vector3, v: Vector3, s: float, k := 1.0) -> Vector3:
	var d := p - from
	var a := v.length_squared() - s * s
	var b := 2.0 * d.dot(v)
	var c := d.length_squared()
	var tt := 0.0
	if absf(a) < 1e-6:
		tt = -c / b if b < 0.0 else sqrt(c) / s
	else:
		var disc := b * b - 4.0 * a * c
		if disc < 0.0:
			return p
		var r := sqrt(disc)
		var t1 := (-b - r) / (2.0 * a)
		var t2 := (-b + r) / (2.0 * a)
		tt = minf(t1 if t1 > 0.0 else INF, t2 if t2 > 0.0 else INF)
	if not (tt > 0.0) or is_inf(tt):
		return p
	tt = minf(tt, 2.0)
	return Vector3(p.x + v.x * tt * k, p.y + v.y * tt * 0.5 * k, p.z + v.z * tt * k)


func _later(h: Dictionary, c: Dictionary, sec: float, fn: Callable) -> void:
	C.after(sec, func():
		var al = c.get("alive")
		if not h.dead and (not (al is Callable) or al.call()):
			fn.call())


static func cancel(h) -> void:
	if h is Dictionary:
		h.dead = true


func bolt(c: Dictionary, from: Vector3, dir: Vector3, o: Dictionary = {}) -> Dictionary:
	var el: String = str(o.get("el", "sun"))
	var data: Dictionary = c.get("data", {}).duplicate()
	data.merge(o.get("data", {}), true)
	var p := shoot({"el": el, "origin": from, "dir": dir, "speed": float(o.get("speed", 15.0)), "size": float(o.get("size", 0.32)),
		"radius": o.get("radius", maxf(0.3, float(o.get("size", 0.32)) * 0.8)), "color": o.get("color", EL_COL.get(el, Color("#ffe9b0"))),
		"team": c.get("team", "enemy"), "owner": c.owner, "damage": roundf(float(o.get("damage", 9.0)) * float(c.get("dmg_k", 1.0))),
		"power": float(o.get("power", c.get("power", 0.8))), "life": float(o.get("life", 3.0)), "turn": float(o.get("turn", 0.0)),
		"target": o.get("target"), "gravity": float(o.get("gravity", 0.0)), "splash": float(o.get("splash", 0.6)), "data": data,
		"rock": o.get("rock", false), "body": o.get("body"), "skin": o.get("skin"), "aimed": o.get("aimed", false)})
	var cb = c.get("on_shot")
	if cb is Callable and cb.is_valid():
		cb.call(p)
	return p


## Magic bullets: n of them fanned over `fan` rad, `gap` s apart. o: {n = 5, fan = 0.6, gap = 0.08, delay, rise, sweep, lead, ...bolt}
func volley(c: Dictionary, target, o: Dictionary = {}) -> Dictionary:
	var h := {"dead": false}
	var n := int(o.get("n", 5))
	var fan := float(o.get("fan", 0.6))
	var gap := float(o.get("gap", 0.08))
	for i in n:
		_later(h, c, float(o.get("delay", 0.0)) + i * gap, func():
			var from := hand_of(c)
			var tp = _tpos(target)
			if tp == null:
				return
			var turn := float(o.get("turn", 0.35))
			var tv := _tvel(target)
			if tv != Vector3.ZERO and o.get("lead", true) != false:
				tp = intercept(from, tp, tv, float(o.get("speed", 15.0)), 0.9)
				if tv.x * tv.x + tv.z * tv.z > 36.0:
					turn = 0.0
			var d: Vector3 = tp - from
			var k := float(i) / float(n - 1) - 0.5 if n > 1 else 0.0
			var order := k if o.get("sweep", false) else (1.0 if i % 2 else -1.0) * ceilf(i / 2.0) / maxf(1.0, ceilf((n - 1) / 2.0)) * 0.5
			d = d.rotated(Vector3.UP, fan * order)
			if o.has("rise"):
				d.y += float(o.rise) * d.length()
			var oo := o.duplicate()
			oo["turn"] = turn
			oo["target"] = target
			bolt(c, from, d.normalized(), oo)
			if i == 0 or i % 3 == 0:
				C.sfx("cast_" + ("wind" if o.get("el", "sun") == "sun" else str(o.el)), {"pos": from, "vol": 0.4, "pitch": 1.3}))
	return h


## Lightning on each point after delay (a ground warning first). o: {delay = 1.0, radius = 2.2, damage = 14, stagger = 0.18, color}
func lightning(c: Dictionary, points: Array, o: Dictionary = {}) -> Dictionary:
	var h := {"dead": false}
	var col = o.get("color", EL_COL.thunder)
	var r := float(o.get("radius", 2.2))
	var delay := float(o.get("delay", 1.0))
	var stg := float(o.get("stagger", 0.18))
	for i in points.size():
		var pt: Vector3 = points[i]
		var at := Vector3(pt.x, C.ground_at(pt.x, pt.z, pt.y + 3.0), pt.z)
		var d := delay + i * stg
		_later(h, c, i * stg * 0.5, func(): CombatAttacks.warn_at(C, at, r, d - i * stg * 0.5, col))
		_later(h, c, d, func():
			C.fx.lightning(at + Vector3(0, 26, 0), at, col, 0.22, 0.3)
			C.fx.burst("hit_thunder", at, {"scale": 1.3})
			C.fx.flash(at, col, 9.0, 0.18, 16.0)
			C.fx.ring(at, r, 0.35, col)
			C.sfx("thunder", {"pos": at, "vol": 0.8})
			C.fx.shake(0.16, 0.2)
			strike_player(c, at, r, float(o.get("damage", 14.0)), "thunder"))
	return h


## Area hit on her only. Guarding toward the caster softens it (player.take_damage).
func strike_player(c: Dictionary, at: Vector3, r: float, dmg: float, el: String) -> void:
	if not C.player_alive():
		return
	var P = C.player
	var dx: float = P.pos.x - at.x
	var dz: float = P.pos.z - at.z
	var dy: float = P.pos.y - at.y
	if dx * dx + dz * dz > r * r or dy > 3.2 or dy < -1.5:
		return
	var src = c.get("owner")
	if CombatAttacks.spent(C, src):
		return
	P.take_damage(roundf(dmg * float(c.get("dmg_k", 1.0))), {"element": el, "from": src.pos if src is Foe else at, "knock": 2.5, "source": src})


## Rocks tear out of the ground around the caster, hang `rise` s, then fly at the target. o: {n = 5, rise = 0.75, speed = 21, damage = 12, ring = 2.6}
func rock_barrage(c: Dictionary, target, o: Dictionary = {}) -> Dictionary:
	var h := {"dead": false}
	var n := int(o.get("n", 5))
	var o0: Vector3 = c.owner.pos
	var yaw: float = c.owner.yaw
	var ring := float(o.get("ring", 2.6))
	var things: Array = o.get("things", [])            # meshes to throw instead of the usual rocks, `skin` over them
	for i in n:
		var a := yaw + (float(i) / maxf(1.0, n - 1) - 0.5) * 2.4 + (randf() - 0.5) * 0.3
		var at := Vector3(o0.x + sin(a) * ring, 0, o0.z + cos(a) * ring)
		at.y = C.ground_at(at.x, at.z, o0.y + 3.0)
		_later(h, c, i * 0.07, func():
			C.fx.burst("shatter_rock", at, {"scale": 0.7})
			C.fx.burst("dust", at, {"scale": 0.6})
			C.sfx("shatter_rock", {"pos": at, "vol": 0.35, "pitch": 1.3})
			var p := bolt(c, at + Vector3(0, 0.4, 0), Vector3.UP, {"el": "earth", "speed": 2.4, "size": 0.14, "radius": 0.42, "life": 6.0,
				"damage": float(o.get("damage", 12.0)), "power": 1.0, "turn": 0.0, "splash": 0.9, "rock": things.is_empty(),
				"body": null if things.is_empty() else things[i % things.size()], "skin": o.get("skin")})
			_later(h, c, float(o.get("rise", 0.75)) + (n - i) * 0.03 + i * 0.09, func():
				if not p.alive:
					return
				var tp = _tpos(target)
				if tp == null:
					return
				var d: Vector3 = tp - p.pos
				var dist := d.length()
				var sp := float(o.get("speed", 21.0))
				d *= sp / maxf(0.01, dist)
				d.y += 0.5 * 5.0 * (dist / sp)
				p.vel = d
				p.speed = d.length()
				p.gravity = 5.0
				p.age = 0.0
				p.life = 3.0
				C.sfx("cast_earth", {"pos": p.pos, "vol": 0.35, "pitch": 1.2})))
	return h


## A bombardment from above: n bolts onto marked spots around center. o: {n = 8, radius = 6, delay = 0.9, gap = 0.1, damage = 10, el = sun}
func star_rain(c: Dictionary, center, o: Dictionary = {}) -> Dictionary:
	var h := {"dead": false}
	var n := int(o.get("n", 8))
	var R := float(o.get("radius", 6.0))
	var el: String = str(o.get("el", "sun"))
	var cp: Vector3 = center if center is Vector3 else center.pos
	var delay := float(o.get("delay", 0.9))
	for i in n:
		var a := randf() * TAU
		var d := 0.0 if i == 0 else sqrt(randf()) * R
		var at := Vector3(cp.x + cos(a) * d, 0, cp.z + sin(a) * d)
		at.y = C.ground_at(at.x, at.z, cp.y + 3.0)
		var t0 := i * float(o.get("gap", 0.1))
		_later(h, c, t0, func(): CombatAttacks.warn_at(C, at, 1.5, delay, o.get("color", EL_COL.get(el, Color.WHITE))))
		_later(h, c, t0 + maxf(0.1, delay - 0.45), func():
			var from := at + Vector3((randf() - 0.5) * 2.0, 12.0, 0)
			bolt(c, from, (at - from).normalized(), {"el": el, "speed": 27.0, "size": 0.36, "damage": float(o.get("damage", 10.0)),
				"turn": 0.0, "life": 1.2, "splash": 1.4, "color": o.get("color", EL_COL.get(el, Color.WHITE))}))
	return h


## A rune under the target that bursts after delay; a hit of o.answer within range dispels it.
## o: {el = fire, radius = 1.7, delay = 1.6, damage = 14, answer: [..], on_dispel}
func seal(c: Dictionary, at: Vector3, o: Dictionary = {}) -> Dictionary:
	var h := {"dead": false}
	var el: String = str(o.get("el", "fire"))
	var r := float(o.get("radius", 1.7))
	var delay := float(o.get("delay", 1.6))
	var pos := Vector3(at.x, C.ground_at(at.x, at.z, at.y + 2.0), at.z)
	var col: Color = EL_COL.get(el, Color.WHITE)
	var mark := CombatAttacks.warn_at(C, pos, r, delay, col)
	var inner: Dictionary = C.fx.warn(pos, r * 0.7, delay, col)
	var answers: Array = o.get("answer", []) if o.get("answer") is Array else [o.get("answer")]
	h["seal"] = pos
	_seals.append({"handle": h, "caster": c, "answer": answers, "on_dispel": o.get("on_dispel"),
		"el": el, "r": r, "strike": float(o.get("damage", 14.0)), "left": delay, "mark": mark, "inner": inner})
	return h


## A seal used to subscribe a closure holding its own unsubscribe function.
## The combat system already receives element hits. Its clock and teardown
## now own the marks, including a dead caster, interrupted drill or reload.
func _retire(rune: Dictionary) -> void:
	rune.handle.dead = true
	C.fx.kill(rune.mark)
	C.fx.kill(rune.inner)


func _valid(rune: Dictionary) -> bool:
	var check = rune.caster.get("alive")
	return not rune.handle.dead and (not (check is Callable) or (check.is_valid() and check.call()))


func dispel(ev) -> void:
	if _seals.is_empty() or not (ev is Dictionary) or ev.get("team") != "player" or not (ev.get("pos") is Vector3):
		return
	for i in range(_seals.size() - 1, -1, -1):
		if i >= _seals.size():
			continue
		var rune := _seals[i]
		var pos: Vector3 = rune.handle.seal
		if not rune.answer.has(ev.get("element")) or not _valid(rune):
			continue
		var offset: Vector3 = ev.pos - pos
		var reach: float = rune.r + float(ev.get("radius", 1.0)) + 0.5
		if Vector2(offset.x, offset.z).length_squared() > reach * reach or absf(offset.y) > reach:
			continue
		_seals.remove_at(i)
		_retire(rune)
		C.fx.burst("clash", pos + Vector3(0, 0.4, 0), {"color": EL_COL.get(ev.element, Color.WHITE), "scale": 0.9})
		C.sfx("steam_sizzle", {"pos": pos, "vol": 0.6})
		var cb = rune.on_dispel
		if cb is Callable and cb.is_valid():
			cb.call()


func _tick_seals(dt: float) -> void:
	for i in range(_seals.size() - 1, -1, -1):
		if i >= _seals.size():
			continue
		var rune := _seals[i]
		var live := _valid(rune)
		rune.left -= dt
		if live and rune.left > 0.0:
			continue
		_seals.remove_at(i)
		_retire(rune)
		if live:
			var pos: Vector3 = rune.handle.seal
			C.fx.burst("hit_" + str(rune.el), pos + Vector3(0, 0.5, 0), {"scale": 1.3})
			C.fx.ring(pos, rune.r + 0.4, 0.35, EL_COL.get(rune.el, Color.WHITE))
			C.sfx("explosion_small", {"pos": pos, "vol": 0.6})
			strike_player(rune.caster, pos, rune.r + 0.1, rune.strike, rune.el)


## Answer an incoming spell of hers with the countering element so the two meet mid-air. Returns the bolt or {}.
## A field of one of her projectiles: magic's Proj objects and plain dictionaries alike.
static func pget(p, key: String, def = null):
	if p is Dictionary:
		return p.get(key, def)
	if p is Object and is_instance_valid(p):
		var v = p.get(key)
		return def if v == null else v
	return def


func counter_cast(c: Dictionary, proj, o: Dictionary = {}) -> Dictionary:
	if not bool(pget(proj, "alive", false)):
		return {}
	var el: String = str(o.get("el", ANSWER.get(str(pget(proj, "el", "sun")), "sun")))
	var from := hand_of(c)
	var sp := float(o.get("speed", 26.0))
	var pv: Vector3 = pget(proj, "vel", Vector3.ZERO)
	var pp: Vector3 = proj.pos
	var tt := from.distance_to(pp) / (sp + pv.length())
	var aim := pp + pv * tt
	var p := bolt(c, from, (aim - from).normalized(), {"el": el, "speed": sp, "size": float(o.get("size", 0.4)), "turn": 6.0,
		"target": proj, "damage": float(o.get("damage", 8.0)), "power": float(o.get("power", 1.1)), "life": 1.6, "data": {"counter": true}})
	C.fx.burst("charge_done", from, {"color": EL_COL.get(el, Color.WHITE), "scale": 0.7})
	C.sfx("cast_" + ("wind" if el == "sun" or el == "moon" else el), {"pos": from, "vol": 0.6})
	return p


## The nearest spell of hers flying at pos within range (or null).
func incoming_at(pos: Vector3, range := 12.0, min_dot := 0.8):
	var mg = G.sys("magic")
	var ml = mg.get("projectiles") if mg != null else null
	if not (ml is Array):
		return null
	var best = null
	var bd := range
	for p in ml:
		if not bool(pget(p, "alive", false)) or str(pget(p, "team", "player")) != "player":
			continue
		var d: Vector3 = pos - (p.pos as Vector3)
		var dl := d.length()
		if dl > bd or dl < 0.8:
			continue
		var v: Vector3 = pget(p, "vel", Vector3.ZERO)
		var vl := v.length()
		if vl < 1.0 or v.dot(d) / (dl * vl) < min_dot:
			continue
		best = p
		bd = dl
	return best


# ---- geometry ------------------------------------------------------------------------------------------------------

static func _seg_point_d2(a: Vector3, b: Vector3, p: Vector3) -> float:
	var ab := b - a
	var l2 := ab.length_squared()
	var t := 0.0 if l2 < 1e-8 else clampf((p - a).dot(ab) / l2, 0.0, 1.0)
	return (a + ab * t).distance_squared_to(p)


## Swept sphere (p0 + a·t) against an upright capsule at base, radius cr, height ch: t of the hit or 2.
static func _seg_capsule(p0: Vector3, a: Vector3, base: Vector3, cr: float, ch: float, rad: float) -> float:
	var y0 := base.y
	var y1 := base.y + ch
	var axis := Vector3(base.x, (y0 + y1) * 0.5, base.z)
	var l2 := maxf(1e-6, a.length_squared())
	var t := clampf((axis - p0).dot(a) / l2, 0.0, 1.0)
	var q := p0 + a * t
	var dh := maxf(0.0, Vector2(q.x - base.x, q.z - base.z).length() - cr)
	var dv := y0 - q.y if q.y < y0 else (q.y - y1 if q.y > y1 else 0.0)
	return t if Vector2(dh, dv).length() <= rad else 2.0


func _thing(pos: Vector3, mesh: Mesh, skin) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	m.mesh = mesh
	m.material_override = skin as Material
	C.world.add_child(m)
	m.global_position = pos
	return m


func _rock(pos: Vector3, s: float) -> MeshInstance3D:
	var m: MeshInstance3D = _rock_pool.pop_back() if not _rock_pool.is_empty() else null
	if m == null:
		if _rock_mesh == null:
			var sm := SphereMesh.new()
			sm.radius = 0.42
			sm.height = 0.8
			sm.radial_segments = 6
			sm.rings = 3
			_rock_mesh = sm
			_rock_mat = Look.toon(Color("#9a8268"))
		m = MeshInstance3D.new()
		m.mesh = _rock_mesh
		m.material_override = _rock_mat
		C.world.add_child(m)
	m.visible = true
	m.scale = Vector3.ONE * s
	m.global_position = pos
	return m
