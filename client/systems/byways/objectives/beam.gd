extends "res://systems/byways/objective.gd"
## beam — turn a mirror and see where its light goes: {mark (marks/mirror.gd), stand, start: place (where the light lies at first),
## goals: [{at, r = 2.4, as}, …], reach: {at, r} (it stays inside), v = 10 (m/s), eye: [dx, up, dz] (the camera, seen from
## the light), var?, sfx?, dark? (a line while there is no sun to send)}. The stick or the movement keys lead the light over the
## ground; the mirror is heavy and swings on. Where it comes to rest on one of the goals, there it stays, and `var` keeps which.

const Lens := preload("res://systems/byways/lens.gd")
const HOLD := 1.0

var _on := false
var _p := Vector2.ZERO
var _v := Vector2.ZERO
var _rest := 0.0
var _glint := 0.0
var _since := 0.0             # s she has been at it
var _eye := Vector3.ZERO
var _look := Vector3.ZERO


func enter(_restore: bool) -> void:
	B.marks.need(str(d.mark))
	var s := place("start")
	_p = Vector2(s.x, s.z)
	hot(place("stand") + Vector3(0, 0.9, 0), "mirror", _sit, {"radius": 3.0, "priority": 6, "enabled": func(): return not _on and B.can_talk() and not over and _mirror() != null})


func _mirror():
	return B.marks.piece(str(d.mark), "mirror")


func _sit() -> void:
	if _mirror() == null:
		return
	if not _mirror().sunny():
		if d.has("dark"):
			B.toast(str(d.dark), run)
		return
	_frame(true)
	if not Lens.on(_eye, _look, place("stand"), 1.4):
		return
	_on = true
	_rest = 0.0
	_since = 0.0
	_mirror().led = true


func _frame(snap: bool) -> void:
	var p := _spot()
	var o: Array = d.eye
	var e := p + Vector3(float(o[0]), float(o[1]), float(o[2]))
	_look = p if snap else _look.lerp(p, 0.09)
	_eye = e if snap else _eye.lerp(e, 0.05)


func _spot() -> Vector3:
	var W = G.sys("world")
	return Vector3(_p.x, maxf(W.height_at(_p.x, _p.y), W.water_level_at(_p.x, _p.y)), _p.y)


func _rise() -> void:
	_on = false
	var m = _mirror()
	if m:
		m.led = false
	Lens.off()


func tick(dt: float, near: bool) -> int:
	var m = _mirror() if near else null
	if m == null:
		if _on:
			_rise()
		return 0
	if not _on:
		m.aim(_spot())
		return 0
	var I = G.sys("input")
	_since += dt
	if not Lens.open() or not m.sunny() or _since > 0.6 and (I.pressed("jump") or I.pressed("broom") or I.pressed("interact")):
		_rise()
		return 0
	# away from the camera is forward
	var o: Array = d.eye
	var f := -Vector2(float(o[0]), float(o[2])).normalized()
	var want: Vector2 = (f * I.move_y + Vector2(-f.y, f.x) * I.move_x) * num("v", 10.0)
	_v = _v.lerp(want, 1.0 - exp(-dt * (2.6 if want != Vector2.ZERO else 3.4 * slack())))
	_p += _v * dt
	var c := Places.at(d.reach.at, run)
	var mid := Vector2(c.x, c.z)
	if _p.distance_to(mid) > float(d.reach.r):
		_p = mid + (_p - mid).limit_length(float(d.reach.r))
		_v *= 0.6
	m.aim(_spot())
	_frame(false)
	Lens.along(_eye, _look)
	_glint -= dt
	if _glint <= 0.0:
		_glint = 1.6
		for g in d.goals:
			B.burst("sparkle_hang", Places.at(g.at, run) + Vector3(0, 1.0, 0), {"scale": 0.7, "color": Color("#ffe6a8")})
	for g in d.goals:
		var at := Places.at(g.at, run)
		if Vector2(at.x, at.z).distance_to(_p) < float(g.get("r", 2.4)) * slack() and _v.length() < 2.2:
			_rest += dt
			_p = _p.lerp(Vector2(at.x, at.z), 1.0 - exp(-dt * 3.0))
			if _rest < HOLD:
				return 0
			_p = Vector2(at.x, at.z)
			m.aim(_spot())
			give(str(g.get("as", "")))
			B.sfx(str(d.get("sfx", "crystal_chime")), {"pos": at, "vol": 1.0})
			B.burst("sparkle_hang", at + Vector3(0, 0.8, 0), {"scale": 1.6, "color": Color("#ffe6a8")})
			_rise()
			return 1
	_rest = 0.0
	return 0


func exit(_how: String) -> void:
	if _on:
		_rise()


func targets() -> Array:
	return [place("stand")]


func live() -> bool:
	return _on
