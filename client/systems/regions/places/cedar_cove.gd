extends "res://systems/regions/shore.gd"
## Driftwood Cove, just east of where the river of the hollow cedars meets the northern sea: whole trees come down with the floods and
## lie on the shingle until they are silver. Somebody has built a windbreak out of them, and by it stands the start of a
## cairn: seven stones that want setting one on the other with a steady hand.
## Learnt from Rialto Beach and Ruby Beach on the Olympic coast.

const F := Forms
const U_ := Vector3.UP
# from (u, v, height) to (u, v, height), radius
const TRUNKS := [
	[[-0.62, 6.0, 0.6], [-0.43, 9.0, 0.4], 0.80], [[-0.33, 3.6, 0.45], [-0.51, 2.6, 0.3], 0.55], [[-0.31, 10.5, 0.5], [-0.13, 8.4, 0.35], 0.62],
	[[-0.20, 4.4, 0.65], [-0.02, 2.6, 0.4], 0.86], [[0.06, 8.4, 0.35], [-0.03, 13.5, 0.25], 0.40], [[0.12, 3.0, 0.55], [0.31, 4.4, 0.35], 0.70],
	[[0.37, 8.2, 0.4], [0.23, 7.2, 0.25], 0.46], [[0.43, 2.6, 0.4], [0.54, 5.2, 0.3], 0.52], [[-0.47, 14.5, 0.3], [-0.36, 17.5, 0.2], 0.38]]
const CAIRN := Vector2(-0.115, 13.6)
const PILE := [[0.50, 0.17, "8d929c"], [0.44, 0.16, "b7aea2"], [0.38, 0.15, "6f7886"], [0.33, 0.135, "c7bfb2"], [0.27, 0.125, "a3917f"], [0.21, 0.115, "8d929c"], [0.14, 0.115, "e6ded0"]]
const SWAY := 0.36              # m the hand sways either way, for the widest stone

var _t := 0.0
var _foot := Vector3.ZERO
var _fall := []                 # [stone, s, side] while one rolls off
var _near := false
var _slips := 0


func _stack() -> Array:
	var st := state()
	if not (st.get("stones") is Array):
		st["stones"] = []
	return st["stones"]


func far() -> void:
	measure()
	var k = part("trunks", {"to": 1100.0})
	for i in TRUNKS.size():
		var q: Array = TRUNKS[i]
		F.drift(k, beach(q[0][0], q[0][1], q[0][2]), beach(q[1][0], q[1][1], q[1][2]), q[2], 31 + i)


func near() -> void:
	measure()
	var rng := RandomNumberGenerator.new()
	rng.seed = 55
	wrack(rng, 760, 13.0)
	var k = part("camp", {"to": 220.0})
	# the windbreak: poles leaning together over a ridge, open to the sea
	var at := beach(-0.225, 17.5)
	var b := F.basis(seaward() + 0.25)
	for s in [-1.0, 1.0]:
		k.limb(at + b * Vector3(s * 1.9, -0.4, 0.9), at + b * Vector3(s * 1.7, 1.1, 0.35), at + b * Vector3(s * 1.55, 2.35, -0.25), 0.11, 0.08, 7, F.DRIFT)
		k.limb(at + b * Vector3(s * 1.5, -0.4, -1.5), at + b * Vector3(s * 1.55, 1.1, -0.85), at + b * Vector3(s * 1.58, 2.4, -0.2), 0.10, 0.07, 7, F.DRIFT.darkened(0.08))
	k.limb(at + b * Vector3(-2.2, 2.30, -0.22), at + b * Vector3(0.0, 2.42, -0.2), at + b * Vector3(2.25, 2.28, -0.24), 0.10, 0.085, 7, F.DRIFT.lightened(0.05))
	for i in 25:
		var x := lerpf(-1.85, 1.85, i / 24.0) + rng.randf_range(-0.05, 0.05)
		k.limb(at + b * Vector3(x, -0.25, -2.0 + rng.randf_range(-0.2, 0.2)), at + b * Vector3(x * 0.98, 1.2, -1.15), at + b * Vector3(x * 0.95, 2.5 + rng.randf_range(-0.05, 0.35), -0.18), rng.randf_range(0.045, 0.085), 0.035, 6, F.DRIFT.darkened(rng.randf_range(-0.06, 0.16)))
	for s in [-1.0, 1.0]:                                    # shells on strings along its mouth
		k.swag(at + b * Vector3(s * 1.55, 2.24, -0.2), at + b * Vector3(0.0, 2.30, -0.18), 0.22, 0.018, F.ROPE_PALE)
	for i in 9:
		var x := lerpf(-1.4, 1.4, i / 8.0)
		var p := at + b * Vector3(x, 2.06 - 0.10 * (i % 3), -0.18)
		k.beam(p + U_ * 0.16, p, 0.008, F.ROPE_PALE)
		k.bead(p, 0.045, 0.055, SHELLS[i % 5], F.WORN)
	F.drift(k, at + b * Vector3(-1.5, 0.16, -0.55), at + b * Vector3(1.5, 0.16, -0.62), 0.24, 90, false)
	var fire := at + b * Vector3(0.2, 0.0, 1.75)
	fire.y = ground(fire.x, fire.z)
	for i in 10:
		var a := TAU * i / 10.0
		var p := fire + Vector3(cos(a), 0, sin(a)) * 0.52
		F.crag(k, p + U_ * 0.06, Vector3(0.15, 0.12, 0.12), a, STONES[i % 5].darkened(0.15), i, -1000.0, 1)
	for i in 6:
		var a := i * 1.1
		k.limb(fire + Vector3(cos(a), 0.05, sin(a)) * 0.40, fire + Vector3(cos(a) * 0.2, 0.16, sin(a) * 0.2), fire + Vector3(0.0, 0.34, 0.0), 0.045, 0.03, 6, Color("4a4044"))
	for i in 3:                                              # small cairns others have left
		var p := beach(-0.075 + 0.016 * i, 14.4 + 1.0 * i)
		var y := p.y
		for j in 4 + i % 2:
			var r := 0.17 - 0.028 * j
			F.crag(k, Vector3(p.x + rng.randf_range(-0.02, 0.02), y + r * 0.42, p.z), Vector3(r, r * 0.42, r * 0.8), j * 1.1, STONES[(i + j) % 5], i * 9 + j, -1000.0, 1)
			y += r * 0.76
	var rocks: Array = []
	k = part("rocks", {"to": 600.0})
	for i in 15:                                             # sea-worn blocks at the foot of the bank
		var u := rng.randf_range(-0.95, -0.60) if i % 2 else rng.randf_range(0.10, 0.75)
		var v := rng.randf_range(-9.0, -1.0) if i < 11 else rng.randf_range(12.0, 17.0)
		var p := beach(u, v)
		var s := rng.randf_range(0.6, 1.7)
		p.y = maxf(W.height_at(p.x, p.z), -1.0) + s * 0.2
		rocks.append(F.crag(k, p, Vector3(s * 1.25, s * 0.8, s), rng.randf() * TAU, Color("a3a5a4").darkened(rng.randf_range(-0.05, 0.12)), 60 + i, 0.4))
	for f: PackedVector3Array in rocks:
		solid_faces(f)
	for i in PILE.size():
		k = part("stone%d" % i, {"to": 90.0})
		F.crag(k, Vector3.ZERO, Vector3(PILE[i][0], PILE[i][1], PILE[i][0] * 0.8), i * 0.9, Color(PILE[i][2]), 200 + i, -1000.0, 2)


func wake() -> void:
	for q: Array in TRUNKS:
		var a := beach(q[0][0], q[0][1], q[0][2])
		var c := beach(q[1][0], q[1][1], q[1][2])
		var d := (c - a).normalized()
		var x := U_.cross(d).normalized()
		solid_box(Transform3D(Basis(x, d.cross(x), d), (a + c) * 0.5), Vector3(float(q[2]) * 1.5, float(q[2]) * 1.5, a.distance_to(c)))
	_foot = beach(CAIRN.x, CAIRN.y)
	hotspot(_foot + U_ * 0.7, 2.1, "regions.cedar_cove.let_go", _drop, func(): return _stack().size() < PILE.size() and _fall.is_empty())
	hotspot(_foot + U_ * 0.7, 2.1, "regions.cedar_cove.look", func(): say("whole"), func(): return _stack().size() >= PILE.size())
	guests("gulls", PackedVector2Array([flat(-0.55, 4.0), flat(0.25, 6.0)]), 5.5, 19.0)
	guests("crows", PackedVector2Array([flat(0.35, 12.0)]), 6.0, 18.0)


func begin() -> void:
	_fall = []
	_slips = 0


func _hand(i: int) -> float:
	return SWAY * (0.75 + 0.5 * float(PILE[i][0])) * (sin(_t * (1.75 + 0.22 * i)) + 0.28 * sin(_t * (3.1 + 0.3 * i) + i))


## How far off the middle a stone may be set: half its own width, less for the small ones on top.
func _allowed(i: int) -> float:
	return float(PILE[i][0]) * 0.36 + 0.02


func _drop() -> void:
	var done_ := _stack()
	var i := done_.size()
	if i >= PILE.size():
		return
	var off := _hand(i) - (float(done_[-1]) if i else 0.0)
	if absf(off) <= _allowed(i):
		_slips = 0
		done_.append(snappedf(_hand(i), 0.001))
		sound("step_stone", _foot, 0.7, 0.8 + 0.09 * i)
		if done_.size() == PILE.size():
			say("done")
			done()
		elif done_.size() in [1, 4]:
			say("up", {"n": done_.size(), "all": PILE.size()})
		return
	_slips += 1
	_fall = [i, 0.0, signf(off), _hand(i)]
	sound("rock_fall", _foot, 0.4, 1.7)
	if _slips >= 3 and i > 0:                                # a third slip takes the one below with it
		done_.pop_back()
		_slips = 0
		say("down")
	else:
		say("slip")


func tick(dt: float, her: Vector3) -> void:
	_t += dt
	_near = her.distance_squared_to(_foot) < 3.2 * 3.2
	if her.distance_squared_to(_foot) > 100.0 * 100.0:
		return
	var set_ := _stack()
	var side := F.basis(seaward()).x
	var y := _foot.y
	for i in PILE.size():
		var n: Node3D = near_root.get_node_or_null("stone%d" % i)
		if n == null:
			continue
		var high: float = PILE[i][1]
		if i < set_.size():
			n.visible = true
			n.transform = Transform3D(Basis(U_, i * 0.7), Vector3(_foot.x, y + high * 0.78, _foot.z) + side * float(set_[i]))
			y += high * 1.56
		elif not _fall.is_empty() and _fall[0] == i:
			var s: float = _fall[1] + dt
			_fall[1] = s
			var gone := Vector3(_foot.x, y + high, _foot.z) + side * (float(_fall[3]) + float(_fall[2]) * s * 1.3)
			gone.y = maxf(gone.y - 4.9 * s * s, ground(gone.x, gone.z) + high * 0.5)
			n.visible = true
			n.transform = Transform3D(Basis(F.basis(seaward()).z, -float(_fall[2]) * minf(s, 0.8) * 5.0), gone)
			if s > 1.3:
				_fall = []
		elif i == set_.size() and _near and _fall.is_empty():
			n.visible = true
			n.transform = Transform3D(Basis(U_, i * 0.7) * Basis(Vector3.RIGHT, 0.05 * sin(_t * 2.0)), Vector3(_foot.x, y + high * 0.78 + 0.16, _foot.z) + side * _hand(i))
		else:                                                # waiting beside it, in the order they will be wanted
			n.visible = true
			var p := _foot + side * (-1.0 - 0.52 * float(i % 3)) + F.basis(seaward()).z * (0.75 - 0.60 * float(i / 3))
			p.y = ground(p.x, p.z) + high * 0.55
			n.transform = Transform3D(Basis(U_, i * 1.3), p)
