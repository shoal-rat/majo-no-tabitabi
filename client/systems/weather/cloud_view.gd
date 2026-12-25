extends Node
## The clouds as the camera sees them (docs/systems/sky.md "Clouds"): one picture at a share of the view's resolution, drawn
## right before it. The dome and the clouds in front of the land read the same picture, so they always agree.
##   put(name, value)      a parameter of the clouds' solid and weather, for every pass that draws them
##   follow(cam, size, flow) -> int   draws the picture for this camera; which of pictures() holds it (shader global
##                         mv_cloud_flow.z, cloud_look.gdshaderinc cloud_picture)
##   renew()               the light or the weather jumped: the next picture starts afresh
## With over_time a frame sends rays through one pixel of every BLOCK x BLOCK only and carries the rest over from the last
## picture, moved along with the camera and the wind (cloud_keep.gdshader); so there are two pictures, written in turn.

const RAYS := preload("res://systems/weather/cloud_view.gdshader")
const KEEP := preload("res://systems/weather/cloud_keep.gdshader")
const SHARE := 0.5               # of the view's resolution, per axis
const BLOCK := 3                 # pixels of the picture, per axis: a ray goes through each one of them once in nine frames
var share := SHARE
var block := BLOCK
var over_time := RenderingServer.get_current_rendering_method() != "gl_compatibility":
	set(v):
		over_time = v
		_fresh = true
var size := Vector2i.ZERO        # of the picture
var _rays := _pass(RAYS)
var _kept: Array[SubViewport] = [_pass(KEEP), _pass(KEEP)]
var _all: Array[ShaderMaterial] = [_mat(_rays), _mat(_kept[0]), _mat(_kept[1])]
var _now := 0                    # the picture drawn last
var _turn := 0
var _fresh := true
var _eye := Vector3.ZERO         # the last draw's camera and wind
var _basis := Basis.IDENTITY
var _lens := Vector4.ZERO
var _flow := Vector2.ZERO
var _was: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO, Vector3.ZERO]


func _init() -> void:
	name = "CloudView"
	add_child(_rays)             # Godot draws them in this order, and all of them before the view they stand in
	for i in 2:
		add_child(_kept[i])
		_mat(_kept[i]).set_shader_parameter("drawn", _rays.get_texture())
		_mat(_kept[i]).set_shader_parameter("drawn_soft", _rays.get_texture())
		_mat(_kept[i]).set_shader_parameter("before", _kept[1 - i].get_texture())


static func _pass(shader: Shader) -> SubViewport:
	var vp := SubViewport.new()
	vp.disable_3d = true
	vp.transparent_bg = true
	vp.use_hdr_2d = true
	vp.render_target_clear_mode = SubViewport.CLEAR_MODE_NEVER
	vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	var rect := ColorRect.new()
	rect.material = ShaderMaterial.new()
	rect.material.shader = shader
	vp.add_child(rect)
	return vp


static func _mat(vp: SubViewport) -> ShaderMaterial:
	return (vp.get_child(0) as ColorRect).material


static func _resize(vp: SubViewport, s: Vector2i) -> void:
	if vp.size != s:
		vp.size = s
		var rect: ColorRect = vp.get_child(0)
		rect.size = s
		RenderingServer.canvas_item_clear(rect.get_canvas_item())   # the node itself would draw at its new size a frame late
		RenderingServer.canvas_item_add_rect(rect.get_canvas_item(), Rect2(Vector2.ZERO, s), Color.WHITE)


func put(param: String, value: Variant) -> void:
	for m in _all:
		m.set_shader_parameter(param, value)


func get_param(param: String) -> Variant:
	return _all[0].get_shader_parameter(param)


func pictures() -> Array[Texture2D]:
	if over_time:
		return [_kept[0].get_texture(), _kept[1].get_texture()]
	return [_rays.get_texture(), _rays.get_texture()]


func renew() -> void:
	_fresh = true


## Draw it once for this camera, into a view of `picture` pixels, `flow` metres into the clouds' drift (systems/sky calls
## this before every frame of the view).
func follow(cam: Camera3D, picture: Vector2, flow: Vector2) -> int:
	var s := Vector2i(maxi(ceili(picture.x * share), 2), maxi(ceili(picture.y * share), 2))
	var r := Vector2i((s.x + block - 1) / block, (s.y + block - 1) / block) if over_time else s
	if size != s or _rays.size != r:
		size = s
		_fresh = true
	_resize(_rays, r)
	var p := cam.get_camera_projection()
	var b := cam.global_basis
	var eye := cam.global_position
	var lens := Vector4(p.x.x, p.y.y, p.z.x, p.z.y)
	put("eye", eye)
	put("ray_o", b * Vector3((p.z.x - 1.0) / p.x.x, (p.z.y + 1.0) / p.y.y, -1.0))
	put("ray_x", b.x * (2.0 / p.x.x))
	put("ray_y", b.y * (-2.0 / p.y.y))
	put("px", 2.0 / (p.y.y * s.y))
	var rays := _mat(_rays)
	if over_time:
		_turn = (_turn + 1) % (block * block)
		var pixel := _turn * (block + 1) % (block * block)   # of its block, each one far from the one before
		var turn := Vector2(pixel % block, pixel / block)
		var middle := 0.5 * block - 0.5
		rays.set_shader_parameter("grid", Vector4(float(block * r.x) / s.x, float(block * r.y) / s.y, (turn.x - middle) / s.x, (turn.y - middle) / s.y))
		_now = 1 - _now
		var kept := _mat(_kept[_now])
		for vp in _kept:
			_resize(vp, s)
		var moved := eye - _eye + Vector3(flow.x - _flow.x, 0.0, flow.y - _flow.y)
		kept.set_shader_parameter("fresh", _fresh or moved.length() > 60.0 or b.z.dot(_basis.z) < 0.8)
		kept.set_shader_parameter("dots", Vector2(s))
		kept.set_shader_parameter("block", block)
		kept.set_shader_parameter("turn", turn)
		kept.set_shader_parameter("moved", moved)
		kept.set_shader_parameter("was_u", _was[0])
		kept.set_shader_parameter("was_v", _was[1])
		kept.set_shader_parameter("was_w", _was[2])
		_was[2] = -b.z
		_was[0] = 0.5 * (b.x * lens.x + b.z * lens.z - b.z)
		_was[1] = -0.5 * (b.y * lens.y + b.z * lens.w + b.z)
		_kept[_now].render_target_update_mode = SubViewport.UPDATE_ONCE
		_eye = eye
		_basis = b
		_flow = flow
		_fresh = false
	else:
		rays.set_shader_parameter("grid", Vector4(1.0, 1.0, 0.0, 0.0))
	_rays.render_target_update_mode = SubViewport.UPDATE_ONCE
	return _now if over_time else 0
