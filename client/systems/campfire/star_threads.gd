extends MeshInstance3D
## The stars of a night that goes by in a few seconds: threads of light round the pole (render/star_threads.gdshader). One
## draw, only while the hours run.

const STARS := 460
const STEPS := 9


func _init() -> void:
	name = "star_threads"
	var rng := RandomNumberGenerator.new()
	rng.seed = 2207
	var p := PackedVector3Array()
	var uv := PackedVector2Array()
	var c := PackedColorArray()
	var tri := PackedInt32Array()
	var tones := [Color("fff4dc"), Color("cfe0ff"), Color("ffffff"), Color("ffd9b0")]
	for i in STARS:
		var y := rng.randf_range(-0.35, 1.0)
		var a := rng.randf() * TAU
		var d := Vector3(cos(a) * sqrt(1.0 - y * y), y, sin(a) * sqrt(1.0 - y * y))
		var w := 0.45 + 1.5 * pow(rng.randf(), 5.0)
		var col: Color = tones[rng.randi() % 4] * (0.28 + 0.9 * pow(rng.randf(), 2.2))
		for j in STEPS:
			for s in [-1.0, 1.0]:
				p.append(d)
				uv.append(Vector2(float(j) / (STEPS - 1), s * w))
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


## turned: rad so far; k: how clear the night is, 0 .. 1.
func show_at(eye: Vector3, turned: float, k: float) -> void:
	global_position = eye
	visible = k > 0.01
	material_override.set_shader_parameter("turned", turned)
	material_override.set_shader_parameter("light_k", k)
