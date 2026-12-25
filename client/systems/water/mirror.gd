extends Node
## Planar mirror of the world above the water plane (port of web src/world/water/reflect.js): a SubViewport sharing the
## world, drawn from a camera reflected across the plane y = level, sampled by render/water.gdshader with the ripples
## bending it. One plane at a time: the sea's (sea, 镜湖, the rivers, the flooded trial lake) or, near a lake that lies
## higher, that lake's (systems/water plane_near, asked every CHOOSE s; the new picture fades in). Water at any other
## level keeps the analytic sky. Nearby broom flight has an independent per-frame mirror at the local water height.
##
## What it draws: everything on the main camera's layers except the water itself (WATER_LAYER), the grass rings
## (SKIP_LAYER, set by systems/look) and fx (layer 20). No sky (web reflect.js: scene.background = null): it clears to
## alpha 0, so its alpha says where land, trees and people stand; the water takes the sky along each pixel's own
## reflected ray (the view's sky on screen, else the analytic sky). Its environment is a copy of the sky's without
## glow / SSAO / SSIL / SDFGI / volumetric fog. Positional shadows are off in it. It is lit by its own copy of the sun
## (render layer 16, which the 3D view never draws): with shadows, two cascades out to SHADOW_FAR m, without them none
## (every tier since round 14, data/quality.json water_mirror_shadows: the web's mirror looks the same with its
## renderer's shadows off, and its crowns, seen from below, glow pale in their back light instead of sitting in their
## own shade); `sun_shadows` draws the sun's own four cascades for it instead (round 10). The cloud veil (deck and
## sunbeams, systems/weather) is the view's own and skips this camera, as the web's post passes skip its mirror.
##
## Clip: Godot has no oblique near plane, so the camera's near plane is pushed to where the steepest corner ray
## crosses the water plane (nothing nearer can show in a water pixel): the bed under the camera never covers the view.
## Ground that rises from under the water further off (an island's foot) can still hide a strip of reflection behind
## it, as in a shallow pond.
##
## When: only while the camera is above the plane and sees water that nothing hides. A scan of 16 x 8 rays (again
## every 7 frames, after 6 m or a 3 degree turn) finds where rays meet the plane over ground below it, then tests what
## stands in between: within PHYS_REACH of the camera a physics ray against the world's solid colliders (buildings,
## walls, rocks, trunks, the near ground; they stream in ~160-190 m round her), further out the height field, sampled
## every MARCH_STEP m. With the camera far from her (no colliders round it) the height field covers the whole ray. The crop: the columns with visible water, up to the highest visible
## water ray (plus a row and the ripples' margin).
##
## Cost (data/quality.json water_mirror = fraction of the output size per axis, 0 = off): one extra scene pass at that
## size; refreshed every `every` frames (2 on med / high: the reflection of moving things lags a frame; 1 on ultra).
## The nearby rider has a separate 224–512 px square pass, even with no scenery pass.
## stats() → {on, rider, rider_size, size, draws, shadow_draws, objects, scan_us, crop}.

const RIDER_RADIUS := 1.95        # bounding radius of the mounted model, including the tail of the broom
const WATER_LAYER := 1 << 18     # render layer 19: water surfaces (never in the mirror)
const SUN_LAYER := 1 << 16       # render layer 17: the sky's sun (systems/sky SUN_LAYER)
const LIGHT_LAYER := 1 << 15     # render layer 16: the mirror's shadowless sun (systems/sky MIRROR_LIGHT_LAYER)
const SKIP_LAYER := 1 << 17      # render layer 18: grass rings and other small things left out of the mirror
const FX_LAYER := 1 << 19        # render layer 20: fx meshes (systems/fx)
const BELOW_LAYER := 1 << 12     # render layer 13: what stands only in the water's picture (systems/regions/places/glass_flats.gd)
const MAX_WIDTH := 1600
const CLIP_FOG_DEPTH := 0.03     # m under the plane where the clip fog starts
const CLIP_FOG_DENSITY := 400.0  # per m: fully fogged 2 cm further down
const MARK := 8.0                # the clip fog's colour: magenta x MARK (render/water.gdshader MIRROR_MARK)
const FAR := 1800.0
const SHADOW_FAR := 120.0        # m: the mirror light's shadow reach (two cascades)
const BLEED := 1.06              # the picture reaches this far past the screen's edge (NDC), for the rays the waves bend out of it
const COLS := 16                 # water scan: rays across the screen
const ROWS := 8                  # and from the horizon down to the bottom
const SOLID_MASK := 1            # physics layer of the world's solid colliders (systems/camera SOLID_MASK)
const PHYS_REACH := 120.0        # m of a scan ray tested against the colliders (they stream in ~160-190 m round her)
const MARCH_STEP := 40.0         # m between height-field samples on the rest of the ray (2 to 12 samples)
const CHOOSE := 0.4              # s between two questions which plane lies nearest

var home := 0.0                  # the sea's plane
var level := 0.0                 # the plane it reflects across now
var scale := 0.0                 # fraction of the 3D view's size per axis; 0 = off
var every := 1                   # refresh interval in frames
var rider_vp: SubViewport
var rider_cam: Camera3D
var rider_on := false
var rider_projection := Projection()
var vp: SubViewport
var cam: Camera3D
var env: Environment
var on := false                  # the texture holds a valid reflection (water sees it)
var view_proj := Projection()    # the mirror camera's view-projection as last drawn
var _sky
var _host: Viewport
var crop := Vector4(-1, -1, 1, 1)  # the part of the main screen the mirror draws (NDC x0, y0, x1, y1)
var _cols := Vector3(-1, 1, 1)   # the scan: NDC x range with visible water, the highest visible water ray (y)
var occlude := true              # test what hides the water (false: every ray over water counts, as in round 10)
var scan_us := 0                 # the last scan's main-thread time
var _ray: RayCast3D
var _seen_age := 99
var _seen_pos := Vector3(1e9, 0, 0)
var _seen_fwd := Vector3.ZERO
var _skip := 0
var cull_out := 0                # more render layers to leave out
var shadows := true              # false: lit by a shadowless copy of the sun (no shadow pass for the mirror)
var sun_shadows := false         # true: the sun itself with its four cascades lights the mirror (round 10)
var light: DirectionalLight3D
var mats: Array = []             # the water materials (shared with systems/water); meta "water_y": the level of each
var planes := Callable()         # (eye, look, level) -> the level to reflect from here
var wet := Callable()            # (x, z) -> a lake at `level` lies there
var _choose := 0.0
var _gain := 1.0                 # 0..1 while a new plane's picture fades in


func setup(sky, lvl: float) -> void:
	_sky = sky
	home = lvl
	level = lvl
	_host = sky.view if sky and sky.get("view") else get_viewport()
	cam = Camera3D.new()
	vp = _target("WaterMirror", cam)
	rider_cam = Camera3D.new()
	rider_vp = _target("RiderMirror", rider_cam)
	if sky and sky.get("env"):
		env = sky.env.duplicate()
		env.glow_enabled = false
		env.ssao_enabled = false
		env.ssil_enabled = false
		env.sdfgi_enabled = false
		env.ssr_enabled = false
		env.volumetric_fog_enabled = false
		# no sky pass: the water reads the sky along its own reflected rays (web reflect.js scene.background = null)
		env.background_mode = Environment.BG_COLOR
		env.background_color = Color(0.0, 0.0, 0.0, 0.0)
		# the clip: height fog thick enough to turn anything under the plane into the fog colour (per pixel, by its
		# height), so the bed and the feet of islands never stand in front of the reflection. The fog colour is a
		# marker no surface has (HDR magenta, MARK): render/water.gdshader takes it out again and shows the sky there.
		# No distance haze in the mirror (a thin veil of the marker could not be taken out cleanly): the water surface
		# gets the view's own haze.
		env.fog_enabled = true
		env.fog_density = 0.0
		env.fog_height = level - CLIP_FOG_DEPTH
		env.fog_height_density = CLIP_FOG_DENSITY
		env.fog_light_color = Color(1.0, 0.0, 1.0)
		env.fog_light_energy = MARK
		env.fog_sun_scatter = 0.0
		env.fog_sky_affect = 0.0
		env.fog_aerial_perspective = 0.0
		cam.environment = env
		rider_cam.environment = env
	light = DirectionalLight3D.new()
	light.name = "MirrorSun"
	light.layers = LIGHT_LAYER
	light.shadow_enabled = false
	light.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	light.directional_shadow_max_distance = SHADOW_FAR
	light.directional_shadow_split_1 = 0.3
	light.directional_shadow_blend_splits = true
	light.visible = false
	add_child(light)
	_ray = RayCast3D.new()
	_ray.name = "WaterScan"
	_ray.enabled = false
	_ray.collision_mask = SOLID_MASK
	_ray.hit_back_faces = false
	add_child(_ray)
	RenderingServer.frame_pre_draw.connect(_pre_draw)


func _target(label: String, camera: Camera3D) -> SubViewport:
	var target := SubViewport.new()
	target.name = label
	target.world_3d = _host.find_world_3d()
	target.use_hdr_2d = true
	target.render_target_update_mode = SubViewport.UPDATE_DISABLED
	target.render_target_clear_mode = SubViewport.CLEAR_MODE_ALWAYS
	target.audio_listener_enable_3d = false
	target.gui_disable_input = true
	target.msaa_3d = Viewport.MSAA_2X if RenderingServer.get_current_rendering_method() != "gl_compatibility" else Viewport.MSAA_DISABLED
	target.screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED
	target.use_taa = false
	target.positional_shadow_atlas_size = 0
	target.transparent_bg = true         # alpha 0 where no land stands: the water shows its own sky there
	target.size = Vector2i(2, 2)
	camera.name = label + "Camera"
	target.add_child(camera)
	# inside the 3D view: Godot draws a viewport's sub-viewports before it, so the water samples this frame's mirror
	_host.add_child.call_deferred(target)
	camera.set_deferred("current", true)
	return target


func set_scale(s: float, refresh_every := 1, with_shadows := true) -> void:
	# The GL water shader reserves the available texture units for depth, sky and rider.
	scale = 0.0 if RenderingServer.get_current_rendering_method() == "gl_compatibility" else clampf(s, 0.0, 1.0)
	every = maxi(1, refresh_every)
	shadows = with_shadows
	if scale <= 0.0:
		_off()


## {on, size, draws, shadow_draws, objects} of the last mirror frame (draw calls from the rendering server).
func stats() -> Dictionary:
	if not vp:
		return {"on": false}
	var rid := vp.get_viewport_rid()
	return {"on": on, "rider": rider_on, "rider_size": rider_vp.size, "scale": scale, "size": vp.size, "scan_us": scan_us, "crop": crop,
		"draws": RenderingServer.viewport_get_render_info(rid, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE, RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME),
		"objects": RenderingServer.viewport_get_render_info(rid, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE, RenderingServer.VIEWPORT_RENDER_INFO_OBJECTS_IN_FRAME),
		"shadow_draws": RenderingServer.viewport_get_render_info(rid, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_SHADOW, RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME)}


## Mirror pose for a camera transform: position reflected across the plane, forward and up reflected (the image comes
## out flipped left-right; the water shader samples it through view_proj, so that does not matter).
func mirror_xform(t: Transform3D) -> Transform3D:
	var o := t.origin
	var f := -t.basis.z
	var u := t.basis.y
	var o2 := Vector3(o.x, 2.0 * level - o.y, o.z)
	var f2 := Vector3(f.x, -f.y, f.z)
	var u2 := Vector3(u.x, -u.y, u.z)
	return Transform3D(Basis.looking_at(f2, u2), o2)


## Near plane of the mirror camera: the view depth where the steepest ray of its frustum reaches the water plane.
## `tx`, `ty`: tangents of the half-angles; `rect`: the crop in the camera's NDC (x0, y0, x1, y1).
func clip_near(t: Transform3D, tx: float, ty: float, h: float, rect := Vector4(-1, -1, 1, 1)) -> float:
	var best := 0.0
	for sx in [rect.x, rect.z]:
		for sy in [rect.y, rect.w]:
			var d: Vector3 = t.basis * Vector3(sx * tx, sy * ty, -1.0)
			best = maxf(best, d.y)
	if best <= 1e-4:
		return FAR * 0.5
	return h / best


## Top of the water on the main screen: the horizon line (rays level with the plane) at its highest across the screen,
## in NDC y; below -1 = the camera sees no water at all.
func horizon_ndc(t: Transform3D, tx: float, ty: float) -> float:
	var b := t.basis
	if b.y.y <= 1e-3:
		return 1.0
	var top := -INF
	for x in [-1.0, 1.0]:
		top = maxf(top, (b.z.y - b.x.y * x * tx) / (b.y.y * ty))
	return top


## Where the camera sees water: Vector3(x0, x1, y1) in NDC, the screen columns whose rays meet the plane over ground
## below it with nothing in between (`hidden`), and the highest such ray; x0 > x1 when none does. 16 x 8 rays below
## the horizon, each column scanned from the horizon down to its first visible water.
func water_columns(t: Transform3D, tx: float, ty: float, y_top: float) -> Vector3:
	var W = G.sys("world") if G.has_sys("world") else null
	var h := t.origin.y - level
	var x0 := 2.0
	var x1 := -2.0
	var y1 := -2.0
	var yt := minf(y_top, 1.0)
	var phys := _near_her(t.origin)
	for i in COLS:
		var x := -1.0 + 2.0 * i / (COLS - 1.0)
		for j in ROWS:
			var y := yt - (yt + 1.0) * j / (ROWS - 1.0)
			var d: Vector3 = t.basis * Vector3(x * tx, y * ty, -1.0)
			if d.y >= -1e-4:
				continue
			var k := h / -d.y
			if k * d.length() > FAR:
				continue
			var p := t.origin + d * k
			if W != null and float(W.height_at(p.x, p.z)) >= level or level != home and not wet.call(p.x, p.z):
				continue
			if occlude and hidden(W, t.origin, p, phys):
				continue
			x0 = minf(x0, x)
			x1 = maxf(x1, x)
			y1 = maxf(y1, y)
			break
	return Vector3(x0, x1, y1)


## Something stands between the eye and the water point p: a solid collider within PHYS_REACH (buildings, walls, rocks,
## trunks, the near ground), or further out (or everywhere, with no colliders round the eye) the height field rising
## above the ray.
func hidden(W, eye: Vector3, p: Vector3, phys := true) -> bool:
	var dist := eye.distance_to(p)
	if dist < 1e-3:
		return false
	var reach := 0.0
	if phys and _ray and _ray.is_inside_tree():
		reach = minf(dist, PHYS_REACH)
		_ray.global_position = eye
		_ray.target_position = (p - eye) * (reach / dist)
		_ray.force_raycast_update()
		if _ray.is_colliding():
			return true
	if W == null or dist - reach < 1.0:
		return false
	var n := clampi(int((dist - reach) / MARCH_STEP), 2, 12)
	for s in n:
		var q := eye.lerp(p, (reach + (dist - reach) * (s + 0.5) / n) / dist)
		if float(W.height_at(q.x, q.z)) > q.y + 0.05:
			return true
	return false


## The world streams its colliders round her: the camera within 40 m of her has them all round it.
func _near_her(eye: Vector3) -> bool:
	var P = G.sys("player") if G.has_sys("player") else null
	var b = P.get("body") if P else null
	return b is Node3D and (b as Node3D).is_inside_tree() and (b as Node3D).global_position.distance_squared_to(eye) < 1600.0


## The mirror's texture for a water material (null while it has no viewport).
func texture() -> Texture2D:
	return vp.get_texture() if vp else null


## A lake above the sea takes the mirror over while she is near it; the picture of the new plane fades in.
func _pick_plane(ct: Transform3D) -> void:
	var dt := get_process_delta_time()
	if _gain < 1.0:
		_gain = minf(1.0, _gain + dt / 0.5)
	_choose -= dt
	if _choose > 0.0 or not planes.is_valid():
		return
	_choose = CHOOSE
	var l := float(planes.call(ct.origin, -ct.basis.z, level))
	if absf(l - level) < 0.02:
		return
	_off()
	level = l
	_gain = 0.0
	_seen_age = 1000
	_skip = every


func _off() -> void:
	if on:
		on = false
		_apply()
	if vp:
		vp.render_target_update_mode = SubViewport.UPDATE_DISABLED


func _apply() -> void:
	for m: ShaderMaterial in mats:
		var k := _gain if on and absf(float(m.get_meta("water_y", home)) - level) < 0.05 else 0.0
		m.set_shader_parameter("mirror_k", k)
		if k > 0.0:
			m.set_shader_parameter("mirror_vp", view_proj)
			m.set_shader_parameter("mirror_y", level)


## The live rig is opaque in this transparent tile. Its lens can point straight at her:
## perspective ray directions only depend on the reflected eye, not the lens orientation.
func _rider_off() -> void:
	if not rider_on:
		return
	rider_on = false
	_skip = every  # put the player back into the scenery pass on this frame
	rider_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	for m: ShaderMaterial in mats:
		m.set_shader_parameter("rider_k", 0.0)


func _update_rider(c: Camera3D, tx: float, ty: float) -> void:
	var player = G.sys("player") if G.has_sys("player") else null
	if not player or not player.on_broom or not player.actor or not (c.cull_mask & PlayerSystem.RIDER_LAYER):
		_rider_off()
		return
	var pos: Vector3 = player.visual_pos
	var plane: float = player.water_surface_at(pos.x, pos.z)
	var h := pos.y - plane
	if h < -0.2 or h >= 16.0 or c.global_position.y <= plane + 0.01 or not player.world_is_water(pos.x, pos.z):
		_rider_off()
		return
	var center := pos + Vector3.UP * 0.68
	# Cull the *reflected* bounding sphere, including the brush, against the actual game view.
	var q := c.global_transform.affine_inverse() * Vector3(center.x, 2.0 * plane - center.y, center.z)
	if not rider_in_view(q, tx, ty):
		_rider_off()
		return
	var k := 1.0 - smoothstep(5.0, 16.0, h)
	_draw_rider(c, center, plane, k)


static func rider_in_view(q: Vector3, tx: float, ty: float) -> bool:
	return q.z < RIDER_RADIUS and absf(q.x) + q.z * tx < RIDER_RADIUS * sqrt(1.0 + tx * tx) \
		and absf(q.y) + q.z * ty < RIDER_RADIUS * sqrt(1.0 + ty * ty)


func _draw_rider(c: Camera3D, center: Vector3, plane: float, k: float) -> void:
	var eye := c.global_position
	eye.y = 2.0 * plane - eye.y
	var line := center - eye
	var dist := line.length()
	var up := c.global_basis.y
	if absf(up.dot(line.normalized())) > 0.98:
		up = c.global_basis.x
	var pose := Transform3D(Basis.looking_at(line, up), eye)
	var side := 512 if scale >= 0.65 else (384 if scale > 0.0 else 224)
	if rider_vp.size.x != side:
		rider_vp.size = Vector2i(side, side)
	rider_cam.global_transform = pose
	RenderingServer.camera_set_transform(rider_cam.get_camera_rid(), pose)
	var angle := asin(minf(RIDER_RADIUS / maxf(dist, 0.01), 0.96))
	rider_cam.set_perspective(rad_to_deg(angle * 2.0), 0.035, dist + RIDER_RADIUS + 0.1)
	rider_cam.attributes = c.attributes
	rider_cam.cull_mask = PlayerSystem.RIDER_LAYER | (SUN_LAYER if shadows and sun_shadows else LIGHT_LAYER)
	rider_vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	if not rider_on:
		_skip = every  # never mix a stale world-space rider with the new one
	rider_on = true
	# Rotation only. Projecting a direction keeps fine details stable far from the origin.
	rider_projection = rider_cam.get_camera_projection() * Projection(Transform3D(pose.basis.transposed(), Vector3.ZERO))
	for m: ShaderMaterial in mats:
		var same_plane := absf(float(m.get_meta("water_y", level)) - plane) < 0.05
		m.set_shader_parameter("rider_k", k if same_plane else 0.0)
		if same_plane:
			m.set_shader_parameter("rider_ray", rider_projection)


func _sync_light() -> void:
	var own := not (shadows and sun_shadows)
	# the sun's light, direction and colour on the mirror's own light: two short cascades, or no shadow
	var sun: DirectionalLight3D = _sky.sun if _sky and _sky.get("sun") else null
	light.visible = own and sun != null and sun.visible
	if light.visible:
		light.shadow_enabled = shadows and sun.shadow_enabled
		light.shadow_blur = sun.shadow_blur
		light.shadow_bias = sun.shadow_bias
		light.shadow_normal_bias = sun.shadow_normal_bias
		light.global_transform = sun.global_transform
		light.light_color = sun.light_color
		light.light_energy = sun.light_energy
		light.light_indirect_energy = sun.light_indirect_energy
		light.light_specular = sun.light_specular
	# the sky's air, this frame
	var se: Environment = _sky.env if _sky and _sky.get("env") else null
	if env and se:
		env.fog_height = level - CLIP_FOG_DEPTH
		env.ambient_light_color = se.ambient_light_color
		env.ambient_light_energy = se.ambient_light_energy


func _pre_draw() -> void:
	if not is_inside_tree():
		return
	var c := get_tree().root.get_camera_3d()
	if c == null or c.global_position.y <= home + 0.004 or (
			_host is SubViewport and _host.render_target_update_mode == SubViewport.UPDATE_DISABLED):
		_rider_off()
		_off()
		return
	var ct := c.global_transform
	_pick_plane(ct)
	var full := Vector2(_host.size) if _host is SubViewport else _host.get_visible_rect().size
	var ty := tan(deg_to_rad(c.fov) * 0.5)
	var tx := ty * full.x / maxf(1.0, full.y)
	if c.keep_aspect == Camera3D.KEEP_WIDTH:
		tx = tan(deg_to_rad(c.fov) * 0.5)
		ty = tx * full.y / maxf(1.0, full.x)
	_update_rider(c, tx, ty)
	if rider_on:
		_sync_light()
	if scale <= 0.0:
		_off()
		return
	# where on screen is water nothing hides? under the horizon line, in the columns whose rays land on visible water,
	# up to the highest of them (rescanned every 7 frames, after 6 m or a 3 degree turn)
	var y_top := horizon_ndc(ct, tx, ty)
	if y_top <= -1.0:
		_off()
		return
	_seen_age += 1
	var fwd := -ct.basis.z
	if _seen_age >= 7 or ct.origin.distance_squared_to(_seen_pos) > 36.0 or fwd.dot(_seen_fwd) < 0.9986:
		_seen_age = 0
		_seen_pos = ct.origin
		_seen_fwd = fwd
		var t0 := Time.get_ticks_usec()
		_cols = water_columns(ct, tx, ty, y_top)
		scan_us = Time.get_ticks_usec() - t0
	if _cols.x > _cols.y:
		_off()
		return
	_skip += 1
	if on and _skip < every:
		return
	_skip = 0
	# the crop on the main screen (NDC), with a margin for the ripples' bend and the coarse scan: a column each side,
	# a row above the highest visible water
	var m := 2.0 / (COLS - 1.0)
	var yt := minf(y_top, 1.0)
	var top := minf(yt, _cols.z + (yt + 1.0) / (ROWS - 1.0)) + 0.08
	var r := Vector4(maxf(-BLEED, _cols.x - m), -BLEED, minf(BLEED, _cols.y + m), minf(1.0, top))
	crop = r
	# size: that part of the 3D view at `scale` (as wide as MAX_WIDTH at most)
	var k := minf(scale, MAX_WIDTH / maxf(1.0, full.x))
	var size := Vector2i(maxi(8, roundi(full.x * k * (r.z - r.x) * 0.5)), maxi(8, roundi(full.y * k * (r.w - r.y) * 0.5)))
	if vp.size != size:
		vp.size = size
	# pose and lens: reflected pose, the crop as an off-centre frustum (left-right flipped in the mirror's picture)
	var t := mirror_xform(ct)
	cam.global_transform = t
	RenderingServer.camera_set_transform(cam.get_camera_rid(), t)
	var far := minf(c.far, FAR)
	var mr := Vector4(-r.z, r.y, -r.x, r.w)
	var near := clampf(clip_near(t, tx, ty, ct.origin.y - level, mr) * 0.985, c.near, far * 0.5)
	cam.keep_aspect = Camera3D.KEEP_HEIGHT
	cam.set_frustum(near * ty * (mr.w - mr.y), Vector2(near * tx * (mr.x + mr.z) * 0.5, near * ty * (mr.y + mr.w) * 0.5), near, far)
	var own := not (shadows and sun_shadows)
	cam.cull_mask = (c.cull_mask | LIGHT_LAYER | BELOW_LAYER) & ~(WATER_LAYER | SKIP_LAYER | FX_LAYER | cull_out | (SUN_LAYER if own else LIGHT_LAYER))
	if rider_on:
		cam.cull_mask &= ~PlayerSystem.RIDER_LAYER
	else:
		_sync_light()
	cam.attributes = c.attributes
	view_proj = cam.get_camera_projection() * Projection(t.affine_inverse())
	vp.mesh_lod_threshold = (_host.mesh_lod_threshold if _host else 1.0) * 2.0 + 1.0
	vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	on = true
	_apply()
