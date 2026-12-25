extends RefCounted
## heap — clouds of round lobes that one can fly up to (heap.gdshader), in the colours the sky gives its own clouds at that
## hour: the small ones over warm ground (signs.gd), the storm (crossings/storm.gd). One draw for all that belong together.
##   Heap.new(how many lobes at most) · begin() · put(lobes, at, size, turn) … · commit() · tint()
## A lobe is [x, y, z, radius] in a heap of its own size; y = 0 is the flat foot. A heap that moves or grows moves its node.

const CLOUD := preload("res://systems/winds/heap.gdshader")
const COLOURS := ["cloud_lit", "cloud_mid", "cloud_sh", "cloud_belly"]
const STEPS := {"mobile": 3, "low": 4}

static var _clear: Shader

var node := MultiMeshInstance3D.new()
var mat := ShaderMaterial.new()
var _buf := PackedFloat32Array()
var _n := 0


func _init(most: int) -> void:
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = quad
	mm.instance_count = most
	mm.visible_instance_count = 0
	_buf.resize(most * 16)
	mat.shader = _shader()
	if mat.shader != CLOUD:
		mat.render_priority = -100                       # under every other see-through thing
	mat.set_shader_parameter("steps", int(STEPS.get(str(G.quality.get("name", "high")), 6)))
	node.multimesh = mm
	node.material_override = mat
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.custom_aabb = AABB(Vector3(-4000, -200, -4000), Vector3(8000, 2400, 8000))
	node.visible = false
	var K = G.sys("sky")
	if K and K.clouds:
		mat.set_shader_parameter("cloud_billow", K.clouds.get_param("cloud_billow"))
	tint()


## Bounced light (ultra) has every solid surface drawn once more without a depth buffer, and Metal makes no pipeline there for a
## shader that writes its depth. What counts as see-through is left out: there the cloud does, as thick as ever.
static func _shader() -> Shader:
	if not G.quality.get("sdfgi", false):
		return CLOUD
	if _clear == null:
		_clear = Shader.new()
		_clear.code = CLOUD.code.replace("render_mode ", "render_mode depth_draw_always, ").replace("void fragment() {", "void fragment() {\n\tALPHA = 1.0;")
	return _clear


## The sky's colours of the moment.
func tint() -> void:
	var K = G.sys("sky")
	if K and K.sky_mat:
		for k: String in COLOURS:
			var c = K.sky_mat.get_shader_parameter(k)
			if c != null:
				mat.set_shader_parameter(k, c)


func begin() -> void:
	_n = 0


func put(lobes: Array, at: Vector3, size: Vector3, turn := 0.0) -> void:
	var c := cos(turn)
	var s := sin(turn)
	var top := 0.1
	for l: Array in lobes:
		top = maxf(top, float(l[1]) + float(l[3]))
	for l: Array in lobes:
		if (_n + 1) * 16 > _buf.size():
			return
		var o := _n * 16
		var x: float = l[0] * size.x
		var z: float = l[2] * size.z
		var r: float = l[3] * size.x
		_buf[o] = r; _buf[o + 5] = r; _buf[o + 10] = r
		_buf[o + 3] = at.x + x * c + z * s
		_buf[o + 7] = at.y + l[1] * size.y
		_buf[o + 11] = at.z + z * c - x * s
		var out := Vector3(l[0] * c + l[2] * s, (l[1] - top * 0.30) * 0.9, l[2] * c - l[0] * s)
		out = out / maxf(out.length(), 0.35)
		_buf[o + 12] = out.x; _buf[o + 13] = out.y; _buf[o + 14] = out.z
		_buf[o + 15] = clampf(l[1] / top, 0.0, 1.0)
		_n += 1


func commit() -> void:
	node.visible = _n > 0
	node.multimesh.visible_instance_count = _n
	if _n > 0:
		RenderingServer.multimesh_set_buffer(node.multimesh.get_rid(), _buf)


## A fair-weather cloud, 3 wide: a flat foot of broad lobes and a few heads on it.
static func fair(seed_ := 0) -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = 77 + seed_
	var out := [[0.0, 0.36, 0.0, 0.66], [0.62, 0.24, 0.10, 0.46], [-0.64, 0.22, -0.08, 0.44], [0.20, 0.80, -0.04, 0.48], [-0.24, 0.62, 0.12, 0.44], [0.08, 1.14, 0.02, 0.32]]
	for i in 6:
		var a := TAU * i / 6.0 + rng.randf_range(-0.25, 0.25)
		var r := rng.randf_range(0.26, 0.38)
		out.append([sin(a) * rng.randf_range(0.90, 1.20), r * 0.55, cos(a) * rng.randf_range(0.50, 0.74), r])
	return out


## A storm: a broad foot, a trunk that heaps itself up, and an anvil that leans with the wind (+x).
static func storm() -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = 4711
	var out := [[0.0, 0.44, 0.0, 0.80], [0.10, 1.02, 0.0, 0.68], [0.16, 1.56, 0.02, 0.58], [0.24, 2.04, 0.0, 0.48]]
	for ring in [[9, 0.86, 0.12, 0.44], [7, 0.62, 0.62, 0.42], [6, 0.50, 1.14, 0.38], [5, 0.40, 1.62, 0.34]]:
		for i in int(ring[0]):
			var a: float = TAU * i / ring[0] + ring[2] * 3.0 + rng.randf_range(-0.2, 0.2)
			var r: float = ring[3] * rng.randf_range(0.82, 1.18)
			var far: float = ring[1] * rng.randf_range(0.92, 1.08)
			out.append([sin(a) * far + ring[2] * 0.10, ring[2] + rng.randf_range(-0.05, 0.08) + (r * 0.42 if ring[2] < 0.2 else 0.0), cos(a) * far, r])
	for i in 9:                        # the anvil
		var a := TAU * i / 9.0
		var r := rng.randf_range(0.26, 0.34)
		out.append([0.36 + sin(a) * rng.randf_range(0.60, 0.82) * (1.25 if sin(a) > 0.0 else 0.72), 2.20 + rng.randf_range(-0.04, 0.08), cos(a) * rng.randf_range(0.42, 0.58), r])
	return out
