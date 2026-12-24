extends RefCounted
## What rain and frost have brought down lies before the foot of a wall. The ground's grid is two metres wide: where a cliff
## drops a whole step of it, its foot would end in a row of tents. One slope of the ground's own stuff covers them, from the
## flat to over her head, its upper edge run out in tongues.
##   var t := Talus.new(place, way, opts)     from near(), on the worker thread
##     way      the line before the walls, corners as they come
##     sides    which hands: 1 the left one of who walks along it, -1 the right one
##     start    m from the line where the search begins (a brook's water has no wall in it); reach: where it ends
##     closed   the line comes back to where it began
##     keep     func(p: Vector2) -> float: 0 where nothing may lie (a stair's foot), 1 where it may
##     stone    walls of stone: turf lies on the upper edge in patches, not as one green band (clay grows none)
##   t.arrays, t.faces     for surface() and solid_faces()
##   t.feet                every step where it lies in full: [its toe on the flat, the way out of the wall (x, z), the first of
##                         the eight points of arrays[ARRAY_VERTEX] that go up the wall there]

const HEIGHTS := [0.3, 0.9, 1.6, 2.4, 3.3, 4.3]     # m over the foot: there it follows the wall
const U := Vector3.UP

var arrays := []
var faces := PackedVector3Array()
var feet := []

var _place
var _o := Vector2i.ZERO                 # the ground's corners round the way
var _n := Vector2i.ZERO
var _corner := PackedFloat32Array()


func _init(place, way: PackedVector2Array, o := {}) -> void:
	_place = place
	var step := float(o.get("step", 0.7))
	var reach := float(o.get("reach", 13.0))
	var start := float(o.get("start", 0.8))
	var closed: bool = o.get("closed", false)
	var keep: Callable = o.get("keep", Callable())
	var stone: bool = o.get("stone", false)
	_survey(way, reach)
	var line := _rounded(way, step, closed)
	var m := line.size()
	var wear := FastNoiseLite.new()
	wear.seed = int(o.get("seed", 17))
	wear.frequency = 0.16
	var at := PackedVector3Array()
	var bare := PackedVector3Array()                # the way out of the wall, 0..1: how much a point of the upper edge is stone, not turf
	var tri := PackedInt32Array()
	for s: float in o.get("sides", [-1.0, 1.0]):
		var out := PackedVector2Array()
		var base := PackedFloat32Array()
		var far_: Array = []                        # by height: how far from the line the wall stands
		for l in HEIGHTS.size():
			far_.append(PackedFloat32Array())
		for i in m:
			var d := (line[_i(i + 2, m, closed)] - line[_i(i - 2, m, closed)]).normalized().orthogonal() * s
			out.append(d)
			var u := start
			var h := crag(line[i] + d * u)
			while u < reach - 1.5:                   # the foot: from here it goes up a man's height within a step
				if crag(line[i] + d * (u + 0.9)) - h > 1.3:
					break
				u += 0.25
				h = crag(line[i] + d * u)
			base.append(h)
			for l in HEIGHTS.size():
				while u < reach and crag(line[i] + d * u) < h + HEIGHTS[l]:
					u += 0.1
				far_[l].append(u if u < reach else INF)
		_foreign(line, out, far_, step)
		var part := _parts_of(far_, step, closed)
		var free := PackedFloat32Array()
		for i in m:
			free.append(0.0 if far_[-1][i] == INF else 1.0 if not keep.is_valid() else float(keep.call(line[i] + out[i] * far_[0][i])))
		# it stands before the farthest tip of every tent, and runs evenly along them
		var there := PackedFloat32Array()
		for i in m:
			var w := 1.0
			for e in range(-3, 4):
				var q := _i(i + e, m, closed)
				w = minf(w, (free[q] if part[q] == part[i] else 0.0) + maxf(0.0, absf(e) - 1.0) / 3.0)
			there.append(w if closed or (i > 2 and i < m - 3) else 0.0)
		for l in HEIGHTS.size():
			var tip := PackedFloat32Array()
			for i in m:
				var least := INF
				for e in range(-3, 4):
					var q := _i(i + e, m, closed)
					if part[q] == part[i]:
						least = minf(least, far_[l][q])
				tip.append(least)
			far_[l] = _even(tip, 3, closed, part)
		base = _even(base, 3, closed, part)
		var first := at.size()
		var wide := HEIGHTS.size() + 2
		for i in m + (1 if closed else 0):
			var j := i % m
			var t := j * step + 400.0 * s
			var rill := 0.13 * wear.get_noise_2d(t * 3.1, 0.0)
			var top := 3.0 + 1.6 * wear.get_noise_2d(t, 50.0) + 0.7 * wear.get_noise_2d(t * 4.0, 90.0)
			var toe: float = far_[0][j] - 0.95 - 0.5 * wear.get_noise_2d(t * 2.0, 20.0)
			for v in wide:
				var u := toe
				var y := 0.0
				if v < 2:                                 # out over the flat
					u = toe if v == 0 else lerpf(toe, far_[0][j], 0.55)
					y = crag(line[j] + out[j] * u) + (-0.10 if v == 0 else 0.07)
				else:
					var l := v - 2
					u = far_[l][j] - 0.10 + rill + maxf(0.0, HEIGHTS[l] - top) * 1.1
					y = base[j] + HEIGHTS[l] + 0.04
					if stone:
						y -= clampf(HEIGHTS[l] - top, 0.0, 1.0) * (0.3 + 0.7 * wear.get_noise_2d(t * 0.9, 210.0))
				var q := line[j] + out[j] * u
				if v > 0 and (v < 2 or HEIGHTS[v - 2] <= top):       # (its upper edge goes into the wall)
					y = maxf(y, _over(q) + 0.05)
				if there[j] < 1.0:                         # where the wall ends it sinks into the ground
					y = lerpf(crag(q) - 0.5, y, there[j])
				at.append(Vector3(q.x, y, q.y))
				var lip: bool = stone and v > 1 and HEIGHTS[mini(v - 1, HEIGHTS.size() - 1)] > top
				bare.append(Vector3(-out[j].x, 0, -out[j].y) * (1.0 - smoothstep(0.05, 0.25, wear.get_noise_2d(t * 1.6, 150.0))) if lip else Vector3.ZERO)
				if i == 0 or v == 0 or part[j] != part[_i(i - 1, m, closed)] or (there[j] <= 0.0 and there[_i(i - 1, m, closed)] <= 0.0):
					continue
				var a := first + (i - 1) * wide + v - 1
				var b := a + 1
				var c := a + wide
				var d := c + 1
				tri.append_array(PackedInt32Array([a, b, c, b, d, c]) if s > 0.0 else PackedInt32Array([a, c, b, b, c, d]))
			if there[j] >= 1.0 and i < m:
				feet.append([at[-wide], -out[j], at.size() - wide])
	if tri.is_empty():
		return
	var nor := PackedVector3Array()
	nor.resize(at.size())
	for i in range(0, tri.size(), 3):
		var c := (at[tri[i + 2]] - at[tri[i]]).cross(at[tri[i + 1]] - at[tri[i]])
		for e in 3:
			nor[tri[i + e]] += c
			faces.append(at[tri[i + e]])
	for i in nor.size():
		nor[i] = (nor[i].normalized() + bare[i]).normalized() if nor[i].length_squared() > 0.0 else U
	var ground_says := PackedColorArray()            # (blue 1: it is ground and grows moss by its tiles' own planes, less: by these normals)
	for b in bare:
		ground_says.append(Color(1.0, 1.0, 1.0 - 0.45 * b.length()))
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = at
	arrays[Mesh.ARRAY_NORMAL] = nor
	arrays[Mesh.ARRAY_COLOR] = ground_says
	arrays[Mesh.ARRAY_INDEX] = tri


## The ground's corners round the way: between them it is two flat triangles, and either way of cutting a tile is covered.
func _survey(way: PackedVector2Array, reach: float) -> void:
	var box := Rect2(way[0], Vector2.ZERO)
	for q in way:
		box = box.expand(q)
	var edge := ceili(reach * 0.5) + 1
	_o = Vector2i(floori(box.position.x / 2.0) - edge, floori(box.position.y / 2.0) - edge)
	_n = Vector2i(ceili(box.size.x / 2.0) + 2 * edge + 1, ceili(box.size.y / 2.0) + 2 * edge + 1)
	for j in _n.y:
		for i in _n.x:
			_corner.append(_place.ground((_o.x + i) * 2.0, (_o.y + j) * 2.0))


## The ground at p, the higher of the two ways its tile can be cut.
func crag(p: Vector2) -> float:
	var x := clampf(p.x / 2.0 - _o.x, 0.0, _n.x - 1.01)
	var z := clampf(p.y / 2.0 - _o.y, 0.0, _n.y - 1.01)
	var k := int(z) * _n.x + int(x)
	var fx := fmod(x, 1.0)
	var fz := fmod(z, 1.0)
	var a := _corner[k]
	var b := _corner[k + 1]
	var c := _corner[k + _n.x]
	var d := _corner[k + _n.x + 1]
	var one := a + (b - a) * fx + (c - a) * fz if fx + fz < 1.0 else d + (c - d) * (1.0 - fx) + (b - d) * (1.0 - fz)
	var two := a + (b - a) * fx + (d - b) * fz if fx > fz else a + (d - c) * fx + (c - a) * fz
	return maxf(one, two)


## What the ground reaches round a spot: the slope lies on it.
func _over(p: Vector2) -> float:
	return maxf(crag(p), maxf(maxf(crag(p + Vector2(0.38, 0)), crag(p - Vector2(0.38, 0))), maxf(crag(p + Vector2(0, 0.38)), crag(p - Vector2(0, 0.38)))))


## The line in even steps, its corners rounded.
static func _rounded(way: PackedVector2Array, step: float, closed: bool) -> PackedVector2Array:
	var mid := PackedVector2Array()
	var due := 0.0
	for i in range(1, way.size() + (1 if closed else 0)):
		var a := way[i - 1]
		var b := way[i % way.size()]
		while due < a.distance_to(b):
			mid.append(a.move_toward(b, due))
			due += step
		due -= a.distance_to(b)
	var m := mid.size()
	var line := PackedVector2Array()
	for i in m:
		var sum := Vector2.ZERO
		for e in range(-4, 5):
			sum += mid[_i(i + e, m, closed)]
		line.append(sum / 9.0)
	return line


## In a bend the way out of the line can lead over the line again, to a wall that belongs to another stretch of it.
static func _foreign(line: PackedVector2Array, out: PackedVector2Array, far_: Array, step: float) -> void:
	for i in line.size():
		if far_[0][i] == INF:
			continue
		var long: float = far_[0][i]
		var foot := line[i] + out[i] * long
		for e in range(ceili(6.0 / step), ceili(50.0 / step), ceili(2.0 / step)):
			if (i >= e and line[i - e].distance_to(foot) < long - 1.0) or (i + e < line.size() and line[i + e].distance_to(foot) < long - 1.0):
				for l in far_.size():
					far_[l][i] = INF
				break


## Where the wall leaps back or forth from one step to the next a new slope begins: none hangs across the gap.
static func _parts_of(far_: Array, step: float, closed: bool) -> PackedInt32Array:
	var part := PackedInt32Array([0])
	var m: int = far_[0].size()
	for i in range(1, m):
		var leap := false
		for l in [0, 2, far_.size() - 1]:
			var a: float = far_[l][i - 1]
			var b: float = far_[l][i]
			leap = leap or (a != INF and b != INF and absf(a - b) > 0.8 + 2.5 * step)
		part.append(part[-1] + (1 if leap else 0))
	if closed and part[-1] > 0 and absf(far_[0][0] - far_[0][-1]) < 0.8 + 2.5 * step:      # (the last goes on into the first)
		for i in m:
			if part[i] == part[-1]:
				part[i] = 0
	return part


## Each value the middle of its neighbours of the same part, r to each side, twice; where there is none, the nearest that is.
static func _even(v: PackedFloat32Array, r: int, closed: bool, part: PackedInt32Array) -> PackedFloat32Array:
	var m := v.size()
	var got := -1
	for i in m:
		if v[i] != INF:
			for e in range(got + 1, i):
				v[e] = v[i] if got < 0 or i - e < e - got else v[got]
			got = i
	for e in range(got + 1, m):
		v[e] = v[got] if got >= 0 else 0.0
	for pass_ in 2:
		var w := v.duplicate()
		for i in m:
			var sum := 0.0
			var n := 0
			for e in range(-r, r + 1):
				var q := _i(i + e, m, closed)
				if part[q] == part[i]:
					sum += w[q]
					n += 1
			v[i] = sum / n
	return v


static func _i(i: int, m: int, closed: bool) -> int:
	return posmod(i, m) if closed else clampi(i, 0, m - 1)
