class_name CombatTypes
## The bestiary table and the brain helpers every foe shares (web src/combat/types.js + beasts.js `front`).
## install(C) fills C.TYPES from beasts.gd, rogues.gd and guild.gd; brains are def.think(e, dt) Callables.

static var C


static func install(c) -> void:
	C = c
	var T: Dictionary = {}
	CombatBeasts.install(T)
	CombatRogues.install(T)
	CombatGuild.install(T)
	c.TYPES = T


static func P():
	return C.player


## Horizontal distance from e to her.
static func dist_p(e: Foe) -> float:
	var pp: Vector3 = C.player_pos()
	return Vector2(pp.x - e.pos.x, pp.z - e.pos.z).length()


static func haste_dt(e: Foe, dt: float) -> float:
	return dt * e.haste


static func head_pos(e: Foe, up := 0.8) -> Vector3:
	return e.head_pos(up)


static func go_toward(e: Foe, x: float, z: float, speed: float, dt: float, stop := 0.2) -> float:
	var dx := x - e.pos.x
	var dz := z - e.pos.z
	var d := sqrt(dx * dx + dz * dz)
	if d <= stop:
		e.move = Vector3.ZERO
		return d
	var s := speed * e.slow * e.speed_mul
	e.move = Vector3(dx / d * s, 0, dz / d * s)
	e.face(x, z, dt, 7.0)
	return d


## Circle her at radius r (dir ±1), easing toward that radius.
static func circle(e: Foe, r: float, speed: float, dt: float, dir := 1.0) -> void:
	var pp: Vector3 = C.player_pos()
	var dx := e.pos.x - pp.x
	var dz := e.pos.z - pp.z
	var d := maxf(0.01, sqrt(dx * dx + dz * dz))
	var rx := dx / d
	var rz := dz / d
	var tx := -rz * dir
	var tz := rx * dir
	var pull := clampf((d - r) * 0.6, -1.0, 1.0)
	var s := speed * e.slow * e.speed_mul
	e.move = Vector3((tx - rx * pull) * s, 0, (tz - rz * pull) * s)
	e.face(pp.x, pp.z, dt, 8.0)


static func flee_from(e: Foe, x: float, z: float, speed: float, dt: float) -> void:
	var dx := e.pos.x - x
	var dz := e.pos.z - z
	var d := maxf(0.01, sqrt(dx * dx + dz * dz))
	e.move = Vector3(dx / d * speed, 0, dz / d * speed)
	e.face(e.pos.x + dx, e.pos.z + dz, dt, 9.0)


static func wander(e: Foe, dt: float, speed := 1.2) -> void:
	var D := e.data
	D["wt"] = float(D.get("wt", 0.0)) - dt
	if D.wt <= 0.0 or not D.has("wp"):
		D.wt = 2.5 + randf() * 4.0
		var r := float(e.camp.get("r", 6.0) if e.camp is Dictionary else 6.0) * 0.8
		var a := randf() * TAU
		D["wp"] = {"x": e.home.x + cos(a) * r * randf(), "z": e.home.z + sin(a) * r * randf(), "rest": randf() < 0.45}
	if D.wp.rest:
		e.move = Vector3.ZERO
		return
	if go_toward(e, D.wp.x, D.wp.z, speed, dt, 0.5) <= 0.5:
		D.wp.rest = true


static func anim(e: Foe, moving: bool, run := false) -> void:
	if e.atk != null or e.stun_t > 0.0 or e.busy:
		return
	e.play(("run" if run else "move") if moving else ("fly" if e.fly else "idle"))


static func speed_of(e: Foe, fallback := 2.0) -> float:
	return float(e.def.get("speed", fallback))


## Aggro, calm, leash, fear (web beasts.js front). Returns busy | idle | fight.
static func front(e: Foe, dt: float) -> String:
	var Pl = P()
	if not C.player_alive() or G.mode != "play":
		e.move = Vector3.ZERO
		anim(e, false)
		return "busy"
	if e.data.get("leaving", false):
		return "busy"
	if C.calm and not e.boss and not e.ignore_calm:
		e.aggro = false
		if e.atk != null:
			e.stop_attack()
		wander(e, dt, speed_of(e) * 0.4)
		anim(e, e.move.length_squared() > 0.05)
		return "idle"
	if e.step_attack(dt):
		return "busy"
	# a steam cloud hides her
	var el_sys = G.sys("elements")
	if el_sys and el_sys.has_method("concealed_at") and el_sys.concealed_at(Pl.pos):
		if not e.aggro and e.data.get("seek") == null:
			wander(e, dt, speed_of(e) * 0.4)
			anim(e, e.move.length_squared() > 0.05)
			return "idle"
		if e.aggro:
			e.aggro = false
			e.stop_attack()
			e.data["seek"] = {"x": Pl.pos.x + (randf() - 0.5) * 5.0, "z": Pl.pos.z + (randf() - 0.5) * 5.0, "t": 4.0}
		var sk: Dictionary = e.data.seek
		sk.t -= dt
		if sk.t <= 0.0 or go_toward(e, sk.x, sk.z, speed_of(e) * 0.55, dt, 0.8) <= 0.8:
			if sk.t <= 0.0:
				e.data["seek"] = null
			else:
				e.move = Vector3.ZERO
		anim(e, e.move.length_squared() > 0.05)
		return "idle"
	e.data["seek"] = null
	var d := dist_p(e)
	var up: float = Pl.pos.y - e.pos.y
	var sight := float(e.def.get("sight", 14.0))
	var reach := 30.0 if e.fly or e.def.get("ranged", false) else 11.0
	if not e.aggro and ((d < sight and up < reach) or C.time - e.last_hit_t < 0.5):
		e.aggro = true
		e.cd = maxf(e.cd, 1.0 + randf() * 1.4)
		if e.on_aggro.is_valid():
			e.on_aggro.call()
		G.emit("enemy:aggro", {"enemy": e})
	var home = e.camp if e.camp != null else e.data.get("leash")
	if e.aggro and not e.persistent and not e.boss and home is Dictionary \
			and Vector2(Pl.pos.x - e.home.x, Pl.pos.z - e.home.z).length() > float(home.get("r", 8.0)) + 40.0:
		e.aggro = false
		e.hp = minf(e.max_hp, e.hp + e.max_hp * 0.5)
	if e.fear_t > 0.0:
		e.fear_t -= dt
		flee_from(e, Pl.pos.x, Pl.pos.z, speed_of(e, 3.0) * 1.25, dt)
		anim(e, true, true)
		return "busy"
	# bright sun scatters shades (combat._on_element_applied sets flee_t)
	if e.flee_t > 0.0 and e.material == "shade" and not e.def.get("brave", false):
		flee_from(e, Pl.pos.x, Pl.pos.z, speed_of(e, 3.0) * 1.4, dt)
		anim(e, true, true)
		return "busy"
	if not e.aggro:
		var cr := float(e.camp.get("r", 8.0)) if e.camp is Dictionary else 8.0
		if Vector2(e.pos.x - e.home.x, e.pos.z - e.home.z).length() > cr * 1.6:
			go_toward(e, e.home.x, e.home.z, speed_of(e) * 0.6, dt, 1.0)
			anim(e, true)
		else:
			wander(e, dt, speed_of(e) * 0.4)
			anim(e, e.move.length_squared() > 0.05)
		return "idle"
	return "fight"


## Fear of fire for beasts: a fire hit or a blaze at their paws sends them running for a moment.
static func scare(e: Foe, sec := 2.2) -> void:
	if e.fear_t > 0.5 or e.elite or C.time < e._brave_t:
		return
	e.fear_t = sec
	e._brave_t = C.time + sec + 6.0
	e.stop_attack()
	if C.time - e._fear_txt > 5.0:
		e._fear_txt = C.time
		C.ctext.text(Vector3(e.pos.x, e.pos.y + e.height + 0.5, e.pos.z), G.t("combat.fear"), {"kind": "word", "target": e, "color": Color("#ffb070"), "size": 0.9})
	C.sfx("growl", {"pos": e.pos, "pitch": 1.6, "vol": 0.6})


## A caster context for the shot patterns: e fires them while it lives.
static func ctx(e: Foe, hand = null, extra: Dictionary = {}) -> Dictionary:
	var c := {"owner": e, "team": "enemy", "alive": func(): return not e.dead, "dmg_k": e.atk_mul}
	if hand is Callable:
		c["hand"] = hand
	c.merge(extra, true)
	return c
