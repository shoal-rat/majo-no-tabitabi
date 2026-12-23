extends "res://systems/byways/marks/piece.gd"
## mist — the postman's morning: soft banks of mist standing in the wood round her, thin close by, a wall from ten steps on:
## {at, r = 200, hour: [from, to], n = 34, while? [quest, to] (while that quest is on it stands until then)}. The banks keep
## their places in the world; those she leaves behind come in again ahead of her, beyond what can be seen. Lit by the sky's
## own far-air colour. One draw.
## lid: instead of going with her the banks lie over one place, `lid` m over the sea level, within `spread` (30) m of `at`:
## a sea of cloud under a cliff.

const TILE := 76.0
const CODE := """shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, skip_vertex_transform, shadows_disabled, fog_disabled;
#include "res://render/colour_space.gdshaderinc"
global uniform vec3 mv_fog_col;
uniform float thick = 0.0;
varying vec2 v_uv;
varying float v_seed;
varying float v_fade;
float h(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float n(vec2 p) {
	vec2 i = floor(p), f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h(i), h(i + vec2(1, 0)), f.x), mix(h(i + vec2(0, 1)), h(i + vec2(1, 1)), f.x), f.y);
}
void vertex() {
	v_seed = INSTANCE_CUSTOM.y;
	v_uv = VERTEX.xy + 0.5;
	vec3 c = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	float t = TIME * 0.11 + v_seed * 6.28;
	c.x += sin(t) * 2.6;
	c.z += cos(t * 0.8) * 2.2;
	vec4 mv = VIEW_MATRIX * vec4(c, 1.0);
	float d = length(mv.xyz);
	mv.xy += VERTEX.xy * INSTANCE_CUSTOM.x * vec2(1.0, 0.46);
	v_fade = smoothstep(5.0, 15.0, d) * INSTANCE_CUSTOM.z;
	VERTEX = mv.xyz;
	NORMAL = vec3(0.0, 0.0, 1.0);
}
void fragment() {
	vec2 q = v_uv - 0.5;
	float r = length(q * vec2(1.0, 1.15)) * 2.0;
	vec2 p = v_uv * vec2(3.4, 2.0) + v_seed * 17.0 + vec2(TIME * 0.02, 0.0);
	float cloud = n(p) * 0.6 + n(p * 2.3) * 0.28 + n(p * 4.6) * 0.12;
	float a = smoothstep(1.0, 0.15, r + (0.5 - cloud) * 0.6);
	a *= smoothstep(0.0, 0.30, v_uv.y);
	vec3 lit = mix(mv_fog_col * 0.94, mix(mv_fog_col, vec3(1.0, 0.98, 0.95), 0.35), smoothstep(0.2, 0.9, v_uv.y + (cloud - 0.5) * 0.4));
	ALBEDO = mv_surface_out(lit);
	ALPHA = a * thick * v_fade * 0.62;
}"""

static var _shader: Shader
var _mm: MultiMesh
var _mat: ShaderMaterial
var _off := PackedVector2Array()
var _pos := PackedVector3Array()
var _next := 0
var thick := 0.0


func build() -> void:
	var tier := str(G.quality.get("name", "high"))
	var n := int(d.get("n", 34)) if tier == "high" else (24 if tier == "med" else 16)
	if _shader == null:
		_shader = Shader.new()
		_shader.code = CODE
	_mat = ShaderMaterial.new()
	_mat.shader = _shader
	_mm = MultiMesh.new()
	_mm.transform_format = MultiMesh.TRANSFORM_3D
	_mm.use_custom_data = true
	var q := QuadMesh.new()
	q.size = Vector2.ONE
	q.material = _mat
	_mm.mesh = q
	_mm.instance_count = n
	for i in n:
		if d.has("lid"):
			var r := float(d.get("spread", 30.0)) * sqrt((i + 0.5) / n)
			var p := Places.at(d.at) + Vector3(cos(i * 2.39996) * r, 0.0, sin(i * 2.39996) * r)
			_mm.set_instance_transform(i, Transform3D(Basis.IDENTITY, Vector3(p.x, float(d.lid) + 1.1 * fposmod(i * 0.618, 1.0), p.z)))
			_mm.set_instance_custom_data(i, Color(13.0 + 8.0 * fposmod(i * 0.37, 1.0), fposmod(i * 0.731, 1.0), 1.0, 0.0))
			continue
		_off.append(Vector2(fposmod(i * 0.7549 * TILE, TILE), fposmod(i * 0.5698 * TILE + i * 1.7, TILE)))
		_pos.append(Vector3.INF)
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = _mm
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.custom_aabb = AABB(Vector3(-3000, -100, -3000), Vector3(6000, 400, 6000))
	root.add_child(mi)
	_set_thick(0.0)


func _set_thick(k: float) -> void:
	thick = k
	_mat.set_shader_parameter("thick", k)
	root.visible = k > 0.01


func tick(dt: float) -> void:
	var P = G.sys("player")
	var W = G.sys("world")
	if P == null or W == null:
		return
	var h: float = B.hour()
	var a := float(d.hour[0])
	var b := float(d["while"][1]) if d.has("while") and B.runs.has(str(d["while"][0])) else float(d.hour[1])
	var on := smoothstep(a, a + 0.5, h) * (1.0 - smoothstep(b - 0.4, b, h))
	on *= 1.0 - smoothstep(float(d.get("r", 200.0)) * 0.75, float(d.get("r", 200.0)), Places.flat(P.pos, Places.at(d.at)))
	_set_thick(lerpf(thick, on, 1.0 - exp(-dt * 0.8)))
	if thick < 0.02 or d.has("lid"):
		return
	for step in 6:
		var i := _next
		_next = (_next + 1) % _off.size()
		var x: float = P.pos.x + wrapf(_off[i].x - P.pos.x, -TILE * 0.5, TILE * 0.5)
		var z: float = P.pos.z + wrapf(_off[i].y - P.pos.z, -TILE * 0.5, TILE * 0.5)
		if _pos[i] == Vector3.INF or absf(_pos[i].x - x) > 1.0 or absf(_pos[i].z - z) > 1.0:
			_pos[i] = Vector3(x, W.height_at(x, z) + 2.0 + 1.6 * fposmod(i * 0.618, 1.0), z)
			_mm.set_instance_transform(i, Transform3D(Basis.IDENTITY, _pos[i]))
		var gap := Vector2(x - P.pos.x, z - P.pos.z).length()
		_mm.set_instance_custom_data(i, Color(15.0 + 7.0 * fposmod(i * 0.37, 1.0), fposmod(i * 0.731, 1.0), 1.0 - smoothstep(TILE * 0.40, TILE * 0.5, gap), 0.0))
