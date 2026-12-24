extends Node
## weather — the journey weather on top of the sky's moving fronts (web src/world/journey-weather.js), the eclipse over
## the trial lake, the sky clock kept on the save's play time, and rain where she is: travelling rain streaks round the
## camera (web elements/weather.js 'travelling-rain'), wet ground and puddles, rain rings on the water, plus the cloud
## deck drawn over the world (cloud_veil.gdshader: the City of Magic hiding in a cloud bank seen from above it, sunbeams
## through the cloud gaps). The sky (systems/sky) keeps the fronts, the cue blend and the look; this system decides the
## story cues, the lake scene and its clearing, the eclipse's clock, and answers "is it raining here". docs/systems/weather.md.
##
## API (G.sys("weather")):
##   state                        {cover, rain, warmth, wind, night, sunlight, eclipse, eclipse_age, sheltered, wet,
##                                 rain_here, lake_scene, stage} (web journeyWeather.state; read-only)
##   rain_at(p) / rain_at(x, z)   0..1 journey rain at a point (web rainAt: front showers, the story cue, the lake clearing)
##   is_raining_at(x, z)          rain ≥ .34 under open sky (web elements isRainingAt without the spell rain)
##   begin_eclipse() -> bool      the eclipse over the trial lake (web beginEclipse; story.begin_eclipse forwards here)
##   weather_name() -> String     the weather's name (world.weather.showers | overcast | cloudy | clear)
##   force(fields | null)         pin the weather round the focus ({cover, rain, warmth, wind}; captures and tests)
##   cell(fields | null, x, z, r) a storm that stands in one place for a while (systems/winds): its weather within r metres
##   follow_save                  true: the sky clock = the save's playTime + flags.journey_sun_offset (web advanceSky)
##   set_enabled(on) · stats() · shots()

const TRIAL_LAKE := Vector2(1725.0, -48.0)
const ECLIPSE_PEAK := 14.0
const ECLIPSE_END := 36.0
const DROPS := 3200
const RAIN_SHADER := preload("res://systems/weather/rain.gdshader")
const VEIL_SHADER := preload("res://systems/weather/cloud_veil.gdshader")
const COLUMN_SHADER := preload("res://systems/weather/cloud_column.gdshader")
const COLUMN_BLUR_SHADER := preload("res://systems/weather/cloud_column_blur.gdshader")
const COLUMN_BLUR := 48
## The land that rises over the foot of a grey day's clouds, some of it over that of a fair day's: from there to over the
## trees on its tops. The crater's rim, the mountain west of the city, the Frostwatch, the tepui, the bay's two tallest
## pillars. tests/test_weather.gd holds the boxes against the ground.
const SUMMITS: Array[AABB] = [
	AABB(Vector3(-1880, 200, -1404), Vector3(396, 100, 336)), AABB(Vector3(-2300, 200, -1080), Vector3(186, 95, 104)),
	AABB(Vector3(-338, 200, -1178), Vector3(788, 890, 478)), AABB(Vector3(884, 200, -752), Vector3(576, 495, 358)),
	AABB(Vector3(860, 200, -1080), Vector3(90, 175, 90)), AABB(Vector3(757, 200, -1018), Vector3(66, 70, 66))]

var enabled := true
var follow_save := true
var day_runs := false      # the clock goes on during the story's `lake` step too (byways: somebody waits for the evening)
var state := {"cover": 0.36, "rain": 0.0, "warmth": 0.32, "wind": 1.0, "night": 0.0, "sunlight": 1.0, "eclipse": 0.0,
	"eclipse_age": null, "sheltered": false, "wet": 0.0, "rain_here": 0.0, "lake_scene": false, "stage": ""}

var _stage := "~"
var _stage_t := 0.0
var _cue = null            # the sky's cue row (Dictionary) or null
var _cue_x := 0.0
var _cue_z := 0.0
var _cue_r := 1.0
var _forced = null
var _snap_next := false
var _offset_applied = null
var _drawn = -1.0          # the eclipse age last sent to the sky
var _shelter_t := 0.0
var _rings := 0.0
var _rings_target := 0.0
var _rings_t := 0.0
var _wq := Vector4(-1, -1, 0, 0)
var _woods: Image            # the floor under the crowns (R8, the whole island)
var _deep := 0.0             # how deep in a wood the camera stands 0..1
var _deep_target := 0.0
var _deep_from := Vector3.INF
var _tier := 1.0
var _ray: PhysicsRayQueryParameters3D
var _rain_mi: MeshInstance3D
var _rain_mat: ShaderMaterial
var _veil_mi: MeshInstance3D
var _veil_tops: Array[MeshInstance3D] = []   # the veil over the SUMMITS alone
var _veil_mat: ShaderMaterial
var _shower := 0.0         # how hard it rains here 0..1, as the veil draws it
var _veil_src = null       # the sky material the veil copies
# the sun-column survey under the deck (web cloud-shafts.js column map): texels, span (m), march steps per column
var _col_vp: SubViewport
var _col_mat: ShaderMaterial
var _blur_vp: SubViewport
var _col_size := 384
var _col_span := 5120.0
var _col_box := Vector4(0, 0, 0, 0)
var _col_x := INF          # the survey's corner and cloud time in 64-bit floats (Vector4 holds 32-bit ones)
var _col_z := INF
var _col_t := -INF
var _col_last := Vector2(NAN, NAN)   # cover, sun height
var _col_blur_next := false
var _col_updates := 0
var _ms := 0.0


func setup() -> void:
	_tier = _quality_tier()
	_ray = PhysicsRayQueryParameters3D.new()
	_ray.collide_with_areas = false
	_woods = preload("res://systems/world/woods.gd").floor_image()
	G.on("game:start", func(_e = null): _resync())


func _quality_tier() -> float:
	var q = G.quality if "quality" in G else {}
	return float(q.get("life", {"low": 0.3, "med": 0.65, "high": 1.0, "ultra": 1.3}.get(q.get("name", "high"), 1.0))) if q is Dictionary else 1.0


func set_enabled(on: bool) -> void:
	enabled = on
	if not on:
		if _rain_mi:
			_rain_mi.visible = false
		_show_veil(false, INF)
		_send_globals(0.0, 0.0, 0.0)
		_set_column_box(Vector4(_col_box.x, _col_box.y, _col_box.z, 0.0))


## Next frame: the sky clock jumps to the save's time and the weather snaps (a load, a new game).
func _resync() -> void:
	_offset_applied = null
	# Reload both clock and local cue in the same frame. Even a quarter second of
	# the previous scene here can seed a fresh sky with the previous storm.
	_stage = "~"
	_stage_t = 0.0


# ---- queries ------------------------------------------------------------------------------------------------------

static func front(x: float, z: float, t: float) -> float:
	return 0.56 * sin(x * 0.00215 + z * 0.0012 + t * 0.0115 - 0.87) + 0.31 * sin(x * 0.0039 - z * 0.0015 + t * 0.0075 + 0.4) + 0.18 * cos(z * 0.006 + t * 0.016 + x * 0.0008)


## showers only where a front is strong: most of the road is clear or fair-weather cumulus
static func natural_rain(x: float, z: float, t: float) -> float:
	return smoothstep(0.5, 0.88, front(x, z, t))


func _clock() -> float:
	var sky = G.sys("sky")
	return float(sky.time) if sky else 0.0


func _local_weight(x: float, z: float) -> float:
	if _cue == null:
		return 0.0
	return 1.0 - smoothstep(_cue_r * 0.6, _cue_r, Vector2(x - _cue_x, z - _cue_z).length())


func _flags() -> Dictionary:
	var sv = G.sys("save")
	return sv.flags() if sv else {}


## A rest in the score at totality. Use the same clock as the light, including on resume.
func eclipse_hush(x: float, z: float) -> float:
	if state.eclipse_age == null:
		return 0.0
	var t := float(state.eclipse_age) - ECLIPSE_PEAK
	var distance := Vector2(x, z).distance_to(TRIAL_LAKE)
	return smoothstep(-5.0, -2.0, t) * (1.0 - smoothstep(3.0, 7.0, t)) * (1.0 - smoothstep(266.0, 330.0, distance))


func lake_clearing(x: float, z: float) -> float:
	var f := _flags()
	if not f.get("majo_trial_lake", false) or (not f.get("journey_eclipse_running", false) and state.stage != "lake"):
		return 0.0
	return 1.0 - smoothstep(310.0, 530.0, Vector2(x - TRIAL_LAKE.x, z - TRIAL_LAKE.y).length())


## 0..1 journey rain at a point: rain_at(Vector3) or rain_at(x, z)
func rain_at(a, b = null) -> float:
	var x: float
	var z: float
	if a is Vector3:
		x = a.x
		z = a.z
	elif a is Vector2:
		x = a.x
		z = a.y
	else:
		x = float(a)
		z = float(b) if b != null else 0.0
	if not enabled:
		return 0.0
	var cue_rain: float = float(_cue.get("rain", 0.0)) if _cue != null else 0.0
	return lerpf(natural_rain(x, z, _clock()), cue_rain, _local_weight(x, z)) * (1.0 - lake_clearing(x, z))


## rain ≥ .34 and no roof above the ground (web isRainingAt, journey part)
func is_raining_at(x: float, z: float) -> bool:
	if rain_at(x, z) < 0.34:
		return false
	var W = G.sys("world")
	var gy: float = W.height_at(x, z) if W else 0.0
	return not _roof(Vector3(x, gy + 1.0, z), 400.0)


func _roof(from: Vector3, up: float) -> bool:
	var P = G.sys("player")
	if P and P.has_method("ray"):
		return not P.ray(from, from + Vector3(0, up, 0)).is_empty()
	var w3 := get_viewport().find_world_3d() if get_viewport() else null
	if w3 == null:
		return false
	_ray.from = from
	_ray.to = from + Vector3(0, up, 0)
	return not w3.direct_space_state.intersect_ray(_ray).is_empty()


func weather_name() -> String:
	var key := "showers" if state.rain > 0.48 else "overcast" if state.cover > 0.62 else "cloudy" if state.cover > 0.41 else "clear"
	return G.t("world.weather." + key)


## Pin the weather round the focus (a cue of radius 6 km) — captures and tests; null gives it back to the story.
func force(fields) -> void:
	_forced = fields
	_stage = "~"
	_stage_t = 0.0
	_snap_next = true


# ---- the eclipse --------------------------------------------------------------------------------------------------

func begin_eclipse() -> bool:
	var sv = G.sys("save")
	if sv == null:
		return false
	var f: Dictionary = sv.flags()
	if not f.get("majo_trial_lake", false) or f.get("journey_eclipse_seen", false) or f.get("journey_eclipse_running", false):
		return false
	f["journey_eclipse_running"] = true
	f["journey_eclipse_age"] = 0.0
	_save()
	return true


func _save() -> void:
	var sv = G.sys("save")
	if sv and sv.started and not sv.disabled:
		sv.write(true)


func _eclipse(dt: float, sky, P) -> void:
	var sv = G.sys("save")
	if sv == null:
		return
	var f: Dictionary = sv.flags()
	var live: bool = G.mode == "play" or G.mode == "talk" or G.mode == "cutscene"
	if live and state.stage == "lake" and P != null and P.on_broom and Vector2(P.pos.x - TRIAL_LAKE.x, P.pos.z - TRIAL_LAKE.y).length() < 266.0:
		begin_eclipse()
	var age = null
	if f.get("journey_eclipse_running", false):
		age = minf(ECLIPSE_END, float(f.get("journey_eclipse_age", 0.0)) + (dt if live else 0.0))
		f["journey_eclipse_age"] = age
		if age >= ECLIPSE_PEAK and not f.get("journey_eclipse_peak", false):
			sv.set_flag("journey_eclipse_peak", true)
			_save()
		if age >= ECLIPSE_END:
			f["journey_eclipse_running"] = false
			sv.set_flag("journey_eclipse_seen", true)
			# the staged lake sun (angle 2.69) becomes the journey sun from here on
			f["journey_sun_offset"] = (2.69 - 0.85) * 1440.0 / TAU - float(sv.state.get("playTime", 0.0))
			_save()
			age = null
	state.eclipse_age = age
	if (age == null and _drawn == null) or (age != null and _drawn != null and absf(float(age) - float(_drawn)) < 0.02):
		return
	_drawn = age
	sky.set_eclipse(age)


# ---- frame --------------------------------------------------------------------------------------------------------

func _process(dt: float) -> void:
	var sky = G.sys("sky")
	if sky == null or not enabled:
		return
	var t0 := Time.get_ticks_usec()
	var sv = G.sys("save")
	var P = G.sys("player")
	var started: bool = sv != null and sv.started
	if started and follow_save:
		_follow(sky, sv)
	_stage_t -= dt
	if _stage_t <= 0.0:
		_stage_t = 0.25
		_prepare(sky, P)
	var f := _flags()
	state.lake_scene = (state.stage == "lake" and not day_runs) or bool(f.get("journey_eclipse_running", false))
	sky.lake_scene = state.lake_scene
	var p := _focus(P)
	sky.clearing = lake_clearing(p.x, p.z) if state.lake_scene else 0.0
	if started:
		_eclipse(dt, sky, P)
	var w: Dictionary = sky.weather
	for k in ["cover", "rain", "warmth", "wind", "night", "sunlight", "eclipse"]:
		state[k] = w.get(k, state[k])
	var here := rain_at(p.x, p.z)
	state.rain_here = here
	_shelter(dt, P, here)
	_wet(dt, here * (1.0 - _snow_at(p.x, p.z)))   # rain that falls as snow (the story's winter) soaks nothing
	_draw_rain(sky, here)
	_draw_veil(sky)
	_ms = lerpf(_ms, (Time.get_ticks_usec() - t0) / 1000.0, 0.05)


## web advanceSky(playTime, …, flags.journey_sun_offset): the sky's clock is the save's play time
func _follow(sky, sv) -> void:
	var pt := float(sv.state.get("playTime", 0.0))
	var off := float(sv.flags().get("journey_sun_offset", 0.0))
	if _offset_applied == null or off != float(_offset_applied):
		sky.clock_offset = off
		var jump: bool = _offset_applied == null
		_offset_applied = off
		if jump:
			sky.set_time(pt)   # a load: the sun and the weather snap
			return
	if absf(float(sky.time) - pt) > 5.0:
		sky.set_time(pt)
	else:
		sky.time = pt


func _focus(P) -> Vector3:
	if P and "pos" in P:
		return P.pos
	var cam := get_viewport().get_camera_3d() if get_viewport() else null
	return cam.global_position if cam else Vector3.ZERO


## web prepare(): the story's weather by step and place
func _prepare(sky, _P) -> void:
	var S = G.sys("story")
	var id: String = S.current_id() if S and S.has_method("current_id") else ""
	state.stage = id
	if id == _stage:
		return
	_stage = id
	if _snap_next:
		_snap_next = false
		sky.set_time(sky.time)   # a pinned weather shows at once (captures, tests)
	if _forced != null:
		var p := _focus(G.sys("player"))
		_cue = _forced
		_cue_x = p.x
		_cue_z = p.z
		_cue_r = 6000.0
		sky.set_cue(_forced, _cue_x, _cue_z, _cue_r)
		return
	# the story's own cues first (data/story/cues.json: episode two's nights, episode three, the client's chapters)
	var lc: Array = S.layer.weather_cue(id) if S and S.get("layer") != null else []
	if lc.size() == 4:
		_cue = lc[0]
		_cue_x = lc[1]
		_cue_z = lc[2]
		_cue_r = lc[3]
		sky.set_cue(lc[0], _cue_x, _cue_z, _cue_r)
		return
	var c := _cue_for(id)
	if c.is_empty():
		_cue = null
		sky.clear_cue()
		return
	_cue = sky.CUES.get(c[0])
	_cue_x = c[1]
	_cue_z = c[2]
	_cue_r = c[3]
	sky.set_cue(c[0], _cue_x, _cue_z, _cue_r)


## A passing cell: what lies under it has its own cover, rain and wind, blended over the outer 40 % of r. One at a time, and
## the story's own cue comes back with the next step or when the cell is taken away (null).
func cell(fields, x := 0.0, z := 0.0, r := 1.0) -> void:
	var sky = G.sys("sky")
	if fields == null or sky == null:
		_stage = "~"
		return
	_cue = fields
	_cue_x = x
	_cue_z = z
	_cue_r = r
	sky.set_cue(fields, x, z, r)


static func _cue_for(id: String) -> Array:
	match id:
		"book", "refusal":
			return ["home", 2210.0, 10.0, 330.0]
		"promise":
			return ["farewell", 2210.0, 10.0, 330.0]
		"storm":
			return ["testing", 2080.0, -65.0, 205.0]
		"honest":
			return ["light", 2080.0, -65.0, 205.0]
		"invest", "practice":
			return ["farewell", 2080.0, -65.0, 205.0]
		"gate", "collision", "repair":
			return ["arrival", -2160.0, -510.0, 290.0]
		"hat", "depart":
			return ["farewell", -2160.0, -510.0, 290.0]
	return []


## web: sheltered = a ceiling less than 28 m above her (checked 4x a second while it rains)
func _shelter(dt: float, P, here: float) -> void:
	_shelter_t -= dt
	if _shelter_t > 0.0:
		return
	_shelter_t = 0.25
	if here < 0.02 or P == null or not P.has_method("ray"):
		state.sheltered = false
		return
	var p: Vector3 = P.pos
	state.sheltered = not P.ray(p + Vector3(0, 1.3, 0), p + Vector3(0, 28.0, 0)).is_empty()


## the ground soaks in ~40 s of rain and dries in ~2.5 min; the water rings follow the rain at once (web wRain)
## Winter × the season zone's weight at (x, z) (systems/look/seasons.gd), 0 without the look.
func _snow_at(x: float, z: float) -> float:
	var lk = G.sys("look")
	var zs = lk.get("seasons") if lk else null
	return float(zs.snow_at(x, z)) if zs else 0.0


func _wet(dt: float, here: float) -> void:
	_rings_t -= dt
	if _rings_t <= 0.0:
		_rings_t = 0.25
		var cam := get_viewport().get_camera_3d() if get_viewport() else null
		var c: Vector3 = cam.global_position if cam else _focus(G.sys("player"))
		_rings_target = 1.0 if (_tier > 0.4 and rain_at(c.x, c.z) >= 0.34) else 0.0
		_deep_target = _wood_at(c)
		if c.distance_squared_to(_deep_from) > 900.0:      # a cut
			_deep = _deep_target
		_deep_from = c
	_rings += (_rings_target - _rings) * minf(1.0, dt * 0.8)
	_deep = move_toward(_deep, _deep_target, dt * 0.6)
	var soak := clampf((here - 0.2) / 0.4, 0.0, 1.0)
	var w: float = state.wet
	w = move_toward(w, soak, dt / 40.0) if soak > w else move_toward(w, soak, dt / 150.0)
	state.wet = w
	_send_globals(_rings, w, _deep)


## How deep in a wood a point lies, 0..1: the floor under the crowns, and nothing above them.
func _wood_at(p: Vector3) -> float:
	var W = G.sys("world") if G.has_sys("world") else null
	if _woods == null or W == null:
		return 0.0
	var n := _woods.get_width()
	var at := (Vector2(p.x, p.z) / 5120.0 + Vector2(0.5, 0.5)) * n
	if at.x < 1.0 or at.y < 1.0 or at.x >= n - 1.0 or at.y >= n - 1.0:
		return 0.0
	return smoothstep(0.45, 0.9, _woods.get_pixelv(Vector2i(at)).r) * (1.0 - smoothstep(9.0, 20.0, p.y - W.height_at(p.x, p.z)))


func _send_globals(rings: float, wet: float, deep: float) -> void:
	if absf(rings - _wq.x) < 0.002 and absf(wet - _wq.y) < 0.002 and absf(deep - _wq.z) < 0.004 and (deep > 0.0 or _wq.z == 0.0):
		return
	_wq = Vector4(rings, wet, deep, 0.0)
	RenderingServer.global_shader_parameter_set("mv_weather", _wq)


# ---- travelling rain ----------------------------------------------------------------------------------------------

func _build_rain() -> void:
	var n := int(DROPS * clampf(_tier, 0.5, 1.0))
	var verts := PackedVector3Array()
	var drops := PackedFloat32Array()
	var idx := PackedInt32Array()
	verts.resize(n * 4)
	drops.resize(n * 16)
	idx.resize(n * 6)
	var rng := RandomNumberGenerator.new()
	rng.seed = 911
	var corners := [Vector3(-1, 0, 0), Vector3(1, 0, 0), Vector3(1, 1, 0), Vector3(-1, 1, 0)]
	for i in n:
		var a := rng.randf() * TAU
		var r := sqrt(rng.randf())
		var d := [cos(a) * r, sin(a) * r, rng.randf(), 0.8 + rng.randf() * 0.4]
		for k in 4:
			verts[i * 4 + k] = corners[k]
			for j in 4:
				drops[(i * 4 + k) * 4 + j] = d[j]
		var b := i * 4
		var o := i * 6
		idx[o] = b; idx[o + 1] = b + 1; idx[o + 2] = b + 2
		idx[o + 3] = b; idx[o + 4] = b + 2; idx[o + 5] = b + 3
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_CUSTOM0] = drops
	arr[Mesh.ARRAY_INDEX] = idx
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr, [], {}, Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT)
	_rain_mat = ShaderMaterial.new()
	_rain_mat.shader = RAIN_SHADER
	_rain_mat.render_priority = 5
	var c := Color8(0xc8, 0xd8, 0xea).srgb_to_linear()
	_rain_mat.set_shader_parameter("u_color", Vector3(c.r, c.g, c.b))
	mesh.surface_set_material(0, _rain_mat)
	mesh.custom_aabb = AABB(Vector3(-1e5, -1e5, -1e5), Vector3(2e5, 2e5, 2e5))
	_rain_mi = MeshInstance3D.new()
	_rain_mi.name = "travelling_rain"
	_rain_mi.mesh = mesh
	_rain_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	(G.world_root if G.world_root else self).add_child(_rain_mi)


func _draw_rain(sky, _here: float) -> void:
	var cam := get_viewport().get_camera_3d() if get_viewport() else null
	if cam == null:
		return
	var c := cam.global_position
	var base: float = _deck_base(sky)
	var cloud_rain := 1.0 - smoothstep(base + 8.0, base + _deck_depth(sky) - 5.0, c.y)
	var amount: float = float(state.rain) * cloud_rain
	# the story's winter (systems/look/seasons.gd): rain falls as snow there, and a heavy grey sky lets a few flakes down
	var snow := _snow_at(c.x, c.z)
	if snow > 0.0:
		amount = maxf(amount, snow * smoothstep(0.68, 0.9, float(state.cover)) * 0.35 * cloud_rain)
	var E = G.sys("elements")
	var bz: Vector3 = E.weather.breeze if E and "weather" in E and E.weather else Vector3.ZERO
	if _veil_mat:
		_shower = amount if amount > 0.035 and snow < 0.5 else 0.0
		_veil_mat.set_shader_parameter("shower", _shower)
		_veil_mat.set_shader_parameter("breeze", Vector2(bz.x, bz.z))
	var show: bool = G.sys("save") != null and G.sys("save").started and amount > 0.035 and not state.sheltered
	if not show:
		if _rain_mi:
			_rain_mi.visible = false
		return
	if _rain_mi == null:
		_build_rain()
	_rain_mi.visible = true
	var W = G.sys("world")
	var gy := maxf(0.0, W.height_at(c.x, c.z) if W else 0.0)
	_rain_mat.set_shader_parameter("u_top", c.y + 13.0)
	_rain_mat.set_shader_parameter("u_bottom", minf(c.y + 11.0, maxf(gy + 0.03, c.y - 13.0)))
	_rain_mat.set_shader_parameter("u_center", Vector2(c.x, c.z))
	_rain_mat.set_shader_parameter("u_wind", Vector2(-bz.x, -bz.z))
	_rain_mat.set_shader_parameter("u_time", fmod(_clock(), 3600.0))
	_rain_mat.set_shader_parameter("u_fade", amount * 0.58)
	_rain_mat.set_shader_parameter("u_snow", 1.0 if snow > 0.5 else 0.0)


static func _deck_base(sky) -> float:
	return sky.cloud_deck(float(sky.info.get("overcast", 0.0)))


static func _deck_depth(sky) -> float:
	return sky.cloud_depth(float(sky.info.get("overcast", 0.0)))


# ---- the cloud deck over the world, sunbeams through the gaps --------------------------------------------------------

func _build_veil(sky) -> void:
	_veil_mat = ShaderMaterial.new()
	_veil_mat.shader = VEIL_SHADER
	_veil_mat.render_priority = 10
	var q := QuadMesh.new()
	q.size = Vector2(1, 1)
	q.custom_aabb = AABB(Vector3(-1e5, -1e5, -1e5), Vector3(2e5, 2e5, 2e5))
	q.material = _veil_mat
	_veil_mi = _veil_part(q, "cloud_veil")
	_veil_mi.extra_cull_margin = 16384.0
	var box := BoxMesh.new()   # 1 m each way
	box.material = _veil_mat
	for b in SUMMITS:
		var mi := _veil_part(box, "cloud_veil_summit")
		mi.position = b.get_center()
		mi.scale = b.size
		_veil_tops.append(mi)
	_veil_src = sky.sky_mat
	for k in ["cloud_view", "cloud_view_b"]:
		_veil_mat.set_shader_parameter(k, _veil_src.get_shader_parameter(k))
	_veil_mat.set_shader_parameter("noise4", _veil_src.get_shader_parameter("noise4"))
	var P = G.sys("player")
	if P and P.has_method("sea_level"):
		_veil_mat.set_shader_parameter("sea_level", float(P.sea_level()))
	_veil_mat.set_shader_parameter("beam_steps", _beam_steps())
	_veil_mat.set_shader_parameter("air_taps", _air_taps())
	_veil_mat.set_shader_parameter("air_tests", _air_tests())
	_build_column()


func _veil_part(mesh: Mesh, nm: String) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = nm
	mi.mesh = mesh
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.visible = false
	(G.world_root if G.world_root else self).add_child(mi)
	return mi


## The veil over the whole screen, or over the summits that rise above `foot`.
func _show_veil(whole: bool, foot: float) -> void:
	if _veil_mi:
		_veil_mi.visible = whole
	for i in _veil_tops.size():
		_veil_tops[i].visible = not whole and SUMMITS[i].end.y > foot


## beam steps along each pixel's ray (web BEAM_STEPS 15 / 21 / 29 at 1/8, 1/5, 1/4 of the resolution; here every
## pixel marches, so fewer: low 6, med 12, high 16, ultra 20)
func _beam_steps() -> int:
	return 6 if _tier < 0.5 else 12 if _tier < 0.9 else 16 if _tier <= 1.0 else 20


## screen-space taps toward the sun that tell whether the air of a near beam step is in a cast shadow (web
## nearbyOcclusion): low 2, med 3, high and ultra 4
func _air_taps() -> int:
	return 2 if _tier < 0.5 else 3 if _tier < 0.9 else 4


## at most this many air tests per pixel (low 3, med 4, high 5, ultra 6); the steps past the last keep its answer
func _air_tests() -> int:
	return 3 if _tier < 0.5 else 4 if _tier < 0.9 else 5 if _tier <= 1.0 else 6


## The web's first sun cascade, where its beams test the air against the shadow map (render/shadows.js: round her,
## pushed 0.3 half widths along the view; half width high 15 m, med 18, low 24)
func _air_box(cam: Camera3D) -> Vector4:
	var half := 24.0 if _tier < 0.5 else 18.0 if _tier < 0.9 else 15.0
	var P = G.sys("player")
	var f: Vector3 = P.pos if P and "pos" in P else cam.global_position
	var v := -cam.global_transform.basis.z
	v.y = 0.0
	v = v.normalized() if v.length_squared() > 1e-4 else Vector3(0, 0, -1)
	f += v * half * 0.3
	return Vector4(f.x, f.y, f.z, half)


## web createCloudShafts column: low 192 texels over 3840 m (5 steps per column), med 288 / 5120 m (7), high 384 (9)
func _build_column() -> void:
	_col_size = 192 if _tier < 0.5 else 288 if _tier < 0.9 else 384
	_col_span = 3840.0 if _tier < 0.5 else 5120.0
	_col_mat = ShaderMaterial.new()
	_col_mat.shader = COLUMN_SHADER
	_col_mat.set_shader_parameter("cell_m", Vector2(_col_span / _col_size, _col_span / (4.0 * _col_size)))
	_col_mat.set_shader_parameter("steps", 5 if _tier < 0.5 else 7 if _tier < 0.9 else 9)
	for map: String in ["cloud_solid", "cloud_plan"]:
		_col_mat.set_shader_parameter(map, G.sys("sky").clouds.get_param(map))
	_col_vp = _survey_viewport("cloud_column", _col_size, _col_mat)
	var blur := ShaderMaterial.new()
	blur.shader = COLUMN_BLUR_SHADER
	blur.set_shader_parameter("column", _col_vp.get_texture())
	_blur_vp = _survey_viewport("cloud_column_blur", COLUMN_BLUR, blur)
	_veil_mat.set_shader_parameter("column_map", _col_vp.get_texture())
	_veil_mat.set_shader_parameter("column_blur", _blur_vp.get_texture())
	# the land's cloud shadows read the same survey (render/look.gdshaderinc mv_cloud_shadow, web mvCloudSunAt)
	RenderingServer.global_shader_parameter_set("mv_cloud_sun_map", _col_vp.get_texture())
	_set_column_box(Vector4(0, 0, 1.0 / _col_span, 0))


## The survey's corner x, z (m), 1 / span and ready flag, for the veil and (global mv_cloud_sun_box) every lit shader
func _set_column_box(b: Vector4) -> void:
	_col_box = b
	if _veil_mat:
		_veil_mat.set_shader_parameter("column_box", b)
	RenderingServer.global_shader_parameter_set("mv_cloud_sun_box", b)


func _survey_viewport(nm: String, size: int, mat: ShaderMaterial) -> SubViewport:
	var vp := SubViewport.new()
	vp.name = nm
	vp.size = Vector2i(size, size)
	vp.disable_3d = true
	vp.transparent_bg = true
	vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	var rect := ColorRect.new()
	rect.size = Vector2(size, size)
	rect.material = mat
	vp.add_child(rect)
	add_child(vp)
	return vp


## web updateMap: the survey follows the camera's sun foot on the cloud base in steps of 4 texels and is drawn again
## only when the clouds have drifted (.18 s of cloud time), the cover or the sun has moved, or the cell changed
func _update_column(sky, cam: Camera3D, base: float) -> void:
	if _col_blur_next:
		_col_blur_next = false
		_blur_vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	var sun: Vector3 = sky.sun_dir
	if sun.y < 0.025 and float(sky.moon_k) > 0.001:
		sun = sky.moon_dir   # by night the clouds' shadows lie along the moonlight
	if sun.y < 0.025:
		if _col_box.w > 0.0:
			_set_column_box(Vector4(_col_box.x, _col_box.y, _col_box.z, 0.0))
		return
	var p := cam.global_position
	var offset := maxf(0.0, base - p.y) / maxf(0.055, sun.y)
	var snap := _col_span / _col_size * 4.0
	var x := roundf((p.x + sun.x * offset) / snap) * snap - _col_span * 0.5
	var z := roundf((p.z + sun.z * offset) / snap) * snap - _col_span * 0.5
	var t: float = sky.time
	var shape: Vector4 = sky.clouds.get_param("cloud_shape")
	if _col_box.w > 0.0 and _col_x == x and _col_z == z and absf(t - _col_t) < 0.18 \
			and absf(shape.x - _col_last.x) < 0.009 and absf(sun.y - _col_last.y) < 0.003:
		return
	_col_x = x
	_col_z = z
	_col_t = t
	_col_last = Vector2(shape.x, sun.y)
	_col_mat.set_shader_parameter("box", Vector4(x, z, 1.0 / _col_span, 1.0))
	_col_mat.set_shader_parameter("cloud_shape", shape)
	_col_vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	_blur_vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	_col_blur_next = true   # and once more next frame, in case it was drawn before the survey this frame
	_col_updates += 1
	_set_column_box(Vector4(x, z, 1.0 / _col_span, 1.0))


func _draw_veil(sky) -> void:
	if not ("sky_mat" in sky) or sky.sky_mat == null:
		return
	var cam := get_viewport().get_camera_3d() if get_viewport() else null
	if cam == null:
		return
	if _veil_mi == null:
		_build_veil(sky)
	var overcast := float(sky.info.get("overcast", 0.0))
	var base := _deck_base(sky)
	var y := cam.global_position.y
	# look.shafts x sun x day x (1 - overcast .91) x under the deck x a low sun x warmth. A high sun's beams cannot be told
	# from none (under 3 of 255) and cost 2 ms at 1080 lines, so they are drawn from sunrise to ~9 h and from ~15 h on
	var look: Dictionary = sky.LOOKS.get(sky.look_name, {})
	var sun_y: float = sky.sun_dir.y
	var shafts := minf(1.0, float(look.get("shafts", 1.0)) * (1.0 - float(state.eclipse)) * (1.0 - float(state.night)) * (1.0 - overcast * 0.91)
		* (1.0 - smoothstep(base - 2.0, base + 19.0, y)) * smoothstep(0.025, 0.14, sun_y) * (1.0 - smoothstep(0.28, 0.38, sun_y)) * (1.0 + float(state.warmth) * 0.19))
	# the survey also casts the land's cloud shadows: drawn whenever the sun is up (web sky.js updateMap every frame)
	var q = G.quality if "quality" in G else {}
	if shafts > 0.001 or not (q is Dictionary) or bool(q.get("cloud_shadows", true)):
		_update_column(sky, cam, base)
	_veil_mat.set_shader_parameter("shaft_k", shafts)
	if shafts > 0.001:
		_veil_mat.set_shader_parameter("air_box", _air_box(cam))
	var low := 1.0 - smoothstep(0.10, 0.34, sun_y)   # gold only while the sun is low
	_veil_mat.set_shader_parameter("shaft_col", Vector3(1.0, 0.96 - low * 0.13, 0.90 - low * 0.32))
	# a rainbow while the land still drips and the sun is out again (render/sky.gdshader, cloud_veil.gdshader)
	var bow := (smoothstep(0.10, 0.45, float(state.wet)) * (1.0 - smoothstep(0.25, 0.60, float(state.rain)))
		* (1.0 - smoothstep(0.45, 0.78, float(state.cover))) * float(state.sunlight) * smoothstep(0.02, 0.10, sun_y))
	_veil_src.set_shader_parameter("bow", bow)
	# from under the clouds, on most of the ride, they can only stand before the summits: no pass over the whole screen then
	_show_veil(y > base - 2.0 or shafts > 0.001 or bow > 0.0 or _shower > 0.0, base)
	for k in ["cloud_lit", "cloud_mid", "cloud_sh", "cloud_belly", "cloud_rim", "sun_vis", "bow"]:
		_veil_mat.set_shader_parameter(k, _veil_src.get_shader_parameter(k))


# ---- tools --------------------------------------------------------------------------------------------------------

func stats() -> Dictionary:
	return {"ms": snappedf(_ms, 0.001), "stage": state.stage, "cue": _cue != null, "rain": snappedf(float(state.rain), 0.01),
		"rain_here": snappedf(float(state.rain_here), 0.01), "wet": snappedf(float(state.wet), 0.01), "sheltered": state.sheltered,
		"eclipse": snappedf(float(state.eclipse), 0.01), "rain_drops": int(DROPS * clampf(_tier, 0.5, 1.0)),
		"rain_on": _rain_mi != null and _rain_mi.visible, "veil_on": _veil_mi != null and _veil_mi.visible,
		"beams": int(_veil_mat.get_shader_parameter("beam_steps")) if _veil_mat else 0, "column": _col_size if _col_vp else 0,
		"column_updates": _col_updates}


## capture scenes for the life harness (systems/life/shots.gd, --life-shots)
func shots() -> Dictionary:
	return {
		"rain": _shot_rain,
		"city_clouds": _shot_city_clouds,
		"city_clouds_b": _shot_city_clouds_b,
		"beams": _shot_beams,
		"night": _shot_night,
		"eclipse": _shot_eclipse,
	}


## showers over the open meadow by the road: streaks, the grey deck, soaked ground and puddles in the ruts
func _shot_rain(h) -> void:
	force({"cover": 0.9, "rain": 1.0, "warmth": 0.1, "wind": 1.5})
	await h.place(-455.0, 150.0, 2.4, 14.5)
	state.wet = 1.0
	await h.wait(40)


## above the deck over the south gate (web journey-city-clouds.mjs): gate, tower and wall in and out of the bank
func _shot_city_clouds(h) -> void:
	force({"cover": 0.62, "rain": 0.0, "warmth": 0.3, "wind": 1.0})
	await h.place(-2160.0, -440.0, 0.0, 15.0)
	await h.view(Vector3(-2120.0, 215.0, -300.0), Vector3(-2170.0, 45.0, -540.0))
	await h.wait(30)


## the same view two minutes on: the bank has drifted, other walls and towers hide or come back
func _shot_city_clouds_b(h) -> void:
	force({"cover": 0.62, "rain": 0.0, "warmth": 0.3, "wind": 1.0})
	var sv = G.sys("save")
	if sv:
		sv.state["playTime"] = float(sv.state.get("playTime", 0.0)) + 120.0
	await h.place(-2160.0, -440.0, 0.0, 15.0)
	await h.view(Vector3(-2120.0, 215.0, -300.0), Vector3(-2170.0, 45.0, -540.0))
	await h.wait(30)


## sunbeams through the gaps of a broken cumulus deck, looking toward a low afternoon sun over the meadows
func _shot_beams(h) -> void:
	force({"cover": 0.5, "rain": 0.0, "warmth": 0.6, "wind": 1.0})
	await h.place(-455.0, 150.0, 0.0, 16.3)
	var sky = G.sys("sky")
	var p: Vector3 = G.sys("player").pos if G.sys("player") else Vector3.ZERO
	var sd: Vector3 = sky.sun_dir if sky else Vector3(1, 0.3, 0)
	var flat := Vector3(sd.x, 0.0, sd.z).normalized()
	await h.view(p + Vector3(0, 3.0, 0) - flat * 4.0, p + flat * 200.0 + Vector3(0, 55.0, 0))
	await h.wait(20)


## the City of Magic at night from inside the south gate: lanterns, lit windows, the dark street canyon
func _shot_night(h) -> void:
	force({"cover": 0.3, "rain": 0.0, "warmth": 0.3, "wind": 0.8})
	state.wet = 0.0
	await h.place(-2160.0, -470.0, PI, 21.5)
	await h.wait(30)


## the eclipse at its peak over the flooded trial lake, seen low over the water (captures never write the save).
## The world's grass keeps the pre-flood heights over the lake (a world/look bug), so it is hidden for this view.
func _shot_eclipse(h) -> void:
	force({"cover": 0.3, "rain": 0.0, "warmth": 0.7, "wind": 0.8})
	var sv = G.sys("save")
	if sv:
		var f: Dictionary = sv.flags()
		f["majo_trial_lake"] = true
		f["journey_eclipse_running"] = true
		f["journey_eclipse_age"] = 10.0
		f["journey_eclipse_peak"] = true
		sv._world_trial_lake(true)
	await h.place(TRIAL_LAKE.x + 250.0, TRIAL_LAKE.y + 30.0, -1.75, -1.0)
	var W = G.sys("world")
	if W and "_grass" in W and W._grass:
		W._grass.visible = false
	# the staged lake sun stands low in the west-south-west (angle 2.69): look along it over the water
	await h.view(Vector3(TRIAL_LAKE.x + 230.0, 9.0, TRIAL_LAKE.y + 70.0), Vector3(TRIAL_LAKE.x - 200.0, 105.0, TRIAL_LAKE.y + 270.0))
	if sv:
		sv.flags()["journey_eclipse_age"] = 16.0
	await h.wait(6)
