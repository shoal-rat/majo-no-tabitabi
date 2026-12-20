extends MeshInstance3D
## Compatibility has no engine decals. Keep the same pooled node contract
## and drape the box over the nearest opaque surface, including stairs.
## The pass reads the depth texture already used for soft sprites.
static var _volume: BoxMesh
var _paint := ShaderMaterial.new()
var size := Vector3.ONE:
	set(v):
		size = v
		scale = v.max(Vector3.ONE * 0.001)
var texture_albedo: Texture2D:
	set(v):
		texture_albedo = v
		_paint.set_shader_parameter(&"paint", v)
var texture_emission: Texture2D:
	set(v):
		texture_emission = v
		_paint.set_shader_parameter(&"light_map", v)
var modulate := Color.WHITE:
	set(v):
		modulate = v
		_paint.set_shader_parameter(&"dye", v)
var emission_energy := 0.0:
	set(v):
		emission_energy = v
		_paint.set_shader_parameter(&"radiance", v)
var albedo_mix := 1.0:
	set(v):
		albedo_mix = v
		_paint.set_shader_parameter(&"opacity", v)


static func needed() -> bool:
	return RenderingServer.get_current_rendering_method() == "gl_compatibility"


func _init() -> void:
	if _volume == null:
		_volume = BoxMesh.new()
	mesh = _volume
	layers = 1 << 19
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	_paint.shader = preload("res://systems/fx/ground_projector.gdshader")
	_paint.render_priority = -8
	material_override = _paint
	visibility_range_end = 190.0
