class_name CombatRogues
## People of the road (web src/combat/rogues.js): bandit mages who fight like duelling witches, the 黑帚 raiders who
## chase brooms through the sky, and a pickpocket witch who grabs a purse and runs for it on her broom.
##   caster  拦路魔法使  volleys in her element's colour; a signature cast every 6.5–9 s (fire seal, ice lances,
##                      lightning, water bubbles, rock barrage, gust); counter-casts, a shield against bombardment,
##                      sidesteps; a committed cast leaves a 1.2 s opening (exposed ×1.5)          hp 440  poise 175
##   raider  黑帚强盗    the same kit on a broom: circles 7 m above a walker, strafes a rider, swoops (10, knock 6);
##                      wind / thunder / a heavy hit / a stagger throws him off (stun 2.2 s, open 3.5 s); on foot a
##                      slower mage, he calls the broom back after 8–11 s                         hp 640  poise 130
##   thief   扒手魔女    creeps up on a walker at 6.6 m/s, lifts 22 % of her stardust (6–45) or a dango, flees on
##                      a broom at 17.5 m/s throwing glitter (3); a hit shakes 30 % loose, wind / thunder / < 45 %
##                      hp knocks her down; caught: the purse back + 15                          hp 64   poise 22
## Also the costume kit the guild (guild.gd) wears: wear(e, look_id, look) / strip(e), the broom (mount), rig(e).
## Items: the first of G.sys("inventory" | "gameplay" | "save") with add_item(id, n) / item_count(id); else
## save.state.inventory (+ "inventory:changed" {id, count, delta}, the web addItem event).

static var C
static var _stagger_fn := Callable()
static var _mats: Dictionary = {}
static var _meshes: Dictionary = {}

const LOOKS := {
	"caster": {"cloak": 0x6e4f86, "hat": 0x46345a, "band": 0xd0703a, "scarf": 0x8a7458},
	"raider": {"cloak": 0x33303e, "hat": 0x26232e, "band": 0xb83a3a, "scarf": 0x5a2a2e, "feather": 0x15151c},
	"thief": {"cloak": 0x6a9a4a, "hat": null, "scarf": 0xd8c27a},
}
const MAGE_ELS := ["fire", "ice", "thunder", "water", "wind", "earth"]
const MAGE_CFG := {"counter": 0.45, "guard": 0.3, "dodge": 0.25, "range": [8.0, 14.0]}
const RAIDER_CFG := {"counter": 0.35, "guard": 0.25, "dodge": 0.0, "range": [9.0, 14.0], "ccd": 4.0}


static func install(T: Dictionary) -> void:
	C = CombatTypes.C
	T["caster"] = {"humanoid": true, "asset": "char_villager_c", "tint": "rogue_caster", "hp": 440, "radius": 0.45, "height": 1.7,
		"speed": 3.8, "sight": 22, "material": "flesh", "ranged": true, "drops": {"stardust": [5, 8], "heart": 0.4}, "poise": 175,
		"stagger_t": 1.3, "cfg": MAGE_CFG,
		"on_spawn": func(e): caster_spawn(e), "think": func(e, dt): mage_think(e, dt), "on_death": func(e, _by): _on_death(e)}
	var rc: Dictionary = MAGE_CFG.duplicate(true)
	rc["range"] = [7.0, 12.0]
	T["raider"] = {"humanoid": true, "asset": "char_town_a", "tint": "rogue_raider", "hp": 640, "radius": 0.5, "height": 1.7,
		"speed": 3.6, "sight": 30, "material": "flesh", "ranged": true, "fly": true, "hover": 1.2,
		"drops": {"stardust": [6, 9], "heart": 0.4}, "poise": 130, "stagger_t": 1.3, "cfg": rc,
		"on_spawn": func(e): raider_spawn(e), "think": func(e, dt): raider_think(e, dt),
		"on_damaged": func(e, _n, info): raider_damaged(e, info), "on_crash": func(e): knock_off(e),
		"on_death": func(e, _by): _on_death(e)}
	T["thief"] = {"humanoid": true, "asset": "char_villager_b", "tint": "rogue_thief", "hp": 64, "radius": 0.42, "height": 1.6,
		"speed": 4.4, "sight": 0, "material": "flesh", "fly": false, "hover": 1.2, "drops": {"stardust": [2, 3]}, "poise": 22,
		"no_knock": false, "rally": false,
		"on_spawn": func(e): thief_spawn(e), "think": func(e, dt): thief_think(e, dt),
		"on_damaged": func(e, _n, info): thief_damaged(e, info), "on_death": func(e, _by): _thief_down(e)}
	# the stagger of a mounted rider throws him off the broom too
	if _stagger_fn.is_valid():
		G.off("enemy:stagger", _stagger_fn)
	_stagger_fn = func(ev): _on_stagger(ev)
	G.on("enemy:stagger", _stagger_fn)


# ---- spawn / cleanup -------------------------------------------------------------------------------------------------

static func caster_spawn(e: Foe) -> void:
	_body(e, "caster")
	var el = e.opts.get("element")
	e.data.merge({"el": el if el is String and el != "" else MAGE_ELS[(e.id * 5) % MAGE_ELS.size()], "cd": 1.5,
		"big_cd": 3.0 + randf() * 2.0, "ccd": 1.0, "gcd": 0.0, "dcd": 0.0, "side": 1.0, "side_t": 0.0, "guard": null,
		"guard_t": 0.0}, true)
	e.own(func(): _cleanup(e))


static func raider_spawn(e: Foe) -> void:
	_body(e, "raider")
	var el = e.opts.get("element")
	e.data.merge({"el": el if el is String and el != "" else ("wind" if e.id % 2 else "thunder"), "cd": 1.8,
		"big_cd": 4.0 + randf() * 2.0, "ccd": 1.5, "gcd": 0.0, "dcd": 0.0, "side": 1.0, "side_t": 0.0,
		"swoop_cd": 3.0 + randf() * 2.0, "down": 0, "swoop": 0.0, "swoop_v": Vector3.ZERO, "swoop_y": 0.0, "hit": false,
		"remount_t": 0.0, "dy": 0.0, "guard": null, "guard_t": 0.0}, true)
	mount(e, true)
	e.own(func(): _cleanup(e))


static func thief_spawn(e: Foe) -> void:
	_body(e, "thief")
	e.data.merge({"state": "sneak", "sneak_t": 40.0, "loot": 0, "dango": 0, "flee_t": 0.0, "pellet_t": 2.0, "dy": 0.0}, true)
	mount(e, false)
	e.persistent = true
	e.on_zero = func(_info): C.kill(e, "caught")
	e.own(func(): _cleanup(e))


static func _body(e: Foe, look: String) -> void:
	if e.actor:
		e.data["rig"] = e.actor
	strip(e)
	wear(e, look, LOOKS[look])


## Dying: the rig takes the body back so the death clip plays (combat.kill reads e.actor right after on_death).
static func _on_death(e: Foe) -> void:
	_guard_stop(e)
	var a = e.data.get("rig")
	if is_instance_valid(a):
		e.actor = a
		a.scale = Vector3.ONE


## Disposal (dead or streamed out): the pooled body goes back plain — no costume, no broom, rig restored.
static func _cleanup(e: Foe) -> void:
	_on_death(e)
	strip(e)
	e.data.erase("rig")
	e.on_zero = Callable()


static func _on_stagger(ev) -> void:
	if ev is Dictionary:
		var en = ev.get("enemy")
		if en is Foe and en.type == "raider":
			knock_off(en)


# ---- body: rig, costume, broom ---------------------------------------------------------------------------------------

## The rig of a humanoid foe (also while a rider has it parked, see mount()).
static func rig(e: Foe) -> Actor:
	var a = e.data.get("rig")
	if is_instance_valid(a):
		return a
	return e.actor


static func _anim(e: Foe, state: String, o: Dictionary = {}) -> void:
	var a := rig(e)
	if a and a.has(state):
		a.play(state, o)


static func _gesture(e: Foe, state: String) -> void:
	_anim(e, state, {"layer": "upper", "restart": true})


## Put look_id on e's body: built once per (pooled) body, then shown; every other costume on that body is hidden.
## look {cloak, hat (null: hood only), band, feather, scarf, wand = true} (web bodies.js dressRogue). Returns the parts.
static func wear(e: Foe, look_id: String, look: Dictionary) -> Array:
	var a := rig(e)
	if a == null or a.skeleton == null:
		return []
	var reg: Dictionary = e.parts.get("costume", {})
	e.parts["costume"] = reg
	if not reg.has(look_id):
		reg[look_id] = _dress(a, look)
		# One attachment and one set of grip / capsule bones per rig.
		if look.get("wand", true) != false:
			if not is_instance_valid(e.parts.get("rogue_wand")):
				e.parts["rogue_wand"] = PlayerProps.equip_wand(a)
			reg[look_id].append(e.parts.rogue_wand)
	for k in reg:
		for n in reg[k]:
			if is_instance_valid(n):
				n.visible = n in reg[look_id]
	return reg[look_id]


## Hide every costume part, the rider's broom and a FoeBody.dress hat on e's body (a pooled body comes back plain).
static func strip(e: Foe) -> void:
	var reg = e.parts.get("costume")
	if reg is Dictionary:
		for k in reg:
			for n in reg[k]:
				if is_instance_valid(n):
					n.visible = false
	for k in ["rogue_broom", "hat"]:
		var n = e.parts.get(k)
		if is_instance_valid(n) and n is Node3D:
			n.visible = false


static func _dress(a: Actor, look: Dictionary) -> Array:
	var parts: Array = []
	var cm := _mat(int(look.cloak))
	var cloak := Node3D.new()
	cloak.name = "rogue_cloak"
	var mantle := _piece("cloak", cm, Vector3(0, -0.39, -0.03))
	mantle.scale = Vector3(1.12, 1, 1)
	cloak.add_child(mantle)
	cloak.add_child(_piece("hood", cm, Vector3(0, 0.02, -0.02)))
	a.attach(cloak, "upperChest", Vector3(0, 0.16, -0.01))
	parts.append(cloak)
	if look.get("hat") != null:
		var hm := _mat(int(look.hat))
		var hat := Node3D.new()
		hat.name = "rogue_hat"
		var cone := _piece("hat", hm, Vector3(-0.03, 0.23, 0))
		cone.rotation.z = 0.14
		hat.add_child(cone)
		hat.add_child(_piece("brim", hm, Vector3.ZERO))
		if look.get("band") != null:
			hat.add_child(_piece("band", _mat(int(look.band)), Vector3(0, 0.035, 0)))
		if look.get("feather") != null:
			var f := _piece("feather", _mat(int(look.feather)), Vector3(0.2, 0.12, -0.03))
			f.rotation.z = -0.9
			f.scale = Vector3(1, 1, 0.3)
			hat.add_child(f)
		a.attach(hat, "head", Vector3(0, 0.17, -0.01), Vector3(-0.12, 0, 0))
		parts.append(hat)
	if look.get("scarf") != null:
		var s := _piece("scarf", _mat(int(look.scarf)), Vector3.ZERO)
		a.attach(s, "head", Vector3(0, 0.035, 0.005))
		parts.append(s)
	return parts


static func _piece(k: String, m: Material, at: Vector3) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = _mesh(k)
	mi.material_override = m
	mi.position = at
	return mi


static func _mat(c: int) -> Material:
	if not _mats.has(c):
		_mats[c] = Look.toon(Color.hex((c << 8) | 0xff))
	return _mats[c]


## Shared meshes of the kit (web bodies.js cloakGeo / hatGeo), metres.
static func _mesh(k: String) -> Mesh:
	if _meshes.has(k):
		return _meshes[k]
	var m: Mesh
	match k:
		"cloak":
			m = _cyl(0.18, 0.4, 0.78, 18, false)
		"hood":
			var tm := TorusMesh.new()
			tm.inner_radius = 0.085
			tm.outer_radius = 0.215
			tm.rings = 18
			tm.ring_segments = 8
			m = tm
		"hat":
			m = _cyl(0.0, 0.17, 0.46, 14, false)
		"brim":
			m = _cyl(0.34, 0.36, 0.018, 24, true)
		"band":
			m = _cyl(0.172, 0.176, 0.05, 18, false)
		"scarf":
			m = _cyl(0.105, 0.115, 0.075, 16, false)
		_:
			m = _cyl(0.0, 0.03, 0.34, 4, true)    # feather
	_meshes[k] = m
	return m


static func _cyl(top: float, bottom: float, h: float, seg: int, caps: bool) -> CylinderMesh:
	var cm := CylinderMesh.new()
	cm.top_radius = top
	cm.bottom_radius = bottom
	cm.height = h
	cm.radial_segments = seg
	cm.rings = 1
	cm.cap_top = caps
	cm.cap_bottom = caps
	return cm


static func _broom(e: Foe) -> Node3D:
	var b = e.parts.get("rogue_broom")
	if is_instance_valid(b):
		return b
	if e.node == null or rig(e) == null:
		return null
	var nb := PlayerProps.broom()
	nb.name = "rogue_broom"
	nb.position = Broom.SEAT
	nb.visible = false
	e.node.add_child(nb)
	e.parts["rogue_broom"] = nb
	return nb


## On / off the broom. FoeBody.update drives e.actor's walk blend every frame, which would pull a rider out of her seat:
## a rider parks the rig in e.data.rig (e.actor = null) until she is back on foot or dies.
static func mount(e: Foe, on: bool) -> void:
	var a := rig(e)
	var b := _broom(e)
	e.data["mounted"] = on
	e.fly = on
	if b:
		b.visible = on
		b.scale = Vector3.ONE
	if a:
		e.data["rig"] = a
		e.actor = null if on else a
		a.scale = Vector3.ONE
		a.stop("upper", 0.1)
		a.play("sit_broom" if on else "idle", {"fade": 0.2})


# ---- casting helpers -------------------------------------------------------------------------------------------------

## A fresh caster context per cast (held by the pattern's timers only, so no Foe ↔ Callable cycle stays behind).
static func _ctx(e: Foe) -> Dictionary:
	return {"owner": e, "team": "enemy", "dmg_k": e.atk_mul * (0.75 if e.camp != null else 1.0),
		"alive": func(): return not e.dead and int(e.data.get("down", 0)) != 1, "hand": func(): return hand(e)}      # 1: the fall off the broom; on foot (2) he casts


static func hand(e: Foe) -> Vector3:
	var s := sin(e.yaw)
	var c := cos(e.yaw)
	return Vector3(e.pos.x + s * 0.45 + c * 0.25, e.pos.y + (1.45 if e.data.get("mounted", false) else 1.3), e.pos.z + c * 0.45 - s * 0.25)


static func _tell_at(e: Foe, el: String, dur: float, big := false) -> void:
	var col: Color = CombatShots.EL_COL.get(el, Color("#ffe9b0"))
	C.fx.burst("charge_done", hand(e), {"color": col, "scale": 1.2 if big else 0.7})
	# web castAt: a rune circle standing in front of the wand, facing her, and a sigil under a walker (the fx system's)
	var F = G.sys("fx")
	if F and F.has_method("circle") and C.player:
		var hp := hand(e)
		var to: Vector3 = C.player.pos + Vector3(0, 1.0, 0) - hp
		F.circle(hp + to.normalized() * 0.35, {"normal": to.normalized(), "radius": 0.75 if big else 0.45, "color": col,
			"dur": maxf(0.35, dur), "intensity": 1.6 if big else 1.2, "out": "flare"})
		if not e.data.get("mounted", false):
			F.sigil(e.pos, {"color": col, "radius": 1.4 if big else 0.9, "dur": maxf(0.4, dur), "intensity": 1.2})
	C.sfx("charge", {"pos": e.pos, "vol": 0.8 if big else 0.5})


## After a committed cast: a short window where hits land ×1.5 (combat.damage reads exposed_t).
static func opening(e: Foe, sec: float) -> void:
	e.exposed_t = maxf(e.exposed_t, sec)


# ---- defence: counter-cast, shield, sidestep -------------------------------------------------------------------------

static func defend(e: Foe, dt: float, cfg: Dictionary) -> bool:
	var D := e.data
	D.ccd -= dt
	D.gcd -= dt
	D.dcd -= dt
	if D.get("guard") != null:
		D.guard_t -= dt
		if D.guard_t <= 0.0 or e.stun_t > 0.0:
			_guard_stop(e)
			var ra := rig(e)
			if ra:
				ra.stop("upper", 0.15)
			opening(e, 1.0)
		return D.get("guard") != null
	var at := e.center()
	var inc = C._shots.incoming_at(at, 14.0, 0.82)
	# bombardment: three or more of her bolts in the air at once → shield up
	var volley_in := 0
	var mg = G.sys("magic")
	var ml = mg.get("projectiles") if mg != null else null
	if ml is Array:
		for p in ml:
			if volley_in >= 3:
				break
			if not (p is Dictionary or p is Object) or not p.get("alive") or p.get("team") != "player":
				continue
			var pp = p.get("pos")
			if pp is Vector3 and (pp as Vector3).distance_squared_to(at) < 196.0:
				volley_in += 1
	if inc == null and volley_in < 3:
		return false
	var r := randf()
	var counter := float(cfg.counter)
	var guard := float(cfg.guard)
	var ans = CombatShots.ANSWER.get(str(CombatShots.pget(inc, "el", ""))) if inc != null else null
	if inc != null and D.ccd <= 0.0 and ans != null and r < counter:
		D.ccd = float(cfg.get("ccd", 3.2))
		_gesture(e, "cast_throw")
		C._shots.counter_cast(_ctx(e), inc, {"el": ans, "power": 1.2})
		return true
	if D.gcd <= 0.0 and (volley_in >= 3 or r < counter + guard):
		D.gcd = 3.4
		_guard_start(e)
		D.guard_t = 1.5 if volley_in >= 3 else 1.0
		_anim(e, "guard", {"layer": "upper"})
		return true
	if not D.get("mounted", false) and D.dcd <= 0.0 and inc != null and r < counter + guard + float(cfg.dodge):
		D.dcd = 2.4
		var d := CombatAttacks.flat_dir(C.player.pos, e.pos)
		var s := 1.0 if randf() < 0.5 else -1.0
		e.vel.x += -d.z * s * 11.0
		e.vel.z += d.x * s * 11.0
		e.iframes = 0.35
		_anim(e, "dodge")
		C.fx.burst("dash", e.pos, {"color": Color("#e8e0ff")})
		C.sfx("dodge", {"pos": e.pos})
		return true
	return false


## The foe shield is magic's guard spell cast by the foe (web G.spells.cast('guard', 'small', {caster, team, dir}));
## without one (no magic system yet) the guard is null, as the web's `|| null`.
static func _guard_start(e: Foe) -> void:
	var g = null
	var mg = G.sys("magic")
	var sp = G.sys("spells")
	var ar = sp.get("arts") if sp else null
	# the client's spells keep one guard (hers) until they port the web's per-caster `guards` list: a foe's cast would
	# take over and then drop her guard, so the shield waits for that list (null meanwhile, as without magic)
	if mg and mg.has_method("cast") and ar != null and ar.get("guards") is Array:
		g = mg.cast("guard", "small", {"caster": e, "team": "enemy", "dir": Vector3(sin(e.yaw), 0, cos(e.yaw))})
	e.data["guard"] = g if g else null


static func _guard_stop(e: Foe) -> void:
	var g = e.data.get("guard")
	e.data["guard"] = null
	if g == null:
		return
	if is_instance_valid(g) and g.has_method("stop"):
		g.stop()
	elif g is Dictionary and g.get("stop") is Callable and g.stop.is_valid():
		g.stop.call()
	else:
		var mg = G.sys("magic")
		if mg and mg.has_method("stop_guard"):
			mg.stop_guard(g)


# ---- the move book ---------------------------------------------------------------------------------------------------

## Pick and start one move for a mage of element el at distance d. Returns true when a move started.
static func cast_move(e: Foe, el: String, d: float) -> bool:
	var P = C.player
	var D := e.data
	var c := _ctx(e)
	var mounted: bool = D.get("mounted", false)
	var col: Color = CombatShots.EL_COL.get(el, Color("#ffe9b0"))
	# signature moves (the "big" casts) come round every ~7 s; between them, volleys
	if D.big_cd <= 0.0 and d < 22.0:
		D.big_cd = 6.5 + randf() * 2.5
		var windup := 0.95
		var target: Vector3 = P.pos
		var air: bool = P.on_broom and P.pos.y - C.ground_at(P.pos.x, P.pos.z, P.pos.y + 1.0) > 3.0
		var kind := el
		if mounted and not P.on_broom:
			kind = "rain"
		elif mounted or (air and (el == "thunder" or el == "fire")):
			kind = "spray"
		e.attack("big", windup, 0.9, func(en, _a):
			_gesture(en, "cast_raise")
			_big(en, c, kind, el, target)
			opening(en, 1.2), {
			"tell": func(en):
				_gesture(en, "cast_channel")
				_tell_at(en, el, windup, true)
				if el != "thunder" and not mounted:
					CombatAttacks.warn_at(C, target, 1.6, windup, col),
			"during": func(en, _a, _dt): en.face(P.pos.x, P.pos.z, 0.016, 10.0)})
		return true
	# a volley of magic bullets in her own colour
	var n := 4 if mounted else 5
	e.attack("volley", 0.55, 0.45, func(en, _a):
		_gesture(en, "cast_throw")
		var o := {"n": n, "fan": 0.22 if mounted else 0.5, "gap": 0.075, "el": "sun" if el == "earth" else el, "color": col,
			"speed": 24.0 if mounted else 18.0, "size": 0.3, "damage": 7.0, "turn": 0.4}
		if mounted:
			o["radius"] = 0.6
		C._shots.volley(c, P, o), {
		"tell": func(en):
			_gesture(en, "cast_raise")
			_tell_at(en, el, 0.55),
		"during": func(en, _a, _dt): en.face(P.pos.x, P.pos.z, 0.016, 10.0)})
	return true


static func _big(e: Foe, c: Dictionary, kind: String, el: String, target: Vector3) -> void:
	var P = C.player
	var S: CombatShots = C._shots
	match kind:
		"rain":
			S.star_rain(c, P.pos, {"n": 7, "radius": 5.0, "el": el, "damage": 9.0, "delay": 0.85})
		"spray":
			S.volley(c, P, {"n": 7, "fan": 0.6, "gap": 0.05, "el": el, "speed": 24.0, "radius": 0.6, "damage": 7.0, "turn": 0.5})
		"thunder":
			var pp: Vector3 = P.pos
			S.lightning(c, [pp, pp + Vector3(P.vel.x, 0, P.vel.z) * 0.8, pp + Vector3((randf() - 0.5) * 7.0, 0, (randf() - 0.5) * 7.0)],
				{"delay": 0.9, "radius": 2.3, "damage": 13.0})
		"earth":
			S.rock_barrage(c, P, {"n": 5, "rise": 0.7, "speed": 22.0, "damage": 11.0})
		"fire":
			S.seal(c, target, {"el": "fire", "radius": 1.9, "delay": 1.4, "damage": 14.0, "answer": ["water", "ice"]})
			S.volley(c, P, {"n": 3, "fan": 0.3, "el": "fire", "speed": 17.0, "damage": 9.0, "delay": 0.5})
		"ice":
			S.volley(c, P, {"n": 5, "fan": 0.12, "gap": 0.13, "el": "ice", "shape": "lance", "speed": 30.0, "size": 0.5, "damage": 8.0,
				"turn": 0.15, "sweep": true})
		"water":
			S.volley(c, P, {"n": 4, "fan": 1.1, "gap": 0.12, "el": "water", "speed": 9.0, "size": 0.55, "damage": 9.0, "turn": 1.4,
				"life": 4.5, "splash": 1.2})
		"wind":
			# a gust she has to brace for (guard holds her ground), then bullets riding it
			_gust(e)
			S.volley(c, P, {"n": 4, "fan": 0.4, "el": "wind", "speed": 20.0, "damage": 7.0, "delay": 0.25})
		_:
			S.volley(c, P, {"n": 6, "fan": 0.7, "el": el, "speed": 16.0, "damage": 8.0})


static func _gust(e: Foe) -> void:
	var P = C.player
	var o := hand(e)
	var d := CombatAttacks.flat_dir(e.pos, P.pos)
	var el_sys = G.sys("elements")
	if el_sys and el_sys.has_method("apply"):
		el_sys.apply("wind", o, 14.0, 1.0, {"team": "enemy", "source": e, "dir": d, "half_angle": 0.45, "damage": 6.0, "no_ground": true})
	elif C.player_alive():
		# no elements system yet: its reach (14 m cone, ±0.45 rad), 6 damage and the push (web pushCone impulse 7 × power 1)
		var to := Vector3(P.pos.x - o.x, 0, P.pos.z - o.z)
		var L := to.length()
		if L < 14.0 and (L < 0.5 or to.dot(d) / L >= cos(0.45)) and absf(P.pos.y + 1.0 - o.y) < 14.0:
			P.take_damage(6.0, {"element": "wind", "from": e.pos, "knock": d * 7.0, "source": e})
	C.fx.burst("hit_wind", o, {"scale": 1.6})
	C.sfx("gust", {"pos": o})


# ---- ground mage brain -----------------------------------------------------------------------------------------------

static func mage_think(e: Foe, dt: float) -> void:
	var D := e.data
	var s := CombatTypes.front(e, dt)
	if s != "fight":
		if s == "idle":
			_locomote(e)
		return
	var P = C.player
	var d := CombatTypes.dist_p(e)
	var hdt := dt * e.haste
	D.cd -= hdt
	D.big_cd -= hdt
	var cfg: Dictionary = e.def.get("cfg", MAGE_CFG)
	if defend(e, dt, cfg):
		e.face(P.pos.x, P.pos.z, dt, 10.0)
		e.move = Vector3.ZERO
		return
	if D.cd <= 0.0 and d < 26.0:
		D.cd = 1.6 + randf() * 1.2
		cast_move(e, D.el, d)
		return
	_footwork(e, dt, d, cfg.range)
	_locomote(e)


static func _footwork(e: Foe, dt: float, dist: float, rng: Array) -> void:
	var P = C.player
	var D := e.data
	D.side_t -= dt
	if D.side_t <= 0.0:
		D.side_t = 1.8 + randf() * 2.0
		D.side = 1.0 if randf() < 0.5 else -1.0
	var dx: float = e.pos.x - P.pos.x
	var dz: float = e.pos.z - P.pos.z
	var dd := maxf(0.01, sqrt(dx * dx + dz * dz))
	var rx := dx / dd
	var rz := dz / dd
	var pull := -1.0 if dist > float(rng[1]) else (1.0 if dist < float(rng[0]) else 0.0)
	var sp := float(e.def.get("speed", 3.6)) * e.speed_mul * e.slow
	var side := float(D.side)
	e.move = Vector3((-rz * side + rx * pull) * sp * 0.75, 0, (rx * side + rz * pull) * sp * 0.75)
	e.face(P.pos.x, P.pos.z, dt, 9.0)


## Legs follow the step, back-pedalling when the mage walks away from where she faces (web locomote).
static func _locomote(e: Foe) -> void:
	var a := e.actor
	if a == null or e.data.get("mounted", false):
		return
	var mv := Vector2(e.move.x, e.move.z).length()
	var rel := angle_difference(e.yaw, atan2(e.move.x, e.move.z)) if mv > 0.4 else 0.0
	var back := absf(rel) > 1.95
	a.leg_yaw = clampf(angle_difference(PI, rel), -0.95, 0.95) if back else clampf(rel, -1.05, 1.05)
	if not a.busy or a.current == "move":
		a.move(mv, back)


# ---- raider brain ----------------------------------------------------------------------------------------------------

static func raider_think(e: Foe, dt: float) -> void:
	var D := e.data
	var P = C.player
	if D.has("scale_k"):
		D.erase("scale_k")    # an elite's creature swell would grow the parked rig (FoeBody.update scales e.body)
	if D.down:
		# knocked off: lie there until the stun wears off, then fight on foot; remount after a while
		if not e.grounded or e.stun_t > 0.0:
			e.move = Vector3.ZERO
			return
		if D.down == 1:
			D.down = 2
			_anim(e, "land_hard")
			D.remount_t = 8.0 + randf() * 3.0
		D.remount_t -= dt
		if D.remount_t <= 0.0 and e.atk == null:
			D.down = 0
			C.fx.burst("summon", e.center(), {"color": Color("#ffd27a"), "scale": 0.8})
			C.sfx("broom_summon", {"pos": e.pos, "vol": 0.7})
			mount(e, true)
			e.vel.y = 6.0
			return
		mage_think(e, dt)
		return
	var s := CombatTypes.front(e, dt)
	if D.get("leaving", false):
		return
	if s != "fight":
		D.dy = clampf(7.0 - e.hover, -e.hover + 1.0, 40.0)    # web: groundAt + 7 − groundAt − hover
		return
	var d := CombatTypes.dist_p(e)
	var hdt := dt * e.haste
	D.cd -= hdt
	D.big_cd -= hdt
	D.swoop_cd -= hdt
	# altitude: a rider is met at her own height, a walker is circled from above
	var gy: float = C.ground_at(e.pos.x, e.pos.z, e.pos.y + 2.0)
	var want_y: float = P.pos.y + 1.5 + sin(C.time * 0.9 + e.id) * 2.0 if P.on_broom else C.ground_at(P.pos.x, P.pos.z, P.pos.y + 2.0) + 7.0
	if D.swoop > 0.0:
		D.swoop -= dt
		e.move = D.swoop_v
		D.dy = clampf(D.swoop_y - gy - e.hover, -e.hover + 0.6, 60.0)
		var her := Vector3(P.pos.x, P.pos.y + 1.0, P.pos.z)
		if not D.hit and e.center().distance_to(her) < 2.4:
			D.hit = true
			CombatAttacks.hurt_player(C, e, 10.0, {"knock": 6.0, "element": "wind"})
			C.fx.burst("hit_wind", her, {"scale": 1.0})
		if D.swoop <= 0.0:
			D.cd = maxf(D.cd, 0.8)
		e.face(e.pos.x + D.swoop_v.x, e.pos.z + D.swoop_v.z, dt, 10.0)
		return
	D.dy = clampf(want_y - gy - e.hover, -e.hover + 1.0, 80.0)
	if defend(e, dt, RAIDER_CFG):
		_orbit(e, dt, 0.4)
		return
	if D.swoop_cd <= 0.0 and d < 22.0 and d > 6.0:
		D.swoop_cd = 6.0 + randf() * 3.0
		e.attack("swoop", 0.65, 0.1, func(en, _a): _swoop_go(en), {
			"tell": func(en):
				C.fx.burst("charge_done", en.center(), {"color": Color("#ff6a4a"), "scale": 0.8})
				C.sfx("whoosh", {"pos": en.pos, "pitch": 0.8})
				_gesture(en, "cast_raise"),
			"during": func(en, _a, _dt): en.face(P.pos.x, P.pos.z, 0.016, 10.0)})
		return
	if D.cd <= 0.0 and d < 28.0:
		D.cd = 2.0 + randf() * 1.2
		cast_move(e, D.el, d)
		return
	_orbit(e, dt, 1.0)


static func _swoop_go(en: Foe) -> void:
	var P = C.player
	var tg := Vector3(P.pos.x + P.vel.x * 0.3, P.pos.y + 0.6, P.pos.z + P.vel.z * 0.3)
	var dv := Vector3(tg.x - en.pos.x, 0, tg.z - en.pos.z)
	var L := maxf(0.1, dv.length())
	en.data["swoop_v"] = Vector3(dv.x / L * 21.0, 0, dv.z / L * 21.0)
	en.data["swoop_y"] = tg.y - 0.8
	en.data["swoop"] = (L + 8.0) / 21.0
	en.data["hit"] = false
	C.sfx("broom_boost", {"pos": en.pos})
	C.fx.burst("dash", en.pos, {"color": Color("#8a2a2a"), "scale": 0.9})


static func _orbit(e: Foe, dt: float, k: float) -> void:
	var P = C.player
	var D := e.data
	if P.on_broom and P.speed > 6.0:
		# a broom chase: fly alongside her, a little ahead and above, trading spells; a boosting broom (28) leaves him behind
		D.side_t -= dt
		if D.side_t <= 0.0:
			D.side_t = 4.0 + randf() * 4.0
			D.side = 1.0 if randf() < 0.5 else -1.0
		var hx := sin(float(P.yaw))
		var hz := cos(float(P.yaw))
		var tx: float = P.pos.x + P.vel.x * 0.5 + hz * 10.0 * D.side
		var tz: float = P.pos.z + P.vel.z * 0.5 - hx * 10.0 * D.side
		var dx := tx - e.pos.x
		var dz := tz - e.pos.z
		var dd := sqrt(dx * dx + dz * dz)
		var sp := minf(22.0, 8.0 + dd * 1.6) * e.speed_mul * k
		e.move = Vector3(dx / dd * sp, 0, dz / dd * sp) if dd > 0.3 else Vector3(P.vel.x, 0, P.vel.z)
		e.face(P.pos.x, P.pos.z, dt, 8.0)
		return
	var ex: float = e.pos.x - P.pos.x
	var ez: float = e.pos.z - P.pos.z
	var ed := maxf(0.01, sqrt(ex * ex + ez * ez))
	var rx := ex / ed
	var rz := ez / ed
	D.side_t -= dt
	if D.side_t <= 0.0:
		D.side_t = 3.0 + randf() * 3.0
		D.side = 1.0 if randf() < 0.5 else -1.0
	var pull := clampf((ed - 14.0) * 0.25, -1.0, 1.0)
	# she flies at 16: on her broom a raider keeps pace by cutting the corner toward where she is heading
	var lead := 0.8 if P.on_broom else 0.0
	var spd := (13.5 if P.on_broom else 10.0) * e.speed_mul * k
	var side := float(D.side)
	e.move = Vector3((-rz * side - rx * pull) * spd + P.vel.x * lead * 0.5, 0, (rx * side - rz * pull) * spd + P.vel.z * lead * 0.5)
	e.face(P.pos.x, P.pos.z, dt, 8.0)


static func raider_damaged(e: Foe, info: Dictionary) -> void:
	if e.dead:
		return
	var el = info.get("element")
	if e.data.get("mounted", false) and (el == "wind" or el == "thunder" or info.get("heavy", false)):
		knock_off(e)


static func knock_off(e: Foe) -> void:
	var D := e.data
	if not D.get("mounted", false) or D.get("down", 0):
		return
	mount(e, false)
	D.down = 1
	if D.has("taken"):
		CombatNamed.restore(e)
	e.stun(2.2)
	opening(e, 3.5)
	e.vel.y = 2.0
	_anim(e, "fall")
	var at := e.center()
	C.fx.burst("hit_wind", at, {"scale": 1.3})
	C.ctext.text(Vector3(at.x, e.pos.y + 2.2, at.z), G.t("combat.knocked"), {"kind": "word", "target": e, "color": Color("#ffe7a4"),
		"size": 1.05, "dur": 1.4})
	C.fx.starburst(at, {"color": Color("#ffe7a4"), "radius": 1.8})
	C.sfx("broom_dismiss", {"pos": e.pos})
	G.emit("enemy:knocked", {"enemy": e})


# ---- thief brain -----------------------------------------------------------------------------------------------------

static func thief_think(e: Foe, dt: float) -> void:
	var D := e.data
	var P = C.player
	if not C.player_alive() or G.mode != "play":
		e.move = Vector3.ZERO
		return
	if C.calm:                       # the story goes on: the purse stays behind, or it would be gone without a word
		if _purse_back(e) > 0:
			C.toast(G.t("combat.thief.let_go"), {"dur": 3.5})
		C.despawn(e)
		return
	var d := CombatTypes.dist_p(e)
	match D.state:
		"sneak":
			# creep up from behind; if she turns and spots her close, or hits her, run
			# quick feet: faster than her walk (5.5), slower than her sprint (8.5) — a heroine who hears her can outrun her
			CombatTypes.go_toward(e, P.pos.x, P.pos.z, 6.6, dt, 1.0)
			if C.time - e.last_hit_t < 0.3:
				_flee(e, false)
				return
			if d < 1.6 and not P.on_broom:
				_grab(e)
				return
			D.sneak_t -= dt
			if P.on_broom or D.sneak_t <= 0.0:
				C.despawn(e)
			return
		"grabbed":
			e.move = Vector3.ZERO
			return
		"down":
			e.move = Vector3.ZERO
			if e.grounded and e.stun_t <= 0.0:
				D.state = "flee"
				mount(e, true)
				e.vel.y = 5.0
			return
	# flee: up and away on the broom, weaving, slower than a boosting broom but faster than a cruising one
	D.flee_t += dt
	D.dy = clampf(9.0 + sin(D.flee_t * 1.3) * 2.0 - e.hover, -e.hover + 1.0, 40.0)    # web: gy + 9 + … − gy − hover
	var away := CombatAttacks.flat_dir(P.pos, e.pos)
	var wv := sin(D.flee_t * 1.7) * 0.6
	var dx := away.x * cos(wv) - away.z * sin(wv)
	var dz := away.x * sin(wv) + away.z * cos(wv)
	var sp := 17.5 * e.speed_mul
	e.move = Vector3(dx * sp, 0, dz * sp)
	e.face(e.pos.x + dx, e.pos.z + dz, dt, 6.0)
	D.pellet_t -= dt
	if D.pellet_t <= 0.0 and d < 30.0:
		D.pellet_t = 2.6 + randf()
		# a puff of glitter thrown back over her shoulder: it dazzles more than it hurts
		var o := hand(e)
		var dir := (Vector3(P.pos.x, P.pos.y + 1.0, P.pos.z) - o).normalized()
		C._shots.bolt(_ctx(e), o, dir, {"el": "wind", "color": Color("#c8f0a0"), "speed": 14.0, "size": 0.35, "damage": 3.0,
			"turn": 0.6, "target": P, "life": 2.5})
	if D.flee_t > 45.0 or d > 150.0:
		if D.loot > 0:
			C.toast(G.t("combat.thief.escaped", {"n": D.loot}), {"dur": 3.5})
		C.fx.burst("summon", e.center(), {"color": Color("#c8f0a0"), "scale": 1.0})
		C.despawn(e)


static func _grab(e: Foe) -> void:
	var D := e.data
	var dust := item_count("stardust")
	if dust >= 10:
		var n := mini(45, maxi(6, int(floor(dust * 0.22))))
		add_item("stardust", -n)
		D.loot = n
		C.toast(G.t("combat.thief.stole", {"n": n}), {"dur": 3.0})
	elif item_count("dango") > 0:
		add_item("dango", -1)
		D.dango = 1
		C.toast(G.t("combat.thief.stoleDango"), {"dur": 3.0})
	_anim(e, "pickup")
	C.sfx("coin", {"pos": e.pos})
	C.fx.burst("pickup", e.center(), {"color": Color("#ffd76a")})
	C.after(0.6, func(): _flee_after_grab(e), e)
	D.state = "grabbed"


static func _flee_after_grab(e: Foe) -> void:
	if not e.dead:
		_flee(e, true)


static func _flee(e: Foe, told: bool) -> void:
	var D := e.data
	D.state = "flee"
	D.flee_t = 0.0
	D.pellet_t = 2.0
	e.aggro = true
	mount(e, true)
	e.vel.y = 6.0
	if told or D.loot > 0 or D.dango > 0:
		C.toast(G.t("combat.thief.fled"), {"dur": 3.0})
	G.emit("enemy:thief", {"enemy": e, "state": "flee"})


static func thief_damaged(e: Foe, info: Dictionary) -> void:
	var D := e.data
	if D.state == "sneak":
		return
	if D.loot > 0 and not info.get("dot", false):
		var n := maxi(1, ceili(D.loot * 0.3))
		D.loot -= n
		add_item("stardust", n)
		C.ctext.text(Vector3(e.pos.x, e.pos.y + 2.3, e.pos.z), G.t("combat.thief.dropped", {"n": n}), {"kind": "word", "target": e,
			"color": Color("#ffd76a"), "size": 0.85})
		C.sfx("coin", {"pos": e.pos})
	var el = info.get("element")
	if D.get("mounted", false) and (el == "wind" or el == "thunder" or e.hp < e.max_hp * 0.45):
		mount(e, false)
		D.state = "down"
		e.stun(2.5)
		e.vel.y = 1.0
		C.ctext.text(Vector3(e.pos.x, e.pos.y + 2.2, e.pos.z), G.t("combat.knocked"), {"kind": "word", "target": e,
			"color": Color("#ffe7a4"), "size": 1.0})


## However the thief goes down (the last blow, or deep water under the fall): the purse comes back with interest.
static func _thief_down(e: Foe) -> void:
	e.no_drop = true
	add_item("stardust", 15)
	if _purse_back(e) > 1:
		add_item("dango", 1)
	C.toast(G.t("combat.thief.caught"), {"dur": 3.0})
	C.fx.burst("pickup", e.center(), {"color": Color("#ffd76a"), "scale": 1.4})
	C.sfx("coin", {"pos": e.pos})
	_on_death(e)


## What the thief still carries goes back to her. 0: nothing, 1: stardust, 2: a dango.
static func _purse_back(e: Foe) -> int:
	var D := e.data
	var what := 2 if D.dango > 0 else (1 if D.loot > 0 else 0)
	if D.loot > 0:
		add_item("stardust", int(D.loot))
	if D.dango > 0:
		add_item("dango", int(D.dango))
	D.loot = 0
	D.dango = 0
	return what


# ---- her items (no inventory system in the client yet) -----------------------------------------------------------------

static func _items():
	for s in ["inventory", "gameplay", "save"]:
		var n = G.sys(s)
		if n and n.has_method("add_item"):
			return n
	return null


static func _save_inv():
	var sv = G.sys("save")
	var st = sv.get("state") if sv else null
	var inv = st.get("inventory") if st is Dictionary else null
	return inv if inv is Dictionary else null


static func item_count(id: String) -> int:
	var n = _items()
	if n and n.has_method("item_count"):
		return int(n.item_count(id))
	var inv = _save_inv()
	return int(inv.get(id, 0)) if inv != null else 0


static func add_item(id: String, n: int) -> void:
	var s = _items()
	if s:
		s.add_item(id, n)
		return
	var inv = _save_inv()
	if inv == null:
		return
	inv[id] = maxi(0, int(inv.get(id, 0)) + n)
	G.emit("inventory:changed", {"id": id, "count": inv[id], "delta": n})
