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
##   cloud_v(sun_y) / cloud_col(row, v, night)      the cloud palette by the hour (docs/systems/sky.md)
##   sun, env, world_env, info                      nodes and read-only numbers for tests
## Events: emits "sky:night" (bool) when night starts / ends.

const SUN_INTENSITY := 3.45
const SUN_LAYER := 1 << 16            # render layer 17: the sun (light layers follow the camera's cull mask)
const MIRROR_LIGHT_LAYER := 1 << 15   # render layer 16: lights only the water mirror sees (never the 3D view)
const CLEAR_CLOUD_BASE := 112.0
const CITY := Vector2(-2160.0, -520.0)   # the City of Magic's dry pocket in the cloud deck (web cloud-field.js)
const DAY_ARC := 0.5

# sunlit palette keys of web atmo.js (veil 0 everywhere in web 2.1: the VEIL sits at 100000)
const SKY_ZEN := Color8(0x28, 0x8b, 0xc9)
const SKY_HOR := Color8(0x7b, 0xcd, 0xe7)
# the clear day's dome in the soft look (r18, LOOKS "sky"): a deeper zenith and a horizon of light cyan-blue at a lower
# luminance than the web's (its pale 0x7bcde7 x1.15 read white once the clouds and the haze met it), linear
const CLEAR_ZEN := Vector3(0.010, 0.150, 0.560)
const CLEAR_HOR := Vector3(0.115, 0.500, 0.820)
# a grey or rainy day keeps the round 17 grade's air and AgX saturation (the soft look's clear day goes further)
const GREY_FOG := 0.75
const GREY_SAT := 1.12
const FOG := Color8(0x77, 0xab, 0xc1)
const SUN_TINT := Color8(0xff, 0xf5, 0xeb)
const HEMI_SKY := Color8(0xe0, 0xe9, 0xfa)
const HEMI_GND := Color8(0xa7, 0x9b, 0x8c)
# the clouds through the day: web atmo.js rows cloudLit / cloudSh ([sRGB key, gain]) at its keys v = 0 sunlit, .38
# early dusk, .72 deep dusk, then night. Web 2.1 only ever shows the sunlit column (veil 0) and dims it by night
# (NIGHT_DIM), so its night clouds stay daylit white. Here the dusk keys follow the sun's height (CLOUD_V_SUN) at
# CLOUD_DUSK_K strength (this sky stays bluer at dusk than the web's veil dusk), and the night key comes in with the
# same `night` that darkens the sky. The night key is a blue-grey of the web's night hue (its 0x34447e / 0x0e1430 sit
# under a ~10x darker sky and read as indigo blots here) at the luminance of the web's night clouds (its sunlit column
# x NIGHT_DIM: lit 0.379, shade 0.127 linear; the gains 4.29 / 11.06 bring 0x46556a / 0x151c29 there): moonlit
# crowns over bellies, as bright as the web's night sky.
const PAL_V := [0.0, 0.38, 0.72]
const CLOUD_LIT := [[Color8(0xff, 0xff, 0xff), 1.25], [Color8(0xff, 0xd6, 0xa8), 1.2], [Color8(0xff, 0xa0, 0x8e), 1.064], [Color8(0x46, 0x55, 0x6a), 4.29]]
const CLOUD_SH := [[Color8(0x8f, 0xae, 0xd1), 1.0], [Color8(0x9d, 0x8c, 0xb5), 0.95], [Color8(0x5e, 0x46, 0x82), 0.896], [Color8(0x15, 0x1c, 0x29), 11.06]]
const CLOUD_DUSK_K := 0.5
const CLOUD_V_SUN := [0.30, 0.16, 0.0]   # sun height at v = 0, .38, .72 (about 16.4 h, 17.3 h, 18 h; mirrored at dawn)
const NIGHT_DIM := Vector3(0.24, 0.31, 0.42)   # render/sky.gdshader dims the clouds by night x this (web journey night)
# the night Moon (docs/systems/sky.md "The Moon"): a waxing gibbous on a low arc. Its day angle runs MOON_LEAD ahead
# of the point opposite the sun, so it stands ~6° up in the east-south-east at sunset, culminates ~32° up in the
# south-south-east and sets at ~4.5 h. At the story's night hour of episode two (angle 4.2, ~22 h) it stands exactly
# where the web's moon billboard stood (web mages-beats MOON_DIR (.22, .52, .83)).
const MOON_LEAD := 0.40
const MOON_ARC := 0.263
const MOON_TILT := 0.42
const MOON_TINT := Color8(0x8a, 0xb0, 0xff)   # cool moonlight (sRGB)
# the key at full moonlight (the sun's SUN_INTENSITY 3.45). 0 since round 9: the web 2.1 land has no night key (its
# atmo.js moonKey row is 0 at Veil 0), and at .2 the city at 22.5 h came out 2-3x brighter and bluer than the web's
# (walls blue-white, trees glowing). The Moon lights its clouds only; the hand-over below stays for a moonlit land.
const MOON_INTENSITY := 0.0
# the shade's sky fill (r17: luminous and cool by day); by night the round 15 tint, so lamp-lit rooms stay warm
const SHADOW_TINT := Vector3(0.96, 1.18, 1.6)
const SHADOW_TINT_NIGHT := Vector3(0.80, 0.98, 1.16)
const BOUNCE := Vector3(0.32, 0.27, 0.23)

## web post.js GRADES (soft_* = default look) and LOOKS
const GRADES := {
	"neutral": {"lift": [0, 0, 0], "gain": [1, 1, 1], "sh": [1, 1, 1], "sat": 1.0, "vib": 0.0, "knee": 0.0, "contrast": 1.0, "midLift": 0.0, "vig": 0.0, "vigCol": [1, 1, 1], "hiRoll": 0.0, "pow": 1.0},
	"sun": {"lift": [0.0, 0.002, 0.008], "gain": [1.005, 1.0, 0.995], "sh": [0.98, 0.995, 1.03], "sat": 1.49, "vib": 0.65, "knee": 0.14, "contrast": 1.22, "midLift": 0.07, "vig": 0.12, "vigCol": [0.86, 0.9, 0.98], "hiRoll": 0.0, "pow": 1.0},
	"dusk": {"lift": [0.012, 0.0, 0.024], "gain": [1.025, 0.985, 0.96], "sh": [0.99, 0.95, 1.06], "sat": 1.31, "vib": 0.37, "knee": 0.15, "contrast": 1.20, "midLift": 0.04, "vig": 0.18, "vigCol": [0.8, 0.66, 0.86], "hiRoll": 0.0, "pow": 1.0},
	"night": {"lift": [0.0, 0.006, 0.02], "gain": [1.01, 1.0, 0.99], "sh": [0.95, 0.98, 1.08], "sat": 1.09, "vib": 0.13, "knee": 0.16, "contrast": 1.06, "midLift": 0.0, "vig": 0.22, "vigCol": [0.62, 0.68, 0.9], "hiRoll": 0.0, "pow": 1.0},
	"soft_sun": {"lift": [0.0, 0.004, 0.012], "gain": [1.012, 1.0, 0.978], "sh": [0.93, 0.98, 1.12], "sat": 1.28, "vib": 0.95, "knee": 0.3, "contrast": 1.04, "midLift": 0.0, "vig": 0.06, "vigCol": [0.9, 0.94, 1.0], "hiRoll": 0.25, "pow": 1.2},
	"soft_dusk": {"lift": [0.008, 0.004, 0.02], "gain": [1.02, 0.99, 0.965], "sh": [0.95, 0.95, 1.1], "sat": 1.24, "vib": 0.6, "knee": 0.28, "contrast": 1.06, "midLift": 0.02, "vig": 0.12, "vigCol": [0.84, 0.74, 0.9], "hiRoll": 0.3, "pow": 1.12},
	"soft_night": {"lift": [0.004, 0.01, 0.026], "gain": [1.0, 1.0, 1.0], "sh": [0.95, 0.99, 1.08], "sat": 1.08, "vib": 0.2, "knee": 0.18, "contrast": 1.03, "midLift": 0.03, "vig": 0.18, "vigCol": [0.66, 0.72, 0.92], "hiRoll": 0.2, "pow": 1.04},
}
const LOOKS := {
	"soft": {"sun": "soft_sun", "dusk": "soft_dusk", "night": "soft_night", "exp": 1.12, "ct": 1.08, "sat": 1.2, "fog": 0.52, "haze": 0.0, "blue": 0.5, "bloom": 0.9, "key": 1.1, "fill": 1.15, "shafts": 0.4, "sky": 1.0},
	"vivid": {"sun": "sun", "dusk": "dusk", "night": "night", "exp": 1.08, "ct": 1.22, "sat": 1.08, "fog": 1.0, "haze": 0.0, "blue": 0.0, "bloom": 1.0, "key": 1.0, "fill": 1.0, "shafts": 1.0, "sky": 0.0},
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
var post_mat: ShaderMaterial
var post_layer: CanvasLayer
## The 3D picture. The world renders here, not in the root viewport: this SubViewport shares the root's World3D and
## mirrors its current camera every frame. Its 2D buffer is HDR, the engine passes the HDR scene through (linear
## tonemapper) and render/post.gdshader runs the web tone curve + grade on it. The root viewport keeps 2D in sRGB, as
## on the web, so the UI blends as designed, and shows the finished picture under everything (CanvasLayer -100).
## Quality settings for the 3D (scale, MSAA, FXAA, LOD) go to this viewport (Look.apply_quality).
var view: SubViewport
var _view_cam: Camera3D
var _view_layer: CanvasLayer

var _noise: Texture2D
var _cloud3d: ImageTexture3D
var _mirror = null               # systems/water/mirror.gd: its clip height goes to the look shaders (mv_fog_clip)
var air := Vector4()             # what mv_fog last got (key dir, fog_d): the headless renderer cannot read globals back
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
var _ready_w := false
var _was_night := false
var _q := {}
var _snap := true
var _moon_snap := true
var _cloud_keys: Array = []   # CLOUD_LIT, CLOUD_SH in linear RGB
var _cloud_v := -1.0
var _cloud_n := -1.0
var _hold_h := -1.0   # --hour=h: the clock held at h (captures); the save's clock would otherwise take it back
var _g := {}        # lerped grade scratch (no per-frame allocation after the first frame)


func setup() -> void:
	_noise = load("res://render/tex/noise4.png")
	_cloud3d = make_cloud3d()
	_q = G.quality
	var h = G.params.get("hour", "")
	if h != "":
		_hold_h = float(h)
		set_hour(_hold_h)
	if G.params.has("look"):
		look_name = str(G.params["look"]) if LOOKS.has(str(G.params["look"])) else "soft"
	_build()
	apply_quality(G.quality)
	_update(0.0)


## The 48^3 billow volume of the web cloudVolume.js (render/tex/cloud3d.png: 48 slices stacked vertically).
static func make_cloud3d() -> ImageTexture3D:
	var strip: Texture2D = load("res://render/tex/cloud3d.png")
	if strip == null:
		return null
	var img := strip.get_image()
	if img.is_compressed():
		img.decompress()
	img.convert(Image.FORMAT_R8)
	var n := img.get_width()
	var slices: Array[Image] = []
	for z in n:
		slices.append(img.get_region(Rect2i(0, z * n, n, n)))
	var t := ImageTexture3D.new()
	t.create(Image.FORMAT_R8, n, n, n, false, slices)
	return t


func _build() -> void:
	var root: Node = G.world_root if G.world_root else self
	sky_mat = ShaderMaterial.new()
	sky_mat.shader = load("res://render/sky.gdshader")
	sky_mat.set_shader_parameter("noise4", _noise)
	sky_mat.set_shader_parameter("cloud3d", _cloud3d)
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
	# the web's own AgX curve (exposure, log-domain contrast, saturation) runs in render/post.gdshader: the engine
	# passes the HDR picture through (linear) into the 3D view's float 2D buffer
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	env.tonemap_exposure = 1.0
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
	sun.directional_shadow_blend_splits = true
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
	view.world_3d = root_vp.find_world_3d()
	view.use_hdr_2d = true
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	view.audio_listener_enable_3d = false
	view.gui_disable_input = true
	view.positional_shadow_atlas_size = root_vp.positional_shadow_atlas_size
	_view_cam = Camera3D.new()
	_view_cam.name = "ViewCamera"
	view.add_child(_view_cam)
	add_child(view)
	_view_layer = CanvasLayer.new()
	_view_layer.name = "LookView3D"
	_view_layer.layer = -100
	var tr := TextureRect.new()
	tr.set_anchors_preset(Control.PRESET_FULL_RECT)
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_SCALE
	tr.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tr.texture = view.get_texture()
	_view_layer.add_child(tr)
	add_child(_view_layer)
	root_vp.disable_3d = true   # the root draws no 3D of its own: the view does
	_resize_view()
	root_vp.size_changed.connect(_resize_view)
	RenderingServer.frame_pre_draw.connect(_sync_view_camera)


## The view renders at the root's real pixel size (its render target), not the UI's stretched 1280×720 canvas size.
func _resize_view() -> void:
	var s := get_viewport().get_texture().get_size()
	view.size = Vector2i(maxi(int(s.x), 1), maxi(int(s.y), 1))


## Right before each draw: the view's camera becomes the root's current camera (after every system moved it).
func _sync_view_camera() -> void:
	if not is_inside_tree():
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
	_view_cam.cull_mask = c.cull_mask & ~MIRROR_LIGHT_LAYER
	_view_cam.environment = c.environment
	_view_cam.attributes = c.attributes
	if not _view_cam.current:
		_view_cam.current = true


## Quality row → sky / post settings (called by the look system too when the tier changes).
func apply_quality(q: Dictionary) -> void:
	_q = q
	if not env:
		return
	sky_mat.set_shader_parameter("cloud_steps", int(q.get("cloud_steps", 7)))
	env.ssao_enabled = bool(q.get("ssao", false))
	env.ssao_radius = 2.2
	# round 13: the web's GTAO (post.js: pow 1.5) darkens the recesses of a shaded street front to about half (crown_street
	# wall 68 -> 50 with / without it). Intensity 2 takes a third of that gap; more (power 2.5: the whole of it) turns
	# the grey forest's trunks near black, where the web's GTAO leaves them grey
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
	env.glow_enabled = bool(q.get("bloom", true))
	post_mat.set_shader_parameter("sharp", float(q.get("sharpen", 0.0)))
	sun.shadow_enabled = int(q.get("shadow_size", 2048)) > 0
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS if int(q.get("shadow_splits", 4)) >= 4 else DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun.directional_shadow_max_distance = float(q.get("shadow_distance", 200.0))
	var vp := get_viewport()
	if vp and DisplayServer.get_name() != "headless":
		RenderingServer.directional_shadow_atlas_set_size(int(q.get("shadow_size", 2048)), true)
		RenderingServer.directional_soft_shadow_filter_set_quality(int(q.get("shadow_filter", 2)))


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


func set_look(name: String) -> void:
	look_name = name if LOOKS.has(name) else "soft"


func set_grade(name: String) -> void:
	_grade_force = name if GRADES.has(name) else ""


## Story hook (flowers_beats.gd grey return, web GRADES.storyGrey): the look's sun grade eased toward `grade` by k (0..1).
func set_custom_grade(grade: Dictionary, k: float) -> void:
	_custom = grade
	custom_k = clampf(k, 0.0, 1.0) if not grade.is_empty() else 0.0


# ---- frame --------------------------------------------------------------------------------------------------------

func _process(dt: float) -> void:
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
	fields["cover"] = 0.13 + 0.6 * pow(span, 1.5)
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
	var flow := Vector4(2.10 * t + 57.0 * wa + 33.0 * wb, 0.90 * t + 69.0 * _osc(t, 104.0, 0.95), 2.58 * t + 79.0 * _osc(t, 111.0, 1.23), 0.53 * t + 63.0 * _osc(t, 73.0, 0.42))
	RenderingServer.global_shader_parameter_set("mv_cloud_flow", flow)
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
	return Vector4(0.75 - 0.55 * cover + fair, sheet, ext, t * 0.00086)


## Cloud dusk palette position for a sun height: 0 by day, .38 golden hour, .72 from the sun on the horizon down.
static func cloud_v(sun_y: float) -> float:
	if sun_y >= CLOUD_V_SUN[0]:
		return 0.0
	for i in 2:
		if sun_y >= CLOUD_V_SUN[i + 1]:
			return lerpf(PAL_V[i], PAL_V[i + 1], (CLOUD_V_SUN[i] - sun_y) / (CLOUD_V_SUN[i] - CLOUD_V_SUN[i + 1]))
	return PAL_V[2]


## Cloud colour (row 0 lit, 1 shade): web atmo.js mvPalette over the day / dusk keys (smoothstep within a segment),
## then toward the night key by `night`.
func cloud_col(row: int, v: float, night: float) -> Vector3:
	if _cloud_keys.is_empty():
		for src in [CLOUD_LIT, CLOUD_SH]:
			var keys: Array[Vector3] = []
			for k in src:
				keys.append(_lin(k[0], k[1]))
			for i in [1, 2]:
				keys[i] = keys[0].lerp(keys[i], CLOUD_DUSK_K)
			_cloud_keys.append(keys)
	var i := 0 if v <= PAL_V[1] else 1
	var t := smoothstep(0.0, 1.0, (v - PAL_V[i]) / (PAL_V[i + 1] - PAL_V[i]))
	return _cloud_keys[row][i].lerp(_cloud_keys[row][i + 1], t).lerp(_cloud_keys[row][3], night)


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


func _update(dt: float) -> void:
	if not env:
		return
	_advance_sky(dt)
	_weather(dt)
	_rain = lerpf(_rain, maxf(_rain_target, weather["rain"]), 1.0 - exp(-0.8 * maxf(dt, 0.0))) if dt > 0.0 else maxf(_rain_target, weather["rain"])
	var look: Dictionary = LOOKS[look_name]
	var night: float = weather["night"]
	var ecl: float = weather["eclipse"]
	var sunlight: float = weather["sunlight"]
	var warmth: float = weather["warmth"]
	var overcast := maxf(_rain, smoothstep(0.40, 0.90, weather["cover"]))
	var dark := maxf(night, ecl * 0.88)
	var shape := _cloud_field(time, weather["cover"], _rain)
	var cloud_base := CLEAR_CLOUD_BASE - 34.0 * overcast
	RenderingServer.global_shader_parameter_set("mv_cloud", Vector4(shape.x, cloud_base, 0.84 * (1.0 - ecl), 1.0 if _q.get("cloud_shadows", true) else 0.0))
	sky_mat.set_shader_parameter("cloud_shape", shape)
	# sun / key light
	var sc := _lin(SUN_TINT)
	sc.x *= 1.0 + warmth * 0.15; sc.y *= 1.0 - warmth * 0.035; sc.z *= 1.0 - warmth * 0.18
	var intensity := SUN_INTENSITY * (1.0 - overcast * 0.24) * sunlight * float(look["key"])
	var key_dir := Vector3(sun_dir.x, maxf(sun_dir.y, 0.06), sun_dir.z).normalized()
	# by night the key is the Moon: cool, faint, from its side of the sky, dimmed by the cloud cover. The one light
	# hands over by weight (the sun's dusk light below the horizon fades as the moonlight comes in), so the shadows
	# swing over in the late dusk while both are weak; by day moon_k is 0 and the key is the sun exactly as before.
	moon_k = night * smoothstep(-0.02, 0.10, moon_dir.y) if _eclipse_age == null else 0.0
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
	# moonlight draws no shadow map: a night shadow pass costs what the day's does (2-5x the night frame at ultra).
	# The sun's shadows fade out as the Moon takes over the key (off below 10 % opacity); the drifting cloud shadows
	# still cross the moonlit land (render/look.gdshaderinc mv_cloud_shadow follows the Moon by night).
	sun.shadow_opacity = 1.0 - w
	sun.shadow_enabled = intensity > 0.02 and w < 0.9 and int(_q.get("shadow_size", 2048)) > 0
	RenderingServer.global_shader_parameter_set("mv_sun_dir", sun_dir)
	RenderingServer.global_shader_parameter_set("mv_sun_col", sc * intensity)
	# ambient (hemisphere intensity as web sky.js)
	var fill := 0.74 + 0.31 * overcast
	var hemi := (fill + (1.0 - fill) * dark) * (1.0 - 0.72 * dark) * (1.0 + (float(look["fill"]) - 1.0) * (1.0 - dark) * (1.0 - overcast))
	RenderingServer.global_shader_parameter_set("mv_hemi_sky", _lin(HEMI_SKY, 0.92 * hemi))
	RenderingServer.global_shader_parameter_set("mv_hemi_gnd", _lin(HEMI_GND, hemi))
	RenderingServer.global_shader_parameter_set("mv_shadow_tint", SHADOW_TINT.lerp(SHADOW_TINT_NIGHT, dark))
	RenderingServer.global_shader_parameter_set("mv_bounce", BOUNCE)
	RenderingServer.global_shader_parameter_set("mv_light", Vector4(hemi, 1.0, 1.0, 1.0 - overcast * 0.6))
	var dusk := smoothstep(0.0, 0.6, warmth) * (1.0 - night)
	RenderingServer.global_shader_parameter_set("mv_sky", Vector4(night, dusk, overcast, ecl))
	RenderingServer.global_shader_parameter_set("mv_moon", Vector4(moon_dir.x, moon_dir.y, moon_dir.z, ecl))
	RenderingServer.global_shader_parameter_set("mv_wind", Vector4(0.86, 0.5, float(weather["wind"]), time))
	# fog: the camera's air
	var fog := _lin(FOG, 1.05)
	fog = fog.lerp(Vector3(0.34, 0.415, 0.50), overcast * 0.75)
	fog = fog.lerp(Vector3(0.095, 0.144, 0.205), dark * 0.89)
	fog = fog.lerp(Vector3(0.62, 0.75, 0.86), float(look["haze"]) * (1.0 - dark) * (1.0 - overcast * 0.6))
	# clear air (r17): the clear day's distance takes the sky's own horizon blue, not a milky grey
	fog = fog.lerp(_lin(SKY_HOR), float(look.get("blue", 0.0)) * (1.0 - dark) * (1.0 - overcast))
	# a grey or wet day keeps the round 17 air (GREY_FOG); the clear day's is thinner (LOOKS fog)
	var look_fog := lerpf(float(look["fog"]), GREY_FOG, overcast) if float(look.get("sky", 0.0)) > 0.0 else float(look["fog"])
	var fog_d := 0.37 / 1000.0 * (0.74 + overcast * 1.04 + _rain * 1.45) * (1.0 + (look_fog - 1.0) * (1.0 - dark))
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
	var cam := get_viewport().get_camera_3d() if get_viewport() else null
	var cam_y := cam.global_position.y if cam else 0.0
	var high_air := smoothstep(cloud_base + 66.0 - 5.0, cloud_base + 66.0 + 20.0, cam_y)
	var zen := _lin(SKY_ZEN, 1.05).lerp(Vector3(0.035, 0.26, 0.65), high_air * 0.63)
	zen = zen.lerp(Vector3(0.24, 0.37, 0.50), overcast * 0.78 * (1.0 - high_air))
	var clear_k := float(look.get("sky", 0.0)) * (1.0 - overcast)
	zen = zen.lerp(CLEAR_ZEN, clear_k * (1.0 - high_air * 0.5))
	var hor := _lin(SKY_HOR, 1.15).lerp(CLEAR_HOR, clear_k)
	hor = hor.lerp(Vector3(0.42, 0.54, 0.63), overcast * 0.79 * (1.0 - high_air * 0.92))
	hor += Vector3(0.13, 0.055, 0.006) * warmth * (1.0 - overcast)
	var dark_sky := maxf(night, ecl * 0.96)
	zen = zen.lerp(Vector3(0.018, 0.036, 0.068), dark_sky * 0.97)
	hor = hor.lerp(Vector3(0.095, 0.125, 0.179).lerp(Vector3(0.31, 0.21, 0.15), ecl), dark_sky * 0.88)
	sky_mat.set_shader_parameter("zen_col", zen)
	sky_mat.set_shader_parameter("hor_col", hor)
	# cloud palette by the sun (only when it changes: by day and deep night, nothing): the shader still dims by night, so
	# the colour goes in divided by that dim (also the cloud veil's, which copies these)
	var cv := cloud_v(sun_dir.y)
	if cv != _cloud_v or night != _cloud_n:
		_cloud_v = cv
		_cloud_n = night
		var dim := Vector3.ONE.lerp(NIGHT_DIM, night)
		sky_mat.set_shader_parameter("cloud_lit", cloud_col(0, cv, night) / dim)
		sky_mat.set_shader_parameter("cloud_sh", cloud_col(1, cv, night) / dim)
	sky_mat.set_shader_parameter("sun_vis", 1.0 - ecl)
	# flash
	_flash_t = maxf(0.0, _flash_t - dt)
	var fk := pow(_flash_t / _flash_dur, 2.0) if _flash_t > 0.0 else 0.0
	sky_mat.set_shader_parameter("flash", Vector3(_flash_col.r, _flash_col.g, _flash_col.b) * fk * 0.8)
	post_mat.set_shader_parameter("flash", Vector3(_flash_col.r, _flash_col.g, _flash_col.b) * fk * 0.45)
	# exposure (eye adaptation), tone curve, bloom
	var target := (1.0 - 0.04 * sunlight * (1.0 - 0.4 * overcast)) * (1.0 + 0.09 * dark) * exposure * (1.0 - _rain * 0.12)
	_exp = target if _exp < 0.0 or dt <= 0.0 else lerpf(_exp, target, 1.0 - exp(-1.8 * dt))
	post_mat.set_shader_parameter("tone_exp", _exp * float(look["exp"]))
	post_mat.set_shader_parameter("tone_ct", float(look["ct"]))
	env.glow_hdr_threshold = lerpf(2.05, 1.0, dark)
	env.glow_intensity = lerpf(0.32, 0.6, dark) * float(look["bloom"])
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
	post_mat.set_shader_parameter("vib", float(g["vib"]) * (1.0 - 0.63 * grey))
	post_mat.set_shader_parameter("sat", lerpf(float(g["sat"]), 1.0, 0.57 * grey))
	post_mat.set_shader_parameter("mid_lift", g["midLift"])
	post_mat.set_shader_parameter("hi_roll", g["hiRoll"])
	post_mat.set_shader_parameter("tone_pow", g.get("pow", 1.0))
	post_mat.set_shader_parameter("tone_sat", lerpf(float(look["sat"]), minf(float(look["sat"]), GREY_SAT), grey))
	var vh := float(get_viewport().get_visible_rect().size.y) if get_viewport() else 1080.0
	RenderingServer.global_shader_parameter_set("mv_look", Vector4(1.35, float(_q.get("outline_far", 38.0)), vh, fmod(time, 1000.0)))
	var is_night := night > 0.5
	if is_night != _was_night:
		_was_night = is_night
		G.emit("sky:night", is_night)
	info["hour"] = hour()
	info["night"] = night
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
