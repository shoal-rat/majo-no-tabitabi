extends Node
## fx capture batch: `tools/shot.sh fx 99999 -- --fx-demo [--size=1280x720] [--fx-at=dx,dz] [--fx-only=a,b]`.
## Plays each effect on the terrain near anchor "home", holds the camera on it, captures a frame with
## G.sys("debug").capture() and moves it to .tmp/fx/<name>.png, then quits. Day shots first, then night (hour 22).

var _fx
var _c := Vector3.ZERO
var _out := ""


func _ready() -> void:
	_run.call_deferred()


func _wait_frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _wait(sec: float) -> void:
	var t0: float = _fx.now
	while _fx.now - t0 < sec:
		await get_tree().process_frame


func _gy(x: float, z: float) -> float:
	var w = G.sys("world")
	return w.height_at(x, z) if w else 0.0


func _g(dx: float, dz: float, up := 0.0) -> Vector3:
	return Vector3(_c.x + dx, _gy(_c.x + dx, _c.z + dz) + up, _c.z + dz)


func _shoot(name: String) -> void:
	var dbg = G.sys("debug")
	if dbg == null:
		return
	var p: String = dbg.capture("fx_" + name)
	var dst := _out + "/" + name + ".png"
	DirAccess.rename_absolute(p, dst)
	print("[fx-demo] ", dst)


func _frame(cam_off: Vector3, look_off: Vector3) -> void:
	var cs = G.sys("camera")
	var pos := _g(cam_off.x, cam_off.z, cam_off.y)
	var look := _g(look_off.x, look_off.z, look_off.y)
	if cs and cs.has_method("cinematic"):
		cs.cinematic(pos, look, 0.05)
	await _wait_frames(6)


func _run() -> void:
	while not G.booted_ok:
		await get_tree().process_frame
	_fx = G.sys("fx")
	_out = ProjectSettings.globalize_path("res://.tmp/fx")
	DirAccess.make_dir_recursive_absolute(_out)
	var home: Vector3 = G.sys("world").anchor("home") if G.sys("world") else Vector3.ZERO
	var off := str(G.params.get("fx-at", "0,-14")).split_floats(",")
	_c = Vector3(home.x + off[0], 0.0, home.z + off[1])
	_c.y = _gy(_c.x, _c.z)
	var only := str(G.params.get("fx-only", "")).split(",", false)
	var sky = G.sys("sky")
	if sky and not G.params.has("hour"):
		sky.set_hour(14.5)
	await _wait_frames(30)
	for night in [false, true]:
		if night:
			if sky:
				sky.set_hour(22.0)
			await _wait_frames(20)
		for shot in ["overview", "explosion", "thunder", "splash", "steam", "shatter_ice", "tornado", "flames", "decals", "sigil"]:
			if only.size() > 0 and not shot in only:
				continue
			if only.size() == 0 and shot == "overview":
				continue
			if night and not shot in ["explosion", "flames", "sigil", "thunder", "decals"]:
				continue
			_fx.clear()
			await _scene(shot)
			_shoot(shot + ("_night" if night else ""))
	_fx.clear()
	print("[fx-demo] done")
	get_tree().quit()


func _scene(shot: String) -> void:
	match shot:
		"overview":
			await _frame(Vector3(0, 70, 45), Vector3(0, 0, 0))
			for i in range(-3, 4):
				_fx.decal({"pos": _g(i * 10.0, 0), "radius": 1.2, "style": "disc", "color": Color.RED, "fade_in": 0.0})
				_fx.decal({"pos": _g(0, i * 10.0), "radius": 1.2, "style": "disc", "color": Color.BLUE, "fade_in": 0.0})
			await _wait(0.3)
		"explosion":
			await _frame(Vector3(6.5, 3, 6.5), Vector3(0, 2, 0))
			_fx.burst("explosion", _g(0, 0, 0.3), {})
			await _wait(float(G.params.get("fx-wait", 0.22)))
		"thunder":
			await _frame(Vector3(8, 3, 8), Vector3(0, 3, 0))
			_fx.bolt(_g(1.5, -2, 22), _g(0, 0, 0.1), {"ground_radius": 3.0, "branches": 3, "dur": 0.4})
			_fx.burst("hit_thunder", _g(0, 0, 0.4), {"scale": 1.4})
			await _wait(0.07)
		"splash":
			await _frame(Vector3(6, 2.5, 6), Vector3(0, 1.2, 0))
			_fx.burst("splash", _g(-1.5, 0, 0.1), {})
			_fx.burst("crown", _g(2, 0.5, 0.1), {"scale": 1.2})
			await _wait(0.3)
		"steam":
			await _frame(Vector3(7, 3, 7), Vector3(0, 2, 0))
			var e = _fx.emitter("steam", {"pos": _g(0, 0), "radius": 1.6, "height": 4.0})
			_fx.decal({"pos": _g(0, 0), "radius": 2.2, "style": "steam", "alpha": 0.6, "fade_in": 0.1})
			await _wait(1.4)
			_fx.burst("steam", _g(1.5, 1, 0.5), {"scale": 1.4})
			await _wait(0.35)
			e.stop()
		"shatter_ice":
			await _frame(Vector3(5, 2.5, 5), Vector3(0, 1, 0))
			_fx.decal({"pos": _g(0, 0), "radius": 2.0, "style": "frost", "alpha": 0.9, "fade_in": 0.05})
			_fx.burst("shatter_ice", _g(0, 0, 0.8), {"scale": 1.3})
			await _wait(0.12)
		"tornado":
			await _frame(Vector3(13, 4, 13), Vector3(0, 5, 0))
			var e = _fx.emitter("tornado", {"pos": _g(0, 0), "radius": 3.0, "height": 11.0})
			var s = _fx.shape({"kind": "cone", "pos": _g(0, 0), "radius": 3.2, "height": 11.0, "color": "wind", "alpha": 0.35, "spin": 1.5})
			_fx.decal({"pos": _g(0, 0), "radius": 4.0, "style": "disc", "color": Color("#b6f5d0"), "alpha": 0.25})
			await _wait(1.6)
			e.stop()
			s.remove(0.1)
		"flames":
			await _frame(Vector3(11, 5, 11), Vector3(0, 1, 0))
			var f = _fx.flames(420)
			var i := 0
			for a in range(-6, 7):
				for b in range(-4, 5):
					var d := Vector2(a, b).length()
					var s := clampf(1.2 - d / 6.0, 0.0, 1.0)
					if s <= 0.05:
						continue
					f.set_cell(i, _g(a * 2.0 + randf() * 0.6, b * 2.0 + randf() * 0.6), 1.5 + randf() * 0.6, s)
					_fx.mark(_c.x + a * 2.0, _c.z + b * 2.0, 1.6, "char" if s > 0.6 else "scorch", s)
					i += 1
			var em = _fx.emitter("smoke", {"pos": _g(0, 0, 2.6), "radius": 4.0})
			var eb = _fx.emitter("embers", {"pos": _g(0, 0, 0.5), "radius": 4.0})
			await _wait(1.0)
			em.stop()
			eb.stop()
		"decals":
			await _frame(Vector3(0, 9, 12), Vector3(0, 0, -1))
			_fx.decal({"pos": _g(-4, -2), "radius": 2.6, "style": "puddle"})
			_fx.decal({"pos": _g(4, -2), "radius": 2.6, "style": "lava"})
			_fx.decal({"pos": _g(-4, 4), "radius": 2.6, "style": "icesheet"})
			_fx.decal({"pos": _g(4, 4), "radius": 2.6, "style": "scorch"})
			_fx.decal({"pos": _g(0, 1), "radius": 1.6, "style": "charged"})
			_fx.decal({"pos": _g(0, -6), "radius": 2.0, "style": "mud"})
			await _wait(0.5)
		"sigil":
			await _frame(Vector3(7, 6, 7), Vector3(0, 0, 0))
			_fx.sigil(_g(0, 0), {"radius": 3.0, "dur": 0.0, "color": Color("#ffd98a")})
			_fx.ring(_g(0, 0), {"radius": 7.0, "color": Color("#ffd98a"), "dur": 1.2})
			_fx.burst("magic_circle", _g(0, 0, 0.1), {"scale": 1.2})
			await _wait(0.55)
