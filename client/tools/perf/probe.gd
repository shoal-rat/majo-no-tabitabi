extends SceneTree
## Off-screen frame-cost probe (docs/systems/look.md "Frame cost"): boots the game, stands the heroine at fixed views,
## holds a fixed camera and reads the frame cost of each view on the tier of this run. Nothing shows on the desktop:
## run it through tools/perf/run.sh (the GodotCapture agent bundle, the 1x1 window parked off the screen).
##
##   tools/godot.sh --path . --resolution 1x1 --position -30000,-30000 -s res://tools/perf/probe.gd -- --offscreen \
##       --size=1920x1080 --nosave --quality=high --perf-views=meadow,wood --perf-frames=240 --perf-out=<file.jsonl> \
##       [--perf-parts=mirror,flowers,...] [--perf-pairs=10] [--perf-shots] [--perf-tag=label]
##
## What does a part of the picture cost? Only --perf-pairs answers that: on a machine that is warm or shared, the same view
## takes half as long again a few minutes later, so two measures of two runs, or of one run with a pause between, say nothing.
## With pairs each part (--perf-parts) is drawn with and without within a second, --perf-pairs times, now one first and now
## the other; its cost is the median of the differences, with p10 and p90 beside it. A part whose p10 and p90 lie on both
## sides of zero has no cost that can be measured. Parts: PARTS below, and
##   n:<name>|<name>         every node whose name begins so (n:Grove_ all trees, n:Cast the houses' shadow twins)
##   shader:<name>=<path>    the materials of render/<name>.gdshader wear the shader at <path> meanwhile: "without" is the
##                           other one, so a cost below zero is what render/<name>.gdshader saves
##
## Per view it waits for the world to stream in and the frame to settle, then reads --perf-frames frames and bursts:
##   gpu_ms     the GPU's time for one frame. Godot's GPU timestamps read 0 on Metal (4.7.2), so the probe times bursts
##              of 14 back-to-back draws of the same frame (no game work between them): with two frames in flight each
##              draw waits for the GPU to finish the one before last, so from the 5th draw on the interval is the GPU's
##              frame time (the render thread's own CPU work, ~1-2 ms per draw, overlaps it)
##   cpu_ms     the main thread's own work per frame: the systems' _process pass + one physics step (physics held to
##              one step per frame, as at 60 fps), timed by two Stamp nodes at the ends of the process order
##   draw_ms    the probe's own draw of each frame (the debug system's forced draw is held while it measures)
##   rest_ms    the engine between frames; off-screen it draws extra frames while resources are pending
##              (draws_per_frame ~1.5), so wall_ms is not a frame time to quote
##   draws, prims, objects   RenderingServer totals for the frame (every viewport: the water mirror included)
##   vram_mb    video memory in use
## (A process's own GPU time from ioreg stood here once: it read 1-4 ms for frames of 60, so it is gone.)
## tools/perf/run.sh also samples the GPU's busy share (ioreg) next to the results: ~100 % in every window is expected
## (the bursts keep it busy); background load from other processes is not visible in it, so check for them first.
## --perf-parts without --perf-pairs: each part is switched off, measured and switched back right after a full measure
## (draws, primitives and memory with and without it: tools/perf/report.py --parts).
## Results: one JSON object per measure, appended to --perf-out (tools/perf/report.py sums them up).
## Part "wake": a broom pass is laid through the view first (systems/wake seed_pass, its clock held so nothing fades),
## and the part's cost is reading it (grass, flowers, the water's trail foam) against not reading it.

const VIEWS := {
	# name: [her x, z, camera yaw (0 = looking toward -z), camera pitch, hour]: the camera stands 5.2 m behind her, 2 m up;
	# or [her x, z, -, -, hour, camera position, point looked at] (the water view: the river's banks and trees in the
	# mirror, the parity kit's `river` setup, tools/audit/sweep/setups.json)
	"meadow": [-455.0, 150.0, 0.6, -0.08, 12.0],
	"wood": [-1506.0, 196.0, -1.57, -0.05, 12.0],
	"city": [-2160.0, -540.0, 0.0, 0.02, 12.0],
	"water": [815.0, 352.5, 0.0, 0.0, 12.0, Vector3(819.0, 2.85, 353.0), Vector3(760.0, -1.4, 345.0)],
	"flowers": [-1330.0, 305.0, 0.0, -0.12, 12.0],
	"citynight": [-2160.0, -540.0, 0.0, 0.02, 21.5],
	# the character cost (round 19): the camera 1.4 m from her in the home square, her figure over most of the frame
	"close": [2228.0, 32.0, 0.0, 0.0, 11.0, Vector3(2229.3, 20.3, 31.6), Vector3(2228.0, 20.0, 32.0)],
	# round 20's landforms (docs/systems/map-design.md), seen from the broom: the Pillar Bay from the south-east (the Moor
	# Tepui on the left), the Frostwatch from the south, the South Cliffs from the sea
	"bay": [1185.0, -620.0, 0.0, 0.0, 10.5, Vector3(1185.0, 95.0, -680.0), Vector3(890.0, 25.0, -1060.0)],
	"frost": [235.0, -235.0, 0.0, 0.0, 10.5, Vector3(235.0, 69.4, -235.0), Vector3(70.0, 150.0, -790.0)],
	"cliffs": [-760.0, 540.0, 0.0, 0.0, 10.5, Vector3(-760.0, 70.0, 700.0), Vector3(-1080.0, 35.0, 640.0)],
	# round 22: inside the clear-day cloud deck (112-178 m) over the Moor Tepui's rim, the Pillar Bay ahead and below
	# (promo 4's bay reveal at 17.3 h): the deck over the land (systems/weather cloud_veil) traces every pixel below the
	# horizon here, the sky dome every one above it (docs/systems/sky.md "Grazing rays")
	"deck": [1185.0, -620.0, 0.0, 0.0, 17.3, Vector3(1217.6, 150.8, -675.4), Vector3(1199.6, 146.5, -694.9)],
	# a running fight on the old road over the high pass (FightDriver): her charm stream, a pack of wolves and a golem,
	# one foe defeated every second and replaced, so blows, defeats and their debris are always on screen
	"fight": [-1420.0, -349.0, PI, -0.12, 11.0],
	# the 2.1.0 look test's wide view (scenes/look_test.gd, run with --look-test): the numbers in docs/systems/look.md
	# before round 10 were taken there
	"lookwide": [],
}
const PARTS := ["mirror", "flowers", "grass", "surface", "ssao", "fog", "lamps", "marks", "shadows", "clouds", "castgate",
	"wake", "her"]

## Marks the start / end of the tree's process and physics passes (process_priority / physics_process_priority at the
## ends of the order), so a frame splits into: the probe's draw, the systems' _process, their _physics_process and the
## rest (the engine's own work between frames). Godot's TIME_PROCESS monitor can't do this: it is the largest process
## time of the last second, updated once a second.
## The "fight" view's driver: keeps 4 wolves and a golem 7-10 m in front of her (camera side), streams her charm at
## the nearest (3 / s), defeats one foe every second with a heavy blow of hers (the oldest) and spawns its replacement
## 1 s later. Deterministic order (no randomness of its own) so before / after runs see the same fight.
class FightDriver extends Node:
	var g: Node
	var t := 0.0
	var kill_t := 1.0
	var charm_t := 0.0
	var queue: Array = []      # [type, slot, time to spawn]
	var slots: Array = []      # foe per slot
	const TYPES := ["wolf", "wolf", "golem", "wolf", "wolf"]
	func _ready() -> void:
		g.params["god"] = "1"
		for i in TYPES.size():
			slots.append(null)
			queue.append([TYPES[i], i, 0.0])
	func _spot(i: int) -> Vector3:
		var P = g.sys("player")
		return P.pos + Vector3((i - 2) * 2.6, 0.0, 8.5 + (i % 2) * 1.5)
	func _physics_process(dt: float) -> void:
		var C = g.sys("combat")
		var P = g.sys("player")
		if C == null or P == null:
			return
		t += dt
		for q in queue.duplicate():
			if t >= float(q[2]):
				queue.erase(q)
				var at: Vector3 = _spot(int(q[1]))
				var e = C.spawn(str(q[0]), Vector3(at.x, NAN, at.z), {"aggro": true, "yaw": PI})
				if e:
					e.ignore_calm = true
					e.rallied = true
					e.speed_mul = 0.0
				slots[int(q[1])] = e
		for e in slots:
			if e and not e.dead:
				e.cd = maxf(e.cd, 2.0)
		charm_t -= dt
		var near = null
		for e in slots:
			if e and not e.dead and (near == null or e.pos.distance_to(P.pos) < near.pos.distance_to(P.pos)):
				near = e
		var sp = g.sys("spells")
		if charm_t <= 0.0 and near and sp:
			charm_t = 1.0 / 3.0
			sp.cast("charm", "small", {"caster": "player", "team": "player", "target": near, "point": near.center()})
		if t >= kill_t:
			kill_t += 1.0
			var k := int(t) % slots.size()
			var e = slots[k]
			if e and not e.dead:
				C.hit(e, {"amount": e.hp + 50.0, "element": "earth", "source": P, "kind": "spell", "heavy": true, "force": true})
				queue.append([TYPES[k], k, t + 1.0])


class Stamp extends Node:
	var t := 0
	var tp := 0
	func _process(_dt: float) -> void:
		t = Time.get_ticks_usec()
	func _physics_process(_dt: float) -> void:
		tp = Time.get_ticks_usec()

var args := {}
var g: Node
var _first: Stamp
var _last: Stamp
var out_path := ""
var _off := {}            # part -> true while switched off
var _surf_mats := {}      # ShaderMaterial -> its "surf" (surface detail) value
var _shader_has_surf := {}
var _hidden := {}         # Node3D -> true: what an "n:" part keeps out of the picture
var _worn := {}           # ShaderMaterial -> its own shader, while a "shader:" part is off
var settle_s := 0.0


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		var kv: PackedStringArray = a.trim_prefix("--").split("=", true, 1)
		args[kv[0]] = kv[1] if kv.size() > 1 else "1"
	_run.call_deferred()


func _run() -> void:
	change_scene_to_file("res://scenes/boot.tscn")
	await process_frame
	g = root.get_node("G")
	if not g.booted_ok:
		await g.booted
	# The save flow also listens for booted. Its deferred reset used to
	# move the player back home after the first camera had been staged.
	var save = g.sys("save")
	if save and not save.started:
		await save.flow.journey_started
	out_path = ProjectSettings.globalize_path(str(args.get("perf-out", "res://.tmp/perf/probe.jsonl")))
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	g.mode = "play"
	RenderingServer.viewport_set_measure_render_time(g.sys("sky").view.get_viewport_rid(), true)
	RenderingServer.frame_pre_draw.connect(_hold_parts)
	_first = Stamp.new()
	_first.process_priority = -1000000
	_first.process_physics_priority = -1000000
	_last = Stamp.new()
	_last.process_priority = 1000000
	_last.process_physics_priority = 1000000
	root.add_child(_first)
	root.add_child(_last)
	var parts := str(args.get("perf-parts", "")).split(",", false)
	var frames := int(args.get("perf-frames", "240"))
	for v in str(args.get("perf-views", "meadow")).split(",", false):
		if not VIEWS.has(v):
			push_error("[perf] no view " + v)
			continue
		await _place(v)
		if v == "fight":
			var fd := FightDriver.new()
			fd.g = g
			root.add_child(fd)
		if "wake" in parts:
			_seed_wake(v)
		await _settle(float(args.get("perf-settle", "4")))
		if int(args.get("perf-pairs", "0")) > 0:
			for p in parts:
				if _known(p):
					await _pairs(v, p, int(args["perf-pairs"]))
			continue
		await _record(v, "", frames)
		# each part off is measured right after a full measure (the pair's difference is the part's cost), so a slow
		# drift of the GPU's clock (heat) over the run does not end up in the costs
		for i in parts.size():
			var p := parts[i]
			if not _known(p):
				continue
			if i > 0:
				await _settle(2.0)
				await _record(v, "", frames)
			_set_part(p, false)
			await _settle(2.0)
			await _record(v, p, frames)
			_set_part(p, true)
	quit()


func _known(p: String) -> bool:
	if p in PARTS or p.begins_with("n:") or p.begins_with("shader:"):
		return true
	push_error("[perf] no part " + p)
	return false


## The GPU's time for one frame (ms): back-to-back draws of the same frame, the lower quartile, so what other programs put in
## between drops out.
func _burst(draws: int) -> float:
	var a := PackedFloat64Array()
	var t := 0
	for i in draws:
		RenderingServer.force_draw(false, 0.0)
		var now := Time.get_ticks_usec()
		if i >= 4:
			a.append((now - t) / 1000.0)
		t = now
	a.sort()
	return a[a.size() / 4]


## What a part costs: the view with it and without it in turn, n times.
func _pairs(v: String, p: String, n: int) -> void:
	var draws := maxi(6, int(args.get("perf-draws", "12")))
	for on in [false, true]:   # both pictures are built before the clock runs
		_set_part(p, on)
		for i in 4:
			await process_frame
		_burst(6)
	var ms := [PackedFloat64Array(), PackedFloat64Array()]   # without, with
	var cost := PackedFloat64Array()
	for k in n:
		var now := [0.0, 0.0]
		for s: int in ([1, 0] if k % 2 == 0 else [0, 1]):
			_set_part(p, s == 1)
			await process_frame
			await process_frame
			now[s] = _burst(draws)
		_set_part(p, true)
		ms[0].append(now[0])
		ms[1].append(now[1])
		cost.append(now[1] - now[0])
	var r := {"view": v, "tier": str(g.quality.get("name", "?")), "tag": str(args.get("perf-tag", "")), "pair": p,
		"with": _stats(ms[1]), "without": _stats(ms[0]), "cost": _stats(cost)}
	print("[perf] %s %s %s: %.2f ms with, %.2f without, costs %.2f (p10 %.2f p90 %.2f) = %.0f %%" % [r.tier, v, p, r.with.med,
		r.without.med, r.cost.med, r.cost.p10, r.cost.p90, 100.0 * r.cost.med / r.with.med])
	_store(r)


func _store(r: Dictionary) -> void:
	var f := FileAccess.open(out_path, FileAccess.READ_WRITE if FileAccess.file_exists(out_path) else FileAccess.WRITE)
	f.seek_end()
	f.store_line(JSON.stringify(r))
	f.close()


func _record(v: String, off: String, frames: int) -> void:
	var r := await _measure(frames)
	r["view"] = v
	var player = g.sys("player")
	if player:
		r["player_position"] = [player.pos.x, player.pos.y, player.pos.z]
	r["tier"] = str(g.quality.get("name", "?"))
	r["off"] = off
	r["settle_s"] = settle_s
	r["tag"] = str(args.get("perf-tag", ""))
	if g.has_sys("water") and g.sys("water").has_method("mirror_stats"):
		var ms: Dictionary = g.sys("water").mirror_stats()
		r["mirror"] = {"on": ms.get("on", false), "size": str(ms.get("size", "")), "draws": ms.get("draws", 0)}
	print("[perf] %s %s off=%s gpu %.2f ms (p10 %.2f p90 %.2f) wall %.2f cpu %.2f (process %.2f physics %.2f)" % [
		r.tier, v, off, r.gpu_ms.med, r.gpu_ms.p10, r.gpu_ms.p90,
		r.wall_ms.mean, r.cpu_ms.mean, r.process_ms.mean, r.physics_ms.mean],
		" rest %.2f draw %.2f draws %d prims %d vram %.0f MB" % [r.rest_ms.mean, r.draw_ms.mean, r.draws, r.prims,
		r.vram_mb])
	print("[perf]   frames drawn per frame %.2f" % r.draws_per_frame)
	_store(r)
	if args.has("perf-shots"):
		g.sys("debug").capture("perf_%s_%s%s" % [r.tier, v, ("_no-" + off) if off != "" else ""])


## Stand her at the view's spot and hold the camera 5.2 m behind her, 2 m up, looking along yaw / pitch.
func _place(v: String) -> void:
	var row: Array = VIEWS[v]
	if row.is_empty():
		for n in g.world_root.get_children():
			if n.has_method("_camera") and n.has_method("_batch"):
				n._camera("wide")
		g.sys("sky")._hold_h = 12.0
		g.sys("sky").set_hour(12.0)
		if g.has_sys("weather") and g.sys("weather").has_method("force"):
			g.sys("weather").force({"cover": 0.3, "rain": 0.0, "warmth": 0.5, "wind": 0.3})
		return
	var P = g.sys("player")
	var W = g.sys("world")
	var y: float = W.height_at(row[0], row[1]) if W else 0.0
	var at := Vector3(row[0], y, row[1])
	if W:
		W.settle(at + Vector3(0, 2, 0))
	P.teleport(at, true)
	var yaw: float = row[2]
	var pitch: float = row[3]
	var eye: Vector3 = P.body.global_position + Vector3(sin(yaw), 0.0, cos(yaw)) * 5.2 + Vector3(0, 2.0, 0)
	var xf := Transform3D(Basis.from_euler(Vector3(pitch, yaw, 0.0)), eye)
	if row.size() >= 7:
		xf = Transform3D(Basis.IDENTITY, row[5]).looking_at(row[6], Vector3.UP)
	g.sys("camera").rig = func(c: Camera3D, _dt: float) -> bool:
		c.global_transform = xf
		c.fov = 60.0
		return true
	var sky = g.sys("sky")
	sky._hold_h = float(row[4])
	sky.set_hour(float(row[4]))
	if g.has_sys("weather") and g.sys("weather").has_method("force"):
		g.sys("weather").force({"cover": 0.3, "rain": 0.0, "warmth": 0.5, "wind": 0.3})


## Wait for the streaming to finish (no pending loads), at least `seconds`, then until the main thread's process time
## and the draw time settle (two 30-frame windows within 10 % or 2 ms; shaders compiling and things still being built
## round a new spot keep both high for 10-30 s), at most 120 s.
func _settle(seconds: float) -> void:
	var W = g.sys("world")
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 60000:
		await process_frame
		if W == null or (W._pending.is_empty() and Time.get_ticks_msec() - t0 > 1500):
			break
	var t1 := Time.get_ticks_msec()
	var prev := Vector2(1e9, 1e9)
	# settle at a capped frame rate: less heat on a fanless Mac before the timed bursts
	Engine.max_fps = int(args.get("perf-settle-fps", "20"))
	while Time.get_ticks_msec() - t1 < 120000:
		var w := await _window(30)
		var stable := absf(w.x - prev.x) < maxf(2.0, 0.1 * w.x) and absf(w.y - prev.y) < maxf(2.0, 0.1 * w.y)
		if args.has("perf-verbose"):
			print("[perf] settle %.1f s: process %.2f ms, draw %.2f ms" % [(Time.get_ticks_msec() - t0) / 1000.0, w.x, w.y])
		if stable and Time.get_ticks_msec() - t1 > seconds * 1000.0:
			break
		prev = w
	Engine.max_fps = 0
	settle_s = (Time.get_ticks_msec() - t0) / 1000.0


## Medians over `frames` frames of the main thread's process time (without the draw) and the draw time (ms); the probe
## draws each frame itself while the debug system's forced draw is held.
func _window(frames: int) -> Vector2:
	var dbg = g.sys("debug")
	var own: bool = "_offscreen" in dbg and dbg._offscreen and not DisplayServer.window_can_draw()
	if own:
		dbg._offscreen = false
	var a := PackedFloat64Array()
	var b := PackedFloat64Array()
	for i in frames:
		await process_frame
		if i > 0 and _last.t > _first.t:
			a.append((_last.t - _first.t) / 1000.0)
		var t := Time.get_ticks_usec()
		if own:
			RenderingServer.force_draw(false, root.get_process_delta_time())
		b.append((Time.get_ticks_usec() - t) / 1000.0)
	if own:
		dbg._offscreen = true
	return Vector2(_stats(a).med, _stats(b).med)


func _measure(frames: int) -> Dictionary:
	var vrid: RID = g.sys("sky").view.get_viewport_rid()
	var dbg = g.sys("debug")
	var wall := PackedFloat64Array()
	var draw := PackedFloat64Array()
	var rcpu := PackedFloat64Array()
	var draws := 0.0
	var prims := 0.0
	var objects := 0.0
	# the probe draws each frame itself (the debug system's forced draw is held), so the draw's time is known: the
	# rest of the frame is the main thread's own work (systems, physics)
	var own: bool = "_offscreen" in dbg and dbg._offscreen and not DisplayServer.window_can_draw()
	if own:
		dbg._offscreen = false
	# one physics step per frame, as at 60 fps: a slow frame would otherwise run up to 8 catch-up steps and the main
	# thread's time would grow with the GPU's
	var steps := Engine.max_physics_steps_per_frame
	Engine.max_physics_steps_per_frame = 1
	var proc := PackedFloat64Array()
	var phys := PackedFloat64Array()
	var rest := PackedFloat64Array()
	await process_frame
	var drawn0: int = dbg.drawn if "drawn" in dbg else 0
	var t_prev := Time.get_ticks_usec()
	var unix0 := Time.get_unix_time_from_system()
	for i in frames:
		await process_frame
		var t := Time.get_ticks_usec()
		# the frame before: its systems' process pass, then this frame's physics pass, the rest between
		if i > 0 and _last.t > _first.t and _last.tp > _first.tp:
			proc.append((_last.t - _first.t) / 1000.0)
			phys.append((_last.tp - _first.tp) / 1000.0)
			rest.append((t - _last.t - (_last.tp - _first.tp)) / 1000.0)
		if own:
			RenderingServer.force_draw(false, root.get_process_delta_time())
		var t2 := Time.get_ticks_usec()
		draw.append((t2 - t) / 1000.0)
		wall.append((t2 - t_prev) / 1000.0)
		t_prev = t2
		rcpu.append(RenderingServer.get_frame_setup_time_cpu() + RenderingServer.viewport_get_measured_render_time_cpu(vrid))
		draws += RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
		prims += RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)
		objects += RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_OBJECTS_IN_FRAME)
	var unix1 := Time.get_unix_time_from_system()
	var drawn: int = dbg.drawn - drawn0 if "drawn" in dbg else -1
	# GPU time: bursts of back-to-back draws of the same frame (no game work between them). With two frames in flight
	# each draw waits for the GPU to finish the one before last, so past the first draws the interval is the GPU's time
	# for one frame (the render thread's own CPU work, ~1-2 ms, overlaps it).
	var gpu := PackedFloat64Array()
	for b in int(args.get("perf-bursts", "4")):
		var ts := PackedFloat64Array()
		for i in 14:
			RenderingServer.force_draw(false, 0.0)
			ts.append(Time.get_ticks_usec())
		for i in range(4, ts.size()):
			gpu.append((ts[i] - ts[i - 1]) / 1000.0)
		await process_frame
		if own:
			RenderingServer.force_draw(false, 0.0)
	if own:
		dbg._offscreen = true
	Engine.max_physics_steps_per_frame = steps
	var cpu := PackedFloat64Array()
	for i in proc.size():
		cpu.append(proc[i] + phys[i])
	var main := PackedFloat64Array()
	for i in wall.size():
		main.append(wall[i] - draw[i])
	return {
		"t0": unix0, "t1": unix1, "own_draw": own, "draws_per_frame": snappedf(float(drawn) / frames, 0.01),
		"gpu_ms": _stats(gpu),
		"wall_ms": _stats(wall), "draw_ms": _stats(draw), "main_ms": _stats(main),
		"cpu_ms": _stats(cpu), "process_ms": _stats(proc), "physics_ms": _stats(phys), "rest_ms": _stats(rest),
		"render_cpu_ms": _stats(rcpu),
		"draws": roundi(draws / frames), "prims": roundi(prims / frames), "objects": roundi(objects / frames),
		"vram_mb": snappedf(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED) / 1048576.0, 0.1),
		"tex_mb": snappedf(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TEXTURE_MEM_USED) / 1048576.0, 0.1),
		"buf_mb": snappedf(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_BUFFER_MEM_USED) / 1048576.0, 0.1),
		"size": str(g.sys("sky").view.size),
	}


## {med, mean, p10, p90, n} of a sample (ms)
static func _stats(a: PackedFloat64Array) -> Dictionary:
	var s := a.duplicate()
	s.sort()
	var sum := 0.0
	for x in s:
		sum += x
	return {"med": snappedf(s[s.size() / 2], 0.001), "mean": snappedf(sum / s.size(), 0.001),
		"p10": snappedf(s[s.size() / 10], 0.001), "p90": snappedf(s[s.size() * 9 / 10], 0.001), "n": s.size()}


# ---- parts ------------------------------------------------------------------------------------------------------------

func _set_part(p: String, on: bool) -> void:
	if on:
		_off.erase(p)
	else:
		_off[p] = true
	var q: Dictionary = g.quality
	var sky = g.sys("sky")
	if p.begins_with("n:"):
		_hide(p.substr(2).split("|", false), on)
		return
	if p.begins_with("shader:"):
		_other_shader(p.substr(7).get_slice("=", 0), p.get_slice("=", 1), on)
		return
	match p:
		"mirror":
			if g.has_sys("water") and g.sys("water").has_method("set_mirror_scale"):
				g.sys("water").set_mirror_scale(float(q.get("water_mirror", 0.0)) if on else 0.0,
					int(q.get("water_mirror_every", 1)), bool(q.get("water_mirror_shadows", true)))
		"flowers", "grass":
			for gr in root.find_children("Grass", "Node3D", true, false):
				for c in gr.get_children():
					if str(c.name).begins_with("Flowers" if p == "flowers" else "Ring"):
						c.visible = on
		"surface":
			if not on:
				_collect_surface()
			for m: ShaderMaterial in _surf_mats:
				var k: Vector4 = _surf_mats[m]
				m.set_shader_parameter("surf", k if on else Vector4(-1.0, 0.0, 0.0, 1.0))
		"ssao":
			sky.env.ssao_enabled = on and bool(q.get("ssao", false))
		"fog":
			sky.env.volumetric_fog_enabled = on and bool(q.get("volumetric_fog", false))
		"shadows":
			sky.sun.shadow_enabled = on
		"castgate":   # off = every instance block casts in full, plants too (systems/world cast_gate, before round 11)
			if g.has_sys("world"):
				g.sys("world").cast_gate = on
		"clouds":
			sky.clouds.share = sky.clouds.SHARE if on else 0.01   # off = a picture of a few pixels
		"wake":
			if g.has_sys("wake"):
				g.sys("wake").shown = on
		"marks":
			if g.has_sys("marks"):
				g.sys("marks").set_process(on)
				if on:
					g.sys("marks")._rect_sent = Vector4.INF
		"her":   # her figure (body, clothes, face, hair, ink): the character's cost in the close view
			var P = g.sys("player") if g.has_sys("player") else null
			if P and P.get("actor"):
				P.actor.visible = on
		"lamps":
			var W = g.sys("world")
			if on and W and "_lamps" in W:
				W._lamps.night_k = -1.0   # the next update sends the night fade again


## A broom pass through the view for the "wake" part: across her spot (the land views) or down the river toward the
## point looked at (a view with its own camera), 1 m up at 20 m/s; the wake's clock is held so nothing fades.
func _seed_wake(v: String) -> void:
	var wk = g.sys("wake") if g.has_sys("wake") else null
	var row: Array = VIEWS[v]
	if wk == null or row.is_empty():
		return
	wk.clear()
	wk.frozen = true
	if row.size() >= 7:
		var a: Vector3 = row[5]
		var b: Vector3 = row[6]
		wk.seed_pass(Vector2(a.x, a.z), Vector2(b.x, b.z), 20.0, 1.0, true)
	else:
		var yaw: float = row[2]
		var c := Vector2(row[0], row[1])
		var side := Vector2(cos(yaw), -sin(yaw)) * 40.0
		wk.seed_pass(c - side, c + side, 20.0, 1.0, false)
	print("[perf] wake seeded in %s: %s" % [v, wk.stats()])


## Every node whose name begins with one of these out of the picture, and back.
func _hide(names: PackedStringArray, on: bool) -> void:
	if on:
		for n in _hidden:
			if is_instance_valid(n):
				n.visible = true
		_hidden.clear()
		return
	for n in root.find_children("*", "GeometryInstance3D", true, false):
		if n.visible and Array(names).any(func(s: String) -> bool: return str(n.name).begins_with(s)):
			_hidden[n] = true


## The materials of render/<name>.gdshader in another shader, and back in their own.
func _other_shader(name: String, path: String, on: bool) -> void:
	if on:
		for m: ShaderMaterial in _worn:
			m.shader = _worn[m]
		_worn.clear()
		return
	var own: Shader = load("res://render/%s.gdshader" % name)
	var other: Shader = load(path)
	for m in _materials():
		if m is ShaderMaterial and m.shader == own:
			_worn[m] = own
			m.shader = other


## Parts held off every frame (their systems would set them again).
func _hold_parts() -> void:
	if _off.has("shadows"):
		g.sys("sky").sun.shadow_enabled = false
	for n in _hidden:
		if is_instance_valid(n):
			n.visible = false
	if _off.has("lamps"):
		RenderingServer.global_shader_parameter_set("mv_lamp_box", Vector4(0.0, 0.0, 1.0, 0.0))
	if _off.has("marks"):
		RenderingServer.global_shader_parameter_set("mv_marks_rect", Vector4(0.0, 0.0, 0.0, 0.0))


## Every world material with surface detail (render/look.gdshaderinc mv_surface: uniform "surf") now in the scene.
func _collect_surface() -> void:
	for m in _materials():
		_surf_mat(m)


## The materials of all geometry in the scene, each once.
func _materials() -> Array:
	var out := {}
	for gi: GeometryInstance3D in root.find_children("*", "GeometryInstance3D", true, false):
		out[gi.material_override] = true
		var mesh: Mesh = null
		if gi is MeshInstance3D:
			mesh = (gi as MeshInstance3D).mesh
			for i in (gi as MeshInstance3D).get_surface_override_material_count():
				out[(gi as MeshInstance3D).get_surface_override_material(i)] = true
		elif gi is MultiMeshInstance3D and (gi as MultiMeshInstance3D).multimesh:
			mesh = (gi as MultiMeshInstance3D).multimesh.mesh
		if mesh:
			for i in mesh.get_surface_count():
				out[mesh.surface_get_material(i)] = true
	out.erase(null)
	return out.keys()


func _surf_mat(m: Material) -> void:
	if not (m is ShaderMaterial) or _surf_mats.has(m) or (m as ShaderMaterial).shader == null:
		return
	var sh: Shader = (m as ShaderMaterial).shader
	if not _shader_has_surf.has(sh):
		var has := false
		for u in sh.get_shader_uniform_list():
			if u.name == "surf":
				has = true
		_shader_has_surf[sh] = has
	if _shader_has_surf[sh]:
		var k = (m as ShaderMaterial).get_shader_parameter("surf")
		if k is Vector4 and k.y > 0.0:
			_surf_mats[m] = k
