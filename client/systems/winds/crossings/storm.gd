extends RefCounted
## storm — one cloud with a temper, a quarter of a kilometre across, all by itself in the sky. Round it is a matter of a
## quarter of a minute. Through it the rain is loud, the air goes up, and lightning feels its way down for a good second before
## it strikes; drops of glass hang in there that it has made of the dust.

const Heap := preload("res://systems/winds/heap.gd")
const Props := preload("res://systems/byways/props.gd")
const SHAFT := preload("res://systems/winds/shaft.gdshader")
const R := 120.0
const HIGH := 92.0             # m of the cloud for one of its own (heap.gd storm)
const WARN := 1.2              # s from the first feeler to the stroke
const HURT := 18.0
const HIT := 6.5               # m from the stroke
const EVERY := Vector2(2.0, 3.2)
const WORTH := 4               # stardust a drop
const NEAR := 5.0
const LIFT := 6.0              # m/s in its middle
const LASTS := 110.0
const COMES := 5.0             # s until it has grown out of the haze
const GOES := 9.0
const UNDER := {"cover": 0.94, "rain": 0.92, "warmth": 0.16, "wind": 1.7}     # the weather in it (weather.gd cell)
const AROUND := 1.55           # of R: from here in it begins to close over her

var D                          # sky.gd
var got := 0
var _c := Vector3.ZERO         # the middle of its foot
var _t := 0.0
var _inside := false
var _was_in := false
var _node: Node3D              # shaft and shadow; the cloud beside it
var _cloud: Heap
var _wall: ShaderMaterial
var _glow: OmniLight3D
var _drops: Array = []
var _path := PackedVector3Array()      # the way of the stroke that comes next, from the cloud to the ground
var _next := 1.5
var _mark := Vector3.ZERO
var _fuse := -1.0
var _feel := 0.0
var _flick := 0.0
var _spark := Vector3.ZERO     # where in the cloud it lightens
var _heap_t := 0.0
var _end := -1.0
var _loop = null
var _drift := Vector3.ZERO


func begin(p: Vector3, v: Vector3) -> bool:
	var h: float = D.S.hour()
	if D.night() > 0.6 or (D.sky("cover") < 0.45 and (h < 13.0 or h > 19.0)):
		return false
	var yaw: float = D.course(v) + D.rng.randf_range(-0.25, 0.25)
	_c = p + Vector3(sin(yaw), 0, cos(yaw)) * 420.0
	var foot: float = D.floor_at(_c.x, _c.z)
	if D.S.still(_c.x, _c.z, 0.0) or foot > p.y + 10.0 or D.shut(p, _c.x, _c.z):
		return false
	_c.y = maxf(p.y + 34.0, foot + 78.0)
	var E = G.sys("elements")
	var b: Vector3 = E.breeze() if E else Vector3.ZERO
	_drift = Vector3(b.x, 0, b.z).limit_length(2.5)
	var shape := Heap.storm()
	_cloud = Heap.new(shape.size())
	_cloud.begin()
	_cloud.put(shape, Vector3.ZERO, Vector3.ONE)
	_cloud.commit()
	_cloud.mat.set_shader_parameter("grain", 0.0105)
	_cloud.mat.set_shader_parameter("worn", 0.34)
	_cloud.mat.set_shader_parameter("wrath", 1.0)
	D.root.add_child(_cloud.node)
	_node = Node3D.new()
	_wall = ShaderMaterial.new()
	_wall.shader = SHAFT
	_wall.render_priority = 1              # it veils the trees behind it too, which are drawn as glass
	_wall.set_shader_parameter("noise4", load("res://render/tex/noise4.png"))
	var deep: float = _c.y - minf(foot, D.floor_at(_c.x + 80, _c.z)) + 40.0
	var wall := MeshInstance3D.new()
	wall.mesh = _curtain(deep, _drift * 9.0)
	wall.material_override = _wall
	wall.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_node.add_child(wall)
	D.root.add_child(_node)
	_glow = OmniLight3D.new()
	_glow.light_color = Color("cfd6ff")
	_glow.omni_range = R * 1.6
	_glow.light_energy = 0.0
	_glow.shadow_enabled = false
	D.root.add_child(_glow)
	_pose()
	var n: int = D.rng.randi_range(3, 5)
	var a0: float = D.rng.randf() * TAU
	for i in n:
		var a: float = a0 + TAU * i / n + D.rng.randf_range(-0.3, 0.3)
		var r: float = D.rng.randf_range(26.0, 78.0)
		var q := _c + Vector3(cos(a) * r, -D.rng.randf_range(20.0, 38.0), sin(a) * r)
		q.y = maxf(q.y, D.floor_at(q.x, q.z) + 9.0)
		_drops.append({"p": q, "n": _drop(q)})
	D.sfx("thunder", {"pos": _c, "vol": 0.6, "pitch": 0.8})
	return true


## The wall of the rain, from the cloud's foot down into the ground, slanting with the wind.
static func _curtain(deep: float, slant: Vector3) -> ArrayMesh:
	var v := PackedVector3Array()
	var nn := PackedVector3Array()
	var uv := PackedVector2Array()
	var ix := PackedInt32Array()
	for j in 7:
		var y := j / 6.0
		for i in 33:
			var a := TAU * i / 32.0
			var r := R * (0.86 + 0.05 * sin(a * 3.0) + 0.04 * y)
			v.append(Vector3(cos(a) * r, 26.0 - (deep + 26.0) * y, sin(a) * r) + slant * y)
			nn.append(Vector3(cos(a), 0, sin(a)))
			uv.append(Vector2(i / 32.0, y))
			if i < 32 and j < 6:
				var o := j * 33 + i
				ix.append_array([o, o + 1, o + 34, o, o + 34, o + 33])
	var m := []
	m.resize(Mesh.ARRAY_MAX)
	m[Mesh.ARRAY_VERTEX] = v
	m[Mesh.ARRAY_NORMAL] = nn
	m[Mesh.ARRAY_TEX_UV] = uv
	m[Mesh.ARRAY_INDEX] = ix
	var out := ArrayMesh.new()
	out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, m)
	return out


## Cloud, curtain and light at their place and as large as they are by now.
func _pose() -> void:
	var k := smoothstep(0.0, COMES, _t) * (1.0 - smoothstep(0.0, GOES, _end))
	var at := _c + Vector3(0, maxf(_end, 0.0) * 6.0, 0)
	var big := HIGH * lerpf(0.35, 1.0, k)
	_cloud.node.transform = Transform3D(Basis(Vector3.UP, atan2(-_drift.z, _drift.x)).scaled(Vector3(big, big * lerpf(0.4, 1.0, k), big)), at)
	_cloud.mat.set_shader_parameter("from", at)
	_cloud.mat.set_shader_parameter("flash", Vector4(_c.x + _spark.x, _c.y + _spark.y, _c.z + _spark.z, _flick * _flick))
	_node.global_position = at
	_wall.set_shader_parameter("k", k * k)
	_wall.set_shader_parameter("foot", at.y)
	_glow.global_position = _c + _spark
	_glow.light_energy = 9.0 * _flick * _flick


func _drop(q: Vector3) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = Props.mesh("storm_glass", func(k):
		k.bead(Vector3.ZERO, 0.34, 0.52, Color("e4f0ff"), 0)
		k.bead(Vector3(0, 0.44, 0), 0.10, 0.22, Color("bcd4ff"), 0))
	mi.material_override = Props.glow(Color("a9c4ff"), 1.5)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	D.root.add_child(mi)
	mi.global_position = q
	return mi


func tick(dt: float, p: Vector3) -> bool:
	_t += dt
	_c += _drift * dt
	var off := Vector2(p.x - _c.x, p.z - _c.z).length()
	_inside = off < R and p.y < _c.y + 30.0
	_was_in = _was_in or _inside
	_light(dt)
	_pose()
	_rain(off)
	for i in range(_drops.size() - 1, -1, -1):
		var d: Dictionary = _drops[i]
		d.p += _drift * dt
		d.n.global_position = d.p + Vector3(0, 0.5 * sin(_t * 1.3 + i * 2.0), 0)
		d.n.rotation.y = _t * 0.9 + i
		if d.n.global_position.distance_to(p) < NEAR:
			_take(d)
			_drops.remove_at(i)
	if _end >= 0.0:
		_end += dt
		if _end > GOES:
			leave()
			return true
		return false
	_strike(dt, p)
	if off > 760.0:
		leave()
		return true
	if _t > LASTS or (_was_in and off > R + 70.0):
		D.S.met("storm")
		part()
	return false


## It rains itself out, and its light goes up into the rest of the sky.
func part() -> void:
	if _end < 0.0:
		_end = 0.0
		_clear()
		D.sfx("thunder", {"pos": _c, "vol": 0.5, "pitch": 0.7})


## The feelers grow down for WARN seconds to where she is about to be; then it comes down the same way.
func _strike(dt: float, p: Vector3) -> void:
	var fx = G.sys("fx")
	if _fuse < 0.0:
		_next -= dt
		if _next <= 0.0 and _inside and fx:
			var P = G.sys("player")
			var v: Vector3 = P.vel
			var side := Vector3(v.z, 0, -v.x).normalized()
			_mark = p + v * (WARN * D.rng.randf_range(0.6, 1.05)) + side * D.rng.randf_range(-7.0, 7.0)
			_mark.y = p.y
			_fuse = 0.0
			_feel = 0.0
			_find_way()
			D.sfx("charge", {"pos": _mark, "vol": 0.9, "pitch": 1.6})
		return
	_fuse += dt
	_feel -= dt
	if _feel <= 0.0 and _fuse < WARN:
		_feel = 0.13
		var down: float = lerpf(0.3, 1.0, _fuse / WARN) * MARK
		for i in ceili(down):
			fx.bolt(_path[i], _path[i].lerp(_path[i + 1], minf(down - i, 1.0)), {"width": 0.09, "dur": 0.20, "branches": 1, "intensity": 1.7, "impact": false, "color": Color("a9b8ff")})
		# where it will come down the air crackles: a knot of light one can see and leave
		for i in 4:
			var to := Vector3(D.rng.randf_range(-1, 1), D.rng.randf_range(-1, 1), D.rng.randf_range(-1, 1)).normalized()
			fx.bolt(_mark + to * 0.4, _mark + to * (1.6 + 2.4 * _fuse), {"width": 0.10, "dur": 0.20, "branches": 1, "intensity": 2.4, "impact": false, "color": Color("c3ccff")})
		fx.flash(_mark, Color("b9c4ff"), 2.0 + 4.0 * _fuse, 0.20, 26.0)
		fx.burst("sparks", _mark, {"color": Color("cdd6ff"), "scale": 1.1})
	if _fuse >= WARN:
		_fuse = -1.0
		_next = D.rng.randf_range(EVERY.x, EVERY.y)
		for i in _path.size() - 1:
			fx.bolt(_path[i], _path[i + 1], {"width": 0.20, "dur": 0.36, "branches": 3, "intensity": 3.0, "color": Color("d9d8ff"), "impact": i == _path.size() - 2})
		fx.sky_flash(Color("dfe4ff"), 0.12)
		_flick = 1.0
		_spark = Vector3(_mark.x - _c.x, 26.0, _mark.z - _c.z)
		D.sfx("thunder", {"pos": _mark, "vol": 1.0})
		if Vector2(p.x - _mark.x, p.z - _mark.z).length() < HIT:
			G.sys("player").take_damage(HURT, {"element": "thunder", "source": "storm", "from": _path[0]})
			fx.shake(0.35, 0.4)


const MARK := 4                # after so many legs it is where she flies


## From the cloud to her height in four crooked legs, and down to the ground in two more.
func _find_way() -> void:
	_path.clear()
	var top := Vector3(_mark.x + D.rng.randf_range(-13, 13), _c.y + 8.0, _mark.z + D.rng.randf_range(-13, 13))
	var foot := Vector3(_mark.x + D.rng.randf_range(-6, 6), D.floor_at(_mark.x, _mark.z), _mark.z + D.rng.randf_range(-6, 6))
	for i in MARK:
		var q := top.lerp(_mark, float(i) / MARK)
		if i > 0:
			q += Vector3(D.rng.randf_range(-6, 6), D.rng.randf_range(-2, 2), D.rng.randf_range(-6, 6))
		_path.append(q)
	_path.append(_mark)
	_path.append(_mark.lerp(foot, 0.5) + Vector3(D.rng.randf_range(-6, 6), 0, D.rng.randf_range(-6, 6)))
	_path.append(foot)


func _light(dt: float) -> void:
	_flick = maxf(0.0, _flick - dt * 3.2)
	if _flick <= 0.0 and D.rng.randf() < dt * 0.6:
		_flick = D.rng.randf_range(0.4, 0.9)
		_spark = Vector3(D.rng.randf_range(-70, 70), D.rng.randf_range(24, 120), D.rng.randf_range(-70, 70))
	_heap_t -= dt
	if _heap_t <= 0.0:
		_heap_t = 0.5
		_cloud.tint()
		var W = G.sys("weather")
		if W and _end < 0.0:
			W.cell(UNDER, _c.x, _c.z, R * AROUND)


func _rain(off: float) -> void:
	var k := (1.0 - smoothstep(R * 0.7, R * 1.3, off)) * (1.0 - smoothstep(0.0, 5.0, _end))
	var au = G.sys("audio")
	if _loop == null and k > 0.05 and au:
		_loop = au.loop("rain_loop", {"vol": 0.0, "smooth": 3.0})
	if _loop != null:
		_loop.set_vol(0.9 * k)
		if k < 0.02:
			_loop.stop(0.6)
			_loop = null


## In its middle the air goes up; round the edge it is thrown about.
func push(p: Vector3) -> Vector3:
	var off := Vector2(p.x - _c.x, p.z - _c.z).length()
	if off > R or _end >= 0.0:
		return Vector3.ZERO
	var k := 1.0 - off / R
	var s := Vector3(p.z - _c.z, 0, _c.x - p.x) / maxf(off, 1.0)
	return s * (3.0 * smoothstep(0.0, 0.25, k) * sin(_t * 1.1)) + Vector3(0, LIFT * smoothstep(0.35, 0.9, k), 0)


## The weather of the land comes back.
func _clear() -> void:
	var W = G.sys("weather")
	if W:
		W.cell(null)


func _take(d: Dictionary) -> void:
	got += 1
	var fx = G.sys("fx")
	if fx:
		fx.burst("shatter_ice", d.p, {"scale": 0.8, "color": Color("cfe0ff")})
	D.sfx("crystal_chime", {"vol": 0.8, "pitch": 0.9 + 0.1 * got})
	D.pay(WORTH, d.p)
	if got == 1:
		D.say("winds.storm.glass")
	d.n.queue_free()


func leave() -> void:
	if _end < 0.0:
		_clear()
	for n in [_node, _glow, _cloud.node]:
		if is_instance_valid(n):
			n.queue_free()
	for d in _drops:
		d.n.queue_free()
	_drops.clear()
	if _loop != null:
		_loop.stop(0.6)
		_loop = null
