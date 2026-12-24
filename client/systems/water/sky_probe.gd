extends Node
## The sky the water reflects along each pixel's own reflected ray (port of web render/skydome.js waterEnvironment, a
## 256 x 64 hemisphere probe with the clouds): a small SubViewport that draws only the sky (no objects) from the main
## camera's place under the water's plane, where a mirror puts the eye, so a cloud lies on the sea where it hangs over it,
## however high she flies; it looks along her heading tilted up PITCH degrees through a FOV degree lens (aspect 2). That covers
## every reflected ray the view can show, from under the horizon to the zenith. render/water.gdshader samples it through
## view_proj (sky_tex / sky_vp) and keeps the analytic dome outside it; the terrain's rice beds read the same picture.
## Refreshed every REFRESH s, after 6 m or a TURN degree turn, and at once when the light or the weather jumps (a night slept
## through): one sky pass at SIZE.

const SIZE := Vector2i(384, 192)
const PITCH := 40.0
const FOV := 100.0
const REFRESH := 0.3
const TURN := 8.0

var vp: SubViewport
var cam: Camera3D
var env: Environment
var view_proj := Projection()   # world direction -> the probe's clip space, as last drawn
var on := false                 # the texture holds a sky
var active := true              # false: no more refreshes (the water keeps the last sky)
var mats: Array = []            # the water materials (shared with systems/water)
var mirror                      # systems/water/mirror.gd: its level is the plane
var _sky
var _clouds                     # its own picture of the clouds (_own_clouds), or null
var _mat: ShaderMaterial        # and the sky's material that shows it
var _mat_params: Array[StringName] = []
var _cloud_params: Array[StringName] = []
var _age := 99.0
var _pos := Vector3(1e9, 0.0, 0.0)
var _fwd := Vector3.ZERO
var _sun := Vector3.ZERO        # the light and the weather it was last drawn in
var _grey := 0.0


func setup(sky, host: Viewport) -> void:
	_sky = sky
	vp = SubViewport.new()
	vp.name = "WaterSky"
	vp.world_3d = host.find_world_3d()
	vp.use_hdr_2d = true
	vp.size = SIZE
	vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	vp.render_target_clear_mode = SubViewport.CLEAR_MODE_ALWAYS
	vp.audio_listener_enable_3d = false
	vp.gui_disable_input = true
	vp.msaa_3d = Viewport.MSAA_DISABLED
	vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED
	vp.positional_shadow_atlas_size = 0
	cam = Camera3D.new()
	cam.name = "SkyCamera"
	cam.cull_mask = 0               # the sky only
	cam.fov = FOV
	cam.keep_aspect = Camera3D.KEEP_HEIGHT
	cam.near = 0.05
	cam.far = 10.0
	vp.add_child(cam)
	host.add_child.call_deferred(vp)   # drawn before the 3D view, like the mirror
	cam.set_deferred("current", true)
	if sky and sky.get("env"):
		env = sky.env.duplicate()
		env.glow_enabled = false
		env.ssao_enabled = false
		env.ssil_enabled = false
		env.sdfgi_enabled = false
		env.ssr_enabled = false
		env.volumetric_fog_enabled = false
		env.fog_enabled = false
		cam.environment = env
		_own_clouds()
	RenderingServer.frame_pre_draw.connect(_pre_draw)


## Where systems/sky draws the clouds once, as a picture for the main camera (systems/weather/cloud_view.gd), this lens
## needs a picture of its own, and the sky's material with that picture in it.
func _own_clouds() -> void:
	var main = _sky.get("clouds")
	if not (main is Node) or not main.has_method("follow"):
		return
	_clouds = main.get_script().new()
	_clouds.over_time = false
	_clouds.share = 1.0
	vp.add_child(_clouds)
	_mat = _sky.sky_mat.duplicate()
	for u: Dictionary in _mat.shader.get_shader_uniform_list():
		if not str(u.name).begins_with("cloud_view"):
			_mat_params.append(StringName(u.name))
	for u: Dictionary in main.RAYS.get_shader_uniform_list():
		_cloud_params.append(StringName(u.name))
	_mat.set_shader_parameter("cloud_view", _clouds.pictures()[0])
	_mat.set_shader_parameter("cloud_view_b", _clouds.pictures()[1])
	env.sky = Sky.new()
	env.sky.radiance_size = Sky.RADIANCE_SIZE_32      # it lights nothing
	env.sky.sky_material = _mat
	env.ambient_light_source = Environment.AMBIENT_SOURCE_DISABLED
	env.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED


func texture() -> Texture2D:
	return vp.get_texture() if vp else null


func _pre_draw() -> void:
	if not active or not is_inside_tree() or vp == null or not cam.is_inside_tree():
		return
	if _sky and _sky.view.render_target_update_mode == SubViewport.UPDATE_DISABLED:
		return
	var root := get_tree().root if get_tree() else null
	var c: Camera3D = root.get_camera_3d() if root else null
	if c == null:
		return
	_age += get_process_delta_time()
	var ct := c.global_transform
	var f := -ct.basis.z
	var h := Vector3(f.x, 0.0, f.z)
	if h.length_squared() < 1e-6:
		h = Vector3(-ct.basis.x.z, 0.0, ct.basis.x.x)   # looking straight down or up: keep the camera's own heading
	h = h.normalized()
	var eye := ct.origin
	eye.y = minf(eye.y, 2.0 * (mirror.level if mirror else 0.0) - eye.y)
	var sun: Vector3 = _sky.sun_dir if _sky else Vector3.UP
	var grey := float(_sky.info.get("overcast", 0.0)) if _sky else 0.0
	if on and _age < REFRESH and eye.distance_squared_to(_pos) < 36.0 and h.dot(_fwd) > cos(deg_to_rad(TURN)) \
			and sun.dot(_sun) > 0.9998 and absf(grey - _grey) < 0.05:
		return
	_sun = sun
	_grey = grey
	_age = 0.0
	_pos = eye
	_fwd = h
	var up := deg_to_rad(PITCH)
	var dir := h * cos(up) + Vector3.UP * sin(up)
	var t := Transform3D(Basis.looking_at(dir, Vector3.UP), eye)
	cam.global_transform = t
	RenderingServer.camera_set_transform(cam.get_camera_rid(), t)
	cam.attributes = c.attributes
	var se: Environment = _sky.env if _sky and _sky.get("env") else null
	if env and se:
		env.background_energy_multiplier = se.background_energy_multiplier
	if _clouds:
		for p in _mat_params:
			_mat.set_shader_parameter(p, _sky.sky_mat.get_shader_parameter(p))
		for p in _cloud_params:
			_clouds.put(p, _sky.clouds.get_param(p))
		_clouds.follow(cam, Vector2(SIZE), Vector2(_sky._flow.x, _sky._flow.y))
	view_proj = cam.get_camera_projection() * Projection(t.affine_inverse())
	vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	if not on:
		on = true
	for m: ShaderMaterial in mats:
		m.set_shader_parameter("sky_vp", view_proj)
		m.set_shader_parameter("sky_k", 1.0)
