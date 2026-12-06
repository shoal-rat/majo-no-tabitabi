extends RefCounted
## 合咏 spell fusions (web src/spells/fusions.js): her element cast into her own tornado / rain cloud / pillar / dais.
## Tornado + fire = 火旋 (fire r .95R 9 dmg every .5 s + ground fire), + thunder = 雷旋 (a bolt on the nearest foe within
## R + 8, 15 dmg every .55 s), + ice = 霜旋 (chill + ice R + 2, 7 dmg every .65 s, frost field), + water = 水龙 (water
## R + 3, 5 dmg every .6 s, puts fires out). Whirl chemistry: water/fire → steam, ice into fire → plain air, fire into ice
## → waterspout. Rain + thunder = 雷暴 (bolts on foes under the cloud, 16 dmg, .95 s; 1.7 s idle), + ice = 冰雹 (≤ 3 foes
## ice 6 dmg every .45 s + frost), + fire = 暖雾 (steam fog banks), + wind = 疾风 (pushes the cloud). Her thunder into her
## pillar = 避雷针 (6.5 s, a bolt at the nearest foe within 12 m every .45 s, 14 dmg); her fire on her dais = 蒸汽爆
## (blast r 7, 34 dmg ×1.5, steam); a meteor into water = 海啸 (water r 18 2p 22 dmg, puddles where the wave lands).

const Book := preload("res://systems/spells/book.gd")
const WHIRL := {"fire": "firewhirl", "thunder": "thunderwhirl", "ice": "frostwhirl", "water": "waterspout"}
const RAIN := {"thunder": "thunderstorm", "ice": "hailstorm", "fire": "warmfog", "wind": "squall"}
## tornado looks per fused element: body, body rim
const WHIRL_LOOK := {
	"fire": [Color("ff8a3a"), Color("ffc890")],
	"thunder": [Color("8a6cff"), Color("d8c8ff")],
	"ice": [Color("9fd8f2"), Color("ffffff")],
	"water": [Color("3a8ad0"), Color("d6f2ff")],
}

var S
var tornadoes: Array = []
var rains: Array = []
var _foes: Array = []
var _q: Array = []


func _init(spells) -> void:
	S = spells
	G.on("element:applied", _on_applied)


func _E():
	return G.sys("elements")


func _gy(x: float, z: float) -> float:
	var W = G.sys("world")
	return W.height_at(x, z) if W else 0.0


func _combo(id: String, pos: Vector3, team: String, o: Dictionary = {}) -> void:
	var E = _E()
	if E:
		var oo := o.duplicate()
		oo.team = team
		E.combo(id, pos, oo)


func _flourish(pos: Vector3, el, r := 3.0) -> void:
	var c: Color = Book.color(el) if el is String else el
	S.burst("charge_done", pos, {"color": c, "scale": r / 3.0})
	S.flash(pos, c, 60.0, 0.25, r * 6.0)


static func _hostile(r, team: String) -> bool:
	return r != null and not r.dead and r.team != "" and r.team != "neutral" and r.team != team and (r.living or r.kind == "creature")


func _nearest_foe(pos: Vector3, R: float, team: String):
	var E = _E()
	if E == null:
		return null
	var best = null
	var bd := INF
	for r in E.query_all(pos, R, _q):
		if not _hostile(r, team):
			continue
		var d := Vector2(r.pos.x - pos.x, r.pos.z - pos.z).length()
		if d < bd:
			bd = d
			best = r
	return best


func _foes_under(x: float, z: float, R: float, team: String, out: Array) -> Array:
	out.clear()
	var E = _E()
	if E == null:
		return out
	for r in E.query_all(Vector3(x, _gy(x, z) + 2.0, z), R + 4.0, _q):
		if _hostile(r, team) and Vector2(r.pos.x - x, r.pos.z - z).length() < R:
			out.append(r)
	return out


# ---------------------------------------------------------------------------------------------------------------------
# tornadoes
# ---------------------------------------------------------------------------------------------------------------------
## o: {at, R, H, team, caster, ent}
func add_tornado(o: Dictionary) -> Dictionary:
	var tw := o.duplicate()
	tw.el = null
	tw.tick = 0.0
	tw.fx_t = 0.0
	tw.em = null
	tornadoes.append(tw)
	return tw


func remove_tornado(tw: Dictionary) -> void:
	tornadoes.erase(tw)
	_drop_em(tw)


func _drop_em(o: Dictionary) -> void:
	if o.get("em") != null:
		if o.em.has_method("remove"):
			o.em.remove()
		o.em = null


func _whirl_rule(cur, el: String) -> Dictionary:
	if cur == null or cur == el:
		return {"next": el}
	if cur == "fire" and el == "water":
		return {"next": "water", "steam": true}
	if cur == "water" and el == "fire":
		return {"next": "water", "steam": true}
	if cur == "fire" and el == "ice":
		return {"next": null, "steam": true}
	if cur == "ice" and el == "fire":
		return {"next": "water", "steam": true}
	return {"next": el}


func fuse_tornado(tw: Dictionary, el: String, at) -> bool:
	if not WHIRL.has(el):
		return false
	var ent: Dictionary = tw.ent
	if tw.el == el:
		S.entities.extend_tornado(ent, 2.0)
		return true
	var rule := _whirl_rule(tw.el, el)
	var base: Vector3 = tw.at
	var E = _E()
	if rule.get("steam", false):
		var f = E.add_field("steam", base, tw.R + 1.0, {"team": tw.team, "source": tw.caster, "life": 8.0}) if E else null
		S.burst("steam", base + Vector3(0, 3, 0), {"scale": 3.0, "power": 1.5})
		S.sfx("steam_sizzle", base, 1.0)
		if f != null:
			_combo("steamcloud", base + Vector3(0, 4, 0), tw.team)
	if rule.next == tw.el:
		S.entities.extend_tornado(ent, 1.0)
		return true
	if rule.next == null:
		_unfuse(tw)
		return true
	el = rule.next
	tw.el = el
	tw.tick = 0.15
	var L: Array = WHIRL_LOOK[el]
	S.entities.recolor_tornado(ent, L[0], L[1], 1.3 if el == "fire" else 1.0)
	_drop_em(tw)
	var fx = G.sys("fx")
	var em_name: String = {"fire": "flames", "thunder": "sparks", "ice": "frost", "water": "drips"}[el]
	if fx and fx.has_method("emitter"):
		tw.em = fx.emitter(em_name, {"pos": base, "radius": tw.R, "height": tw.H * 0.5, "color": Book.color(el), "scale": 1.2})
	var v: Vector3 = at if at is Vector3 else base
	v.y = maxf(v.y, base.y + 4.0)
	var bname := "explosion" if el == "fire" else "hit_thunder" if el == "thunder" else "shatter_ice" if el == "ice" else "splash"
	S.burst(bname, v, {"color": Book.color(el), "scale": 1.4, "power": 1.5})
	S.ring(base + Vector3(0, 0.2, 0), {"color": Book.color(el), "radius": tw.R * 1.8, "dur": 0.6, "intensity": 2.0})
	S.flash(v, Book.color(el), 120.0, 0.35, 30.0)
	S.sfx("tornado", base, 0.9)
	S.sfx("cast_fire_2" if el == "fire" else "thunder" if el == "thunder" else "freeze" if el == "ice" else "splash_big", base, 0.9)
	S.shake(0.3, base)
	if E:
		if el == "ice":
			E.add_field("frost", base, tw.R + 1.5, {"team": tw.team, "source": tw.caster, "life": 10.0})
		if el == "water":
			E.add_field("puddle", base, tw.R, {"team": tw.team, "source": tw.caster})
	S.entities.extend_tornado(ent, 4.0)
	_flourish(base + Vector3(0, 6, 0), el, 4.0)
	_combo(WHIRL[el], base + Vector3(0, 6, 0), tw.team)
	return true


func _unfuse(tw: Dictionary) -> void:
	tw.el = null
	S.entities.recolor_tornado(tw.ent, Color("5fae8e"), Color("e8fff4"), 1.0)
	_drop_em(tw)


func tornado_tick(tw: Dictionary, dt: float, k: float) -> void:
	var at: Vector3 = tw.at
	var R: float = tw.R
	var H: float = tw.H
	# her shots flying into the funnel fuse with it
	if S.proj:
		for i in range(S.proj.list.size() - 1, -1, -1):
			if i >= S.proj.list.size():
				continue
			var p = S.proj.list[i]
			if not p.alive or p.team != tw.team or not WHIRL.has(p.el) or p.data.get("fusion", false):
				continue
			var dx: float = p.pos.x - at.x
			var dz: float = p.pos.z - at.z
			if dx * dx + dz * dz > R * R * 0.85 or p.pos.y < at.y - 1.0 or p.pos.y > at.y + H * 0.7:
				continue
			fuse_tornado(tw, p.el, p.pos)
			S.burst("hit_" + p.el, p.pos, {"scale": 1.2})
			S.proj.release(p, "fused")
	var E = _E()
	if tw.el == null and k > 0.5 and E and E.weather.is_spell_rain_at(at.x, at.z):
		fuse_tornado(tw, "water", null)
	if tw.el == null or k <= 0.2:
		return
	var team: String = tw.team
	var src = tw.caster
	if tw.em != null:
		tw.em.pos = Vector3(at.x, at.y + 1.0 + sin(S.time * 1.3) * 0.5, at.z)
	tw.fx_t -= dt
	if tw.fx_t <= 0.0:
		var q: float = S.quality()
		var v := Vector3(at.x + randf_range(-1, 1) * R * 0.6, at.y + 0.2, at.z + randf_range(-1, 1) * R * 0.6)
		match tw.el:
			"fire":
				tw.fx_t = 0.28 / q
				S.burst("ignite", v + Vector3(0, randf_range(1.0, H * 0.3), 0), {"scale": 1.4})
				if randf() < 0.3:
					S.burst("smoke", Vector3(at.x, at.y + H * 0.45, at.z), {"scale": 2.2})
			"thunder":
				tw.fx_t = 0.18 / q
				var a := randf() * TAU
				var y0 := randf_range(2.0, H * 0.5)
				var y1 := y0 + randf_range(-3.0, 4.0)
				var rr := R * (0.35 + 0.6 * y0 / (H * 0.6))
				S.bolt(Vector3(at.x + cos(a) * rr, at.y + y0, at.z + sin(a) * rr), Vector3(at.x + cos(a + 1.6) * rr, at.y + y1, at.z + sin(a + 1.6) * rr),
					{"color": Color("c9a0ff"), "impact": false, "branches": 1, "dur": 0.18, "width": 0.12, "intensity": 2.2})
			"ice":
				tw.fx_t = 0.45 / q
				S.burst("snow", v, {"scale": 1.0})
				if randf() < 0.4:
					S.burst("shatter_ice", v + Vector3(0, randf_range(1, 6), 0), {"scale": 0.6})
			_:
				tw.fx_t = 0.35 / q
				S.burst("crown", v, {"scale": randf_range(0.6, 1.1)})
				if randf() < 0.4:
					S.burst("splash", Vector3(v.x, at.y + randf_range(2, 8), v.z), {"scale": 0.9})
	tw.tick -= dt
	if tw.tick > 0.0 or E == null:
		return
	var C := Vector3(at.x, at.y + 2.0, at.z)
	match tw.el:
		"fire":
			tw.tick = 0.5
			E.apply("fire", C, R * 0.95, 1.0, {"source": src, "team": team, "fusion": true, "damage": 9, "no_ground": true})
			var a := randf() * TAU
			var d := sqrt(randf()) * R
			var gx := at.x + cos(a) * d
			var gz := at.z + sin(a) * d
			E.ignite_ground(Vector3(gx, _gy(gx, gz), gz), 1.2, 0.8)
		"thunder":
			tw.tick = 0.55
			var r = _nearest_foe(at, R + 8.0, team)
			if r != null:
				var w := Vector3(at.x + randf_range(-1, 1) * R * 0.4, at.y + randf_range(6, 12), at.z + randf_range(-1, 1) * R * 0.4)
				var u := Vector3(r.pos.x, r.cy(), r.pos.z)
				S.bolt(w, u, {"color": Color("b98cff"), "branches": 2, "dur": 0.3, "width": 0.28, "intensity": 2.0})
				E.apply("thunder", u, 1.5, 0.9, {"source": src, "team": team, "fusion": true, "damage": 15})
				S.sfx("zap", u, 0.7)
		"ice":
			tw.tick = 0.65
			for r in _foes_under(at.x, at.z, R + 2.5, team, _foes):
				E.add_status(r, "chilled", 2.0)
			E.apply("ice", C, R + 2.0, 0.85, {"source": src, "team": team, "fusion": true, "damage": 7, "no_ground": true})
		"water":
			tw.tick = 0.6
			E.apply("water", C, R + 3.0, 1.0, {"source": src, "team": team, "fusion": true, "damage": 5, "no_ground": true})
			E.extinguish_ground(at, R + 4.0)


# ---------------------------------------------------------------------------------------------------------------------
# rain clouds
# ---------------------------------------------------------------------------------------------------------------------
func add_rain(zone, team: String, caster):
	if not (zone is Dictionary) or zone.is_empty():
		return null
	var rn := {"zone": zone, "team": team, "caster": caster, "el": null, "tick": 0.0, "fx_t": 0.0, "squall_t": -9.0, "em": null}
	rains.append(rn)
	return rn


func _rain_alive(rn: Dictionary) -> bool:
	return rn.zone.t < rn.zone.duration and not rn.zone.dead


func _top(z: Dictionary) -> float:
	return maxf(z.gy, 0.0)


func fuse_rain(rn: Dictionary, el: String, e: Dictionary) -> void:
	var z: Dictionary = rn.zone
	var team: String = rn.team
	var mid := Vector3(z.x, _top(z) + 3.0, z.z)
	var E = _E()
	if el == "wind":
		var info: Dictionary = e.get("info", {})
		var dir = info.get("dir")
		var ep: Vector3 = e.pos
		var dx: float = dir.x if dir is Vector3 else z.x - ep.x
		var dz: float = dir.z if dir is Vector3 else z.z - ep.z
		var l := maxf(1e-3, Vector2(dx, dz).length())
		var pw := float(e.get("power", 1.0))
		z.vx += dx / l * 9.0 * pw
		z.vz += dz / l * 9.0 * pw
		if S.time - rn.squall_t > 1.5:
			rn.squall_t = S.time
			_combo("squall", mid, team)
			S.sfx("gust", mid, 0.8)
		return
	if el == "fire":
		if rn.el == "fog":
			return
		rn.el = "fog"
		if E:
			E.add_field("steam", Vector3(z.x, z.gy, z.z), 8.0, {"team": team, "source": rn.caster, "life": 12.0})
			for i in 3:
				var a := float(i) / 3.0 * TAU + randf_range(-0.4, 0.4)
				E.add_field("steam", Vector3(z.x + cos(a) * z.r * 0.55, z.gy, z.z + sin(a) * z.r * 0.55), 6.0, {"team": team, "source": rn.caster, "life": 10.0})
		z.t = z.duration
		S.burst("steam", mid, {"scale": 4.0, "power": 2.0})
		S.sfx("steam_sizzle", mid, 1.2)
		_combo("warmfog", mid, team)
		return
	if rn.el == el or rn.el == "fog":
		z.duration = minf(z.duration + 2.0, z.t + 14.0)
		return
	rn.el = el
	rn.tick = 0.4
	z.duration = minf(maxf(z.duration, z.t + 10.0), z.t + 14.0)
	if el == "thunder":
		z.mood = "storm"
		S.sky_flash(Color("8f6cff"), 0.3)
		S.sfx("taiko_roll", mid, 0.8)
		S.sfx("thunder", mid, 1.0)
		_flourish(mid + Vector3(0, 10, 0), "thunder", 5.0)
		_combo("thunderstorm", mid, team)
	elif el == "ice":
		z.mood = "hail"
		var fx = G.sys("fx")
		if fx and fx.has_method("emitter"):
			rn.em = fx.emitter("hail", {"pos": Vector3(z.x, _top(z) + 2.0, z.z), "radius": z.r * 0.85, "height": 18.0, "scale": 1.4, "rate": 1.6})
		if E:
			E.add_field("frost", Vector3(z.x, z.gy, z.z), minf(9.0, z.r * 0.5), {"team": team, "source": rn.caster, "life": maxf(6.0, z.duration - z.t)})
		S.sfx("freeze", mid, 1.0)
		_flourish(mid + Vector3(0, 10, 0), "ice", 5.0)
		_combo("hailstorm", mid, team)


func _rain_tick(rn: Dictionary, dt: float) -> void:
	var z: Dictionary = rn.zone
	var team: String = rn.team
	if rn.el == null or rn.el == "fog":
		return
	var top := _top(z)
	if rn.el == "ice":
		rn.fx_t -= dt
		if rn.fx_t <= 0.0:
			rn.fx_t = 0.12 / S.quality()
			var a := randf() * TAU
			var d: float = sqrt(randf()) * z.r * 0.85
			var x: float = z.x + cos(a) * d
			var zz: float = z.z + sin(a) * d
			var cam = G.camera
			if cam == null or Vector2(x - cam.global_position.x, zz - cam.global_position.z).length() < 70.0:
				if randf() < 0.45:
					S.burst("shatter_ice", Vector3(x, _gy(x, zz) + 0.1, zz), {"scale": 0.45})
	rn.tick -= dt
	if rn.tick > 0.0:
		return
	var E = _E()
	_foes_under(z.x, z.z, z.r, team, _foes)
	if rn.el == "thunder":
		rn.tick = 0.95 if not _foes.is_empty() else 1.7
		var x: float
		var zz: float
		if not _foes.is_empty():
			var r = _foes[randi() % _foes.size()]
			x = r.pos.x
			zz = r.pos.z
		else:
			var a := randf() * TAU
			var d: float = sqrt(randf()) * z.r * 0.8
			x = z.x + cos(a) * d
			zz = z.z + sin(a) * d
		S.entities.strike(Vector3(x, _gy(x, zz), zz), 2.2, 0.85, {"source": rn.caster, "team": team, "damage": 16, "fusion": true}, 0.8)
	elif rn.el == "ice" and E:
		rn.tick = 0.45
		var v := Vector3.ZERO
		for i in mini(3, _foes.size()):
			var r = _foes[randi() % _foes.size()]
			v = Vector3(r.pos.x, r.cy() + 0.6, r.pos.z)
			E.apply("ice", v, 1.2, 0.8, {"source": rn.caster, "team": team, "damage": 6, "fusion": true, "no_ground": true})
			S.burst("hit_ice", v, {"scale": 0.6})
		if not _foes.is_empty() and randf() < 0.5:
			S.sfx("hit_ice", v, 0.4)


# ---------------------------------------------------------------------------------------------------------------------
# lightning rod, steamblast, tidal wave, fanned fire
# ---------------------------------------------------------------------------------------------------------------------
func charge_pillar(ent: Dictionary, info: Dictionary) -> void:
	if ent.dying >= 0.0 or ent.rod > 0.0:
		if ent.rod > 0.0:
			ent.rod = maxf(ent.rod, 3.0)
		return
	ent.rod = 6.5
	ent.rod_tick = 0.1
	var top := Vector3(ent.at.x, S.entities.pillar_top(ent), ent.at.z)
	S.burst("hit_thunder", top, {"scale": 1.6, "power": 1.5})
	S.flash(top, Book.color("thunder"), 120.0, 0.4, 24.0)
	S.sfx("thunder_chain", top, 1.0)
	var t := str(info.get("team", ""))
	ent.rod_team = t if t != "" else (ent.team if ent.team != "" else "player")
	ent.rod_src = info.get("source", ent.caster)
	_flourish(top, "thunder", 2.5)
	_combo("lightningrod", top, ent.rod_team)


## true when the charge ran out (the pillar then crumbles)
func pillar_tick(ent: Dictionary, dt: float) -> bool:
	if not (ent.rod > 0.0):
		return false
	ent.rod -= dt
	var top := Vector3(ent.at.x, S.entities.pillar_top(ent) - 0.3, ent.at.z)
	if randf() < dt * 9.0:
		var a := randf() * TAU
		S.bolt(top, Vector3(top.x + cos(a) * 1.6, top.y - randf_range(0, 3), top.z + sin(a) * 1.6),
			{"color": Color("d2b8ff"), "impact": false, "branches": 0, "dur": 0.12, "width": 0.08, "intensity": 2.4})
	ent.rod_tick -= dt
	if ent.rod_tick <= 0.0:
		ent.rod_tick = 0.45
		var r = _nearest_foe(top, 12.0, ent.rod_team)
		if r != null:
			var v := Vector3(r.pos.x, r.cy(), r.pos.z)
			S.bolt(top, v, {"color": Color("b98cff"), "branches": 2, "dur": 0.3, "width": 0.3, "intensity": 2.2})
			var E = _E()
			if E:
				E.apply("thunder", v, 1.3, 0.9, {"source": ent.rod_src, "team": ent.rod_team, "damage": 14, "fusion": true})
			S.sfx("zap", v, 0.8)
	return ent.rod <= 0.0


func steamblast(at: Vector3, team: String, source) -> void:
	var c := Vector3(at.x, _gy(at.x, at.z) + 1.2, at.z)
	var E = _E()
	var n := 0
	if E:
		n = E.blast(c, 7.0, {"element": "fire", "team": team, "source": source, "damage": 34, "mult": 1.5, "reaction": "steamblast",
			"impulse": 18.0, "soak": true})
		E.add_field("steam", at, 6.0, {"team": team, "source": source, "life": 8.0})
	S.burst("steam", c, {"scale": 3.6, "power": 2.0})
	S.burst("explosion", c, {"color": Color.WHITE, "scale": 1.3, "power": 1.5})
	var fx = G.sys("fx")
	if fx and fx.has_method("shape"):
		fx.shape({"kind": "dome", "pos": c, "radius": 7.0, "color": Color("f2f8ff"), "alpha": 0.5, "life": 0.6})
	S.ring(Vector3(at.x, c.y - 1.1, at.z), {"color": Color.WHITE, "radius": 8.5, "dur": 0.5})
	S.flash(c, Color("ffe2c0"), 180.0, 0.35, 28.0)
	S.sfx("explosion_large", c, 1.0)
	S.sfx("steam_sizzle", c, 1.3)
	S.shake(0.5, c)
	S.hitstop(0.07)
	_flourish(c, Color.WHITE, 4.0)
	_combo("steamblast", c, team, {"count": maxi(1, n)})


func tidal(at: Vector3, team: String, source, power := 1.0) -> void:
	var W = G.sys("world")
	var sea: float = W.water_level_at(at.x, at.z) if W else 0.0
	if sea == -INF:
		sea = 0.0
	var c := Vector3(at.x, sea + 0.5, at.z)
	var E = _E()
	if E:
		E.apply("water", Vector3(at.x, sea + 1.0, at.z), 18.0, 2.0 * power, {"source": source, "team": team, "damage": 22, "fusion": true})
		E.push(c, 20.0, 26.0 * power, 0.7, team)
		E.extinguish_ground(at, 22.0)
	for i in 14:
		var a := float(i) / 14.0 * TAU + randf_range(-0.1, 0.1)
		var ca := cos(a)
		var sa := sin(a)
		var d := 6.0
		while d <= 34.0:
			var x := at.x + ca * d
			var z := at.z + sa * d
			var wy: float = W.water_level_at(x, z) if W else -INF
			if wy > -INF and W.height_at(x, z) < wy - 0.3:
				d += 2.0
				continue
			var k := 1.0 - d / 40.0
			if E:
				var gp := Vector3(x + ca * 2.0, _gy(x, z), z + sa * 2.0)
				E.add_field("puddle", gp, randf_range(2.4, 3.6) * (0.6 + k), {"team": team, "source": source, "life": 18.0})
				E.apply("water", gp + Vector3(0, 1, 0), 4.0, power, {"source": source, "team": team, "damage": 0, "fusion": true, "no_ground": true})
			S.after(d / 22.0, S.burst.bind("crown", Vector3(x, _gy(x, z) + 0.2, z), {"scale": 1.6}))
			break
	var fx = G.sys("fx")
	if fx and fx.has_method("shape"):
		fx.shape({"kind": "column", "pos": Vector3(at.x, sea, at.z), "radius": 3.2, "height": 16.0, "color": Color("2d8ed8"), "alpha": 0.7, "life": 1.4})
	S.ring(c, {"color": Color("d2f0ff"), "radius": 9.0, "dur": 1.3, "intensity": 1.3})
	for i in 4:
		S.after(i * 0.2, S.ring.bind(Vector3(at.x, sea + 0.1, at.z), {"color": Color("d2f0ff"), "radius": 12.0 + i * 8.0, "dur": 1.0 + i * 0.35, "intensity": 1.4}))
	S.burst("splash", c, {"scale": 6.0, "power": 3.0})
	S.burst("splash", Vector3(at.x, sea + 5.0, at.z), {"scale": 5.0, "power": 2.0})
	S.sfx("splash_big", c, 1.4)
	S.sfx("splash", c, 1.0)
	S.shake(0.6, c)
	_flourish(Vector3(at.x, sea + 4.0, at.z), "water", 6.0)
	_combo("tidal", Vector3(at.x, sea + 6.0, at.z), team)


## her gust fans her own fire shots in front of her: bigger, faster (风助火势)
func fan_shots(origin: Vector3, dir: Vector3, team: String) -> int:
	var n := 0
	if S.proj == null:
		return 0
	for p in S.proj.list:
		if not p.alive or p.team != team or p.el != "fire" or p.data.get("fanned", false):
			continue
		var v: Vector3 = p.pos - origin
		var d := v.length()
		if d > 16.0 or d < 0.01 or v.dot(dir) / d < cos(0.75):
			continue
		p.data["fanned"] = true
		p.power = minf(2.4, p.power + 0.7)
		p.size = minf(1.8, p.size * 1.4)
		p.radius = minf(1.6, p.radius * 1.25)
		var sp: float = p.vel.length()
		p.vel = (p.vel.normalized() + dir * 0.5).normalized() * sp * 1.2
		p.speed = p.vel.length()
		S.burst("ignite", p.pos, {"scale": 1.3})
		n += 1
		if n == 1:
			_combo("fanfire", p.pos, team)
	if n > 0:
		S.sfx("cast_fire_2", origin, 0.6, 1.2)
	return n


func _on_applied(e) -> void:
	if not (e is Dictionary) or not (e.get("pos") is Vector3):
		return
	var info: Dictionary = e.get("info", {}) if e.get("info") is Dictionary else {}
	if info.get("fusion", false) or info.get("field", false):
		return
	var el := str(e.get("element", ""))
	var team := str(e.get("team", info.get("team", "")))
	if team == "neutral" or team == "":
		return
	var p: Vector3 = e.pos
	var rad := float(e.get("radius", 1.0))
	for tw in tornadoes.duplicate():
		if tw.team != team or not WHIRL.has(el):
			continue
		var d := Vector2(p.x - tw.at.x, p.z - tw.at.z).length()
		if d < tw.R + minf(rad, 6.0) * 0.6 + 1.0 and p.y > tw.at.y - 3.0 and p.y < tw.at.y + tw.H * 0.7:
			fuse_tornado(tw, el, p)
	for rn in rains.duplicate():
		if rn.team != team or not RAIN.has(el) or not _rain_alive(rn):
			continue
		if el == "wind" and not (info.get("dir") is Vector3):
			continue
		var z: Dictionary = rn.zone
		var d := Vector2(p.x - z.x, p.z - z.z).length()
		if d < z.r + (rad if el == "wind" else 0.0):
			fuse_rain(rn, el, e)


func update(dt: float) -> void:
	for i in range(rains.size() - 1, -1, -1):
		var rn: Dictionary = rains[i]
		var z: Dictionary = rn.zone
		if z.dead or z.t > z.duration + 2.0:
			_drop_em(rn)
			rains.remove_at(i)
			continue
		if rn.em != null:
			if z.t > z.duration:
				_drop_em(rn)
			else:
				rn.em.pos = Vector3(z.x, _top(z) + 2.0, z.z)
		if _rain_alive(rn):
			_rain_tick(rn, dt)


func clear() -> void:
	for tw in tornadoes:
		_drop_em(tw)
	for rn in rains:
		_drop_em(rn)
	tornadoes.clear()
	rains.clear()
