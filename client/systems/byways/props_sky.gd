extends "res://systems/byways/props_town.gd"
## props_sky — what happens for one instant and is worth a drawing (objective `moment`): the birds of the old tree going
## up at once, a rainbow standing in the spray, a koi over the night lake. act_<name>() builds it,
## set_act(n, name, k, t) plays it: k < 0 nothing yet, 0-1 the instant itself.

const BIRDS := """shader_type spatial;
render_mode cull_disabled, shadows_disabled;
uniform float k = 0.0;
varying vec3 tone;
float h(float n) { return fract(sin(n * 91.17) * 4375.5); }
void vertex() {
	float id = float(INSTANCE_ID);
	float a = h(id) * 6.283;
	float late = h(id + 1.0) * 0.16;
	float t = max(0.0, k - late);
	vec3 from = vec3(sin(a) * (2.0 + 6.0 * h(id + 2.0)), -2.0 + 6.0 * h(id + 3.0), cos(a) * (2.0 + 6.0 * h(id + 2.0)));
	vec3 way = normalize(vec3(sin(a) + 0.9, 0.75 + 0.5 * h(id + 4.0), cos(a) * 0.8));
	vec3 c = from + way * t * (26.0 + 18.0 * h(id + 5.0)) + vec3(sin(t * 5.0 + id), 0.0, cos(t * 4.0 + id)) * 1.3;
	float yaw = atan(way.x, way.z);
	vec3 p = VERTEX * (0.85 + 0.5 * h(id + 6.0));
	p.y += abs(p.x) * 1.05 * sin(TIME * (15.0 + 5.0 * h(id + 7.0)) + id * 2.0);
	p *= smoothstep(0.0, 0.05, t) ;
	VERTEX = c + vec3(p.x * cos(yaw) + p.z * sin(yaw), p.y, -p.x * sin(yaw) + p.z * cos(yaw));
	tone = mix(vec3(0.20, 0.17, 0.24), vec3(0.93, 0.88, 0.86), COLOR.r);
}
void fragment() {
	ALBEDO = tone;
	ROUGHNESS = 1.0;
	EMISSION = tone * 0.12;
}"""

const ARC := """shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled, blend_add, fog_disabled;
uniform float k = 0.0;
vec3 hue(float x) {
	vec3 a = vec3(0.98, 0.26, 0.24), b = vec3(1.0, 0.72, 0.22), c = vec3(0.42, 0.86, 0.36), d = vec3(0.25, 0.62, 0.98), e = vec3(0.55, 0.36, 0.92);
	return x < 0.25 ? mix(a, b, x * 4.0) : x < 0.5 ? mix(b, c, x * 4.0 - 1.0) : x < 0.75 ? mix(c, d, x * 4.0 - 2.0) : mix(d, e, x * 4.0 - 3.0);
}
void fragment() {
	float band = smoothstep(0.0, 0.16, UV.y) * smoothstep(1.0, 0.84, UV.y);
	float foot = smoothstep(0.0, 0.16, UV.x) * smoothstep(1.0, 0.84, UV.x);
	ALBEDO = hue(UV.y);
	ALPHA = band * foot * k * 0.62;
}"""

const KOI := Color("ffe9b8")


static func act_birds() -> Node3D:
	var mi := MultiMeshInstance3D.new()
	mi.name = "Act"
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var put := func(p: Vector3, c: float):
		st.set_color(Color(c, 0, 0))
		st.set_normal(U)
		st.add_vertex(p)
	for s in [-1.0, 1.0]:
		for q in [[Vector3(0, 0.02, 0.10), 0.1], [Vector3(s * 0.34, 0.03, -0.02), 0.0], [Vector3(0, 0.02, -0.10), 0.2],
				[Vector3(s * 0.34, 0.03, -0.02), 0.0], [Vector3(s * 0.62, 0.0, -0.16), 0.0], [Vector3(s * 0.20, 0.02, -0.12), 0.5],
				[Vector3(0, 0.05, 0.26), 0.0], [Vector3(s * 0.055, 0.0, 0.0), 0.6], [Vector3(0, 0.02, -0.30), 0.9]]:
			put.call(q[0], q[1])
	mm.mesh = st.commit()
	mm.instance_count = 46 if str(G.quality.get("name", "high")) in ["high", "med"] else 28
	for i in mm.instance_count:
		mm.set_instance_transform(i, Transform3D.IDENTITY)
	mi.multimesh = mm
	mi.material_override = _shade(BIRDS)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.custom_aabb = AABB(Vector3(-50, -12, -50), Vector3(100, 80, 100))
	return mi


## A half ring, 24 m from foot to foot, standing across her view.
static func act_arc() -> Node3D:
	var mi := MeshInstance3D.new()
	mi.name = "Act"
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := 48
	var at := func(i: int, j: int):
		var a := PI * i / n
		var r := 12.0 - 1.9 * j
		st.set_uv(Vector2(float(i) / n, j))
		st.add_vertex(Vector3(cos(a) * r, sin(a) * r, 0))
	for i in n:
		for q in [[i, 0], [i + 1, 0], [i + 1, 1], [i, 0], [i + 1, 1], [i, 1]]:
			at.call(q[0], q[1])
	mi.mesh = st.commit()
	mi.material_override = _shade(ARC)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi


## The koi: a body of pale gold, fins like veils.
static func act_leap() -> Node3D:
	var n := Node3D.new()
	n.name = "Act"
	var fish := node("star_koi", func(k):
		var c := func(y: float, z: float) -> Vector3: return Vector3(0, y, z)
		loft(k, [
			[c.call(0.0, -0.86), 0.02, 0.05, KOI, KOI],
			[c.call(0.0, -0.70), 0.05, 0.11, KOI, KOI.lightened(0.3)],
			[c.call(0.0, -0.40), 0.12, 0.20, Color("ffb878"), KOI.lightened(0.4)],
			[c.call(0.0, -0.05), 0.19, 0.27, KOI, KOI.lightened(0.5)],
			[c.call(0.0, 0.28), 0.20, 0.26, Color("ffa66a"), KOI.lightened(0.5)],
			[c.call(-0.01, 0.56), 0.16, 0.20, KOI, KOI.lightened(0.5)],
			[c.call(-0.02, 0.74), 0.09, 0.11, KOI, KOI.lightened(0.4)],
			[c.call(-0.03, 0.82), 0.02, 0.03, KOI, KOI]], 14)
		for s in [-1.0, 1.0]:
			for i in 4:
				k.face(Vector3(s * 0.15, -0.06, 0.40), Vector3(s * 0.15, -0.10, 0.20), Vector3(s * (0.30 + 0.09 * i), -0.30 - 0.05 * i, -0.06 - 0.12 * i), Vector3(s * (0.36 + 0.09 * i), -0.20 - 0.05 * i, 0.10 - 0.12 * i), KOI.lightened(0.2), k.SILK, 0.0, 0.10)
			k.bead(Vector3(s * 0.11, 0.05, 0.64), 0.022, 0.022, Color("241c33"), k.BRASS)
			for i in 5:
				var a: float = s * (0.25 + 0.20 * i)
				k.face(Vector3(0, 0.02 * i, -0.80), Vector3(0, -0.02 * i, -0.80), Vector3(0.05 * s, sin(a) * 0.62 - 0.05, -0.90 - cos(a) * 0.58), Vector3(-0.04 * s, sin(a) * 0.62 + 0.05, -0.90 - cos(a) * 0.58), KOI.lightened(0.15), k.SILK, 0.0, 0.10)
		for i in 7:
			k.face(Vector3(0, 0.24, 0.30 - 0.10 * i), Vector3(0, 0.24, 0.21 - 0.10 * i), Vector3(0.02, 0.44 - 0.02 * i, 0.10 - 0.11 * i), Vector3(-0.02, 0.45 - 0.02 * i, 0.20 - 0.11 * i), KOI.lightened(0.2), k.SILK, 0.0, 0.06), 200.0, false)
	fish.name = "Fish"
	n.add_child(fish)
	fish.material_override = lit(Color("#ffcf86"), 0.75)
	return n


## A skin in its own vertex colours that shines a little by itself.
static func lit(col: Color, k: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.roughness = 0.6
	m.emission_enabled = true
	m.emission = col
	m.emission_energy_multiplier = k
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m


static func _shade(code: String) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	var sh := Shader.new()
	sh.code = code
	m.shader = sh
	return m


static func set_act(n: Node3D, name: String, k: float, t: float) -> void:
	n.visible = k > -0.4
	match name:
		"birds":
			(n as MultiMeshInstance3D).material_override.set_shader_parameter("k", clampf(k, 0.0, 1.6))
		"arc":
			# it comes out of the spray, is there, and goes
			(n as MeshInstance3D).material_override.set_shader_parameter("k", smoothstep(-0.4, 0.4, k) * (1.0 - smoothstep(0.7, 1.2, k)))
		"leap":
			var fish: Node3D = n.get_node("Fish")
			var x := clampf(k, -0.4, 1.4)
			n.visible = x > -0.05 and x < 1.05
			fish.position = Vector3(-3.4 + 6.8 * x, 13.0 * x * (1.0 - x) - 0.6, 0.0)
			fish.rotation = Vector3(0, 0, 0)
			fish.basis = Basis.looking_at(-Vector3(6.8, 13.0 * (1.0 - 2.0 * x), 0.0).normalized(), U) * Basis(Vector3.BACK, 0.4 * sin(t * 9.0))


# ---- the pictures made of them ---------------------------------------------------------------------------------------

static var _canvas: Dictionary = {}


## A picture of data/byways/pictures.json as a texture; `corner`: "plain" (bare paper) | "figure" (somebody waits there).
static func picture(name: String, corner: String) -> Texture2D:
	var key := name + corner
	if not _canvas.has(key):
		var all: Dictionary = G.data("byways/pictures")
		var im := Image.new()
		im.load_svg_from_string(str(all[name]).replace("{corner}", str(all.corner[name][corner])), 1.6)
		im.generate_mipmaps()
		_canvas[key] = ImageTexture.create_from_image(im)
	return _canvas[key]


## An easel on three legs with one of the pictures in a frame: o = {n: "birds" | "arc" | "leap", c: "plain" | "figure"}.
static func hung_picture(o: Dictionary) -> Node3D:
	var n := Node3D.new()
	var lean := Basis(R, -0.17)
	n.add_child(node("picture_easel", func(k):
		for s in [-1.0, 1.0]:
			k.beam(Vector3(0.50 * s, 0, 0.16), Vector3(0.13 * s, 2.02, -0.17), 0.042, BEAM, WOOD)
			k.bead(Vector3(0.50 * s, 0.015, 0.16), 0.035, 0.018, BEAM.darkened(0.3))
		k.beam(Vector3(0, 0, -0.78), Vector3(0, 1.90, -0.19), 0.038, BEAM.darkened(0.12), WOOD)
		k.beam(Vector3(-0.60, 0.80, 0.075), Vector3(0.60, 0.80, 0.075), 0.055, BEAM.darkened(0.06), WOOD)
		k.beam(Vector3(-0.20, 1.72, -0.115), Vector3(0.20, 1.72, -0.115), 0.040, BEAM.darkened(0.1), WOOD)
		var c := Vector3(0, 1.225, 0.035)
		for s in [-1.0, 1.0]:
			k.beam(c + lean * Vector3(0.525 * s, -0.42, 0), c + lean * Vector3(0.525 * s, 0.42, 0), 0.052, Color("7d5a3c"), WOOD)
			k.beam(c + lean * Vector3(-0.55, 0.40 * s, 0), c + lean * Vector3(0.55, 0.40 * s, 0), 0.052, Color("7d5a3c"), WOOD)
			k.beam(c + lean * Vector3(0.497 * s, -0.372, 0.022), c + lean * Vector3(0.497 * s, 0.372, 0.022), 0.012, k.GILT, k.BRASS)
			k.beam(c + lean * Vector3(-0.497, 0.372 * s, 0.022), c + lean * Vector3(0.497, 0.372 * s, 0.022), 0.012, k.GILT, k.BRASS)
			for v in [-1.0, 1.0]:
				k.block(c + lean * Vector3(0.525 * s, 0.40 * v, 0.004), Vector3(0.085, 0.085, 0.06), Color("8f6a48"), lean, WOOD)
		k.block(c + lean * Vector3(0, 0, -0.02), Vector3(1.0, 0.75, 0.016), Color("cbb894"), lean)
		k.cord(PackedVector3Array([c + lean * Vector3(-0.3, 0.42, -0.01), Vector3(0, 1.93, -0.12), c + lean * Vector3(0.3, 0.42, -0.01)]), 0.007, k.ROPE), 130.0))
	var mi := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(0.99, 0.742)
	mi.mesh = q
	var m := StandardMaterial3D.new()
	m.albedo_texture = picture(str(o.n), str(o.get("c", "plain")))
	m.roughness = 0.85
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	mi.material_override = m
	mi.transform = Transform3D(lean, Vector3(0, 1.225, 0.035) + lean * Vector3(0, 0, 0.008))
	mi.visibility_range_end = 130.0
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	n.add_child(mi)
	return n
