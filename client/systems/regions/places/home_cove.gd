extends "res://systems/regions/shore.gd"
## The Fishermen's Cove below the home village: a shed, nets out to dry, and three boats left high on the sand by a spring
## tide that nobody expected. The wind of a wand sends them down their rollers and out to their moorings.
## Learnt from Beer in Devon and Étretat, where the fishing boats still live on the beach.

const F := Forms
const BOATS := [
	{"u": 0.49, "col": Color("f3ead6"), "band": Color("3f6f9c"), "sail": Color("c56a4a")},
	{"u": 0.585, "col": Color("5d9c94"), "band": Color("f3ead6"), "sail": Color("e9d8ae")},
	{"u": 0.68, "col": Color("d9654f"), "band": Color("3a4a63"), "sail": Color("7fa7bd")}]
const HIGH := 11.5             # m inland of the water's edge: where they lie, and how far out they ride
const OUT := 27.0
const PUSH := 7.6              # m a wind sends a boat down the sand
const NEAR_ENOUGH := 13.0

var hulls: Array = []          # [node, its solid, how far it has gone 0..1, wanted, bob phase]
var _away: Callable


func far() -> void:
	measure()
	var k = part("shed", {"to": 900.0})
	var at := beach(0.815, 25.0)
	F.hut(k, at + Vector3.UP * 0.25, seaward(), Vector3(6.6, 2.8, 4.6), Color("8f6a4a"), false, 2.2)
	for i in 2:                                              # a rack of oars and masts against its side
		var p := beach(0.765 + 0.010 * i, 24.0)
		for j in 5:
			k.beam(p + Vector3(0.10 * j, 0.0, 0.05 * j), p + Vector3(0.10 * j - 0.6, 3.4 + 0.2 * j, 0.4), 0.06, F.PALE_WOOD.darkened(0.05 * j), F.WOOD)


func near() -> void:
	measure()
	var rng := RandomNumberGenerator.new()
	rng.seed = 41
	wrack(rng, 700, 15.0)
	var k = part("gear", {"to": 170.0})
	var out := F.basis(seaward())
	for i in 4:                                              # nets
		var u := 0.865 + 0.040 * i
		var p := beach(u, 13.0 + 3.4 * (i % 2))
		F.net(k, p, Basis(Vector3.UP, seaward() + 0.22 * (i - 1.5)), 4.4, 1.95 + 0.08 * (i % 3), [Color("6d8f86"), Color("b98d5a"), Color("5f7fa0"), Color("9a7f5c")][i])
	for i in 3:                                              # the rollers under each boat's way
		for j in 9:
			var q := beach(float(BOATS[i].u), HIGH + 2.2 - 1.75 * j)
			if q.y < 0.05:
				continue
			var side := out.x * (0.86 + 0.05 * (j % 3))
			k.cord(PackedVector3Array([q - side + Vector3.UP * 0.06, q + side + Vector3.UP * 0.06]), 0.075, F.DRIFT.darkened(0.04 * (j % 2)), F.WOOD, 7)
	for i in 9:                                              # traps in a heap, some fallen down
		var row := 0 if i < 4 else (1 if i < 7 else 2)
		var p := beach(0.755, 18.5) + out * Vector3((i - [0, 4, 7][row]) * 0.80 - 1.2 + 0.4 * row, 0.40 * row, 0.0)
		F.pot(k, Vector3(p.x, ground(p.x, p.z) + 0.38 * row, p.z), seaward() + k.jitter(-0.14, 0.14))
	for i in 3:                                              # casks, a coil of rope, glass floats in a net bag
		var p := beach(0.790 + 0.008 * i, 21.2 + 0.7 * (i % 2))
		k.lathe(p, PackedVector2Array([Vector2(0.30, -0.1), Vector2(0.37, 0.34), Vector2(0.33, 0.78), Vector2(0.30, 0.79), Vector2(0.005, 0.76)]), F.OAK.lightened(0.05 * i), 14, F.WOOD)
		for y in [0.16, 0.60]:
			k.hoop(p + Vector3.UP * y, 0.362, 0.018, F.IRON, Basis(), 14)
	var coil := beach(0.735, 16.0)
	for j in 6:
		k.hoop(coil + Vector3.UP * (0.05 + 0.075 * j), 0.40 - 0.012 * (j % 2), 0.042, F.ROPE_PALE, Basis(Vector3.RIGHT, 0.03 * (j % 3)), 16, F.STRAW)
	for i in 11:
		var p := beach(0.838, 19.5) + Vector3(k.jitter(-0.42, 0.42), 0.0, k.jitter(-0.42, 0.42))
		p.y = ground(p.x, p.z) + 0.12 + (0.24 if i > 7 else 0.0)
		k.lathe(p, PackedVector2Array([Vector2(0.004, -0.15), Vector2(0.10, -0.11), Vector2(0.15, 0.0), Vector2(0.10, 0.11), Vector2(0.004, 0.15)]), [Color("6fb7a8"), Color("9cc9b0"), Color("4f93a8")][i % 3], 10, k.BRASS)
	var seat := beach(0.800, 20.0)
	F.bench(k, seat, seaward(), 2.0)
	for i in 3:
		var b: Dictionary = BOATS[i]
		var boat = part("boat%d" % i, {"to": 460.0})
		F.skiff(boat, Vector3.ZERO, Basis(), 5.6 - 0.3 * (i % 2), 1.85, b.col, b.band, b.sail if i != 1 else Color(0, 0, 0, 0))
		boat.lamp(Vector3(0.0, 1.62, -2.55), 0.62)
		boat.beam(Vector3(0.0, 0.7, -2.62), Vector3(0.0, 1.95, -2.60), 0.045, F.IRON, F.WOOD)
		boat.beam(Vector3(0.0, 1.93, -2.62), Vector3(0.0, 1.90, -2.42), 0.03, F.IRON, F.WOOD)


func wake() -> void:
	hulls.clear()
	var gone: Array = state().get("out", [])
	for i in 3:
		var n: Node3D = near_root.get_node_or_null("boat%d" % i)
		if n == null:
			continue
		var s := 1.0 if gone.has(i) else 0.0
		hulls.append([n, solid_box(Transform3D(), Vector3(1.5, 0.9, 4.8)), s, s, i * 2.1])
		_place(hulls[i], 0.0)
	var at := beach(0.815, 25.0)
	solid_box(Transform3D(F.basis(seaward()), at + Vector3.UP * 1.6), Vector3(6.6, 3.6, 4.6))
	_away = _cast
	G.on("spell:cast", _away)
	guests("gulls", PackedVector2Array([flat(0.75, 4.0), flat(0.4, 6.0), flat(-0.85, 5.0)]), 5.5, 19.0)
	guests("crabs", PackedVector2Array([flat(0.9, 3.0)]), 0.0, 24.0)


func sleep() -> void:
	if _away.is_valid():
		G.off("spell:cast", _away)
	hulls.clear()


func begin() -> void:
	if near_root == null:
		return
	var gone: Array = state().get("out", [])
	for i in hulls.size():
		hulls[i][2] = 1.0 if gone.has(i) else 0.0
		hulls[i][3] = hulls[i][2]


## A boat's place on its way: s 0 high on the sand, 1 at its mooring.
func _way(i: int, s: float) -> Transform3D:
	var u := float(BOATS[i].u)
	var v := lerpf(HIGH, -OUT, s)
	var q := flat(u + 0.03 * i * s, v)
	var y: float = W.height_at(q.x, q.y)
	var yaw := seaward()
	var sand := Transform3D(lie(Vector3(q.x, y, q.y), yaw, 0.9), Vector3(q.x, y + 0.14, q.y))
	var afloat := smoothstep(-0.10, -0.62, y)
	if afloat <= 0.0:
		return sand
	var t := Time.get_ticks_msec() * 0.001
	var wave := 0.05 * sin(t * 1.1 + i * 2.1) + 0.03 * sin(t * 1.83 + i)
	var turn := yaw + 0.5 * smoothstep(0.6, 1.0, s) * (i - 0.7) + 0.09 * sin(t * 0.21 + i)
	var b := Basis(Vector3.UP, turn) * Basis(Vector3.BACK, 0.045 * sin(t * 0.93 + i * 1.7)) * Basis(Vector3.RIGHT, 0.030 * sin(t * 0.71 + i))
	return sand.interpolate_with(Transform3D(b, Vector3(q.x, -0.24 + wave, q.y)), afloat)


func _place(h: Array, _dt: float) -> void:
	var i := hulls.find(h)
	var xf := _way(maxi(i, 0), h[2])
	h[0].transform = xf
	h[1].transform = Transform3D(xf.basis, xf.origin + xf.basis.y * 0.45)


func tick(dt: float, her: Vector3) -> void:
	for i in hulls.size():
		var h: Array = hulls[i]
		if h[2] < h[3]:
			var gap: float = h[3] - h[2]
			h[2] = minf(h[3], h[2] + dt * (0.10 + 0.42 * gap))
			_place(h, dt)
			if h[2] >= h[3] and h[3] < 1.0 and W.height_at(h[0].position.x, h[0].position.z) < -0.45:
				_launched(i)                                   # it floats: the rest it does by itself
		elif h[2] > 0.5 and her.distance_squared_to(h[0].position) < 160.0 * 160.0:
			_place(h, dt)


func _cast(e) -> void:
	var wind := cast_of(e, "wind")
	if wind.is_empty():
		return
	for i in hulls.size():
		var h: Array = hulls[i]
		if h[3] >= 1.0:
			continue
		var gap := Vector2(h[0].position.x - wind.from.x, h[0].position.z - wind.from.z)
		if gap.length() > NEAR_ENOUGH or gap.normalized().dot(wind.to) < 0.6:
			continue
		if wind.to.dot(-inland) < 0.45:
			say("wrong")
			return
		h[3] = minf(1.0, h[3] + PUSH * (1.7 if wind.big else 1.0) / (HIGH + OUT))
		sound("hit_wood", h[0].position, 0.5, 0.62)
		var q := flat(float(BOATS[i].u), lerpf(HIGH, -OUT, h[3]))
		if W.height_at(q.x, q.y) < -0.45:
			_launched(i)
		return


func _launched(i: int) -> void:
	hulls[i][3] = 1.0
	var st := state()
	var gone: Array = st.get("out", [])
	if gone.has(i):
		return
	gone.append(i)
	st["out"] = gone
	sound("splash_big", beach(float(BOATS[i].u), -2.0), 0.6, 1.0, 0.7)
	say("done" if gone.size() >= 3 else "one", {"n": gone.size()})
	if gone.size() >= 3:
		done()
