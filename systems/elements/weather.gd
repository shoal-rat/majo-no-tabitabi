extends RefCounted
## Breeze, spell rain zones and wind fields (web src/elements/weather.js).
## Breeze: angle .6 + 2.4 n(t·.004) + .35 n(t·.03), speed 2.4 + 1.6 n + .6 n, × the journey wind (weather.state.wind). Rain zone {x, z, r, duration, t, gy,
## top, fade, vx, vz, mood}: ≤ 8 zones, rains (soaks / puts out) after .4 s, every .5 s; fades in 1.2 s, out 1.8 s;
## drifts on gusts (decay e^-.9t). Wind fields: updraft (column, swirl) or gust (sphere, along dir).

var E
var zones: Array = []
var fields: Array = []
var breeze := Vector3.ZERO
var _noise := FastNoiseLite.new()


func _init(elements) -> void:
	E = elements
	_noise.seed = 4242
	_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_noise.frequency = 1.0


func _n(a: float, b: float) -> float:
	return _noise.get_noise_2d(a, b)


## Start rain over a disc. Returns the zone (remove with zone.t = zone.duration).
func rain(x: float, z: float, r := 18.0, duration := 20.0) -> Dictionary:
	var W = G.sys("world")
	var gy: float = W.height_at(x, z) if W else 0.0
	var zone := {"x": x, "z": z, "r": r, "duration": duration, "t": 0.0, "gy": gy, "top": maxf(gy, 0.0) + 24.0,
		"fade": 0.0, "soak_t": 0.0, "dead": false, "vx": 0.0, "vz": 0.0, "mood": "", "em": null, "cloud": null}
	var fx = G.sys("fx")
	if fx:
		if fx.has_method("emitter"):
			zone.em = fx.emitter("rain", {"pos": Vector3(x, gy, z), "radius": r, "height": zone.top - gy + 8.0})
		if fx.has_method("shape"):
			zone.cloud = fx.shape({"kind": "disc", "pos": Vector3(x, zone.top + 1.5, z), "radius": r * 1.3,
				"color": Color(0.16, 0.18, 0.22), "alpha": 0.0, "life": 0.0})
	zones.append(zone)
	if zones.size() > 8:
		_dispose(zones.pop_front())
	return zone


func _dispose(q: Dictionary) -> void:
	q.dead = true
	if q.em != null and is_instance_valid(q.em):
		q.em.stop()
	q.em = null
	if q.cloud != null and is_instance_valid(q.cloud):
		q.cloud.remove(0.8)
	q.cloud = null


func zone_at(x: float, z: float) -> Dictionary:
	for q in zones:
		if q.t < q.duration and q.t > 0.4:
			var dx: float = x - q.x
			var dz: float = z - q.z
			if dx * dx + dz * dz < q.r * q.r:
				return q
	return {}


func is_spell_rain_at(x: float, z: float) -> bool:
	return not zone_at(x, z).is_empty()


## spell rain or the journey's showers (systems/weather: rain ≥ .34 under open sky, web isRainingAt)
func is_raining_at(x: float, z: float) -> bool:
	if is_spell_rain_at(x, z):
		return true
	var w = G.sys("weather")
	return w != null and w.has_method("is_raining_at") and w.is_raining_at(x, z)


func add_wind(o: Dictionary = {}) -> Dictionary:
	var gust: bool = o.get("kind", "") == "gust"
	var d: Vector3 = o.get("dir", Vector3(1, 0, 0))
	var f := {
		"kind": "gust" if gust else "updraft",
		"pos": o.get("pos", Vector3.ZERO),
		"dir": d.normalized() if d.length_squared() > 1e-6 else Vector3(1, 0, 0),
		"radius": float(o.get("radius", 5.0)), "height": float(o.get("height", 40.0)),
		"strength": float(o.get("strength", 12.0 if gust else 14.0)),
		"duration": float(o.get("duration", INF)), "t": 0.0, "dead": false,
		"swirl": float(o.get("swirl", 0.0 if gust else 0.25)), "visual": bool(o.get("visual", false)),
	}
	fields.append(f)
	return f


## breeze + wind fields (no fire updraft): horizontal spread of fire uses this
func breeze_at(pos: Vector3) -> Vector3:
	var out := breeze
	for f in fields:
		if not f.visual:
			out = _add_field(f, pos, out)
	return out


func wind_at(pos: Vector3) -> Vector3:
	var out := breeze_at(pos)
	var hk: float = E.fire.heat_at(pos.x, pos.z)
	if hk > 0.0:
		var W = G.sys("world")
		var above: float = pos.y - (W.height_at(pos.x, pos.z) if W else 0.0)
		if above > -1.0 and above < 34.0:
			out.y += minf(1.0, hk / 5.0) * 9.0 * (1.0 - smoothstep(14.0, 34.0, above))
	return out


## wind_at + the visual-only gusts (cloth, flora, effects)
func visual_wind_at(pos: Vector3) -> Vector3:
	var out := wind_at(pos)
	for f in fields:
		if f.visual:
			out = _add_field(f, pos, out)
	return out


func _add_field(f: Dictionary, pos: Vector3, out: Vector3) -> Vector3:
	var dx: float = pos.x - f.pos.x
	var dz: float = pos.z - f.pos.z
	var env: float = minf(1.0, f.t / 0.6) * (1.0 if f.duration == INF else 1.0 - smoothstep(f.duration - 1.0, f.duration, f.t))
	if env <= 0.0:
		return out
	if f.kind == "updraft":
		var d2 := dx * dx + dz * dz
		var r2: float = f.radius * f.radius
		if d2 >= r2:
			return out
		var dy: float = pos.y - f.pos.y
		if dy < -2.0 or dy > f.height:
			return out
		var k: float = (1.0 - d2 / r2) * env * (1.0 - smoothstep(f.height * 0.75, f.height, dy))
		out.y += f.strength * k
		if f.swirl:
			var d := sqrt(d2) + 1e-3
			out.x += (-dz / d) * f.strength * f.swirl * k
			out.z += (dx / d) * f.strength * f.swirl * k
	else:
		var dy: float = pos.y - f.pos.y
		var d2 := dx * dx + dz * dz + dy * dy
		var r2: float = f.radius * f.radius
		if d2 >= r2:
			return out
		var life: float = 1.0 if f.duration == INF else maxf(0.0, 1.0 - f.t / f.duration)
		var k: float = (1.0 - sqrt(d2 / r2)) * env * (0.35 + 0.65 * life)
		out += f.dir * f.strength * k
	return out


func update(dt: float) -> void:
	var t: float = E.time
	var ang := 0.6 + 2.4 * _n(t * 0.004, 3.7) + 0.35 * _n(t * 0.03, 9.1)
	var sp := 2.4 + 1.6 * _n(t * 0.02, 1.3) + 0.6 * _n(t * 0.2, 7.7)
	var w = G.sys("weather")
	var climate: float = float(w.state.get("wind", 1.0)) if w != null and "state" in w else 1.0
	breeze = Vector3(cos(ang) * sp, 0.0, sin(ang) * sp) * climate
	for i in range(fields.size() - 1, -1, -1):
		var f: Dictionary = fields[i]
		f.t += dt
		if f.dead or f.t >= f.duration:
			f.dead = true
			fields.remove_at(i)
	var W = G.sys("world")
	for i in range(zones.size() - 1, -1, -1):
		var q: Dictionary = zones[i]
		q.t += dt
		q.fade = minf(1.0, q.t / 1.2) * (1.0 - smoothstep(q.duration, q.duration + 1.8, q.t))
		if q.t > q.duration + 2.0:
			_dispose(q)
			zones.remove_at(i)
			continue
		if q.t >= q.duration and q.em != null:
			q.em.stop()
			q.em = null
		if q.vx != 0.0 or q.vz != 0.0:
			q.x += q.vx * dt
			q.z += q.vz * dt
			var kk := exp(-0.9 * dt)
			q.vx *= kk
			q.vz *= kk
			if absf(q.vx) + absf(q.vz) < 0.05:
				q.vx = 0.0
				q.vz = 0.0
			if W:
				q.gy = W.height_at(q.x, q.z)
		if q.em != null:
			q.em.pos = Vector3(q.x, q.gy, q.z)
			q.em.rate = q.fade
		if q.cloud != null:
			q.cloud.pos = Vector3(q.x, q.top + 1.5, q.z)
			q.cloud.alpha = q.fade * (0.85 if q.mood == "storm" else 0.7)
		if q.t < q.duration and q.t > 0.4:
			q.soak_t -= dt
			if q.soak_t <= 0.0:
				q.soak_t = 0.5
				E.rain_soak(q)


func clear() -> void:
	for q in zones:
		_dispose(q)
	zones.clear()
	fields.clear()
