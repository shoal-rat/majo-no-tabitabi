extends SubViewport
## The giants on the horizon (docs/systems/sky.md "Clouds", cloud_banks.gdshader): a panorama round the island. Drawn whole
## on the first frame and after a jump of the clock, else renewed a strip a frame while the light or the weather moves.

const SHADER := preload("res://systems/weather/cloud_banks.gdshader")
const STRIPS := 96
const GROW := 0.004             # how far the clouds may grow or shrink in one round (their threshold): no seam to see
var mat := ShaderMaterial.new()
var _rect := ColorRect.new()
var _strip := STRIPS            # the next to draw; STRIPS = at rest
var _light := Vector3.ZERO      # what the last round was drawn for
var _grown := -1.0
var _want_light := Vector3.UP
var _want_grown := 0.62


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


## Where the clouds' key stands and their threshold (the higher, the smaller they are); jump = the clock or the weather
## was set, not lived through.
func follow(light: Vector3, grown: float, jump: bool) -> void:
	_want_light = light
	_want_grown = grown
	if jump:
		_grown = -1.0


## Renew what the coming frame can afford (systems/sky, right before every frame of the view).
func step() -> void:
	var turn := _light.distance_to(_want_light)
	if _grown < 0.0 or turn > 0.12:
		_begin(_want_grown)
		_strip = STRIPS
		mat.set_shader_parameter("strip", Vector2(0.0, 1.0))
	else:
		if _strip == STRIPS:
			if turn < 0.004 and absf(_want_grown - _grown) < 0.002:
				return
			_begin(move_toward(_grown, _want_grown, GROW))
			_strip = 0
		mat.set_shader_parameter("strip", Vector2(_strip, _strip + 1) / STRIPS)
		_strip += 1
	render_target_update_mode = SubViewport.UPDATE_ONCE


func _begin(grown: float) -> void:
	_light = _want_light
	_grown = grown
	mat.set_shader_parameter("cloud_shape", Vector4(grown, 0.0, 1.0, 0.0))
