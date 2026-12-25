extends "res://systems/byways/marks/piece.gd"
## boat — a small boat that carries her along the coast at its own pace: {prop, at, way: [places over the water, the last is
## where it lands], ashore: [place, place] (where she steps out, here and over there), pace = 5 (m/s), shy? (m: it lies that far
## out and comes in only while she stands at the landing and looks elsewhere), says? [[share of the way, line], …], back?
## (lines for the way home)}. She sits in it and may look about; a key takes her off in mid-water, on her broom. It waits
## where it has brought her and is home again once she is well away.

const Coast := preload("res://systems/byways/props_coast.gd")
const SEAT := Vector3(0, 0.37, -0.66)
const DRAFT := 0.18
const LOOK := 40.0

var _n: Node3D
var _keel: Keel
var _pts := PackedVector3Array()
var _len := PackedFloat32Array()
var _all := 1.0
var _s := 0.0                  # m from home
var _v := 0.0
var _dir := 1.0                # 1 outward, -1 home
var _riding := false
var _yaw := 0.0
var _shy := 0.0                # 1: it has seen her looking
var _said := 0
var _t := 0.0


class Keel:
	extends AnimatableBody3D
	## the boards under her feet, moved in step with the physics
	var boat

	func _physics_process(dt: float) -> void:
		boat.sail(dt)


func build() -> void:
	_pts.append(Places.at(d.at))
	for p in d.way:
		_pts.append(Places.at(p))
	_len.append(0.0)
	for i in range(1, _pts.size()):
		_len.append(_len[i - 1] + Places.flat(_pts[i], _pts[i - 1]))
	_all = _len[-1]
	_s = float(d.get("shy", 0.0))
	_keel = Keel.new()
	_keel.boat = self
	_keel.sync_to_physics = false
	_keel.collision_layer = 1
	_keel.collision_mask = 0
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(1.05, 0.10, 2.7)
	cs.shape = box
	cs.position = Vector3(0, 0.32, 0)
	_keel.add_child(cs)
	root.add_child(_keel)
	_n = Props.make(str(d.get("prop", "eye_boat")))
	_keel.add_child(_n)
	var a := _at(_s)
	var b := _at(_s + 1.0)
	_yaw = atan2(b.x - a.x, b.z - a.z) + PI       # its nose to the land
	_place(0.0)
	hot(Vector3.ZERO, "board", _board, {"pos": null, "get_pos": func(_o): return _keel.global_position + Vector3(0, 0.8, 0), "radius": 3.6,
		"enabled": func(): return not _riding and absf(_v) < 0.3 and (_s < 1.6 or _s > _all - 1.0) and B.can_talk() and not _pl().on_broom})
	hot(Vector3.ZERO, "flyOff", func(): _leave(true), {"pos": null, "get_pos": func(_o): return _pl().pos + Vector3(0, 0.8, 0), "radius": 3.0, "priority": 1,
		"enabled": func(): return _riding and _s > 12.0 and _s < _all - 8.0})


static func _pl():
	return G.sys("player")


## The place s metres along the way.
func _at(s: float) -> Vector3:
	s = clampf(s, 0.0, _all)
	var i := 1
	while i < _len.size() - 1 and _len[i] < s:
		i += 1
	var u := (s - _len[i - 1]) / maxf(0.01, _len[i] - _len[i - 1])
	var p0 := _pts[maxi(0, i - 2)]
	var p3 := _pts[mini(_pts.size() - 1, i + 1)]
	return _pts[i - 1].cubic_interpolate(_pts[i], p0, p3, u)


func _place(dt: float) -> void:
	var p := _at(_s)
	var water = G.sys("water")
	var y: float = (water.surface_at(p.x, p.z) if water else 0.0) - DRAFT
	var was := _keel.global_position
	_keel.global_position = Vector3(p.x, lerpf(was.y, y, 1.0 - exp(-dt * 4.0)) if dt > 0.0 else y, p.z)
	_keel.rotation = Vector3(0.030 * sin(_t * 0.9) - 0.012 * _v, _yaw, 0.045 * sin(_t * 1.23))


func _board() -> void:
	var P = _pl()
	if _riding or P == null:
		return
	P.teleport(_keel.to_global(SEAT), false)
	P.set_control(false)
	_riding = true
	_said = 0
	_dir = 1.0 if _s < _all * 0.5 else -1.0
	B.sfx("step_wood", {"pos": P.pos, "vol": 0.9})
	B.sfx("cloth_rustle", {"vol": 0.6})


## Out of the boat: on the broom in mid-water, else ashore.
func _leave(fly: bool) -> void:
	var P = _pl()
	if not _riding or P == null:
		return
	_riding = false
	P.stage_seat()
	P.set_control(true)
	if fly and P.mount_broom():
		return
	P.teleport(Places.at(d.ashore[0 if _s < _all * 0.5 else 1]) + Vector3(0, 0.1, 0), true)
	B.sfx("step_wood", {"pos": P.pos, "vol": 0.9})


## One step of the physics: the boat, and her with it.
func sail(dt: float) -> void:
	_t += dt
	var P = _pl()
	if P == null or _n == null:
		return
	var want := 0.0
	if _riding:
		var left := (_all - _s) if _dir > 0.0 else _s
		want = _dir * clampf(left * 0.55, 0.5, float(d.get("pace", 5.0)))
		if left < 0.35:
			_v = 0.0
			_leave(false)
	elif d.has("shy") and _s < _all * 0.5:
		want = _come(P)
	elif _s > 0.5 and Places.flat(P.pos, _keel.global_position) > 90.0:
		_s = float(d.get("shy", 0.0))             # nobody saw it go home
		_v = 0.0
	# it turns before it hurries
	var a := _at(_s)
	var b := _at(_s + (1.0 if want >= 0.0 else -1.0))
	if absf(want) > 0.05 and a.distance_squared_to(b) > 0.01 and not (d.has("shy") and not _riding):
		var way := atan2(b.x - a.x, b.z - a.z)
		_yaw = rotate_toward(_yaw, way, dt * (0.95 if _riding else 0.5))
		want *= maxf(0.12, cos(angle_difference(_yaw, way)))
	_v = lerpf(_v, want, 1.0 - exp(-dt * (0.9 if absf(want) > absf(_v) else 2.4)))
	_s = clampf(_s + _v * dt, 0.0, _all)
	_place(dt)
	if absf(_v) > 1.2 and int(_t * 5.0) != int((_t - dt) * 5.0):
		var water = G.sys("water")
		if water:
			water.wake(_keel.global_position, 0.35 + 0.08 * absf(_v))
	if _riding:
		if P.control and G.mode == "play":        # somebody spoke to her on the way: she still sits
			P.set_control(false)
		P.set_pos(_keel.to_global(SEAT))
		P.vel = Vector3.ZERO
		P.yaw = _yaw
		P.stage_seat(_keel.to_global(SEAT), _yaw)
		_talk()
	if int(_t * 0.4) != int((_t - dt) * 0.4) and Places.flat(P.pos, _keel.global_position) < 40.0:
		B.sfx("door_creak", {"pos": _keel.global_position, "vol": 0.30 + 0.05 * absf(_v), "pitch": randf_range(0.75, 1.0)})
		B.sfx("bubble", {"pos": _keel.global_position, "vol": 0.35, "pitch": randf_range(0.6, 0.9)})


## The shy one: it lies out there studying the horizon, and comes in behind the back of whoever waits.
func _come(P) -> float:
	var landing := Places.flat(P.pos, Places.at(d.ashore[0])) < 7.0
	var c := G.camera as Camera3D
	var seen := false
	if c and c.is_inside_tree():
		var v := _keel.global_position + Vector3(0, 0.5, 0) - c.global_position
		seen = rad_to_deg((-c.global_basis.z).angle_to(v)) < LOOK
	_shy = lerpf(_shy, 1.0 if seen else 0.0, 0.08)
	if landing and _s < 1.6:
		return 0.0
	if landing and not seen:
		return -2.6
	return 0.0 if landing or _s > float(d.shy) - 0.2 else 1.2


func _talk() -> void:
	var list: Array = d.get("says", []) if _dir > 0.0 else d.get("back", [])
	var k := _s / _all if _dir > 0.0 else 1.0 - _s / _all
	if _said < list.size() and k > float(list[_said][0]):
		B.toast(str(list[_said][1]))
		_said += 1


func tick(_dt: float) -> void:
	if _n and _n.has_node("Eyes"):
		Coast.set_eyes(_n, _shy)


## Another journey is loaded in mid-water: it has its own place for her.
func free_all() -> void:
	if _riding:
		_pl().stage_seat()
		_pl().set_control(true)
	super()
