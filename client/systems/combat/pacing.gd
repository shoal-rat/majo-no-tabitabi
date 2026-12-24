class_name CombatPacing
## Fight pacing (web src/combat/pacing.js): committed wind-ups, perfect dodge 「看破」, parry 「弹开了！」, rally
## 「背水一战」 (40 %, camp elites 50 %, named foes 33 %), a named foe's second phase 「气势一变」 at 66 %, tiered hit-stop,
## glints and starbursts, the killing-blow fling.

const RALLY_AT := 0.4
const RALLY_AT_ELITE := 0.5
const RALLY_AT_NAMED := 0.33
const PHASE2_AT := 0.66
const PERFECT_GUARD := 0.25
const PARRY_MANA := 14.0
const DODGE_MANA := 9.0
const MANA_COL := Color("#7fd8ff")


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
	# Keep time changes on the damage tick. The lens and sound for all
	# targets resolve together in feedback.gd after the last contact.
	var mine: bool = C.mine(info.get("source"))
	var quiet: bool = info.get("silent_hit", false) or info.get("kind") in ["beam", "field"]
	if mine and not quiet and info.get("kind") == "charm" and n >= 8.0:
		stop = maxf(stop, 0.016)
	if stop > 0.0 and mine and not quiet:
		C.hitstop(stop)
	if mine and not quiet and n < 24.0 and not exposed and (e.ward == null or e.ward.hp <= 0.0):
		var dir: Vector3 = C._push_dir(e, info, info.get("source"))
		var tint: Color = CombatShots.EL_COL.get(str(info.get("element")), Color("#ffd98c"))
		C.fx.accents.hit(e.center() - dir * (e.radius * 0.71), dir, 0.38 + n * 0.013, tint, 0.19)
	var now: float = C.time
	if committed(e) and now - e._glint_t > 0.22:
		e._glint_t = now
		C.fx.burst("spark", e.center(), {"scale": 0.55, "color": Color("#fff0c0")})
	if (n >= 24.0 or exposed) and not charm and now - e._burst_t > 0.15:
		e._burst_t = now
		if not info.get("silent_hit", false):
			var hue: Color = CombatShots.EL_COL.get(str(info.get("element")), Color("#ffac59"))
			C.fx.accents.hit(e.center(), C._push_dir(e, info, info.get("source")), clampf(0.69 + n * 0.011, 0.86, 1.61), hue)
		C.fx.starburst(e.center(), {"color": Color("#ffd27a") if exposed else Color("#fff4e0"),
			"radius": clampf(0.7 + n / 60.0, 0.7, 1.6), "dur": 0.2})


## A knocked-back foe hits a wall (combat.wall_slam, from foe.step's wall stop): dust and chips burst off the wall, the
## body squashes and rebounds, a thud; her blow that sent it gets a short stop and a camera jolt into the wall. Look
## only; at most every 0.25 s per foe.
static func wall_slam(C, e: Foe, wn: Vector3, speed: float) -> void:
	if C.time - float(e.data.get("_slam_t", -9.0)) < 0.25:
		return
	e.data["_slam_t"] = C.time
	var k := clampf((speed - 3.0) / 6.0, 0.0, 1.0)
	var at := Vector3(e.pos.x, e.pos.y + clampf(e.height * 0.5, 0.3, 1.2), e.pos.z) - wn * e.radius
	C.fx.accents.hit(at, wn, 0.85 + k, Color("#81e1ff") if e.def.get("asset") == "sculpt_froststag" else Color("#ffae65"))
	C.fx.burst("dust", at, {"scale": 0.51 + 0.39 * k})
	C.fx.burst("hit_earth", at, {"scale": 0.5 + 0.5 * k})
	var ph = G.sys("physics")
	if ph and ph.has_method("chunks") and ph.has_method("near_camera") and ph.near_camera(at):
		var up := wn.normalized()
		var side := up.cross(Vector3.UP)
		if side.length_squared() < 1e-4:
			side = Vector3.RIGHT
		var b := Basis(side.normalized(), up, side.normalized().cross(up))
		ph.chunks(at + wn * 0.1, b, 2 + int(4.0 * k), {"size": [0.08, 0.2], "speed": [2.0, 5.0], "cone": 55.0})
	FoeBody.recoil(e, wn, 12.0 + 30.0 * k)
	C.sfx("hit_heavy", {"pos": e.pos, "vol": 0.45 + 0.4 * k, "pitch": 0.75})
	if C.mine(e.hit_by):
		if k > 0.25 and absf(Engine.time_scale - 1.0) < 0.01:
			C.hitstop(0.03 + 0.03 * k)
		C.fx.shake(0.1 + 0.12 * k, 0.2)
		cam_beat(-wn, 0.06 + 0.1 * k, 0.25 * k)


## The camera's answer to a beat: a kick along dir (k m), a push-in (punch 0-1; 0 = none).
static func cam_beat(dir: Vector3, k: float, punch := 0.0) -> void:
	var cam = G.sys("camera")
	if cam == null:
		return
	if k > 0.0 and cam.has_method("kick"):
		cam.kick(dir, k)
	if punch > 0.0 and cam.has_method("punch"):
		cam.punch(punch)


## She takes a blow (any source: melee, bolts, beams): a short stop and a shake pushed along the blow, so her hit
## lands as hard as hers do. DoTs and chip damage under 3 stay quiet.
static func her_hit(C, ev) -> void:
	if not (ev is Dictionary) or ev.get("dot", false) or ev.get("guarded", false):
		return
	var a := float(ev.get("amount", 0.0))
	if a < 3.0 or absf(Engine.time_scale - 1.0) > 0.01:
		return
	C.hitstop(0.035 + minf(0.035, a * 0.0015))
	C.fx.shake(clampf(0.1 + a * 0.008, 0.1, 0.32), 0.22)
	var P = C.player
	var from = ev.get("from")
	var cam = G.sys("camera")
	if P and from is Vector3 and cam and cam.has_method("kick"):
		cam.kick(P.pos - from, clampf(0.08 + a * 0.004, 0.08, 0.2))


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
	if e == null or e.dead or C.time - e._read_t < 1.5 or not close(C, e) or not C._shots.dodge_origin().is_finite():
		return false
	C._shots.end_evade()
	e._read_t = C.time
	e.exposed_t = maxf(e.exposed_t, 1.8)
	C.ctext.text(Vector3(e.pos.x, e.pos.y + e.height + 0.55, e.pos.z), G.t("combat.read"),
		{"kind": "word", "target": e, "color": Color("#d8f6ff"), "size": 1.0, "dur": 1.2})
	C.fx.accents.hit(C.player_pos() + Vector3.UP, C.player_pos() - e.pos, 1.26, Color("#77dfff"), 0.50)
	if G.params.has("nohitstop") or not C.guardians.dodge_beat(true):
		C.hitstop(0.05)
	cam_beat(Vector3.ZERO, 0.0, 0.4)
	reward(C, e.center(), DODGE_MANA)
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
	C._shots.end_evade()
	e.exposed_t = maxf(e.exposed_t, 2.2)
	e.stun(0.6)
	var gc := Vector3(P.pos.x + sin(P.yaw) * 0.6, P.pos.y + 1.1, P.pos.z + cos(P.yaw) * 0.6)
	C.fx.accents.shield(gc, v, Color("#ffc34f"))
	C.fx.accents.hit(gc, v, 1.82, Color("#ffbd4b"), 0.48)
	C.fx.starburst(gc, {"color": Color("#ffe6a6"), "radius": 1.6, "dur": 0.25})
	C.fx.burst("clash", gc, {"color": Color("#ffe6a6")})
	C.ctext.text(Vector3(P.pos.x, P.pos.y + 2.1, P.pos.z), G.t("spells.msg.perfect"), {"kind": "call", "color": Color("#ffe6a6"), "dur": 0.9})
	C.sfx("guard", {"pos": P.pos, "vol": 0.9, "pitch": 1.3})
	C.hitstop(0.08)
	cam_beat(gc - Vector3(P.pos.x, gc.y, P.pos.z), 0.12, 0.7)
	reward(C, e.center(), PARRY_MANA)
	G.emit("enemy:read", {"enemy": e, "parry": true})
	return true


## A blow read or turned aside pays at once: some of its force runs into her as mana, and the small spell in her hand
## is ready again. Not in Fran's bout: that one is fought as it was written.
static func reward(C, from: Vector3, mana: float) -> void:
	var P = C.player
	var S = G.sys("spells")
	if P == null or P.dead or C.spar.active:
		return
	if S and S.get("selected") != null and S.has_method("ready_again"):
		S.ready_again(str(S.selected), "small")
	if not P.has_method("add_mana") or P.mana >= P.max_mana - 0.5:
		return
	P.add_mana(mana)
	var at: Vector3 = P.pos + Vector3.UP * 1.1
	C.fx.beam(from, at, 0.09, MANA_COL, 0.24)
	C.fx.burst("charge_done", at, {"color": MANA_COL, "scale": 0.7})
	C.sfx("pickup_gem", {"pos": P.pos, "vol": 0.5, "pitch": 1.2})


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
