extends RefCounted
## signs — how one sees that the air goes up (docs/systems/winds.md): birds that circle in it, what the wind has picked up
## in a slow spiral, grass that leans in at its foot, a small cloud over it that grows with the sun. And what it does to
## her: the coat lifts, the wind in her ears opens, the lens leans back.
## Three draws for all columns in sight (birds, drift, lines) and one for the clouds; nothing is drawn when there is none.

const Meshes := preload("res://systems/life/small_meshes.gd")
const Kinds := preload("res://systems/life/small_kinds.gd")
const Farm := preload("res://systems/byways/props_farm.gd")
const COLUMN := preload("res://systems/winds/column.gdshader")

const MOST := 3                                  # columns with birds and drift
const CLOUDS := 6
const DRIFTS := {"seed": 0, "petal": 1, "heather": 1, "leaf": 2, "chaff": 3, "ash": 4, "dust": 4}
const TINTS := {"seed": "fffdf2", "petal": "ffd0dc", "heather": "c99ad0", "leaf": "e8a04a", "chaff": "f2d58a", "ash": "6b5f66", "dust": "f0dcc0"}
const EACH := {"mobile": 40, "low": 60, "med": 90, "high": 130, "ultra": 170}
const LINES := {"mobile": 3, "low": 4, "med": 6, "high": 7, "ultra": 8}
const FLOCK := {"mobile": 0.6, "low": 0.8}
const BIG := 1.5                                 # the birds are larger than life, or they are dots from the next hill

var S                                            # winds
var root := Node3D.new()
var flock                                        # small life's bird body
var _drift: MultiMeshInstance3D
var _lines: MultiMeshInstance3D
var _clouds: MultiMeshInstance3D
var _mats: Array[ShaderMaterial] = []
var _foot := PackedVector4Array()
var _body := PackedVector4Array()
var _tint := PackedVector4Array()
var _share := 1.0
var _t := 0.0
var _leaf_t := 0.0
var _coat_t := 0.0
var _cry_t := 3.0
var _open := 0.0                                 # s left of the wide look at the top
var _loop = null
var _rows := {}                                  # species -> [packed a, packed b, size, legs and neck, speed, hz, amp, g_amp, beak]


func _init(winds) -> void:
	S = winds
	root.name = "winds"
	var tier := str(G.quality.get("name", "high"))
	_share = float(FLOCK.get(tier, 1.0))
	_foot.resize(4)
	_body.resize(4)
	_tint.resize(4)
	flock = Meshes.Body.new("winds", Meshes.bird_mesh(false), MOST * 9, Meshes.material("bird"))
	root.add_child(flock.node)
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE
	_drift = _swarm("drift", quad, int(EACH.get(tier, 90)), false)
	_lines = _swarm("lines", _stroke(22), int(LINES.get(tier, 6)), true)
	for k in ["swallow", "crow", "gull", "eagle", "crane", "goose"]:
		_rows[k] = _species(k)


static func _species(k: String) -> Array:
	var d: Dictionary = Kinds.SPECIES[k]
	var a := Color(str(d.a))
	var b := Color(str(d.b))
	return [_pack(a), _pack(b), float(d.size), float(roundi(float(d.neck) * 4095.0) * 4096), float(d.speed), float(d.hz), float(d.amp), float(d.g_amp), float(d.beak)]


static func _pack(c: Color) -> float:
	return float(roundi(c.r * 255.0) + roundi(c.g * 255.0) * 256 + roundi(c.b * 255.0) * 65536)


func _swarm(what: String, mesh: Mesh, each: int, lines: bool) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = each * MOST
	for i in mm.instance_count:
		mm.set_instance_transform(i, Transform3D())
	var m := ShaderMaterial.new()
	m.shader = COLUMN
	m.set_shader_parameter("each", each)
	m.set_shader_parameter("lines", lines)
	_mats.append(m)
	var mi := MultiMeshInstance3D.new()
	mi.name = what
	mi.multimesh = mm
	mi.material_override = m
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


## A fair-weather cloud, 3.2 wide: a flat foot and three heads.
static func _heap() -> Array:
	var out := [[0.0, 0.16, 0.0, 0.72], [0.62, 0.06, 0.12, 0.56], [-0.66, 0.04, -0.06, 0.54], [0.22, 0.62, -0.06, 0.52], [-0.32, 0.48, 0.14, 0.45], [0.10, 0.98, 0.02, 0.34]]
	for i in 8:
		var a := TAU * i / 8.0 + 0.3
		out.append([sin(a) * (1.12 + 0.18 * sin(i * 2.4)), -0.10 + 0.05 * sin(i * 3.1), cos(a) * (0.70 + 0.1 * sin(i * 1.7)), 0.36 + 0.08 * sin(i * 4.3)])
	for i in 9:
		var a := 2.39996 * i
		var up := i / 8.0
		out.append([0.08 + sin(a) * lerpf(0.98, 0.28, up), lerpf(0.26, 1.06, up), cos(a) * lerpf(0.62, 0.22, up), 0.27 + 0.05 * sin(i * 2.2)])
	return out


func _make_clouds() -> void:
	var one: MeshInstance3D = Farm._cloud("winds_cumulus", _heap(), Color("ffffff"), Color("c3c4e4"), 4000.0)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = one.mesh
	mm.instance_count = CLOUDS
	mm.visible_instance_count = 0
	_clouds = MultiMeshInstance3D.new()
	_clouds.name = "clouds"
	_clouds.multimesh = mm
	_clouds.material_override = one.material_override
	_clouds.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_clouds.custom_aabb = _drift.custom_aabb
	root.add_child(_clouds)
	one.free()


# ---- each frame --------------------------------------------------------------------------------------------------------

func tick(dt: float) -> void:
	_t += dt
	var close: Array = S.close
	var on := not close.is_empty()
	_drift.visible = on
	_lines.visible = on
	_sky()
	flock.begin()
	if on:
		for i in MOST:
			var s = close[i] if i < close.size() else null
			if s == null:
				_body[i] = Vector4(10.0, 0.0, 0.0, 0.0)
				continue
			_foot[i] = Vector4(s.at.x, s.at.y, s.at.z, s.r)
			_body[i] = Vector4(s.h, s.power, float(DRIFTS.get(s.drift, 0)), float(i))
			var c := Color(str(TINTS.get(s.drift, "ffffff"))).srgb_to_linear()
			_tint[i] = Vector4(c.r, c.g, c.b, 1.0 if s.drift == "ash" else 0.0)
			_circle(s, i)
		for m in _mats:
			m.set_shader_parameter("foot", _foot)
			m.set_shader_parameter("body", _body)
			m.set_shader_parameter("tint", _tint)
		_grass(close[0], dt)
	flock.commit()
	_her(dt)


## The birds of one column: the same way round as the air, higher and higher, wings still; a stroke now and then.
func _circle(s, k: int) -> void:
	var q: Array = _rows.get(s.birds, _rows.eagle)
	var n := maxi(3, roundi(s.n * _share))
	var up := smoothstep(0.1, 0.5, s.power)
	var sway: float = _open * 2.2 if S.column == s else 0.0
	for i in n:
		var own := fposmod(sin(i * 12.9898 + k * 78.2 + s.at.x) * 43758.5453, 1.0)
		var way := fposmod(_t * 0.0075 + float(i) / n + own * 0.05, 1.0)
		var show := smoothstep(0.0, 0.05, way) * (1.0 - smoothstep(0.95, 1.0, way)) * up
		if show < 0.02:
			continue
		var rr: float = s.r * (0.42 + 0.42 * own) * (1.0 + 0.3 * smoothstep(0.85, 1.0, way)) + sway
		var a: float = own * TAU + _t * float(q[4]) * 0.82 / rr
		var beat := maxf(0.0, sin(_t * 0.43 + own * 40.0) - 0.86) * 7.0
		var b := Basis.from_euler(Vector3(-0.06, atan2(-sin(a), cos(a)), 0.30 + 5.0 / rr), EULER_ORDER_YXZ)
		var p := Vector3(s.at.x + cos(a) * rr, s.at.y + lerpf(16.0, s.h * 0.98, way) + 1.5 * sin(_t * 0.5 + own * 9.0), s.at.z + sin(a) * rr)
		flock.put(b * (float(q[2]) * BIG * show), p, Vector4(q[0], q[1], 0.0, q[3]), Vector4(_t * float(q[5]) * TAU + own * 9.0, lerpf(float(q[7]), float(q[6]), clampf(beat, 0.0, 1.0)), 0.0, q[8]))


## Over every warm place in sight a small cloud, larger with the sun.
func _sky() -> void:
	var n := 0
	for s in S.spots:
		if s.d < S.FAR and s.power > 0.08 and s.mark == "":
			if _clouds == null:
				_make_clouds()
			var big: float = (9.0 + 9.0 * s.power) * (0.85 + 0.3 * fposmod(s.at.x * 0.137, 1.0))
			var b := Basis(Vector3.UP, s.at.z * 0.37 + 0.02 * _t * 0.2).scaled(Vector3(big, big * 0.86, big))
			_clouds.multimesh.set_instance_transform(n, Transform3D(b, s.at + Vector3(4.0 * sin(_t * 0.03 + s.at.x), s.h + 22.0 + 1.5 * sin(_t * 0.11 + s.at.z), 4.0 * cos(_t * 0.027))))
			n += 1
			if n == CLOUDS:
				break
	if _clouds:
		_clouds.visible = n > 0
		_clouds.multimesh.visible_instance_count = n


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
	_cry_t -= dt
	if _cry_t <= 0.0 and S.column and S.column.birds == "eagle" and P and au:
		_cry_t = randf_range(7.0, 12.0)
		au.sfx("kite_cry", {"pos": P.visual_pos + Vector3(14.0 * sin(_t), 9.0, 14.0 * cos(_t)), "vol": 0.7})


## Out at the top: the view opens, the birds give way.
func crest(_s) -> void:
	_open = 1.0
	var au = G.sys("audio")
	if au:
		au.sfx("wind_chime", {"vol": 0.55, "pitch": 1.12})
		au.sfx("wind_chime", {"vol": 0.4, "pitch": 1.5, "delay": 0.28})
