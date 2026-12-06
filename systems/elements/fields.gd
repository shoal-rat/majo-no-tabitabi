extends RefCounted
## Ground fields of 元素交织 (web src/elements/fields.js): puddle, charged water, ice sheet, steam cloud, mud, frost,
## lava. ≤ 18 at once; the same kind overlapping grows / refreshes; each ticks on what stands in it; elements turn
## one kind into another (fire on a puddle → steam, ice on a puddle → ice sheet, thunder → charged …).
## Looks: fx.decal (draped on the terrain), steam a soft fx.shape; accents (arcs, puffs) on timers.

const C := preload("res://systems/elements/consts.gd")
const MAX := 18
const LIFE := {"puddle": 15.0, "charged": 5.0, "icesheet": 16.0, "steam": 7.5, "mud": 15.0, "frost": 12.0, "lava": 11.0}
const TICK := {"puddle": 0.4, "charged": 0.35, "icesheet": 0.4, "steam": 0.3, "mud": 0.3, "frost": 0.4, "lava": 0.45}
const RMAX := {"puddle": 6.0, "charged": 6.0, "icesheet": 7.0, "steam": 8.0, "mud": 7.0, "frost": 9.0, "lava": 6.0}
const FOOT := 1.3          # a reactor whose feet are this far above the surface is not "in" it
const STEAM_H := 4.6       # height of a steam cloud
const DECAL_STYLE := {"puddle": "puddle", "charged": "charged", "icesheet": "icesheet", "frost": "frost", "mud": "mud",
	"lava": "lava", "steam": "steam"}

var E
var list: Array = []
var _next_id := 1


func _init(elements) -> void:
	E = elements


func _fx():
	return G.sys("fx")


func _ground_y(x: float, z: float, r := 0.0) -> float:
	var W = G.sys("world")
	if W == null:
		return 0.0
	var y: float = W.height_at(x, z)
	if r > 0.5:
		for i in 4:
			var a := i * 1.5708 + 0.4
			y = maxf(y, W.height_at(x + cos(a) * r * 0.6, z + sin(a) * r * 0.6))
	return y


func _surf_y(kind: String, x: float, z: float, r: float) -> float:
	if kind == "steam":
		return maxf(_ground_y(x, z, r), 0.0)
	return _ground_y(x, z, r)


func _dress(f: Dictionary) -> void:
	_undress(f, 0.01)
	var fx = _fx()
	if fx == null:
		return
	var p := Vector3(f.x, f.y + 0.04, f.z)
	if f.kind == "steam":
		if fx.has_method("emitter"):
			f.em = fx.emitter("steam", {"pos": p, "radius": f.r, "height": STEAM_H})
		if fx.has_method("shape"):
			f.look = fx.shape({"kind": "dome", "pos": p, "radius": f.r, "height": STEAM_H * 0.8,
				"color": Color(0.85, 0.89, 0.92), "alpha": 0.0, "life": 0.0})
	elif fx.has_method("decal"):
		f.look = fx.decal({"pos": p, "radius": f.r * 0.35, "style": DECAL_STYLE[f.kind], "alpha": 0.0})
	if f.kind == "lava":
		if fx.has_method("emitter"):
			f.em = fx.emitter("embers", {"pos": Vector3(f.x, f.y + 0.2, f.z), "radius": f.r * 0.7, "scale": 0.9})
		f.light = E.add_light({"pos": Vector3(f.x, f.y + 0.8, f.z), "radius": f.r * 2.6, "intensity": 0.85, "duration": f.life + 1.0,
			"color": Color(1.0, 0.45, 0.12), "show": true})


func _undress(f: Dictionary, sec := 0.8) -> void:
	if f.get("look") != null:
		f.look.remove(sec)
	f.look = null
	if f.get("em") != null:
		f.em.stop()
	f.em = null
	if f.get("light") != null:
		E.remove_light(f.light)
	f.light = null


## grow in .45 s, follow, fade at the end
func _style(f: Dictionary) -> void:
	var k := minf(1.0, f.t / 0.45)
	var end_k := clampf((f.life - f.t) / 1.2, 0.0, 1.0)
	var s := (0.35 + 0.65 * k) * (0.6 + 0.4 * end_k)
	if f.look != null:
		f.look.pos = Vector3(f.x, f.y + 0.04, f.z)
		f.look.radius = f.r * s
		f.look.alpha = (0.4 + 0.6 * end_k) * minf(1.0, f.t / 0.3)
	if f.em != null and f.kind == "steam":
		f.em.pos = Vector3(f.x, f.y + 0.2, f.z)
		f.em.rate = 0.4 + 0.6 * end_k


func add(kind: String, x: float, z: float, r := 3.0, o: Dictionary = {}):
	if not LIFE.has(kind):
		return null
	if kind != "steam" and E.on_water(Vector3(x, _ground_y(x, z), z)):
		return null
	for f in list:
		if f.dead or f.kind != kind:
			continue
		var d := Vector2(f.x - x, f.z - z).length()
		if d < maxf(f.r, r) * 0.7:
			f.r = minf(RMAX[kind], maxf(maxf(f.r, r), d + r * 0.6))
			f.t = minf(f.t, 0.45)
			f.life = maxf(f.life - f.t, float(o.get("life", LIFE[kind]))) + f.t
			f.power = maxf(f.power, float(o.get("power", 1.0)))
			if o.get("team", "neutral") != "neutral":
				f.team = o.team
			return f
	while list.size() >= MAX:
		remove(list[0], 0.4)
	var f := {"id": _next_id, "kind": kind, "x": x, "z": z, "y": _surf_y(kind, x, z, r), "r": minf(RMAX[kind], r), "t": 0.0,
		"life": float(o.get("life", LIFE[kind])), "power": float(o.get("power", 1.0)), "team": str(o.get("team", "neutral")),
		"source": o.get("source"), "dead": false, "tick": randf() * 0.2, "fx_t": 0.0, "vx": 0.0, "vz": 0.0, "y_t": 1.0,
		"look": null, "em": null, "light": null}
	_next_id += 1
	list.append(f)
	_dress(f)
	G.emit("field:added", {"field": f})
	return f


func remove(f, sec := 0.8) -> void:
	if f == null or f.dead:
		return
	f.dead = true
	_undress(f, sec)
	list.erase(f)
	G.emit("field:removed", {"field": f})


## change a field into another kind in place (keeps position, new life and look)
func become(f: Dictionary, kind: String, o: Dictionary = {}):
	if f.dead:
		return null
	if kind == "":
		remove(f)
		return null
	f.kind = kind
	f.t = 0.0
	f.life = float(o.get("life", LIFE[kind]))
	f.tick = 0.05
	f.r = minf(RMAX[kind], float(o.get("r", f.r)))
	if o.get("team", "neutral") != "neutral":
		f.team = o.team
	if kind == "steam":
		f.y = _surf_y("steam", f.x, f.z, 0.0)
	_dress(f)
	return f


func _inside(f: Dictionary, x: float, z: float, pad := 0.0) -> bool:
	return (x - f.x) * (x - f.x) + (z - f.z) * (z - f.z) < (f.r + pad) * (f.r + pad)


## reactors standing in field f (feet near its surface): living things, creatures and props
func _standing(f: Dictionary, height := FOOT) -> Array:
	var out := []
	for r in E.query_all(Vector3(f.x, f.y, f.z), f.r + 2.0):
		if r.dead or not (r.living or r.kind == "creature" or r.kind == "prop"):
			continue
		if Vector2(r.pos.x - f.x, r.pos.z - f.z).length() - r.radius * 0.5 > f.r:
			continue
		var y0: float = r.y0()
		if y0 - f.y > height or y0 < f.y - 2.5:
			continue
		out.append(r)
	return out


func _mate(f: Dictionary, r) -> bool:
	return f.team != "neutral" and r.team == f.team


func _hostile(f: Dictionary, r) -> bool:
	return not _mate(f, r) and (r.living or r.kind == "creature") and r.kind != "lantern"


func _info(f: Dictionary, damage: float, extra: Dictionary = {}) -> Dictionary:
	var o := {"source": f.source, "team": f.team, "damage": damage, "fusion": true, "field": f.kind, "kind": "field"}
	o.merge(extra, true)
	return o


func _tick(f: Dictionary) -> void:
	match f.kind:
		"puddle":
			for r in _standing(f):
				if r.kind != "lantern":
					E.soak(r, 3.0)
		"charged":
			var n := 0
			for r in _standing(f):
				E.soak(r, 2.0)
				if _mate(f, r):
					continue
				E.shock(r, 0.6 * f.power, _info(f, 0))
				if _hostile(f, r):
					n += 1
					E.hit_reactor(r, "thunder", 0.6 * f.power, _info(f, roundf(6.0 * f.power)), {"mult": C.MULT.conduct, "reaction": "conduct"})
			if n:
				E.combo("conduct", Vector3(f.x, f.y + 1.0, f.z), {"team": f.team, "count": n, "quiet": true})
		"icesheet":
			for r in _standing(f):
				if (r.living or r.kind == "creature") and E.st(r, "burning") <= 0.0:
					E.set_st(r, "chilled", maxf(E.st(r, "chilled"), 1.4))
		"frost":
			for r in _standing(f):
				if not (r.living or r.kind == "creature") or E.st(r, "burning") > 0.0:
					continue
				E.set_st(r, "chilled", maxf(E.st(r, "chilled"), 1.4))
				if not _mate(f, r) and E.st(r, "wet") > 0.0 and E.st(r, "frozen") <= 0.0 and E.freeze(r, C.FREEZE * 0.7):
					E.combo("freeze", r.top(), {"team": f.team})
		"mud":
			for r in _standing(f, 1.0):
				if r.living or r.kind == "creature":
					E.set_st(r, "muddy", maxf(E.st(r, "muddy"), 1.2))
					E.soak(r, 2.0)
		"steam":
			for r in _standing(f, STEAM_H):
				if r.living:
					E.soak(r, 1.5)
			E.fire.extinguish(f.x, f.z, f.r * 0.8)
			_douse_shots(f)
		"lava":
			for r in _standing(f, 0.8):
				if r.flammable > 0.0 and E.st(r, "burning") <= 0.0 and E.st(r, "wet") <= 0.0:
					E.ignite(r, 1.0, _info(f, 0))
				if _hostile(f, r):
					E.hit_reactor(r, "fire", 1.0, _info(f, roundf(7.0 * f.power)), {"reaction": "lava"})
			if randf() < 0.14:
				var a := randf() * TAU
				E.fire.ignite(f.x + cos(a) * (f.r + 0.6), f.z + sin(a) * (f.r + 0.6), 0.8, 0.45)


## steam swallows hostile fire bolts that fly into it
func _douse_shots(f: Dictionary) -> void:
	var sp = G.sys("spells")
	if sp == null:
		return
	for p in sp.projectiles:
		if not p.alive or p.el != "fire" or (f.team != "neutral" and p.team == f.team):
			continue
		if not _inside(f, p.pos.x, p.pos.z) or p.pos.y > f.y + STEAM_H or p.pos.y < f.y - 1.0:
			continue
		p.life = p.age
		p.damage = 0.0
		E.burst("steam", p.pos, {"scale": 0.8})


## timed accents: arcs on charged water, lava tongues, cold mist
func _accents(f: Dictionary, dt: float) -> void:
	f.fx_t -= dt
	if f.fx_t > 0.0:
		return
	var fx = _fx()
	var cam: Camera3D = G.camera
	if fx == null or (cam and cam.global_position.distance_to(Vector3(f.x, f.y, f.z)) > 120.0):
		f.fx_t = 0.5
		return
	var q := clampf(float(G.quality.get("particles", 1.0)), 0.3, 1.0)
	match f.kind:
		"charged":
			f.fx_t = 0.22 / maxf(0.5, q)
			var a := _pt(f, 0.85)
			var b := _pt(f, 0.85)
			if a.distance_to(b) > 0.8 and fx.has_method("bolt"):
				fx.bolt(a, b, {"color": Color("c9b0ff"), "branches": 1, "dur": 0.22, "width": 0.09})
			if randf() < 0.3:
				E.sfx("zap", a, 0.25)
		"mud":
			f.fx_t = randf_range(0.35, 0.7) / q
			if randf() < 0.5:
				E.burst("dust", _pt(f, 0.8), {"scale": 0.3, "color": Color("6e5238")})
		"lava":
			f.fx_t = randf_range(0.3, 0.55) / q
			E.burst("embers", _pt(f, 0.7), {"scale": 0.6})
			if randf() < 0.35:
				E.burst("smoke", _pt(f, 0.6) + Vector3(0, 0.5, 0), {"scale": 0.7})
		"icesheet", "frost":
			f.fx_t = randf_range(0.9, 1.6)
			if randf() < 0.6:
				E.burst("snow", _pt(f, 0.5), {"scale": minf(1.5, f.r * 0.3)})
		_:
			f.fx_t = 1.0


func _pt(f: Dictionary, rr: float) -> Vector3:
	var a := randf() * TAU
	var d: float = sqrt(randf()) * f.r * rr
	var x: float = f.x + cos(a) * d
	var z: float = f.z + sin(a) * d
	return Vector3(x, _ground_y(x, z) + 0.12, z)


func touched(pos: Vector3, radius: float) -> Array:
	var out := []
	for f in list:
		if not f.dead and _inside(f, pos.x, pos.z, radius * 0.8):
			out.append(f)
	return out


func _centre(f: Dictionary) -> Vector3:
	return Vector3(f.x, f.y + 1.1, f.z)


## An element lands near the ground at pos: transform / create fields. Returns how many fields changed.
func on_apply(el: String, pos: Vector3, radius: float, power: float, inf: Dictionary = {}) -> int:
	if inf.get("field"):
		return 0   # a field's own ticks never re-trigger fields
	var gy := _ground_y(pos.x, pos.z)
	if pos.y - gy > radius + 2.0:
		return 0
	var team: String = str(inf.get("team", "neutral"))
	var src = inf.get("source")
	var hits := touched(pos, radius)
	var o := {"team": team, "source": src, "power": power}
	var changed := 0
	var water: bool = E.on_water(Vector3(pos.x, gy, pos.z))
	match el:
		"water":
			var wet := false
			for f in hits:
				if f.kind == "lava":
					_quench(f, team)
					changed += 1
					wet = true
				elif f.kind == "frost":
					become(f, "icesheet", o)
					_freeze_in(f)
					E.combo("icesheet", _centre(f), {"team": team})
					E.sfx("freeze", _centre(f))
					changed += 1
					wet = true
				elif f.kind in ["puddle", "mud", "charged"]:
					f.life = maxf(f.life, f.t + LIFE[f.kind])
					f.r = minf(RMAX[f.kind], f.r + 0.4)
					wet = true
				elif f.kind == "icesheet":
					wet = true
			if not wet and not water and radius >= 1.5:
				add("puddle", pos.x, pos.z, clampf(radius * 0.65, 2.0, 5.5), o)
				changed += 1
		"fire":
			for f in hits:
				if f.kind == "puddle" or f.kind == "charged":
					var o2 := o.duplicate()
					o2.r = f.r + 1.0
					become(f, "steam", o2)
					E.combo("steamcloud", _centre(f), {"team": team})
					E.burst("steam", _centre(f), {"scale": 1.6})
					E.sfx("steam_sizzle", _centre(f))
					changed += 1
				elif f.kind == "icesheet" or f.kind == "frost":
					become(f, "puddle", o)
					E.combo("thawground", _centre(f), {"team": team})
					E.burst("steam", _centre(f), {"scale": 1.1})
					E.sfx("steam", _centre(f), 0.7)
					changed += 1
				elif f.kind == "lava":
					f.life = maxf(f.life, f.t + 4.0)
		"ice":
			var made := false
			for f in hits:
				if f.kind in ["puddle", "charged", "mud"]:
					var was_mud: bool = f.kind == "mud"
					var o2 := o.duplicate()
					o2.r = f.r + 0.3
					become(f, "icesheet", o2)
					var n := _freeze_in(f)
					E.combo("icesheet", _centre(f), {"team": team, "count": maxi(1, n)})
					E.burst("shatter_ice", Vector3(f.x, f.y + 0.3, f.z), {"scale": 0.6 + f.r * 0.15})
					E.sfx("freeze", _centre(f))
					if was_mud:
						E.sfx("ice_shatter", _centre(f), 0.5)
					made = true
					changed += 1
				elif f.kind == "steam":
					_rime(f, team)
					made = true
					changed += 1
				elif f.kind == "lava":
					_steamblast(f, team, src, power)
					made = true
					changed += 1
				elif f.kind == "frost" or f.kind == "icesheet":
					f.life = maxf(f.life, f.t + LIFE[f.kind])
					made = true
			if not made and radius >= 5.0 and not water:
				add("frost", pos.x, pos.z, radius * 0.85, o)
				changed += 1
		"thunder":
			for f in hits:
				if f.kind == "puddle":
					become(f, "charged", o)
					E.combo("charged", _centre(f), {"team": team})
					E.sfx("thunder_chain", _centre(f), 0.8)
					changed += 1
					_tick(f)
				elif f.kind == "charged":
					f.life = maxf(f.life, f.t + LIFE.charged)
				elif f.kind == "steam":
					_charged_fog(f, team, src, power)
					changed += 1
		"earth":
			for f in hits:
				if f.kind == "puddle" or f.kind == "charged":
					var o2 := o.duplicate()
					o2.r = f.r + 0.6
					become(f, "mud", o2)
					E.combo("mud", _centre(f), {"team": team})
					E.burst("dust", _centre(f), {"scale": 1.2})
					E.sfx("splash", _centre(f), 0.6)
					changed += 1
			var has_lava := false
			for f in hits:
				if f.kind == "lava":
					has_lava = true
			if hits.is_empty() and E.weather.is_spell_rain_at(pos.x, pos.z) and not water:
				var f = add("mud", pos.x, pos.z, clampf(radius + 0.6, 2.5, 5.0), o)
				if f != null:
					E.combo("mud", _centre(f), {"team": team})
					E.burst("dust", _centre(f), {"scale": 1.2})
					changed += 1
			elif not has_lava:
				var burning := 0
				var rr := maxf(1.5, radius * 0.8)
				if E.fire.is_burning_at(pos.x, pos.z):
					burning += 1
				for i in 6:
					var a := (i / 6.0) * TAU
					if E.fire.is_burning_at(pos.x + cos(a) * rr, pos.z + sin(a) * rr):
						burning += 1
				if burning >= 2:
					var o2 := o.duplicate()
					o2.life = LIFE.lava
					var f = add("lava", pos.x, pos.z, clampf(radius + 0.6, 2.5, 5.0), o2)
					if f != null:
						E.combo("lava", _centre(f), {"team": team})
						E.burst("explosion", _centre(f), {"color": E.color_of("fire"), "scale": 0.7})
						E.sfx("explosion_small", _centre(f), 0.7)
						changed += 1
		"wind":
			for f in hits:
				if f.kind != "steam":
					continue
				var d = inf.get("dir")
				var dx: float = d.x if d is Vector3 else f.x - pos.x
				var dz: float = d.z if d is Vector3 else f.z - pos.z
				var l := Vector2(dx, dz).length()
				if l < 1e-6:
					l = 1.0
				f.vx += (dx / l) * 7.0 * power
				f.vz += (dz / l) * 7.0 * power
				f.life = maxf(f.life, f.t + 2.5)
	return changed


## things standing in a freshly frozen sheet freeze with it
func _freeze_in(f: Dictionary) -> int:
	var n := 0
	for r in _standing(f):
		if _mate(f, r) or not (r.living or r.kind == "creature"):
			continue
		E.set_st(r, "wet", maxf(E.st(r, "wet"), 1.0))
		if E.freeze(r, C.FREEZE * 0.8):
			n += 1
	return n


func _quench(f: Dictionary, team: String) -> void:
	var c := _centre(f)
	var r: float = f.r
	become(f, "steam", {"team": team, "r": r + 1.5})
	E.combo("quench", c, {"team": team})
	E.burst("steam", c, {"scale": 2.6, "power": 1.5})
	E.scorch(f.x, f.z, r * 0.9, "scorch", 1.0)
	E.sfx("steam_sizzle", c, 1.2)
	E.sfx("rock_crumble", c, 0.5)
	E.fire.extinguish(f.x, f.z, r + 1.0)


func _rime(f: Dictionary, team: String) -> void:
	var c := _centre(f)
	var n := 0
	for r in _standing(f, STEAM_H):
		if not _mate(f, r) and r.living:
			E.set_st(r, "wet", maxf(E.st(r, "wet"), 1.0))
			if E.freeze(r, C.FREEZE):
				n += 1
	become(f, "frost", {"team": team, "r": f.r})
	E.combo("rime", c, {"team": team, "count": maxi(1, n)})
	E.burst("shatter_ice", Vector3(f.x, f.y + 0.4, f.z), {"scale": 1.1})
	E.burst("snow", Vector3(f.x, f.y + 0.4, f.z), {"scale": f.r * 0.3})
	E.sfx("freeze", c)
	E.sfx("crystal_chime", c, 0.5)


func _charged_fog(f: Dictionary, team: String, src, power: float) -> void:
	var c := _centre(f)
	var n := 0
	var pts: Array = []
	for r in _standing(f, STEAM_H):
		if _mate(f, r) or not r.living:
			continue
		E.set_st(r, "wet", maxf(E.st(r, "wet"), 1.0))
		E.shock(r, power, {"team": team, "source": src})
		if _hostile(f, r):
			n += 1
			E.hit_reactor(r, "thunder", power, {"source": src, "team": team, "damage": roundf(18.0 * power), "fusion": true, "field": "steam", "kind": "field"},
				{"mult": C.MULT.conduct, "reaction": "chargedfog"})
		if pts.size() < 6:
			pts.append(r.top())
	var fx = _fx()
	if fx and fx.has_method("bolt"):
		for i in 6:
			var a := randf() * TAU
			var b := a + randf_range(1.2, 2.6)
			var p := Vector3(f.x + cos(a) * f.r * 0.8, f.y + randf_range(0.5, 3.0), f.z + sin(a) * f.r * 0.8)
			var u: Vector3 = pts[i % pts.size()] if not pts.is_empty() else Vector3(f.x + cos(b) * f.r * 0.7, f.y + randf_range(0.5, 3.0), f.z + sin(b) * f.r * 0.7)
			fx.bolt(p, u, {"color": Color("c9b0ff"), "branches": 2, "dur": 0.4, "width": 0.14})
	E.flash(c, Color("b98cff"), 4.0, 0.3, 20.0)
	E.sfx("thunder_chain", c, 1.0)
	E.sfx("hit_thunder", c, 0.6)
	f.life = minf(f.life, f.t + 2.5)
	E.combo("chargedfog", c, {"team": team, "count": maxi(1, n)})


func _steamblast(f: Dictionary, team: String, src, power: float) -> void:
	var c := _centre(f)
	var R: float = f.r + 2.5
	var n: int = E.blast(c, R, {"element": "fire", "team": team, "source": src, "damage": roundf(30.0 * power), "mult": C.MULT.overload,
		"reaction": "steamblast", "impulse": 16.0, "soak": true})
	become(f, "steam", {"team": team, "r": f.r + 2.0})
	E.combo("steamblast", c, {"team": team, "count": maxi(1, n)})
	E.burst("steam", c, {"scale": 3.2, "power": 2.0})
	E.burst("explosion", c, {"color": Color.WHITE, "scale": 1.2, "power": 1.5})
	var fx = _fx()
	if fx:
		if fx.has_method("shape"):
			fx.shape({"kind": "dome", "pos": Vector3(f.x, f.y, f.z), "radius": R, "color": Color("f2f8ff"), "alpha": 0.8, "life": 0.6, "grow": 1.3})
		if fx.has_method("ring"):
			fx.ring(Vector3(f.x, f.y + 0.1, f.z), {"radius": R * 1.2, "color": Color.WHITE, "dur": 0.5, "width": 0.15})
	E.flash(c, Color("ffe2c0"), 6.0, 0.35, 26.0)
	E.sfx("explosion_large", c, 0.9)
	E.sfx("steam_sizzle", c, 1.2)
	E.hitstop(0.06)


func update(dt: float) -> void:
	if dt <= 0.0:
		return
	for i in range(list.size() - 1, -1, -1):
		if i >= list.size():
			continue
		var f: Dictionary = list[i]
		f.t += dt
		if f.t >= f.life:
			if f.kind == "icesheet":
				become(f, "puddle", {"life": 8.0})
				continue
			if f.kind == "charged":
				become(f, "puddle", {"life": 6.0})
				continue
			remove(f, 1.0)
			continue
		if f.kind == "steam" and (f.vx != 0.0 or f.vz != 0.0):
			f.x += f.vx * dt
			f.z += f.vz * dt
			var k := exp(-1.2 * dt)
			f.vx *= k
			f.vz *= k
			if absf(f.vx) + absf(f.vz) < 0.05:
				f.vx = 0.0
				f.vz = 0.0
			f.y = _surf_y("steam", f.x, f.z, 0.0)
			f.r = minf(RMAX.steam, f.r + dt * 0.15)
		else:
			f.y_t -= dt
			if f.y_t <= 0.0:
				f.y_t = 1.0
				f.y = _surf_y(f.kind, f.x, f.z, f.r)   # the ground may have moved (craters)
		if f.kind == "steam" and E.weather.is_raining_at(f.x, f.z) and f.life - f.t > 2.0:
			f.life -= dt   # rain beats steam down
		if f.kind == "lava" and E.weather.is_spell_rain_at(f.x, f.z):
			_quench(f, f.team)
			continue
		f.tick -= dt
		if f.tick <= 0.0:
			f.tick = TICK.get(f.kind, 0.4)
			_tick(f)
		_style(f)
		_accents(f, dt)


## the newest field whose disc holds pos and whose surface is near pos.y (steam: inside the cloud); kind filters
func at(pos: Vector3, kind := "", use_y := true) -> Dictionary:
	for i in range(list.size() - 1, -1, -1):
		var f: Dictionary = list[i]
		if f.dead or (kind != "" and f.kind != kind) or not _inside(f, pos.x, pos.z):
			continue
		if use_y:
			var top := STEAM_H if f.kind == "steam" else FOOT + 0.6
			if pos.y > f.y + top or pos.y < f.y - 2.5:
				continue
		return f
	return {}


func near(pos: Vector3, r: float) -> Array:
	var out := []
	for f in list:
		if not f.dead and _inside(f, pos.x, pos.z, r):
			out.append(f)
	return out


func concealed_at(pos: Vector3) -> bool:
	for f in list:
		if not f.dead and f.kind == "steam" and f.t > 0.3 and _inside(f, pos.x, pos.z, -0.3) and pos.y < f.y + STEAM_H and pos.y > f.y - 2.0:
			return true
	return false


func clear() -> void:
	for i in range(list.size() - 1, -1, -1):
		remove(list[i], 0.01)
	list.clear()
