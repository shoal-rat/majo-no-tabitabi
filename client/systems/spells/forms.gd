extends RefCounted
const Immersion := preload("res://systems/physics/immersion.gd")
## Spell forms (web src/spells/forms.js): what each spell does, small (tap) and big (charged). A cast context c is
## {S, id, form, caster ("player" | a foe), team, power, origin (her hand), dir, point (aim point or null), target,
## caster_pos}. Each form returns a handle Dictionary ({projectile}, {stop}, … or {failed: true}).
##
## numbers (web): charm 30 m/s r .25 homing 3.2, 12 dmg (+15 %/upgrade); fire 38 m/s g 5 r .4 → fire r 3, push 3.4/7;
## big 30 m/s g 15 r .9 → fire r 7 1.4p, push 7.5/16, a ring of 12 ground fires at 5.6 m; water 34 m/s g 6 → water r 4;
## big a rain cloud r 18 for 20 s over the point ≤ 60 m; ice lance 62 m/s pierce 3, 1.3 s; big: ice r 8 2p after .35 s
## then a dais (or a floe on water); wind a 14 m cone push 19, wind r 6.5 ahead, deflects foe shots within 13 m; big a
## tornado ≤ 45 m; thunder a bolt after .35 s r 2.6 (lock ≤ 42 m, else ≤ 40 m); big 5 bolts at .35 × dmg then one r 4.5 2p;
## earth a pillar ≤ 30 m; big a meteor ≤ 60 m; sun a purifying burst r 9 + a light orb; big the beam; moon grab/hurl;
## big a time bubble ≤ 40 m.

const Book := preload("res://systems/spells/book.gd")

var S


func _init(spells) -> void:
	S = spells


func _E():
	return G.sys("elements")


func _gy(x: float, z: float) -> float:
	var W = G.sys("world")
	return W.height_at(x, z) if W else 0.0


func _water(x: float, z: float) -> bool:
	var W = G.sys("world")
	if W == null:
		return false
	var wy: float = Immersion.level(x, z)
	return wy > -INF and W.height_at(x, z) < wy - 0.3


## launch velocity that lobs from `from` onto `to` at `speed` under gravity g (low arc; 45° when out of reach)
static func ballistic(from: Vector3, to: Vector3, speed: float, g: float) -> Vector3:
	var dx := to.x - from.x
	var dz := to.z - from.z
	var dy := to.y - from.y
	var d := Vector2(dx, dz).length()
	if d < 0.5 or g <= 0.0:
		return (to - from).normalized() * speed
	var v2 := speed * speed
	var disc := v2 * v2 - g * (g * d * d + 2.0 * dy * v2)
	var ang := PI / 4.0 if disc < 0.0 else atan((v2 - sqrt(disc)) / (g * d))
	var c := cos(ang) * speed
	return Vector3(dx / d * c, sin(ang) * speed, dz / d * c)


func _ground(p: Vector3) -> Vector3:
	return Vector3(p.x, _gy(p.x, p.z), p.z)


## the aim point clamped to `mx` metres from the caster, on the ground
func _reach(c: Dictionary, mx: float) -> Vector3:
	var f: Vector3 = c.point if c.get("point") is Vector3 else c.origin + c.dir * (mx * 0.6)
	var o: Vector3 = c.caster_pos
	var dx := f.x - o.x
	var dz := f.z - o.z
	var d := Vector2(dx, dz).length()
	if d > mx:
		f.x = o.x + dx / d * mx
		f.z = o.z + dz / d * mx
		f.y = _gy(f.x, f.z)
	return f


func _info(p, extra: Dictionary = {}) -> Dictionary:
	var o := {"source": p.owner, "team": p.team, "damage": roundf(p.damage * p.power), "dir": p.vel, "spell": p.spell, "form": p.form,
		"kind": "big" if p.big else ("charm" if p.spell == "charm" else "spell")}
	if p.team == "enemy":
		o.no_ground = true
	o.merge(extra, true)
	return o


static func _enemy_miss(p, h: Dictionary) -> bool:
	return p.team == "enemy" and not (h.reactor != null and h.reactor.team == "player")


func _shoot(c: Dictionary, o: Dictionary):
	var speed: float = o.speed
	var vel: Vector3
	if o.get("gravity", 0.0) > 0.0 and c.get("point") is Vector3:
		vel = ballistic(c.origin, c.point, speed, o.gravity)
	else:
		vel = c.dir * speed
	var target = c.get("target") if o.get("homing", 0.0) > 0.0 else null
	return S.proj.spawn({"el": o.el, "shape": o.get("shape", "orb"), "pos": c.origin, "vel": vel, "color": o.get("color", Book.color(o.el)),
		"size": o.size, "radius": o.get("radius", o.size), "power": c.power, "team": c.team, "owner": c.caster, "life": o.get("life", 3.0),
		"gravity": o.get("gravity", 0.0), "target": target, "turn": o.get("homing", 0.0), "pierce": o.get("pierce", 0),
		"impact": o.get("impact", Callable()), "expire": o.get("expire", Callable()), "damage": o.get("damage", Book.damage_of(c.id, c.form)),
		"spell": c.id, "form": c.form, "trail": o.get("trail"), "emitter": o.get("emitter"), "emitter_scale": o.get("emitter_scale", 1.0),
		"data": {"exclude_body": c.get("exclude_body")}})


func cast(c: Dictionary) -> Dictionary:
	var fn := "_%s_%s" % [c.id, c.form]
	if not has_method(fn):
		return {"failed": true}
	var r = call(fn, c)
	return r if r is Dictionary else {}


# ---------------------------------------------------------------------------------------------------------------------
# 符 charm
# ---------------------------------------------------------------------------------------------------------------------
func _charm_life(c: Dictionary) -> float:
	var tp = S.proj.target_point(c.get("target"))
	if tp == null or c.team != "player":
		return 2.2
	return minf(3.4, maxf(2.2, (tp - c.origin).length() / 30.0 + 0.35))


func _charm_small(c: Dictionary) -> Dictionary:
	var up := 0
	var el := "sun"
	if c.team == "player":
		up = int(S.state().get("upgrades", {}).get("charm", 0))
		if S.lent_n > 0:                 # a bolt she sent back has left its element on it (knot borrowed_flame)
			S.lent_n -= 1
			el = S.lent
	var p = _shoot(c, {"el": el, "shape": "charm", "speed": 30.0, "size": 0.21, "radius": 0.25, "homing": 3.2 if c.get("target") != null else 0.0,
		"life": _charm_life(c), "impact": _charm_impact, "expire": _charm_expire, "color": Book.color("charm" if el == "sun" else el),
		"damage": roundf(12.0 * (1.0 + 0.15 * up)) if c.team == "player" else 12.0,
		"trail": {"color": Color("fff1c4"), "color2": Color("ffb050"), "width": 0.16, "life": 0.22, "intensity": 1.6}})
	S.sfx("cast_wind", c.origin, 0.24, 1.25)
	return {"projectile": p}


func _charm_impact(p, h: Dictionary) -> String:
	var at: Vector3 = h.point
	var trunk := false
	if h.reactor == null and h.body == null and h.ground and p.team == "player":
		var cr = G.sys("craft")
		if cr and cr.has_method("trees_near"):
			for tr in cr.trees_near(at, 1.6):
				var tp = tr.get("pos") if tr is Dictionary else tr.get("pos")
				if tp is Vector3 and Vector2(tp.x - at.x, tp.z - at.z).length() < 1.4:
					trunk = true
					break
	if h.reactor != null or h.body != null or trunk:
		var E = _E()
		if E:
			E.apply(p.el, at, 1.1, (0.35 if p.el == "sun" else 0.8) * p.power, _info(p, {"no_ground": true}))
	if p.el != "sun":
		S.burst("hit_" + str(p.el), at, {"dir": p.vel, "normal": h.normal, "scale": 0.7})
	S.flourish("quill", at + h.normal * 0.08, -p.vel, 0.94, 0.32)
	S.burst("hit_charm", at, {"dir": p.vel, "normal": h.normal, "scale": 0.83})
	S.sfx("paper", at, 0.5, 1.2)
	if h.body is RigidBody3D:
		var b: RigidBody3D = h.body
		# at the point it struck, so the blow turns the body as well as pushing it
		b.apply_impulse(p.vel.normalized() * 1.2 * minf(6.0, b.mass * 0.06), at - b.global_position)
	return ""


func _charm_expire(p) -> void:
	S.burst("hit_charm", p.pos, {"scale": 0.32})


# ---------------------------------------------------------------------------------------------------------------------
# 火 fire
# ---------------------------------------------------------------------------------------------------------------------
func _fire_small(c: Dictionary) -> Dictionary:
	var p = _shoot(c, {"el": "fire", "speed": 38.0, "gravity": 5.0, "size": 0.38, "radius": 0.4, "homing": 1.2 if c.get("target") != null else 0.0,
		"impact": _fire_small_impact, "expire": _fire_small_expire,
		"trail": {"style": "streaks", "color": Color("ffa025"), "color2": Color("e84314"), "width": 0.11, "life": 0.095, "intensity": 0.75},
		"emitter": "embers", "emitter_scale": 0.42})
	S.sfx("cast_fire", c.origin, 0.8)
	_note_fire(c)
	return {"projectile": p}


func _note_fire(c: Dictionary) -> void:
	if c.team == "player":
		var E = _E()
		if E:
			E.note_own_fire(c.get("point") if c.get("point") is Vector3 else c.origin)


func _fire_small_impact(p, h: Dictionary) -> String:
	var at: Vector3 = h.point
	var E = _E()
	if h.water:
		S.burst("steam", at, {"scale": 1.2})
		S.sfx("steam_sizzle", at)
		if E:
			E.apply("fire", at, 2.0, p.power, _info(p))
		return ""
	if E:
		if not _enemy_miss(p, h):
			E.apply("fire", at, 1.1 if p.team == "enemy" else 3.0, p.power, _info(p))
		E.push(at, 3.4, 7.0 * p.power, 0.45, p.team)
	var v: Vector3 = at + h.normal * 0.4
	S.flourish("fire", at, h.normal.lerp(Vector3.UP, 0.68), 1.84, 0.56)
	S.burst("explosion", v, {"color": Book.color("fire"), "normal": h.normal, "scale": 0.75 * sqrt(p.power), "power": p.power})
	S.burst("embers", v, {"dir": p.vel, "normal": h.normal, "scale": 0.7})
	S.flash(v, Book.color("fire"), 70.0 * p.power, 0.22, 16.0)
	S.sfx("explosion_small", at, 0.8)
	S.shake(0.22 * p.power, at)
	return ""


func _fire_small_expire(p) -> void:
	S.burst("hit_fire", p.pos, {"scale": 0.6})


func _fire_big(c: Dictionary) -> Dictionary:
	var p = _shoot(c, {"el": "fire", "speed": 30.0, "gravity": 15.0, "size": 0.95, "radius": 0.9, "life": 5.0, "impact": _fire_big_impact,
		"trail": {"style": "streaks", "color": Color("ff9c29"), "color2": Color("e44316"), "width": 0.26, "life": 0.165, "intensity": 0.85},
		"emitter": "embers", "emitter_scale": 0.72})
	S.sfx("cast_fire_2", c.origin)
	S.burst("embers", c.origin, {"normal": c.dir, "scale": 0.65})
	_note_fire(c)
	return {"projectile": p}


func _fire_big_impact(p, h: Dictionary) -> String:
	var at: Vector3 = h.point
	if h.water:
		S.burst("steam", at, {"scale": 3.0})
		S.burst("splash", at, {"scale": 2.5})
		S.sfx("steam_sizzle", at, 1.2)
		return ""
	var reach := 3.0 if p.team == "enemy" else 7.0
	var E = _E()
	if E:
		if not _enemy_miss(p, h):
			E.apply("fire", at, reach, 1.4 * p.power, _info(p))
		E.push(at, 7.5, 16.0 * p.power, 0.55, p.team)
	var v: Vector3 = at + h.normal * 0.6
	var support := _impact_floor(at, h.normal, h)
	if support.is_empty():
		S.flourish("inferno", at, Vector3.UP, reach * 0.75, 0.76)
		S.ring(at, {"color": Book.color("fire"), "radius": reach, "dur": 0.47, "width": 0.06, "intensity": 0.83})
	else:
		var up: Vector3 = support.normal
		var base: Vector3 = support.position
		S.flourish("inferno", base + up * 0.048, up, reach * 0.95, 0.94)
		S.ring(base, {"color": Book.color("fire"), "radius": reach, "dur": 0.67, "width": 0.09, "intensity": 1.45, "on_surface": true})
	S.burst("explosion_big", v, {"color": Book.color("fire"), "normal": h.normal, "scale": sqrt(p.power), "power": 1.5 * p.power})
	S.flash(v, Book.color("fire"), 220.0 * p.power, 0.45, 40.0)
	S.sfx("explosion_large", at)
	S.sfx("cast_fire_2", at, 0.6)
	S.shake(0.62 * p.power, at)
	S.hitstop(0.07)
	if p.team != "enemy":
		S.after(0.12, _fire_ring.bind(at.x, at.z))
	return ""


func _fire_ring(gx: float, gz: float) -> void:
	var E = _E()
	if E == null:
		return
	for i in 12:
		var a := float(i) / 12.0 * TAU
		var x := gx + cos(a) * 5.6
		var z := gz + sin(a) * 5.6
		var gp := Vector3(x, _gy(x, z), z)
		E.ignite_ground(gp, 1.1, 1.0)
		if i % 3 == 0:
			S.burst("ignite", gp + Vector3(0, 0.4, 0), {"scale": 0.8})


# ---------------------------------------------------------------------------------------------------------------------
# 水 water
# ---------------------------------------------------------------------------------------------------------------------
func _water_small(c: Dictionary) -> Dictionary:
	var p = _shoot(c, {"el": "water", "speed": 34.0, "gravity": 6.0, "size": 0.36, "radius": 0.4, "homing": 1.0 if c.get("target") != null else 0.0,
		"impact": _water_small_impact, "expire": _water_small_expire,
		"trail": {"color": Book.color("water"), "color2": Book.color("water"), "width": 0.32, "life": 0.13, "intensity": 1.6}})
	S.sfx("cast_water", c.origin, 0.7)
	return {"projectile": p}


# Spray and sparks bounce off the hit, but the pressure front needs
# support. Probe the actual street, stair, water or ledge below.
func _impact_floor(at: Vector3, normal: Vector3, h: Dictionary) -> Dictionary:
	if h.water:
		return {"position":at, "normal":Vector3.UP}
	if h.ground and normal.y >= 0.62:
		return {"position":at, "normal":normal}
	var player = G.sys("player")
	if not player or not player.has_method("ray"):
		return {}
	var start := at + normal * 0.13 + Vector3.UP * 0.09
	var floor_hit: Dictionary = player.ray(start, start - Vector3.UP * 1.95)
	var wy: float = Immersion.level(start.x, start.z)
	if wy <= start.y and wy >= start.y - 1.95 and (floor_hit.is_empty() or wy > floor_hit.position.y):
		return {"position":Vector3(start.x,wy,start.z), "normal":Vector3.UP}
	if not floor_hit.is_empty() and floor_hit.normal.y >= 0.62:
		return floor_hit
	return {}


func _water_lip(at: Vector3, normal: Vector3, h: Dictionary) -> void:
	var support := _impact_floor(at, normal, h)
	if support.is_empty():
		return
	var base: Vector3 = support.position
	var up: Vector3 = support.normal
	S.flourish("water", base + up * 0.037, up, 2.15, 0.78)
	S.burst("wash", base + up * 0.09, {"normal": up, "scale": 0.85})
	S.ring(base, {"color": Book.color("water"), "radius": 4.0, "dur": 0.59, "width": 0.075, "intensity": 0.46, "on_surface": true})


func _water_small_impact(p, h: Dictionary) -> String:
	var at: Vector3 = h.point
	var E = _E()
	if E:
		E.apply("water", at, 4.0, p.power, _info(p))
		E.push(at, 4.0, 6.0 * p.power, 0.2, p.team)
	var n: Vector3 = h.normal
	var bounce := n.lerp(Vector3.UP, 0.54)
	S.burst("hit_water", at + n * 0.12, {"normal": bounce, "dir": p.vel, "scale": 0.74, "grounded": false})
	_water_lip(at, n, h)
	if p.team == "player":
		G.emit("spell:rustle", {"pos": at, "source": p.owner, "radius": 17.0})
	S.sfx("splash", at, 0.9)
	S.sfx("hit_water", at, 0.6)
	S.shake(0.08, at)
	return ""


func _water_small_expire(p) -> void:
	S.burst("splash", p.pos, {"scale": 0.6})


func _water_big(c: Dictionary) -> Dictionary:
	var at := _ground(_reach(c, 60.0))
	S.proj.spawn({"el": "water", "pos": c.origin, "vel": Vector3(c.dir.x * 4.0, 26.0, c.dir.z * 4.0), "color": Book.color("water"), "size": 0.3,
		"team": c.team, "owner": c.caster, "life": 0.7, "trail": {"color": Book.color("water"), "width": 0.25, "life": 0.13, "intensity": 1.6}})
	S.burst("magic_circle", _ground(c.caster_pos), {"color": Book.color("water"), "scale": 0.8})
	S.sigil(at, {"color": Book.color("water"), "radius": 5.0, "dur": 2.2})
	S.sfx("cast_water", c.origin)
	# A caller can keep stop even before the delayed cloud forms. Let it
	# capture just the destination, with no link back to the cast result.
	var rain := {"zone": null}
	var h := {"zone": null}
	S.after(0.7, _water_rain.bind(at, c.team, c.caster, h, rain))
	h.stop = func():
		if rain.zone is Dictionary:
			rain.zone.t = rain.zone.duration
	return h


func _water_rain(at: Vector3, team: String, caster, h: Dictionary, rain: Dictionary) -> void:
	var E = _E()
	if E == null:
		return
	h.zone = E.add_rain(at.x, at.z, 18.0, 20.0)
	rain.zone = h.zone
	if S.fusions:
		S.fusions.add_rain(h.zone, team, caster)
	S.flourish("rain", at, Vector3.UP, 15.5, 1.73)
	S.ring(at, {"color": Book.color("water"), "radius": 18.0, "dur": 1.4, "intensity": 1.4})
	S.sfx("splash", at, 0.6, 0.7)


# ---------------------------------------------------------------------------------------------------------------------
# 冰 ice
# ---------------------------------------------------------------------------------------------------------------------
func _ice_small(c: Dictionary) -> Dictionary:
	var p = _shoot(c, {"el": "ice", "shape": "lance", "speed": 62.0, "size": 0.55, "radius": 0.35, "pierce": 3, "life": 1.3,
		"impact": _ice_small_impact, "expire": _ice_small_expire, "homing": 0.8 if c.get("target") != null else 0.0,
		"trail": {"color": Color("e6fbff"), "color2": Color("7fd4ff"), "width": 0.24, "life": 0.25, "intensity": 2.2}})
	S.sfx("cast_ice", c.origin, 0.8)
	return {"projectile": p}


func _ice_small_impact(p, h: Dictionary) -> String:
	var at: Vector3 = h.point
	S.flourish("ice", at, -p.vel if h.reactor != null else h.normal, 1.11 if h.reactor != null else 1.53, 0.45)
	var E = _E()
	if h.reactor != null:
		var r = h.reactor
		if E:
			E.apply("ice", Vector3(r.pos.x, r.cy(), r.pos.z), maxf(1.2, r.radius + 0.4), p.power, _info(p, {"no_ground": true}))
		S.burst("hit_ice", at, {"dir": p.vel, "scale": 1.1})
		S.sfx("hit_ice", at, 0.8)
		S.shake(0.06, at)
		return "pierce"
	if h.water:
		if E:
			E.apply("ice", at, 3.6, p.power, _info(p))
		S.burst("shatter_ice", at, {"scale": 0.8})
		S.sfx("ice_shatter", at, 0.7)
		return ""
	if E:
		E.apply("ice", at, 2.4, p.power, _info(p))
	S.burst("shatter_ice", at + h.normal * 0.3, {"scale": 0.7})
	S.ring(at, {"color": Color("8fd0eb"), "radius": 2.45, "dur": 0.38, "intensity": 0.65, "width": 0.07})
	S.sfx("ice_shatter", at, 0.6)
	S.shake(0.1, at)
	return ""


func _ice_small_expire(p) -> void:
	S.burst("hit_ice", p.pos, {"scale": 0.6})


func _ice_big(c: Dictionary) -> Dictionary:
	var at := _ground(_reach(c, 40.0))
	S.sigil(at, {"color": Book.color("ice"), "radius": 7.5, "dur": 0.7, "spin": 2.0})
	S.sfx("cast_ice", at)
	S.after(0.35, _ice_big_land.bind(at, c.caster, c.team, c.power))
	return {}


func _ice_big_land(at: Vector3, caster, team: String, power: float) -> void:
	var v := at + Vector3(0, 0.8, 0)
	var E = _E()
	if E:
		E.apply("ice", v, 8.0, 2.0 * power, {"source": caster, "team": team, "damage": Book.damage_of("ice", "big"), "kind": "big", "spell": "ice"})
		E.push(at, 8.0, 8.0 * power, 0.5, team)
	S.flourish("winter", at, Vector3.UP, 6.41, 1.08)
	S.burst("shatter_ice", v, {"scale": 2.4, "power": 2.0})
	S.ring(at, {"color": Book.color("ice"), "radius": 8.5, "dur": 0.7, "intensity": 2.5})
	S.flash(v, Book.color("ice"), 120.0, 0.3, 24.0)
	S.sfx("ice_shatter", at, 1.2)
	S.shake(0.45, at)
	S.hitstop(0.07)
	if _water(at.x, at.z):
		if E:
			E.freeze_water(at, 8.0, 30.0)
	else:
		S.entities.spawn_dais(at, caster, team)


# ---------------------------------------------------------------------------------------------------------------------
# 风 wind
# ---------------------------------------------------------------------------------------------------------------------
func _wind_small(c: Dictionary) -> Dictionary:
	var f: Vector3 = c.dir
	f.y = clampf(f.y, -0.35, 0.5)
	f = f.normalized()
	var o: Vector3 = c.origin
	var power: float = c.power
	var E = _E()
	if E:
		E.push_cone(o, f, 14.0, 0.62, 19.0 * power, c.team)
		E.apply("wind", o + f * 6.0, 6.5, power, {"source": c.caster, "team": c.team, "dir": f, "damage": Book.damage_of("wind", "small"),
			"impulse": 0.01, "half_angle": 0.6, "spell": "wind", "kind": "spell"})
	# her gust turns foe shots aside
	for p in S.proj.list:
		if p.team == c.team or not p.alive:
			continue
		_deflect(p, o, f, c.team)
	var cb = G.sys("combat")
	if cb and cb.get("shots") is Array:
		for s in cb.shots:
			if s is Dictionary and s.get("alive", true) and str(s.get("team", "enemy")) != c.team:
				_deflect_shot(s, o, f, c.team)
	if S.fusions:
		S.fusions.fan_shots(o, f, c.team)
	S.flourish("wind", o, f, 2.84, 0.53)
	S.burst("leaves", o + f * 5.5, {"dir": f, "scale": 1.1})
	var fx = G.sys("fx")
	if fx and fx.has_method("shape"):
		fx.shape({"kind": "cone", "pos": o, "up": f, "radius": 2.36, "height": 12.2, "color": Book.color("wind"), "alpha": 0.14, "life": 0.35})
	if c.team == "player" and cb:
		# The loose leaves at the far end of the gust are the audible lure.
		var step := f * 12.0
		var at: Vector3 = o + step * minf(1.0, cb.solid_fraction(o, step) * 0.97)
		S.burst("leaves", at, {"dir": f, "scale": 0.57})
		S.sfx("leaves", at, 1.1)
		G.emit("spell:rustle", {"pos": at, "source": c.caster, "radius": 14.0})
	S.sfx("cast_wind", o, 0.83)
	S.shake(0.08, o)
	return {}


func _deflect(p, o: Vector3, f: Vector3, team: String) -> void:
	var w: Vector3 = p.pos - o
	var d := w.length()
	if d > 13.0 or d < 0.01 or w.dot(f) / d < cos(0.7):
		return
	var sp: float = p.vel.length()
	p.vel = (p.vel.normalized() + f * 1.8).normalized() * sp * 1.05
	p.target = null
	p.deflected += 1
	S.burst("hit_wind", p.pos, {"dir": f, "scale": 0.8})
	G.emit("spell:clash", {"pos": p.pos, "a": "wind", "b": p.el, "result": "deflect"})
	S.add_gauge(0.03, team)


func _deflect_shot(s: Dictionary, o: Vector3, f: Vector3, team: String) -> void:
	var sp = s.get("pos")
	if not (sp is Vector3):
		return
	var w: Vector3 = sp - o
	var d := w.length()
	if d > 13.0 or d < 0.01 or w.dot(f) / d < cos(0.7):
		return
	var v: Vector3 = s.get("vel", Vector3.ZERO)
	var spd := v.length()
	s.vel = (v.normalized() + f * 1.8).normalized() * spd * 1.05
	if s.has("target"):
		s.target = null
	s.deflected = int(s.get("deflected", 0)) + 1
	S.burst("hit_wind", sp, {"dir": f, "scale": 0.8})
	G.emit("spell:clash", {"pos": sp, "a": "wind", "b": str(s.get("el", "")), "result": "deflect"})
	S.add_gauge(0.03, team)


func _wind_big(c: Dictionary) -> Dictionary:
	var at := _ground(_reach(c, 45.0))
	return S.entities.spawn_tornado(at, c)


# ---------------------------------------------------------------------------------------------------------------------
# 雷 thunder
# ---------------------------------------------------------------------------------------------------------------------
func _thunder_small(c: Dictionary) -> Dictionary:
	var at = S.proj.target_point(c.get("target"))
	if at == null or (at - c.caster_pos).length() >= 42.0:
		at = _reach(c, 40.0)
		if not (c.get("point") is Vector3):
			at = _ground(at)
	var u := _ground(at)
	S.sigil(u, {"color": Book.color("thunder"), "radius": 1.8, "dur": 0.45, "spin": 4.0})
	S.ring(u, {"color": Book.color("thunder"), "radius": 2.4, "dur": 0.35})
	S.sfx("zap", at, 0.5)
	S.after(0.35, S.entities.strike.bind(at, 2.6, c.power, {"source": c.caster, "team": c.team, "damage": Book.damage_of("thunder", "small"),
		"spell": "thunder", "kind": "spell"}, 1.0))
	return {}


func _thunder_big(c: Dictionary) -> Dictionary:
	var at := _ground(_reach(c, 40.0))
	var team: String = c.team
	var power: float = c.power
	var dmg := Book.damage_of("thunder", "big")
	S.sigil(at, {"color": Book.color("thunder"), "radius": 10.0, "dur": 2.1, "spin": 1.5})
	S.ring(at, {"color": Book.color("thunder"), "radius": 10.0, "dur": 1.2, "intensity": 1.6})
	S.sky_flash(Color("8f6cff"), 0.25)
	S.sfx("taiko_roll", at)
	var spots: Array = []
	var E = _E()
	if E:
		for r in E.query_all(at, 10.0):
			if S.proj.hostile(r, team) and spots.size() < 5:
				spots.append(Vector3(r.pos.x, r.cy(), r.pos.z))
	while spots.size() < 5:
		var a := randf() * TAU
		var d := 2.5 + randf() * 7.0
		var x := at.x + cos(a) * d
		var z := at.z + sin(a) * d
		spots.append(Vector3(x, _gy(x, z), z))
	for i in spots.size():
		S.after(0.55 + i * 0.2, S.entities.strike.bind(spots[i], 2.6, power, {"source": c.caster, "team": team, "damage": roundf(dmg * 0.35),
			"spell": "thunder", "kind": "big"}, 0.8))
	S.after(0.55 + 5 * 0.2 + 0.25, _thunder_big_last.bind(at, c.caster, team, power, dmg))
	return {}


func _thunder_big_last(at: Vector3, caster, team: String, power: float, dmg: float) -> void:
	S.entities.strike(at, 4.5, 2.0 * power, {"source": caster, "team": team, "damage": dmg, "spell": "thunder", "kind": "big"}, 2.2)
	var E = _E()
	if E:
		E.push(at, 6.0, 12.0 * power, 0.6, team)
	S.burst("explosion", at + Vector3(0, 0.8, 0), {"color": Book.color("thunder"), "scale": 1.3, "power": 2.0})
	S.hitstop(0.07)


# ---------------------------------------------------------------------------------------------------------------------
# 土 earth
# ---------------------------------------------------------------------------------------------------------------------
func _earth_small(c: Dictionary) -> Dictionary:
	var at := _ground(_reach(c, 30.0))
	if _water(at.x, at.z):
		var W = G.sys("world")
		var v := Vector3(at.x, Immersion.level(at.x, at.z) if W else 0.0, at.z)
		S.burst("splash", v, {"scale": 2.0})
		S.sfx("splash", v)
		return {}
	return S.entities.spawn_pillar(at, c)


func _earth_big(c: Dictionary) -> Dictionary:
	var at := _ground(_reach(c, 60.0))
	return S.entities.spawn_meteor(at, c)


# ---------------------------------------------------------------------------------------------------------------------
# 日 sun
# ---------------------------------------------------------------------------------------------------------------------
func _sun_small(c: Dictionary) -> Dictionary:
	var at: Vector3 = c.caster_pos + Vector3(0, 1, 0)
	var E = _E()
	if E:
		E.apply("sun", at, 9.0, c.power, {"source": c.caster, "team": c.team, "damage": Book.damage_of("sun", "small"), "spell": "sun", "kind": "spell"})
	S.flourish("sun", _ground(at), Vector3.UP, 3.48, 1.07)
	S.burst("purify", at, {"scale": 2.2, "power": 1.5})
	S.ring(_ground(at), {"color": Book.color("sun"), "radius": 9.5, "dur": 0.8, "intensity": 2.4})
	S.flash(at, Book.color("sun"), 160.0, 0.4, 26.0)
	S.sfx("cast_sun", at)
	S.sfx("shrine_bell", at, 0.5)
	S.shake(0.18, at)
	S.entities.spawn_light_orb(at, c)
	return {}


func _sun_big(c: Dictionary) -> Dictionary:
	return S.beam_start(c)


# ---------------------------------------------------------------------------------------------------------------------
# 月 moon
# ---------------------------------------------------------------------------------------------------------------------
func _moon_small(c: Dictionary) -> Dictionary:
	return S.arts.grab(c)


func _moon_big(c: Dictionary) -> Dictionary:
	var at := _ground(_reach(c, 40.0))
	return S.entities.spawn_bubble(at, c)


# ---------------------------------------------------------------------------------------------------------------------
# arts
# ---------------------------------------------------------------------------------------------------------------------
func _guard_small(c: Dictionary) -> Dictionary:
	return S.arts.start_guard(c)


func _shikigami_small(c: Dictionary) -> Dictionary:
	return S.arts.summon(c)


func _kinkan_small(c: Dictionary) -> Dictionary:
	return S.arts.kinkan(c)
