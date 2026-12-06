class_name CombatPacing
## Fight pacing (web src/combat/pacing.js): committed wind-ups, perfect dodge 「看破」, parry 「弹开了！」, rally
## 「背水一战」 (40 %, camp elites 50 %, named foes 33 %), a named foe's second phase 「气势一变」 at 66 %, tiered hit-stop,
## glints and starbursts, the killing-blow fling.

const RALLY_AT := 0.4
const RALLY_AT_ELITE := 0.5
const RALLY_AT_NAMED := 0.33
const PHASE2_AT := 0.66
const PERFECT_GUARD := 0.25
const READ_WINDOW := 0.45


static func is_charm(C, info: Dictionary) -> bool:
	return info.get("element") == "sun" and C.mine(info.get("source"))


## A telegraphed attack still winding up: flinches do not cancel it.
static func committed(e: Foe) -> bool:
	return e.atk != null and not e.atk.fired and float(e.atk.windup) >= 0.3


static func hit_feedback(C, e: Foe, n: float, info: Dictionary, exposed: bool) -> void:
	var charm := is_charm(C, info)
	var stop := 0.0
	if info.get("shatter", false):
		stop = 0.09
	elif n >= 30.0:
		stop = 0.06
	elif n >= 18.0 and not charm:
		stop = 0.03
	if exposed and not charm:
		stop = maxf(stop, 0.035)
	if stop > 0.0:
		C.hitstop(stop)
	if n >= 30.0 or info.get("shatter", false):
		C.fx.shake(0.3 if info.get("shatter", false) else 0.18, 0.25)
	var now: float = C.time
	if committed(e) and now - e._glint_t > 0.22:
		e._glint_t = now
		C.fx.burst("spark", e.center(), {"scale": 0.55, "color": Color("#fff0c0")})
	if (n >= 24.0 or exposed) and not charm and now - e._burst_t > 0.15:
		e._burst_t = now
		C.fx.starburst(e.center(), {"color": Color("#ffd27a") if exposed else Color("#fff4e0"),
			"radius": clampf(0.7 + n / 60.0, 0.7, 1.6), "dur": 0.2})


static func check_rally(C, e: Foe) -> void:
	if e.rallied or e.dead or e.boss or e.def.get("rally", true) == false or not (e.max_hp > 0.0):
		return
	if e.named != null and not e.phase2 and e.hp <= e.max_hp * PHASE2_AT:
		second_phase(C, e)
	var line := RALLY_AT_NAMED if e.named != null else (RALLY_AT_ELITE if e.elite else RALLY_AT)
	if e.hp > e.max_hp * line:
		return
	e.rallied = true
	e.haste *= 1.2
	e.speed_mul *= 1.1
	e.cd = minf(e.cd, 0.35)
	var D := e.data
	if D.has("cd"):
		D.cd = minf(float(D.cd), 0.35)
	if D.has("big_cd"):
		D.big_cd = minf(float(D.big_cd), 0.5)
	if D.has("swoop_cd"):
		D.swoop_cd = minf(float(D.swoop_cd), 1.2)
	e.poise = e.poise_max
	C.fx.burst("charge_done", e.center(), {"color": Color("#ff6a3a"), "scale": 1.0 + e.radius * 0.6})
	C.ctext.text(Vector3(e.pos.x, e.pos.y + e.height + 0.6, e.pos.z), G.t("combat.rally"),
		{"kind": "word", "target": e, "color": Color("#ffa070"), "size": 1.0, "dur": 1.3})
	C.sfx("growl", {"pos": e.pos, "pitch": 1.5 if e.def.get("humanoid", false) else 0.9, "vol": 0.7})
	e.data["rally_aura"] = true
	G.emit("enemy:rally", {"enemy": e})


static func second_phase(C, e: Foe) -> void:
	e.phase2 = true
	var w = e.ward
	if w != null:
		w.hp = w.max
		w.down_t = 0.0
		w.fill = 0.01
		G.emit("enemy:ward", {"enemy": e, "state": "reform", "el": w.el})
	if float(e.def.get("armor", 0.0)) > 0.0 and not (e.armor > 0.0):
		e.armor = float(e.def.armor)
		var sh = e.parts.get("shards")
		if sh is Node3D:
			sh.visible = true
	e.poise = e.poise_max
	e.iframes = maxf(e.iframes, 0.8)
	e.exposed_t = 0.0
	var c := e.center()
	C.fx.burst("charge_done", c, {"color": Color("#fff0c0"), "scale": 1.4 + e.radius})
	C.fx.starburst(c, {"color": Color("#fff0c0"), "radius": 2.0 + e.radius, "dur": 0.35})
	C.ctext.text(Vector3(e.pos.x, e.pos.y + e.height + 0.7, e.pos.z), G.t("combat.phase2"),
		{"kind": "word", "target": e, "color": Color("#fff0c0"), "size": 1.15, "dur": 1.6})
	C.sfx("roar", {"pos": e.pos, "vol": 0.7})
	C.fx.shake(0.25, 0.3)
	G.emit("enemy:phase", {"enemy": e, "phase": 2})


## Only a blow from close by can be read or parried.
static func close(C, e: Foe) -> bool:
	var P = C.player
	return P != null and Vector2(e.pos.x - P.pos.x, e.pos.z - P.pos.z).length() < 8.0 + e.radius


## A dodge through a blow that would have landed: the attacker is open.
static func perfect_dodge(C, e: Foe) -> bool:
	if e == null or e.dead or C.time - C.last_dodge_t > READ_WINDOW or C.time - e._read_t < 1.5 or not close(C, e):
		return false
	e._read_t = C.time
	e.exposed_t = maxf(e.exposed_t, 1.8)
	C.ctext.text(Vector3(e.pos.x, e.pos.y + e.height + 0.55, e.pos.z), G.t("combat.read"),
		{"kind": "word", "target": e, "color": Color("#d8f6ff"), "size": 1.0, "dur": 1.2})
	C.hitstop(0.05)
	G.emit("enemy:read", {"enemy": e})
	return true


## Her guard raised within the perfect window, facing the attacker: the blow is turned aside whole.
static func parry(C, e: Foe) -> bool:
	var P = C.player
	if P == null or e == null or e.dead or not close(C, e) or C.guard_age() >= PERFECT_GUARD:
		return false
	var v := Vector3(e.pos.x - P.pos.x, 0, e.pos.z - P.pos.z)
	if v.length_squared() > 1e-4:
		v = v.normalized()
		if v.x * sin(P.yaw) + v.z * cos(P.yaw) < -0.1:
			return false
	e.exposed_t = maxf(e.exposed_t, 2.2)
	e.stun(0.6)
	var gc := Vector3(P.pos.x + sin(P.yaw) * 0.6, P.pos.y + 1.1, P.pos.z + cos(P.yaw) * 0.6)
	C.fx.starburst(gc, {"color": Color("#ffe6a6"), "radius": 1.6, "dur": 0.25})
	C.fx.burst("clash", gc, {"color": Color("#ffe6a6")})
	C.ctext.text(Vector3(P.pos.x, P.pos.y + 2.1, P.pos.z), G.t("spells.msg.perfect"), {"kind": "call", "color": Color("#ffe6a6"), "dur": 0.9})
	C.sfx("guard", {"pos": P.pos, "vol": 0.9, "pitch": 1.3})
	C.hitstop(0.08)
	G.emit("enemy:read", {"enemy": e, "parry": true})
	return true


## The killing blow throws a small creature's body a little before it dissolves.
static func fling(C, e: Foe) -> void:
	if e.actor != null or e.def.get("heavy", false) or e.boss or e.def.get("anchored", false):
		return
	var pp: Vector3 = C.player_pos()
	var v := Vector3(e.pos.x - pp.x, 0, e.pos.z - pp.z)
	if v.length_squared() < 1e-4:
		v = -Vector3(sin(e.yaw), 0, cos(e.yaw))
	v = v.normalized()
	e._fling = {"x": v.x * 4.5, "y": 3.2, "z": v.z * 4.5, "t": 0.55}


static func update_fling(C, e: Foe, dt: float) -> void:
	var f = e._fling
	if f == null or f.t <= 0.0:
		return
	f.t -= dt
	f.y -= 22.0 * dt
	e.pos += Vector3(f.x, f.y, f.z) * dt
	var gy: float = C.ground_at(e.pos.x, e.pos.z, e.pos.y + 1.0)
	if e.pos.y < gy:
		e.pos.y = gy
		f.y = 0.0
		f.x *= 0.5
		f.z *= 0.5
