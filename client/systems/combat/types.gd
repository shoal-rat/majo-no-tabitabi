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
	CombatTricks.install(c)


static func P():
	return C.player


## Horizontal distance from e to her.
static func dist_p(e: Foe) -> float:
	var pp: Vector3 = C.player_pos()
	return Vector2(pp.x - e.pos.x, pp.z - e.pos.z).length()


static func haste_dt(e: Foe, dt: float) -> float:
	return dt * e.haste * (1.35 if CombatTricks.quick(e) else 1.0)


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
	e.play(("run" if run else "move") if moving or e.shoved > 1.2 else ("fly" if e.fly else "idle"))


static func speed_of(e: Foe, fallback := 2.0) -> float:
	return float(e.def.get("speed", fallback)) * (1.2 if CombatTricks.quick(e) else 1.0)


## Roadside groups only. A sound pulls a patrol's attention, never a duel,
## a named enemy or a foe already exchanging blows with the player.
static func hear(ev: Dictionary) -> void:
	if not C or C.calm or G.mode != "play" or not C._is_player(ev.get("source")):
		return
	var at: Vector3 = ev.pos
	var radius := float(ev.radius)
	for e: Foe in C.enemies:
		if not e.can_stray() or e.dead or e.dormant or e.held or e.aggro or e.atk != null or e.stun_t > 0.0:
			continue
		var distance := e.pos.distance_to(at)
		if distance < 2.0 or distance > radius or e.home.distance_to(at) > 26.0 or C.time < e.listen_after:
			continue
		if C.solid_fraction(e.center(), at + Vector3.UP * 0.5 - e.center()) < 0.93:
			continue
		e.rustle = at
		e.listen_t = 4.8
		e.listen_after = C.time + 8.0
		e.notice = 0.0


static func _follow_sound(e: Foe, dt: float) -> void:
	e.listen_t = maxf(0.0, e.listen_t - dt)
	var at := e.rustle
	if e.listen_t > 4.36 or e.listen_t < 0.7:
		e.face(at.x, at.z, dt)
		e.move = Vector3.ZERO
	else:
		go_toward(e, at.x, at.z, minf(speed_of(e) * 0.75, 3.2), dt, 1.4)
	anim(e, e.move.length_squared() > 0.05)
	if e.listen_t == 0.0:
		e.data["wp"] = {"x": e.home.x, "z": e.home.z, "rest": false}
		e.data["wt"] = 6.0


## Is something solid between its eyes and her? One ray, staggered over the foes; the answer stays in e.screened.
static func _look(e: Foe, pp: Vector3) -> void:
	if C.time < e.sight_after:
		return
	e.sight_after = C.time + 0.13 + (e.id % 5) * 0.012
	var eye := e.center() + Vector3.UP * e.height * 0.28
	e.screened = C.solid_fraction(eye, pp + Vector3.UP - eye) < 0.97


## A glimpse first stops the patrol, then turns it towards the noise. Sight
## checks are staggered and only needed near a player who could be detected.
static func _sense(e: Foe, dt: float, d: float, up: float, sight: float, reach: float) -> bool:
	var pl = P()
	var pp: Vector3 = pl.pos
	var delta := pp - e.pos
	var facing := (delta.x * sin(e.yaw) + delta.z * cos(e.yaw)) / maxf(d, 0.01)
	var flying: bool = pl.on_broom
	var fast: bool = flying and pl.boosting
	var skim: bool = C.skim and not fast
	var height := absf(up)
	var near := d < 2.65 and height < 3.0
	var audible := 9.0 if fast else (2.7 if skim else (5.0 if pl.speed > 5.0 else 3.0))
	if pl.gliding:
		audible *= 0.45               # wings of light make no sound
	if C.hush:
		audible *= 0.35
	var range_k := 0.31 if skim else (1.13 if fast else 1.0)
	var visible := facing > 0.18 and d < sight * range_k and height < reach
	if (visible or d < audible or e.aggro) and d < 35.0:
		_look(e, pp)
	if e.aggro or C.time - e.last_hit_t < 0.5:
		e.listen_t = 0.0
		e.notice = 0.0
		var lost := d > maxf(26.0, sight * 1.5) or height > reach + 4.0 or (d > 6.0 and (e.screened or skim))
		e.lost_t = e.lost_t + dt if lost and C.time - e.last_hit_t > 2.0 else 0.0
		if e.lost_t >= 1.65:
			e.aggro = false
			e.lost_t = 0.0
			e.data["wp"] = {"x": e.home.x, "z": e.home.z, "rest": false}
			e.data["wt"] = 6.0
			e.data["dive"] = 0.0
			e.data["swoop"] = 0.0
			e.data["charge"] = 0.0
			return false
		return true
	if near and not e.screened:
		e.listen_t = 0.0
		return true
	if e.listen_t > 0.0:
		_follow_sound(e, dt)
		return false
	var heard := d < audible and height < audible
	if not e.screened and (heard or visible):
		e.notice += dt / (0.50 if fast else (0.80 if heard else 1.25))
	else:
		e.notice = maxf(0.0, e.notice - dt * 1.55)
	if e.notice >= 1.0:
		e.notice = 0.0
		e.lost_t = 0.0
		return true
	if e.notice > 0.0:
		e.move = Vector3.ZERO
		if e.notice > 0.16 and not e.screened:
			e.face(pp.x, pp.z, dt, 4.2)
		anim(e, false)
	return false


## She smells of something better than herself (campfire brew "feed"): a wild beast lets her be, until she strikes at it.
static func _tame(e: Foe) -> bool:
	return e.type in ["wolf", "froststag", "embersnake"] and not e.elite and e.hp >= e.max_hp and C.time - e.last_hit_t > 6.0


## Aggro, calm, leash, fear (web beasts.js front). Returns busy | idle | fight.
static func front(e: Foe, dt: float) -> String:
	var Pl = P()
	if not C.player_alive() or G.mode != "play":
		e.move = Vector3.ZERO
		anim(e, false)
		return "busy"
	if e.data.get("leaving", false):
		return "busy"
	if e.data.has("quits"):
		C.goals.quit(e, dt)
		return "busy"
	if (C.calm or C.fed_beasts and _tame(e)) and not e.boss and not e.ignore_calm:
		e.notice = 0.0
		e.listen_t = 0.0
		e.aggro = false
		if e.atk != null:
			e.stop_attack()
		wander(e, dt, speed_of(e) * 0.4)
		anim(e, e.move.length_squared() > 0.05)
		return "idle"
	if e.step_attack(dt):
		return "busy"
	# a steam cloud hides her, or the heron's knot
	var el_sys = G.sys("elements")
	if C.veiled or el_sys and el_sys.has_method("concealed_at") and el_sys.concealed_at(Pl.pos):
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
	var detected: bool = (d < sight and up < reach) or C.time - e.last_hit_t < 0.5
	if detected and e.elite and not (e.aggro or e.boss or e.persistent or e.ignore_calm or d < 3.0 or C.time - e.last_hit_t < 0.5):
		_look(e, Pl.pos)              # an elite notices her at a glance, but not through a wall
		detected = not e.screened
	if e.can_stray():
		detected = _sense(e, dt, d, up, sight, reach)
		if not detected and (e.notice > 0.0 or e.listen_t > 0.0):
			return "idle"
	if not e.aggro and detected:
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
	return "busy" if CombatTricks.think(e, dt) else "fight"


## Fear of fire for beasts: a fire hit or a blaze at their paws sends them running for a moment.
static func scare(e: Foe, sec := 2.2) -> void:
	# The preceding drill invites her to ignite the field. The tutor's
	# conjuration still takes fire damage, but won't run out of class.
	if e.fear_t > 0.5 or e.elite or C.time < e._brave_t or e.stardust_wolf:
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
