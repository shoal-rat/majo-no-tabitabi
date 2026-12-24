extends "res://systems/regions/place.gd"
## 染丘, the Painted Downs (docs/systems/regions.md): ridges of banded clay, and the Spindle, a hill the wind has wound up
## like thread. On its crown stands a bobbin as big as a house with a mast through it, and a line of pennants runs from there
## to the dyers' yard. Eight pockets of coloured earth lie about the region; what she brings to the vats (dye_yard.gd)
## climbs in every cloth here at once. Through the Slot and out over the sea goes a course of cloth gates for the broom.
## Learnt from the hills of Zhangye, Landmannalaugar, the Painted Hills of Oregon, and the drying yards of old dyers' towns.

const F := Forms
const Dyes := preload("res://systems/regions/dyes.gd")
const U_ := Vector3.UP
const YARD := Vector2(1552.0, 712.0)
const LINE_END := Vector3(1543.8, 10.6, 709.5)     # x, m over the yard's floor, z: where the pennants arrive
const SADDLE := Vector2(1862.0, 821.0)
const COVE := Vector2(1594.0, 866.0)
const PAR := 46.0                                  # s for the whole course
const PATIENCE := 11.0                             # s without a gate: the ride is over
## Over the sea and up to the saddle: x, height, z, half the width.
const OUT := [[1631.0, 7.5, 886.0, 4.4], [1668.0, 10.0, 902.0, 4.6], [1707.0, 12.5, 913.0, 4.8], [1748.0, 14.0, 918.0, 4.8], [1786.0, 15.0, 912.0, 4.8],
	[1818.0, 19.0, 898.0, 4.8], [1846.0, 27.0, 880.0, 4.8], [1863.0, 37.0, 856.0, 4.8], [1862.0, 24.6, 824.0, 5.4]]

var cloth: ShaderMaterial
var _gates: Array = []                            # {p, dir, half, i}
var _gate_cloth: MultiMesh
var _next := -1                                   # the gate to come, -1: no ride
var _time := 0.0
var _wait := 0.0
var _last := Vector3.ZERO
var _pockets: Array = []                          # where the eight earths lie
var _rope := PackedVector3Array()                 # the line the pennants hang on
var _flash := PackedFloat32Array()
var _lit := -1


func make_materials() -> void:
	cloth = Dyes.cloth()


# ---- where things are ------------------------------------------------------------------------------------------------
## The ledge of the Spindle where it has climbed to a height, from the place on where the way joins it.
func ledge(height: float) -> Vector3:
	var l: Array = row.get("ledge", [])
	var joined := false
	for q: Array in l:
		joined = joined or Vector2(float(q[0]) - 1375.0, float(q[2]) - 692.0).length() < 9.0
		if joined and float(q[1]) >= height:
			return Vector3(q[0], q[1], q[2])
	return on_ground(1306.0, 742.0)


## From a spot on level ground towards a wall: the last place before it goes up.
func _foot_of(p: Vector2, towards: Vector2) -> Vector2:
	var y := ground(p.x, p.y)
	for i in range(1, 32):
		var q := p + towards * 0.25 * i
		if ground(q.x, q.y) > y + 0.9:
			return p + towards * 0.25 * maxf(0.0, i - 2.0)
	return p


func _find_pockets() -> void:
	_pockets.clear()
	var hill := Vector2(1306.0, 742.0)
	for i in 8:
		var p := Vector2.ZERO
		match i:
			0: p = Vector2(1601.0, 678.5)
			1: p = Vector2(1473.5, 681.5)
			2: p = _foot_of(Vector2(1488.0, 857.0), Vector2(0.0, 1.0))
			5: p = SADDLE + Vector2(-5.2, -3.4)
			6: p = COVE + Vector2(3.4, 3.0)
			_:
				var q := ledge({3: 68.0, 4: 94.0, 7: 126.0}[i])
				var at := Vector2(q.x, q.z)
				p = at + (hill - at).normalized() * 1.9
		_pockets.append(on_ground(p.x, p.y))


func _find_gates() -> void:
	_gates.clear()
	for t: Dictionary in row.get("trails", []):
		if str(t.id) != "slot_way":
			continue
		var s := 0.0
		var due := 90.0
		for i in range(1, t.pts.size()):
			var a := Vector3(t.pts[i - 1][0], t.pts[i - 1][1], t.pts[i - 1][2])
			var b := Vector3(t.pts[i][0], t.pts[i][1], t.pts[i][2])
			var long := Vector2(b.x - a.x, b.z - a.z).length()
			while s + long > due:
				var p := a.lerp(b, (due - s) / long)
				var d := Vector2(b.x - a.x, b.z - a.z).normalized()
				_gates.append({"p": Vector3(p.x, p.y + 3.6, p.z), "dir": Vector3(d.x, 0, d.y), "half": 2.75, "up": 2.9})
				due += 17.0                                     # closer than the Slot's bends: from one the next is in sight
			s += long
	for i in OUT.size():
		var q: Array = OUT[i]
		var p := Vector3(q[0], q[1], q[2])
		var from: Vector3 = _gates[-1].p if not _gates.is_empty() else p - Vector3(1, 0, 0)
		var to := Vector3(OUT[i + 1][0], OUT[i + 1][1], OUT[i + 1][2]) if i + 1 < OUT.size() else p + (p - from)
		var d := Vector2(to.x - from.x, to.z - from.z).normalized()
		_gates.append({"p": p, "dir": Vector3(d.x, 0, d.y), "half": q[3], "up": 3.6})


# ---- always there ----------------------------------------------------------------------------------------------------
func far() -> void:
	_find_pockets()
	_find_gates()
	var top := on_ground(1306.0, 742.0)
	_bobbin(top)
	_line(top + U_ * 13.2)
	_course()


## The bobbin on the crown of the hill, the mast through it, eight streamers.
func _bobbin(top: Vector3) -> void:
	var k = part("bobbin", {"to": 1700.0})
	k.lathe(top, PackedVector2Array([Vector2(3.3, -1.2), Vector2(3.2, 0.16), Vector2(3.0, 0.24), Vector2(0.01, 0.25)]), F.SLATE_STONE.lightened(0.1), 24, F.WORN)
	var wood := Color("a9703f")
	k.lathe(top, PackedVector2Array([Vector2(2.36, 0.22), Vector2(2.52, 0.34), Vector2(2.52, 0.62), Vector2(2.30, 0.74), Vector2(1.46, 0.80)]), wood, 28, F.WOOD)
	k.lathe(top, PackedVector2Array([Vector2(1.46, 4.82), Vector2(2.22, 4.88), Vector2(2.42, 5.00), Vector2(2.42, 5.26), Vector2(2.26, 5.36), Vector2(0.34, 5.44), Vector2(0.30, 5.9), Vector2(0.01, 5.95)]), wood.lightened(0.05), 28, F.WOOD)
	for r in [2.53, 2.43]:
		k.hoop(top + U_ * (0.48 if r > 2.5 else 5.13), r, 0.045, Color("c9964a"), Basis(), 28, k.BRASS)
	k.beam(top + U_ * 5.4, top + U_ * 17.0, 0.21, F.OAK, F.WOOD, 0.21)
	k.beam(top + Vector3(-0.9, 15.9, 0.45), top + Vector3(0.9, 15.9, -0.45), 0.09, F.OAK, F.WOOD, 0.09)
	k.bead(top + U_ * 17.2, 0.26, 0.44, Color("e4b357"), 4)
	k.hoop(top + U_ * 17.9, 0.52, 0.05, Color("e4b357"), k.axis_basis(Vector3(0.5, 0, 0.86)), 20, k.BRASS)
	var bands := []
	var streams := []
	for i in 8:
		bands.append([Transform3D(Basis().scaled(Vector3(1.55 + 0.10 * sin(i * 2.1), 0.51, 1.55 + 0.10 * sin(i * 2.1))), top + U_ * (0.78 + 0.505 * i)), i, 0.13 * i, Dyes.THREAD])
		streams.append([Transform3D(Basis().scaled(Vector3(0.66, 10.5 + 5.0 * fmod(i * 0.618, 1.0), 1.0)), top + U_ * (16.4 - 0.98 * i)), i, fmod(i * 0.37, 1.0), Dyes.STREAMER])
	_parts.append(["thread", Dyes.many(Dyes.wound(), bands), {"finish": cloth, "to": 900.0}])
	_parts.append(["streamers", Dyes.many(Dyes.weave(2, 22), streams), {"finish": cloth, "to": 2400.0, "margin": 16.0}])


## The line from the mast to the yard: a pennant every two metres, each eighth of them in one colour.
func _line(from: Vector3) -> void:
	var to := on_ground(YARD.x, YARD.y) + Vector3(LINE_END.x - YARD.x, LINE_END.y, LINE_END.z - YARD.y)
	var n := 112
	var way := PackedVector3Array()
	var rows := []
	var flat := Vector3(to.x - from.x, 0, to.z - from.z).normalized()
	for i in n + 1:
		var t := i / float(n)
		var p := from.lerp(to, t) - U_ * 8.0 * 4.0 * t * (1.0 - t)
		if i % 2 == 0:
			way.append(p)
		if i > 2 and i < n - 1:
			rows.append([Transform3D(Basis(flat, U_, flat.cross(U_)).scaled_local(Vector3(0.98, 1.45, 1.0)), p), i % 8, fmod(i * 0.618, 1.0), Dyes.PENNANT])
	_rope = way
	_parts.append(["pennants", Dyes.many(Dyes.weave(1, 3, 1.0, 0.0, true), rows), {"finish": cloth, "to": 1100.0, "shadow": false}])


## Where a bed of pure colour comes to the light: crumbled earth, a trowel, a stake with a rag of that colour.
func _pocket_heaps() -> void:
	var k = part("pockets", {"to": 330.0})
	for i in 8:
		var p: Vector3 = _pockets[i]
		var c := Dyes.earth(i).lerp(Dyes.ink(i), 0.55)
		var hill := Vector3(1306.0, p.y, 742.0)
		k.rng.seed = 60 + i
		for q in 9:
			var a := q * 2.4 + i
			var r := 0.16 + 0.125 * q
			var at := on_ground(p.x + cos(a) * r, p.z + sin(a) * r * 0.8)
			F.sack(k, at + U_ * (0.20 - 0.014 * q), Vector3(0.34 - 0.022 * q, 0.27 - 0.018 * q, 0.30 - 0.02 * q), Basis(U_, a), c.lightened(k.jitter(-0.10, 0.12) as float), 200 + i * 11 + q, 4, 3.0, 0.9)
		var side := (p - hill).cross(U_).normalized()
		var stake := on_ground(p.x + side.x * 1.15, p.z + side.z * 1.15)
		k.beam(stake - U_ * 0.3, stake + U_ * 1.9 + side * 0.08, 0.06, F.OAK, F.WOOD, 0.06)
		k.banner(stake + U_ * 1.86 + side * 0.08, 0.34, 0.95, Dyes.ink(i), 0.7 + i)
		k.beam(p + Vector3(0.18, 0.30, 0.10), p + Vector3(0.42, 0.62, 0.30), 0.035, F.OAK, F.WOOD, 0.035)


## Two poles and a cloth between them, eight in the Slot, nine over the water and up to the saddle.
func _course() -> void:
	var k = part("poles", {"to": 900.0})
	var rows := []
	for i in _gates.size():
		var g: Dictionary = _gates[i]
		var side: Vector3 = g.dir.cross(U_)
		var up: float = g.p.y + g.up
		for s in [-1.0, 1.0]:
			var x: Vector3 = g.p + side * float(g.half) * float(s)
			var low_ := maxf(ground(x.x, x.z) - 0.6, -0.5)
			var foot := Vector3(x.x, low_, x.z)
			k.beam(foot, Vector3(x.x, up + 1.5, x.z) - side * float(s) * 0.12, 0.13, F.OAK, F.WOOD, 0.13)
			k.bead(Vector3(x.x, up + 1.6, x.z) - side * float(s) * 0.12, 0.10, 0.2, Color("dfa855"), 4)
			if ground(x.x, x.z) < 0.2:                       # it stands on a float
				k.lathe(Vector3(x.x, 0.0, x.z), PackedVector2Array([Vector2(0.4, -0.5), Vector2(0.82, -0.2), Vector2(0.86, 0.12), Vector2(0.62, 0.36), Vector2(0.10, 0.42)]), Color("c77b4a"), 14, F.WOOD)
				k.hoop(Vector3(x.x, 0.10, x.z), 0.87, 0.05, Color("e9dcc0"), Basis(), 18, 0)
			rows.append([Transform3D(Basis(side, U_, side.cross(U_)).scaled_local(Vector3(0.62, 3.6, 1.0)), Vector3(x.x, up + 0.1, x.z) - side * float(s) * 0.52), i % 8, fmod(i * 0.41 + s, 1.0), Dyes.GATE])
		k.beam(g.p + side * (float(g.half) + 0.25) + U_ * g.up, g.p - side * (float(g.half) + 0.25) + U_ * g.up, 0.09, F.OAK, F.WOOD, 0.09)
		rows.append([Transform3D(Basis(side, U_, side.cross(U_)).scaled_local(Vector3(float(g.half) * 2.0 - 1.4, 1.25, 1.0)), g.p + U_ * g.up), i % 8, fmod(i * 0.41, 1.0), Dyes.GATE])
	_gate_cloth = Dyes.many(Dyes.weave(8, 8, 0.8, 0.6), rows)
	_parts.append(["gates", _gate_cloth, {"finish": cloth, "to": 900.0}])


# ---- near by ---------------------------------------------------------------------------------------------------------
## Along the foot of the Slot's walls lies what the rain has brought down: low heaps of the same clay (the ground's own
## shader gives them the bed they lie in), and tall grass between them.
func _fallen() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 611
	var heaps := PackedFloat32Array()
	var tufts := PackedFloat32Array()
	var way: Array = []
	for t: Dictionary in row.get("trails", []):
		if str(t.id) == "slot_way":
			way = t.pts
	for i in range(1, way.size()):
		var a := Vector2(way[i - 1][0], way[i - 1][2])
		var b := Vector2(way[i][0], way[i][2])
		var n := maxi(1, int(a.distance_to(b) / 1.25))
		var out := (b - a).normalized().orthogonal()
		for q in n:
			var c := a.lerp(b, (q + rng.randf()) / n)
			for s: float in [-1.0, 1.0]:
				var foot := _wall_foot(c, out * s)
				if foot == Vector2.INF:
					continue
				var p := foot + out * s * rng.randf_range(-0.5, 0.55)
				var size := rng.randf_range(0.75, 1.75)
				var lean := Vector3(-out.x * s * 0.30, 1.0, -out.y * s * 0.30).normalized()
				var turn := Basis(Quaternion(U_, lean)) * Basis(U_, rng.randf() * TAU)
				heaps.append_array(row_of(Transform3D(turn.scaled(Vector3(size, size * rng.randf_range(0.6, 1.0), size)), on_ground(p.x, p.y, -0.12))))
				if rng.randf() < 0.34:
					var g := foot - out * s * rng.randf_range(0.5, 1.3)
					tufts.append_array(row_of(Transform3D(Basis(U_, rng.randf() * TAU).scaled(Vector3.ONE * rng.randf_range(0.6, 1.15)), on_ground(g.x, g.y, -0.04))))
	sow("fallen clay", _clod(), heaps, {"finish": "rock", "to": 190.0, "cell": 90.0})
	_talus(way)
	var k := Kit.new()
	k.rng.seed = 21
	for i in 22:                                             # a tussock with rosy plumes
		var a := i * 2.4
		var far_out: float = 0.16 + 0.42 * k.rng.randf()
		var tall: float = 0.55 + 0.75 * k.rng.randf()
		var tip := Vector3(sin(a) * far_out, tall, cos(a) * far_out)
		k.limb(Vector3(sin(a) * 0.07, 0, cos(a) * 0.07), Vector3(tip.x * 0.35, tall * 0.66, tip.z * 0.35), tip, 0.012, 0.003, 3, Color("a8a35a").lerp(Color("d6bf7c"), k.rng.randf()))
		if i % 3 == 0:                                        # the head: a dozen fine hairs that hang over to one side
			var rose := Color("e3a3a0").lerp(Color("f1d3c0"), k.rng.randf())
			var way_out := Vector3(tip.x, 0, tip.z).normalized()
			for q in 12:
				var from := tip * lerpf(0.86, 1.04, q / 11.0)
				var to := from + (way_out * 0.55 + U_ * lerpf(0.75, 0.25, q / 11.0) + k.radial(q * 2.4) * 0.45).normalized() * lerpf(0.20, 0.11, q / 11.0)
				var half := (to - from).cross(k.radial(q * 1.7)).normalized() * 0.009
				var mid := from.lerp(to, 0.45) + U_ * 0.012
				k.face(from, mid + half, to, mid - half, rose.lightened(0.05 * (q % 3)))
				k.face(from, mid - half, to, mid + half, rose.lightened(0.05 * (q % 3)))
	sow("plumes", k.build(), tufts, {"to": 130.0, "cell": 90.0, "shadow": false})


## The foot of the Slot's walls. The ground's grid is two metres wide and would end there in a row of tents, so what the rain
## has washed down lies before it: one slope of clay from the way up to over her head, its upper edge run out in tongues.
const TALUS := [0.3, 0.9, 1.6, 2.4, 3.3, 4.3]     # m over the foot: the heights at which it follows the wall
const TALUS_STEP := 0.7                          # m along the way
const TALUS_REACH := 13.0                        # m from the middle of the way: in the bends the outer wall stands that far off

func _talus(way: Array) -> void:
	# the ground's corners round the way: between them it is two flat triangles, and either way of cutting a tile is covered
	var box := Rect2(way[0][0], way[0][2], 0, 0)
	for q: Array in way:
		box = box.expand(Vector2(q[0], q[2]))
	var o := Vector2i(floori(box.position.x / 2.0) - 6, floori(box.position.y / 2.0) - 6)
	var n := Vector2i(ceili(box.size.x / 2.0) + 13, ceili(box.size.y / 2.0) + 13)
	var corner := PackedFloat32Array()
	for j in n.y:
		for i in n.x:
			corner.append(ground((o.x + i) * 2.0, (o.y + j) * 2.0))
	var crag := func(p: Vector2) -> float:
		var x := clampf(p.x / 2.0 - o.x, 0.0, n.x - 1.01)
		var z := clampf(p.y / 2.0 - o.y, 0.0, n.y - 1.01)
		var k := int(z) * n.x + int(x)
		var fx := fmod(x, 1.0)
		var fz := fmod(z, 1.0)
		var a := corner[k]
		var b := corner[k + 1]
		var c := corner[k + n.x]
		var d := corner[k + n.x + 1]
		var one := a + (b - a) * fx + (c - a) * fz if fx + fz < 1.0 else d + (c - d) * (1.0 - fx) + (b - d) * (1.0 - fz)
		var two := a + (b - a) * fx + (d - b) * fz if fx > fz else a + (d - c) * fx + (c - a) * fz
		return maxf(one, two)
	var over := func(p: Vector2) -> float:           # what the ground reaches round a spot: the clay lies on it
		var y: float = crag.call(p)
		for q: Vector2 in [Vector2(0.38, 0), Vector2(-0.38, 0), Vector2(0, 0.38), Vector2(0, -0.38)]:
			y = maxf(y, crag.call(p + q))
		return y
	# the middle of the way, its corners rounded
	var mid := PackedVector2Array()
	var due := 0.0
	for i in range(1, way.size()):
		var a := Vector2(way[i - 1][0], way[i - 1][2])
		var b := Vector2(way[i][0], way[i][2])
		while due < a.distance_to(b):
			mid.append(a.move_toward(b, due))
			due += TALUS_STEP
		due -= a.distance_to(b)
	var m := mid.size()
	var line := PackedVector2Array()
	for i in m:
		var sum := Vector2.ZERO
		for e in range(-4, 5):
			sum += mid[clampi(i + e, 0, m - 1)]
		line.append(sum / 9.0)
	var wear := FastNoiseLite.new()
	wear.seed = 17
	wear.frequency = 0.16
	var at := PackedVector3Array()
	var tri := PackedInt32Array()
	var faces := PackedVector3Array()
	for s: float in [-1.0, 1.0]:
		var out := PackedVector2Array()
		var base := PackedFloat32Array()
		var far_: Array = []                        # by height: how far from the middle the wall stands
		for l in TALUS.size():
			far_.append(PackedFloat32Array())
		for i in m:
			var d := (line[mini(i + 2, m - 1)] - line[maxi(i - 2, 0)]).normalized().orthogonal() * s
			out.append(d)
			var u := 0.8
			var h: float = crag.call(line[i] + d * u)
			while u < TALUS_REACH - 1.5:             # the foot: from here it goes up a man's height within a step
				var up: float = crag.call(line[i] + d * (u + 0.9))
				if up - h > 1.3:
					break
				u += 0.25
				h = crag.call(line[i] + d * u)
			base.append(h)
			for l in TALUS.size():
				while u < TALUS_REACH and crag.call(line[i] + d * u) < h + TALUS[l]:
					u += 0.1
				far_[l].append(u if u < TALUS_REACH else INF)
		# it stands before the farthest tip of every tent, and runs evenly along them
		var there := PackedFloat32Array()
		for i in m:
			var w := 1.0
			for e in range(-3, 4):
				if far_[-1][clampi(i + e, 0, m - 1)] == INF:
					w = minf(w, maxf(0.0, absf(e) - 1.0) / 3.0)
			var bay := (line[i] + out[i] * 2.4).distance_to(Vector2(_pockets[2].x, _pockets[2].z))       # (the red earth is dug here)
			w *= smoothstep(1.3, 3.0, bay)
			there.append(w if i > 2 and i < m - 3 else 0.0)
		for l in TALUS.size():
			var tip := PackedFloat32Array()
			for i in m:
				var least := INF
				for e in range(-3, 4):
					least = minf(least, far_[l][clampi(i + e, 0, m - 1)])
				tip.append(least)
			far_[l] = _even(tip, 3)
		base = _even(base, 3)
		var first := at.size()
		var wide := TALUS.size() + 2
		for i in m:
			var t := i * TALUS_STEP + 400.0 * s
			var rill := 0.13 * wear.get_noise_2d(t * 3.1, 0.0)
			var top := 3.0 + 1.6 * wear.get_noise_2d(t, 50.0) + 0.7 * wear.get_noise_2d(t * 4.0, 90.0)
			var toe: float = far_[0][i] - 0.95 - 0.5 * wear.get_noise_2d(t * 2.0, 20.0)
			for v in wide:
				var u := toe
				var y := 0.0
				if v < 2:                                 # out over the way
					u = toe if v == 0 else lerpf(toe, far_[0][i], 0.55)
					var p := line[i] + out[i] * u
					y = crag.call(p) + (-0.10 if v == 0 else 0.07)
				else:
					var l := v - 2
					u = far_[l][i] - 0.10 + rill + maxf(0.0, TALUS[l] - top) * 1.1
					y = base[i] + TALUS[l] + 0.04
				var q := line[i] + out[i] * u
				if v > 0 and (v < 2 or TALUS[v - 2] <= top):          # (its upper edge goes into the wall)
					y = maxf(y, over.call(q) + 0.05)
				if there[i] < 1.0:                         # where the wall ends it sinks into the ground
					y = lerpf(crag.call(q) - 0.5, y, there[i])
				at.append(Vector3(q.x, y, q.y))
				if i == 0 or v == 0 or (there[i] <= 0.0 and there[i - 1] <= 0.0):
					continue
				var a := first + (i - 1) * wide + v - 1
				var b := a + 1
				var c := a + wide
				var d := c + 1
				tri.append_array(PackedInt32Array([a, b, c, b, d, c]) if s > 0.0 else PackedInt32Array([a, c, b, b, c, d]))
	var nor := PackedVector3Array()
	nor.resize(at.size())
	for i in range(0, tri.size(), 3):
		var c := (at[tri[i + 2]] - at[tri[i]]).cross(at[tri[i + 1]] - at[tri[i]])
		for e in 3:
			nor[tri[i + e]] += c
			faces.append(at[tri[i + e]])
	for i in nor.size():
		nor[i] = nor[i].normalized() if nor[i].length_squared() > 0.0 else U_
	var ground_says := PackedColorArray()            # (blue 1: it is ground, render/terrain.gdshader)
	ground_says.resize(at.size())
	ground_says.fill(Color.WHITE)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = at
	arrays[Mesh.ARRAY_NORMAL] = nor
	arrays[Mesh.ARRAY_COLOR] = ground_says
	arrays[Mesh.ARRAY_INDEX] = tri
	surface("talus", arrays, {"finish": "rock", "to": 420.0})
	solid_faces(faces)


## Each value the middle of its neighbours, r to each side, twice; where there is none, the nearest that is.
static func _even(v: PackedFloat32Array, r: int) -> PackedFloat32Array:
	var n := v.size()
	var out := v.duplicate()
	for i in n:
		if out[i] == INF:
			for e in range(1, n):
				if v[maxi(i - e, 0)] != INF or v[mini(i + e, n - 1)] != INF:
					out[i] = minf(v[maxi(i - e, 0)], v[mini(i + e, n - 1)])
					break
	for turn in 2:
		var was := out.duplicate()
		for i in n:
			var sum := 0.0
			for e in range(-r, r + 1):
				sum += was[clampi(i + e, 0, n - 1)]
			out[i] = sum / (2 * r + 1)
	return out


## From the middle of the way outward: where the ground begins to stand up. INF where there is no wall within 7 m.
func _wall_foot(c: Vector2, out: Vector2) -> Vector2:
	var last := ground(c.x, c.y)
	for i in range(1, 15):
		var p := c + out * 0.5 * i
		var y := ground(p.x, p.y)
		if y - last > 0.5:
			return p - out * 0.35
		last = y
	return Vector2.INF


## A lump of clay that has slid down and been rained on: a low uneven dome with a few cracks across it. The colour's blue 1
## says it is ground (render/terrain.gdshader).
static func _clod() -> ArrayMesh:
	var p := PackedVector3Array()
	var uv := PackedColorArray()
	var tri := PackedInt32Array()
	var n := 13
	var rings := 5
	p.append(Vector3(0.1, 0.62, 0.05))
	for r in range(1, rings + 1):
		var t := float(r) / rings
		for i in n:
			var a := TAU * i / n
			var wide := 1.0 + 0.17 * sin(a * 3.0 + 0.7) + 0.10 * sin(a * 5.0 + 2.1)
			var y := 0.62 * sqrt(maxf(0.0, 1.0 - t * t)) * (1.0 + 0.16 * sin(a * 4.0 + t * 5.0)) - 0.10 * t
			p.append(Vector3(sin(a) * wide * t, y, cos(a) * wide * t))
			var j := (i + 1) % n
			if r == 1:
				tri.append_array(PackedInt32Array([0, 1 + j, 1 + i]))
			else:
				var o := 1 + (r - 2) * n
				tri.append_array(PackedInt32Array([o + i, o + n + j, o + n + i, o + i, o + j, o + n + j]))
	var m := PackedVector3Array()
	m.resize(p.size())
	for i in tri.size() / 3:
		var c := (p[tri[i * 3 + 2]] - p[tri[i * 3]]).cross(p[tri[i * 3 + 1]] - p[tri[i * 3]])
		for e in 3:
			m[tri[i * 3 + e]] += c
	for i in m.size():
		m[i] = m[i].normalized()
	uv.resize(p.size())
	uv.fill(Color(1, 1, 1, 1))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = p
	arrays[Mesh.ARRAY_NORMAL] = m
	arrays[Mesh.ARRAY_COLOR] = uv
	arrays[Mesh.ARRAY_INDEX] = tri
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


func near() -> void:
	var top := on_ground(1306.0, 742.0)
	part("line", {"to": 700.0, "shadow": false}).cord(_rope, 0.028, Color("cdb98d"), F.STRAW, 4)
	_pocket_heaps()
	_fallen()
	solid_cylinder(top - U_ * 0.4, 3.2, 0.62)
	solid_cylinder(top, 2.4, 5.4)
	var k = part("rest", {"to": 240.0})
	F.bench(k, top + Vector3(5.2, 0, 3.4), atan2(5.2, 3.4), 1.9, Dyes.ink(5))
	solid_box(Transform3D(F.basis(atan2(5.2, 3.4)), top + Vector3(5.2, 0.25, 3.4)), Vector3(1.9, 0.5, 0.5))
	F.basket(k, top + Vector3(3.9, 0, -2.4), 0.4, 1.1)
	# the lone cone in the neck still wears the stone that kept the rain off it
	F.crag(k, Vector3(1398.1, 44.45, 809.9), Vector3(1.75, 0.60, 1.40), 0.7, Color("b98550"), 5)
	F.crag(k, Vector3(1398.4, 45.15, 810.1), Vector3(0.80, 0.34, 0.70), 2.1, Color("c89a66"), 6, -1000.0, 1)
	solid_cylinder(Vector3(1398.1, 43.9, 809.9), 1.4, 1.1)
	# the saddle over the sea: a seat under a cloth, the bell that ends the course
	var s := on_ground(SADDLE.x, SADDLE.y)
	F.bench(k, s + Vector3(-1.6, 0, 3.4), PI, 1.9, Dyes.ink(2))
	F.parasol(k, s + Vector3(-3.6, 0, 3.0), 1.7, 2.6, Dyes.ink(5))
	var post := s + Vector3(5.6, 0, -1.6)
	k.beam(post - U_ * 0.4, post + U_ * 2.7, 0.13, F.OAK, F.WOOD, 0.13)
	k.beam(post + U_ * 2.55, post + Vector3(-0.8, 2.55, 0.2), 0.09, F.OAK, F.WOOD, 0.09)
	k.lathe(post + Vector3(-0.68, 1.92, 0.17), PackedVector2Array([Vector2(0.25, 0.0), Vector2(0.21, 0.08), Vector2(0.17, 0.30), Vector2(0.09, 0.42), Vector2(0.01, 0.44)]), Color("c9964a"), 16, 4)
	solid_cylinder(post, 0.15, 2.7)
	solid_cylinder(s + Vector3(-3.6, 0, 3.0), 0.12, 2.6)
	# the cove at the end of the Slot: a boat's rib, a line with three rags, somebody's tub
	var c := on_ground(COVE.x, COVE.y)
	var tub := on_ground(COVE.x - 3.0, COVE.y - 2.4)
	k.lathe(tub, PackedVector2Array([Vector2(0.50, -0.05), Vector2(0.60, 0.46), Vector2(0.54, 0.46), Vector2(0.45, 0.10), Vector2(0.01, 0.10)]), F.OAK, 14, F.WOOD)
	F.bench(k, on_ground(COVE.x - 1.2, COVE.y - 4.0), 0.5, 1.7, Dyes.ink(6))
	k.flowers(c + Vector3(-5.0, 0.2, -3.0), 0.5, 7, Color("f0cc48"))


func wake() -> void:
	Dyes.show()
	for i in 8:
		var at: Vector3 = _pockets[i]
		hotspot(at + U_ * 0.5, 2.3, "regions.painted_downs.take", _take.bind(i), func() -> bool: return not Dyes.has("found", i))
	var top := on_ground(1306.0, 742.0)
	hotspot(top + Vector3(5.2, 0.6, 3.4), 1.7, "regions.organ_shore.sit", _sit.bind(top + Vector3(5.2, 0, 3.4), atan2(5.2, 3.4)))
	var s := on_ground(SADDLE.x, SADDLE.y)
	hotspot(s + Vector3(-1.6, 0.6, 3.4), 1.7, "regions.organ_shore.sit", _sit.bind(s + Vector3(-1.6, 0, 3.4), PI))
	hotspot(s + Vector3(4.9, 1.5, -1.4), 1.8, "regions.painted_downs.ring", _bell)
	guests("butterflies", PackedVector2Array([COVE, Vector2(1601, 676), Vector2(1473, 678)]), 7.0, 18.5)
	guests("swallows", PackedVector2Array([Vector2(1306, 742), Vector2(1470, 862)]), 6.0, 19.0)
	guests("gulls", PackedVector2Array([SADDLE + Vector2(6, 50)]), 5.0, 20.0)
	_flash.resize(_gates.size())
	_flash.fill(0.0)
	_next = -1
	_last = Vector3.ZERO


func sleep() -> void:
	_next = -1


func _sit(at: Vector3, yaw: float) -> void:
	var P = G.sys("player")
	if P:
		P.teleport(at + F.basis(yaw).z * 0.34, false)
		P.yaw = yaw
		P.act("sit_ground")


func _bell() -> void:
	var P = G.sys("player")
	if P:
		P.act("offer")
	sound("bell", on_ground(SADDLE.x + 4.9, SADDLE.y - 1.4, 2.0), 0.8, 1.2)


## A handful of the earth itself.
func _take(i: int) -> void:
	if Dyes.has("found", i):
		return
	var P = G.sys("player")
	if P:
		P.act("pickup")
	Dyes.put("found", i)
	var at: Vector3 = _pockets[i]
	var fx = G.sys("fx")
	if fx:
		fx.burst("dust", at + U_ * 0.3, {"scale": 0.8, "color": Dyes.ink(i).to_rgba32() >> 8})
	sound("paper", at, 0.35, 0.8)
	sound("chime", at, 0.4, 0.9 + 0.06 * i, 0.25)
	var n := Dyes.count("found")
	var what := {"colour": G.t("regions.painted_downs.colour%d" % i), "left": 8 - n}
	say("found_first" if n == 1 else "found_all" if n == 8 else "found", what, 5.0)


# ---- the course ------------------------------------------------------------------------------------------------------
func _through(g: Dictionary, a: Vector3, b: Vector3) -> bool:
	var from: float = (a - g.p).dot(g.dir)
	var to: float = (b - g.p).dot(g.dir)
	if from >= 0.0 or to < 0.0 or to - from > 60.0:
		return false
	var at := a.lerp(b, -from / maxf(0.0001, to - from))
	return absf((at - g.p).dot(g.dir.cross(U_))) < g.half + 0.8 and absf(at.y - g.p.y) < g.up + 2.2


func _cloth_of(i: int, w: float) -> void:
	if _gate_cloth == null:
		return
	for q in 3:
		var c := _gate_cloth.get_instance_custom_data(i * 3 + q)
		c.a = w
		_gate_cloth.set_instance_custom_data(i * 3 + q, c)


func tick(dt: float, her: Vector3) -> void:
	Dyes.climb(dt)
	var P = G.sys("player")
	var flying: bool = P != null and bool(P.on_broom)
	for i in _flash.size():
		if _flash[i] > 0.0:
			_flash[i] = maxf(0.0, _flash[i] - dt * 0.8)
			if i != _next:
				_cloth_of(i, _flash[i])
	if _next < 0:
		if flying and _last != Vector3.ZERO and not _gates.is_empty() and _through(_gates[0], _last, her):
			_begin()
		_last = her
		return
	_time += dt
	_wait += dt
	_cloth_of(_next, 0.42 + 0.30 * sin(_time * 7.0))             # the next one beckons
	if _through(_gates[_next], _last, her):
		_pass()
	elif _wait > PATIENCE or not flying and _wait > 2.5:
		_stop()
		say("ride_lost")
	_last = her


func _begin() -> void:
	_next = 0
	_time = 0.0
	if int(state().get("rides", 0)) == 0:
		say("ride_start", {}, 5.0)
	state()["rides"] = int(state().get("rides", 0)) + 1
	_pass()


func _pass() -> void:
	var g: Dictionary = _gates[_next]
	_flash[_next] = 1.0
	_wait = 0.0
	sound("chime", g.p, 0.55, pow(2.0, float([0, 2, 4, 7, 9, 12, 14, 16][_next % 8]) / 12.0) * (0.75 if _next < 8 else 1.0))
	var fx = G.sys("fx")
	if fx:
		fx.ring(g.p, {"radius": g.half, "color": Dyes.ink(_next % 8).to_rgba32() >> 8, "dur": 0.5, "intensity": 0.8})
	_next += 1
	if _next < _gates.size():
		return
	var took := _time
	_stop()
	_bell()
	var st := state()
	var best := float(st.get("best", 0.0))
	var what := {"time": "%.1f" % took, "best": "%.1f" % best}
	if best > 0.0 and took >= best:
		say("ride_end", what, 5.0)
	else:
		st["best"] = snappedf(took, 0.1)
		say("ride_par" if took < PAR else "ride_first" if best <= 0.0 else "ride_best", what, 5.0)


func _stop() -> void:
	if _next >= 0 and _next < _gates.size():
		_cloth_of(_next, 0.0)
	_next = -1
