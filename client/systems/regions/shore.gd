extends "res://systems/regions/place.gd"
## A beach between two headlands (data/map/regions.json coves): where its water's edge runs, and what the tide leaves on
## it. The coves' scripts in places/ extend this. A spot on the beach is (u, v): u -1 to 1 along the water, from the left
## end to the right as seen from the land, v metres inland from the edge (below 0: out in the water).

const EDGE_POINTS := 61
const REACH := 1.75            # × r: where the search for the water's edge begins, inland
const SHELLS := [Color("f6e3d3"), Color("efc4b0"), Color("fff3e2"), Color("d99a86"), Color("e9d3a4")]
const STONES := [Color("8d929c"), Color("b7aea2"), Color("6f7886"), Color("c7bfb2"), Color("a3917f")]
const WEED := Color("4c5a34")

var inland := Vector2.RIGHT    # unit vectors: to the land, along the water
var along := Vector2.DOWN
var half := 100.0
var edge := PackedVector2Array()


## Where the beach is. Cheap, run once by whichever part is built first.
func measure() -> void:
	if not edge.is_empty():
		return
	var c := Vector2(row.centre[0], row.centre[1])
	inland = Vector2(row.inland[0], row.inland[1]).normalized()
	along = Vector2(-inland.y, inland.x) * -1.0
	half = float(row.r) * float(row.get("span", 1.0))
	var line := PackedVector2Array()
	for i in EDGE_POINTS:
		var o := c + along * lerpf(-half, half, i / float(EDGE_POINTS - 1))
		var far_in := float(row.r) * REACH
		var at := o
		var wet := 0
		var v := far_in
		while v > -far_in:
			v -= 1.5
			var q := o + inland * v
			if W.height_at(q.x, q.y) < 0.0:
				wet += 1
				if wet == 1:
					at = q
				if wet == 4:
					break
			else:
				wet = 0
		line.append(at)
	# a brook's mouth would pull the line far inland: bridge it
	var mouth: Array = row.get("mouth", [])
	if mouth.size() == 2:
		var i0 := int((float(mouth[0]) + 1.0) * 0.5 * (EDGE_POINTS - 1))
		var i1 := int((float(mouth[1]) + 1.0) * 0.5 * (EDGE_POINTS - 1))
		for i in range(i0 + 1, i1):
			line[i] = line[i0].lerp(line[i1], float(i - i0) / (i1 - i0))
	var far_ := PackedFloat32Array()
	for i in EDGE_POINTS:
		far_.append((line[i] - c).dot(inland))
	for i in EDGE_POINTS:
		var round_ := []
		for q in range(maxi(0, i - 10), mini(EDGE_POINTS, i + 11)):
			round_.append(far_[q])
		round_.sort()
		var usual: float = round_[round_.size() / 2]
		if far_[i] > usual + 9.0:
			line[i] += inland * (usual - far_[i])
	# one eased line: the bank's small dents do not matter to what stands on it
	for n in 2:
		var o := line.duplicate()
		for i in range(1, EDGE_POINTS - 1):
			line[i] = (o[i - 1] + o[i] * 2.0 + o[i + 1]) * 0.25
	edge = line


func flat(u: float, v: float) -> Vector2:
	var t := clampf((u + 1.0) * 0.5, 0.0, 1.0) * (EDGE_POINTS - 1)
	var i := mini(int(t), EDGE_POINTS - 2)
	return edge[i].lerp(edge[i + 1], t - i) + inland * v


func beach(u: float, v: float, up := 0.0) -> Vector3:
	var q := flat(u, v)
	return Vector3(q.x, maxf(W.height_at(q.x, q.y), 0.0 if v < 0.0 else -1.0) + up, q.y)


## The yaw (local +z) that looks out to sea, to the land.
func seaward() -> float:
	return atan2(-inland.x, -inland.y)


func landward() -> float:
	return atan2(inland.x, inland.y)


## The ground's slope as a basis, turned by yaw: what lies on the sand lies on it.
func lie(p: Vector3, yaw := 0.0, most := 0.6) -> Basis:
	var n := Vector3(ground(p.x - 0.7, p.z) - ground(p.x + 0.7, p.z), 1.4, ground(p.x, p.z - 0.7) - ground(p.x, p.z + 0.7)).normalized()
	n = Vector3.UP.lerp(n, most).normalized()
	var x := Basis(Vector3.UP, yaw).x
	x = (x - n * x.dot(n)).normalized()
	return Basis(x, n, x.cross(n))


## A cast of hers of that kind: {from, to (unit, level), big}, or {} when the event is something else.
static func cast_of(e, spell: String) -> Dictionary:
	if not (e is Dictionary) or str(e.get("spell", "")) != spell or e.get("failed", false) or str(e.get("team", "player")) != "player":
		return {}
	if not (e.get("pos") is Vector3) or not (e.get("dir") is Vector3):
		return {}
	var d := Vector2(e.dir.x, e.dir.z)
	return {} if d.length_squared() < 0.01 else {"from": e.pos, "to": d.normalized(), "big": str(e.get("form", "")) == "big"}


## The two lines the tide writes: today's, a few metres up, and the last storm's near the grass. Shells, pebbles, weed and
## small driftwood, more where the line bends in. open: [Vector3(u, v, radius)] that stay clear.
func wrack(rng: RandomNumberGenerator, count := 620, storm := 13.0, open: Array = []) -> void:
	var rows := {"shell": PackedFloat32Array(), "scallop": PackedFloat32Array(), "pebble": PackedFloat32Array(), "weed": PackedFloat32Array(), "stick": PackedFloat32Array()}
	if low:
		count /= 3
	for i in count:
		var u := rng.randf_range(-1.0, 1.0)
		var old := rng.randf() < 0.42
		var bend := sin(u * 9.0 + 1.3) * 0.8 + sin(u * 23.0) * 0.4
		var v := (storm + bend * 1.6 if old else 2.6 + bend) + rng.randfn(0.0, 0.55 if not old else 0.9)
		var p := beach(u, v)
		if p.y < 0.02 or p.y > 5.0:
			continue
		if open.any(func(o: Vector3) -> bool: return beach(o.x, o.y).distance_to(p) < o.z):
			continue
		var r := rng.randf()
		var kind := "pebble" if r < 0.38 else ("shell" if r < 0.60 else ("scallop" if r < 0.76 else ("weed" if r < 0.93 else "stick")))
		if old and kind == "weed" and rng.randf() < 0.5:
			kind = "stick"
		var s := rng.randf_range(0.7, 1.45) * (1.0 if kind != "pebble" else rng.randf_range(0.7, 1.8))
		rows[kind].append_array(row_of(Transform3D(lie(p, rng.randf() * TAU, 0.9).scaled_local(Vector3.ONE * s), p)))
	var o := {"to": 58.0, "cell": 44.0, "shadow": false}
	for kind in rows:
		if rows[kind].size() > 0:
			sow(kind, _bit(kind), rows[kind], o)


func _bit(kind: String) -> ArrayMesh:
	var k = Kit.new()
	k.rng.seed = hash(id + kind)
	match kind:
		"shell":                                              # a turret, on its side
			var b := Basis(Vector3.BACK, 1.35)
			k.lathe(Vector3(0.05, 0.028, 0), PackedVector2Array([Vector2(0.004, 0.02), Vector2(0.034, 0.0), Vector2(0.031, 0.028), Vector2(0.024, 0.036), Vector2(0.025, 0.055), Vector2(0.016, 0.064), Vector2(0.017, 0.082), Vector2(0.002, 0.115)]), SHELLS[hash(id) % 5], 8, Forms.WORN, b)
		"scallop":                                            # a ribbed fan, cup down
			for i in 9:
				var a0 := lerpf(-1.12, 1.12, i / 9.0)
				var a1 := lerpf(-1.12, 1.12, (i + 1) / 9.0)
				var col: Color = SHELLS[(hash(id) + 2) % 5].darkened(0.10 * (i % 2))
				var tip := Vector3(0, 0.008, -0.045)
				var m0 := Vector3(sin(a0) * 0.032, 0.028, cos(a0) * 0.032 - 0.02)
				var m1 := Vector3(sin(a1) * 0.032, 0.028, cos(a1) * 0.032 - 0.02)
				var o0 := Vector3(sin(a0) * 0.062, 0.004, cos(a0) * 0.060 - 0.01)
				var o1 := Vector3(sin(a1) * 0.062, 0.004, cos(a1) * 0.060 - 0.01)
				k.face(tip, m0, m1, m1, col, Forms.WORN)
				k.face(m0, o0, o1, m1, col.lightened(0.08), Forms.WORN)
		"pebble":
			k.lathe(Vector3(0, -0.02, 0), PackedVector2Array([Vector2(0.070, 0.0), Vector2(0.090, 0.028), Vector2(0.066, 0.058), Vector2(0.004, 0.070)]), STONES[hash(id) % 5], 7, Forms.WORN, Basis().scaled(Vector3(1.0, 1.0, 0.72)))
			k.lathe(Vector3(0.17, -0.02, 0.06), PackedVector2Array([Vector2(0.040, 0.0), Vector2(0.052, 0.020), Vector2(0.034, 0.040), Vector2(0.004, 0.046)]), STONES[(hash(id) + 2) % 5], 6, Forms.WORN, Basis().scaled(Vector3(0.8, 1.0, 1.0)))
		"weed":                                               # ribbons thrown over each other
			for i in 7:
				var a: float = k.jitter(0.0, TAU)
				var d := Vector3(cos(a), 0, sin(a))
				var side := Vector3(-d.z, 0, d.x)
				var last := -d * 0.05 + Vector3.UP * 0.012
				for j in 3:
					var q: Vector3 = d * (0.10 + 0.11 * j) + side * k.jitter(-0.06, 0.06) + Vector3.UP * (0.045 * (1.0 - j / 3.0) + 0.006)
					var w := 0.022 * (1.0 - j * 0.25)
					k.face(last - side * w, q - side * w, q + side * w, last + side * w, WEED.lightened(k.jitter(-0.06, 0.12)), 0)
					last = q
		"stick":
			k.cord(PackedVector3Array([Vector3(-0.42, 0.02, 0.0), Vector3(-0.12, 0.035, 0.05), Vector3(0.18, 0.030, 0.02), Vector3(0.46, 0.045, -0.07)]), 0.022, Forms.DRIFT, Forms.WOOD, 5)
			k.cord(PackedVector3Array([Vector3(0.10, 0.03, 0.03), Vector3(0.22, 0.05, 0.16), Vector3(0.27, 0.09, 0.24)]), 0.012, Forms.DRIFT.lightened(0.06), Forms.WOOD, 4)
	return k.build()
