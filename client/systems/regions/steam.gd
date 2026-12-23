extends RefCounted
## Plumes of steam (render/steam_puff.gdshader): one MultiMesh for as many as a place has. Main thread.


## high: metres a plume of size 1 climbs; wide: half its width at the foot and at the top (m); climb: of its height a
## second; lean: how far the wind carries it, of its height; body: how thick it stands.
static func material(high := 13.0, wide := Vector2(0.42, 2.9), climb := 0.115, lean := 0.55, body := 0.42) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load("res://render/steam_puff.gdshader")
	for p: Array in [["look_noise", load("res://render/tex/noise4.png")], ["high", high], ["wide", wide], ["climb", climb], ["lean", lean], ["body", body]]:
		m.set_shader_parameter(p[0], p[1])
	m.render_priority = 2
	return m


## feet: [where, size, puffs] each. Their colours are the MultiMesh's instance colours (white here).
static func plumes(feet: Array, mat: ShaderMaterial, seed: int) -> MultiMeshInstance3D:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = PackedVector3Array([Vector3(-1, -1, 0), Vector3(1, -1, 0), Vector3(1, 1, 0), Vector3(-1, 1, 0)])
	a[Mesh.ARRAY_TEX_UV] = PackedVector2Array([Vector2(0, 1), Vector2(1, 1), Vector2(1, 0), Vector2(0, 0)])
	a[Mesh.ARRAY_INDEX] = PackedInt32Array([0, 2, 1, 0, 3, 2])
	var quad := ArrayMesh.new()
	quad.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
	var n := 0
	for f: Array in feet:
		n += int(f[2])
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.use_custom_data = true
	mm.mesh = quad
	mm.instance_count = n
	var high := float(mat.get_shader_parameter("high"))
	var box := AABB(feet[0][0], Vector3.ZERO)
	var at := 0
	for f: Array in feet:
		var k: float = f[1]
		for q in int(f[2]):
			mm.set_instance_transform(at, Transform3D(Basis.from_scale(Vector3.ONE * k), f[0]))
			mm.set_instance_custom_data(at, Color((q + rng.randf() * 0.7) / float(f[2]), fmod(q * 0.381966, 1.0), rng.randf(), rng.randf()))
			mm.set_instance_color(at, Color.WHITE)
			at += 1
		box = box.expand(f[0] + Vector3(-0.9, -0.1, -0.9) * high * k).expand(f[0] + Vector3(0.9, 1.25, 0.9) * high * k)
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.custom_aabb = box
	return mi
