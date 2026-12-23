extends SubViewport
## The giants on the horizon (docs/systems/sky.md "Clouds", cloud_banks.gdshader): a panorama round the island, whole on the
## first frame and after a jump of the clock, else renewed a strip a frame while the light or the weather moves.

const SHADER := preload("res://systems/weather/cloud_banks.gdshader")
const STRIPS := 96
var mat := ShaderMaterial.new()
var light := Vector3.UP         # where the clouds' key stands
var grown := 0.62               # their threshold: the higher the smaller they are
var _rect := ColorRect.new()
var _strip := STRIPS            # the next to draw; STRIPS = at rest
var _light := Vector3.ZERO      # what the last round was drawn for
var _grown := -1.0


func _init() -> void:
	name = "CloudBanks"
	disable_3d = true
	transparent_bg = true
	use_hdr_2d = true
	render_target_clear_mode = SubViewport.CLEAR_MODE_NEVER
	render_target_update_mode = SubViewport.UPDATE_DISABLED
	mat.shader = SHADER
	_rect.material = mat
	add_child(_rect)


## Texels round the horizon (the height follows, square texels).
func resize(wide: int) -> void:
	if size.x == wide:
		return
	size = Vector2i(wide, roundi(wide * 3700.0 / (TAU * 9000.0)))
	_rect.size = size
	mat.set_shader_parameter("texel", TAU / wide)
	_grown = -1.0


## Renew what the coming frame can afford (systems/sky, right before every frame of the view).
func step() -> void:
	var turn := _light.distance_to(light)
	var grew := absf(grown - _grown)
	if _grown < 0.0 or turn > 0.12 or grew > 0.06:
		_strip = STRIPS
		mat.set_shader_parameter("strip", Vector2(0.0, 1.0))
	elif _strip < STRIPS or turn > 0.004 or grew > 0.002:
		if _strip == STRIPS:
			_strip = 0
		mat.set_shader_parameter("strip", Vector2(_strip, _strip + 1) / STRIPS)
		_strip += 1
		if _strip > 1:
			render_target_update_mode = SubViewport.UPDATE_ONCE
			return
	else:
		return
	_light = light
	_grown = grown
	render_target_update_mode = SubViewport.UPDATE_ONCE
