extends Node
## Trailer take rig: plays one shot file (tools/trailer/shots/*.gd, API in tools/trailer/shot.gd) off-screen and writes
## every frame of the take, raw, for ffmpeg. core/game.gd adds it when `-- --take=res://…/shot.gd --take-out=<dir>` is
## given; tools/trailer/take.sh is the command (it also encodes and checks the result).
##
## Smoothness: Godot runs with `--fixed-fps 60 --disable-render-loop`, so every frame advances game time, physics (one
## 60 Hz tick) and shader TIME by exactly 1/60 s however long the render takes, and this rig draws each frame exactly
## once itself (last in the frame, after every system moved), then reads the root viewport back (sRGB RGBA8 at --size)
## and appends it to <out>/frames.rgb. The debug system's own forced draw is off in takes; the engine's few draws of its
## own are absorbed (see _process). take.json: bad_steps (frames without exactly one physics tick) and time_slips
## (recorded frames whose shader time ran ahead) must be 0.
##
## Timeline: boot → the new journey starts by itself → shot.setup(R) (untimed) → the world settles round the first
## view → preroll [-handles - preroll, -handles) (drive + camera run, nothing written) → recorded
## [-handles, seconds + handles) → <out>/take.json → quit.
##
## API for shot files (R): systems P (player), cam (camera), inp (input), world, ui, sky, weather, quests, story_sys;
## t (timeline s) · story(quest, step) · place(pos, yaw) · mount(speed) · steer(heading, pitch) · hold(action, on) ·
## tap(action) · move(x, y) · broom_pitch(height) · chase(o) · ground(x, z) · hud(on) · dialogue(on) · weather(fields) ·
## settle(pos) ·
## frames(n) · wait(sec) · until(fn, sec) · note(text).

const FPS := 60
const STEP := 1.0 / FPS
const STALL_MS := 180000     # no frame for this long (real time): give up

var shot                     # the shot file's instance
var out_dir := ""
var t := 0.0                 # timeline seconds of the current frame (valid once the timeline runs)
var P
var cam
var inp
var world
var ui
var sky
var quests
var story_sys
var weather_sys

var _running := false
var _k := 0                  # frame index on the timeline (0 = first preroll frame)
var _pre := 0
var _rec := 0
var _t0 := 0.0
var _raw: FileAccess
var _cap := -1               # the recorded frame this iteration's draw belongs to
var _cap_done := true
var _written := 0
var _size := Vector2i.ZERO
var _phys_last := 0
var _bad_steps := 0
var _fd_last := 0            # Engine.get_frames_drawn() after the rig's last draw (the rig's own draws don't count)
var _debt := 0.0             # shader time the engine's own draws ran ahead, taken back from the rig's next draws
var _extra := 0              # the engine's own draws during the take
var _slips := 0              # recorded frames whose shader time was still ahead
var _frac_max := 0.0
var _ms_start := 0
var _ms_rec := 0
var _ms_last := 0
var _chase := {}
var _log: PackedStringArray = []
var _done := false
var _armed := false


func _ready() -> void:
	name = "trailer_rig"
	process_priority = 1000000            # last in every frame: the frame is drawn after every system moved
	process_physics_priority = -1000000   # first in every tick: the shot's inputs land in the same tick
	process_mode = Node.PROCESS_MODE_ALWAYS
	var path := str(G.params.get("take", ""))
	var scr = load(path) if path != "" and ResourceLoader.exists(path) else null
	# A script with a parse error can still load as a GDScript resource.
	# Avoid aborting _ready() and leaving the hidden game running forever.
	shot = scr.new() if scr is GDScript and scr.can_instantiate() else null
	if shot == null:
		push_error("[take] missing or invalid shot at '%s'" % path)
		get_tree().quit(2)
		return
	for k in shot.args:
		G.params[str(k)] = str(shot.args[k])
	G.params["nosave"] = "1"          # never a journey on disk (an off-screen run keeps settings off disk as well)
	out_dir = str(G.params.get("take-out", ProjectSettings.globalize_path("res://.tmp/takes/" + path.get_file().get_basename())))
	DirAccess.make_dir_recursive_absolute(out_dir)
	_ms_start = Time.get_ticks_msec()
	_ms_last = _ms_start
	_run.call_deferred()


# ---- the run ---------------------------------------------------------------------------------------------------------

func _run() -> void:
	if not G.booted_ok:
		await G.booted
	var sv = G.sys("save")
	# the save flow starts a new journey by itself off-screen (systems/save/flow.gd); wait until she plays
	await until(func(): return sv == null or (bool(sv.get("started")) and G.mode == "play"), 60.0)
	P = G.sys("player")
	cam = G.sys("camera")
	inp = G.sys("input")
	world = G.sys("world")
	ui = G.sys("ui")
	sky = G.sys("sky")
	quests = G.sys("quests")
	story_sys = G.sys("story")
	weather_sys = G.sys("weather")
	if P == null or cam == null:
		_fail("player or camera missing")
		return
	cam.rig = _pose
	hud(shot.hud)
	dialogue(shot.dialogue)
	note("setup")
	await shot.setup(self)
	hud(shot.hud)
	dialogue(shot.dialogue)
	# the timeline
	_pre = roundi(shot.preroll * FPS)
	_rec = roundi((shot.seconds + 2.0 * shot.handles) * FPS)
	_t0 = -shot.handles - shot.preroll
	t = _t0
	_k = 0
	# settle the world round her and round the first view, then a few frames for the streamed rest
	settle(P.pos)
	var v0 = shot.camera(self, _t0)
	if v0 is Dictionary and v0.has("pos"):
		settle(v0.pos)
	_raw = FileAccess.open(out_dir.path_join("frames.rgb"), FileAccess.WRITE)
	if _raw == null:
		_fail("cannot write %s" % out_dir.path_join("frames.rgb"))
		return
	_armed = true   # the timeline starts with the next frame's physics tick
	note("timeline: %d preroll + %d recorded frames from t=%.3f" % [_pre, _rec, _t0])


func _physics_process(_dt: float) -> void:
	if _running:
		t = _t0 + _k * STEP
		shot.drive(self, t)


## The camera system's hook (systems/camera/camera.gd `rig`): true when the shot posed the camera this frame.
func _pose(c: Camera3D, _rdt: float) -> bool:
	if not _running:
		return false
	var v = shot.camera(self, _t0 + _k * STEP)
	if not (v is Dictionary) or not v.has("pos"):
		return false
	var pos: Vector3 = v.pos
	var look: Vector3 = v.get("look", pos - c.global_transform.basis.z)
	c.global_position = pos
	if pos.distance_squared_to(look) > 1e-8:
		c.look_at(look, v.get("up", Vector3.UP))
	var roll := float(v.get("roll", 0.0))
	if roll != 0.0:
		c.rotate_object_local(Vector3(0, 0, 1), roll)
	c.fov = float(v.get("fov", 60.0))
	return true


func _process(_dt: float) -> void:
	var now := Time.get_ticks_msec()
	if not _done and now - _ms_last > STALL_MS:
		_fail("stalled: no frame for %d s" % (STALL_MS / 1000))
		return
	_ms_last = now
	if _running:
		t = _t0 + _k * STEP
		shot.frame(self, t)
		# one physics tick per frame, at the same phase (else the motion would judder)
		var ph := Engine.get_physics_frames()
		if ph - _phys_last != 1:
			_bad_steps += 1
		_phys_last = ph
		var fr := Engine.get_physics_interpolation_fraction()
		_frac_max = maxf(_frac_max, minf(fr, 1.0 - fr))
		_cap = _k - _pre if _k >= _pre else -1
		_cap_done = false
		if _cap == 0:
			_ms_rec = now
	# One draw per frame, by the rig, with the game step (shader TIME, GPU particles). The render loop is off in takes,
	# yet the engine still draws by itself now and then (start-up, window events; only those count in
	# Engine.get_frames_drawn()), after this draw and with a full step: the rig's next draw takes that step back, so
	# every frame read back sits exactly k/60 s on.
	var fd := Engine.get_frames_drawn()
	var gstep := STEP * Engine.time_scale   # the engine's own draws step scaled time too
	if _running:
		_extra += fd - _fd_last
	_debt += (fd - _fd_last) * gstep
	var step := maxf(0.0, gstep - _debt)
	_debt -= gstep - step
	RenderingServer.force_draw(false, step)
	_fd_last = Engine.get_frames_drawn()
	if _running and _cap >= 0 and _debt > 1e-6:
		_slips += 1
	if _armed:
		_armed = false
		_running = true
		_phys_last = Engine.get_physics_frames()
		return
	if not _running:
		return
	if _cap >= 0 and not _cap_done:
		_grab()
	_k += 1
	if _k >= _pre + _rec:
		_finish()


func _grab() -> void:
	_cap_done = true
	var img := get_viewport().get_texture().get_image()
	if img == null:
		_fail("no image at frame %d" % _cap)
		return
	if _size == Vector2i.ZERO:
		_size = img.get_size()
	elif img.get_size() != _size:
		_fail("frame size changed at %d: %s" % [_cap, str(img.get_size())])
		return
	if img.get_format() != Image.FORMAT_RGB8:
		img.convert(Image.FORMAT_RGB8)
	_raw.store_buffer(img.get_data())
	_written += 1


func _finish() -> void:
	_running = false
	_done = true
	if _raw:
		_raw.close()
	var ms := Time.get_ticks_msec()
	var info := {
		"shot": str(G.params.get("take", "")), "width": _size.x, "height": _size.y, "fps": FPS, "frames": _written,
		"expected": _rec, "seconds": shot.seconds, "handles": shot.handles, "preroll": shot.preroll,
		"quality": G.quality.get("name", "?"), "bad_steps": _bad_steps, "time_slips": _slips,
		"engine_draws": _extra,
		"interp_frac_max": snappedf(_frac_max, 0.0001),
		"wall_s": snappedf((ms - _ms_start) / 1000.0, 0.01),
		"s_per_frame": snappedf((ms - _ms_rec) / 1000.0 / maxf(1.0, _rec), 0.001), "log": _log,
	}
	var f := FileAccess.open(out_dir.path_join("take.json"), FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(info, "  "))
		f.close()
	print("[take] done: %d/%d frames %dx%d, %.3f s/frame, bad steps %d, time slips %d (engine draws absorbed %d)" % [
		_written, _rec, _size.x, _size.y, info.s_per_frame, _bad_steps, _slips, _extra])
	if P:
		cam.rig = null
	get_tree().quit(0 if _written == _rec and _bad_steps == 0 and _slips == 0 else 1)


func _fail(why: String) -> void:
	_done = true
	_running = false
	push_error("[take] " + why)
	if _raw:
		_raw.close()
	get_tree().quit(1)


# ---- API for shot files ----------------------------------------------------------------------------------------------

func note(text: String) -> void:
	var line := "t=%.3f %s" % [t, text] if _running else text
	_log.append(line)
	print("[take] ", line)


func frames(n := 1) -> void:
	for i in n:
		await get_tree().process_frame


## Game seconds (whole frames).
func wait(sec: float) -> void:
	await frames(maxi(1, roundi(sec * FPS)))


## Frames until fn() or `sec` game seconds; true when fn() held.
func until(fn: Callable, sec: float) -> bool:
	for i in maxi(1, roundi(sec * FPS)):
		if fn.call():
			return true
		await get_tree().process_frame
	return bool(fn.call())


## Jump the journey to a quest step (quests.debug_skip_to: the chain before it done, the world staged for it), then
## wait for any beat that starts there.
func story(quest: String, step) -> bool:
	if quests == null or not quests.debug_skip_to(quest, step):
		note("story: cannot skip to %s / %s" % [quest, str(step)])
		return false
	await frames(10)
	await until(func(): return G.mode == "play" and (story_sys == null or not bool(story_sys.get("busy"))), 20.0)
	# a jump is a cut: the step's story season stands at once (systems/look/seasons.gd fades it in play)
	var lk = G.sys("look")
	var zs = lk.get("seasons") if lk else null
	if zs:
		zs.snap()
	return true


## Put her at pos (on the topmost ground under it when pos.y is 0 … or below the ground), facing yaw (0 = +z), the game
## camera behind her, the world loaded round her.
func place(pos: Vector3, yaw: float) -> void:
	if P.on_broom:
		P.dismount_broom("take")
	var gy: float = P.ground_y_at(pos.x, pos.z, maxf(pos.y, 0.0) + 400.0)
	P.teleport(Vector3(pos.x, maxf(pos.y, gy), pos.z), pos.y <= gy + 0.05)
	P.yaw = yaw
	cam.set_behind(yaw)
	cam.snap()
	settle(P.pos)
	await frames(3)


## On the broom at `speed` m/s (-1: the broom's own start), heading where she faces.
func mount(speed := -1.0) -> void:
	if not P.on_broom:
		P.mount_broom()
	if speed >= 0.0 and P.broom:
		P.broom.speed = speed
		P.broom.heading = P.yaw
		P.broom.course = P.yaw
		P.broom.vy = 0.0
	await frames(2)


## Steer like a player: her feet and the broom go where the game camera's yaw points; on the broom, forward + a camera
## pitch climbs or dives (-0.2 holds level). heading in rad (0 = +z).
func steer(heading: float, pitch := -0.2) -> void:
	cam.yaw = heading + PI
	cam.pitch = pitch


func hold(action: String, on := true) -> void:
	if on:
		inp.sim_down(action)
	else:
		inp.sim_up(action)


func tap(action: String) -> void:
	inp.sim_tap(action)


## The analog stick (-1..1 each, y forward).
func move(x: float, y: float) -> void:
	inp.sim_move(x, y)


## The camera pitch that holds the broom `height` m over the ground (or water) ahead: pass it to steer().
func broom_pitch(height: float, look_ahead := 0.35) -> float:
	var p: Vector3 = P.pos
	var sp: float = maxf(4.0, absf(P.broom.speed))
	var g := _floor_at(p.x, p.z, p.y)
	var ax: float = p.x + sin(P.broom.course) * sp * look_ahead
	var az: float = p.z + cos(P.broom.course) * sp * look_ahead
	g = maxf(g, _floor_at(ax, az, p.y))
	var vy_want := clampf((g + height - p.y) * 1.6, -6.0, 6.0)
	return asin(clampf(vy_want / (sp * 0.6), -0.84, 0.71)) - 0.2


func _floor_at(x: float, z: float, y: float) -> float:
	var g: float = P.ground_y_at(x, z, y + 2.0)
	if P.world_is_water(x, z):
		g = maxf(g, P.sea_level())
	return g


## A camera that rides with her, in her travel frame: o = {back, up, side (+ = her right), ahead (look point in front),
## look_up, fov, roll, lag (s)}. Her ground position is followed exactly (a lag there would trail her by speed × lag);
## the heading and the height are smoothed (fixed-step exponential follow, frame-exact), so turns and the broom's bob
## read soft.
func chase(o: Dictionary) -> Dictionary:
	var at: Vector3 = P.visual_pos
	var head: float = P.broom.course if P.on_broom and P.broom else P.yaw
	var k := 1.0 - exp(-STEP / maxf(float(o.get("lag", 0.25)), 1e-3))
	if _chase.is_empty():
		_chase = {"y": at.y, "head": head, "k": _k}
	elif int(_chase.k) != _k:
		_chase.y = lerpf(float(_chase.y), at.y, k)
		_chase.head = float(_chase.head) + angle_difference(float(_chase.head), head) * k
		_chase.k = _k
	var a := Vector3(at.x, float(_chase.y), at.z)
	var h: float = _chase.head
	var fwd := Vector3(sin(h), 0, cos(h))
	var right := Vector3(-cos(h), 0, sin(h))
	var pos := a - fwd * float(o.get("back", 4.5)) + Vector3.UP * float(o.get("up", 1.2)) + right * float(o.get("side", 0.0))
	var look := a + fwd * float(o.get("ahead", 6.0)) + Vector3.UP * float(o.get("look_up", 0.9))
	return {"pos": pos, "look": look, "fov": float(o.get("fov", 55.0)), "roll": float(o.get("roll", 0.0))}


## The in-play HUD (vitals, compass, prompts, toasts, place cards, the spell wheel).
func hud(on: bool) -> void:
	var L = ui.get("layers") if ui else null
	if L is Dictionary:
		for n in ["hud", "stage", "wheel"]:
			if L.has(n):
				(L[n] as CanvasItem).visible = on


## Dialogue boxes and captions.
func dialogue(on: bool) -> void:
	var L = ui.get("layers") if ui else null
	if L is Dictionary and L.has("dlg"):
		(L["dlg"] as CanvasItem).visible = on


## Pin the weather round her (weather.force: cover, rain, warmth, wind …); null gives it back to the story.
func weather(fields) -> void:
	if weather_sys and weather_sys.has_method("force"):
		weather_sys.force(fields)


## The terrain's height at (x, z) (the baked height field: no roofs, no tree crowns), for camera paths.
func ground(x: float, z: float) -> float:
	return float(world.height_at(x, z)) if world and world.has_method("height_at") else float(P.ground_y_at(x, z, 400.0))


## Load everything round pos now (world.settle: terrain, chunks, instances, colliders).
func settle(pos: Vector3) -> void:
	if world and world.has_method("settle") and pos.is_finite():
		world.settle(pos)
