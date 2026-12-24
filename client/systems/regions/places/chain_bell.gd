extends "res://systems/regions/chain.gd"
## The drowned bell of the eastern pier. Its rope still runs over the pulley and ends in a cork float. The star thread can
## pull it up, but nobody can hold it for long: it has to be set down on something, and there is only water. On ice (or on
## anything that floats) it stands; pulled once more it reaches its hook. Then it wants to be heard, and is answered.
## Learnt from the bell of Rungholt in the North Frisian mud and the net cranes on the piers of Lofoten.

const AT := Vector2(-2.45, 13.3)         # below the hook
const DECK := 1.66
const SUNK := -3.4                       # height of its crown in each of its places
const AFLOAT := 0.42
const ON_ICE := 1.34
const HUNG := 4.15
const HOLD := 11.0                       # s it can be held at the surface
const BRONZE := Color("8d7746")
enum { SUNK_, RISING, HELD, STANDS, HOISTED, HANGS, SINKING }

var _bell: Node3D
var _float: Node3D
var _rope: Node3D
var _solid: CollisionShape3D             # what flies at it meets this (a bolt passes a mere reactor)
var _mode := SUNK_
var _y := SUNK
var _hold := 0.0
var _swing := 0.0
var _rate := 0.0
var _free := 0.0                         # s until the thread can take hold again
var _reeled := false
var _slow := 0.0
var _said_bump := false
var _toll := 30.0


func _hook() -> Vector3:
	var p := spot_at(AT.x, AT.y)
	return Vector3(p.x, HUNG + 0.12, p.z)


func _deck(x: float, z: float, up := 0.0) -> Vector3:
	var p := spot_at(x, z)
	return Vector3(p.x, DECK + up, p.z)


func near() -> void:
	plant()
	hang(4)
	var b := Basis(U_, float(row.yaw))
	var k = part("crane", {"to": 420.0})
	var hook := _hook()
	for s in [-1.0, 1.0]:                                    # two bent posts from the edge of the deck, a yoke across them
		var foot_ := _deck(-1.22, AT.y + s * 0.85, -0.7)
		k.limb(foot_, _deck(-1.36, AT.y + s * 0.80, 1.5), hook + b.z * s * 0.62 + U_ * 0.16, 0.11, 0.075, 8, F.DRIFT.darkened(0.15))
		k.beam(_deck(-1.18, AT.y + s * 0.85, 0.28), hook + b.z * s * 0.62 + U_ * 0.02 - U_ * 1.1 + b.x * 0.52, 0.06, F.DRIFT)
		for q in 3:
			k.hoop(_deck(-1.22, AT.y + s * 0.85, -0.12 + 0.05 * q), 0.12, 0.016, F.ROPE_PALE, Basis(), 10, 0)
	k.limb(hook - b.z * 0.92 + U_ * 0.16, hook + U_ * 0.24, hook + b.z * 0.92 + U_ * 0.16, 0.085, 0.07, 8, F.DRIFT.darkened(0.08))
	k.hoop(hook + U_ * 0.05, 0.13, 0.035, F.IRON, Basis(b.y, b.x, -b.z), 16, 4)
	k.cord(PackedVector3Array([hook + U_ * 0.10, hook + b.x * 0.5 - U_ * 0.35, _deck(-1.25, AT.y, 1.15), _deck(-1.2, AT.y, 0.9)]), 0.022, F.ROPE_PALE, 0, 5)
	k.block(_deck(-1.16, AT.y, 0.92), Vector3(0.12, 0.5, 0.34), F.OAK, b, 9)
	for q in 4:
		k.hoop(_deck(-1.06, AT.y, 0.80 + 0.06 * q), 0.13, 0.02, F.ROPE_PALE, Basis(b.y, b.x, -b.z), 12, 0)
	k = part("bell", {"to": 420.0})                          # hangs from its crown
	k.hoop(Vector3(0, -0.05, 0), 0.075, 0.028, BRONZE.darkened(0.2), Basis(Vector3.RIGHT, PI * 0.5), 12, 4)
	k.lathe(Vector3(0, -1.06, 0), PackedVector2Array([Vector2(0.50, 0.0), Vector2(0.505, 0.05), Vector2(0.43, 0.20), Vector2(0.355, 0.46), Vector2(0.32, 0.72), Vector2(0.27, 0.86), Vector2(0.13, 0.94), Vector2(0.002, 0.95)]), BRONZE, 24, 4)
	k.lathe(Vector3(0, -1.06, 0), PackedVector2Array([Vector2(0.002, 0.84), Vector2(0.25, 0.78), Vector2(0.33, 0.44), Vector2(0.49, 0.0)]), BRONZE.darkened(0.55), 20, 4)
	for q in [[0.24, 0.432], [0.30, 0.405], [0.74, 0.322]]:
		k.hoop(Vector3(0, -1.06 + float(q[0]), 0), float(q[1]), 0.013, BRONZE.lightened(0.18), Basis(), 24, 4)
	k.limb(Vector3(0, -0.3, 0), Vector3(0.01, -0.7, 0), Vector3(0.02, -1.04, 0), 0.028, 0.022, 6, F.IRON)
	k.bead(Vector3(0.02, -1.10, 0), 0.075, 0.09, F.IRON, 4)
	for i in 34:                                             # what the sea has set on it
		var a := i * 2.4
		var h: float = k.jitter(0.02, 0.62)
		var r := lerpf(0.50, 0.335, sqrt(h / 0.62))
		k.bead(Vector3(cos(a) * r, -1.06 + h, sin(a) * r), k.jitter(0.018, 0.04), 0.03, Color("e9e2cf") if i % 3 else Color("6f9c84"))
	k = part("rope", {"to": 420.0})                          # a metre of it, drawn out in _place()
	k.cord(PackedVector3Array([Vector3(0, -0.5, 0), Vector3(0, 0.5, 0)]), 0.024, F.ROPE_PALE, 0, 6)
	k = part("float", {"to": 260.0})
	for q in 3:
		k.bead(Vector3(0, 0.02 + 0.17 * q, 0), 0.15 - 0.02 * q, 0.10, Color("d2553f") if q % 2 == 0 else Color("f3ead2"))
	solid_box(Transform3D(b, _deck(-1.2, AT.y, 0.6)), Vector3(0.3, 1.2, 2.0))


## Everything here stands on the boards.
func on_ground(x: float, z: float, up := 0.0) -> Vector3:
	var p := super(x, z, up)
	p.y = maxf(p.y, DECK + up)
	return p


func begun() -> void:
	_bell = near_root.get_node_or_null("bell")
	_float = near_root.get_node_or_null("float")
	_rope = near_root.get_node_or_null("rope")
	_solid = solid_cylinder(foot, 0.46, 1.06)
	reactor({"kind": "prop", "material": "metal", "get_pos": func(): return _bell.global_position - U_ * 1.05 if _bell else foot, "center": false,
		"radius": 0.55, "height": 1.0, "on": {"hit": func(_r, _el, pw, _i): _ring_it(float(pw))}})
	var craft = G.sys("craft")
	if craft and not _reeled:
		_reeled = true
		craft.add_reel(_thread_point, _pull)
	guests("gulls", PackedVector2Array([Vector2(foot.x + 24.0, foot.z + 16.0)]), 5.0, 20.0)


func settle_in() -> void:
	_mode = HANGS if solved else SUNK_
	_y = HUNG if solved else SUNK
	_swing = 0.0
	_rate = 0.0
	_place()


## Where the star thread takes hold: the float, then the bell's crown for as long as she pulls.
func _thread_point():
	if not awake or _bell == null or _free > 0.0 or _mode in [HOISTED, HANGS, SINKING]:
		return null
	return _float.global_position + U_ * 0.2 if _mode == SUNK_ else _bell.global_position


func _pull() -> bool:
	if _mode == SUNK_:
		if _under_foot():                                    # the ice is there already: it knocks against it from below
			_mode = SINKING
			_y = -0.6
			sound("hit_heavy", _hook() - U_ * 4.0, 0.7, 0.7)
			_burst("hit_ice", _hook() - U_ * 3.9)
			if not _said_bump:
				_said_bump = true
				say("bump")
			return true
		_mode = RISING
		sound("door_creak", _hook(), 0.8, 0.6)
		return true
	if _mode == STANDS:
		_mode = HOISTED
		sound("door_creak", _hook(), 0.8, 0.8)
		return true
	return false


## Something the bell can stand on: ice, or a thing that floats (what she has tied together from planks and barrels).
func _under_foot() -> bool:
	var h := _hook()
	var E = G.sys("elements")
	if E and not E.floes.reach(h.x, h.z).is_empty():
		return true
	var craft = G.sys("craft")
	return craft != null and not craft.parts_near(Vector3(h.x, 0.1, h.z), 0.9).is_empty()


func _ring_it(pw: float) -> void:
	if _bell == null or _mode != HANGS:
		return
	_rate += clampf(pw, 0.5, 1.6) * 2.6
	_burst("spark", _bell.global_position - U_ * 0.7, {"scale": 0.7})
	_strike(1.0)
	if not solved and hear("ring"):
		pass


func _strike(vol: float) -> void:
	var at := _bell.global_position - U_ * 0.6
	sound("shrine_bell", at, vol, 0.82)
	_ring(at, Color("ffe7b0"), 3.2 * vol + 0.6, 0.9)


func lost(i: int) -> void:
	sound("splash_big", _hook() - U_ * 4.0, 0.7)
	_burst("splash", _hook() - U_ * 4.0, {"scale": 1.3})
	_mode = HELD if i > 0 else SINKING                       # off its ice it hangs in the rope again for a while
	_hold = HOLD


func finale() -> void:
	var L = G.sys("wilds")
	var P = G.sys("player")
	if L and L.LM.has("cape_lighthouse") and P:              # the lighthouse has heard it
		var l: Dictionary = L.LM.cape_lighthouse
		var way: Vector3 = (Vector3(float(l.x), P.pos.y + 6.0, float(l.z)) - P.pos).normalized()
		sound("shrine_bell", P.pos + way * 26.0, 0.42, 0.62, 1.5)
		sound("shrine_bell", P.pos + way * 26.0, 0.34, 0.62, 3.6)


func _place() -> void:
	var h := _hook()
	var bob := 0.05 * sin(Time.get_ticks_msec() * 0.0016) if _mode in [HELD, SUNK_] else 0.0
	_bell.global_position = Vector3(h.x, _y + (bob if _mode == HELD else 0.0), h.z)
	_bell.rotation = Vector3(_swing, float(row.yaw), 0)
	_bell.visible = _y > SUNK + 0.6
	var there: bool = _mode in [STANDS, HOISTED, HANGS]
	if _solid.disabled == there:
		_solid.disabled = not there
	if there and absf(_solid.position.y - _y + 0.56) > 0.02:
		_solid.position = _bell.global_position - U_ * 0.56
	_float.visible = _mode in [SUNK_, SINKING]
	_float.global_position = Vector3(h.x, 0.02 + bob, h.z)
	_float.rotation = Vector3(0.22, 0.5, 0.3 + bob * 3.0)
	var low := _bell.global_position if _bell.visible else _float.global_position
	var l := maxf(0.05, h.y - low.y)
	_rope.global_transform = Transform3D(Basis.from_scale(Vector3(1, l, 1)), Vector3(h.x, low.y + l * 0.5, h.z))


func tick(dt: float, her: Vector3) -> void:
	super(dt, her)
	if _bell == null or chain == null or her.distance_squared_to(foot) > 40000.0:
		return
	_free = maxf(0.0, _free - dt)
	match _mode:
		RISING:
			_y = move_toward(_y, AFLOAT, dt * 1.7)
			if _y >= AFLOAT:
				_mode = HELD
				_hold = HOLD
				_burst("splash", _hook() - U_ * 4.1, {"scale": 1.2})
				sound("splash", _hook() - U_ * 4.0, 0.8)
				hear("up")
		HELD:
			_y = move_toward(_y, AFLOAT, dt * 2.0)
			_hold -= dt
			_slow -= dt
			if _slow <= 0.0:
				_slow = 0.2
				if _under_foot():
					_mode = STANDS
					_free = 0.4
					sound("hit_metal", _hook() - U_ * 4.0, 0.7, 0.7)
					hear("stands")
			if _hold <= 0.0 and _mode == HELD:
				chain._back()
				_slip()
		STANDS:
			_y = move_toward(_y, ON_ICE, dt * 2.0)
			_slow -= dt
			if _slow <= 0.0:
				_slow = 0.2
				if not _under_foot():                        # it has thawed under it
					chain._back()
					_slip()
		HOISTED:
			_y = move_toward(_y, HUNG, dt * 1.5)
			if _y >= HUNG:
				_mode = HANGS
				_rate = 1.4
				sound("hit_metal", _hook(), 0.9, 0.9)
				_strike(0.45)
				hear("hangs")
		SINKING:
			_y = move_toward(_y, SUNK, dt * 2.6)
			if _y <= SUNK:
				_mode = SUNK_
		HANGS:
			_toll -= dt
			if _toll <= 0.0 and solved:                      # the wind moves it now and then
				_toll = 46.0
				_rate += 0.7
				sound("shrine_bell", _hook() - U_, 0.22, 0.82)
	if _mode == HANGS or absf(_rate) + absf(_swing) > 0.002:
		_rate += (-_swing * 9.0 - _rate * 0.35) * dt
		_swing += _rate * dt
	_place()


func sleep() -> void:
	super()
	_bell = null
	_float = null
	_rope = null
	_solid = null
