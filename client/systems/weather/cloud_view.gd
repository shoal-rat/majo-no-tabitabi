extends SubViewport
## The clouds as the camera sees them (docs/systems/sky.md "Clouds"): one picture at a share of the view's resolution, drawn
## right before it. The dome and the clouds in front of the land read the same picture, so they always agree.

const SHADER := preload("res://systems/weather/cloud_view.gdshader")
var mat := ShaderMaterial.new()
var share := 0.5                 # of the view's resolution, per axis
var _rect := ColorRect.new()


func _init() -> void:
	name = "CloudView"
	disable_3d = true
	transparent_bg = true
	use_hdr_2d = true
	render_target_clear_mode = SubViewport.CLEAR_MODE_NEVER
	render_target_update_mode = SubViewport.UPDATE_DISABLED
	mat.shader = SHADER
	_rect.material = mat
	add_child(_rect)


## Draw it once for this camera, into a view of `picture` pixels (systems/sky calls this before every frame of the view).
func follow(cam: Camera3D, picture: Vector2) -> void:
	var s := Vector2i(maxi(ceili(picture.x * share), 2), maxi(ceili(picture.y * share), 2))
	if size != s:
		size = s
		_rect.size = s
	var p := cam.get_camera_projection()
	var b := cam.global_basis
	mat.set_shader_parameter("eye", cam.global_position)
	mat.set_shader_parameter("ray_o", b * Vector3((p.z.x - 1.0) / p.x.x, (p.z.y + 1.0) / p.y.y, -1.0))
	mat.set_shader_parameter("ray_x", b.x * (2.0 / p.x.x))
	mat.set_shader_parameter("ray_y", b.y * (-2.0 / p.y.y))
	mat.set_shader_parameter("px", 2.0 / (p.y.y * s.y))
	render_target_update_mode = SubViewport.UPDATE_ONCE
