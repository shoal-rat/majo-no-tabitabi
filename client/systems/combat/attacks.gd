class_name CombatAttacks
## Shared attack pieces (web src/combat/attacks.js): telegraphs, melee arcs, shockwaves, the beam bait, sky falls.
## Every hostile action is announced first (a sigil on the ground, a glow, a crouch) — never an unreadable hit.
## Camp foes threaten rather than delete: their blows land at CAMP_K.

const DARK := Color("#8a3cff")
const WARN := Color("#ff3b6b")
const CAMP_K := 0.6


static func camp_k(e) -> float:
	return CAMP_K if e is Foe and e.camp != null and not e.boss else 1.0


## The fixed rim and advancing time cue share one cancellable handle.
static func warn_at(C, pos: Vector3, radius: float, dur: float, color = WARN) -> Dictionary:
	var y: float = C.ground_at(pos.x, pos.z, pos.y + 2.0)
	return C.fx.warn(Vector3(pos.x, y, pos.z), radius, dur, color)


## Is she inside a frontal arc of e (range m, half-angle rad)?
static func in_arc(C, e: Foe, range: float, half: float) -> bool:
	return in_arc_at(C, e, C.player.pos, range, half) if C.player_alive() else false


## A sidestep leaves a short-lived target only where she actually stood.
## Use exactly the live reach, angle, elevation and obstruction tests.
static func in_arc_at(C, e: Foe, at: Vector3, range: float, half: float) -> bool:
	var dx: float = at.x - e.pos.x
	var dz: float = at.z - e.pos.z
	var dy: float = at.y - e.pos.y
	var d := sqrt(dx * dx + dz * dz)
	if d > range + 0.4 or absf(dy) > maxf(2.2, e.height):
		return false
	# A melee reach must not extend through the wall that stopped the body.
	var hand := e.pos + Vector3.UP * clampf(e.height * 0.54, 0.45, 1.26)
	if d > 0.15 and C.wall_hit(hand, at + Vector3.UP - hand) != Vector3.ZERO:
		return false
	if d < 0.6:
		return true
	return (dx * sin(e.yaw) + dz * cos(e.yaw)) / d >= cos(half)


## Damage her from a foe, scaled by its attack multiplier; parry and perfect dodge are decided here.
static func hurt_player(C, e, amount: float, o: Dictionary = {}) -> float:
	if not C.player_alive() or spent(C, e):
		return 0.0
	var P = C.player
	var m: float = (e.atk_mul if e is Foe else 1.0) * camp_k(e)
	var a := roundf(amount * m)
	if e is Foe and e.mercy_floor != null:
		a = minf(a, maxf(0.0, floorf(float(P.hp) - float(e.mercy_floor))))
	if not (a > 0.0):
		return 0.0
	if e is Foe and CombatPacing.parry(C, e):
		return 0.0
	var from = o.get("from")
	if from == null and e is Foe:
		from = e.pos
	var dealt := float(P.take_damage(a, {"element": o.get("element"), "from": from, "knock": o.get("knock", 0.0), "source": e}))
	if dealt > 0.0 and e is Foe:
		e._hit_player_t = C.time
		CombatWards.affix_event(C, e, "on_hit_player", [])
	elif e is Foe and not (dealt > 0.0):
		CombatPacing.perfect_dodge(C, e)
	return dealt


## A scene has begun and `e` has forgotten her (CombatTypes.front): whatever of his is still in the air does her no harm.
static func spent(C, e) -> bool:
	return C.calm and e is Foe and not (e.boss or e.ignore_calm or e.persistent)


## Melee: hits if she is in the arc.
static func melee(C, e: Foe, range: float, half: float, dmg: float, o: Dictionary = {}) -> bool:
	C.fx.accents.claw(e, C.fx.color_of(o.get("color", DARK)), clampf(range, 1.1, 3.1))
	if not in_arc(C, e, range, half):
		return false
	if hurt_player(C, e, dmg, o) <= 0.0:
		return true
	C.fx.burst(str(o.get("burst", "hit_dark")), C.player.pos + Vector3(0, 1, 0), {"scale": float(o.get("scale", 0.9)), "color": o.get("color", DARK)})
	return true


## An expanding ring: she is hit if grounded within radius (jumping / dodging avoids it unless jumpable = false).
## o: {color, burst, shake, element, power, jumpable = true, knock = 7, falloff}
static func shockwave(C, e, pos: Vector3, radius: float, dmg: float, o: Dictionary = {}) -> bool:
	var at := Vector3(pos.x, C.ground_at(pos.x, pos.z, pos.y + 2.0), pos.z)
	var col = o.get("color", DARK)
	var burst := str(o.get("burst", "dust"))
	var icy := burst == "shatter_ice"
	var stone := burst == "shatter_rock"
	var hue: Color = Color("#45cfff") if icy else (Color("#ffac46") if stone else C.fx.color_of(col))
	C.fx.accents.wave(C, at, radius, hue, icy)
	C.fx.burst(burst, at, {"scale": radius / (6.8 if icy or stone else 4.5)})
	var physics = G.sys("physics")
	if physics and physics.has_method("blast"):
		physics.blast(at, radius, clampf(float(o.get("knock", 7.0)), 2.0, 10.0), 0.78)
	C.fx.shake(float(o.get("shake", 0.35)), 0.35)
	if o.get("element") != null:
		G.emit("element:applied", {"element": o.element, "pos": at, "radius": radius, "power": float(o.get("power", 1.0)),
			"team": "enemy", "source": e})
	if C.player_alive():
		var P = C.player
		var d := Vector2(P.pos.x - at.x, P.pos.z - at.z).length()
		var airborne: bool = float(P.pos.y) - C.ground_at(P.pos.x, P.pos.z, P.pos.y + 0.5) > 0.6
		if d <= radius and not (o.get("jumpable", true) != false and airborne):
			var k := 1.0 - 0.5 * d / radius if o.get("falloff", false) else 1.0
			hurt_player(C, e, dmg * k, {"element": o.get("element"), "from": at, "knock": float(o.get("knock", 7.0))})
			return true
	return false


## The telegraphed beam (对波 bait): the foe gathers light for windup s (a glow at its head, a sigil under her), then a
## beam tracks her for dur s. Raising the guard into it starts the struggle (beams.gd); losing it blasts the caster.
## o: {windup = 1.4, dur = 3.2, power = 0.35, color, el, track = 0.8}. Returns false if busy.
static func beam_attack(C, e: Foe, o: Dictionary = {}) -> bool:
	if e == null or e.dead or e.atk != null or not C.player_alive():
		return false
	var P = C.player
	var windup := float(o.get("windup", 1.4))
	var dur := float(o.get("dur", 3.2))
	var col = o.get("color", Color("#ffe9b0"))
	e.attack("beam", windup, dur + 0.4, func(en, _a):
		var org := Vector3(en.pos.x, en.pos.y + en.height * 0.75, en.pos.z)
		var dir: Vector3 = (P.pos + Vector3(0, 1, 0) - org).normalized()
		en.data["beam"] = C.beams.start({"caster": en, "team": "enemy", "origin": org, "dir": dir, "target": P,
			"power": float(o.get("power", 0.35)), "duration": dur, "strength": 1.0, "track": float(o.get("track", 0.8)),
			"el": o.get("el"), "color": col}), {
		"tell": func(en):
			C.fx.burst("charge_done", Vector3(en.pos.x, en.pos.y + en.height * 0.75, en.pos.z), {"color": col, "scale": 1.3})
			C.fx.accents.tells.disc(C, en, P.pos, 1.8, C.fx.color_of(col))
			C.sfx("charge", {"pos": en.pos, "vol": 0.9}),
		"during": func(en, _a, _dt): en.face(P.pos.x, P.pos.z, 0.016, 6.0),
		"cancel": func(en):
			if en.data.get("beam") != null:
				C.beams.stop(en.data.beam)
			en.data["beam"] = null,
	})
	return true


## A shard falling from the sky onto pos after delay (with a ground warning). o: {delay = 1.1, radius = 2.2, damage = 14, color, element}
static func sky_fall(C, e, pos: Vector3, o: Dictionary = {}) -> Dictionary:
	var delay := float(o.get("delay", 1.1))
	var radius := float(o.get("radius", 2.2))
	var at := Vector3(pos.x, C.ground_at(pos.x, pos.z, pos.y + 2.0), pos.z)
	var col = o.get("color", WARN)
	warn_at(C, at, radius, delay, col)
	return C.after(delay, func():
		C.fx.lightning(at + Vector3(0, 14, 0), at, o.get("color", DARK), 0.18, 0.25)
		shockwave(C, e, at, radius, float(o.get("damage", 14.0)), {"color": o.get("color", DARK), "burst": "hit_dark",
			"jumpable": false, "knock": 4.0, "shake": 0.15, "element": o.get("element")}))


static func flat_dir(from: Vector3, to: Vector3) -> Vector3:
	var d := Vector3(to.x - from.x, 0, to.z - from.z)
	return d / d.length() if d.length() > 1e-5 else Vector3(0, 0, 1)
