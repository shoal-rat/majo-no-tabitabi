extends "res://systems/regions/chain.gd"
## The west dolmen breathes. A bowl in its mouth keeps the rain; heated, it steams, and in the steam stand three signs:
## which of the three ringed stones outside the lightning is to visit first, second and third. In rain and in the wet of
## a grey morning it breathes by itself. The stones take her thunder, or a storm's.
## Learnt from the cup marks and ringed stones of Kilmartin Glen in Argyll, which show best on a wet day.

const STONES := [Vector2(-6.2, -6.6), Vector2(-0.2, -9.4), Vector2(6.0, -6.9)]     # with one, two and three rings
const ORDER := [3, 1, 2]
const BOWL := Vector2(0.02, -2.25)
const STAY := 55.0                       # s the signs can be read
const VEIL := Vector2(2.4, 1.75)         # m
const VEIL_UP := 0.95                    # m: above the leaves that stand round the bowl

var _signs: ShaderMaterial
var _bands: Array = []                   # a glow for the rings of each stone
var _glow := [0.0, 0.0, 0.0]
var _bowl := Vector3.ZERO
var _steam := 0.0
var _k := 0.0
var _em
var _slow := 0.0


func make_materials() -> void:
	_signs = ShaderMaterial.new()
	_signs.shader = preload("res://render/steam_signs.gdshader")
	_signs.set_shader_parameter("order", Vector3(ORDER[0], ORDER[1], ORDER[2]))
	for i in 3:
		_bands.append(Props.glow(Color("8fd0ff"), 0.12))


func near() -> void:
	plant()
	var yaw := float(row.yaw)
	hang(4)
	var k = part("stones", {"to": 260.0, "finish": stone()})
	for i in 3:
		var p := spot_at(STONES[i].x, STONES[i].y)
		var b := Basis(U_, atan2(foot.x - p.x, foot.z - p.z)) * Basis(Vector3.RIGHT, 0.03 * (i - 1))
		var h := 2.35 - 0.16 * absi(i - 1)
		F.sack(k, p + U_ * (h * 0.44), Vector3(0.52, h * 0.56, 0.30), b, Color("a39a8c").darkened(0.04 * i), 31 + i, 8, 5.4, 0.55)
		for j in 3:
			var a := j * 2.1 + i
			var q := p + Vector3(cos(a), 0, sin(a)) * 0.62
			F.sack(k, on_ground(q.x, q.z, 0.05), Vector3(0.26, 0.17, 0.22), Basis(U_, a), Color("948b7e"), 50 + i * 3 + j, 4, 3.6, 1.2)
		solid_cylinder(p - U_ * 0.2, 0.5, h)
	_bowl = spot_at(BOWL.x, BOWL.y)
	k.lathe(_bowl - U_ * 0.12, PackedVector2Array([Vector2(0.46, 0.0), Vector2(0.60, 0.16), Vector2(0.66, 0.42), Vector2(0.63, 0.50), Vector2(0.54, 0.49), Vector2(0.46, 0.40), Vector2(0.002, 0.34)]), Color("b0a595"), 18, 0, Basis(), 0.4)
	rise(k, 0)
	solid_cylinder(_bowl - U_ * 0.2, 0.62, 0.6)
	k = part("water", {"to": 90.0, "shadow": false})
	k.lathe(_bowl + U_ * 0.30, PackedVector2Array([Vector2(0.52, 0.0), Vector2(0.002, 0.006)]), Color("6fb4c4"), 18, 6)
	for i in 3:                                              # rings cut into the side that looks at the dolmen
		var p := spot_at(STONES[i].x, STONES[i].y)
		k = part("rings%d" % i, {"to": 200.0, "shadow": false, "finish": _bands[i]})
		var b := Basis(U_, atan2(foot.x - p.x, foot.z - p.z)) * Basis(Vector3.RIGHT, 0.03 * (i - 1))
		for j in i + 1:
			var y := 1.62 - 0.27 * j
			var arc := PackedVector3Array()
			for q in 9:
				var a := lerpf(-1.05, 1.05, q / 8.0)
				arc.append(p + b * Vector3(sin(a) * 0.50, y, cos(a) * 0.33))
			k.cord(arc, 0.036, Color.WHITE, 0, 5)
	k = part("veil", {"to": 90.0, "shadow": false, "finish": _signs})
	var x := -Basis(U_, yaw).x                               # read from outside, the first one on the left, clear of the slab's edge
	var a0 := spot_at(BOWL.x, BOWL.y - 0.05) - x * VEIL.x * 0.5 + U_ * VEIL_UP
	k.face(a0, a0 + x * VEIL.x, a0 + x * VEIL.x + U_ * VEIL.y, a0 + U_ * VEIL.y, Color.WHITE)
	_signs.set_shader_parameter.call_deferred("origin", a0)
	_signs.set_shader_parameter.call_deferred("across", x * VEIL.x)
	_signs.set_shader_parameter.call_deferred("tall", VEIL.y)


func begun() -> void:
	_bowl = spot_at(BOWL.x, BOWL.y)
	reactor({"kind": "prop", "material": "water", "pos": _bowl, "center": false, "radius": 0.7, "height": 0.9, "flammable": 0.0,
		"on": {"hit": func(_r, el, _pw, _i): if el in ["fire", "sun"]: _breathe(STAY)}})
	for i in 3:
		reactor({"kind": "prop", "material": "stone", "pos": spot_at(STONES[i].x, STONES[i].y), "center": false, "radius": 0.6, "height": 2.4,
			"immune": ["water"], "on": {"hit": func(_r, el, _pw, _i): if el == "thunder": _struck(i)}})


func settle_in() -> void:
	_steam = 0.0
	for i in 3:
		_glow[i] = 1.0 if solved else 0.0
		Props.set_glow(_bands[i], 0.9 if solved else 0.12)
	_signs.set_shader_parameter("lit", 3.0 if solved else 0.0)


## The bowl boils over: the signs come out for a while.
func _breathe(sec: float, quiet := false) -> void:
	var was := _steam > 0.0
	_steam = maxf(_steam, sec)
	if not was:
		sound("steam", _bowl, 0.35 if quiet else 0.8, 0.85)
		var fx = G.sys("fx")
		if fx:
			_em = fx.emitter("steam", {"pos": _bowl + U_ * 0.35, "radius": 0.55, "height": 1.2, "rate": 0.5})
	if chain.i == 1:
		chain.t = 0.0                                        # as long as it goes on she has time to read
	hear("steam")


func _struck(i: int) -> void:
	if solved:
		return
	var p := spot_at(STONES[i].x, STONES[i].y)
	if hear("thunder", i):
		_glow[i] = 1.0
		sound("shrine_bell" if chain.done() else "chime", p, 0.7, 0.7 + 0.12 * chain.i)
		_ring(p + U_ * 0.1, Color("9fd8ff"), 2.2, 0.7)
	else:
		_burst("dust", p + U_ * 1.2)
	_signs.set_shader_parameter("lit", float(maxi(0, chain.i - 1)))


func lost(i: int) -> void:
	if i == 0:
		_steam = 0.0
	else:
		_glow[ORDER[i - 1] - 1] = 0.0
	_signs.set_shader_parameter("lit", float(maxi(0, chain.i - 1)))


func finale() -> void:
	_steam = maxf(_steam, 14.0)
	sound("quake", foot, 0.5, 0.8)
	_burst("dust", foot + U_ * 0.4, {"scale": 1.4})
	for i in 3:
		_ring(spot_at(STONES[i].x, STONES[i].y, 0.1), Color("9fd8ff"), 3.0, 1.1)


func tick(dt: float, her: Vector3) -> void:
	super(dt, her)
	_slow -= dt
	if _slow <= 0.0:
		_slow = 0.6
		var wx = G.sys("weather")
		if wx and wx.rain_at(foot.x, foot.z) > 0.25 and her.distance_squared_to(foot) < 1600.0:      # a wet stone sweats by itself
			_breathe(3.0, true)
	if _steam > 0.0:
		_steam -= dt
		if _steam <= 0.0 and _em:
			_em.stop()
			_em = null
	var want := smoothstep(0.0, 4.0, _steam)
	if _k != want:
		_k = move_toward(_k, want, dt * 0.9)
		_signs.set_shader_parameter("k", _k)
	for i in 3:
		var to: float = 0.9 if solved else 0.12 + 1.5 * _glow[i]
		var now: float = _bands[i].get_shader_parameter("k")
		if absf(now - to) > 0.01:
			Props.set_glow(_bands[i], lerpf(now, to, minf(1.0, dt * 5.0)))


func sleep() -> void:
	super()
	if _em:
		_em.remove()
		_em = null
	_steam = 0.0
