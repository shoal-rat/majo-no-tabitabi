extends "res://systems/regions/chain.gd"
## The old frog of the reed tarn. He comes out when the water is warm: heat it, or come in the rain. Then fog lies on the
## tarn and he calls from one of five stones round it; whoever reaches him sees him jump to the next. Stand still at a
## stone where he is not, and he goes back to the one before. The third jump takes him home.
## When he calls, his throat lights up like a paper lantern: that is seen across the water.
## Learnt from the Satoyama ponds of Ōmi, where the evening is told by who is calling.

const STONES := [Vector2(9.6, -5.4), Vector2(-9.2, -6.2), Vector2(6.2, 9.2), Vector2(10.8, 2.6), Vector2(0.8, -11.0)]
const WAY := [2, 4, 1]                   # the stones he calls from, the last one is his own
const HOME := 1
const CLOSE_TO := 2.7                    # m: he sees her
const FOG := 85.0                        # s
const CROAK := 1.15                      # s his throat stands full
const BIG := 1.45                        # he is as old as the tarn
const COL := Color("6f8a3d")

var _frog: Node3D
var _throat: MeshInstance3D
var _lamp: OmniLight3D
var _stop := -1                          # which of WAY he sits on, -1 under water
var _from := Vector3.ZERO
var _to := Vector3.ZERO
var _leap := 1.0
var _call := 0.0
var _blown := 0.0
var _fog := 0.0
var _mist: ShaderMaterial
var _haze := 0.0                         # how much of the fog is there
var _stood := 0.0
var _slow := 0.0
var _said_wait := false


func make_materials() -> void:
	_mist = ShaderMaterial.new()
	_mist.shader = load("res://render/fen_mist.gdshader")
	_mist.set_shader_parameter("look_noise", load("res://render/tex/noise4.png"))
	_mist.set_shader_parameter("fine", 4.5)
	_mist.set_shader_parameter("soft", 0.9)
	_mist.set_shader_parameter("shine", Vector3(0.16, 0.24, 0.17))      # what is under it is warm
	_mist.set_shader_parameter("thick", 0.0)
	_mist.render_priority = 3


func _stone_top(i: int) -> Vector3:
	return spot_at(STONES[i].x, STONES[i].y, 0.30)


func near() -> void:
	plant()
	hang(4)
	var k = part("stones", {"to": 140.0, "finish": stone()})
	for i in STONES.size():
		var p := spot_at(STONES[i].x, STONES[i].y)
		F.sack(k, p + U_ * 0.02, Vector3(0.62, 0.30, 0.52), Basis(U_, i * 1.3), Color("a79f8c").darkened(0.05 * (i % 3)), 70 + i, 7, 4.2, 0.8)
		solid_cylinder(p - U_ * 0.3, 0.46, 0.56)
	rise(k, 0)
	k = part("reeds", {"to": 150.0})
	for i in STONES.size():
		var p := spot_at(STONES[i].x, STONES[i].y)
		var back := (p - foot).normalized()
		for j in 15:
			var a := j * 2.399
			var q: Vector3 = p + back * k.jitter(0.65, 1.15) + Vector3(cos(a), 0, sin(a)) * k.jitter(0.1, 0.55)
			q = on_ground(q.x, q.z, -0.05)
			var top: Vector3 = q + U_ * k.jitter(1.0, 1.75) + Vector3(cos(a), 0, sin(a)) * 0.16
			k.cord(PackedVector3Array([q, q.lerp(top, 0.55), top]), 0.013, Color("7c8f4a") if j % 3 else Color("a5a45e"), 0, 4)
			if j % 4 == 0:
				k.bead(top, 0.034, 0.13, Color("6a4431"))
			k.leaf(q.lerp(top, 0.3), (top - q) * 0.6 + Vector3(sin(a), 0, cos(a)) * 0.35, 0.045, Color("6c8a45"), back)
		for j in 3:                                          # water mint at its foot
			k.tuft(p + Vector3(cos(j * 2.0 + i), 0, sin(j * 2.0 + i)) * 0.74, 0.8, Color("8f7fc0") if (i + j) % 2 else Color("e8e2c2"))
	_mist.set_shader_parameter.call_deferred("glow", Vector4(foot.x, foot.z, 0.8, 11.0))
	surface("mist", mist_sheets(Vector3(foot.x, float(row.water), foot.z), Vector2(15.0, 15.0), [0.22, 0.60, 1.05, 1.6], low), {"finish": _mist, "shadow": false, "to": 160.0})
	k = part("frog", {"to": 110.0})
	F.frog(k, Vector3.ZERO, 0.0, 1.7, COL)
	var hat := Basis(Vector3.RIGHT, -0.16)                   # somebody has plaited him one, with a ribbon
	var on := Vector3(0, 0.585, 0.15)
	k.lathe(on, PackedVector2Array([Vector2(0.235, -0.012), Vector2(0.225, 0.012), Vector2(0.118, 0.026), Vector2(0.104, 0.112), Vector2(0.060, 0.142), Vector2(0.002, 0.146)]), Color("d8b76a"), 16, 22, hat)
	k.hoop(on + hat * Vector3(0, 0.040, 0), 0.118, 0.014, F.RED, hat, 16, 0)


func begun() -> void:
	_frog = near_root.get_node_or_null("frog")
	_throat = MeshInstance3D.new()
	_throat.mesh = orb(0.15, 0.26, 14, 8)
	_throat.material_override = Props.glow(Color("e4f29a"), 0.0)
	_throat.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_throat.visible = false
	_frog.add_child(_throat)
	_throat.position = Vector3(0, 0.235, 0.33)
	_lamp = OmniLight3D.new()
	_lamp.light_color = Color("e4f29a")
	_lamp.omni_range = 5.5
	_lamp.light_energy = 0.0
	_lamp.visible = false
	_frog.add_child(_lamp)
	_lamp.position = Vector3(0, 0.55, 0.75)
	_frog.scale = Vector3.ONE * BIG
	reactor({"kind": "prop", "material": "water", "pos": Vector3(foot.x, float(row.water) - 0.9, foot.z), "center": false, "radius": 7.6, "height": 2.0,
		"flammable": 0.0, "on": {"hit": func(_r, el, _pw, _i): if el in ["fire", "sun"]: _warm()}})
	guests("frogs", PackedVector2Array([Vector2(foot.x + 9.0, foot.z), Vector2(foot.x - 9.0, foot.z + 2.0)]), 17.5, 8.0)


func settle_in() -> void:
	_stop = WAY.size() - 1 if solved else -1
	_leap = 1.0
	_to = _stone_top(HOME)
	_call = 3.0
	_fog = 0.0
	_haze = 0.0
	_mist.set_shader_parameter("thick", 0.0)
	near_root.get_node("mist").visible = false
	if _frog:
		_frog.visible = solved
		_sit(_to)


func _sit(at: Vector3) -> void:
	_frog.global_position = at
	_frog.rotation.y = atan2(foot.x - at.x, foot.z - at.z)


## How full his throat is, 0..1, and how bright.
func _swell(full: float) -> void:
	_throat.visible = full > 0.02
	_lamp.visible = _throat.visible
	if _throat.visible:
		_throat.scale = Vector3.ONE * (0.35 + 0.65 * full)
		Props.set_glow(_throat.material_override, 0.35 + 1.5 * full)
		_lamp.light_energy = 1.3 * full


## Fog comes up from the warm water, and with it the frog.
func _warm(quiet := false) -> void:
	if solved:
		return
	if _fog <= 0.0:
		for i in 5:
			var a := i * TAU / 5.0 + 0.6
			_burst("steam", Vector3(foot.x + cos(a) * 4.8, float(row.water) + 0.1, foot.z + sin(a) * 4.8), {"scale": 1.4})
		sound("steam", Vector3(foot.x, float(row.water), foot.z), 0.3 if quiet else 0.9, 0.6)
	_fog = FOG
	if hear("warm"):
		_stop = 0
		_come(_stone_top(WAY[0]), true)


## He jumps: from the stone he sits on, or out of the water.
func _come(to: Vector3, out := false) -> void:
	_from = Vector3(lerpf(foot.x, to.x, 0.55), float(row.water) - 0.2, lerpf(foot.z, to.z, 0.55)) if out or _frog == null else _frog.global_position
	_to = to
	_leap = 0.0
	_call = 1.6
	if _frog:
		_frog.visible = true
	sound("splash", _from, 0.35, 1.3)


func lost(i: int) -> void:
	_stop = i - 1
	if _stop < 0:
		_fog = minf(_fog, 0.1)
		if _frog:
			_frog.visible = false
		_burst("splash", _frog.global_position if _frog else foot)
	else:
		_come(_stone_top(WAY[_stop]))


func finale() -> void:
	sound("frog_choir", _to, 1.0)
	_burst("moon_motes", _to + U_ * 0.8)
	_ring(Vector3(foot.x, float(row.water) + 0.05, foot.z), Color("cfe8a0"), 7.0, 1.6)
	_call = 9.0


func tick(dt: float, her: Vector3) -> void:
	super(dt, her)
	if _frog == null or chain == null:
		return
	var d2 := her.distance_squared_to(foot)
	if d2 > 5000.0:
		return
	_slow -= dt
	if _slow <= 0.0:
		_slow = 1.0
		var wx = G.sys("weather")
		if not solved and _fog <= 0.0 and wx and d2 < 900.0 and wx.rain_at(foot.x, foot.z) > 0.3:
			_warm(true)
	if _fog > 0.0:
		_fog -= dt
		if _fog <= 0.0 and not solved and chain.i > 0:           # the water is cold again: he goes home, one starts anew
			chain.i = 0
			_slip()
	var thick := 2.4 * smoothstep(0.0, 6.0, _fog)
	if _haze != thick:
		_haze = move_toward(_haze, thick, dt * 1.2)
		_mist.set_shader_parameter("thick", _haze)
		near_root.get_node("mist").visible = _haze > 0.01
	if _leap < 1.0:
		_leap = minf(1.0, _leap + dt / 0.9)
		var p := _from.lerp(_to, _leap)
		p.y += sin(_leap * PI) * (1.6 + _from.distance_to(_to) * 0.12)
		_frog.global_position = p
		_frog.rotation.y = atan2(_to.x - _from.x, _to.z - _from.z)
		_frog.rotation.x = -0.7 * cos(_leap * PI)
		_swell(0.55)                                         # one sees where he goes
		if _leap >= 1.0:
			_frog.rotation.x = 0.0
			_sit(_to)
			sound("land", _to, 0.3, 1.7)
			_ring(_to - U_ * 0.2, Color("d8e8b0"), 0.9, 0.4)
		return
	if _stop < 0:
		return
	_call -= dt
	if _call <= 0.0:
		var h: float = G.sys("sky").hour()
		var asleep := solved and h > 8.0 and h < 17.0
		_call = 9.0 if solved else 2.3
		if not asleep and _end < 0.0:
			sound("frog_low", _to, 0.95, 0.92 + 0.1 * _stop)
			_blown = CROAK
			if not solved:
				_ring(_to - U_ * 0.22, Color("e6f0c0"), 1.5, 0.8)
	_blown = maxf(0.0, _blown - dt)
	_swell(sin(clampf(_blown / CROAK, 0.0, 1.0) * PI) * (0.82 + 0.18 * sin(_blown * 34.0)))
	var P = G.sys("player")
	if solved or _end >= 0.0 or P == null or P.on_broom:
		return
	if Vector2(her.x - _to.x, her.z - _to.z).length() < CLOSE_TO:
		if hear("near", WAY[_stop]) and not chain.done():
			_stop += 1
			_come(_stone_top(WAY[_stop]))
		return
	var wrong := -1
	for i in STONES.size():
		if i != WAY[_stop] and Vector2(her.x - _spots[i].x, her.z - _spots[i].z).length() < 1.7:
			wrong = i
	_stood = _stood + dt if wrong >= 0 and P.speed < 0.4 else 0.0
	if _stood > 1.1:
		_stood = -3.0
		hear("near", wrong)


var _spots: Array = []


func wake() -> void:
	_spots = range(STONES.size()).map(func(i): return _stone_top(i))
	super()


func sleep() -> void:
	super()
	_fog = 0.0
	_haze = 0.0
	_frog = null
	_throat = null
	_lamp = null
