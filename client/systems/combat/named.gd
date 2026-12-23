class_name CombatNamed
## The five who have names. Each does one thing no other of its kind does, and each of them can be undone:
##   greymane     灰鬃  lies down in the tall grass and comes out behind her     watch where the grass parts; wind, fire or any hit finds him
##   crowfeather  鸦羽  takes the element she holds and casts it for 20 s         a perfect guard, his own bolt back, or a fall from the broom
##   redthroat    赤喉  heats the ground in three rings, one after another        step into the ring that has just burst, or stand in water
##   mossback     苔背  its moss mends it, one pulse every three seconds          burnt or frozen moss does nothing for 15 s
##   whitecrown   白冠  stands in a curtain of northern light                     his own lances turned back break it; else it lasts 14 s
## tricks.gd asks think() before the common trick of the kind; what lasts longer than one attack is kept in its `live`.

const Stock := preload("res://systems/combat/stock.gd")
const COL := {"prowl": Color("#d8d0b0"), "theft": Color("#b48cff"), "embers": Color("#ff7a2a"), "moss": Color("#8fdc7a"), "aurora": Color("#8ff0d8")}
const RINGS: Array[float] = [1.2, 4.3, 7.4, 10.5]
const RING_GAP := 0.62
const EYES := 0.55                 # s between his eyes and his teeth
const LIGHT_R := 4.6
const LIGHT_SEC := 14.0
const LIGHT_HITS := 2
const TAKEN_SEC := 20.0
const DRY_SEC := 15.0

static var C


static func install(c) -> void:
	C = c


## The named foe's own move, "" for everybody else.
static func own(e: Foe) -> String:
	if e.named == null:
		return ""
	var row = CombatTricks.named.get(str(e.named))
	return str(row.own) if row is Dictionary else ""


## Called while the foe is free to act; true when the tick is spent.
static func think(e: Foe, dt: float) -> bool:
	var D := e.data
	match own(e):
		"prowl":
			return _due(e, dt, [5.0, 7.0], [13.0, 16.0]) and _prowl(e)
		"theft":
			if D.has("taken"):
				return false
			return _due(e, dt, [3.5, 5.0], [12.0, 15.0]) and _theft(e)
		"embers":
			return _due(e, dt, [3.5, 5.0], [13.0, 16.0]) and _embers(e)
		"moss":
			_grow(e, dt)
		"aurora":
			var n := int(D.get("lights", 0))
			if n < 2 and e.atk == null and e.hp <= e.max_hp * (0.72 if n == 0 else 0.36):
				D["lights"] = n + 1
				return _aurora(e)
	return false


static func _due(e: Foe, dt: float, first: Array, every: Array) -> bool:
	var D := e.data
	if not D.has("own_t"):
		D["own_t"] = randf_range(first[0], first[1])
	D.own_t -= CombatTypes.haste_dt(e, dt)
	if D.own_t > 0.0 or e.atk != null:
		return false
	D.own_t = randf_range(every[0], every[1])
	return true


## Start it now (tests, films).
static func start(e: Foe) -> bool:
	match own(e):
		"prowl": return _prowl(e)
		"theft": return _theft(e)
		"embers": return _embers(e)
		"aurora": return _aurora(e)
	return false


static func _call_out(e: Foe, id: String) -> void:
	CombatTricks._say(e, "combat.trick." + id, COL[id])
	CombatTricks.meet(id)


static func busy(e: Foe, h: Dictionary, dt: float) -> bool:
	match h.kind:
		"prowl":
			_slink(e, h, dt)
			return true
		"aurora":
			_shine(e, h, dt)
			return true
	return false


## Kept things, every tick. false: over.
static func step(h: Dictionary, dt: float) -> bool:
	match h.kind:
		"prowl": return _prowl_step(h)
		"theft": return _theft_step(h)
		"aurora": return _aurora_step(h, dt)
	return false


static func finish(h: Dictionary) -> void:
	match h.kind:
		"prowl":
			h.by.data.erase("part")
			h.by.hidden = false
			h.by.sink = 0.0
			for o in h.eyes:
				C.fx.release(o)
		"theft":
			C.fx.release(h.orb)
			h.by.data.erase("taken")
			h.by.data["el"] = h.was
			var S = G.sys("spells")
			if S and S.has_method("give_back"):
				S.give_back(h.el)
		"aurora":
			h.by.data.erase("part")
			h.by.data.erase("light")
			if is_instance_valid(h.mi):
				h.mi.queue_free()


# ---- hooks ---------------------------------------------------------------------------------------------------------------

static func soften(e: Foe, info: Dictionary) -> float:
	if e.data.has("light") and not info.get("reflected", false):
		CombatTricks._shrug(e, "combat.turned", COL.aurora)
		return 0.0
	return 1.0


static func on_hurt(e: Foe, info: Dictionary) -> void:
	var h := CombatTricks.part_of(e)
	if h.get("kind") == "prowl" and not info.get("dot", false):
		_found(h)
	elif h.get("kind") == "aurora" and info.get("reflected", false):
		_crack(h)
	if own(e) == "moss" and (info.get("element") == "fire" or info.get("element") == "ice"):
		_wither(e, str(info.element))
	if e.data.has("taken") and info.get("reflected", false):
		restore(e)


static func on_element(ev: Dictionary, h: Dictionary, el: String) -> void:
	if h.kind == "prowl" and (el == "wind" or el == "fire") and CombatTricks.reaches(ev, h.by.pos + Vector3.UP * 0.6, 2.2):
		_found(h)


## She turned one of his blows aside, or he lost his broom: what he took goes back to her.
static func restore(e: Foe) -> void:
	for h in CombatTricks.live:
		if h.kind == "theft" and h.by == e:
			CombatTricks._end(h)
			var P = C.player
			C.fx.burst("feathers", e.center(), {"scale": 1.2, "color": COL.theft})
			C.fx.burst("charge_done", P.pos + Vector3.UP * 1.2, {"color": CombatShots.EL_COL.get(h.el, Color.WHITE), "scale": 1.2})
			C.sfx("pickup_gem", {"pos": P.pos})
			CombatTricks.solved("theft", P.pos + Vector3.UP * 2.3)
			CombatRogues.opening(e, 2.2)
			return


# ---- 灰鬃 the tall grass -----------------------------------------------------------------------------------------------------

static func _prowl(e: Foe) -> bool:
	var d := CombatTypes.dist_p(e)
	if d < 4.0 or d > 24.0 or not e.grounded or e.fear_t > 0.0 or C.player.on_broom or not _cover(e.pos):
		return false
	_call_out(e, "prowl")
	C.fx.burst("leaves", e.pos + Vector3.UP * 0.4, {"scale": 1.3})
	C.fx.burst("dust", e.pos, {"scale": 0.7})
	C.sfx("growl", {"pos": e.pos, "pitch": 0.55})
	C.sfx("leaves", {"pos": e.pos, "vol": 0.9})
	CombatTricks._begin("prowl", {"by": e, "side": 1.0 if randf() < 0.5 else -1.0, "next": 0.0, "out": -1.0, "eyes": [], "low": 1.0}, [e])
	return true


## Grass to lie down in: none on a road, on sand, in water.
static func _cover(at: Vector3) -> bool:
	var es = G.sys("elements")
	return es == null or not es.has_method("can_burn_at") or es.can_burn_at(at)


static func _slink(e: Foe, h: Dictionary, dt: float) -> void:
	var P = C.player
	h.low = move_toward(h.low, 1.0 if _cover(e.pos) else 0.0, dt * 4.0)       # across a road he has to run upright, for all to see
	e.sink = e.height * 0.94 * smoothstep(0.0, 0.35, h.t) * h.low
	e.hidden = h.t > 0.25 and h.low > 0.65
	if h.out >= 0.0:
		e.move = Vector3.ZERO
		e.face(P.pos.x, P.pos.z, dt, 14.0)
		e.sink *= 1.0 - 0.55 * smoothstep(0.0, 0.25, h.t - h.out + EYES)      # the head comes up out of the grass, the eyes first
		CombatTypes.anim(e, false)
		_glow_eyes(e, h)
		return
	# round her in a wide arc, then in behind her back
	var a: float = CombatBeasts._her_facing() + PI + h.side * maxf(0.0, 1.5 - h.t * 0.75)
	CombatTypes.go_toward(e, P.pos.x + sin(a) * 7.0, P.pos.z + cos(a) * 7.0, 8.4, dt, 0.4)
	CombatTypes.anim(e, true, true)
	if h.t > h.next:
		h.next = h.t + 0.17
		var ahead := e.pos + e.move * 0.05
		C.fx.burst("leaves", ahead + Vector3.UP * 0.25, {"scale": 0.42})
		var wind = G.sys("wake")
		if wind and wind.has_method("gust"):
			wind.gust(e.pos, 1.5, 0.75, e.move.normalized())
		if fmod(h.t, 0.5) < 0.17:
			C.sfx("leaves", {"pos": e.pos, "vol": 0.6, "pitch": 0.8})


static func _prowl_step(h: Dictionary) -> bool:
	var e: Foe = h.by
	if e.dead or e.dormant or e.stun_t > 0.0 or not e.aggro:
		return false
	var es = G.sys("elements")
	if es and es.has_method("is_burning_at") and es.is_burning_at(e.pos.x, e.pos.z):
		_found(h)
		return false
	var P = C.player
	if h.out < 0.0:
		var f := CombatBeasts._her_facing()
		var to := CombatAttacks.flat_dir(P.pos, e.pos)
		if h.t > 4.6 or h.t > 2.0 and to.x * sin(f) + to.z * cos(f) < -0.55 and CombatTypes.dist_p(e) < 9.5:
			h.out = h.t + EYES
			# two eyes light up in the grass, and he growls: that is the moment to turn round
			for k in 2 if h.low > 0.5 else 0:
				h.eyes.append(C.fx.orb(e.pos + Vector3.UP * 0.8, 0.10, Color("#ffc83a")))
			_glow_eyes(e, h)
			C.fx.flash(e.pos + Vector3.UP * 0.7, Color("#ffcf5a"), 3.0, 0.5, 8.0)
			C.sfx("growl", {"pos": e.pos, "pitch": 0.85, "vol": 1.0})
			CombatTricks.threat(e, 1.0)
		return true
	if h.t < h.out:
		return true
	e.cd = 0.0
	e.data["ready"] = 2.0
	C.fx.burst("leaves", e.center(), {"scale": 1.5})
	return false


## The two lights sit in his head, wherever it is just now.
static func _glow_eyes(e: Foe, h: Dictionary) -> void:
	if h.eyes.is_empty() or e.body == null:
		return
	if not h.has("rig"):
		var rigs := e.body.find_children("*", "Skeleton3D", true, false)
		h["rig"] = rigs[0] if not rigs.is_empty() else null
		h["bone"] = h.rig.find_bone("Head") if h.rig else -1
	var ahead := Vector3(sin(e.yaw), 0, cos(e.yaw))
	var head := e.head_pos(1.0) - Vector3.UP * e.sink
	if h.bone >= 0:
		head = h.rig.global_transform * h.rig.get_bone_global_pose(h.bone).origin
	for i in h.eyes.size():
		h.eyes[i].mi.global_position = head + ahead * 0.21 + Vector3.UP * 0.145 + ahead.cross(Vector3.UP) * (0.085 if i else -0.085)


static func _found(h: Dictionary) -> void:
	if not CombatTricks.live.has(h):
		return
	var e: Foe = h.by
	CombatTricks._end(h)
	C.fx.burst("leaves", e.center(), {"scale": 1.6})
	e.vel.y = 4.0
	CombatTricks.solved("prowl", e.head_pos(1.5))
	e.stun(1.2)
	CombatRogues.opening(e, 2.2)
	e.data["own_t"] = 13.0


# ---- 鸦羽 the stolen element ----------------------------------------------------------------------------------------------------

static func _theft(e: Foe) -> bool:
	var S = G.sys("spells")
	var P = C.player
	var el = S.get("selected") if S else null
	var d := CombatTypes.dist_p(e)
	if el == null or not S.knows(str(el)) or int(e.data.get("down", 0)) != 0 or d < 4.0 or d > 26.0:
		return false
	_call_out(e, "theft")
	e.attack("theft", 1.0, 0.5, func(en, _a):
		CombatRogues._gesture(en, "cast_throw")
		var from := CombatRogues.hand(en)
		var by: WeakRef = weakref(en)
		C.sfx("feathers", {"pos": from, "vol": 1.0})
		C._shots.bolt(CombatRogues._ctx(en), from, (P.pos + Vector3.UP - from).normalized(), {"el": "moon", "speed": 19.0, "size": 0.42,
			"damage": 4.0, "power": 0.8, "life": 2.6, "turn": 0.9, "color": COL.theft, "body": Stock.feather(), "skin": Stock.feather_mat(), "aimed": true,
			"data": {"on_impact": func(p, _at): _taken(p, by.get_ref())}}), {
		"tell": func(en):
			CombatRogues._gesture(en, "cast_raise")
			C.fx.accents.tells.disc(C, en, P.pos, 1.1, COL.theft)
			C.fx.burst("charge_done", CombatRogues.hand(en), {"color": COL.theft, "scale": 1.2})
			C.sfx("cast_dark", {"pos": en.pos, "vol": 0.8, "pitch": 1.2}),
		"during": func(en, _a, ddt): en.face(P.pos.x, P.pos.z, ddt, 10.0)})
	return e.atk != null


static func _taken(p: Dictionary, e) -> void:
	if e == null or e.dead:
		return
	if p.reflected:
		CombatTricks.solved("theft", e.head_pos(1.6), "theft_miss")
		CombatRogues.opening(e, 2.2)
		return
	var S = G.sys("spells")
	var el = S.get("selected") if S else null
	if not p.get("struck", false) or el == null or e.data.has("taken"):
		return
	S.hold_back(str(el), TAKEN_SEC)
	e.data["taken"] = true
	CombatTricks._begin("theft", {"by": e, "el": str(el), "was": e.data.get("el", "thunder"),
		"orb": C.fx.orb(e.head_pos(1.3), 0.34, CombatShots.EL_COL.get(str(el), COL.theft))})
	e.data["el"] = str(el)
	e.data["cd"] = 0.5
	var P = C.player
	C.fx.burst("feathers", P.pos + Vector3.UP, {"scale": 1.0, "color": COL.theft})
	C.ctext.text(P.pos + Vector3.UP * 2.3, G.t("combat.stolen", {"el": G.t("spells.book.%s.name" % el)}),
		{"kind": "call", "color": COL.theft, "size": 1.1, "dur": 1.8})
	C.sfx("debuff", {"pos": P.pos})
	G.emit("combat:stolen", {"id": str(el), "by": e, "sec": TAKEN_SEC})


## The stolen light circles his hat until it is hers again.
static func _theft_step(h: Dictionary) -> bool:
	var e: Foe = h.by
	if e.dead or e.dormant or h.t > TAKEN_SEC:
		return false
	var a: float = h.t * 2.6
	h.orb.mi.global_position = e.head_pos(1.12) + Vector3(cos(a) * 0.75, 0.18 * sin(a * 1.7), sin(a) * 0.75)
	return true


# ---- 赤喉 three rings of heat ------------------------------------------------------------------------------------------------------

static func _embers(e: Foe) -> bool:
	if CombatTypes.dist_p(e) > 11.5 or not e.grounded:
		return false
	_call_out(e, "embers")
	# from the inside out; once her blood is up (second phase) also the other way
	var order: Array = [2, 1, 0] if e.phase2 and randf() < 0.5 else [0, 1, 2]
	var at := e.pos
	var done := {"n": 0}
	e.attack("embers", 1.5, RING_GAP * 2.0 + 0.9, func(_en, _a): pass, {
		"tell": func(en):
			for k in 3:
				C.fx.accents.tells.band(C, en, at, RINGS[order[k]], RINGS[order[k] + 1], COL.embers, 1.5 + RING_GAP * k)
			en.play("leap", {"once": true, "speed": 0.55})
			C.sfx("fire_loop", {"pos": at, "vol": 0.6})
			C.sfx("rumble", {"pos": at, "vol": 0.8}),
		"during": func(en, a, _dt):
			while done.n < 3 and a.t >= 1.5 + RING_GAP * done.n:
				_burst(en, at, RINGS[order[done.n]], RINGS[order[done.n] + 1])
				done.n += 1})
	return e.atk != null


static func _burst(e: Foe, at: Vector3, r0: float, r1: float) -> void:
	var mid := (r0 + r1) * 0.5
	var n := int(roundf(lerpf(5.0, 11.0, float(G.quality.get("particles", 1.0))) * mid / 6.0)) + 3
	for i in n:
		var a := TAU * (i + randf() * 0.4) / n
		var p := Vector3(at.x + sin(a) * mid, 0, at.z + cos(a) * mid)
		p.y = C.ground_at(p.x, p.z, at.y + 1.5)
		C.fx.burst("hit_fire" if i % 2 else "embers", p + Vector3.UP * 0.4, {"scale": 1.1})
	C.fx.ring(at, r1, 0.35, COL.embers, 0.12)
	C.fx.flash(at + Vector3.UP, Color("#ff8a3a"), 6.0, 0.3, r1 + 8.0)
	C.fx.shake(0.16, 0.2)
	C.sfx("ignite", {"pos": at, "pitch": 0.75, "vol": 1.0})
	C.sfx("explosion_small", {"pos": at, "vol": 0.7})
	var P = C.player
	if not C.player_alive() or absf(P.pos.y - C.ground_at(P.pos.x, P.pos.z, P.pos.y + 0.6)) > 1.1:
		return
	var d := Vector2(P.pos.x - at.x, P.pos.z - at.z).length()
	if d < r0 - 0.1 or d > r1 + 0.1:
		return
	if sheltered(P.pos):
		C.fx.burst("steam", P.pos + Vector3.UP * 0.4, {"scale": 1.3})
		C.sfx("steam_sizzle", {"pos": P.pos})
		CombatTricks.solved("embers", P.pos + Vector3.UP * 2.2)
		return
	CombatAttacks.hurt_player(C, e, 17.0, {"knock": 4.0, "element": "fire", "from": at})


## Water of any kind under her feet or round her: a puddle, ice, steam, the shallows.
static func sheltered(at: Vector3) -> bool:
	if C.is_water(at.x, at.z):
		return true
	var es = G.sys("elements")
	if es and es.has_method("field_at"):
		for k in ["puddle", "icesheet", "steam", "frost"]:
			if es.field_at(at, k):
				return true
	return false


# ---- 苔背 the moss --------------------------------------------------------------------------------------------------------------------

static func _grow(e: Foe, dt: float) -> void:
	var D := e.data
	if not D.has("moss"):
		var crest = e.parts.get("crest")
		var mi: MeshInstance3D = null
		if crest is MeshInstance3D and crest.get_parent():
			mi = MeshInstance3D.new()
			mi.mesh = Stock.moss(e.node.get_meta("body"))
			mi.material_override = Stock.moss_mat()
			mi.transform = crest.transform
			crest.get_parent().add_child(mi)
			e.own(mi.queue_free)       # bodies are pooled: the next golem has no moss
		D["moss"] = {"mi": mi, "dry": 0.0, "pulse": 1.5, "glow": 0.0}
	var m: Dictionary = D.moss
	if m.glow > 0.0:
		m.glow = maxf(0.0, m.glow - dt * 1.2)
		if is_instance_valid(m.mi):
			MvDrawParam.put(m.mi, "pulse", m.glow)
	if m.dry > 0.0:
		m.dry -= dt
		if m.dry <= 0.0:
			C.fx.burst("leaves", e.head_pos(0.9), {"scale": 0.8})
		_tint(m, 1.0 if m.dry > 1.2 else maxf(0.0, m.dry / 1.2))
		return
	m.pulse -= dt
	if m.pulse > 0.0 or e.hp >= e.max_hp:
		return
	m.pulse = 3.0
	var n := roundf(e.max_hp * 0.024)
	e.hp = minf(e.max_hp, e.hp + n)
	CombatTricks.meet("moss")
	C.ctext.text(e.head_pos(1.12), "+%d" % n, {"kind": "word", "target": e, "color": COL.moss, "size": 0.95, "dur": 0.9})
	C.fx.burst("heal", e.head_pos(0.8), {"scale": 1.3, "color": COL.moss})
	C.fx.ring(e.pos, 2.4, 0.5, COL.moss)
	C.sfx("chime", {"pos": e.pos, "pitch": 0.6, "vol": 0.7})
	m.glow = 1.0


static func _tint(m: Dictionary, dry: float) -> void:
	if m.mi != null and is_instance_valid(m.mi) and not is_equal_approx(float(m.get("was", -1.0)), dry):
		m["was"] = dry
		MvDrawParam.put(m.mi, "dry", dry)


static func _wither(e: Foe, el: String) -> void:
	var m = e.data.get("moss")
	if not (m is Dictionary):
		return
	var fresh: bool = m.dry <= 0.0
	m.dry = DRY_SEC
	m.pulse = 3.0
	if fresh:
		C.fx.burst("embers" if el == "fire" else "shatter_ice", e.head_pos(0.9), {"scale": 1.4})
		C.fx.burst("smoke" if el == "fire" else "snow", e.head_pos(0.9), {"scale": 1.0})
		CombatTricks.solved("moss", e.head_pos(1.3), "moss" if el == "fire" else "moss_ice")
	_tint(m, 1.0)


# ---- 白冠 the northern light -----------------------------------------------------------------------------------------------------------

static func _aurora(e: Foe) -> bool:
	_call_out(e, "aurora")
	var mi := MeshInstance3D.new()
	mi.mesh = Stock.drum(6)
	mi.material_override = Stock.curtain_mat()
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.scale = Vector3(LIGHT_R, 7.4, LIGHT_R)
	C.world.add_child(mi)
	mi.global_position = Vector3(e.pos.x, e.pos.y - 0.3, e.pos.z)
	MvDrawParam.put(mi, "up", 0.0)
	e.data["light"] = true
	e.stop_attack()
	CombatTricks._begin("aurora", {"by": e, "mi": mi, "at": e.pos, "left": LIGHT_HITS, "crack": 0.0, "up": 0.0, "next": 1.4, "n": 0}, [e])
	e.play("attack", {"once": true, "speed": 0.6})
	C.fx.burst("sparkle_hang", e.head_pos(1.2), {"color": COL.aurora, "scale": 1.6})
	C.fx.ring(e.pos, LIGHT_R + 1.5, 0.6, COL.aurora)
	C.sfx("crystal", {"pos": e.pos, "pitch": 0.55, "vol": 1.0})
	C.sfx("shrine_bell", {"pos": e.pos, "pitch": 1.3, "vol": 0.6})
	# whoever stands inside is put out
	var P = C.player
	if P and CombatTypes.dist_p(e) < LIGHT_R + 0.4:
		P.vel += CombatAttacks.flat_dir(e.pos, P.pos) * 11.0
	return true


## In the light he does not run about: one lance after another, on an even beat that a guard can learn.
static func _shine(e: Foe, h: Dictionary, dt: float) -> void:
	var P = C.player
	e.move = Vector3.ZERO
	CombatTypes.go_toward(e, h.at.x, h.at.z, 2.0, dt, 0.4)
	e.face(P.pos.x, P.pos.z, dt, 8.0)
	CombatTypes.anim(e, e.move.length_squared() > 0.1)
	if e.atk != null or h.t < h.next or CombatTypes.dist_p(e) > 30.0:
		return
	h.next = h.t + 1.35
	h.n += 1
	e.attack("lance", 0.6, 0.25, func(en, _a):
		var from: Vector3 = en.head_pos(1.05)
		C._shots.bolt(CombatTypes.ctx(en), from, (P.pos + Vector3.UP * 1.05 - from).normalized(), {"el": "ice", "shape": "lance", "speed": 25.0,
			"size": 0.6, "damage": 9.0, "turn": 0.5, "life": 2.6})
		C.sfx("cast_ice", {"pos": from}), {
		"lock": false,
		"tell": func(en):
			C.fx.burst("charge_done", en.head_pos(1.05), {"color": Color("#c8fff0"), "scale": 1.0})
			C.fx.accents.tells.route(C, en, CombatAttacks.flat_dir(en.pos, P.pos), minf(20.0, CombatTypes.dist_p(en)), 0.5, COL.aurora)
			C.sfx("crystal", {"pos": en.pos, "pitch": 1.0 + 0.12 * (h.n % 3)})})


static func _aurora_step(h: Dictionary, dt: float) -> bool:
	var e: Foe = h.by
	if e.dead or e.dormant or not is_instance_valid(h.mi):
		return false
	if h.t > LIGHT_SEC or h.left <= 0 or not e.aggro:
		h.up = maxf(0.0, h.up - dt * (4.0 if h.left <= 0 else 0.9))
		e.data.erase("light")
		if h.up <= 0.0:
			return false
	else:
		h.up = minf(1.0, h.up + dt * 1.8)
		_stop_bolts(h)
	h.crack = maxf(0.0, h.crack - dt * 0.6) if h.left == LIGHT_HITS else h.crack
	MvDrawParam.put(h.mi, "up", h.up)
	MvDrawParam.put(h.mi, "crack", h.crack)
	return true


## Her bolts end at the curtain, where she can see that they do.
static func _stop_bolts(h: Dictionary) -> void:
	var S = G.sys("spells")
	if S == null or S.get("proj") == null or h.up < 0.6:
		return
	var o: Vector3 = h.at
	var list: Array = S.proj.list
	for i in range(list.size() - 1, -1, -1):
		var p = list[i]
		if not p.alive or p.team != "player":
			continue
		var a := Vector2(p.prev.x - o.x, p.prev.z - o.z).length()
		var b := Vector2(p.pos.x + p.vel.x * 0.017 - o.x, p.pos.z + p.vel.z * 0.017 - o.z).length()
		if a > LIGHT_R - 0.1 and b < LIGHT_R + 0.1 and p.pos.y < o.y + 5.4:
			var at := Vector3(o.x, p.pos.y, o.z) + CombatAttacks.flat_dir(o, p.pos) * LIGHT_R
			C.fx.accents.hit(at, at - o, 0.8, COL.aurora, 0.25)
			C.fx.burst("spark", at, {"color": COL.aurora, "scale": 0.8})
			if C.time - float(h.get("rap", -9.0)) > 0.2:
				h["rap"] = C.time
				C.sfx("crystal", {"pos": at, "pitch": 1.7, "vol": 0.5})
			S.proj.release(p, "light")


static func _crack(h: Dictionary) -> void:
	h.left -= 1
	var e: Foe = h.by
	h.crack = 0.6
	C.fx.ring(h.at, LIGHT_R, 0.4, COL.aurora, 0.10)
	C.sfx("shatter_crystal", {"pos": h.at, "pitch": 1.2})
	if h.left > 0:
		CombatTricks._say(e, "combat.cracked", COL.aurora)
		return
	h.crack = 1.0
	e.data.erase("light")
	C.fx.burst("shatter_ice", e.center(), {"scale": 2.2, "color": COL.aurora})
	C.fx.flash(e.center(), COL.aurora, 9.0, 0.5, 20.0)
	C.fx.shake(0.3, 0.35)
	C.hitstop(0.08)
	CombatTricks.solved("aurora", e.head_pos(1.4))
	e.stun(3.0)
	CombatRogues.opening(e, 3.6)
