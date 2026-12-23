extends RefCounted
## The white spray torn off the water behind a skimming broom (web src/world/water/wake-spray.js; its recipe adapted
## from Petalwake, MIT, Jacob Miller): a rooster tail of fine beads fanned up and out to both sides (a V), small dense
## clumps where the sheets leave the water, spindrift wound up into the vortex pair, and a thin low veil of mist. Soft
## camera-facing sprites drawn out along their flight as the eye sees it (render/water_plume.gdshader), one instanced
## draw. Each kind's share of a particle's speed follows the brush's air trail (systems/water/air_trail.gd) for 2 s.
##
## API: setup(root, tier, layer) · spray(dt, tip, surface, dx, dz, vx, vz, k, turn) · step(dt, time, trail, cam) ·
## live · emitted

const CAPS := [400, 600, 720]    # web capacity by tier
const RATES := [0.6, 0.8, 1.0]
const STRIDE := 16               # floats per instance: TRANSFORM_3D (12) + custom data (4)

var cap := 720
var rate := 1.0
var live := 0
var emitted := 0
var mmi: MultiMeshInstance3D
var mat: ShaderMaterial
var _mm: MultiMesh
var _pos := PackedVector3Array()
var _vel := PackedVector3Array()
var _f := PackedFloat32Array()   # per particle, F_N floats: age, life, size, grow, alpha, grav, drag, wake, stretch, seed, floor
var _hint := PackedInt32Array()
var _air := PackedVector3Array()    # the air last sampled for each particle (half of them resample each frame)
var _frame := 0
var _buf := PackedFloat32Array()
var _credit := PackedFloat32Array()
var _next := 0
var _alive := 0
var _tip := Vector3.ZERO
var _dx := 0.0
var _dz := 0.0
var _cam0 := Vector3.ZERO
var _has_cam := false

const F_N := 11
const AGE := 0
const LIFE := 1
const SIZE := 2
const GROW := 3
const ALPHA := 4
const GRAV := 5
const DRAG := 6
const WAKE := 7
const STRETCH := 8
const SEED := 9
const FLOOR := 10


func setup(root: Node, tier: int, layer: int) -> void:
	tier = clampi(tier, 0, 2)
	cap = CAPS[tier]
	rate = RATES[tier]
	_pos.resize(cap)
	_vel.resize(cap)
	_f.resize(cap * F_N)
	_hint.resize(cap)
	_air.resize(cap)
	_buf.resize(cap * STRIDE)
	_credit.resize(4)
	var q := QuadMesh.new()
	q.size = Vector2(2.0, 2.0)   # corners at +-1: the sprite's own uv
	mat = ShaderMaterial.new()
	mat.shader = load("res://render/water_plume.gdshader")
	q.material = mat
	_mm = MultiMesh.new()
	_mm.transform_format = MultiMesh.TRANSFORM_3D
	_mm.use_custom_data = true
	_mm.mesh = q
	_mm.instance_count = cap
	_mm.visible_instance_count = 0
	mmi = MultiMeshInstance3D.new()
	mmi.name = "WaterPlume"
	mmi.multimesh = _mm
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mmi.layers = layer
	mmi.custom_aabb = AABB(Vector3(-1e5, -1e3, -1e5), Vector3(2e5, 2e3, 2e5))
	mmi.visible = false
	root.add_child(mmi)


func _count(kind: int, per_s: float, dt: float) -> int:
	var c := _credit[kind] + per_s * dt
	var n := floori(c)
	_credit[kind] = c - n
	return mini(n, cap >> 2)


## a point `lat` m to the outside of the bristles and `back` m behind them
func _at(lat: float, back: float) -> Vector3:
	return Vector3(_tip.x - _dz * lat - _dx * back, 0.0, _tip.z + _dx * lat - _dz * back)


func _emit(x: float, y: float, z: float, vx: float, vy: float, vz: float, surface: float, size: float, grow: float,
		alpha: float, life: float, grav: float, drag: float, stretch: float, wake: float) -> void:
	var i := _next
	_next = (_next + 1) % cap
	var o := i * F_N
	if _f[o + AGE] >= _f[o + LIFE]:
		_alive += 1
	_pos[i] = Vector3(x, y, z)
	_vel[i] = Vector3(vx, vy, vz)
	_f[o + AGE] = 0.0
	_f[o + LIFE] = life
	_f[o + SIZE] = size
	_f[o + GROW] = grow
	_f[o + ALPHA] = alpha
	_f[o + GRAV] = grav
	_f[o + DRAG] = drag
	_f[o + WAKE] = wake
	_f[o + STRETCH] = stretch
	_f[o + SEED] = randf()
	_f[o + FLOOR] = surface - 0.05
	_hint[i] = -1
	_air[i] = Vector3.ZERO
	emitted += 1


## Throw spray off the water at the bristles: k = how hard the brush skims (0..1+), turn > 0 loads the outside
## (-dz, dx); (vx, vz) her speed over the water.
func spray(dt: float, tip: Vector3, surface: float, dx: float, dz: float, vx: float, vz: float, k: float, turn: float) -> void:
	if k <= 0.01:
		return
	var r := rate * k
	var rx := -dz
	var rz := dx
	_tip = tip
	_dx = dx
	_dz = dz
	# rooster tail: two sheets of fine beads fanned up and out behind the bristles (a V), falling straight back
	for j in _count(0, 950.0 * r, dt):
		var side := 1.0 if randf() < 0.5 + 0.3 * turn else -1.0
		var outer := maxf(0.0, side * turn)
		var p := _at(side * randf_range(0.05, 0.45), randf_range(-0.2, 1.0))
		var along := randf_range(0.55, 0.9)
		var out := side * randf_range(2.0, 7.5) * (1.0 + 0.5 * outer)
		_emit(p.x, surface + randf_range(0.0, 0.12), p.z, vx * along + rx * out,
			randf_range(1.8, 5.5) * (0.6 + 0.4 * minf(1.0, k)) * (1.0 + 0.35 * outer), vz * along + rz * out,
			surface, 0.006 + 0.016 * pow(randf(), 2.2), 0.1, randf_range(0.75, 1.0), randf_range(0.45, 0.95), 15.0, 0.5, 0.05, 0.25)
	# scraps of the sheets right behind the brush, where they leave the water
	for j in _count(1, 280.0 * r, dt):
		var side := 1.0 if randf() < 0.5 + 0.3 * turn else -1.0
		var p := _at(side * randf_range(0.0, 0.35), randf_range(0.0, 0.8))
		var along := randf_range(0.6, 0.85)
		var out := side * randf_range(1.0, 4.2)
		_emit(p.x, surface + randf_range(0.0, 0.1), p.z, vx * along + rx * out, randf_range(1.2, 4.0), vz * along + rz * out,
			surface, randf_range(0.10, 0.28) * (0.5 + 0.5 * minf(1.0, k)), 0.7, randf_range(0.75, 1.0), randf_range(0.32, 0.60), 13.0, 0.8, 0.07, 0.13)
	# spindrift: the finest beads wound up into the two vortices
	for j in _count(2, 260.0 * r, dt):
		var lat := randf_range(-2.2, 2.2)
		var p := _at(lat, randf_range(-1.0, 2.5))
		var along := randf_range(0.35, 0.65)
		_emit(p.x, surface + randf_range(0.05, 0.4), p.z, vx * along + rx * lat * 0.8, randf_range(0.4, 2.4), vz * along + rz * lat * 0.8,
			surface, randf_range(0.004, 0.010), 0.1, randf_range(0.6, 0.9), randf_range(0.7, 1.5), 6.0, randf_range(10.0, 16.0), 0.06, 1.0)
	# a thin low veil of mist over the track
	for j in _count(3, 28.0 * r, dt):
		var lat := randf_range(-1.4, 1.4)
		var p := _at(lat, randf_range(0.5, 3.0))
		var along := randf_range(0.2, 0.4)
		_emit(p.x, surface + randf_range(0.05, 0.25), p.z, vx * along + rx * lat, randf_range(0.05, 0.4), vz * along + rz * lat,
			surface, randf_range(0.45, 0.8), randf_range(1.0, 1.8), randf_range(0.04, 0.08), randf_range(0.8, 1.5), 0.1, 1.6, 0.0, 0.2)


## Move every particle, write the live ones to the instance buffer. cam: the view camera's position (the sprites are
## drawn out along their speed relative to it).
func step(dt: float, time: float, trail, cam: Vector3) -> void:
	if dt > 0.0:
		var cv := (cam - _cam0) / dt if _has_cam and cam.distance_squared_to(_cam0) < 400.0 else Vector3.ZERO
		_cam0 = cam
		_has_cam = true
		mat.set_shader_parameter("cam_vel", cv)
	if _alive == 0:
		if live > 0:
			live = 0
			_mm.visible_instance_count = 0
			mmi.visible = false
		return
	var n := 0
	var use_air: bool = trail != null and trail.count > 0
	_frame += 1
	for i in cap:
		var o := i * F_N
		var life := _f[o + LIFE]
		if _f[o + AGE] >= life:
			continue
		var age := _f[o + AGE] + dt
		_f[o + AGE] = age
		if age >= life:
			_alive -= 1
			continue
		var e := 1.0 - exp(-_f[o + DRAG] * dt)
		var wk := _f[o + WAKE]
		var p := _pos[i]
		var v := _vel[i]
		if wk > 0.0 and use_air and age < 2.0:
			# the air at the particle, sampled every other frame for the spindrift and every sixth for the beads and mist,
			# which take a quarter of it or less at a 2 s pace (a new particle at once): the trail's sections are ~2 m
			# long and their air changes over tenths of a second
			var air: Vector3 = _air[i]
			if (i + _frame) % (2 if wk >= 0.5 else 6) == 0 or _hint[i] == -1:
				air = trail.sample(p, time, maxi(_hint[i], -1))
				_hint[i] = trail.hit if trail.hit >= 0 else -2   # -2: sampled, no section near
				_air[i] = air
			v.x += (air.x * wk - v.x) * e
			v.z += (air.z * wk - v.z) * e
			v.y += (air.y * wk - v.y) * e * 0.5
		else:
			v.x -= v.x * e
			v.z -= v.z * e
		v.y -= _f[o + GRAV] * dt
		p += v * dt
		_pos[i] = p
		_vel[i] = v
		if v.y < 0.0 and p.y < _f[o + FLOOR]:
			_f[o + AGE] = life
			_alive -= 1
			continue
		# instance: origin = position; the basis carries size, alpha and seed on its diagonal, the age and the water's
		# height beside them (render/water_plume.gdshader); custom = velocity, stretch (s)
		var b := n * STRIDE
		_buf[b] = _f[o + SIZE] * (1.0 + _f[o + GROW] * age / life)
		_buf[b + 1] = age / life
		_buf[b + 2] = _f[o + FLOOR] + 0.05
		_buf[b + 3] = p.x
		_buf[b + 4] = 0.0
		_buf[b + 5] = _f[o + ALPHA] * minf(1.0, age * 12.0) * (1.0 - smoothstep(life * 0.55, life, age))
		_buf[b + 6] = 0.0
		_buf[b + 7] = p.y
		_buf[b + 8] = 0.0
		_buf[b + 9] = 0.0
		_buf[b + 10] = _f[o + SEED]
		_buf[b + 11] = p.z
		_buf[b + 12] = v.x
		_buf[b + 13] = v.y
		_buf[b + 14] = v.z
		_buf[b + 15] = _f[o + STRETCH]
		n += 1
	live = n
	_mm.visible_instance_count = n
	mmi.visible = n > 0
	if n > 0:
		RenderingServer.multimesh_set_buffer(_mm.get_rid(), _buf)
