extends RefCounted
## geese — nine on their way south, and the shorter arm of their line has a place free. One hears them behind her before one
## sees them; they come up beside her, a little higher, and for a while they fly no faster than she does. Whoever leans over
## to where the two threads of air run has the others' wind under her: mana comes back. After a few seconds they turn and take
## her past something she has not found yet. Then they call once and climb away; and so they do when she does not come.

const N := 9
const LAST := 6                # up to this one they sit in pairs; the fifth, on the short arm, has her behind it
const AHEAD := 5
const SIDE := 2.5              # m from bird to bird
const BACK := 3.2
const DROP := 1.25             # and each a little lower than the one before: so they stand against the sky
const GAP := 8.5               # m from her to her place while they fly beside her
const HOLD := 5.0              # m round her place that count
const NEED := 4.0              # s in it until they take her along
const MANA := 4.0              # per second
const FAR := 900.0             # m: no further than this do they lead
const WAIT := 18.0             # s beside her until they give her up
const ALONG := 75.0            # and the longest way together
const FASTER := 9.0            # m/s they come up with
const SIZE := 1.9
const WHITE := Color("f8f3e8")        # (a packed ffffff comes out black: sm_rgb adds a half)
const DARK := Color("8d8072")

var D                          # sky.gd
var slot := Vector3.ZERO
var held := 0.0
var along := -1.0              # s since she belongs to them
var goal := Vector3.INF
var _p := Vector3.ZERO         # the first of them
var _yaw := 0.0
var _bank := 0.0
var _v := Vector3.ZERO
var _t := 0.0
var _by := 0.0                 # s they have been beside her
var _off := -1.0
var _on := 1.0                 # the side of her they are on: the short arm points at her
var _at := PackedVector3Array()
var _seats := PackedVector3Array()   # where each flies, seen from the first with its nose along +z; the last one is hers
var _late := PackedFloat32Array()    # and how far behind the first it beats its wings
var _coat := Vector4.ZERO            # what they wear, packed
var _honk := 0.0
var _tips: Array = []
var _in := false
var _low_t := -1.0
var _low_y := 0.0


func begin(p: Vector3, v: Vector3) -> bool:
	if D.sky("rain") > 0.25 or (D.night() > 0.6 and D.sky("cover") > 0.55):      # by night when there is a moon to see them by
		return false
	_yaw = D.course(v)
	_on = -1.0                         # on her right: what is written stands on the left of the screen
	var f := Vector3(sin(_yaw), 0, cos(_yaw))
	slot = p - f * 44.0 + _side() * (_on * 24.0)
	if maxf(D.floor_at(slot.x, slot.z), D.ridge_ahead(p, _yaw, 140.0)) > p.y + 20.0 or D.S.still(slot.x, slot.z, 0.0):
		return false
	slot.y = maxf(p.y + 9.0, D.floor_at(slot.x, slot.z) + 14.0)
	_v = Vector3(v.x, 0, v.z) + f * FASTER
	for i in N + 1:
		var rank := (i + 1) >> 1 if i <= LAST else (4 if i == N else i - 3)     # three on the short arm, five on the long one
		var s := -_on if (i % 2 == 1 and i <= LAST) or i == N else _on
		_seats.append(Vector3(s * rank * SIDE, -DROP * rank, -rank * BACK))
		_late.append(rank * 0.7 - (i % 2) * 0.4)
	var turned := Basis(Vector3.UP, _yaw)
	_p = slot - turned * _seats[N]
	for i in N + 1:
		_at.append(_p + turned * _seats[i])
	return true


func _side() -> Vector3:
	return Vector3(cos(_yaw), 0, -sin(_yaw))


func tick(dt: float, p: Vector3) -> bool:
	_t += dt
	if _off >= 0.0:
		return _part(dt)
	var P = G.sys("player")
	var up: bool = P.on_broom or P.gliding
	var d := p.distance_to(slot)
	if d > 240.0:
		return true
	if along < 0.0:
		_beside(dt, p, P, d)
	else:
		_lead(dt, p, P)
	_fly(dt)
	_ribbons(d)
	_call(dt, d)
	if up and d < HOLD:
		held += dt
		P.mana = minf(P.max_mana, P.mana + MANA * dt)
		if not _in:
			_in = true
			D.sfx("wing_flap", {"pos": _at[AHEAD], "vol": 0.7})
			D.sfx("goose_high", {"pos": _at[AHEAD], "vol": 0.7})
		if held >= NEED and along < 0.0:
			_take_along(p)
	elif d > HOLD * 1.6:
		_in = false
		if along < 0.0:
			held = maxf(0.0, held - dt * 0.5)
	if along >= 0.0:
		along += dt
		if along > ALONG or not up or d > 80.0 or (goal.is_finite() and Vector2(goal.x - _p.x, goal.z - _p.z).length() < 60.0) or (goal == Vector3.INF and along > 14.0):
			_farewell()
	elif _by > WAIT or not up:
		_farewell()
	return false


## Up from behind, then level with her: as fast as she is, her place a few wing beats to her side. When she comes over they make room.
func _beside(dt: float, p: Vector3, P, d: float) -> void:
	var turn := clampf(angle_difference(_yaw, D.course(P.vel)) * 1.1, -0.5, 0.5)
	_yaw += turn * dt
	_bank = lerpf(_bank, turn, 1.0 - exp(-2.0 * dt))
	var gap := GAP * smoothstep(1.5, HOLD + 2.5, d)
	var to := p + _side() * (_on * gap) - slot
	if Vector2(to.x, to.z).length() < 5.0:
		if _by == 0.0 and D.S.met_n("geese") == 0:
			D.say("winds.geese.place", {}, "side", 5.0)
		_by += dt
	elif _by > 0.0 and held <= 0.0:
		_by += dt
	var pace := clampf(Vector2(P.vel.x, P.vel.z).length(), 9.0, 18.0)
	var want := Vector3(sin(_yaw), 0, cos(_yaw)) * pace + (Vector3(to.x, 0, to.z) * 0.9).limit_length(FASTER)
	_v = _v.lerp(Vector3(want.x, clampf((maxf(p.y + 0.9, _low()) - slot.y) * 0.9, -4.0, 5.0), want.z), 1.0 - exp(-3.0 * dt))


## They know the way: a wide turn to the place, no faster than she can follow, and they lean over to her when she drifts.
func _lead(dt: float, p: Vector3, P) -> void:
	var turn := 0.0
	if goal.is_finite():
		turn = clampf(angle_difference(_yaw, atan2(goal.x - _p.x, goal.z - _p.z)), -1.0, 1.0) * 0.30 * smoothstep(0.0, 2.5, along)
	_yaw += turn * dt
	_bank = lerpf(_bank, turn, 1.0 - exp(-2.0 * dt))
	var f := Vector3(sin(_yaw), 0, cos(_yaw))
	var side := _side()
	var to: Vector3 = slot - p
	var pace := clampf(Vector2(P.vel.x, P.vel.z).length() - clampf(to.dot(f) * 0.2, -2.5, 3.5), 8.0, 18.0)
	var want := f * pace - side * clampf(to.dot(side) * 0.7, -2.6, 2.6)
	_v = _v.lerp(Vector3(want.x, clampf((maxf(p.y + 0.5, _low()) - slot.y) * 0.7, -3.0, 4.5), want.z), 1.0 - exp(-2.6 * dt))


## No lower than this with the place that is hers: there may be a hill before them.
func _low() -> float:
	if _t > _low_t:
		_low_t = _t + 0.25
		_low_y = maxf(D.floor_at(slot.x, slot.z), D.ridge_ahead(slot, _yaw, 90.0)) + 13.0
	return _low_y


func _fly(dt: float) -> void:
	_p += _v * dt
	var k := 1.0 - exp(-3.2 * dt)
	var go := _v * dt
	var turned := Transform3D(Basis(Vector3.UP, _yaw), _p)
	for i in N + 1:
		_at[i] = (_at[i] + go).lerp(turned * _seats[i], k)
	slot = _at[N]


func _take_along(p: Vector3) -> void:
	along = 0.0
	D.S.met("geese")
	var l: Dictionary = D.unfound(p, 140.0, FAR, _yaw, 2.2)
	if not l.is_empty():
		goal = Vector3(float(l.x), 0.0, float(l.z))
		D.say("winds.geese.along")
	D.sfx("goose_low", {"pos": _at[0], "vol": 0.9})
	D.sfx("goose_high", {"pos": _at[AHEAD], "vol": 0.8, "delay": 0.35})


## The two threads of air from the wings in front of her place: it lies between them.
func _ribbons(d: float) -> void:
	var fx = G.sys("fx")
	if fx == null or (d > 60.0 and _tips.is_empty()):
		return
	if _tips.is_empty():
		for i in 2:
			_tips.append(fx.trail({"color": Color("eaf2fb"), "width": 0.07, "life": 0.7, "intensity": 0.5}))
	var o := _at[AHEAD] - Vector3(sin(_yaw), 0, cos(_yaw)) * 0.5
	_tips[0].push(o + _side() * 1.35)
	_tips[1].push(o - _side() * 1.35)


func _call(dt: float, d: float) -> void:
	_honk -= dt
	if _honk > 0.0:
		return
	_honk = D.rng.randf_range(2.6, 5.2) if held > 0.0 else D.rng.randf_range(1.3, 2.8)
	var i: int = D.rng.randi_range(0, N - 1)
	D.sfx("goose_low" if i % 3 else "goose_high", {"pos": _at[i], "vol": 0.75 if d < 40.0 else 1.0})


func part() -> void:
	if _off < 0.0:
		_farewell()


func _farewell() -> void:
	_off = 0.0
	for r in _tips:
		r.stop()
	D.sfx("goose_low", {"pos": _at[0], "vol": 1.0})


func _part(dt: float) -> bool:
	_off += dt
	var k := smoothstep(0.0, 2.0, _off)
	_yaw += _on * 0.26 * k * dt
	_bank = lerpf(_bank, _on * 0.30, 1.0 - exp(-1.5 * dt))
	_v = _v.lerp(Vector3(sin(_yaw) * 17.0, 4.6, cos(_yaw) * 17.0), 1.0 - exp(-1.4 * dt))
	_fly(dt)
	if _off > 1.2 and _off - dt <= 1.2:
		D.sfx("goose_high", {"pos": _at[1], "vol": 0.9})
	return _off > 15.0


func leave() -> void:
	for r in _tips:
		r.stop()


func birds(flock, rows: Dictionary, t: float) -> void:
	var q: Array = rows.goose
	var size: float = float(q[2]) * SIZE * smoothstep(0.0, 1.2, _t) * (1.0 - smoothstep(12.0, 15.0, _off))
	var b := Basis.from_euler(Vector3(-0.04 - 0.02 * _v.y, _yaw, -_bank * 0.9), EULER_ORDER_YXZ) * size
	if _coat == Vector4.ZERO:
		_coat = Vector4(_pack(WHITE), _pack(DARK), 0.0, q[3])
	var beat: float = t * float(q[5]) * TAU
	var amp: float = q[6]
	var beak: float = q[8]
	for i in N:
		flock.put(b, _at[i] + Vector3(0, 0.16 * sin(t * 1.3 + i * 2.1), 0), _coat, Vector4(beat - _late[i], amp, 0.0, beak))


static func _pack(c: Color) -> float:
	return float(roundi(c.r * 255.0) + roundi(c.g * 255.0) * 256 + roundi(c.b * 255.0) * 65536)
