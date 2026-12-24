extends MeshInstance3D
## The stars of a night that goes by in a few seconds: threads of light round the pole, as on a photograph that was left open
## for hours (render/star_threads.gdshader). The clouds pass in front of them. One draw, only while the hours run.

const STARS := 640
const STEPS := 15

var _sky


func _init() -> void:
	name = "star_threads"
	visible = false
	var rng := RandomNumberGenerator.new()
	rng.seed = 2207
	var p := PackedVector3Array()
	var uv := PackedVector2Array()
	var c := PackedColorArray()
	var tri := PackedInt32Array()
	var tones := [Color("fff0cf"), Color("bcd3ff"), Color("ffffff"), Color("ffd0a0")]
	for i in STARS:
		var off := lerpf(0.035, 1.35, sqrt(rng.randf()))      # rad from the pole
		var a := rng.randf() * TAU
		var d := Vector3(cos(a) * sin(off), cos(off), sin(a) * sin(off))
		var bright := pow(rng.randf(), 3.0)
		var col: Color = tones[rng.randi() % 4] * lerpf(0.16, 1.0, bright)
		col.a = lerpf(0.55, 1.35, bright)                     # its width
		for j in STEPS:
			for s in [-1.0, 1.0]:
				p.append(d)
				uv.append(Vector2(float(j) / (STEPS - 1), s))
				c.append(col)
			if j:
				var k := p.size() - 4
				tri.append_array(PackedInt32Array([k, k + 1, k + 2, k + 1, k + 3, k + 2]))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = p
	arrays[Mesh.ARRAY_TEX_UV] = uv
	arrays[Mesh.ARRAY_COLOR] = c
	arrays[Mesh.ARRAY_INDEX] = tri
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh = m
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://render/star_threads.gdshader")
	material_override = mat
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	custom_aabb = AABB(Vector3.ONE * -2300.0, Vector3.ONE * 4600.0)
	_sky = G.sys("sky")


## The point of the sky they turn round.
func point(pole: Vector3) -> void:
	var side := pole.cross(Vector3.FORWARD if absf(pole.z) < 0.9 else Vector3.RIGHT).normalized()
	global_basis = Basis(side, pole, side.cross(pole))


## turned: rad so far; k: how clear the night is, 0 .. 1.
func show_at(eye: Vector3, turned: float, k: float) -> void:
	global_position = eye
	visible = k > 0.01
	if not visible:
		return
	material_override.set_shader_parameter("turned", turned)
	material_override.set_shader_parameter("light_k", k)
	if _sky:
		for id in ["cloud_view", "cloud_view_b"]:
			material_override.set_shader_parameter(id, _sky.sky_mat.get_shader_parameter(id))
