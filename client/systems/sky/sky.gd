extends Node
## sky — the sun, the day cycle, weather on the light, fog, the sky dome, the environment and the final grade.
## Port of web src/world/sky.js render(), veil.js advanceSky, journey-weather.js and cloud-field.js (numbers as in
## web 2.1.0). See docs/systems/look.md and docs/systems/sky.md (cloud colour by the hour, --hour).
##
## API (G.sys("sky")):
##   set_hour(h) / set_time(seconds) / time        journey clock (web playTime + journey_sun_offset)
##   clock_offset                                   web flags.journey_sun_offset (seconds)
##   set_weather({rain, cloud})                     like web G.sky.setWeather (cloud null = automatic cover)
##   set_cue(fields, x, z, radius) / clear_cue()    story weather cues (web journey-weather prepare())
##   set_eclipse(age)                               eclipse age in s (0..36, web journey eclipse), null = none
##   moon_dir / moon_k                              direction to the Moon (night path; by the sun in an eclipse) and how
##                                                  much of the night Moon is out (night x above the horizon), 0..1
##   lake_scene                                     true: the staged late-afternoon lake sun (web lakeScene)
##   clearing                                       0..1 the lake's clearing window at the focus (web lakeClearing)
##   flash(color, dur)                              sky + screen flash
##   set_look("soft"|"vivid"), set_grade(name)      the player's look (web settings.look), forced grade ("auto")
##   set_custom_grade(grade, k) / custom_k          a story grade eased over the look's day grade (k 0 off; set_grade wins)
##   exposure                                       user exposure multiplier
##   cloud_col(row, sun_y, overcast, eclipse)       the clouds' colours by the sun's height (day_keys.gd)
##   sun, env, world_env, info                      nodes and read-only numbers for tests
## Events: emits "sky:night" (bool) when night starts / ends.

const SUN_INTENSITY := 3.45
const SUN_LAYER := 1 << 16            # render layer 17: the sun (light layers follow the camera's cull mask)
const MIRROR_LIGHT_LAYER := 1 << 15   # render layer 16: lights only the water mirror sees (never the 3D view)
const BELOW_LAYER := 1 << 12          # render layer 13: what stands only in the water's picture (systems/water/mirror.gd)
## The clouds' flat base and the height from it to their highest crowns (m): fair-weather towers over every hill and
## tower; a grey day's deck comes down low and thin.
const CLEAR_CLOUD_BASE := 320.0
const GREY_CLOUD_BASE := 210.0
const CLEAR_CLOUD_DEPTH := 700.0
const GREY_CLOUD_DEPTH := 150.0
## cloud cover = .13 + .6 · span^COVER_POW over the front field. The web's 1.5 gave 30 % clear / 40 % fair cumulus /
## 20 % cloudy / 10 % showers; 2.1 (owner, 2026-12: about 80 % sunny or partly sunny) gives 47 / 33.5 / 12 / 7.7 %.
## Rain is untouched (natural_rain), so showers keep their share.
const COVER_POW := 2.1
const CITY := Vector2(-2160.0, -520.0)   # the City of Magic's dry pocket in the cloud deck (web cloud-field.js)
const DAY_ARC := 0.5
const KEY_LOW := 0.19

# sunlit palette keys of web atmo.js (veil 0 everywhere in web 2.1: the VEIL sits at 100000)
const SKY_ZEN := Color8(0x28, 0x8b, 0xc9)
const SKY_HOR := Color8(0x7b, 0xcd, 0xe7)
# the clear day's dome in the soft look (r18, LOOKS "sky"): a deeper zenith and a horizon of light cyan-blue at a lower
# luminance than the web's (its pale 0x7bcde7 x1.15 read white once the clouds and the haze met it), linear. r19 (clear
# painted air): a lighter azure zenith (0.010, 0.150, 0.560 before) and a luminous light sky-blue horizon (0.115, 0.500,
# 0.820) that the far land melts into (mv_paint); over 1 in blue so it stays a clear blue past the tone map's shoulder
const CLEAR_ZEN := Vector3(0.006, 0.16, 0.675)
const CLEAR_HOR := Vector3(0.171, 0.685, 1.33)
# a grey or rainy day keeps the round 17 grade's air and AgX saturation (the soft look's clear day goes further)
const GREY_FOG := 0.75
# r19 the clear day's painted distance (LOOKS "paint", mv_paint.x): how far the far land melts into the horizon colour
const PAINT_K := 0.95
const PAINT_SAT := 0.3
const PAINT_V := 0.95
const GREY_SAT := 1.12
# a grey or wet day's grade saturation and vibrance (r19: round 18's soft_sun 1.28 / 0.95 eased by a full grey day)
const GREY_GRADE := [1.20, 0.446]
const FOG := Color8(0x77, 0xab, 0xc1)
const SUN_TINT := Color8(0xff, 0xf5, 0xeb)
const HEMI_SKY := Color8(0xdc, 0xee, 0xff)
const HEMI_GND := Color8(0xba, 0xaf, 0xa2)
const DayKeys := preload("res://systems/sky/day_keys.gd")
const Hearths := preload("res://systems/world/hearths.gd")
const CloudView := preload("res://systems/weather/cloud_view.gd")
const CloudBanks := preload("res://systems/weather/cloud_banks.gd")
# a grey deck: each of the clouds' colours at a share of its light, drained to slate, and what rain leaves of it; its
# dome, pale at the skyline under the deck's edge; the eclipse's dark on the clouds
const GREY_CLOUD := {"lit": 0.40, "mid": 0.31, "sh": 0.32, "belly": 0.27, "rim": 0.34}
const SLATE := Vector3(0.85, 1.01, 1.34)
const WET_CLOUD := 0.62
const GREY_ZEN := Vector3(0.26, 0.36, 0.50)
const GREY_HOR := Vector3(1.02, 1.20, 1.33)
const GREY_AIR := Vector3(0.36, 0.46, 0.55)
const WET_DOME := 0.45
const ECLIPSE_DIM := Vector3(0.24, 0.31, 0.42)
const LUM := Vector3(0.2126, 0.7152, 0.0722)
# the night Moon (docs/systems/sky.md "The Moon"): a waxing gibbous on a low arc. Its day angle runs MOON_LEAD ahead
# of the point opposite the sun, so it stands ~6° up in the east-south-east at sunset, culminates ~32° up in the
# south-south-east and sets at ~4.5 h. At the story's night hour of episode two (angle 4.2, ~22 h) it stands exactly
# where the web's moon billboard stood (web mages-beats MOON_DIR (.22, .52, .83)).
const MOON_LEAD := 0.40
const MOON_ARC := 0.263
const MOON_TILT := 0.42
const MOON_TINT := Color8(0x8a, 0xb0, 0xff)   # cool moonlight (sRGB)
# the key at full moonlight (the sun's is SUN_INTENSITY): the land has a lit side, a shaded side and shadows by night too
const MOON_INTENSITY := 0.55
const MOON_SHADOW_M := 90.0   # the Moon's shadows: one square map this far, a sixth of what the day's four cost
const NIGHT_EYE := 0.5   # render/post.gdshader night_eye, out of doors
# the shade's sky fill (r17: luminous and cool by day); by night the round 15 tint, so lamp-lit rooms stay warm
const SHADOW_TINT := Vector3(0.90, 1.04, 1.34)
const SHADOW_TINT_GREY := Vector3(0.98, 1.07, 1.20)      # a closed sky lights from all sides: greens go quiet, not teal
const SHADOW_TINT_NIGHT := Vector3(0.80, 0.98, 1.16)
const BOUNCE := Vector3(0.42, 0.335, 0.27)

## web post.js GRADES (soft_* = default look) and LOOKS
const GRADES := {
	"neutral": {"lift": [0, 0, 0], "gain": [1, 1, 1], "sh": [1, 1, 1], "sat": 1.0, "vib": 0.0, "knee": 0.0, "contrast": 1.0, "midLift": 0.0, "vig": 0.0, "vigCol": [1, 1, 1], "hiRoll": 0.0, "pow": 1.0},
	"sun": {"lift": [0.0, 0.001, 0.005], "gain": [1.008, 1.0, 0.996], "sh": [0.95, 0.98, 1.07], "sat": 1.22, "vib": 0.42, "knee": 0.31, "contrast": 1.08, "midLift": 0.0, "vig": 0.08, "vigCol": [0.87, 0.92, 1.0], "hiRoll": 0.05, "pow": 1.17},
	"dusk": {"lift": [0.014, 0.006, 0.028], "gain": [1.03, 0.99, 0.97], "sh": [0.99, 0.97, 1.08], "sat": 1.255, "vib": 0.47, "knee": 0.29, "contrast": 1.075, "midLift": 0.065, "vig": 0.115, "vigCol": [0.84, 0.74, 0.96], "hiRoll": 0.24, "pow": 1.02},
	"night": {"lift": [0.0, 0.006, 0.02], "gain": [1.01, 1.0, 0.99], "sh": [0.95, 0.98, 1.08], "sat": 1.09, "vib": 0.13, "knee": 0.16, "contrast": 1.06, "midLift": 0.0, "vig": 0.22, "vigCol": [0.62, 0.68, 0.9], "hiRoll": 0.0, "pow": 1.0},
	"soft_sun": {"lift": [0.0, 0.002, 0.006], "gain": [1.004, 1.0, 0.998], "sh": [0.95, 0.99, 1.08], "sat": 1.16, "vib": 0.38, "knee": 0.30, "contrast": 1.06, "midLift": 0.0, "vig": 0.055, "vigCol": [0.89, 0.93, 1.0], "hiRoll": 0.05, "pow": 1.18},
	"soft_dusk": {"lift": [0.004, 0.002, 0.010], "gain": [1.012, 1.0, 0.988], "sh": [0.98, 0.97, 1.10], "sat": 1.20, "vib": 0.40, "knee": 0.26, "contrast": 1.055, "midLift": 0.012, "vig": 0.07, "vigCol": [0.86, 0.80, 0.95], "hiRoll": 0.06, "pow": 1.12},
	"soft_night": {"lift": [0.005, 0.009, 0.020], "gain": [1.0, 1.0, 1.012], "sh": [0.95, 0.99, 1.10], "sat": 1.12, "vib": 0.26, "knee": 0.22, "contrast": 1.03, "midLift": 0.03, "vig": 0.12, "vigCol": [0.68, 0.76, 0.96], "hiRoll": 0.10, "pow": 1.05},
}
const LOOKS := {
	"soft": {"sun": "soft_sun", "dusk": "soft_dusk", "night": "soft_night", "exp": 1.20, "ct": 1.10, "sat": 1.12, "fog": 0.56, "haze": 0.0, "blue": 0.5, "bloom": 0.9, "key": 1.13, "fill": 1.16, "shafts": 0.14, "sky": 1.0, "paint": PAINT_K},
	"vivid": {"sun": "sun", "dusk": "dusk", "night": "night", "exp": 1.22, "ct": 1.11, "sat": 1.13, "fog": 0.49, "haze": 0.0, "blue": 0.65, "bloom": 1.0, "key": 1.16, "fill": 1.19, "shafts": 0.20, "sky": 1.0, "paint": PAINT_K},
}
# story weather presets (web journey-weather.js)
const CUES := {
	"light": {"cover": 0.36, "rain": 0.0, "warmth": 0.32, "wind": 1.0},
	"home": {"cover": 0.29, "rain": 0.0, "warmth": 0.62, "wind": 0.8},
	"testing": {"cover": 0.87, "rain": 0.0, "warmth": 0.03, "wind": 1.65},
	"arrival": {"cover": 0.39, "rain": 0.0, "warmth": 0.30, "wind": 0.94},
	"farewell": {"cover": 0.23, "rain": 0.0, "warmth": 0.88, "wind": 0.8},
}

var time := 0.0
var clock_offset := 0.0
var lake_scene := false
var clearing := 0.0
var exposure := 1.0
var look_name := "soft"
var sun_dir := Vector3(0.72, 0.59, 0.36).normalized()
var moon_dir := Vector3(0, -1, 0)
var moon_k := 0.0
var weather := {"cover": 0.36, "rain": 0.0, "warmth": 0.32, "wind": 1.0, "night": 0.0, "eclipse": 0.0, "sunlight": 1.0}
var info := {}
var _fields := {"cover": 0.0, "rain": 0.0, "warmth": 0.0, "wind": 0.0}

var sun: DirectionalLight3D
var env: Environment
var world_env: WorldEnvironment
var sky_mat: ShaderMaterial
var clouds: CloudView            # the clouds' picture, for this view
var banks: CloudBanks            # the giants round the horizon
var post_mat: ShaderMaterial
var post_layer: CanvasLayer
## This view shares the root's World3D and follows its current camera. Forward+ keeps linear HDR.
## Compatibility scales the scene down before the limited-range buffer. Both recover scene light
## before the shared grade in render/post.gdshader. The root blends the sRGB UI over this view.
## Quality settings for the 3D (scale, MSAA, FXAA, LOD) go to this viewport (Look.apply_quality).
var view: SubViewport
var _frame_size            # who sizes the 3D view: web_resolution.gd (web, Android), frame_governor.gd (desktop), or null
var _upscale: ShaderMaterial
var _draw_usec := 0
var _view_cam: Camera3D
var _portrait := CameraAttributesPractical.new()
var _portrait_frame := -1
var _portrait_depth := 0.0
var _portrait_strength := 0.0
var _view_layer: CanvasLayer

var _flow := Vector4.ZERO        # shader global mv_cloud_flow
var _noise: Texture2D
var _billow: ImageTexture3D
var _mirror = null               # systems/water/mirror.gd: its clip height goes to the look shaders (mv_fog_clip)
var _lands = null                # systems/regions: the air of the land she is in
var air := Vector4()             # what mv_fog last got (key dir, fog_d): the headless renderer cannot read globals back
var paint := Vector4()           # what mv_paint last got (strength, horizon colour)
var air_clip := -1000000.0       # what mv_fog_clip last got
var _rain_target := 0.0
var _cloud_override = null
var _rain := 0.0
var _cue = null
var _cue_x := 0.0
var _cue_z := 0.0
var _cue_r := 1.0
var _eclipse_age = null
var _grade_force := ""
var _custom: Dictionary = {}   # set_custom_grade: web post.setGrade('storyGrey') blended from the look's sun grade by custom_k
var custom_k := 0.0
var _flash_col := Color(0, 0, 0)
var _flash_t := 0.0
var _flash_dur := 1.0
var _exp := -1.0
var _night_eye := 0.0
var _ready_w := false
var _was_night := false
var _q := {}
var _snap := true
var _moon_snap := true
var _moon_reach := false         # the shadow map is the Moon's
var _hold_h := -1.0   # --hour=h: the clock held at h (captures); the save's clock would otherwise take it back
var _g := {}        # lerped grade scratch (no per-frame allocation after the first frame)


func setup() -> void:
	_noise = load("res://render/tex/noise4.png")
	_billow = make_billow()
	_q = G.quality
	var h = G.params.get("hour", "")
	if h != "":
		_hold_h = float(h)
		set_hour(_hold_h)
	var save = G.sys("save")
	_apply_look(save.settings if save != null else {})
	G.on("settings:changed", _apply_look)
	_build()
	apply_quality(G.quality)
	_update(0.0)


## The cauliflower volume (render/tex/cloud_billow.png, tools/look/gen-clouds.py): the slices of every mip level lie in
## rows of a sheet 1152 px wide.
static func make_billow() -> ImageTexture3D:
	var sheet: Texture2D = load("res://render/tex/cloud_billow.png")
	if sheet == null:
		return null
	var img := sheet.get_image()
	if img.is_compressed():
		img.decompress()
	img.convert(Image.FORMAT_RGBA8)
	var slices: Array[Image] = []
	var n := 96
	var y := 0
	while true:
		var per := img.get_width() / n
		for z in n:
			slices.append(img.get_region(Rect2i(z % per * n, y + z / per * n, n, n)))
		y += ceili(float(n) / per) * n
		if n == 1:
			break
		n /= 2
	var t := ImageTexture3D.new()
	t.create(Image.FORMAT_RGBA8, 96, 96, 96, true, slices)
	return t


## The clouds' heads (render/tex/cloud_solid.png, cloud_banks.png): a volume whose slices, `high` lines each, lie under one
## another.
static func make_solid(path: String, high := 24) -> ImageTexture3D:
	var sheet: Texture2D = load(path)
	if sheet == null:
		return null
	var img := sheet.get_image()
	if img.is_compressed():
		img.decompress()
	img.convert(Image.FORMAT_RGBA8)
	var slices: Array[Image] = []
	for z in img.get_height() / high:
		slices.append(img.get_region(Rect2i(0, z * high, img.get_width(), high)))
	var t := ImageTexture3D.new()
	t.create(Image.FORMAT_RGBA8, img.get_width(), high, slices.size(), false, slices)
	return t


func _build() -> void:
	var root: Node = G.world_root if G.world_root else self
	sky_mat = ShaderMaterial.new()
	sky_mat.shader = load("res://render/sky.gdshader")
	sky_mat.set_shader_parameter("noise4", _noise)
	clouds = CloudView.new()
	clouds.put("cloud_billow", _billow)
	clouds.put("cloud_plan", load("res://render/tex/cloud_plan.png"))
	clouds.put("cloud_solid", make_solid("res://render/tex/cloud_solid.png"))
	banks = CloudBanks.new()
	banks.mat.set_shader_parameter("cloud_billow", _billow)
	banks.mat.set_shader_parameter("cloud_solid", make_solid("res://render/tex/cloud_banks.png"))
	var sky := Sky.new()
	sky.sky_material = sky_mat
	sky.radiance_size = Sky.RADIANCE_SIZE_32
	sky.process_mode = Sky.PROCESS_MODE_INCREMENTAL
	env = Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	# the whole ambient lives in the shaders' light() (render/look.gdshaderinc): the engine's own stays black
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0, 0, 0)
	env.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	# Leave headroom for sunlit clouds in Compatibility's bounded scene
	# buffer. Undo the scale inside AgX before applying the player's look.
	# Forward+ already keeps HDR highlights in its floating-point view.
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	env.tonemap_exposure = 0.4 if RenderingServer.get_current_rendering_method() == "gl_compatibility" else 1.0
	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_EXPONENTIAL
	env.fog_sky_affect = 0.0
	env.fog_sun_scatter = 0.08
	env.fog_aerial_perspective = 0.0
	env.glow_enabled = true
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_ADDITIVE   # web: bloom added before the tone curve
	world_env = WorldEnvironment.new()
	world_env.name = "WorldEnvironment"
	world_env.environment = env
	root.add_child(world_env)
	sun = DirectionalLight3D.new()
	sun.name = "Sun"
	# its own render layer (17): the water mirror (systems/water/mirror.gd) can light its picture with a shadowless
	# copy instead (layer 16, which the 3D view leaves out)
	sun.layers = SUN_LAYER
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	# .75, not 1.5: the wide soft-shadow kernel reached past the near cascade's depth under her hat brim and lit her
	# face and hair with white dots (character A/B: 1.5 dots, .75 clean, as clean as no pancaking, which instead put
	# acne on the lit deep-wood trunks)
	sun.shadow_blur = 0.75
	# no PCSS (angular distance 0; the web's sun shadows are plain soft PCF): with 0.6 deg the penumbra search under
	# an occluder 10+ m up (the arcade roofs, the tall houses of the City of Magic) leaked ~65 % of the sun into the
	# shade (market paving shade 138 vs web 25 at lit 180 both); 0 keeps the blur's soft edge, the shade dark
	sun.light_angular_distance = 0.0
	sun.shadow_bias = 0.04
	sun.shadow_normal_bias = 1.2
	root.add_child(sun)
	post_layer = CanvasLayer.new()
	post_layer.name = "LookGrade"
	post_layer.layer = -10
	var rect := ColorRect.new()
	rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	post_mat = ShaderMaterial.new()
	post_mat.shader = load("res://render/post.gdshader")
	rect.material = post_mat
	post_layer.add_child(rect)
	_build_view()
	view.add_child(post_layer)


func _build_view() -> void:
	var root_vp := get_viewport()
	view = SubViewport.new()
	view.name = "LookView"
	if OS.has_feature("web") or G.quality.get("mobile", false):
		_frame_size = preload("res://systems/sky/web_resolution.gd").new()
		if G.quality.get("mobile", false):
			var sv = G.sys("save")
			_mobile_cap(sv.settings if sv else {})
			G.on("settings:changed", _mobile_cap)
	elif DisplayServer.get_name() != "headless" and not G.params.has("offscreen"):   # tests and captures: the size they ask for
		_frame_size = preload("res://systems/sky/frame_governor.gd").new()
		var kept = G.sys("save")
		_desktop_pace(kept.settings if kept else {})
		G.on("settings:changed", _desktop_pace)
	elif G.params.has("view-scale"):   # a capture or a probe at a fixed share of the pixels
		_frame_size = preload("res://systems/sky/frame_governor.gd").new()
		_frame_size.adaptive = false
		_frame_size.fixed = clampf(float(str(G.params["view-scale"])), 0.3, 1.0)
	view.world_3d = root_vp.find_world_3d()
	view.use_hdr_2d = RenderingServer.get_current_rendering_method() != "gl_compatibility"
	G.mode_changed.connect(_view_mode)
	_view_mode(G.mode)
	view.audio_listener_enable_3d = false
	view.gui_disable_input = true
	view.positional_shadow_atlas_size = root_vp.positional_shadow_atlas_size
	_view_cam = Camera3D.new()
	_view_cam.name = "ViewCamera"
	view.add_child(_view_cam)
	view.add_child(clouds)      # Godot draws a viewport's sub-viewports before it
	view.add_child(banks)
	add_child(view)
	sky_mat.set_shader_parameter("cloud_view", clouds.pictures()[0])
	sky_mat.set_shader_parameter("cloud_view_b", clouds.pictures()[1])
	sky_mat.set_shader_parameter("cloud_banks", banks.get_texture())
	_view_layer = CanvasLayer.new()
	_view_layer.name = "LookView3D"
	_view_layer.layer = -100
	var tr := TextureRect.new()
	tr.set_anchors_preset(Control.PRESET_FULL_RECT)
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_SCALE
	tr.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR if _frame_size else CanvasItem.TEXTURE_FILTER_NEAREST
	tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tr.texture = view.get_texture()
	if _frame_size and _frame_size.has_method("set_adaptive"):
		_upscale = ShaderMaterial.new()
		_upscale.shader = preload("res://render/upscale.gdshader")
		tr.material = _upscale
		tr.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_view_layer.add_child(tr)
	add_child(_view_layer)
	root_vp.disable_3d = true   # the root draws no 3D of its own: the view does
	_resize_view()
	root_vp.size_changed.connect(_resize_view)
	view.size_changed.connect(_redraw_under_menu)
	RenderingServer.frame_pre_draw.connect(_sync_view_camera)


## The title is opaque. Menus keep the last world frame under the paper.
## The UI and the training room draw into separate viewports. Wake this
## one synchronously, including the first frame back from a conversation.
func _view_mode(mode: String) -> void:
	view.render_target_update_mode = SubViewport.UPDATE_DISABLED if mode in ["title", "menu", "boot"] else SubViewport.UPDATE_ALWAYS


## A new size empties the frame that lies under the paper: draw it once more.
func _redraw_under_menu() -> void:
	if G.mode == "menu":
		view.render_target_update_mode = SubViewport.UPDATE_ONCE


# Warm the very first 3D draw under the opaque title. It can include shader
# compilation. An idle title still performs no world passes.
func prepare_view() -> void:
	if view and view.render_target_update_mode == SubViewport.UPDATE_DISABLED:
		view.render_target_update_mode = SubViewport.UPDATE_ONCE


func _mobile_cap(settings) -> void:
	if settings is Dictionary:
		_frame_size.set_cap(60 if settings.get("android60", false) else 30, settings.get("androidAdaptive", true))
		if _frame_size.extent != Vector2i.ONE and view.size != _frame_size.resolution():
			view.size = _frame_size.resolution()


func _desktop_pace(settings) -> void:
	if settings is Dictionary:
		_frame_size.set_adaptive(bool(settings.get("adaptive", true)))
		if _frame_size.extent != Vector2i.ONE:
			_set_view_size(_frame_size.resolution())


func _set_view_size(size: Vector2i) -> void:
	if view.size != size:
		view.size = size
	if _upscale:
		_upscale.set_shader_parameter("shrunk", 0.0 if size == _frame_size.extent else 1.0)


## The view renders at the root's real pixel size (its render target), not the UI's stretched 1280×720 canvas size.
func _resize_view() -> void:
	var s := get_viewport().get_texture().get_size()
	if G.quality.get("mobile", false):
		var ceiling := preload("res://systems/save/handheld.gd").render_size(s, str(G.quality.name))
		view.size = _frame_size.resize(ceiling, true)
	elif _frame_size:
		# With the host-owned canvas, the root texture can report DPR twice.
		# The drawing buffer already accounts for DPR and browser memory limits.
		_set_view_size(_frame_size.resize(G.quality.get("web_extent", Vector2i(s)), G.quality.get("web_touch", false)))
	else:
		view.size = Vector2i(maxi(int(s.x), 1), maxi(int(s.y), 1))


## Only close, narrow-angle shots get a soft background. The strongest centred face wins.
## Posed head depth is measured along the optical axis, leaving hats and shoulders sharp.
func offer_portrait(c: Camera3D, head: Vector3) -> void:
	if c.projection != Camera3D.PROJECTION_PERSPECTIVE or _q.get("name") not in ["high", "ultra"]:
		return
	var offset := head - c.global_position
	var depth := -offset.dot(c.global_basis.z)
	if depth < 0.35 or depth >= 3.3:
		return
	var extent := depth * tan(deg_to_rad(c.fov * 0.5))
	var off := (offset + c.global_basis.z * depth).length() / maxf(extent, 0.001)
	var strength := (1.0 - smoothstep(0.52, 1.0, off)) * (1.0 - smoothstep(1.9, 3.3, depth))
	strength *= 1.0 - smoothstep(38.0, 45.0, c.fov)
	var frame := Engine.get_process_frames()
	if strength > 0.01 and (_portrait_frame != frame or strength > _portrait_strength):
		_portrait_frame = frame
		_portrait_depth = depth
		_portrait_strength = strength


## Right before each draw: the view's camera becomes the root's current camera (after every system moved it).
func _sync_view_camera() -> void:
	if not is_inside_tree() or view.render_target_update_mode == SubViewport.UPDATE_DISABLED:
		return
	var c := get_viewport().get_camera_3d()
	if c == null:
		return
	_view_cam.global_transform = c.global_transform
	_view_cam.projection = c.projection
	_view_cam.fov = c.fov
	_view_cam.size = c.size
	_view_cam.near = c.near
	_view_cam.far = c.far
	_view_cam.keep_aspect = c.keep_aspect
	_view_cam.h_offset = c.h_offset
	_view_cam.v_offset = c.v_offset
	_view_cam.frustum_offset = c.frustum_offset
	# A visible sliver of open street keeps the entire outside layer.
	var hidden := preload("res://systems/world/room_portal.gd").mask(c, view.size, Hearths.ROOMS)
	_view_cam.cull_mask = c.cull_mask & ~(MIRROR_LIGHT_LAYER | BELOW_LAYER | hidden)
	_view_cam.environment = c.environment
	# A second draw (e.g. a still capture) may follow the same pose on the next idle tick.
	# Compatibility has no physical depth of field. A prop close-up
	# also mustn't borrow the focus of a head outside its render mask.
	if _portrait_strength > 0.0 and c.fov < 45.0 and c.attributes == null \
			and _portrait_frame >= Engine.get_process_frames() - 1 and (c.cull_mask & PlayerSystem.RIDER_LAYER) \
			and RenderingServer.get_current_rendering_method() != "gl_compatibility":
		_portrait.dof_blur_far_enabled = true
		_portrait.dof_blur_far_distance = _portrait_depth + 0.62
		_portrait.dof_blur_far_transition = 3.4
		_portrait.dof_blur_amount = 0.083 * _portrait_strength
		_view_cam.attributes = _portrait
	else:
		_view_cam.attributes = c.attributes
	if not _view_cam.current:
		_view_cam.current = true
	_flow.z = clouds.follow(_view_cam, view.size * view.scaling_3d_scale, Vector2(_flow.x, _flow.y))
	RenderingServer.global_shader_parameter_set("mv_cloud_flow", _flow)
	banks.step()


## Quality row → sky / post settings (called by the look system too when the tier changes).
func apply_quality(q: Dictionary) -> void:
	_q = q
	if not env:
		return
	var steps := int(q.get("cloud_steps", 7))
	clouds.put("cloud_steps", steps)
	banks.mat.set_shader_parameter("cloud_steps", steps)
	banks.resize(2048 if steps <= 4 else 4096 if steps <= 6 else 6144 if steps <= 8 else 8192)
	env.ssao_enabled = bool(q.get("ssao", false))
	env.ssao_radius = 2.2
	# the shade that gathers under eaves, in corners and at a wall's foot; more (power 2.5) turns the grey forest's trunks
	# near black
	env.ssao_intensity = 2.0
	env.ssao_power = 1.5
	# the world's look shaders say how much of the AO they take (AO_LIGHT_AFFECT, web post.js: built things all, foliage a
	# third); Godot only reads a material's own share when the channel affect is on, and adds the light affect below to it
	env.ssao_light_affect = 0.0
	env.ssao_ao_channel_affect = 1.0
	env.ssil_enabled = bool(q.get("ssil", false))
	env.ssil_radius = 4.0
	env.ssil_intensity = 0.6
	env.sdfgi_enabled = bool(q.get("sdfgi", false))
	env.sdfgi_energy = 0.5
	env.volumetric_fog_enabled = bool(q.get("volumetric_fog", false))
	env.volumetric_fog_density = 0.0035
	env.volumetric_fog_anisotropy = 0.7
	env.volumetric_fog_length = 96.0
	env.volumetric_fog_ambient_inject = 0.0
	# GLES bloom thresholds operate on the bounded display buffer. They made
	# bright book covers and windows bloom like light sources in the rain.
	env.glow_enabled = bool(q.get("bloom", true)) and RenderingServer.get_current_rendering_method() != "gl_compatibility"
	post_mat.set_shader_parameter("sharp", float(q.get("sharpen", 0.0)))
	sun.shadow_enabled = int(q.get("shadow_size", 2048)) > 0
	_moon_reach = false
	_shadow_reach(false, true)
	var vp := get_viewport()
	if vp and DisplayServer.get_name() != "headless":
		RenderingServer.directional_shadow_atlas_set_size(int(q.get("shadow_size", 2048)), true)
		RenderingServer.directional_soft_shadow_filter_set_quality(int(q.get("shadow_filter", 2)))


## The one light's shadow maps: the day's splits and distance by tier, or one square map for the Moon.
func _shadow_reach(moon: bool, again := false) -> void:
	if moon == _moon_reach and not again:
		return
	_moon_reach = moon
	var splits := 1 if moon else int(_q.get("shadow_splits", 4))
	var far := float(_q.get("shadow_distance", 200.0))
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL if splits == 1 \
		else DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS if splits >= 4 else DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun.directional_shadow_max_distance = minf(far, MOON_SHADOW_M) if moon else far
	# on high four fine maps meet without a seam to be seen, and to mix two of them costs 1-4 % of a frame
	sun.directional_shadow_blend_splits = str(_q.get("name", "high")) != "high"
	sun.shadow_normal_bias = 2.4 if splits == 2 else 1.2      # (two maps for it all: the far one's texels striped paths and meadows)


# ---- clock --------------------------------------------------------------------------------------------------------

## Journey clock in seconds (the web's playTime): one day = 1440 s, noon at 165 s, sunset 525 s.
func set_time(seconds: float) -> void:
	time = seconds
	_snap = true
	_ready_w = false


## Hour of a 24 h day on the journey clock: 6 sunrise, 12 noon, 18 sunset.
func set_hour(h: float) -> void:
	# like the web's journey_sun_offset: the clock offset moves, play time (and with it the cloud flow) doesn't
	var angle := (h - 6.0) / 12.0 * PI
	clock_offset = (angle - 0.85) * 1440.0 / TAU - time
	_snap = true


func hour() -> float:
	var angle := 0.85 + (time + clock_offset) * TAU / 1440.0
	return fposmod(angle / PI * 12.0 + 6.0, 24.0)


func set_weather(w: Dictionary) -> void:
	if w.has("rain"):
		_rain_target = clampf(float(w["rain"]), 0.0, 1.0)
	if w.has("rainAt"):
		_rain_target = 1.0 if w["rainAt"] else 0.0
	if w.has("cloud"):
		_cloud_override = null if w["cloud"] == null else clampf(float(w["cloud"]), 0.0, 1.0)


func set_cue(fields, x := 0.0, z := 0.0, radius := 300.0) -> void:
	_cue = CUES.get(fields) if fields is String else fields
	_cue_x = x; _cue_z = z; _cue_r = maxf(radius, 1.0)


func clear_cue() -> void:
	_cue = null


func set_eclipse(age) -> void:
	_eclipse_age = age


func flash(color = Color.WHITE, dur := 0.5) -> void:
	_flash_col = color if color is Color else Color(str(color))
	_flash_dur = maxf(0.05, dur)
	_flash_t = _flash_dur


func _apply_look(settings: Dictionary) -> void:
	set_look(str(G.params.get("look", settings.get("look", "soft"))))


func set_look(name: String) -> void:
	look_name = name if LOOKS.has(name) else "soft"


func set_grade(name: String) -> void:
	_grade_force = name if GRADES.has(name) else ""


## Story hook (flowers_beats.gd grey return, web GRADES.storyGrey): the look's sun grade eased toward `grade` by k (0..1).
func set_custom_grade(grade: Dictionary, k: float) -> void:
	_custom = grade
	custom_k = clampf(k, 0.0, 1.0) if not grade.is_empty() else 0.0


# ---- frame --------------------------------------------------------------------------------------------------------

func _measure_draw(seconds: float) -> void:
	if _upscale and not get_window().has_focus():   # behind another window the system slows the frames down
		_frame_size.reset()
	elif _frame_size.sample(seconds):
		_set_view_size(_frame_size.resolution())


func _process(dt: float) -> void:
	# A capture or frame probe can issue multiple draws per simulation
	# step. Keep its requested resolution for repeatable comparisons.
	if _frame_size and not G.params.has("offscreen"):
		if G.mode == "play" or G.mode == "talk":
			var now := Time.get_ticks_usec()
			if _draw_usec:
				_measure_draw((now - _draw_usec) * 0.000001)
			_draw_usec = now
		elif _draw_usec:
			_draw_usec = 0
			_frame_size.reset()
	if G.mode != "menu":
		time += dt
	_update(dt)


static func _front(x: float, z: float, t: float) -> float:
	return 0.56 * sin(x * 0.00215 + z * 0.0012 + t * 0.0115 - 0.87) + 0.31 * sin(x * 0.0039 - z * 0.0015 + t * 0.0075 + 0.4) + 0.18 * cos(z * 0.006 + t * 0.016 + x * 0.0008)


func _focus() -> Vector3:
	var p = G.sys("player")
	if p and "pos" in p:
		return p.pos   # web journeyWeather: the weather where she is (G.player.pos)
	var cam := get_viewport().get_camera_3d() if get_viewport() else null
	return cam.global_position if cam else Vector3.ZERO


func _advance_sky(dt: float) -> void:
	if _hold_h >= 0.0:
		clock_offset = ((_hold_h - 6.0) / 12.0 * PI - 0.85) * 1440.0 / TAU - time
	var angle := 2.69 + 0.015 * sin(time / 60.0) if lake_scene else 0.85 + (time + clock_offset) * TAU / 1440.0
	var desired := Vector3(cos(angle), (0.8 if lake_scene else DAY_ARC) * sin(angle), 0.42).normalized()
	var follow := 1.0 - exp(-maxf(dt, 0.0) * 0.54)
	sun_dir = desired if _snap else sun_dir.lerp(desired, follow).normalized()
	if _eclipse_age == null:
		var ma := angle + PI + MOON_LEAD
		var night_moon := Vector3(cos(ma), MOON_ARC * sin(ma), MOON_TILT).normalized()
		moon_dir = night_moon if _snap or _moon_snap else moon_dir.lerp(night_moon, follow).normalized()
		_moon_snap = false
		_snap = false
		return
	_snap = false
	_moon_snap = true   # back on its night path at once when the eclipse ends
	var age := float(_eclipse_age)
	var signed := 0.077 * (1.0 - smoothstep(0.0, 15.0, age)) if age < 15.0 else (0.0 if age < 19.0 else -0.077 * smoothstep(19.0, 36.0, age))
	var tangent := Vector3.UP.cross(sun_dir).normalized()
	moon_dir = (sun_dir + tangent * signed).normalized()


static func _sun_visible(d: float) -> float:
	var r := 0.025
	var R := 0.0258
	if d >= r + R:
		return 1.0
	if d <= R - r:
		return 0.0
	var a := r * r * acos((d * d + r * r - R * R) / (2.0 * d * r)) + R * R * acos((d * d + R * R - r * r) / (2.0 * d * R)) - 0.5 * sqrt((-d + r + R) * (d + r - R) * (d - r + R) * (d + r + R))
	return maxf(0.0, 1.0 - a / (PI * r * r))


func _weather(dt: float) -> void:
	var p := _focus()
	var eclipse := 0.0
	if _eclipse_age != null:
		eclipse = 1.0 - _sun_visible(acos(clampf(moon_dir.dot(sun_dir), -1.0, 1.0)))
	weather["eclipse"] = eclipse
	weather["night"] = 1.0 - smoothstep(-0.14, 0.14, sun_dir.y)
	weather["sunlight"] = (1.0 - weather["night"]) * (1.0 - 0.95 * eclipse)
	var f := _front(p.x, p.z, time)
	var rain := smoothstep(0.5, 0.88, f)
	var skyk := smoothstep(-0.63, 0.73, f)
	var span := clampf((f + 1.0) / 2.05, 0.0, 1.0)
	var fields := _fields   # scratch, filled in place (no per-frame allocation)
	fields["cover"] = 0.13 + 0.6 * pow(span, COVER_POW)
	fields["rain"] = rain
	fields["warmth"] = 0.17 + 0.38 * (1.0 - skyk)
	fields["wind"] = 0.8 + 0.76 * skyk + 0.32 * rain
	if lake_scene and clearing > 0.0:
		# the approaching front opens a window over the western horizon (web lakeScene)
		fields["cover"] = lerpf(fields["cover"], minf(fields["cover"], 0.31), clearing)
		fields["rain"] = rain * (1.0 - clearing)
		fields["warmth"] = lerpf(fields["warmth"], 0.74, clearing)
	fields["warmth"] = maxf(fields["warmth"], (1.0 - smoothstep(0.03, 0.55, sun_dir.y)) * (1.0 - weather["night"]))
	var blend := 0.0
	if _cue != null:
		blend = 1.0 - smoothstep(_cue_r * 0.6, _cue_r, Vector2(p.x - _cue_x, p.z - _cue_z).length())
	var a := 1.0 - exp(-maxf(0.0, dt) * 0.33) if _ready_w else 1.0
	for k in fields:
		var target: float = lerpf(fields[k], float(_cue.get(k, fields[k])) if _cue != null else fields[k], blend)
		weather[k] = lerpf(weather[k], target, a)
	_ready_w = true


static func _osc(s: float, period: float, off: float) -> float:
	return sin(s / period + off) - sin(off)


func _cloud_field(t: float, cover_w: float, rainfall: float) -> Vector4:
	var wa := _osc(t, 86.0, 0.28)
	var wb := _osc(t, 147.0, 1.12)
	# the wind carries them some five metres a second, slower and faster in turn
	_flow = Vector4(4.20 * t + 114.0 * wa + 66.0 * wb, 1.80 * t + 138.0 * _osc(t, 104.0, 0.95), _flow.z, 0.0)
	RenderingServer.global_shader_parameter_set("mv_cloud_flow", _flow)
	var moisture: float = clampf(maxf(cover_w, rainfall * 0.9), 0.0, 1.0) if _cloud_override == null else float(_cloud_override)
	var growing := 0.5 + 0.5 * sin(t / 76.0 + 0.30 * sin(t / 191.0) - 0.40)
	var transition := sin(PI * moisture)
	var cover := clampf(moisture + 0.074 * (growing - 0.30) * transition, 0.0, 1.0)
	var sheet := clampf(0.12 + 0.57 * cover + 0.25 * rainfall + 0.10 * growing, 0.0, 1.0)
	var ext := 0.72 + 0.38 * cover + 0.24 * rainfall + 0.10 * growing
	# the sheltered plateau warms the air over the roofs; winds displace this dry pocket, a wet front closes it
	var dry := 1.0 - smoothstep(0.46, 0.80, maxf(cover, rainfall))
	RenderingServer.global_shader_parameter_set("mv_cloud_pocket", Vector4(CITY.x + 23.0 * sin(t / 83.0 + 0.42) + 11.0 * sin(t / 151.0),
		CITY.y + 17.0 * sin(t / 101.0 - 0.62) + 9.0 * sin(t / 49.0), (0.22 + 0.05 * growing) * dry, 1.04 - 0.12 * growing))
	# a clear day keeps more open sky (r18): the threshold rises by up to .07 below cover .55; grey and wet skies as before
	var fair := 0.07 * (1.0 - smoothstep(0.25, 0.55, cover)) * float(LOOKS[look_name].get("sky", 0.0))
	# rain closes the last gaps
	return Vector4(0.70 - 0.52 * cover - 0.07 * rainfall + fair, sheet, ext, fmod(t * 0.0019, 1.0))


## A colour of the clouds ("lit" the crown, "mid", "sh" the shade, "belly" the foot, "rim" light through a thin edge) for a
## sun height, drained by a grey deck and dimmed by the eclipse.
static func cloud_col(row: String, sun_y: float, overcast: float, eclipse := 0.0) -> Vector3:
	var c: Vector3 = DayKeys.at(row, sun_y)
	c = c.lerp(SLATE * (c.dot(LUM) * float(GREY_CLOUD[row])), overcast)
	return c * Vector3.ONE.lerp(ECLIPSE_DIM, eclipse * 0.92)


static func _root(v: Vector3) -> Vector3:
	return Vector3(sqrt(v.x), sqrt(v.y), sqrt(v.z))


static func _lin(c: Color, k := 1.0) -> Vector3:
	var l := c.srgb_to_linear()
	return Vector3(l.r, l.g, l.b) * k


func _grade_mix(a: Dictionary, b: Dictionary, t: float) -> Dictionary:
	for k in a:
		var va = a[k]
		if va is Array:
			if not (_g.get(k) is Array) or _g[k].size() != 3:
				_g[k] = [0.0, 0.0, 0.0]
			for i in 3:
				_g[k][i] = lerpf(float(va[i]), float(b[k][i]), t)
		else:
			_g[k] = lerpf(float(va), float(b[k]), t)
	return _g


## Inverse of the scale stored by the main view and its reflection cameras.
func scene_gain() -> float:
	return 1.0 / maxf(env.tonemap_exposure, 0.001) if env else 1.0


## How deep a point lies in the City of Magic's streets: 0 on the roofs and outside the walls .. 1.
static func in_streets(at: Vector3) -> float:
	var off := Vector2((at.x - CITY.x) / 235.0, (at.z - CITY.y) / 158.0).length()
	return (1.0 - smoothstep(0.82, 1.12, off)) * (1.0 - smoothstep(46.0, 64.0, at.y))


## How high the cloud deck hangs (m) under a sky this overcast.
static func cloud_deck(overcast: float) -> float:
	return lerpf(CLEAR_CLOUD_BASE, GREY_CLOUD_BASE, overcast)


## How far its crowns stand over that base (m).
static func cloud_depth(overcast: float) -> float:
	return lerpf(CLEAR_CLOUD_DEPTH, GREY_CLOUD_DEPTH, overcast)


func _update(dt: float) -> void:
	if not env:
		return
	var jump := _snap or not _ready_w
	if jump:
		clouds.renew()
	_advance_sky(dt)
	_weather(dt)
	_rain = lerpf(_rain, maxf(_rain_target, weather["rain"]), 1.0 - exp(-0.8 * dt)) if dt > 0.0 and not jump else maxf(_rain_target, weather["rain"])
	var look: Dictionary = LOOKS[look_name]
	var night: float = weather["night"]
	var ecl: float = weather["eclipse"]
	var sunlight: float = weather["sunlight"]
	var warmth: float = weather["warmth"]
	var overcast := maxf(_rain, smoothstep(0.40, 0.90, weather["cover"]))
	var dark := maxf(night, ecl * 0.88)
	var shape := _cloud_field(time, weather["cover"], _rain)
	var cloud_base := cloud_deck(overcast)
	var cloud_top := cloud_base + cloud_depth(overcast)
	# over a grey deck the sun shines: neither the light nor the clouds' colours are grey there
	var cam := get_viewport().get_camera_3d() if get_viewport() else null
	var high_air := smoothstep(cloud_top - 5.0, cloud_top + 20.0, cam.global_position.y if cam else 0.0)
	var under := overcast * (1.0 - high_air)
	var wet := _rain * (1.0 - high_air)
	RenderingServer.global_shader_parameter_set("mv_cloud_depth", cloud_top - cloud_base)
	RenderingServer.global_shader_parameter_set("mv_cloud", Vector4(shape.x, cloud_base, lerpf(0.734, 0.785, overcast) * (1.0 - ecl), 1.0 if _q.get("cloud_shadows", true) else 0.0))
	clouds.put("cloud_shape", shape)
	clouds.put("cloud_piles", shape.x > 0.33 or cam == null or cam.global_position.y > cloud_base)   # a closed deck hides the piles over it
	# the showers one sees from afar: the fronts' waves (_front) under a sky grey enough to rain
	var curtains := smoothstep(0.15, 0.60, under) * (1.0 - 0.8 * ecl)
	clouds.put("rain_front", Vector4(fmod(time * 0.0115 - 0.87, TAU), fmod(time * 0.0075 + 0.4, TAU), fmod(time * 0.016, TAU), curtains))
	clouds.put("rain_cue", Vector4(_cue_x, _cue_z, 1.0 / maxf(_cue_r, 1.0), float(_cue.get("rain", 0.0))) if _cue != null else Vector4.ZERO)
	# sun / key light
	var sc := _lin(SUN_TINT)
	sc.x *= 1.0 + warmth * 0.15; sc.y *= 1.0 - warmth * 0.035; sc.z *= 1.0 - warmth * 0.18
	# the low sun: gold, then coral, over a violet shade (day_keys.gd)
	var eve := DayKeys.evening(sun_dir.y) * (1.0 - 0.85 * overcast) * (1.0 - ecl)
	sc *= Vector3.ONE.lerp(DayKeys.at("sun", sun_dir.y), eve)
	sc = sc.lerp(Vector3(0.92, 1.0, 1.10) * sc.dot(LUM), under * 0.8)   # through a grey deck it comes cool
	var intensity := SUN_INTENSITY * (1.0 - under * 0.40 - wet * 0.16) * sunlight * float(look["key"])
	# the light never falls flatter than KEY_LOW: shadows five times as long as a thing is high, and the fields between
	# them still in the evening light
	var key_dir := Vector3(sun_dir.x, maxf(sun_dir.y, KEY_LOW), sun_dir.z).normalized()
	# by night the key is the Moon: cool, faint, from its side of the sky, dimmed by the cloud cover. The one light
	# hands over by weight (the sun's dusk light below the horizon fades as the moonlight comes in), so the shadows
	# swing over in the late dusk while both are weak; by day moon_k is 0 and the key is the sun exactly as before.
	moon_k = night * smoothstep(-0.02, 0.10, moon_dir.y) if _eclipse_age == null else 0.0
	# the giants on the horizon grow and shrink a little with the weather
	banks.follow(sun_dir.lerp(moon_dir, smoothstep(0.8, 1.0, moon_k)), clampf(shape.x, 0.52, 0.70), jump)
	# its light is weaker low in the sky (more air) and while the dusk is still bright
	var moon_i := MOON_INTENSITY * moon_k * night * smoothstep(0.0, 0.35, moon_dir.y) * (1.0 - overcast * 0.7) * float(look["key"])
	var w := 0.0
	if moon_i > 0.0:
		w = moon_i / (moon_i + intensity)
		var mk := Vector3(moon_dir.x, maxf(moon_dir.y, 0.06), moon_dir.z).normalized()
		key_dir = key_dir.lerp(mk, w).normalized()
		sc = sc.lerp(_lin(MOON_TINT), w)
		intensity += moon_i
	sun.look_at_from_position(Vector3.ZERO, -key_dir, Vector3.UP if absf(key_dir.y) < 0.99 else Vector3.FORWARD)
	# a Light3D colour is sRGB (Godot converts it to linear for the lights), sc is linear like mv_sun_col: encode it, or
	# the key turns warmer and more saturated than the web's (1.08, .90, .75 read as 1.18, .78, .52)
	sun.light_color = Color(sc.x, sc.y, sc.z).linear_to_srgb()
	sun.light_energy = intensity / PI
	sun.visible = true
	# the sun's shadows fade out while the key swings over, then the Moon's fade in
	_shadow_reach(w > 0.5)
	sun.shadow_opacity = absf(1.0 - 2.0 * w)
	sun.shadow_enabled = intensity > 0.02 and int(_q.get("shadow_size", 2048)) > 0
	RenderingServer.global_shader_parameter_set("mv_sun_dir", sun_dir)
	RenderingServer.global_shader_parameter_set("mv_sun_col", sc * intensity)
	# ambient (hemisphere intensity as web sky.js)
	# clouds soften the direct key but open up the sky fill; rain dims both
	var fill := 0.755 + 0.38 * under - 0.22 * wet
	var hemi := (fill + (1.0 - fill) * dark) * (1.0 - 0.67 * dark) * (1.0 + (float(look["fill"]) - 1.0) * (1.0 - dark) * (1.0 - under))
	var shade := Vector3.ONE.lerp(DayKeys.at("fill", sun_dir.y), eve)
	RenderingServer.global_shader_parameter_set("mv_hemi_sky", _lin(HEMI_SKY, hemi) * shade)
	RenderingServer.global_shader_parameter_set("mv_hemi_gnd", _lin(HEMI_GND, hemi) * shade)
	RenderingServer.global_shader_parameter_set("mv_shadow_tint", SHADOW_TINT.lerp(SHADOW_TINT_GREY, overcast).lerp(SHADOW_TINT_NIGHT, dark))
	RenderingServer.global_shader_parameter_set("mv_bounce", BOUNCE)
	RenderingServer.global_shader_parameter_set("mv_light", Vector4(hemi, 1.0, 1.0, 1.0 - overcast * 0.6))
	# the low sun's colours: by the sun's height, not by `warmth` (a clear noon is warm too), or by a story cue that asks
	# for evening light
	var dusk := maxf(1.0 - smoothstep(0.10, 0.34, sun_dir.y), smoothstep(0.62, 0.90, warmth)) * (1.0 - night)
	RenderingServer.global_shader_parameter_set("mv_sky", Vector4(night, dusk, overcast, ecl))
	RenderingServer.global_shader_parameter_set("mv_moon", Vector4(moon_dir.x, moon_dir.y, moon_dir.z, ecl))
	RenderingServer.global_shader_parameter_set("mv_wind", Vector4(0.86, 0.5, float(weather["wind"]), time))
	# fog: the camera's air
	var fog := _lin(FOG, 1.05)
	fog = fog.lerp(GREY_AIR * lerpf(1.0, WET_DOME, wet), under)
	fog = fog.lerp(Vector3(0.095, 0.144, 0.205), dark * 0.89)
	fog = fog.lerp(Vector3(0.62, 0.75, 0.86), float(look["haze"]) * (1.0 - dark) * (1.0 - overcast * 0.6))
	# clear air (r17): the clear day's distance takes the sky's own horizon blue, not a milky grey
	fog = fog.lerp(_lin(SKY_HOR), float(look.get("blue", 0.0)) * (1.0 - dark) * (1.0 - overcast))
	# in the evening and by night the dome's own skyline, so the far land and the sky meet
	var low_sun := DayKeys.at("low_sun", sun_dir.y)
	var low_away := DayKeys.at("low_away", sun_dir.y)
	var skyline := low_sun.lerp(low_away, 0.75)
	fog = fog.lerp(skyline * Vector3(0.80, 0.84, 0.92), eve)
	# each land has its own air: thin over the paddies' hill, thick and blue in the fen, green under the old cedars
	if _lands == null and G.has_sys("regions"):
		_lands = G.sys("regions")
	var local: Vector4 = _lands.breath if _lands else Vector4.ONE
	fog *= Vector3(local.y, local.z, local.w)
	# a grey or wet day keeps the round 17 air (GREY_FOG); the clear day's is thinner (LOOKS fog)
	var look_fog := lerpf(float(look["fog"]), GREY_FOG, overcast) if float(look.get("sky", 0.0)) > 0.0 else float(look["fog"])
	var fog_d := 0.37 / 1000.0 * (0.74 + overcast * 0.85 + _rain * 1.23) * (1.0 + (look_fog - 1.0) * (1.0 - dark)) * local.x
	RenderingServer.global_shader_parameter_set("mv_fog_col", fog)
	env.fog_light_color = Color(fog.x, fog.y, fog.z).linear_to_srgb()   # sRGB, as the light colour above
	# the web adds aerial perspective (x2.4 of the fog amount past 40-100 m) on top of the height fog: folded in here
	env.fog_density = fog_d * 2.2
	# the world's look shaders draw this air with the web's near fade (look.gdshaderinc mv_air: no haze in the first
	# 15 m, the aerial share from 40 m, the same fog as here past 100 m); the environment's fog stays for the others
	air = Vector4(key_dir.x, key_dir.y, key_dir.z, fog_d)
	RenderingServer.global_shader_parameter_set("mv_fog", air)
	if _mirror == null and G.has_sys("water"):
		_mirror = G.sys("water").get("mirror")
	if _mirror:
		air_clip = float(_mirror.level) - float(_mirror.CLIP_FOG_DEPTH)
		RenderingServer.global_shader_parameter_set("mv_fog_clip", air_clip)
	env.fog_height = -20.0
	env.fog_height_density = 0.0
	# sky colours (web skydome FRAG_LOW at the camera, veil 0)
	var zen := _lin(SKY_ZEN, 1.05).lerp(Vector3(0.035, 0.26, 0.65), high_air * 0.63)
	var wet_dome := lerpf(1.0, WET_DOME, wet)
	zen = zen.lerp(GREY_ZEN * wet_dome, under * 0.94)
	var clear_k := float(look.get("sky", 0.0)) * (1.0 - overcast)
	zen = zen.lerp(CLEAR_ZEN, clear_k * (1.0 - high_air * 0.5))
	var hor := _lin(SKY_HOR, 1.15).lerp(CLEAR_HOR, clear_k)
	hor = hor.lerp(GREY_HOR * wet_dome, overcast * 0.94 * (1.0 - high_air * 0.92))
	# the low sun's dome takes over (day_keys.gd), down into the night; the eclipse darkens the day's
	RenderingServer.global_shader_parameter_set("mv_eve_sun", Vector4(sqrt(low_sun.x), sqrt(low_sun.y), sqrt(low_sun.z), eve))
	RenderingServer.global_shader_parameter_set("mv_eve_away", _root(low_away))
	RenderingServer.global_shader_parameter_set("mv_eve_high_sun", _root(DayKeys.at("high_sun", sun_dir.y)))
	RenderingServer.global_shader_parameter_set("mv_eve_high_away", _root(DayKeys.at("high_away", sun_dir.y)))
	var dark_sky := maxf(night, ecl * 0.96)
	zen = zen.lerp(Vector3(0.018, 0.036, 0.068), dark_sky * 0.97).lerp(DayKeys.at("zen", sun_dir.y), eve)
	hor = hor.lerp(Vector3(0.095, 0.125, 0.179).lerp(Vector3(0.31, 0.21, 0.15), ecl), dark_sky * 0.88).lerp(skyline, eve)
	sky_mat.set_shader_parameter("zen_col", zen)
	sky_mat.set_shader_parameter("hor_col", hor)
	RenderingServer.global_shader_parameter_set("mv_zen", zen)
	RenderingServer.global_shader_parameter_set("mv_hor", hor)
	# r19 clear painted air (render/look.gdshaderinc mv_air): the land melts into this horizon with distance, on a clear
	# day and at dusk; a grey day keeps its own fog, the night none
	# the haze a little more saturated and a touch darker than the dome's horizon (PAINT_SAT, PAINT_V): a clear blue
	# under the sky, not a white
	var hl := hor.dot(Vector3(0.2126, 0.7152, 0.0722))
	var pc := (hor + (hor - Vector3(hl, hl, hl)) * PAINT_SAT).max(Vector3.ZERO) * PAINT_V
	# (a misty land keeps more of its own fog on a clear day, in its own colour)
	paint = Vector4(float(look.get("paint", 0.0)) * (1.0 - overcast) * (1.0 - dark) * (1.0 - 0.9 * clampf(local.x - 1.0, 0.0, 1.0)), pc.x, pc.y, pc.z)
	RenderingServer.global_shader_parameter_set("mv_paint", paint)
	for k: String in GREY_CLOUD:
		sky_mat.set_shader_parameter("cloud_" + k, cloud_col(k, sun_dir.y, under, ecl) * lerpf(1.0, WET_CLOUD, wet))
	sky_mat.set_shader_parameter("bank_k", 1.0 - smoothstep(0.5, 0.95, under))   # a closed deck hides the giants
	sky_mat.set_shader_parameter("sun_vis", 1.0 - ecl)
	# flash
	_flash_t = maxf(0.0, _flash_t - dt)
	var fk := pow(_flash_t / _flash_dur, 2.0) if _flash_t > 0.0 else 0.0
	sky_mat.set_shader_parameter("flash", Vector3(_flash_col.r, _flash_col.g, _flash_col.b) * fk * 0.8)
	post_mat.set_shader_parameter("flash", Vector3(_flash_col.r, _flash_col.g, _flash_col.b) * fk * 0.45)
	# down in the City of Magic's streets hardly any sky is seen: they stay dim canyons, but the eye opens a little and one
	# can read them, by night a little more
	var street := in_streets(cam.global_position) if cam else 0.0
	# out in the night dim things lose their hue; in a lamplit room they keep it, and most of it in a lamplit street
	var out := cam != null and Hearths.room_at(cam.global_position) < 0
	_night_eye = lerpf(_night_eye, dark * NIGHT_EYE * (1.0 - 0.6 * street) if out else 0.0, 1.0 - exp(-2.5 * dt) if _exp >= 0.0 and dt > 0.0 else 1.0)
	# exposure (eye adaptation), tone curve, bloom
	var target := (1.0 - 0.04 * sunlight * (1.0 - 0.4 * overcast)) * (1.0 + 0.09 * dark) * exposure * (1.0 - _rain * 0.035) * (1.0 + (0.24 + 0.30 * dark) * street)
	_exp = target if _exp < 0.0 or dt <= 0.0 else lerpf(_exp, target, 1.0 - exp(-1.8 * dt))
	post_mat.set_shader_parameter("tone_exp", _exp * float(look["exp"]) * scene_gain())
	post_mat.set_shader_parameter("tone_ct", float(look["ct"]))
	env.glow_hdr_threshold = lerpf(6.0, 1.0, dark)   # by day only the sun, glints and lamps bloom, never a cloud
	env.glow_intensity = lerpf(0.22, 0.49, dark) * float(look["bloom"])
	env.glow_bloom = 0.0
	env.volumetric_fog_albedo = Color(fog.x, fog.y, fog.z).lightened(0.5)
	env.volumetric_fog_density = 0.0035 * minf(1.0, float(look["shafts"])) * (1.0 - overcast * 0.91) * (1.0 - night)
	# grade: sun → dusk → night of the chosen look
	var twilight := 0.51 * (1.0 - smoothstep(-0.035, 0.36, sun_dir.y))
	var phase := maxf(twilight, maxf(night, 0.8 * ecl))
	var g: Dictionary
	if _grade_force != "":
		g = _grade_mix(GRADES[_grade_force], GRADES[_grade_force], 0.0)
	elif custom_k > 0.0:
		g = _grade_mix(GRADES[look["sun"]], GRADES[look["sun"]], 0.0)
		for k in _custom:
			if not g.has(k):
				continue
			if g[k] is Array:
				for i in 3:
					g[k][i] = lerpf(float(g[k][i]), float(_custom[k][i]), custom_k)
			else:
				g[k] = lerpf(float(g[k]), float(_custom[k]), custom_k)
	elif phase < 0.5:
		g = _grade_mix(GRADES[look["sun"]], GRADES[look["dusk"]], smoothstep(0.05, 0.5, phase))
	else:
		g = _grade_mix(GRADES[look["dusk"]], GRADES[look["night"]], smoothstep(0.5, 0.92, phase))
	post_mat.set_shader_parameter("lift", Vector3(g["lift"][0], g["lift"][1], g["lift"][2]))
	post_mat.set_shader_parameter("gain", Vector3(g["gain"][0], g["gain"][1], g["gain"][2]))
	post_mat.set_shader_parameter("sh_tint", Vector3(g["sh"][0], g["sh"][1], g["sh"][2]))
	post_mat.set_shader_parameter("vig_col", Vector3(g["vigCol"][0], g["vigCol"][1], g["vigCol"][2]))
	for k in ["sat", "vib", "knee", "contrast", "vig"]:
		post_mat.set_shader_parameter(k, g[k])
	# a grey or rainy day (r17): the saturated grade eases off, so wet grass reads deep green, not vivid
	var grey := overcast * (1.0 - dark)
	# (r19: toward the round 18 grey-day values themselves, GREY_GRADE, now that the clear day's grade is calmer)
	post_mat.set_shader_parameter("vib", lerpf(float(g["vib"]), GREY_GRADE[1], grey))
	post_mat.set_shader_parameter("sat", lerpf(float(g["sat"]), GREY_GRADE[0], grey))
	post_mat.set_shader_parameter("mid_lift", g["midLift"])
	post_mat.set_shader_parameter("hi_roll", g["hiRoll"])
	post_mat.set_shader_parameter("tone_pow", g.get("pow", 1.0))
	post_mat.set_shader_parameter("night_eye", _night_eye)
	post_mat.set_shader_parameter("tone_sat", lerpf(float(look["sat"]), minf(float(look["sat"]), GREY_SAT), grey))
	var vh := float(get_viewport().get_visible_rect().size.y) if get_viewport() else 1080.0
	RenderingServer.global_shader_parameter_set("mv_look", Vector4(1.35, float(_q.get("outline_far", 38.0)), vh, fmod(time, 1000.0)))
	var is_night := night > 0.5
	if is_night != _was_night:
		_was_night = is_night
		G.emit("sky:night", is_night)
	info["hour"] = hour()
	info["night"] = night
	info["dusk"] = dusk
	info["eclipse"] = ecl
	info["overcast"] = overcast
	info["sunlight"] = sunlight
	info["exposure"] = _exp
	info["phase"] = phase
	info["cover"] = weather["cover"]
	info["rain"] = _rain
	info["sun_dir"] = sun_dir
	info["moon_dir"] = moon_dir
	info["moon"] = moon_k
	info["key"] = intensity
	info["look"] = look_name
