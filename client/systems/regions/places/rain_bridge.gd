extends "res://systems/regions/place.gd"
## The Listening Bridge: a roofed timber bridge on three stone piers, 25 m over the brook, where the old road comes down
## to the water and always turned back. Seven faded pictures hang from its beams. Walked from north to south they tell how
## two people met, from south to north how they met again: whoever walks it both ways gets the colours back.
## Learnt from the wind-and-rain bridges of the Dong valleys (piers, stacked cantilevers, towers over the piers, a bench all
## along) and the painted roof triangles of Lucerne's Kapellbrücke.

const F := Forms
const X := 949.0
const Z0 := 372.0              # the north portal, the south portal: where the valley's sides reach the deck
const Z1 := 460.0
const DECK := 25.6
const WALK := 1.75             # half the walk's width
const BAYS := 14
const PIERS := [394.0, 416.0, 438.0]
const FEET := [7.0, -3.2, 6.0] # the ground at the piers
const PICTURES := 7
const POST := Color("a9443c")
const BEAM := Color("8d5744")
const ROOF := Color("4d8480")
const RIDGE := Color("d9c9a8")
const LINING := Color("d3ab74")
const GOLD := Color("e2b25e")
const PIER := Color("c3b8a4")
const MOSSY := Color("6d7c4c")
const U := Vector3.UP

var _at := -1                  # the picture she is under
var _run := 0                  # pictures passed in one go, + southwards, - northwards
var _t := 0.0
var _bells := 0
var _bell_t := 0.0
var _slopes := PackedVector3Array()    # the tiles of the walk and of its towers, as drawn
var _cores := []                       # their plaster walls: [middle, size]


func far() -> void:
	_slopes.clear()
	_cores.clear()
	var k = part("bridge")
	_piers(k)
	_frame(k)
	_roof(k)
	for i in PIERS.size():
		_tower(k, float(PIERS[i]), 1.0 if i != 1 else 1.22)
	for s in [-1.0, 1.0]:
		_portal(k, s)


func near() -> void:
	_inside(part("inside", {"to": 150.0, "shadow": false}))
	for old in [true, false]:
		var k = part("faded" if old else "bright", {"to": 90.0, "shadow": false})
		for i in PICTURES:
			for s in [-1.0, 1.0]:
				_picture(k, i, s, old)
	_outside(part("flowers", {"to": 120.0}))


func _z(i: float) -> float:
	return lerpf(Z0, Z1, i / BAYS)


func _picture_z(i: int) -> float:
	return lerpf(Z0 + 6.0, Z1 - 6.0, float(i) / (PICTURES - 1))


# ---- what carries it -------------------------------------------------------------------------------------------------
func _piers(k) -> void:
	for i in PIERS.size():
		var top := DECK - 3.35
		var foot := float(FEET[i]) - 1.5
		var rows := 7
		var last: Array = []
		for j in rows + 1:
			var y := lerpf(top, foot, float(j) / rows)
			var w := 1.0 + (top - y) * 0.020
			var ring := []
			for c in [Vector2(2.55, 1.55), Vector2(2.95, 0.0), Vector2(2.55, -1.55), Vector2(-2.55, -1.55), Vector2(-2.95, 0.0), Vector2(-2.55, 1.55)]:
				var nose := 1.0 + (0.32 * smoothstep(5.0, 3.0, y) if absf(c.y) < 0.1 and i == 1 else 0.0)
				ring.append(Vector3(X + c.x * w * nose, y, float(PIERS[i]) + c.y * w))
			if not last.is_empty():
				for q in 6:
					var n := (q + 1) % 6
					var col := PIER.lightened(0.05 - 0.03 * (j % 2)).lerp(MOSSY, 0.62 * smoothstep(5.2, 0.8, y - maxf(foot, 0.0)))
					k.face(ring[n], ring[q], last[q], last[n], col, F.COURSES)
				if j % 2 == 0 and j < rows:               # a course of longer stones stands out
					for q in 6:
						var n := (q + 1) % 6
						var mid := Vector3(X, y, float(PIERS[i]))
						var a: Vector3 = mid + (ring[q] - mid) * 1.055
						var b: Vector3 = mid + (ring[n] - mid) * 1.055
						k.face(b - U * 0.24, a - U * 0.24, a + U * 0.16, b + U * 0.16, PIER.lightened(0.13), F.WORN)
						k.face(b + U * 0.16, a + U * 0.16, ring[q] + U * 0.22, ring[n] + U * 0.22, PIER.lightened(0.18), F.WORN)
						k.face(a - U * 0.24, b - U * 0.24, ring[n] - U * 0.26, ring[q] - U * 0.26, PIER.darkened(0.16), F.WORN)
			last = ring
		k.block(Vector3(X, top + 0.14, PIERS[i]), Vector3(6.4, 0.30, 3.7), F.SLATE_STONE.lightened(0.16), Basis(), F.WORN)
		if i == 1:
			k.block(Vector3(X, 3.0, PIERS[i]), Vector3(8.4, 0.36, 4.5), F.SLATE_STONE.lightened(0.12), Basis(), F.WORN)
		# four layers of logs, each reaching further out than the one below
		for l in 4:
			var reach: float = [2.7, 4.5, 6.4, 8.4][l]
			for x in [-1.75, -0.6, 0.6, 1.75]:
				_log(k, x, float(PIERS[i]) - reach, float(PIERS[i]) + reach, DECK - 2.86 + 0.52 * l)
			for z in [-reach + 0.35, reach - 0.35]:
				k.beam(Vector3(X - 2.25, DECK - 2.60 + 0.52 * l, PIERS[i] + z), Vector3(X + 2.25, DECK - 2.60 + 0.52 * l, PIERS[i] + z), 0.20, BEAM.darkened(0.1), F.WOOD)
	for s in [-1.0, 1.0]:
		var end := Z0 if s < 0.0 else Z1
		for l in 3:
			var reach: float = [2.4, 4.4, 6.6][l]
			for x in [-1.75, -0.6, 0.6, 1.75]:
				_log(k, x, minf(end, end - s * reach), maxf(end, end - s * reach), DECK - 2.34 + 0.52 * l)
		k.block(Vector3(X, DECK - 3.2, end + s * 0.9), Vector3(6.0, 6.2, 3.0), F.SLATE_STONE.lightened(0.05), Basis(), F.COURSES)


## A round log from z0 to z1 with pale sawn ends.
func _log(k, x: float, z0: float, z1: float, y: float) -> void:
	k.cord(PackedVector3Array([Vector3(X + x, y, z0), Vector3(X + x, y, z1)]), 0.25, BEAM, F.WOOD, 8)
	for e in [z0, z1]:
		var turn := Basis(Vector3.RIGHT, PI * 0.5 if e == z1 else -PI * 0.5)
		k.lathe(Vector3(X + x, y, e), PackedVector2Array([Vector2(0.25, 0.0), Vector2(0.20, 0.05), Vector2(0.005, 0.06)]), F.PALE_WOOD, 8, F.WOOD, turn)


func _frame(k) -> void:
	for x in [-1.72, 1.72]:
		k.beam(Vector3(X + x, DECK - 0.62, Z0), Vector3(X + x, DECK - 0.62, Z1), 0.42, BEAM, F.WOOD, 0.56)
	k.block(Vector3(X, DECK - 0.17, (Z0 + Z1) * 0.5), Vector3(WALK * 2 + 0.7, 0.30, Z1 - Z0), F.PALE_WOOD.darkened(0.18), Basis(), F.WOOD)
	for s in [-1.0, 1.0]:
		var x: float = X + s * (WALK + 0.24)
		for i in BAYS + 1:
			k.beam(Vector3(x, DECK - 0.9, _z(i)), Vector3(x, DECK + 3.0, _z(i)), 0.26, POST, F.WOOD)
			k.beam(Vector3(x, DECK + 2.35, _z(i)), Vector3(x + s * 0.8, DECK + 2.92, _z(i)), 0.13, BEAM, F.WOOD)
		k.beam(Vector3(x, DECK + 2.94, Z0 - 0.5), Vector3(x, DECK + 2.94, Z1 + 0.5), 0.24, BEAM, F.WOOD)
		for h in [0.22, 0.98]:
			k.beam(Vector3(x, DECK + h, Z0), Vector3(x, DECK + h, Z1), 0.13, POST, F.WOOD)
		for i in BAYS:
			for q in 3:
				var a := _z(i + (q + 0.06) / 3.0)
				var b := _z(i + (q + 0.94) / 3.0)
				k.beam(Vector3(x, DECK + 0.26, a), Vector3(x, DECK + 0.94, b), 0.055, POST.lightened(0.08), F.WOOD)
				k.beam(Vector3(x, DECK + 0.94, a), Vector3(x, DECK + 0.26, b), 0.055, POST.lightened(0.08), F.WOOD)
			# the low eaves that keep the rain off the logs
			var i0 := Vector3(x + s * 0.10, DECK + 0.02, _z(i))
			var i1 := Vector3(x + s * 0.10, DECK + 0.02, _z(i + 1))
			var o0 := Vector3(x + s * 1.05, DECK - 0.62, _z(i))
			var o1 := Vector3(x + s * 1.05, DECK - 0.62, _z(i + 1))
			_slab(k, i0, i1, o0, o1, s, ROOF, 0.10)


## A roof slab: its upper edge a-b, its lower edge c-d (both along +z), s the side it falls to.
func _slab(k, a: Vector3, b: Vector3, c: Vector3, d: Vector3, s: float, col: Color, thick: float) -> void:
	var t := Vector3.UP * thick
	if s > 0.0:
		k.face(d + t, c + t, a + t, b + t, col, F.TILES)
		k.face(c, d, b, a, LINING)
		k.face(d, c, c + t, d + t, col.darkened(0.16))
	else:
		k.face(c + t, d + t, b + t, a + t, col, F.TILES)
		k.face(d, c, a, b, LINING)
		k.face(c, d, d + t, c + t, col.darkened(0.16))


const PROFILE := [Vector2(0.0, 4.78), Vector2(1.02, 3.98), Vector2(2.05, 3.36), Vector2(3.15, 2.94)]   # out from the middle, up from the deck

func _roof(k) -> void:
	var cuts := [Z0 - 0.9]
	for z in PIERS:
		cuts.append_array([float(z) - 3.4, float(z) + 3.4])
	cuts.append(Z1 + 0.9)
	for q in range(0, cuts.size(), 2):
		var n := maxi(1, roundi((cuts[q + 1] - cuts[q]) / 6.0))
		for i in n:
			var z0 := lerpf(cuts[q], cuts[q + 1], float(i) / n)
			var z1 := lerpf(cuts[q], cuts[q + 1], float(i + 1) / n)
			for s in [-1.0, 1.0]:
				for j in PROFILE.size() - 1:
					var hi: Vector2 = PROFILE[j]
					var lo: Vector2 = PROFILE[j + 1]
					var q0 := [Vector3(X + s * hi.x, DECK + hi.y, z0), Vector3(X + s * hi.x, DECK + hi.y, z1), Vector3(X + s * lo.x, DECK + lo.y, z0), Vector3(X + s * lo.x, DECK + lo.y, z1)]
					_slab(k, q0[0], q0[1], q0[2], q0[3], s, ROOF, 0.14)
					_slopes.append_array([q0[0], q0[1], q0[3], q0[0], q0[3], q0[2]])
		k.beam(Vector3(X, DECK + 4.98, cuts[q]), Vector3(X, DECK + 4.98, cuts[q + 1]), 0.30, RIDGE, F.WORN, 0.34)
		for i in n * 3 + 1:
			k.bead(Vector3(X, DECK + 5.22, lerpf(cuts[q], cuts[q + 1], float(i) / (n * 3))), 0.13, 0.15, RIDGE, F.WORN)


## A hipped roof that sags like cloth and lifts its corners: a, b half extents (x, z) at the eaves and on top.
func _hip(k, c: Vector3, a: Vector2, b: Vector2, rise: float, lift: float) -> void:
	var n := 8
	var m := 4
	for side in 4:
		var d := Vector3.BACK.rotated(Vector3.UP, side * PI * 0.5)
		var t := Vector3.UP.cross(d)
		var ha := a if side % 2 == 0 else Vector2(a.y, a.x)       # (along, out)
		var hb := b if side % 2 == 0 else Vector2(b.y, b.x)
		var last := PackedVector3Array()
		for j in m + 1:
			var v := float(j) / m
			var line := PackedVector3Array()
			for i in n + 1:
				var u := float(i) / n * 2.0 - 1.0
				var up := pow(v, 1.42) * rise + lift * pow(absf(u), 3.0) * pow(1.0 - v, 2.0)
				var wide := 1.0 + 0.05 * pow(absf(u), 3.0) * (1.0 - v)
				line.append(c + t * u * lerpf(ha.x, hb.x, v) * wide + d * lerpf(ha.y, hb.y, v) * wide + Vector3.UP * up)
			if j:
				for i in n:
					k.face(last[i], last[i + 1], line[i + 1], line[i], ROOF, F.TILES)
					_slopes.append_array([last[i], last[i + 1], line[i + 1], last[i], line[i + 1], line[i]])
					if j == 1:
						k.face(last[i + 1], last[i], line[i] - Vector3.UP * 0.12, line[i + 1] - Vector3.UP * 0.12, LINING)
			else:
				for i in n:
					var o := Vector3.UP * 0.15
					k.face(line[i] - o, line[i + 1] - o, line[i + 1], line[i], RIDGE.darkened(0.1), F.WORN)
			last = line
		# a pale rib down each corner with a curled end
		var rib := PackedVector3Array()
		for j in m + 1:
			var v := 1.0 - float(j) / m
			rib.append(c + t * lerpf(ha.x, hb.x, v) * (1.0 + 0.05 * (1.0 - v)) + d * lerpf(ha.y, hb.y, v) * (1.0 + 0.05 * (1.0 - v)) + Vector3.UP * (pow(v, 1.42) * rise + lift * pow(1.0 - v, 2.0) + 0.07))
		var tail := (rib[m] - rib[m - 1]).normalized()
		rib.append(rib[m] + tail * 0.28 + Vector3.UP * 0.20)
		k.cord(rib, 0.095, RIDGE, F.WORN, 6)


func _tower(k, z: float, size: float) -> void:
	var c := Vector3(X, DECK, z)
	for s in [-1.0, 1.0]:
		for q in [-1.0, 1.0]:
			k.beam(c + Vector3(s * 2.0, 2.9, q * 3.05), c + Vector3(s * 2.0, 4.6, q * 3.05), 0.26, POST, F.WOOD)
		k.beam(c + Vector3(s * 2.0, 3.9, -3.3), c + Vector3(s * 2.0, 3.9, 3.3), 0.22, BEAM, F.WOOD)
		k.beam(c + Vector3(-2.3, 3.9, s * 3.05), c + Vector3(2.3, 3.9, s * 3.05), 0.22, BEAM, F.WOOD)
	var y := 4.0
	_hip(k, c + Vector3.UP * y, Vector2(3.75, 4.55), Vector2(1.95, 2.35), 1.55, 0.55)
	y += 1.55
	var tiers := 2 if size > 1.1 else 1
	for i in tiers:
		var h := 1.05
		var w := Vector2(1.80, 2.15) * (1.0 - 0.26 * i)
		k.block(c + Vector3.UP * (y + h * 0.5 - 0.1), Vector3(w.x * 2.0, h + 0.3, w.y * 2.0), F.PLASTER)
		_cores.append([c + Vector3.UP * (y + h * 0.5 - 0.1), Vector3(w.x * 2.0, h + 0.3, w.y * 2.0)])
		for s in [-1.0, 1.0]:
			for q in 3:
				k.block(c + Vector3((q - 1) * w.x * 0.62, y + h * 0.5, s * (w.y + 0.01)), Vector3(w.x * 0.44, h * 0.62, 0.05), Color("f3cf8c"), Basis(), 10, 0.31)
				k.block(c + Vector3(s * (w.x + 0.01), y + h * 0.5, (q - 1) * w.y * 0.62), Vector3(0.05, h * 0.62, w.y * 0.44), Color("f3cf8c"), Basis(), 10, 0.31)
			for q in [-1.0, 1.0]:
				k.beam(c + Vector3(s * w.x, y - 0.1, q * w.y), c + Vector3(s * w.x, y + h, q * w.y), 0.17, POST, F.WOOD)
		y += h
		var top := i == tiers - 1
		var out := Vector2(2.95, 3.35) * (1.0 - 0.24 * i)
		_hip(k, c + Vector3.UP * y, out, Vector2(0.06, 0.06) if top else Vector2(1.35, 1.62), 2.15 if top else 1.05, 0.48)
		y += 2.15 if top else 1.05
	k.lathe(c + Vector3.UP * (y - 0.1), PackedVector2Array([Vector2(0.22, 0.0), Vector2(0.28, 0.16), Vector2(0.10, 0.34), Vector2(0.21, 0.56), Vector2(0.05, 0.82), Vector2(0.09, 0.95), Vector2(0.004, 1.35)]), GOLD, 12, k.BRASS)


func _portal(k, s: float) -> void:
	var z := Z0 if s < 0.0 else Z1
	var c := Vector3(X, DECK, z)
	var b := Basis(Vector3.UP, 0.0 if s > 0.0 else PI)
	# the gable: boards, a gilt frame, a painted drop of water
	k.face(c + b * Vector3(-2.0, 3.0, 0.45), c + b * Vector3(2.0, 3.0, 0.45), c + b * Vector3(0.0, 4.55, 0.45), c + b * Vector3(0.0, 4.55, 0.45), F.PLASTER)
	k.beam(c + b * Vector3(-2.3, 2.96, 0.50), c + b * Vector3(2.3, 2.96, 0.50), 0.22, POST, F.WOOD)
	k.lathe(c + b * Vector3(0.0, 3.50, 0.46), PackedVector2Array([Vector2(0.36, 0.0), Vector2(0.36, 0.05), Vector2(0.30, 0.07), Vector2(0.005, 0.07)]), GOLD, 20, k.BRASS, b * Basis(Vector3.RIGHT, PI * 0.5))
	k.face(c + b * Vector3(0.0, 3.30, 0.54), c + b * Vector3(0.12, 3.44, 0.54), c + b * Vector3(0.0, 3.74, 0.54), c + b * Vector3(-0.12, 3.44, 0.54), Color("3f7fa8"))
	for q in [-1.0, 1.0]:
		k.block(c + b * Vector3(q * 2.05, 0.35, 1.0), Vector3(0.62, 1.7, 0.62), F.SLATE_STONE.lightened(0.12), b, F.WORN)
		k.lathe(c + b * Vector3(q * 2.05, 1.20, 1.0), PackedVector2Array([Vector2(0.40, 0.0), Vector2(0.40, 0.10), Vector2(0.20, 0.18), Vector2(0.24, 0.36), Vector2(0.004, 0.62)]), RIDGE, 12, F.WORN)
	k.block(c + b * Vector3(0.0, -0.30, 1.9), Vector3(4.4, 0.60, 3.4), F.SLATE_STONE.lightened(0.08), b, F.PAVING)


# ---- under the roof --------------------------------------------------------------------------------------------------
func _inside(k) -> void:
	var n := int((Z1 - Z0) / 0.36)
	for i in n:
		var z := lerpf(Z0, Z1, (i + 0.5) / n)
		k.block(Vector3(X, DECK, z), Vector3(WALK * 2 + 0.42, 0.05, 0.335), F.PALE_WOOD.darkened(k.jitter(0.02, 0.20)), Basis(Vector3.UP, k.jitter(-0.008, 0.008)), F.WOOD)
	for s in [-1.0, 1.0]:
		for i in BAYS:
			if s > 0.0 and i % 5 == 2:
				continue                                   # a gap in the bench, to lean out
			k.block(Vector3(X + s * (WALK - 0.16), DECK + 0.44, _z(i + 0.5)), Vector3(0.42, 0.06, _z(1) - _z(0) - 0.3), POST.darkened(0.16), Basis(), F.WOOD)
			for q in [0.12, 0.5, 0.88]:
				k.beam(Vector3(X + s * (WALK - 0.14), DECK, _z(i + q)), Vector3(X + s * (WALK - 0.14), DECK + 0.42, _z(i + q)), 0.08, BEAM, F.WOOD)
	for i in BAYS + 1:
		k.beam(Vector3(X - WALK - 0.24, DECK + 2.94, _z(i)), Vector3(X + WALK + 0.24, DECK + 2.94, _z(i)), 0.20, BEAM, F.WOOD)
		k.beam(Vector3(X, DECK + 2.94, _z(i)), Vector3(X, DECK + 4.6, _z(i)), 0.14, BEAM, F.WOOD)
		if i % 2 == 1:                                     # lamps to the left and right, clear of the pictures
			for s in [-1.0, 1.0]:
				k.beam(Vector3(X + s * 1.42, DECK + 2.9, _z(i)), Vector3(X + s * 1.42, DECK + 2.56, _z(i)), 0.03, F.IRON, k.BRASS)
				k.lamp(Vector3(X + s * 1.42, DECK + 2.32, _z(i)), 0.86)
	for i in BAYS * 3:                                     # rafters and two purlins under the boards
		var z := _z((i + 0.5) / 3.0)
		for s in [-1.0, 1.0]:
			for j in PROFILE.size() - 1:
				k.beam(Vector3(X + s * PROFILE[j].x, DECK + PROFILE[j].y - 0.06, z), Vector3(X + s * PROFILE[j + 1].x, DECK + PROFILE[j + 1].y - 0.06, z), 0.075, BEAM.lightened(0.12), F.WOOD, 0.11)
	for s in [-1.0, 1.0]:
		k.beam(Vector3(X + s * PROFILE[1].x, DECK + PROFILE[1].y - 0.17, Z0 - 0.5), Vector3(X + s * PROFILE[1].x, DECK + PROFILE[1].y - 0.17, Z1 + 0.5), 0.12, BEAM, F.WOOD)
	for i in PICTURES:
		var z := _picture_z(i)
		k.block(Vector3(X, DECK + 2.42, z), Vector3(3.02, 0.94, 0.045), F.DARK_OAK, Basis(), F.WOOD)
		for h in [1.94, 2.90]:
			k.beam(Vector3(X - 1.56, DECK + h, z), Vector3(X + 1.56, DECK + h, z), 0.075, GOLD.darkened(0.1), F.WOOD)
		for q in [-1.0, 1.0]:
			k.beam(Vector3(X + q * 1.54, DECK + 1.92, z), Vector3(X + q * 1.54, DECK + 3.0, z), 0.075, GOLD.darkened(0.1), F.WOOD)
	# somebody's umbrella stands forgotten in a corner; a kettle and two cups under the middle tower
	var u := Vector3(X - WALK + 0.12, DECK, _z(8.9))
	k.beam(u, u + Vector3(-0.10, 0.95, 0.05), 0.02, F.IRON)
	k.lathe(u + Vector3(-0.012, 0.10, 0.006), PackedVector2Array([Vector2(0.01, 0.0), Vector2(0.05, 0.42), Vector2(0.035, 0.62), Vector2(0.01, 0.66)]), Color("c8424a"), 8, k.SILK, Basis(Vector3.BACK, 0.10))
	var tea := Vector3(X + WALK - 0.18, DECK + 0.47, 416.6)
	k.lathe(tea, PackedVector2Array([Vector2(0.09, 0.0), Vector2(0.12, 0.07), Vector2(0.09, 0.15), Vector2(0.02, 0.18), Vector2(0.004, 0.21)]), Color("4d6a7c"), 12, F.WORN)
	for z in [0.30, 0.46]:
		k.lathe(tea + Vector3(-0.06, 0, z), PackedVector2Array([Vector2(0.03, 0.0), Vector2(0.045, 0.06), Vector2(0.038, 0.062), Vector2(0.004, 0.02)]), F.CREAM, 10, F.WORN)


func _outside(k) -> void:
	for i in PIERS.size():
		for j in 9:                                        # ivy climbing the piers from the bank
			var turn := TAU * (j * 0.618 + 0.13 * i)
			var y: float = maxf(float(FEET[i]), 0.4) + k.jitter(3.0, 11.0) * (0.55 if i == 1 else 1.0)
			var w := 1.0 + (DECK - 3.35 - y) * 0.020
			var d := Vector3(cos(turn), 0.0, sin(turn))
			var r := minf(2.72 * w / maxf(0.01, absf(d.x)), 1.56 * w / maxf(0.01, absf(d.z)))
			k.ivy(Vector3(X, y, float(PIERS[i])) + d * (r + 0.06), y - maxf(float(FEET[i]), 0.2) + 0.4, j * 13 + i, Vector3(signf(d.x), 0, 0) if absf(d.x) * 1.56 > absf(d.z) * 2.72 else Vector3(0, 0, signf(d.z)))
		for s in [-1.0, 1.0]:
			for q in [-1.0, 1.0]:
				var c := Vector3(X + s * (WALK + 0.52), DECK + 0.80, float(PIERS[i]) + q * 1.55)
				k.block(c, Vector3(0.34, 0.26, 2.2), F.OAK, Basis(), F.WOOD)
				for f in 5:
					k.flowers(c + Vector3(s * 0.05, 0.10, -0.88 + 0.44 * f), 0.55, i * 31 + f * 7 + int(s * 3.0 + q), [Color("f0708c"), Color("fff0c8"), Color("e8485a")][(f + i) % 3])
				if (i + int(q)) % 2 == 0:
					k.ivy(c + Vector3(s * 0.18, 0.05, 0.4 * q), 1.6, i * 17 + int(q * 5.0), Vector3(s, 0, 0))
			# a little glass bell at each corner of the lower eaves
			for q in [-1.0, 1.0]:
				var p := Vector3(X + s * 3.9, DECK + 4.38, float(PIERS[i]) + q * 4.72)
				k.beam(p, p - Vector3.UP * 0.34, 0.012, F.IRON)
				k.lathe(p - Vector3.UP * 0.62, PackedVector2Array([Vector2(0.13, 0.0), Vector2(0.12, 0.14), Vector2(0.06, 0.26), Vector2(0.01, 0.29)]), Color("9ad7dc"), 10, k.BRASS)
				k.beam(p - Vector3.UP * 0.6, p - Vector3.UP * 0.86, 0.01, F.IRON)
				k.block(p - Vector3.UP * 0.98, Vector3(0.09, 0.24, 0.01), F.CREAM, Basis(Vector3.UP, 0.6 * q), k.SILK)


# ---- the pictures ----------------------------------------------------------------------------------------------------
## One face of picture i: flat paper shapes in layers, the way a child cuts a story. s: the side it looks to (z).
func _picture(k, i: int, s: float, old: bool) -> void:
	var c := Vector3(X, DECK + 2.42, _picture_z(i) + s * 0.026)
	var b := Basis(Vector3.UP, 0.0 if s > 0.0 else PI)
	var rain: float = [0.35, 1.0, 0.8, 0.0, 0.0, 0.0, 0.0][i]
	var top: Color = [Color("51648a"), Color("3d5078"), Color("4a5d86"), Color("7fb0cf"), Color("8cc6de"), Color("ffd98f"), Color("9fd3e4")][i]
	var low: Color = [Color("8795a8"), Color("6d7f9c"), Color("8a97ad"), Color("f7e3b0"), Color("fdf0c9"), Color("fff3cd"), Color("f9ecca")][i]
	var put := func(p: Array, col: Color, layer: int) -> void:
		var q := []
		for v: Vector2 in p:
			q.append(c + b * Vector3(v.x, v.y, 0.004 + 0.004 * layer))
		if q.size() == 3:
			q.append(q[2])
		var shade := col.lerp(Color("b5a68f"), 0.60) if old else col
		k.face(q[0], q[1], q[2], q[3], shade, F.PAINTED)
	var disc := func(o: Vector2, r: float, col: Color, layer: int, from := 0.0, to := TAU, n := 14) -> void:
		for j in n:
			var a0 := lerpf(from, to, float(j) / n)
			var a1 := lerpf(from, to, float(j + 1) / n)
			put.call([o, o + Vector2(cos(a0), sin(a0)) * r, o + Vector2(cos(a1), sin(a1)) * r], col, layer)
	for j in 6:                                           # the sky in strips
		var y0 := lerpf(-0.42, 0.42, j / 6.0)
		var y1 := lerpf(-0.42, 0.42, (j + 1) / 6.0)
		put.call([Vector2(-1.46, y0), Vector2(1.46, y0), Vector2(1.46, y1), Vector2(-1.46, y1)], low.lerp(top, (j + 0.5) / 6.0), 0)
	if i >= 3:                                            # the sun comes out, and stays
		var sun: Vector2 = [Vector2(0.0, 0.30), Vector2(-0.9, 0.22), Vector2(0.85, 0.02), Vector2(-0.95, 0.20)][i - 3]
		var r: float = [0.17, 0.15, 0.30, 0.13][i - 3]
		for j in 12:
			var a := TAU * j / 12.0
			put.call([sun + Vector2(cos(a - 0.07), sin(a - 0.07)) * r * 1.15, sun + Vector2(cos(a + 0.07), sin(a + 0.07)) * r * 1.15, sun + Vector2(cos(a), sin(a)) * minf(r * 1.9, 0.40 - absf(sun.y) * absf(sin(a)))], Color("ffd26a"), 1)
		disc.call(sun, r, Color("ffc24d"), 2)
	for j in 10:                                          # the bridge, a bow across the picture
		var x0 := lerpf(-1.46, 1.46, j / 10.0)
		var x1 := lerpf(-1.46, 1.46, (j + 1) / 10.0)
		var y0 := -0.33 + 0.10 * (1.0 - pow(x0 / 1.46, 2.0))
		var y1 := -0.33 + 0.10 * (1.0 - pow(x1 / 1.46, 2.0))
		put.call([Vector2(x0, -0.42), Vector2(x1, -0.42), Vector2(x1, y1), Vector2(x0, y0)], Color("7a4a3e"), 3)
		put.call([Vector2(x0, y0 - 0.025), Vector2(x1, y1 - 0.025), Vector2(x1, y1), Vector2(x0, y0)], Color("c8424a"), 4)
	var floor_at := func(x: float) -> float: return -0.33 + 0.10 * (1.0 - pow(x / 1.46, 2.0))
	var she := func(x: float, face: float, bag: float) -> void:
		var y: float = floor_at.call(x)
		put.call([Vector2(x - 0.15, y), Vector2(x + 0.15, y), Vector2(x + 0.05, y + 0.30), Vector2(x - 0.05, y + 0.30)], Color("3b3f74"), 6)
		put.call([Vector2(x - 0.12, y + 0.03), Vector2(x + 0.12, y + 0.03), Vector2(x + 0.11, y + 0.07), Vector2(x - 0.11, y + 0.07)], Color("fff0c8"), 7)
		put.call([Vector2(x - face * 0.02, y + 0.42), Vector2(x - face * 0.13, y + 0.16), Vector2(x - face * 0.07, y + 0.14), Vector2(x + face * 0.03, y + 0.40)], Color("c9683e"), 7)
		disc.call(Vector2(x + face * 0.01, y + 0.37), 0.062, Color("ffe0c4"), 8, 0.0, TAU, 10)
		put.call([Vector2(x - 0.14, y + 0.40), Vector2(x + 0.14, y + 0.40), Vector2(x + 0.10, y + 0.425), Vector2(x - 0.10, y + 0.425)], Color("2c2f57"), 9)
		put.call([Vector2(x - 0.075, y + 0.42), Vector2(x + 0.075, y + 0.42), Vector2(x - face * 0.05, y + 0.60)], Color("2c2f57"), 9)
		if bag != 0.0:
			var g := Vector2(x + bag, y + (0.0 if absf(bag) > 0.2 else 0.10))
			put.call([g + Vector2(-0.075, 0), g + Vector2(0.075, 0), g + Vector2(0.075, 0.11), g + Vector2(-0.075, 0.11)], Color("9a5f38"), 8)
			put.call([g + Vector2(-0.075, 0.045), g + Vector2(0.075, 0.045), g + Vector2(0.075, 0.065), g + Vector2(-0.075, 0.065)], Color("e2b25e"), 9)
	var he := func(x: float, face: float, shade: float) -> void:
		var y: float = floor_at.call(x)
		put.call([Vector2(x - 0.09, y), Vector2(x + 0.09, y), Vector2(x + 0.07, y + 0.34), Vector2(x - 0.07, y + 0.34)], Color("5d7a4a"), 6)
		put.call([Vector2(x - 0.02, y), Vector2(x + 0.02, y), Vector2(x + 0.02, y + 0.10), Vector2(x - 0.02, y + 0.10)], Color("3a4b33"), 7)
		disc.call(Vector2(x, y + 0.41), 0.062, Color("f6cfa8"), 8, 0.0, TAU, 10)
		disc.call(Vector2(x - face * 0.01, y + 0.425), 0.066, Color("4a3329"), 9, 0.35 if face < 0.0 else -0.2, PI + (0.2 if face < 0.0 else -0.35), 8)
		var hand := Vector2(x + face * 0.10, y + 0.22)
		if shade > 0.5:
			put.call([hand + Vector2(-0.008, -0.04), hand + Vector2(0.008, -0.04), hand + Vector2(0.008, 0.34), hand + Vector2(-0.008, 0.34)], Color("3a2f2a"), 10)
			disc.call(hand + Vector2(0.0, 0.28), 0.25, Color("d4483f"), 10, 0.0, PI, 12)
			for q in 3:
				put.call([hand + Vector2(-0.17 + 0.17 * q - 0.004, 0.28), hand + Vector2(-0.17 + 0.17 * q + 0.004, 0.28), hand + Vector2(0.0, 0.53)], Color("8c2a2c"), 11)
		elif shade > 0.0:
			put.call([hand + Vector2(-0.02, -0.16), hand + Vector2(0.02, 0.10), hand + Vector2(0.0, 0.12), hand + Vector2(-0.035, -0.10)], Color("d4483f"), 10)
	match i:
		0: she.call(-0.85, 1.0, 0.30)
		1: he.call(0.62, -1.0, 1.0)
		2:
			she.call(-0.52, 1.0, -0.28)
			he.call(0.52, -1.0, 1.0)
		3:
			for j in 9:                                   # the last drops along the eaves
				disc.call(Vector2(-1.2 + 0.3 * j, 0.36 - 0.05 * (j * 7 % 4)), 0.022, Color("e9fbff"), 5, 0.0, TAU, 6)
		4:
			she.call(-0.20, 1.0, -0.26)
			he.call(0.24, -1.0, 1.0)
		5: he.call(0.42, 1.0, 0.3)
		6:
			she.call(0.42, 1.0, 0.13)
			for j in 3:                                   # birds
				var p := Vector2(0.75 + 0.18 * j, 0.20 + 0.06 * (j % 2))
				put.call([p, p + Vector2(0.06, 0.035), p + Vector2(0.05, 0.015)], Color("40506e"), 5)
				put.call([p, p + Vector2(-0.05, 0.015), p + Vector2(-0.06, 0.035)], Color("40506e"), 5)
	for j in int(rain * 34.0):
		var p := Vector2(fposmod(j * 0.618 * 2.9, 2.84) - 1.40, fposmod(j * 0.377, 0.66) - 0.26)
		put.call([p, p + Vector2(0.010, 0.0), p + Vector2(0.040, 0.13), p + Vector2(0.030, 0.13)], Color("c8dcf0"), 12)


# ---- awake -----------------------------------------------------------------------------------------------------------
func wake() -> void:
	solid_box(Transform3D(Basis(), Vector3(X, DECK - 0.2, (Z0 + Z1) * 0.5)), Vector3(WALK * 2 + 0.7, 0.45, Z1 - Z0))
	for s in [-1.0, 1.0]:
		var z := Z0 - 1.9 if s < 0.0 else Z1 + 1.9
		solid_box(Transform3D(Basis(), Vector3(X, DECK - 0.29, z)), Vector3(4.4, 0.60, 3.8))
		solid_box(Transform3D(Basis(), Vector3(X + s * (WALK + 0.24), DECK + 0.55, (Z0 + Z1) * 0.5)), Vector3(0.24, 1.1, Z1 - Z0))
	for i in PIERS.size():
		var top := DECK - 0.9
		var foot := float(FEET[i]) - 1.5
		solid_box(Transform3D(Basis(), Vector3(X, (top + foot) * 0.5, PIERS[i])), Vector3(6.2, top - foot, 3.9))
	for r in _cores:
		solid_box(Transform3D(Basis(), r[0]), r[1])
	solid_mesh(_slopes)               # every roof of the bridge carries her too
	guests("swallows", PackedVector2Array([Vector2(X + 14.0, 404.0), Vector2(X - 16.0, 428.0)]), 6.0, 19.0)
	_show()


func begin() -> void:
	_at = -1
	_run = 0
	_show()


func _show() -> void:
	if near_root == null:
		return
	var fine := bool(state().get("done", false))
	for n in near_root.get_children():
		if str(n.name) == "faded":
			n.visible = not fine
		elif str(n.name) == "bright":
			n.visible = fine


func tick(dt: float, her: Vector3) -> void:
	if _bells > 0:
		_bell_t -= dt
		if _bell_t <= 0.0:
			_bell_t = 0.24
			_bells -= 1
			_ring(float(PIERS[_bells % 3]), 1.0 + 0.125 * (_bells % 5))
	_t -= dt
	if _t > 0.0:
		return
	_t = 0.1
	if absf(her.x - X) > WALK + 0.4 or her.y < DECK - 0.6 or her.y > DECK + 2.6 or her.z < Z0 - 2.0 or her.z > Z1 + 2.0:
		if _at >= 0 and (absf(her.x - X) > 6.0 or her.z < Z0 - 6.0 or her.z > Z1 + 6.0):
			_at = -1
			_run = 0
		return
	for i in PICTURES:
		if i != _at and absf(her.z - _picture_z(i)) < 2.6:
			_pass(i)
			return


## She walks under picture i: its line, and whether she has read the whole story in one direction.
func _pass(i: int) -> void:
	var step := i - _at if _at >= 0 else 0
	if step == 1 and _run > 0:
		_run += 1
	elif step == -1 and _run < 0:
		_run -= 1
	elif absi(step) == 1:
		_run = step * 2
	else:
		_run = 1 if i == 0 else (-1 if i == PICTURES - 1 else 0)
	_at = i
	var ui = G.sys("ui")
	if ui:
		ui.toast(G.t("regions.rain_bridge.l%d" % (i + 1)), {"dur": 4.2})
	if absi(_run) < PICTURES:
		return
	var st := state()
	var way := "south" if _run > 0 else "north"
	_run = 0
	if bool(st.get(way, false)):
		return
	st[way] = true
	if bool(st.get("south", false)) and bool(st.get("north", false)):
		if ui:
			ui.toast(G.t("regions.rain_bridge.done"), {"dur": 6.0})
		_bells = 9
		done()
		_show()
	elif ui:
		ui.toast(G.t("regions.rain_bridge." + way), {"dur": 5.0})


func _ring(z: float, pitch: float) -> void:
	var a = G.sys("audio")
	if a:
		a.sfx("bell_small", {"pos": Vector3(X, DECK + 4.0, z), "vol": 0.6, "pitch": pitch})
