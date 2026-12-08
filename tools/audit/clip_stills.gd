extends SceneTree
## Off-screen stills of the clipping audit's top findings (tools/audit/clip_audit.gd), one JPEG per item, 960 px wide.
##
##   tools/godot.sh --path . --resolution 1x1 --position -30000,-30000 -s res://tools/audit/clip_stills.gd \
##     -- --offscreen --size=1280x720 --hour=11 [--report=<dir>] [--top=30] [--nosave]
##
## <dir> (default: majo-trailer-2/audit/clipworld beside this repo) holds report.json; the stills go to <dir>/stills/
## as NN_<kind>.jpg. For a story spot she stands on it (what the player sees); otherwise she waits behind the camera.
## The camera comes in from the most open of eight sides, through the camera system's `rig` hook.

var g: Node
var dir := ""
var top := 30
var _view := Transform3D.IDENTITY


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--report="):
			dir = a.substr(9)
		elif a.begins_with("--top="):
			top = int(a.substr(6))
	if dir == "":
		dir = ProjectSettings.globalize_path("res://").path_join("../majo-trailer-2/audit/clipworld").simplify_path()
	elif not dir.begins_with("/"):
		dir = ProjectSettings.globalize_path("res://").path_join(dir).simplify_path()
	var rep = JSON.parse_string(FileAccess.get_file_as_string(dir.path_join("report.json")))
	if not (rep is Dictionary):
		printerr("[stills] no report.json in " + dir)
		quit(1)
		return
	change_scene_to_file("res://scenes/boot.tscn")
	await process_frame
	g = root.get_node("G")
	if not g.booted_ok:
		await g.booted
	var cam = g.sys("camera")
	var P = g.sys("player")
	var W = g.sys("world")
	var D = g.sys("debug")
	if cam == null or P == null or W == null or D == null:
		printerr("[stills] camera, player, world or debug system missing")
		quit(1)
		return
	cam.rig = func(c: Camera3D, _rdt: float) -> bool:
		c.global_transform = _view
		c.fov = 60.0
		return true
	var out := dir.path_join("stills")
	DirAccess.make_dir_recursive_absolute(out)
	for f in DirAccess.get_files_at(out):
		if f.ends_with(".jpg"):
			DirAccess.remove_absolute(out.path_join(f))
	var items: Array = rep.get("items", [])
	var shown := {}
	var n := 0
	for it in items:
		if n >= top:
			break
		var p := Vector3(float(it.pos[0]), float(it.pos[1]), float(it.pos[2]))
		var sk := "%d,%d" % [int(p.x / 3.0), int(p.z / 3.0)]
		if shown.has(sk):
			continue   # one still per place
		shown[sk] = true
		n += 1
		var spot: bool = str(it.cat) == "a" and not str(it.kind).begins_with("air")
		var far := 5.0
		var up := 2.2
		var look := p + Vector3(0, 0.9, 0)
		match str(it.kind):
			"trunk_through", "crown_through", "crown_deep":
				far = 13.0
				up = 4.0
				look = p + Vector3(0, 3.0, 0)
			"grass_floor", "lawn_floor":
				var b: Array = it.get("box", [p.x - 2, p.z - 2, p.x + 2, p.z + 2])
				far = clampf(maxf(float(b[2]) - float(b[0]), float(b[3]) - float(b[1])) * 0.8, 5.0, 25.0)
				up = far * 0.45
				look = p + Vector3(0, 0.1, 0)
			"air_inside":
				far = 8.0
				up = 1.0
				look = p
		W.settle(p)
		var eye := _open_side(p, look, far, up)
		_view = Transform3D.IDENTITY.looking_at(look - eye, Vector3.UP)
		_view.origin = eye
		var stand := p if spot else eye + (eye - look).normalized() * 3.0
		P.teleport(Vector3(stand.x, stand.y if spot else W.height_at(stand.x, stand.z), stand.z), true)
		W.settle(p)
		for i in 24:
			await process_frame
		var png: String = D.capture("clip_%02d" % n)
		var img := Image.load_from_file(png)
		if img:
			img.resize(960, int(960.0 * img.get_height() / img.get_width()), Image.INTERPOLATE_LANCZOS)
			img.save_jpg(out.path_join("%02d_%s.jpg" % [n, str(it.kind)]), 0.82)
			DirAccess.remove_absolute(png)
		print("[stills] %02d %s %s" % [n, it.kind, str(it.what).left(90)])
	print("[stills] %d stills -> %s" % [n, out])
	quit(0)


## A camera spot `far` m out and `up` m over the target, on the first of eight sides (the nearest footpath's side first)
## whose line of sight to the target is open in the world's physics.
func _open_side(p: Vector3, look: Vector3, far: float, up: float) -> Vector3:
	var W = g.sys("world")
	var ss := root.world_3d.direct_space_state
	var best := Vector3.ZERO
	var best_free := -1.0
	for i in 8:
		var a := i * TAU / 8.0 + 0.4
		var e := p + Vector3(cos(a) * far, 0, sin(a) * far)
		e.y = maxf(p.y, W.height_at(e.x, e.z)) + up
		var q := PhysicsRayQueryParameters3D.create(look, e)
		var h := ss.intersect_ray(q)
		var free := 1.0 if h.is_empty() else look.distance_to(h.position) / look.distance_to(e)
		if free > best_free + 0.01:
			best_free = free
			best = e
		if h.is_empty():
			break
	return best
