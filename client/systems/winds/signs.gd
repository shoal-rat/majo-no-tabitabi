extends RefCounted
## signs — how one sees that the air goes up (docs/systems/winds.md): birds that circle in it, what the wind has picked up
## in a slow spiral, grass that leans in at its foot, a small cloud over it that grows with the sun. And what it does to
## her: the coat lifts, the wind in her ears opens, the lens leans back.
## Three draws for all columns in sight (birds, drift, lines), one for the clouds, one for the two birds that fly before her,
## one for the breaths of wind on a slope; nothing is drawn when there is none.

const Meshes := preload("res://systems/life/small_meshes.gd")
const Kinds := preload("res://systems/life/small_kinds.gd")
const Heap := preload("res://systems/winds/heap.gd")
const COLUMN := preload("res://systems/winds/column.gdshader")
const BREATH := preload("res://systems/winds/breath.gdshader")

const MOST := 3                                  # columns with birds and drift
const RING := 14                                 # birds a column at most
const CLOUDS := 6
const DRIFTS := {"seed": 0, "petal": 1, "heather": 1, "leaf": 2, "chaff": 3, "ash": 4, "dust": 4}
const TINTS := {"seed": "fffdf2", "petal": "ffd0dc", "heather": "c99ad0", "leaf": "e8a04a", "chaff": "f2d58a", "ash": "6b5f66", "dust": "f0dcc0"}
const EACH := {"mobile": 70, "low": 100, "med": 150, "high": 210, "ultra": 260}
const LINES := {"mobile": 6, "low": 8, "med": 12, "high": 16, "ultra": 18}
const FLOCK := {"mobile": 0.6, "low": 0.8}
const MATES := 2                                 # birds that come over and circle before her
const BIG := 1.5                                 # the birds are larger than life
const READ := 0.024                              # and never smaller than this share of their distance: no dots over the next hill
const HUGE := 6.0
const KETTLE := 46.0                             # m from the lowest of them to the highest
const OVER := 20.0                               # m the middle of them stays over her, as long as the air reaches
const NONE := Basis(Vector3.ZERO, Vector3.ZERO, Vector3.ZERO)
const BREATHS := 8                               # breaths of wind that run up a slope she flies along, or with a valley's wind
const BUNDLE := 12                               # three strokes and nine flecks each
const CALLS := {"eagle": ["kite_cry", 1.0], "gull": ["kite_cry", 1.45], "crane": ["goose_high", 1.3]}

var S                                            # winds
var root := Node3D.new()
var flock                                        # small life's bird body, for the kettles
var near                                         # the same with all its feathers: those that fly beside her
var _drift: MultiMeshInstance3D
var _lines: MultiMeshInstance3D
var _clouds: Heap
var _shapes: Array = []                          # three clouds to choose from
var _mats: Array[ShaderMaterial] = []
var _foot := PackedVector4Array()
var _body := PackedVector4Array()
var _tint := PackedVector4Array()
var _slots: Array = [null, null, null]           # which column each third of the copies and of the birds belongs to
var _turn := 0
var _share := 1.0
var _t := 0.0
var _leaf_t := 0.0
var _coat_t := 0.0
var _cry_t := 3.0
var _open := 0.0                                 # s left of the wide look at the top
var _eye := Vector3.ZERO
var _mates := PackedVector3Array()
var _mate_yaw := PackedFloat32Array()
var _mate_roll := PackedFloat32Array()
var _of = null                                   # the column they belong to
var _loop = null
var _rows := {}                                  # species -> [packed a, packed b, size, legs and neck, speed, hz, amp, g_amp, beak]


var _breath: MultiMeshInstance3D
var _breath_mat: ShaderMaterial
var _from := PackedVector4Array()                # where each begins, and when
var _over := PackedVector4Array()                # what it goes over, and for how long
var _into := PackedVector4Array()                # where it ends
var _breath_t := 0.0                             # s to the next
var _breath_i := 0
var _breath_end := 0.0


func _init(winds) -> void:
	S = winds
	root.name = "winds"
	var tier := str(G.quality.get("name", "high"))
	_share = float(FLOCK.get(tier, 1.0))
	_foot.resize(MOST)
	_body.resize(MOST)
	_tint.resize(MOST)
	_mates.resize(MATES)
	_mate_yaw.resize(MATES)
	_mate_roll.resize(MATES)
	flock = Meshes.Body.new("winds", Meshes.bird_mesh(true), MOST * RING, Meshes.material("bird"))
	near = Meshes.Body.new("winds_near", Meshes.bird_mesh(false), 9 + MATES, Meshes.material("bird"))
	root.add_child(flock.node)
	root.add_child(near.node)
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE
	var strip := _stroke(22)
	_drift = _swarm("drift", quad, _column(int(EACH.get(tier, 90)), false))
	_lines = _swarm("lines", strip, _column(int(LINES.get(tier, 6)), true))
	_breath_mat = ShaderMaterial.new()
	_breath_mat.shader = BREATH
	_breath_mat.set_shader_parameter("breath_each", BUNDLE)
	_breath = _swarm("breath", strip, _breath_mat, BUNDLE * BREATHS)
	_from.resize(BREATHS)
	_over.resize(BREATHS)
	_into.resize(BREATHS)
	for k in ["swallow", "crow", "gull", "eagle", "crane", "goose"]:
		_rows[k] = _species(k)


static func _species(k: String) -> Array:
	var d: Dictionary = Kinds.SPECIES[k]
	var a := Color(str(d.a))
	var b := Color(str(d.b))
	# in the air a long neck is stretched out, not up
	return [_pack(a), _pack(b), float(d.size), float(roundi(float(d.neck) * 0.12 * 4095.0) * 4096), float(d.speed), float(d.hz), float(d.amp), float(d.g_amp), float(d.beak)]


static func _pack(c: Color) -> float:
	return float(roundi(c.r * 255.0) + roundi(c.g * 255.0) * 256 + roundi(c.b * 255.0) * 65536)


func _column(each: int, lines: bool) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = COLUMN
	m.set_shader_parameter("each", each)
	m.set_shader_parameter("lines", lines)
	_mats.append(m)
	return m


## n copies of a mesh whose shader works out where each of them is.
func _swarm(what: String, mesh: Mesh, mat: ShaderMaterial, n := 0) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = n if n > 0 else int(mat.get_shader_parameter("each")) * MOST
	for i in mm.instance_count:
		mm.set_instance_transform(i, Transform3D())
	var mi := MultiMeshInstance3D.new()
	mi.name = what
	mi.multimesh = mm
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.custom_aabb = AABB(Vector3(-4000, -100, -4000), Vector3(8000, 1600, 8000))
	mi.visible = false
	root.add_child(mi)
	return mi


## A strip along UV.x.
static func _stroke(n: int) -> ArrayMesh:
	var v := PackedVector3Array()
	var uv := PackedVector2Array()
	var ix := PackedInt32Array()
	for i in n + 1:
		for s in 2:
			v.append(Vector3(float(i) / n, s, 0))
			uv.append(Vector2(float(i) / n, s))
		if i < n:
			var o := i * 2
			ix.append_array([o, o + 1, o + 3, o, o + 3, o + 2])
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = v
	a[Mesh.ARRAY_TEX_UV] = uv
	a[Mesh.ARRAY_INDEX] = ix
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
	return m


# ---- each frame --------------------------------------------------------------------------------------------------------

func tick(dt: float) -> void:
	_t += dt
	_turn += 1
	var up = S.sky.now
	var cam = G.sys("camera")
	if cam and cam.cam:
		_eye = cam.cam.global_position
	near.begin()
	flock.n = 0
	if not S.close.is_empty():
		for i in MOST:
			var s = _slots[i]
			if s == null:
				continue
			# two hills away twenty times a second is enough
			var every := 1 if s.d < 140.0 else 3
			if (_turn + i) % every == 0:
				_circle(s, i, dt * every)
		_grass(S.close[0], dt)
		_cry(S.close[0], dt)
		flock.n = flock.cap
	flock.commit()
	if up and up.has_method("birds"):
		up.birds(near, _rows, _t)
	near.commit()
	_breaths(dt)
	_her(dt)


## Which columns are in sight; asked twice a second (winds.gd _survey). Each keeps its own third of the copies and its birds
## for as long as it is one of them.
func columns() -> void:
	for i in MOST:
		if _slots[i] != null and not S.close.has(_slots[i]):
			_slots[i] = null
			_body[i] = Vector4(10.0, 0.0, 0.0, 0.0)
			flock.n = i * RING
			_away(RING)
	for s in S.close:
		var i := _slots.find(s)
		if i < 0:
			i = _slots.find(null)
			_slots[i] = s
			var c := Color(str(TINTS.get(s.drift, "ffffff"))).srgb_to_linear()
			_foot[i] = Vector4(s.at.x, s.at.y, s.at.z, s.r)
			_tint[i] = Vector4(c.r, c.g, c.b, 1.0 if s.drift == "ash" else 0.0)
			_circle(s, i, 0.0)
		_body[i] = Vector4(s.h, s.power, float(DRIFTS.get(s.drift, 0)), float(i))
	_drift.visible = not S.close.is_empty()
	_lines.visible = _drift.visible
	if _drift.visible:
		for m in _mats:
			m.set_shader_parameter("foot", _foot)
			m.set_shader_parameter("body", _body)
			m.set_shader_parameter("tint", _tint)


## The next n birds of the flock are not there.
func _away(n: int) -> void:
	for i in n:
		flock.put(NONE, _eye, Vector4.ZERO, Vector4.ZERO)


## The birds of one column: the same way round as the air, wings still; a stroke now and then. When she is carried round
## herself, two of them come over and fly before her.
func _circle(s, k: int, dt: float) -> void:
	flock.n = k * RING
	var q: Array = _rows.get(s.birds, _rows.eagle)
	var n := mini(maxi(4, roundi(s.n * _share)), RING)
	var show := smoothstep(0.1, 0.5, s.power)
	if show < 0.02:
		_away(RING)
		return
	var mates: bool = S.column == s
	if mates and _of != s:
		_of = s
		for i in MATES:
			_mates[i] = Vector3.INF
	# they keep together, a little higher than she is: a ring of birds is what one sees from two hills away
	var want := clampf(_eye.y + OVER, s.at.y + 36.0, s.at.y + s.h * 0.86)
	if s.kettle <= 0.0:
		s.kettle = want
	s.kettle += clampf(want - s.kettle, -2.5 * dt, 3.4 * dt)
	var sway: float = _open * 2.2 if mates else 0.0
	var tint := Vector4(q[0], q[1], 0.0, q[3])
	var least: float = float(q[2]) * BIG
	var pace: float = _t * float(q[4]) * 0.82
	var flap: float = _t * float(q[5]) * TAU
	for i in n:
		var own := fposmod(sin(i * 12.9898 + k * 78.2 + s.at.x) * 43758.5453, 1.0)
		var rr: float = s.r * (0.46 + 0.42 * own) + sway
		var a: float = i * TAU / n + own * 0.7 + pace / rr
		var y: float = s.kettle + (fposmod(i * 0.618 + own * 0.1, 1.0) - 0.5) * KETTLE + 3.0 * sin(_t * 0.11 + own * 30.0)
		var ca := cos(a)
		var sa := sin(a)
		var p := Vector3(s.at.x + ca * rr, minf(y, s.at.y + s.h) + 1.5 * sin(_t * 0.5 + own * 9.0), s.at.z + sa * rr)
		if mates and i < MATES:
			flock.put(NONE, p, tint, tint)
			_mate(i, q, p, atan2(-sa, ca), show, dt)
			continue
		var beat := maxf(0.0, sin(_t * 0.43 + own * 40.0) - 0.86) * 7.0
		# so steep that one sees their wings
		var b := Basis.from_euler(Vector3(-0.06, atan2(-sa, ca), 0.52 + 5.0 / rr), EULER_ORDER_YXZ)
		flock.put(b * (clampf(p.distance_to(_eye) * READ, least, HUGE) * show), p, tint, Vector4(flap + own * 9.0, lerpf(float(q[7]), float(q[6]), clampf(beat, 0.0, 1.0)), 0.0, q[8]))
	_away(RING - n)


## One that has taken to her: ahead of her on her own circle, a little higher, looking back now and then by dropping behind.
func _mate(i: int, q: Array, own: Vector3, own_yaw: float, show: float, dt: float) -> void:
	var P = G.sys("player")
	var s = _of
	if not _mates[i].is_finite():
		_mates[i] = own
		_mate_yaw[i] = own_yaw
	var with_her: float = P.broom.carried if P else 0.0
	var to := own
	if with_her > 0.3:
		var hers: Vector3 = P.visual_pos
		var az := atan2(hers.z - s.at.z, hers.x - s.at.x)
		var sense := 1.0 if (hers.x - s.at.x) * P.vel.z > (hers.z - s.at.z) * P.vel.x else -1.0
		var rr: float = s.r * (0.52 + 0.16 * i)
		az += sense * (0.95 + 0.34 * i + 0.16 * sin(_t * 0.37 + i * 2.0))
		to = Vector3(s.at.x + cos(az) * rr, hers.y + 1.4 + 1.3 * i + 0.8 * sin(_t * 0.6 + i), s.at.z + sin(az) * rr)
	var was := _mates[i]
	_mates[i] = was.lerp(to, 1.0 - exp(-(2.4 if was.distance_to(to) < 30.0 else 0.9) * dt))
	var v := (_mates[i] - was) / maxf(dt, 0.001)
	var was_yaw := _mate_yaw[i]
	if Vector2(v.x, v.z).length() > 1.0:
		_mate_yaw[i] = lerp_angle(_mate_yaw[i], atan2(v.x, v.z), 1.0 - exp(-7.0 * dt))
	var turn := angle_difference(was_yaw, _mate_yaw[i]) / maxf(dt, 0.001)
	_mate_roll[i] = lerpf(_mate_roll[i], clampf(turn * -0.45, -0.6, 0.6), 1.0 - exp(-3.0 * dt))
	var beat := smoothstep(9.0, 16.0, v.length()) + maxf(0.0, sin(_t * 0.6 + i * 2.4) - 0.8) * 4.0
	var b := Basis.from_euler(Vector3(-0.06, _mate_yaw[i], _mate_roll[i]), EULER_ORDER_YXZ)
	near.put(b * (maxf(float(q[2]) * 1.25, 0.62) * show), _mates[i], Vector4(q[0], q[1], 0.0, q[3]), Vector4(_t * float(q[5]) * TAU + i * 1.7, lerpf(float(q[7]), float(q[6]), clampf(beat, 0.0, 1.0)), 0.0, q[8]))


## One hears them before one sees them.
func _cry(s, dt: float) -> void:
	_cry_t -= dt
	if _cry_t > 0.0 or s.d > 260.0 or not CALLS.has(s.birds):
		return
	_cry_t = randf_range(8.0, 15.0)
	var au = G.sys("audio")
	if au:
		var c: Array = CALLS[s.birds]
		au.sfx(c[0], {"pos": Vector3(s.at.x, clampf(_eye.y + 12.0, s.at.y + 20.0, s.at.y + s.h), s.at.z), "vol": 0.8, "pitch": c[1]})


## Over the nearest warm places a small cloud, larger with the sun; looked after twice a second (winds.gd _survey): wide are
## those near enough, nearest first.
func clouds(wide: Array) -> void:
	if _clouds == null:
		if S.calm:
			return
		_clouds = Heap.new(CLOUDS * 12)
		_clouds.node.name = "clouds"
		_clouds.mat.set_shader_parameter("grain", 0.014)
		root.add_child(_clouds.node)
		for i in 3:
			_shapes.append(Heap.fair(i))
	_clouds.tint()
	_clouds.begin()
	for i in mini(wide.size(), CLOUDS):
		var s = wide[i]
		var own := fposmod(s.at.x * 0.137, 1.0)
		var big: float = (12.0 + 16.0 * smoothstep(0.1, 1.0, s.power)) * (0.85 + 0.3 * own) * (1.0 - smoothstep(S.FAR * 0.8, S.FAR, s.d))
		_clouds.put(_shapes[int(own * 97.0) % 3], s.at + Vector3(0, s.h + 10.0, 0), Vector3(big, big * 0.92, big), s.at.z * 0.37)
	_clouds.commit()


## The grass at the foot leans in to where the air goes up: a breath here and there, round and round.
func _grass(s, dt: float) -> void:
	_leaf_t -= dt
	if _leaf_t > 0.0 or s.d > 95.0 or s.power < 0.3:
		return
	_leaf_t = 0.34
	var wake = G.sys("wake")
	var W = G.sys("world")
	if wake == null or W == null:
		return
	var a := _t * 1.9 + randf() * 1.2
	var out := Vector3(cos(a), 0, sin(a))
	var p: Vector3 = s.at + out * s.r * randf_range(0.35, 1.0)
	p.y = W.height_at(p.x, p.z) + 0.3
	wake.gust(p, 5.2, 0.62, -out * 2.0 + Vector3(-sin(a), 0, cos(a)) * 0.8)


## Where a slope turns the breeze up one sees it go: breaths of wind from below her, up over the edge. Along a brook they
## go with its valley, fewer and lower: up it by day, down to the sea at night. Each is worked out once, when it begins.
func _breaths(dt: float) -> void:
	_breath_t -= dt
	var up: bool = S.slope >= 0.9
	if _breath_t <= 0.0 and (up or S.flow.length_squared() > 0.8):
		_breath_t = 0.32 if up else 0.6
		_blow(up)
	_breath.visible = _t < _breath_end
	if _breath.visible:
		_breath_mat.set_shader_parameter("breath_now", _t)


func _blow(up: bool) -> void:
	var W = G.sys("world")
	var E = G.sys("elements")
	var P = G.sys("player")
	if W == null or E == null or P == null:
		return
	var b: Vector3 = E.breeze() if up else Vector3(S.flow.x, 0, S.flow.y)
	var way := Vector3(b.x, 0, b.z).normalized()
	var f := Vector3(P.vel.x, 0, P.vel.z).limit_length(1.0)
	var c: Vector3 = P.visual_pos + f * randf_range(14.0, 46.0) + Vector3(-f.z, 0, f.x) * randf_range(-14.0, 14.0)
	var g: float = W.height_at(c.x, c.z)
	var over := clampf(P.visual_pos.y - g + randf_range(-12.0, 0.0), 3.0, 26.0 if up else 14.0)
	var p := c - way * 21.0
	var q := c + way * 27.0
	p.y = W.height_at(p.x, p.z) + over * 0.6 + 1.5
	c.y = maxf(g, maxf(W.height_at(c.x - way.x * 8.0, c.z - way.z * 8.0), W.height_at(c.x + way.x * 8.0, c.z + way.z * 8.0))) + over
	q.y = maxf(W.height_at(q.x, q.z) + over, c.y) + (7.0 if up else 0.5)
	var life := randf_range(1.9, 2.5) if up else randf_range(2.8, 3.6)
	_breath_i = (_breath_i + 1) % BREATHS
	_from[_breath_i] = Vector4(p.x, p.y, p.z, _t)
	_over[_breath_i] = Vector4(c.x, c.y, c.z, life)
	_into[_breath_i] = Vector4(q.x, q.y, q.z, randf() * 9.0)
	_breath_end = maxf(_breath_end, _t + life)
	_breath_mat.set_shader_parameter("breath_from", _from)
	_breath_mat.set_shader_parameter("breath_over", _over)
	_breath_mat.set_shader_parameter("breath_into", _into)


# ---- on her ------------------------------------------------------------------------------------------------------------

func _her(dt: float) -> void:
	var deep: float = maxf(S.deep, clampf((S.lift - 1.0) / 6.0, 0.0, 0.6))
	_open = maxf(0.0, _open - dt / 4.5)
	var cam = G.sys("camera")
	if cam:
		cam.air = deep
		cam.air_open = smoothstep(0.0, 0.35, _open) * (0.4 + 0.6 * _open)
	var au = G.sys("audio")
	if _loop == null and deep > 0.05 and au:
		_loop = au.loop("wind_loop", {"vol": 0.0, "smooth": 3.0})
	if _loop != null:
		_loop.set_vol(0.62 * deep)
		if deep < 0.01:
			_loop.stop(0.6)
			_loop = null
	if deep < 0.12:
		return
	var P = G.sys("player")
	var fx = G.sys("fx")
	_coat_t -= dt
	if _coat_t <= 0.0 and P and fx:
		_coat_t = 0.5
		fx.gust(P.visual_pos - Vector3(0, 0.7, 0), Vector3(0.25 * sin(_t * 2.1), 1.0, 0.25 * cos(_t * 1.7)), 4.0 + 5.0 * deep, 1.0, 3.4)


## Out at the top: the view opens, the birds give way.
func crest(_s) -> void:
	_open = 1.0
	var au = G.sys("audio")
	if au:
		au.sfx("wind_chime", {"vol": 0.55, "pitch": 1.12})
		au.sfx("wind_chime", {"vol": 0.4, "pitch": 1.5, "delay": 0.28})
