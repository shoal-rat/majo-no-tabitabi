extends "res://systems/regions/chain.gd"
## Three fire baskets round the cairn in the flats, where the wind never stops. A fire in it leans, gutters and is gone in
## a few seconds; with something to windward of it, it burns up, and once its coals are white the wind only feeds it.
## A pillar of earth will do, a plank, or she stands there herself. The streamer on the cairn's pole shows the wind.
## Learnt from the drift-net villages of Jutland, whose women lit three fires on a dune for the boats.

const BASKETS := [Vector2(6.6, 1.8), Vector2(-2.0, 6.6), Vector2(-0.6, -7.2)]
const HOLDS := 4.6                       # s a fire in the wind lasts
const CATCH := 8.0                       # s out of the wind until its coals are white
const REACH := 3.4                       # m to windward that something may stand
const BLOWS := Vector2(WIND.x, WIND.z)   # the wind one sees in grass and cloth (the breeze of the elements wanders unseen)
const Hearth := preload("res://systems/fx/hearth.gd")

var _fires: Array = []
var _life := [0.0, 0.0, 0.0]             # 0 out .. 1
var _coal := [0.0, 0.0, 0.0]             # 0 .. 1 white
var _lee := [false, false, false]
var _blown := [0.0, 0.0, 0.0]            # 0 in the lee .. 1 in the wind
var _t := 0.0
var _look := 0.0
var _gust := {}
var _lights: Array = [null, null, null]


func _basket(i: int, up := 0.0) -> Vector3:
	return spot_at(BASKETS[i].x, BASKETS[i].y, up)


func far() -> void:
	plant()
	var k = part("streamer", {"to": 700.0})
	preload("res://systems/campfire/props.gd").pennant(k, spot_at(1.3, -1.1), 6.6, Color("c9503c"), WIND)


func near() -> void:
	plant()
	hang(3)
	var k = part("baskets", {"to": 260.0})
	for i in 3:
		var p := _basket(i)
		var b := Basis(U_, i * 1.1)
		for j in 3:                                          # three bent legs
			var d: Vector3 = b * k.radial(j * TAU / 3.0)
			var a := on_ground(p.x + d.x * 0.62, p.z + d.z * 0.62, -0.06)
			k.cord(PackedVector3Array([a, p + d * 0.40 + U_ * 0.42, p + d * 0.24 + U_ * 0.74, p + d * 0.33 + U_ * 1.02]), 0.030, F.IRON, 4, 6)
		for q in [[0.30, 0.70], [0.40, 0.92], [0.47, 1.14]]:
			k.hoop(p + U_ * q[1], q[0], 0.026, F.IRON, Basis(), 18, 4)
		for j in 10:
			var d: Vector3 = b * k.radial(j * TAU / 10.0)
			k.cord(PackedVector3Array([p + d * 0.22 + U_ * 0.66, p + d * 0.36 + U_ * 0.84, p + d * 0.47 + U_ * 1.14, p + d * 0.53 + U_ * 1.27]), 0.016, F.IRON, 4, 4)
		for j in 7:                                          # driftwood in it
			var a := j * 0.9
			var u := Vector3(cos(a), 0.22, sin(a)) * 0.34
			k.limb(p + U_ * (0.80 + 0.035 * j) - u, p + U_ * (0.86 + 0.035 * j), p + U_ * (0.86 + 0.035 * j) + u, 0.052, 0.034, 5, F.DRIFT.darkened(0.08 * (j % 3)))
		solid_cylinder(p - U_ * 0.2, 0.42, 1.35)
	for i in 5:                                              # a heap for the next one who comes
		var p := spot_at(2.0 + 0.22 * i, 3.4 + 0.1 * (i % 2), 0.10 + 0.13 * (i % 2))
		var d := Basis(U_, 0.4 + 0.2 * i) * Vector3(0.8, 0, 0)
		k.limb(p - d, p + U_ * 0.03, p + d, 0.075, 0.05, 6, F.DRIFT.darkened(0.07 * i))


func begun() -> void:
	_fires.clear()
	var E = G.sys("elements")
	if E and _gust.is_empty():
		_gust = E.add_wind({"kind": "gust", "pos": foot + U_ * 1.5, "dir": WIND, "radius": 24.0, "strength": 7.0})     # flames and embers lean with the streamer
	for i in 3:
		var f = Hearth.new({"size": 1.2, "light": 0.9, "smoke": 0.8, "embers": 6, "spread": 0.2, "ground": 1.0})
		near_root.add_child(f)
		f.global_position = _basket(i, 0.98)
		f.visible = false
		_fires.append(f)
		reactor({"kind": "lantern", "material": "metal", "pos": _basket(i, 0.5), "center": false, "radius": 0.75, "height": 1.2,
			"on": {"ignite": func(_a = null, _b = null): return _light(i), "light": func(_a = null, _b = null): return _light(i),
			"extinguish": func(_a = null, _b = null): return false,
			"hit": func(_r, el, _pw, _i): if el in ["water", "ice", "wind"] and _coal[i] < 1.0 and not solved: _out(i)}})


func settle_in() -> void:
	for i in 3:
		_life[i] = 1.0 if solved else 0.0
		_coal[i] = 1.0 if solved else 0.0
		_blown[i] = 0.0
		_show(i)


func _light(i: int) -> bool:
	if _life[i] > 0.0 or solved:
		return false
	_life[i] = 1.0
	_look = 0.0
	sound("ignite", _basket(i, 1.0), 0.7)
	_burst("ignite", _basket(i, 1.1))
	_show(i)
	return true


func _out(i: int) -> void:
	if _life[i] <= 0.0:
		return
	_life[i] = 0.0
	_coal[i] = 0.0
	sound("steam_sizzle", _basket(i, 1.0), 0.5)
	_burst("smoke", _basket(i, 1.2))
	_show(i)


## In the wind the flame lies over the leeward rim and gutters, out of it it stands up.
func _show(i: int) -> void:
	var f = _fires[i]
	f.visible = _life[i] > 0.0
	f.heat = _life[i] * (0.66 + 0.46 * _coal[i]) * (1.0 - _blown[i] * (0.18 + 0.18 * sin(_t * 12.0 + i * 2.0)))
	f.global_position = _basket(i, 0.98 - 0.06 * _blown[i]) + WIND * 0.26 * _blown[i]


## Something solid stands to windward, or she does.
func _sheltered(i: int) -> bool:
	var p := _basket(i, 1.0)
	var P = G.sys("player")
	var up := -WIND
	if P == null:
		return false
	var fire := Vector2(p.x, p.z)
	if absf(P.pos.y - p.y) < 2.0 and Rules.in_lee(fire, BLOWS, Vector2(P.pos.x, P.pos.z), 0.8, REACH):
		return true
	var S = G.sys("spells")
	for e in S.entities.pillars if S else []:                # (so close to it that a ray would start inside)
		if Rules.in_lee(fire, BLOWS, Vector2(e.at.x, e.at.z), e.contact_r, REACH + e.contact_r):
			return true
	return not (P.ray(p + up * 0.62, p + up * REACH) as Dictionary).is_empty()


func tick(dt: float, her: Vector3) -> void:
	super(dt, her)
	if solved or chain == null or her.distance_squared_to(foot) > 3600.0:
		return
	_t += dt
	_look -= dt
	if _look <= 0.0:
		_look = 0.25
		for i in 3:
			if _life[i] > 0.0 and _coal[i] < 1.0:
				_lee[i] = _sheltered(i)
	for i in 3:
		if _life[i] <= 0.0 or _coal[i] >= 1.0 and _blown[i] == 0.0:
			continue
		_blown[i] = move_toward(_blown[i], 0.0 if _lee[i] or _coal[i] >= 1.0 else 1.0, dt * 3.0)
		if _coal[i] >= 1.0:
			_show(i)
			continue
		if _lee[i]:
			_life[i] = minf(1.0, _life[i] + dt * 0.6)
			_coal[i] = minf(1.0, _coal[i] + dt / CATCH)
			if _coal[i] >= 1.0:
				_ring(_basket(i, 0.1), Color("ffb45a"), 2.2, 0.7)
				sound("ignite", _basket(i, 1.0), 0.8, 0.8)
				hear("burning", chain.i)
		else:
			_life[i] -= dt / HOLDS
			if _life[i] <= 0.0:
				_life[i] = 0.01
				_out(i)
				continue
		_show(i)


func finale() -> void:
	for i in 3:
		_burst("embers", _basket(i, 1.2))
	sound("shrine_bell", foot, 0.5, 0.8)


func sleep() -> void:
	super()
	_fires.clear()
	_gust["dead"] = true
	_gust = {}
