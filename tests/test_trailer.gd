extends RefCounted
## Trailer takes (tools/trailer/): every shot file loads and has a sane timeline, the camera helpers hit their ends, and
## the camera system's rig hook poses the camera (then hands it back). Rendering a take is tools/trailer/take.sh.

const Shot = preload("res://tools/trailer/shot.gd")
const SHOTS := "res://tools/trailer/shots"


func run(t) -> void:
	_shots(t)
	_helpers(t)
	await _hook(t)


func _shots(t) -> void:
	# helper libraries a capture group shares (shots/*_lib.gd) are not shots
	var files := Array(DirAccess.get_files_at(SHOTS)).filter(func(f): return str(f).ends_with(".gd") and not str(f).ends_with("_lib.gd"))
	t.ok(files.size() >= 3, "trailer: the sample shots are there (%d)" % files.size())
	for f in files:
		var scr = load(SHOTS + "/" + str(f))
		var s = scr.new() if scr is GDScript else null
		t.ok(s is Shot, "trailer: %s extends tools/trailer/shot.gd" % f)
		if not (s is Shot):
			continue
		t.ok(s.seconds > 0.0 and s.handles >= 0.0 and s.preroll >= 0.0, "trailer: %s has a timeline" % f)
		var n: float = (s.seconds + 2.0 * s.handles) * 60.0
		t.ok(absf(n - roundf(n)) < 1e-6, "trailer: %s records a whole number of frames (%s)" % [f, n])
		t.ok(s.args is Dictionary and str(s.args.get("quality", "")) != "", "trailer: %s names its quality tier" % f)


func _helpers(t) -> void:
	var pts := [Vector3(0, 0, 0), Vector3(10, 2, 0), Vector3(10, 2, 30)]
	t.ok(Shot.spline(pts, 0.0).distance_to(pts[0]) < 1e-3 and Shot.spline(pts, 1.0).distance_to(pts[2]) < 1e-3,
		"trailer: the spline starts and ends on its keys")
	# by arc length: half way along is about half the length (10.2 + 30 m)
	var mid := Shot.spline(pts, 0.5)
	t.ok(mid.z > 7.0 and mid.z < 13.0, "trailer: the spline is paced by arc length (mid %s)" % str(mid))
	t.eq([Shot.ease01(0.0), Shot.ease01(1.0), Shot.ease01(-1.0), Shot.ease01(2.0)], [0.0, 1.0, 0.0, 1.0],
		"trailer: eases clamp to 0..1")
	t.ok(absf(Shot.along(1.5, 1.0, 2.0, "linear") - 0.5) < 1e-6, "trailer: along() is the share of the span")
	t.ok(Shot.ring(Vector3(1, 0, 1), 2.0, PI / 2.0, 3.0).distance_to(Vector3(3, 3, 1)) < 1e-4,
		"trailer: ring() puts angle PI/2 on +x")


func _hook(t) -> void:
	await t.boot()
	var g = t.root.get_node("G")
	var cam = g.sys("camera")
	if cam == null or cam.cam == null:
		t.fail("trailer: no camera")
		return
	var at := Vector3(12.0, 40.0, -7.0)
	cam.rig = func(c: Camera3D, _dt: float) -> bool:
		c.global_position = at
		c.look_at(at + Vector3(0, 0, -5), Vector3.UP)
		return true
	await t.frames(2)
	t.ok(cam.cam.global_position.distance_to(at) < 1e-3, "trailer: the rig hook poses the camera")
	t.ok(cam.forward.distance_to(Vector3(0, 0, -1)) < 1e-3, "trailer: and the camera's forward follows it")
	cam.rig = null
	cam.snap()
	await t.frames(2)
	t.ok(cam.cam.global_position.distance_to(at) > 1.0, "trailer: without the hook the game camera is back")
