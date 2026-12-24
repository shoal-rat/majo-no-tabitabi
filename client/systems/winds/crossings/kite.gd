extends RefCounted
## kite — a child's kite has torn its string. It dances off with the wind, the child runs after it through the grass; whoever is
## quick has it by the string before it is too high, and brings it back to the one who stands down there and waves. It leads
## nowhere, and nobody is cross when it is gone.

const Silk := preload("res://systems/wilds/wind_silk.gd")
const SILK := preload("res://systems/wilds/wind_silk.gdshader")
const Rider := preload("res://systems/byways/rider.gd")
const TIME := 12.0             # s from the moment she is after it
const AFTER := 48.0            # m: so near she is after it
const NEAR := 3.6              # m from the kite, or from its string
const STRING := 9.0            # m of it are left
const BACK := 7.5              # m from the child: it takes the kite out of her hand
const PRIZE := 15
const RUN := 3.2               # m/s: the child after its kite
const RUNS := 26.0             # m, then it is out of breath
const MEETS := 24.0            # m: from here on it comes to meet her
const KEEP := 150.0            # s she may take over it
const TOW := Vector3(2.9, 2.7, 1.2)    # m from her while she has it: to her side, up, a little ahead; so it never flies into the lens
const BIG := 2.4               # it is a large kite for a small child
const READ := 0.045            # and never smaller than this share of its distance, up to twice as large
const CHILD := {"asset": "char_saya", "file": "journey/saya.glb", "scale": 0.74, "foot": true, "clip": "wave",
	"tint": [["Hair", "#8a5a34"], ["coat|lining|edge", "#e0a23c"], ["skirt", "#7a4a3a"], ["blouse|collar", "#f7efe0"], ["sash|accent|leather", "#4f7f9a"], ["stockings", "#5a4a44"]]}

enum { LOOSE, HERS, HOME, GONE }

var D                          # sky.gd
var state := LOOSE
var _p := Vector3.ZERO
var _v := Vector3.ZERO
var _t := 0.0
var _hunt := -1.0
var _child: Node3D
var _home := Vector3.ZERO      # where it stands
var _ran := 0.0
var _legs := 0.0               # m/s it runs at
var _face := 0.0
var _wave := 0.0
var _free := true              # nothing before its feet, asked five times a second
var _feet := 0.0
var _kite: MeshInstance3D
var _string: MeshInstance3D
var _from := Vector3.ZERO
var _yaw := 0.0
var _flap := 0.0
var _floor := 0.0              # the ground under it, asked five times a second
var _look := 0.0


func begin(p: Vector3, v: Vector3) -> bool:
	if D.sky("rain") > 0.1 or D.night() > 0.35:
		return false
	var yaw: float = D.course(v)
	var found := false
	for i in 7:
		var a: float = yaw + D.rng.randf_range(-0.45, 0.45)
		var d: float = D.rng.randf_range(85.0, 125.0)
		_home = Vector3(p.x + sin(a) * d, 0, p.z + cos(a) * d)
		if _open(p):
			found = true
			break
	if not found:
		return false
	# it has had a while to get away: up where she flies, against the sky, on her side of the child
	var back := Vector3(p.x - _home.x, 0, p.z - _home.z).normalized()
	_p = _home + back * 26.0
	_p.y = clampf(p.y + 7.0, _home.y + 14.0, _home.y + 80.0)
	_yaw = yaw
	_child = Rider.make(CHILD)
	D.root.add_child(_child)
	_child.global_position = _home
	var k := Silk.new()
	k._flight(Vector3.ZERO, 1.0, Color("e2553f"), 0)
	_kite = MeshInstance3D.new()
	_kite.mesh = k.build()
	var m := ShaderMaterial.new()
	m.shader = SILK
	m.set_shader_parameter("sail", true)
	_kite.material_override = m
	_kite.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	D.root.add_child(_kite)
	var line := Silk.new()
	_line(line)
	_string = MeshInstance3D.new()
	_string.mesh = line.build()
	_string.material_override = ShaderMaterial.new()
	_string.material_override.shader = SILK
	_string.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	D.root.add_child(_string)
	_place(0.0)
	return true


## Its string with three bows in it, a metre long: _place stretches it.
static func _line(k) -> void:
	for side: Vector3 in [Vector3(0.018, 0, 0), Vector3(0, 0, 0.018)]:
		k.face(Vector3(0, -0.5, 0) - side, Vector3(0, -0.5, 0) + side, Vector3(0, 0.5, 0) + side, Vector3(0, 0.5, 0) - side, Color("fff3d8"), k.WING)
	for i in 3:
		var y := -0.34 + 0.22 * i
		var col: Color = [Color("f0b23c"), Color("fff3d8"), Color("4f8fb8")][i]
		for x: Vector3 in [Vector3(0.21, 0, 0.06), Vector3(-0.21, 0, -0.06)]:
			k.face(Vector3(0, y, 0), Vector3(0, y, 0) + x + Vector3(0, 0.014, 0), Vector3(0, y, 0) + x * 1.15, Vector3(0, y, 0) + x - Vector3(0, 0.014, 0), col, k.WING)


## Dry, level, open ground a child may stand on, not far below her.
func _open(p: Vector3) -> bool:
	var W = G.sys("world")
	var P = G.sys("player")
	var h: float = W.height_at(_home.x, _home.z)
	if h < 1.6 or P.world_is_water(_home.x, _home.z) or p.y - h > 130.0 or h > p.y + 30.0 or D.S.still(_home.x, _home.z, 0.0) or D.shut(p, _home.x, _home.z):
		return false
	for o: Vector2 in [Vector2(4, 0), Vector2(-4, 0), Vector2(0, 4), Vector2(0, -4)]:
		if absf(W.height_at(_home.x + o.x, _home.z + o.y) - h) > 0.9:
			return false
	var hit: Dictionary = P.ray(Vector3(_home.x, h + 30.0, _home.z), Vector3(_home.x, h - 1.0, _home.z))
	_home.y = h
	return hit.is_empty() or absf(hit.position.y - h) < 0.5


func tick(dt: float, p: Vector3) -> bool:
	_t += dt
	var P = G.sys("player")
	_run(dt, p)
	match state:
		LOOSE:
			_loose(dt, p)
			var d := minf(_p.distance_to(p + Vector3(0, 0.6, 0)), Geometry3D.get_closest_point_to_segment(p, _p, _p - Vector3(0, STRING, 0)).distance_to(p) + 0.8)
			if d < NEAR and (P.on_broom or P.gliding):
				_caught()
			elif _hunt < 0.0 and d < AFTER:
				_hunt = 0.0
				D.say("winds.kite.loose")
				D.sfx("whoosh", {"pos": _p, "vol": 0.7, "pitch": 1.3})
			elif _hunt >= 0.0:
				_hunt += dt
			if _hunt > TIME or _t > 55.0 or p.distance_to(_home) > 330.0:
				state = GONE
				_t = 0.0
		HERS:
			var f := Vector3(sin(P.yaw), 0, cos(P.yaw))
			var at: Vector3 = P.visual_pos + Vector3(-f.z, 0, f.x) * (TOW.x + 0.6 * sin(_t * 1.1)) + f * TOW.z + Vector3(0, TOW.y + 0.6 * sin(_t * 2.3), 0)
			_v = _v.lerp(P.vel + (at - _p) * 3.2, 1.0 - exp(-6.0 * dt))
			_p += _v * dt
			_place(dt, P.visual_pos + Vector3(0, 0.75, 0))
			var away := Vector2(p.x - _home.x, p.z - _home.z).length()
			if away < BACK and p.y - _home.y < 11.0:
				_give(p)
			elif _t > KEEP or away > 520.0:
				_pin(false)
				state = GONE
				_t = 0.0
		HOME:
			# on its string again, over the child's head
			var up := _home + Vector3(3.0 * sin(_t * 0.5), 11.0 + 1.6 * sin(_t * 0.9), 2.4 * cos(_t * 0.4))
			_p = _from.lerp(up, smoothstep(0.0, 1.6, _t))
			_place(dt, _home + Vector3(0, 1.05, 0))
			if _t > 40.0 or p.distance_to(_home) > 240.0:
				leave()
				return true
		GONE:
			_v = _v.lerp(Vector3(sin(_yaw) * 9.0, 9.0, cos(_yaw) * 9.0), 1.0 - exp(-1.2 * dt))
			_p += _v * dt
			_place(dt)
			if _t > 11.0:
				leave()
				return true
	return false


## The child: after it through the grass as long as it is loose and nothing stands in its way, up to her when she comes down.
func _run(dt: float, p: Vector3) -> void:
	var to := _p if state == LOOSE or state == GONE else p
	var way := Vector2(to.x - _home.x, to.z - _home.z)
	var far := way.length()
	way /= maxf(far, 0.01)
	var on := false
	match state:
		LOOSE: on = far > 2.0 and _ran < RUNS
		HERS: on = far > 2.6 and far < MEETS and p.y - _home.y < MEETS
		HOME: on = far > 2.6 and _t < 5.0
	_feet -= dt
	if on and _feet <= 0.0:
		_feet = 0.2
		_free = _path(way)
	_legs = move_toward(_legs, RUN if on and _free else 0.0, 9.0 * dt)
	if _legs > 0.05:
		_home.x += way.x * _legs * dt
		_home.z += way.y * _legs * dt
		_home.y = G.sys("world").height_at(_home.x, _home.z)
		_ran += _legs * dt if state == LOOSE else 0.0
	_face = lerp_angle(_face, atan2(way.x, way.y), 1.0 - exp(-7.0 * dt))
	_child.global_position = _home
	_child.rotation = Vector3(0, _face, 0)
	if _child.actor == null:
		return
	_child.actor.move(_legs / float(CHILD.scale))
	_wave = _wave - dt if _legs < 0.3 else 0.0
	if _legs < 0.3 and _wave <= 0.0:
		_wave = 3.5
		_child.actor.play("wave")


## Dry, no step and no wall for the next two metres that way.
func _path(way: Vector2) -> bool:
	var W = G.sys("world")
	var P = G.sys("player")
	var q := _home + Vector3(way.x, 0, way.y) * 2.0
	q.y = W.height_at(q.x, q.z)
	return absf(q.y - _home.y) < 1.3 and q.y > 1.6 and not P.world_is_water(q.x, q.z) and P.ray(_home + Vector3(0, 0.7, 0), q + Vector3(0, 0.7, 0)).is_empty()


## It gets away from whoever is slow: off with the wind, up and down like a swallow, a little out of her way at the last moment.
func _loose(dt: float, p: Vector3) -> void:
	var E = G.sys("elements")
	var b: Vector3 = E.breeze() if E else Vector3.ZERO
	var w := Vector3(b.x, 0, b.z)
	var go := w.normalized() if w.length() > 0.4 else Vector3(sin(_yaw), 0, cos(_yaw))
	var level: float = clampf(p.y + 3.0, _home.y + 14.0, _home.y + 80.0)
	var want := go * (5.5 + 2.0 * sin(_t * 0.9)) + Vector3(go.z, 0, -go.x) * (4.5 * sin(_t * 0.8)) + Vector3(0, clampf((level - _p.y) * 0.5, -3.0, 6.0) + 4.0 * sin(_t * 1.5), 0)
	var away := _p - p
	if _hunt >= 0.0 and away.length() < 11.0:
		want += away.normalized() * 3.0
	_v = _v.lerp(want, 1.0 - exp(-2.4 * dt))
	_p += _v * dt
	_look -= dt
	if _look <= 0.0:
		_look = 0.2
		_floor = D.floor_at(_p.x, _p.z)
	_p.y = maxf(_p.y, _floor + 8.0)
	_place(dt)
	_flap -= dt
	if _flap <= 0.0:                   # one hears it beat in the wind
		_flap = 0.55 + 0.3 * absf(sin(_t))
		D.sfx("cloth", {"pos": _p, "vol": 0.9, "pitch": 0.9 + 0.25 * absf(sin(_t * 1.7))})


func _caught() -> void:
	state = HERS
	_t = 0.0
	D.S.met("kite")
	D.sfx("grab", {"vol": 0.8})
	D.sfx("cloth_rustle", {"vol": 0.9, "delay": 0.05})
	var fx = G.sys("fx")
	if fx:
		fx.burst("feathers", _p, {"color": Color("ffd9a0"), "scale": 0.8})
	D.say("winds.kite.caught")
	_pin(true)


func _give(p: Vector3) -> void:
	state = HOME
	_from = _p
	_t = 0.0
	_pin(false)
	D.sfx("levelup_rise", {"pos": _home, "vol": 0.5, "pitch": 1.2})
	D.sfx("whoosh", {"pos": _home, "vol": 0.6, "pitch": 1.4})
	D.pay(PRIZE, _home + Vector3(0, 1.2, 0))
	var tale: Dictionary = D.rumour(p)
	if tale.is_empty():
		D.say("winds.kite.back")
	else:
		D.tell(tale, "winds.kite.tale")


## The kite with its nose into its own way, and the string down to `hand`, or loose below it.
func _place(dt: float, hand := Vector3.INF) -> void:
	var flat := Vector2(_v.x, _v.z)
	if flat.length() > 0.6:
		_yaw = lerp_angle(_yaw, atan2(_v.x, _v.z), 1.0 - exp(-3.0 * maxf(dt, 0.001)))
	var cam = G.sys("camera")
	var off: float = _p.distance_to(cam.cam.global_position) if cam and cam.cam else 0.0
	_kite.global_position = _p
	_kite.rotation = Vector3(-0.35 + 0.12 * sin(_t * 2.1), _yaw, 0.30 * sin(_t * 1.6))
	_kite.scale = Vector3.ONE * clampf(off * READ, BIG if state != HERS else BIG * 0.8, BIG * 2.0)
	var end := hand if hand.is_finite() else _p + Vector3(-1.2 * sin(_yaw) + 0.7 * sin(_t * 2.0), -STRING, -1.2 * cos(_yaw) + 0.7 * cos(_t * 1.7))
	var l := _p.distance_to(end)
	var y := (_p - end) / maxf(l, 0.01)
	var x := y.cross(Vector3.FORWARD if absf(y.z) < 0.9 else Vector3.RIGHT).normalized()
	var thin := 0.6 if state == HERS else 1.0
	_string.global_transform = Transform3D(Basis(x * thin, y * l, x.cross(y) * thin), (_p + end) * 0.5)


func _pin(on: bool) -> void:
	var ui = G.sys("ui")
	if ui:
		ui.set_markers([{"id": "winds_child", "pos": _home + Vector3(0, 1.9, 0), "icon": "side", "kind": "npc", "label": G.t("winds.kite.child"), "color": "#f2d9a0", "range": 600.0}] if on else [], "winds")


## Off with the wind; but one that she has by its string stays with her until it is home.
func part() -> void:
	if state == LOOSE:
		state = GONE
		_t = 0.0


func leave() -> void:
	_pin(false)
	for n in [_kite, _string, _child]:
		if is_instance_valid(n):
			n.queue_free()
