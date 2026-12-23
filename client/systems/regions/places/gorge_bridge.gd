extends "res://systems/regions/place.gd"
## The Knotted Bridge: a hanging bridge of plaited grass 45 m over the Westbrook's gorge. Every spring the people of both
## banks plait their own half and tie the two together in the middle; whoever crosses adds a thread to the knot.
## Learnt from the grass bridge of Q'eswachaka (woven anew each year from both ends) and the flagged footbridges of Nepal.

const F := Forms
const A := Vector3(-845.2, 0.0, -1020.3)     # the south end, the north end (y from the ground)
const B := Vector3(-812.8, 0.0, -1070.7)
const SAG := 4.2
const HALF := 0.72                            # half the walk's width
const RAIL := 1.12
const STRAW := Color("c9a765")
const DRY := Color("a88a55")
const CLOTHS := [Color("d9574a"), Color("f0b64c"), Color("f6ead0"), Color("5aa06e"), Color("4d86b8")]
const HERS := Color("8f86d8")
const LATER := 1                              # days until her thread has faded

var a := Vector3.ZERO
var b := Vector3.ZERO
var along := Vector3.FORWARD                  # level, from south to north
var side := Vector3.RIGHT
var _creak := 0.0
var _last := Vector3.INF


func _ends() -> void:
	a = on_ground(A.x, A.z, 0.42)
	b = on_ground(B.x, B.z, 0.42)
	along = Vector3(b.x - a.x, 0.0, b.z - a.z).normalized()
	side = along.cross(Vector3.UP)


## The walk's middle line, t 0 (south) to 1 (north).
func at(t: float) -> Vector3:
	return a.lerp(b, t) - Vector3.UP * (4.0 * SAG * t * (1.0 - t))


func far() -> void:
	_ends()
	var k = part("bridge")
	var n := 40
	for s in [-1.0, 1.0]:
		var foot := PackedVector3Array()
		var hand := PackedVector3Array()
		for i in n + 1:
			var t := float(i) / n
			foot.append(at(t) + side * s * HALF)
			hand.append(at(t) + side * s * (HALF + 0.16) + Vector3.UP * (RAIL + 0.55 * pow(absf(t * 2.0 - 1.0), 6.0)))
		k.cord(foot, 0.085, STRAW, F.STRAW, 6)
		k.cord(hand, 0.075, STRAW.lightened(0.05), F.STRAW, 6)
		for i in 78:
			var t := (i + 0.5) / 78.0
			var lo: Vector3 = at(t) + side * s * HALF
			var hi: Vector3 = at(t) + side * s * (HALF + 0.16) + Vector3.UP * (RAIL + 0.55 * pow(absf(t * 2.0 - 1.0), 6.0))
			var next: Vector3 = at(minf(1.0, t + 1.0 / 78.0)) + side * s * HALF
			k.beam(lo, hi, 0.030, DRY, F.STRAW)
			k.beam(hi, next, 0.022, DRY.lightened(0.08), F.STRAW)
	for q in [-0.34, 0.34]:
		var under := PackedVector3Array()
		for i in n + 1:
			under.append(at(float(i) / n) + side * q - Vector3.UP * 0.07)
		k.cord(under, 0.07, DRY, F.STRAW, 5)
	var planks := 132
	for i in planks:
		var t := (i + 0.5) / planks
		var dir := (at(minf(1.0, t + 0.004)) - at(maxf(0.0, t - 0.004))).normalized()
		var fr := Basis(side, dir.cross(side) * -1.0, dir)
		k.block(at(t) + Vector3.UP * k.jitter(-0.012, 0.012), Vector3(HALF * 2.0 + k.jitter(-0.06, 0.16), 0.045, 0.31), F.PALE_WOOD.darkened(k.jitter(0.04, 0.30)), fr.rotated(Vector3.UP, k.jitter(-0.035, 0.035)), F.WOOD)
	_gate(k, a, -1.0)
	_gate(k, b, 1.0)


## Two leaning posts in a heap of stones, a lintel with horns, the ropes going down behind to their stakes.
func _gate(k, p: Vector3, s: float) -> void:
	var out := along * s
	for q in [-1.0, 1.0]:
		var foot: Vector3 = p + side * q * 1.12 - Vector3.UP * 1.0
		foot.y = minf(foot.y, ground(foot.x, foot.z) - 0.4)
		var top: Vector3 = p + side * q * 1.0 + Vector3.UP * 3.35
		k.limb(foot, foot.lerp(top, 0.5) + side * q * 0.05, top, 0.21, 0.15, 8, F.DRIFT.darkened(0.16))
		k.bead(top + Vector3.UP * 0.05, 0.17, 0.12, F.DRIFT.darkened(0.06), F.WOOD)
		for j in 3:
			k.hoop(foot.lerp(top, 0.42 + 0.045 * j), 0.19, 0.035, STRAW, Basis(), 10, F.STRAW)
		for j in 11:
			var turn: float = TAU * j / 11.0 + k.jitter(-0.2, 0.2)
			var r: float = k.jitter(0.34, 0.66)
			var c: Vector3 = p + side * q * 1.2 + (side * cos(turn) + along * sin(turn)) * r
			c.y = ground(c.x, c.z) + k.jitter(0.0, 0.42) * (0.8 - r) * 2.0
			k.bead(c, k.jitter(0.20, 0.34), k.jitter(0.13, 0.22), F.SLATE_STONE.lightened(k.jitter(-0.02, 0.16)), F.WORN)
		var stake: Vector3 = p + side * q * 1.7 + out * 5.2
		stake.y = ground(stake.x, stake.z)
		k.beam(stake - Vector3.UP * 0.4 + out * 0.15, stake + Vector3.UP * 0.55 - out * 0.10, 0.17, F.DARK_OAK, F.WOOD)
		var hand: Vector3 = p + side * q * (HALF + 0.16) + Vector3.UP * (RAIL + 0.55)
		k.cord(PackedVector3Array([hand, hand.lerp(stake, 0.5) - Vector3.UP * 0.06, stake + Vector3.UP * 0.26]), 0.075, STRAW, F.STRAW, 6)
	k.block(p + out * 0.62 - Vector3.UP * 0.42, Vector3(1.9, 0.62, 0.95), F.SLATE_STONE.lightened(0.10), Basis(side, Vector3.UP, side.cross(Vector3.UP)), F.WORN)
	# a crooked log across, bound on with rope; bundles of grass for next spring's plaits hang from it
	k.limb(p - side * 1.62 + Vector3.UP * 2.98, p + Vector3.UP * 3.10, p + side * 1.66 + Vector3.UP * 2.92, 0.135, 0.105, 7, F.DRIFT.darkened(0.12))
	for q in [-1.0, 1.0]:
		k.bead(p + side * q * 1.02 + Vector3.UP * 2.98, 0.24, 0.20, STRAW, F.STRAW)
	for j in 4:
		var hang: Vector3 = p + side * (-0.62 + 0.42 * j) + Vector3.UP * (3.00 - 0.02 * j)
		k.beam(hang, hang - Vector3.UP * 0.22, 0.018, DRY, F.STRAW)
		k.lathe(hang - Vector3.UP * (0.80 + 0.06 * (j % 2)), PackedVector2Array([Vector2(0.10, 0.0), Vector2(0.075, 0.26), Vector2(0.035, 0.50), Vector2(0.055, 0.60)]), STRAW.lightened(0.05 * (j % 3)), 8, F.STRAW)


func near() -> void:
	var k = part("cloths", {"to": 190.0, "shadow": false})
	# strings of small cloths: along both hand ropes, and from the gates' lintels down to them
	for s in [-1.0, 1.0]:
		var i := 0
		while i < 58:
			var t := 0.03 + 0.94 * i / 57.0
			i += 1
			if absf(t - 0.5) < 0.035:
				continue
			_cloth(k, at(t) + side * s * (HALF + 0.20) + Vector3.UP * (RAIL - 0.05 + 0.55 * pow(absf(t * 2.0 - 1.0), 6.0)), at(minf(1.0, t + 0.011)) - at(t), CLOTHS[(i + int(s + 1.0)) % 5], i)
		for e in 2:
			var from: Vector3 = (a if e == 0 else b) + Vector3.UP * 3.25 + side * s * 1.0
			var t1 := 0.20 if e == 0 else 0.80
			var to: Vector3 = at(t1) + side * s * (HALF + 0.18) + Vector3.UP * RAIL
			var line := PackedVector3Array()
			for j in 9:
				var u := j / 8.0
				line.append(from.lerp(to, u) - Vector3.UP * (4.0 * 0.45 * u * (1.0 - u)))
			k.cord(line, 0.016, DRY, F.STRAW, 3)
			for j in 15:
				var u := (j + 0.7) / 15.6
				_cloth(k, from.lerp(to, u) - Vector3.UP * (4.0 * 0.45 * u * (1.0 - u)), (to - from) / 18.0, CLOTHS[(j + e) % 5], j + 31 * e)
	# the knot: two fat plaits wound round each other, and the threads of everyone who has crossed
	for s in [-1.0, 1.0]:
		var c: Vector3 = at(0.5) + side * s * (HALF + 0.18) + Vector3.UP * RAIL
		for w in 3:
			var turns := PackedVector3Array()
			for j in 25:
				var u := j / 24.0
				var ang := TAU * (2.0 * u + w / 3.0)
				var r := 0.05 + 0.14 * sin(u * PI)
				turns.append(c + along * (u - 0.5) * 1.05 + (Vector3.UP * cos(ang) + side * sin(ang)) * r)
			k.cord(turns, 0.055, STRAW.lerp(CLOTHS[w], 0.16), F.STRAW, 6)
		for j in 26:
			var from: Vector3 = c + along * k.jitter(-0.42, 0.42) + Vector3.UP * k.jitter(-0.14, 0.06) + side * s * k.jitter(0.02, 0.18)
			_thread(k, from, k.jitter(0.7, 1.9), CLOTHS[j % 5].lerp(Color("d9cdb4"), k.jitter(0.05, 0.6)), side * s)
	_hers(part("hers", {"to": 60.0, "shadow": false}), false)
	_hers(part("hers_old", {"to": 60.0, "shadow": false}), true)


## One small cloth hanging from its string, `way` along the string; it swings in the wind from its lower hem.
func _cloth(k, p: Vector3, way: Vector3, col: Color, i: int) -> void:
	var w := way.normalized() * 0.36
	var h := 0.42 + 0.05 * (i * 7 % 3)
	var old := col.lerp(Color("e8dcc2"), 0.08 + 0.10 * (i * 5 % 4))
	k.face(p - Vector3.UP * h, p + w - Vector3.UP * h, p + w, p, old, k.SILK, 1.0, 0.0)
	k.face(p + w - Vector3.UP * h, p - Vector3.UP * h, p, p + w, old.darkened(0.06), k.SILK, 1.0, 0.0)


func _thread(k, p: Vector3, long: float, col: Color, out: Vector3) -> void:
	var w := along * 0.018
	var last := p
	for j in 4:
		var u := (j + 1) / 4.0
		var q := p - Vector3.UP * long * u + out * 0.10 * sin(u * 3.0) + along * 0.05 * sin(u * 5.0 + p.x * 9.0)
		k.face(q - w, q + w, last + w, last - w, col, k.SILK, u, u - 0.25)
		k.face(q + w, q - w, last - w, last + w, col, k.SILK, u, u - 0.25)
		last = q


func _hers(k, old: bool) -> void:
	var col := HERS.lerp(Color("cfc8dc"), 0.45) if old else HERS
	var c := at(0.5) - side * (HALF + 0.18) + Vector3.UP * RAIL
	k.hoop(c + along * 0.1, 0.21, 0.022, col, Basis(side, along, side.cross(along)), 12, k.SILK)
	for q in 3:
		_thread(k, c + along * (0.06 + 0.05 * q) - Vector3.UP * 0.18, 1.5 + 0.25 * q, col.lightened(0.06 * q), -side)


func wake() -> void:
	var n := 18
	for i in n:
		var p := at(float(i) / n)
		var q := at(float(i + 1) / n)
		var dir := (q - p).normalized()
		var up := side.cross(dir)
		if up.y < 0.0:
			up = -up
		var fr := Basis(up.cross(dir), up, dir)
		var mid := (p + q) * 0.5
		solid_box(Transform3D(fr, mid - up * 0.09), Vector3(HALF * 2.0 + 0.3, 0.22, p.distance_to(q) + 0.04))
		for s in [-1.0, 1.0]:
			solid_box(Transform3D(fr, mid + side * s * (HALF + 0.20) + up * RAIL * 0.5), Vector3(0.12, RAIL, p.distance_to(q) + 0.04))
	for e: Vector3 in [a, b]:
		var out := along * (-1.0 if e == a else 1.0)
		solid_box(Transform3D(Basis(side, Vector3.UP, side.cross(Vector3.UP)), e + out * 0.62 - Vector3.UP * 0.42), Vector3(1.9, 0.62, 0.95))
		for q in [-1.0, 1.0]:
			solid_cylinder(e + side * q * 1.1 - Vector3.UP * 1.2, 0.34, 4.6)
	hotspot(at(0.5) + Vector3.UP * 0.8, 1.9, "regions.gorge_bridge.tie", _tie, func(): return not state().has("tied"))
	hotspot(at(0.5) + Vector3.UP * 0.8, 1.9, "regions.gorge_bridge.look", _look, func(): return state().has("tied"))
	var mid := at(0.5)
	guests("eagles", PackedVector2Array([Vector2(mid.x + 30.0, mid.z - 24.0), Vector2(mid.x - 40.0, mid.z + 18.0)]), 8.0, 17.0)
	guests("swallows", PackedVector2Array([Vector2(mid.x + 12.0, mid.z + 8.0)]), 5.5, 9.0)


func begin() -> void:
	_show()


## Days of play so far; one day of the clock is 1440 s.
func _today() -> int:
	var sv = G.sys("save")
	return int(float(sv.state.get("playTime", 0.0)) / 1440.0) if sv and sv.state is Dictionary else 0


func _show() -> void:
	if near_root == null:
		return
	var st := state()
	var tied := st.has("tied")
	var old := tied and _today() - int(st.get("tied", 0)) >= LATER
	for n in near_root.get_children():
		if str(n.name) == "hers":
			n.visible = tied and not old
		elif str(n.name) == "hers_old":
			n.visible = old


func _tie() -> void:
	state()["tied"] = _today()
	var P = G.sys("player")
	if P and P.has_method("act"):
		P.act("interact")
	_show()
	_ring(0.0)
	var ui = G.sys("ui")
	if ui:
		ui.toast(G.t("regions.gorge_bridge.tied"), {"dur": 5.0})
	done()


func _look() -> void:
	var ui = G.sys("ui")
	var days := _today() - int(state().get("tied", 0))
	if ui:
		ui.toast(G.t("regions.gorge_bridge.new" if days < LATER else "regions.gorge_bridge.old", {"n": days}), {"dur": 5.0})
	_show()


func _ring(wait: float) -> void:
	var au = G.sys("audio")
	if au == null:
		return
	for i in 5:
		au.sfx("bell_small", {"pos": at(0.5 + 0.08 * i), "vol": 0.35, "pitch": 1.2 + 0.12 * i, "delay": wait + 0.13 * i})


## The plaits creak under her steps.
func tick(dt: float, her: Vector3) -> void:
	_creak -= dt
	if _creak > 0.0:
		return
	_creak = 0.45
	var d := her - a
	var t := d.dot(along) / maxf(1.0, Vector2(b.x - a.x, b.z - a.z).length())
	if t < 0.04 or t > 0.96 or absf(d.dot(side)) > HALF + 0.3 or absf(her.y - at(t).y) > 0.7:
		_last = Vector3.INF
		return
	if _last != Vector3.INF and _last.distance_to(her) > 0.8:
		var au = G.sys("audio")
		if au:
			au.sfx("step_wood", {"pos": her, "vol": 0.30, "pitch": 0.72 + 0.2 * fposmod(her.x * 3.7, 1.0)})
	_last = her
