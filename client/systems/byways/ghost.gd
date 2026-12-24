extends "res://systems/byways/beast.gd"
## ghost — a dog nobody can see: a beast whose body is hidden, whose feet leave prints as it moves and whose flanks part the grass.
## Ghost.make(look): "prints" (nothing but these), "wet" (rain runs down a dog), "bell" (a small brass bell hangs in the air), "seen" (an
## old yellow dog). Whoever moves it by hand only (follow.gd) needs no tick: trace(dt) reads where it has got to. It is lame behind on the
## left: that print is fainter.

const N := 56
const STEP := 0.36
const PRINT := """shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;
uniform float now = 0.0;
varying float age;
varying float faint;
void vertex() { age = now - INSTANCE_CUSTOM.x; faint = INSTANCE_CUSTOM.y; }
void fragment() {
	float k = smoothstep(0.0, 0.12, age) * (1.0 - smoothstep(16.0, 26.0, age));
	float fresh = 1.0 - smoothstep(0.5, 4.5, age);
	ALBEDO = mix(COLOR.rgb, vec3(0.98, 0.97, 0.86), 0.62 * fresh);
	ALPHA = k * faint * COLOR.a;
}"""
const WET := """shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back;
uniform float k = 1.0;
varying vec3 p;
void vertex() { p = VERTEX; }
void fragment() {
	float rim = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 1.7);
	float run = smoothstep(0.72, 1.0, sin(p.x * 46.0 + sin(p.z * 31.0) * 2.0) * sin(p.y * 13.0 + TIME * 5.0 + p.z * 9.0));
	ALBEDO = mix(vec3(0.50, 0.66, 0.76), vec3(0.94, 0.98, 1.0), clamp(rim + run, 0.0, 1.0));
	EMISSION = vec3(0.30, 0.38, 0.44) * (rim * 0.55 + run * 0.35);
	ROUGHNESS = 0.08;
	SPECULAR = 0.9;
	ALPHA = clamp(0.12 + rim * 0.80 + run * 0.55, 0.0, 1.0) * k;
}"""

static var _print: ArrayMesh
static var _shaders: Dictionary = {}

var pace := 1.0
var _mm: MultiMesh
var _mat: ShaderMaterial
var _i := 0
var _last := Vector3.INF
var _foot := 0
var _clock := 0.0
var _bell: Node3D
var _tink := 0.0


static func make(look: String) -> Node3D:
	var b = load("res://systems/byways/ghost.gd").new()
	b._body("dog")
	b._dress(look)
	return b


static func _shader(key: String, code: String) -> Shader:
	if not _shaders.has(key):
		var s := Shader.new()
		s.code = code
		_shaders[key] = s
	return _shaders[key]


func _dress(look: String) -> void:
	pace = 0.62 if look == "seen" else 1.0
	for m in body.find_children("*", "MeshInstance3D", true, false):
		if look == "seen":
			continue
		if look == "wet":
			var w := ShaderMaterial.new()
			w.shader = _shader("wet", WET)
			m.material_override = w
			m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		else:
			m.visible = false
	var mi := MultiMeshInstance3D.new()
	mi.name = "Prints"
	_mm = MultiMesh.new()
	_mm.transform_format = MultiMesh.TRANSFORM_3D
	_mm.use_custom_data = true
	_mm.mesh = _paw()
	_mm.instance_count = N
	for i in N:
		_mm.set_instance_transform(i, Transform3D(Basis().scaled(Vector3.ONE * 0.001), Vector3.ZERO))
		_mm.set_instance_custom_data(i, Color(-99.0, 0.0, 0.0))
	mi.multimesh = _mm
	mi.top_level = true
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.custom_aabb = AABB(Vector3.ONE * -9000.0, Vector3.ONE * 18000.0)
	mi.visibility_range_end = 0.0
	_mat = ShaderMaterial.new()
	_mat.shader = _shader("print", PRINT)
	mi.material_override = _mat
	add_child(mi)
	if look == "bell":
		_bell = load("res://systems/byways/props.gd").make("dog_bell")
		add_child(_bell)
		_bell.position = Vector3(0, 0.50, 0.34)


## A paw: a pad and four toes, flat, 13 cm long.
static func _paw() -> ArrayMesh:
	if _print:
		return _print
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var disc := func(c: Vector2, a: float, b: float, turn: float):
		var n := 10
		for i in n:
			for q in [Vector2.ZERO, Vector2(cos(TAU * i / n) * a, sin(TAU * i / n) * b), Vector2(cos(TAU * (i + 1) / n) * a, sin(TAU * (i + 1) / n) * b)]:
				var v: Vector2 = q.rotated(turn) + c
				st.set_color(Color(0.20, 0.15, 0.10, 0.92 if q == Vector2.ZERO else 0.62))
				st.add_vertex(Vector3(v.x, 0.0, v.y))
	disc.call(Vector2(0, -0.022), 0.047, 0.036, 0.0)
	for t in [[-0.050, 0.030, 0.5], [-0.019, 0.055, 0.15], [0.019, 0.055, -0.15], [0.050, 0.030, -0.5]]:
		disc.call(Vector2(t[0], t[1]), 0.016, 0.022, t[2])
	_print = st.commit()
	return _print


func mouth() -> Vector3:
	return global_position + Vector3(sin(yaw) * 0.62, 0.52, cos(yaw) * 0.62)


func bark() -> void:
	var B = G.sys("byways")
	if B:
		B.sfx("growl", {"pos": global_position, "vol": 0.28, "pitch": 1.9})


## Prints for the way it has come since the last look.
func trace(dt: float) -> void:
	_clock += dt
	_mat.set_shader_parameter("now", _clock)
	var p := global_position
	if _last == Vector3.INF or p.distance_to(_last) > 6.0:
		_last = p
	var gap := Vector2(p.x - _last.x, p.z - _last.z)
	if gap.length() >= STEP:
		var a := atan2(gap.x, gap.y)
		var side := 1.0 if _foot % 2 else -1.0
		var W = G.sys("world")
		var q := p + Vector3(cos(a), 0, -sin(a)) * 0.095 * side
		q.y = W.height_at(q.x, q.z)
		var up: Vector3 = Vector3(W.height_at(q.x - 0.4, q.z) - W.height_at(q.x + 0.4, q.z), 0.8, W.height_at(q.x, q.z - 0.4) - W.height_at(q.x, q.z + 0.4)).normalized()
		var fwd := Vector3(sin(a), 0, cos(a)).slide(up).normalized()
		_mm.set_instance_transform(_i, Transform3D(Basis(up.cross(fwd), up, fwd).scaled(Vector3.ONE * 1.5), q + up * 0.045))
		_mm.set_instance_custom_data(_i, Color(_clock, 0.42 if _foot % 4 == 2 else 1.0, 0.0))
		_i = (_i + 1) % N
		_foot += 1
		_last = p
		var wake = G.sys("wake")
		if wake:
			wake.gust(p, 1.15, 0.8, Vector3(gap.x, 0.0, gap.y))
		var B = G.sys("byways")
		if B and _foot % 2 == 0:
			B.sfx("step_grass", {"pos": q, "vol": 0.22, "pitch": 1.5})
	if _bell:
		_bell.rotation.x = 0.35 * sin(_clock * 11.0) * clampf(speed / 3.0, 0.05, 1.0)
		_tink -= dt * clampf(speed, 0.0, 6.0)
		if _tink <= 0.0:
			_tink = 2.6
			var B = G.sys("byways")
			if B and speed > 0.4:
				B.sfx("bell_small", {"pos": global_position, "vol": 0.16, "pitch": 2.1})
