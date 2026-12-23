extends "res://systems/byways/objective.gd"
## guide — show a rower the way home with a light: {from: place | {value of `by`: place}, by?, to: {place, r = 12, face}, v =
## 4.4, see = 26 (m her light still throws his shadow), low = 12 (m over the water: higher up she is one more star), call:
## {sfx, every, vol, pitch}, seen? (a line when he first turns after her)}. He rows with his back to the way and steers by
## his own shadow, so the boat follows her while she is near and low; where the light grows faint he ships his oars, rings
## and waits. It cannot fail. At the mooring the boat goes alongside by itself.

const DEEP := 1.1              # m of water the boat keeps under it
var _boat: Node3D
var _lamp: Node3D
var _light
var _p := Vector3.INF
var _yaw := 0.0
var _v := 0.0
var _on := false
var _sees := false
var _dark := 0.0               # s he has been without the light
var _t := 0.0
var _call := 1.0
var _stroke := 0.0
var _keep := 0.0
var _dock := -1.0
var _dock_from := Transform3D.IDENTITY


func enter(_restore: bool) -> void:
	_on = st.get("on", false)
	_p = Places.at(st.at) if st.get("at") is Array else Places.at(d.from[str(run.vars.get(str(d.by), d.from.keys()[0]))] if d.has("by") else d.from, run)
	_yaw = float(st.get("yaw", atan2(place("to").x - _p.x, place("to").z - _p.z) + 2.1))
	_boat = Props.make("home_boat")
	holder().add_child(_boat)
	_lamp = Props.make("lantern")
	holder().add_child(_lamp)
	Props.set_flame(_lamp, 1.0, 0.0)
	_float(0.0)


static func _level(x: float, z: float) -> float:
	var water = G.sys("water")
	return water.surface_at(x, z) if water else 0.0


func _float(dt: float) -> void:
	var y := lerpf(_boat.global_position.y, _level(_p.x, _p.z) - 0.20, 1.0 - exp(-dt * 4.0)) if dt > 0.0 else -0.20
	_boat.global_position = Vector3(_p.x, y, _p.z)
	_boat.rotation = Vector3(0.035 * sin(B.time * 0.9), _yaw, 0.05 * sin(B.time * 1.23) + 0.02 * _v * sin(_stroke * TAU))


func tick(dt: float, near: bool) -> int:
	var P = pl()
	_hold_light(P)
	if not near:
		return 0
	if _dock >= 0.0:
		return _alongside(dt)
	_t += dt
	var gap := Vector2(P.pos.x - _p.x, P.pos.z - _p.z)
	var dist := gap.length()
	_sees = dist < num("see", 26.0) * slack() and P.pos.y - _p.y < num("low", 12.0) * slack()
	_dark = 0.0 if _sees else _dark + dt
	if _sees and not _on:
		_on = true
		store("on", true)
		if d.has("seen"):
			B.note(str(d.seen), run)
	var want := 0.0
	if _on and _sees and dist > 3.5:
		want = num("v", 4.4) * clampf((dist - 2.0) / 6.0, 0.25, 1.0)
		_yaw += angle_difference(_yaw, atan2(gap.x, gap.y)) * (1.0 - exp(-dt * 0.9))
	_v = lerpf(_v, want, 1.0 - exp(-dt * (0.9 if want > _v else 0.45)))
	_go(dt)
	_row(dt)
	_float(dt)
	_keep -= dt
	if _keep <= 0.0:
		_keep = 3.0
		st["at"] = Places.pack(_p)
		st["yaw"] = snappedf(_yaw, 0.01)
	if _dark > 9.0 and _on:
		_dark = 0.0
		miss()
	if _on and Places.flat(_p, place("to")) < float(d.to.get("r", 12.0)):
		_dock = 0.0
		_dock_from = _boat.global_transform
		B.sfx("bell_small", {"pos": _p, "vol": 0.9, "pitch": 0.75})
	return 0


## Along its heading, as long as there is water under it; else it slides past the shoal.
func _go(dt: float) -> void:
	if _v < 0.05:
		return
	for a in [0.0, 0.7, -0.7, 1.4, -1.4]:
		var x := _p.x + sin(_yaw + a) * _v * dt
		var z := _p.z + cos(_yaw + a) * _v * dt
		var ahead_x := _p.x + sin(_yaw + a) * 2.6
		var ahead_z := _p.z + cos(_yaw + a) * 2.6
		if _deep(ahead_x, ahead_z):
			_p = Vector3(x, _p.y, z)
			return
	_v = 0.0


static func _deep(x: float, z: float) -> bool:
	var W = G.sys("world")
	return W == null or W.water_level_at(x, z) - W.height_at(x, z) > DEEP


## The oars, their splash, his bell.
func _row(dt: float) -> void:
	var was := _stroke
	_stroke = fposmod(_stroke + dt * 0.55 * clampf(_v / 3.0, 0.0, 1.0), 1.0)
	Props.set_oars(_boat, _stroke, clampf(_v / 2.0, 0.0, 1.0))
	if was < 0.3 and _stroke >= 0.3:
		B.sfx("hit_water", {"pos": _p, "vol": 0.22, "pitch": randf_range(1.2, 1.5)})
		var water = G.sys("water")
		if water:
			water.wake(_p, 0.6)
	_call -= dt
	if _call <= 0.0 and not _sees:
		_call = float(d.get("call", {}).get("every", 4.2)) * randf_range(0.85, 1.2)
		B.sfx(str(d.get("call", {}).get("sfx", "bell_small")), {"pos": _p, "vol": float(d.get("call", {}).get("vol", 1.0)), "pitch": float(d.get("call", {}).get("pitch", 0.75))})
		B.burst("sparkle_hang", _p + Vector3(0, 1.8, 0), {"scale": 1.2, "color": Color("#ffdca0")})


## The last lengths: alongside, bow to its mark.
func _alongside(dt: float) -> int:
	_dock = minf(1.0, _dock + dt / 5.0)
	var to := place("to")
	var k := _dock * _dock * (3.0 - 2.0 * _dock)
	_p = _dock_from.origin.lerp(to, k)
	_yaw = lerp_angle(_dock_from.basis.get_euler().y, Places.yaw(d.to, float(d.to.get("face", 0.0))), k)
	_v = 1.5 * (1.0 - _dock)
	_row(dt)
	_float(dt)
	return 1 if _dock >= 1.0 else 0


func _hold_light(P) -> void:
	var f := Vector3(sin(P.yaw), 0.0, cos(P.yaw))
	var at: Vector3 = P.visual_pos + (f * 1.35 + Vector3(0, 0.62, 0) if P.on_broom else f.cross(Vector3.UP) * 0.42 + f * 0.2 + Vector3(0, 1.0, 0))
	_lamp.global_position = at
	_lamp.rotation.z = 0.08 * sin(B.time * 2.0)
	Props.set_flame(_lamp, 1.0, B.time)
	var fx = G.sys("fx")
	if _light == null and fx:
		_light = fx.light(at, Color("#ffb45e"), 2.4, 13.0)
	if _light:
		_light.pos = at - Vector3(0, 0.3, 0)


## The boat stays a breath longer than its objective: the mark that keeps it at the pier is built meanwhile.
func exit(how: String) -> void:
	if _light:
		_light.remove()
	_light = null
	if how == "done" and _boat:
		_boat.reparent(B.root)
		B.get_tree().create_timer(0.8, false).timeout.connect(_boat.queue_free)
		_boat = null


func targets() -> Array:
	return [] if not _on else ([place("to")] if _dark < 2.0 else [_p])


func area() -> Dictionary:
	if _on:
		return {}
	var k: float = [1.0, 0.65, 0.4][clampi(int(_t / 45.0), 0, 2)]
	return {"p": _p + Vector3(30.0, 0, -22.0) * k, "r": 80.0 * k}


func progress() -> String:
	if not _on:
		return ""
	return B.tt("ui.guide", {"n": int(Places.flat(_p, place("to")))}) if _dark < 1.0 else B.tt("ui.guideLost")


func live() -> bool:
	return _on
