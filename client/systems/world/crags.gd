extends RefCounted
## The buttresses of the great walls (docs/systems/map-design.md §6). In the height grid a wall is one plane from its foot
## to its crest: two metres a cell draw nothing smaller. So pillars of hewn rock stand against it, shoulder to shoulder
## with gullies between them. Each climbs the fall line from break to break; at a break a slab has come off one side of it,
## and there a ledge runs out along the face where turf, snow and leaning trees hold. The breaks lie in the beds of the
## mountain, which all dip one way. Flakes come out of the wall higher up, small ribs stand at its foot, and in the gullies
## between them lie fans of scree, painted by the ground they run out on, so wall and meadow join in a slope.
## One of these builds one wall, on a worker thread of its own (landforms.gd): no nodes and no resources here, heights in,
## triangles out.
##   kept(world) -> Dictionary   the ground they leave free: every path, and what the data has given a place
##   build() -> void        groups: Vector2i -> {near, far: [v, n, i, colours], faces}
##                          trees: [[is it a red one, at, size, out], …] · blocks: [[at, size], …]
##                          cells: the ground under them (map_patch.gd under_rock: no plant grows there)
##   colours: r 1, g 1 - weathered (an upper edge), b as landforms.gd: 0.5 rock, 0 bare all over, a the painted shade in the corners
##   (1 open air, 0 deep in a crack)

## Where walls are dressed. at, r: the circle; wide: a pillar's width (m); beds: metres from break to break; proud: how far
## it stands out, in widths; rise: a wall lower than this gets none; tall: the share of the wall a pillar climbs; dip: the
## beds' fall (x, z; metres a metre); step: how much of every break is ledge on a wall that leans; wet: they stand in a lake
## or a river as well; ways: above this height stones line the paths; litter: so many heaps of scree are tried on the
## ground round it; near: from how many metres off it is drawn in its coarse form (else landforms.gd NEAR): thousands of
## stones smaller than a pixel cost the ground's shader dear. The painted downs in the south have none: they are clay, and rain rounds clay off.
const WALLS := [
	{"id": "frostwatch", "at": Vector2(64, -954), "r": 500.0, "wide": Vector2(36, 84), "beds": Vector2(48, 104), "proud": Vector2(0.17, 0.27),
		"rise": 60.0, "tall": Vector2(0.35, 0.95), "dip": Vector2(0.16, 0.05), "step": 0.0, "top": 640.0, "seed": 11, "ways": 40.0},
	{"id": "tarn rim", "at": Vector2(92, -608), "r": 62.0, "wide": Vector2(5, 12), "beds": Vector2(4, 9), "proud": Vector2(0.2, 0.34),
		"rise": 8.0, "tall": Vector2(0.6, 1.0), "dip": Vector2(0.09, 0.05), "step": 0.35, "top": 110.0, "seed": 17, "near": 300.0, "litter": 150},
	{"id": "chalk coast", "at": Vector2(-980, 600), "r": 230.0, "wide": Vector2(20, 46), "beds": Vector2(18, 44), "proud": Vector2(0.16, 0.28),
		"rise": 28.0, "tall": Vector2(0.5, 1.0), "dip": Vector2(0.07, -0.03), "step": 0.3, "top": 200.0, "seed": 23},
	{"id": "table", "at": Vector2(1180, -590), "r": 350.0, "wide": Vector2(30, 72), "beds": Vector2(56, 130), "proud": Vector2(0.14, 0.24),
		"rise": 60.0, "tall": Vector2(0.3, 0.98), "dip": Vector2(-0.05, 0.04), "step": 0.0, "top": 560.0, "seed": 31},
	{"id": "cedar gorge", "at": Vector2(-790, -900), "r": 330.0, "wide": Vector2(16, 36), "beds": Vector2(14, 32), "proud": Vector2(0.14, 0.24),
		"rise": 26.0, "tall": Vector2(0.45, 1.0), "dip": Vector2(0.03, 0.09), "step": 0.3, "top": 150.0, "seed": 41, "wet": true},
	{"id": "spring head", "at": Vector2(1404, 460), "r": 34.0, "wide": Vector2(9, 21), "beds": Vector2(8, 17), "proud": Vector2(0.17, 0.28),
		"rise": 13.0, "tall": Vector2(0.5, 1.0), "dip": Vector2(0.06, 0.04), "step": 0.35, "top": 90.0, "seed": 57, "wet": true},
	{"id": "long edge", "at": Vector2(610, -200), "r": 400.0, "wide": Vector2(13, 30), "beds": Vector2(9, 20), "proud": Vector2(0.16, 0.28),
		"rise": 18.0, "tall": Vector2(0.55, 1.0), "dip": Vector2(0.02, 0.08), "step": 0.45, "top": 110.0, "seed": 61},
	{"id": "mirror lake", "at": Vector2(100, 500), "r": 230.0, "wide": Vector2(11, 27), "beds": Vector2(9, 21), "proud": Vector2(0.17, 0.28),
		"rise": 15.0, "tall": Vector2(0.45, 1.0), "dip": Vector2(-0.08, 0.03), "step": 0.4, "top": 110.0, "seed": 71, "wet": true},
	{"id": "west scarp", "at": Vector2(-2330, -960), "r": 190.0, "wide": Vector2(22, 52), "beds": Vector2(20, 48), "proud": Vector2(0.16, 0.27),
		"rise": 36.0, "tall": Vector2(0.45, 1.0), "dip": Vector2(0.09, 0.04), "step": 0.35, "top": 260.0, "seed": 83},
	{"id": "lighthouse bluffs", "at": Vector2(2236, -520), "r": 180.0, "wide": Vector2(18, 40), "beds": Vector2(16, 34), "proud": Vector2(0.15, 0.26),
		"rise": 28.0, "tall": Vector2(0.45, 1.0), "dip": Vector2(-0.04, 0.07), "step": 0.35, "top": 120.0, "seed": 101},
	{"id": "north head", "at": Vector2(2338, -196), "r": 110.0, "wide": Vector2(9, 20), "beds": Vector2(7, 16), "proud": Vector2(0.18, 0.3),
		"rise": 15.0, "tall": Vector2(0.5, 1.0), "dip": Vector2(0.07, 0.04), "step": 0.4, "top": 80.0, "seed": 107},
	{"id": "south head", "at": Vector2(-700, 662), "r": 110.0, "wide": Vector2(10, 22), "beds": Vector2(8, 17), "proud": Vector2(0.18, 0.3),
		"rise": 16.0, "tall": Vector2(0.5, 1.0), "dip": Vector2(0.05, -0.05), "step": 0.4, "top": 80.0, "seed": 109},
	{"id": "west shore", "at": Vector2(-2400, -590), "r": 230.0, "wide": Vector2(10, 24), "beds": Vector2(8, 18), "proud": Vector2(0.17, 0.28),
		"rise": 16.0, "tall": Vector2(0.5, 1.0), "dip": Vector2(0.06, 0.06), "step": 0.35, "top": 90.0, "seed": 113},
]
const GRID := 9.0        # m between the places tried
const EYE := 9.0         # m over which the way a wall leans is read
const GROUP := 256.0     # m a side: one mesh near, one far
const BACK := 4.0        # m a pillar's sides reach into the wall
const WAY := 96.0        # m a side: the cells of kept()
const CELL := 4.0        # m: the cells of the ground under them (map_patch.gd)
const STONE := 0.5
const BARE := 0.0
enum {PILLAR, FLAKE, RIB}

var W
var MP
var wall: Dictionary
var groups := {}
var trees: Array = []
var blocks: Array = []
var pillars := 0
var ms := 0
var cells := PackedInt32Array()
var _axis := {}          # Vector2i(48 m) -> [Vector4(x, y, z, half width)]: the pillars that stand already
var _ways := {}
var _fans: Array[Vector3] = []     # x, reach, z
var _falls: Array = []
var _fine := 1.0         # a low wall is dressed in a smaller measure


func _init(world, which: int, falls: Array, ways: Dictionary) -> void:
	W = world
	MP = world._mp
	wall = WALLS[which]
	_fine = clampf(float(wall.rise) / 18.0, 0.4, 1.0)
	_ways = ways
	for f: Dictionary in falls:
		_falls.append([Vector3(f.top[0], f.top[1], f.top[2]), Vector3(f.bottom[0], f.bottom[1], f.bottom[2]), float(f.w)])


## Vector2i(96 m) -> [Vector4(x, y, z, how far round it)]
static func kept(world) -> Dictionary:
	var out := {}
	var keep := func(x: float, z: float, r: float, up := 0.0) -> void:
		var k := Vector2i(floori(x / WAY), floori(z / WAY))
		if not out.has(k):
			out[k] = []
		out[k].append(Vector4(x, maxf(world.height_at(x, z), 0.0) + up, z, r))
	for l: Dictionary in world._mp.trails.lines:
		for i in l.pts.size() - 1:
			var a: Vector2 = l.pts[i]
			var b: Vector2 = l.pts[i + 1]
			for k in ceili(a.distance_to(b) / 6.0):
				var q := a.lerp(b, k * 6.0 / a.distance_to(b))
				keep.call(q.x, q.y, 3.5)
	for p: Dictionary in world._mp.L.get("pools", []):
		keep.call(float(p.x), float(p.z), float(p.r) + 9.0)
	for m: Dictionary in _data("res://data/gen/landmarks.json").get("LANDMARKS", []):
		keep.call(float(m.x), float(m.z), float(m.r) + 8.0)
	var placed := _data("res://data/gen/placements.json")
	for kind: String in placed:
		if placed[kind] is Array:
			for m in placed[kind]:
				if m is Dictionary and m.has("x") and m.has("z"):
					keep.call(float(m.x), float(m.z), 16.0 if kind == "LOTUS" else 7.0)
	var wilds := _data("res://data/gen/wilds.json")
	for m: Dictionary in wilds.get("PAGE_SITES", []):      # (a page's arena with all that stands in it)
		keep.call(float(m.x), float(m.z), float(m.get("arena", 20.0)) + 4.0)
	for m: Dictionary in wilds.get("PEAK_STARS", []):
		keep.call(float(m.x), float(m.z), 7.0)
	var strays := _data("res://data/wilds_sites.json")
	for m: Dictionary in strays.get("stars", []) + strays.get("cairns", []) + strays.get("puzzles", []):
		for at: Array in [m.get("p", []), m.get("pos", []), m.get("chest", [])]:
			if at.size() == 3:
				keep.call(at[0], at[2], 7.0)
	for c: Dictionary in wilds.get("RINGS", []):   # (the line a ring course is flown along)
		for i in c.rings.size() - 1:
			var a := Vector3(c.rings[i][0], c.rings[i][2], c.rings[i][1])
			var b := Vector3(c.rings[i + 1][0], c.rings[i + 1][2], c.rings[i + 1][1])
			for k in 9:
				var q := a.lerp(b, k / 8.0)
				keep.call(q.x, q.z, 8.0, q.y)
	for a: Dictionary in world._mp.L.get("arches", []):    # (the way through under an arch)
		var from := Vector2(a.a[0], a.a[2])
		var to := Vector2(a.b[0], a.b[2])
		for k in 3:
			var q := from.lerp(to, 0.45 + 0.08 * k)
			for up: float in [0.0, 14.0, 28.0]:
				keep.call(q.x, q.y, 11.0, up)
	for f: Dictionary in world._mp.L.get("falls", []):     # (what one sees a fall over)
		var bot := Vector2(f.bottom[0], f.bottom[2])
		var way := Vector2(f.out[0], f.out[1]).normalized()
		for k in 9:
			var q := bot + way * (6.0 + 9.0 * k)
			keep.call(q.x, q.y, float(f.w) * 0.5 + 5.0 + k)
	for m: Dictionary in _data("res://data/world_fixes.json").get("grass_clear", []):   # (footings of walls)
		keep.call(float(m.x), float(m.z), maxf(float(m.get("r", 0.0)), maxf(float(m.get("hx", 0.0)), float(m.get("hz", 0.0)))) + 2.0)
	for g: Dictionary in _data("res://data/map/regions.json").get("regions", []):
		for m: Dictionary in g.get("spots", []):
			keep.call(float(m.x), float(m.z), 12.0)
		for m: Dictionary in g.get("lakes", []):
			keep.call(float(m.x), float(m.z), float(m.r) + 8.0)
		for tr: Dictionary in g.get("trails", []):
			for q: Array in tr.pts:
				keep.call(q[0], q[2], 4.5)
		for q: Array in g.get("slot", []):
			keep.call(q[0], q[2], 18.0)
		for q: Array in g.get("ledge", []):
			keep.call(q[0], q[2], 6.0)
		for q in g.get("log", {}).values():
			if q is Array:
				keep.call(q[0], q[2], 16.0)
	var sites := _data("res://data/regions.json")
	for id: String in sites:
		if not sites[id] is Dictionary:
			continue
		var row: Dictionary = sites[id]
		if row.has("site"):
			keep.call(row.site[0], row.site[1], minf(float(row.get("r", 10.0)), 40.0) + 4.0)
		for q: Array in row.get("clear", []):
			keep.call(q[0], q[1], float(q[2]) + 3.0)
		for q: Array in row.get("trees", []):
			keep.call(q[0], q[1], 3.0)
		for line: Array in row.get("trails", []) + row.get("boards", []) + row.get("ways", []):
			for i in line.size() - 1:
				var a := Vector2(line[i][0], line[i][1])
				var b := Vector2(line[i + 1][0], line[i + 1][1])
				for k in maxi(ceili(a.distance_to(b) / 6.0), 1):
					var q := a.lerp(b, k * 6.0 / maxf(a.distance_to(b), 6.0))
					keep.call(q.x, q.y, 3.5)
	return out


static func _data(path: String) -> Dictionary:
	var v = JSON.parse_string(FileAccess.get_file_as_string(path)) if FileAccess.file_exists(path) else null
	return v if v is Dictionary else {}


func build() -> void:
	var t0 := Time.get_ticks_msec()
	var rng := RandomNumberGenerator.new()
	rng.seed = int(wall.seed)
	var feet: Array = []
	var faces: Array = []
	var c: Vector2 = wall.at
	var r: float = wall.r
	var grid := GRID * _fine
	for j in range(-int(r / grid), int(r / grid) + 1):
		for i in range(-int(r / grid), int(r / grid) + 1):
			var p := c + (Vector2(i, j) + Vector2(rng.randf_range(-0.4, 0.4), rng.randf_range(-0.4, 0.4))) * grid
			if p.distance_to(c) > r:
				continue
			var y: float = W.height_at(p.x, p.y)
			if y < -5.0 or y > float(wall.top):
				continue
			var g := _lie(p)
			var s := g.length()
			if s < 0.5:
				continue
			var u := g / s
			if W.height_at(p.x + u.x * 14.0 * _fine, p.y + u.y * 14.0 * _fine) - y < 15.0 * _fine:
				continue
			var fall: float = y - W.height_at(p.x - u.x * 12.0 * _fine, p.y - u.y * 12.0 * _fine)
			if fall < 8.4 * _fine or y < 1.5:
				feet.append(p)
			elif fall > 12.6 * _fine:
				faces.append(p)
	_shuffle(feet, rng)
	_shuffle(faces, rng)
	for p: Vector2 in feet:
		_pillar(p, rng, PILLAR)
	for p: Vector2 in faces:
		_pillar(p, rng, FLAKE)
	for p: Vector2 in feet:
		_pillar(p, rng, RIB)
	for p: Vector2 in feet:
		if rng.randf() < 0.3:
			_fan(p, rng)
	var big := clampf(float(wall.rise) / 26.0, 0.6, 1.5)
	for p: Vector2 in feet:       # along the foot lies what breaks off the wall, in heaps with gaps between them
		if rng.randf() > (0.42 if wall.get("wet", false) else 0.3):
			continue
		var out := -_lie(p).normalized()
		var q := p + out * rng.randf_range(-1.0, 4.0) * big
		var way := out.orthogonal() * (-1.0 if rng.randf() < 0.5 else 1.0)
		for k in rng.randi_range(2, 5):
			var size := (0.5 + 2.0 * pow(rng.randf(), 2.0)) * big
			var at := Vector3(q.x, W.height_at(q.x, q.y), q.y)
			if at.y > -1.0 and _open(q.x, q.y) and _lie(q).length() < 1.1 and _free(at, size, 0.9) and not _in_the_way(at, out, size + 1.0, size + 1.0):
				blocks.append([at, size])
			q += way * (size + rng.randf_range(0.6, 3.2)) + out * rng.randf_range(-1.6, 1.6)
	if float(wall.step) == 0.0:   # what rolled far out from a mountain: a few great blocks among the trees, small ones beside them
		for i in range(0, feet.size(), 9):
			var out := -_lie(feet[i]).normalized()
			var q: Vector2 = feet[i] + out.rotated(rng.randf_range(-0.6, 0.6)) * rng.randf_range(26.0, 95.0)
			for k in rng.randi_range(1, 4):
				var size := (2.4 + 4.6 * pow(rng.randf(), 2.0)) * (1.0 if k == 0 else rng.randf_range(0.2, 0.5))
				var at := Vector3(q.x, W.height_at(q.x, q.y), q.y)
				if at.y > 3.0 and _open(q.x, q.y) and _lie(q).length() < 0.62 and not _in_the_way(at, out, size + 1.0, size + 1.0):
					blocks.append([at, size])
				q += Vector2.from_angle(rng.randf() * TAU) * (size + rng.randf_range(2.0, 6.0))
	if wall.has("ways"):
		_beside(rng)
	for i in int(wall.get("litter", 0)):     # heaps of scree on the ground before it: large stones in the middle, small ones round them
		var mid := c + Vector2.from_angle(rng.randf() * TAU) * sqrt(rng.randf()) * (r + 45.0)
		var wide := rng.randf_range(1.8, 6.5)
		if _lie(mid).length() > 1.25 or W.height_at(mid.x, mid.y) < 1.0:
			continue
		for k in int(wide * rng.randf_range(3.0, 7.0)):
			var t := sqrt(rng.randf())
			var q := mid + Vector2.from_angle(rng.randf() * TAU) * wide * (t if k % 4 > 0 else 2.0 * t)      # (a few have rolled on)
			var at := Vector3(q.x, W.height_at(q.x, q.y), q.y)
			if _open(q.x, q.y) and not _in_the_way(at, Vector2.RIGHT, 0.0, 0.0):
				blocks.append([at, (0.13 + 1.2 * pow(rng.randf(), 2.6)) * (1.2 - 0.75 * t)])
	for b: Array in blocks:
		_stone(b[0], b[1], rng)
	ms = Time.get_ticks_msec() - t0


## A block that lies on the ground: five to seven uneven sides, a belly, a worn shoulder, a head that is not level. Its foot is
## in the ground; one a walker could stumble over is solid.
func _stone(at: Vector3, size: float, rng: RandomNumberGenerator) -> void:
	var m := rng.randi_range(5, 7) if size > 1.2 else (5 if size > 0.35 else 4)
	var turn := rng.randf() * TAU
	var long := rng.randf_range(1.0, 1.5)
	var plan := PackedVector2Array()
	for k in m:
		var o := Vector2.from_angle(TAU * (k + rng.randf_range(-0.3, 0.3)) / m) * rng.randf_range(0.8, 1.1) * size
		plan.append(Vector2(o.x * long, o.y).rotated(turn))
	var tip := Vector2.from_angle(rng.randf() * TAU) * rng.randf_range(0.05, 0.45)
	var high := size * rng.randf_range(0.6, 1.05)
	var root := -0.4 - 1.2 * _lie(Vector2(at.x, at.z)).length()      # (on a slope its lower side goes as deep as the ground falls)
	var off := Vector2.from_angle(rng.randf() * TAU) * size * rng.randf_range(0.0, 0.25)
	var rings: Array = []
	for level: Array in [[root - 0.15, 0.95, 0.5], [0.18, 1.0, 0.95], [0.78, 0.72, 1.0], [0.92, 0.0, 1.0]] if size > 0.35 else [[root, 1.0, 0.7], [0.6, 0.7, 1.0], [0.75, 0.0, 1.0]]:
		var pts := PackedVector3Array()
		var tone := PackedFloat32Array()
		var lift := 0.0
		for k in m:
			var o: Vector2 = plan[k] * float(level[1]) * (rng.randf_range(0.86, 1.08) if level[1] > 0.0 else 1.0) + off * maxf(level[0], 0.0)
			if level[0] > 0.0:
				var u := rng.randf_range(-0.07, 0.07) * size
				lift = u if level[1] > 0.0 or k == 0 else lift      # (one point at the very top, or it gapes there)
			pts.append(at + Vector3(o.x, float(level[0]) * high + (o.dot(tip) + lift if level[0] > 0.0 else 0.0), o.y))
			tone.append(level[2])
		pts.append(pts[0])
		tone.append(tone[0])
		rings.append([pts, tone, 0.3 if level[0] > 0.7 else 0.0, false])
	var grp := _group(Vector2(at.x, at.z))
	_skin(grp.near, rings, grp if size > 0.55 else {})
	if size > (0.9 if wall.has("near") else 2.2):
		_skin(grp.far, [rings[0], rings[2], rings[3]], {})


## Stones of all sizes on both sides of the paths through a mountain's scree: thick at the edge, thinning out away from it.
func _beside(rng: RandomNumberGenerator) -> void:
	for l: Dictionary in MP.trails.lines:
		for i in l.pts.size() - 1:
			var a: Vector2 = l.pts[i]
			var b: Vector2 = l.pts[i + 1]
			if a.distance_to(wall.at) > float(wall.r) or W.height_at(a.x, a.y) < float(wall.ways):
				continue
			for k in ceili(a.distance_to(b) / 1.8):
				var side := (b - a).normalized().orthogonal() * (-1.0 if rng.randf() < 0.5 else 1.0)
				var q := a.lerp(b, rng.randf()) + side * (1.3 + 4.2 * pow(rng.randf(), 1.8))
				if _open(q.x, q.y):
					blocks.append([Vector3(q.x, W.height_at(q.x, q.y), q.y), 0.13 + 0.8 * pow(rng.randf(), 3.2)])


static func _shuffle(a: Array, rng: RandomNumberGenerator) -> void:
	for i in range(a.size() - 1, 0, -1):
		var k := rng.randi_range(0, i)
		var t = a[i]
		a[i] = a[k]
		a[k] = t


## Uphill, and how steeply.
func _lie(p: Vector2) -> Vector2:
	return Vector2(W.height_at(p.x + EYE, p.y) - W.height_at(p.x - EYE, p.y),
		W.height_at(p.x, p.y + EYE) - W.height_at(p.x, p.y - EYE)) / (2.0 * EYE)


## Is a pillar half wide `h` free to stand round `p`? close: how near its neighbour may come.
func _free(p: Vector3, h: float, close: float) -> bool:
	for j in range(-1, 2):
		for i in range(-1, 2):
			for q: Vector4 in _axis.get(Vector2i(floori(p.x / 48.0) + i, floori(p.z / 48.0) + j), []):
				if absf(q.y - p.y) < 15.0 and Vector2(q.x - p.x, q.z - p.z).length() < close * (h + q.w):
					return false
	for f: Array in _falls:
		var top: Vector3 = f[0]
		var bot: Vector3 = f[1]
		if p.y > bot.y - 30.0 and p.y < top.y + 12.0:
			var t := clampf((p.y - bot.y) / maxf(top.y - bot.y, 1.0), 0.0, 1.0)
			var q := bot.lerp(top, t)
			if Vector2(q.x - p.x, q.z - p.z).length() < h + 0.5 * f[2] + 2.0:
				return false
	return true


## Would rock of this section stand in a path, or against what has its place here?
func _in_the_way(c: Vector3, out: Vector2, half: float, proud: float) -> bool:
	for j in range(-1, 2):
		for i in range(-1, 2):
			for q: Vector4 in _ways.get(Vector2i(floori(c.x / WAY) + i, floori(c.z / WAY) + j), []):
				if q.y - c.y < 15.0 and c.y - q.y < 50.0:      # (nor hang over it)
					var d := Vector2(q.x - c.x, q.z - c.z)
					var b := d.dot(out)
					if b > -6.0 - q.w and b < proud + q.w and absf(d.dot(Vector2(-out.y, out.x))) < half + q.w:
						return true
	return false


## Nothing stands on a road, a stream or a stair.
func _open(x: float, z: float) -> bool:
	if W.districts.cleared(x, z):
		return false
	return not (MP.roads.cleared(x, z) or MP.trails.cleared(x, z)) if wall.get("wet", false) else not MP.bare(x, z)


## The wall's surface up the fall line from p: a point every few metres.
func _climb(p: Vector2) -> PackedVector3Array:
	var out := PackedVector3Array([Vector3(p.x, W.height_at(p.x, p.y), p.y)])
	var u0 := _lie(p).normalized()
	var dir := u0
	var slack := 0
	while slack < 3:
		var g := _lie(p)
		var s := g.length()
		if s < 0.75:
			break
		dir = (dir * 0.65 + g / s * 0.35).normalized()
		if dir.dot(u0) < 0.3:
			break
		p += dir * clampf(5.0 / s, 1.2, 5.0)
		var y: float = W.height_at(p.x, p.y)
		if y < out[out.size() - 1].y + 0.4:
			slack += 1
			continue
		out.append(Vector3(p.x, y, p.y))
	return out


static func _at(path: PackedVector3Array, y: float) -> Vector3:
	var a := 0
	var b := path.size() - 1
	while b - a > 1:
		var m := (a + b) / 2
		if path[m].y < y:
			a = m
		else:
			b = m
	var p := path[a].lerp(path[b], clampf((y - path[a].y) / maxf(path[b].y - path[a].y, 0.01), 0.0, 1.0))
	p.y = y
	return p


## Does the wall stand behind both its sides, and before neither? (Past a corner there would be nothing but a board in the
## air, in a gully half a pillar.)
func _backed(c: Vector3, out: Vector2, half: float, proud: float) -> bool:
	var side := Vector3(-out.y, 0.0, out.x) * half
	var reach := half * 0.4 + 4.0
	for e: Vector3 in [c + side, c - side]:
		var t := _wall_at(e, out, reach, maxf(6.0, proud))
		if t <= -reach or t > 0.75 * proud:
			return false
	return true


## Where the wall stands at c's height along out: metres before c, or behind it (< 0).
func _wall_at(c: Vector3, out: Vector2, reach: float, from := 6.0) -> float:
	var t := from
	while t > -reach:
		if W.height_at(c.x + out.x * t, c.z + out.y * t) >= c.y:
			return t
		t -= 2.5
	return -reach


func _pillar(p: Vector2, rng: RandomNumberGenerator, kind: int) -> void:
	var wide: float = lerpf(wall.wide.x, wall.wide.y, pow(rng.randf(), 1.3)) * [1.0, 0.66, 0.34][kind]
	for share: float in [1.0, 0.6, 0.36]:   # (on a corner of the wall only a narrow one has rock behind it)
		if not _raise(p, rng, kind, wide * share):
			return


## -> is it only too wide for its place?
func _raise(p: Vector2, rng: RandomNumberGenerator, kind: int, wide: float) -> bool:
	var y0: float = W.height_at(p.x, p.y)
	for f: Array in _falls:    # beside a fall the wall is cut small
		var t := clampf((y0 - f[1].y) / maxf(f[0].y - f[1].y, 1.0), 0.0, 1.0)
		var axis: Vector3 = (f[1] as Vector3).lerp(f[0], t)
		if absf(axis.y - y0) < 60.0:
			wide *= lerpf(0.34, 1.0, smoothstep(14.0, 80.0, Vector2(axis.x - p.x, axis.z - p.y).length()))
	var proud: float = wide * rng.randf_range(wall.proud.x, wall.proud.y) * [1.0, 0.7, 1.15][kind]
	if not _free(Vector3(p.x, y0 + 4.0, p.y), wide * 0.5, [0.98, 0.8, 0.62][kind]):
		return false
	var path := _climb(p)
	var crest := path[path.size() - 1].y
	if crest - y0 < float(wall.rise) * [1.0, 0.8, 0.5][kind]:
		return false
	var ahead := (path[0] - _at(path, minf(y0 + 30.0, crest))) * Vector3(1, 0, 1)
	var out := Vector2(ahead.x, ahead.z).normalized()
	if _in_the_way(path[0], out, wide * 0.5, proud * 1.1):
		return true
	var y1: float = y0 + (crest - y0) * lerpf(wall.tall.x, wall.tall.y, rng.randf())
	if kind == FLAKE:
		y1 = minf(crest - 12.0, y0 + wide * rng.randf_range(1.8, 4.2))
	elif kind == RIB:
		y1 = minf(crest - 6.0, y0 + wide * rng.randf_range(1.2, 3.0))
	# (it ends below the next one that stands in its way)
	var y := y0 + 8.0 * _fine
	while y < y1:
		var c := _at(path, y)
		var half := wide * (0.5 - 0.2 * (y - y0) / (crest - y0))
		var u := (_at(path, y + 8.0) - _at(path, y - 8.0)) * Vector3(1, 0, 1)
		u = u.normalized() * (half + 6.0) if u.length() > 0.1 else u
		if not _free(c, half, 0.5 if kind != FLAKE else 0.66) or _in_the_way(c, out, half, proud) or not _backed(c, out, half, proud) \
				or W.height_at(c.x + u.x, c.z + u.z) < y + 5.0 * _fine:   # (or where the mountain is a needle)
			y1 = y - 6.0 * _fine
			break
		y += 12.0 * _fine
	if y1 - y0 < maxf(wide * 0.8, 14.0 * _fine):
		return true
	if kind == FLAKE and not (_open(p.x, p.y) and _open(_at(path, y1).x, _at(path, y1).z)):
		return false
	if kind != FLAKE:
		for k: float in [-0.5, 0.0, 0.5]:
			var q: Vector2 = p + out * (proud + 3.0) + Vector2(-out.y, out.x) * wide * k
			if not _open(q.x, q.y) or not _open(p.x, p.y):
				return true
	# its plan: a prow, a slab or two steps, corners at uneven distances. x: share of the half width, y: of how proud it is
	var m := rng.randi_range(5, 6) if kind != RIB else 4
	var plan := PackedVector2Array()
	var apex := rng.randf_range(-0.45, 0.45)
	var form := rng.randi_range(0, 2)
	for k in m:
		var a := -1.0 + 2.0 * k / (m - 1) + (rng.randf_range(-0.5, 0.5) / m if k > 0 and k < m - 1 else 0.0)
		var b := 1.1 - 0.72 * pow(absf(a - apex), 1.15)
		if form == 1:
			b = minf(1.0, 0.42 + 2.6 * (1.0 - absf(a)))
		elif form == 2:
			b = (1.0 if a > apex else 0.55) * minf(1.0, 0.5 + 2.6 * (1.0 - absf(a)))
		plan.append(Vector2(a, b * rng.randf_range(0.9, 1.08)))
	# where it breaks: in the beds of the mountain, not every bed breaks every pillar
	var levels := PackedFloat32Array([y0])
	var lay := (p - (wall.at as Vector2)).dot(wall.dip)
	var bed := 0
	y = -40.0
	var beds := RandomNumberGenerator.new()
	beds.seed = int(wall.seed) * 7
	while y < y1:
		y += lerpf(wall.beds.x, wall.beds.y, beds.randf()) * [1.0, 1.0, 0.45][kind]
		bed += 1
		var at := y + lay
		if at > levels[levels.size() - 1] + 16.0 * _fine * [1.0, 1.0, 0.5][kind] and at < y1 - 14.0 * _fine * [1.0, 1.0, 0.5][kind] and rng.randf() < 0.72:
			levels.append(at)
	levels.append(y1)
	var n := levels.size() - 1
	# cracks: after which corner, how far along, how deep, from which level to which
	var cracks := {}
	if kind != RIB or rng.randf() < 0.4:
		for k in rng.randi_range(0, 2):
			var from := rng.randi_range(0, n - 1)
			cracks[rng.randi_range(0, m - 2)] = [rng.randf_range(0.3, 0.7), rng.randf_range(0.14, 0.3), from, from + rng.randi_range(1, 2), rng.randf_range(-0.16, 0.16), rng.randf_range(0.6, 2.4)]
	var stand := []             # at every level: where its corners stand
	for i in n + 1:
		var h := levels[i]
		var up := (h - y0) / (y1 - y0)
		var c := _at(path, h)
		var a := _at(path, maxf(h - 16.0, y0))
		var b := _at(path, minf(h + 16.0, crest))
		var o := Vector2(a.x - b.x, a.z - b.z)
		o = (o.normalized() * 0.55 + out * 0.45).normalized() if o.length() > 0.5 else out
		var d: float = proud * lerpf(1.08, 0.7, up)
		if kind == FLAKE:       # it comes out of the wall
			d *= smoothstep(-0.25, 0.45, up) if i > 0 else 0.0
		stand.append([c, o, d, wide * 0.5 * lerpf(1.0, 0.62 if kind != RIB else 0.5, up)])
	# its head draws back into the wall, on the mountains to a needle; on a low wall some end broad and flat, with a garden on them
	var flat: bool = float(wall.step) > 0.0 and rng.randf() < 0.28
	if not flat:
		stand[n][2] *= rng.randf_range(0.2, 0.55)
		stand[n][3] *= rng.randf_range(0.4, 0.8) if float(wall.step) > 0.0 else rng.randf_range(0.16, 0.5)
	var rings: Array = []
	var ledges: Array = []
	var shape := plan.duplicate()
	for i in n:
		var f: Array = stand[i]
		var g: Array = stand[i + 1]
		# a slab has come off round `from`, `span` wide: there the next one stands back and a ledge is left
		var from := rng.randf_range(-1.0, 1.0)
		var span := rng.randf_range(0.5, 1.3)
		var bite := rng.randf_range(0.15, 0.5)
		var next := PackedVector2Array()
		var hang := PackedFloat32Array()
		for k in m:
			var o := clampf(1.25 - absf(plan[k].x - from) / span, 0.0, 1.0)
			o = o * o * (3.0 - 2.0 * o)
			next.append(Vector2(clampf(plan[k].x + rng.randf_range(-0.09, 0.09), -1.0, 1.0), maxf(shape[k].y * (1.0 - bite * o) * rng.randf_range(0.94, 1.03), 0.22)))
			hang.append(maxf(o * rng.randf_range(0.75, 0.95), float(wall.step) * rng.randf_range(0.6, 1.0)))
		var last := i == n - 1
		var low := _ring(f, shape, cracks, i, 0.8 if i > 0 else 1.0, 0.0)
		if i == 0 and kind != FLAKE:   # its foot follows the ground
			for k in (low[0] as PackedVector3Array).size():
				var q: Vector3 = low[0][k]
				low[0][k] = Vector3(q.x, minf(q.y, W.height_at(q.x, q.z)) - 2.5, q.z)
		elif i > 0:
			_tip(low[0], stand[i], 0.0, 0.0)
		rings.append(low)
		var foot_next := _ring(g, next, cracks, i + 1, 1.0, 0.0)
		_tip(foot_next[0], g, 0.0, 0.0)
		var own := _ring([g[0], g[1], f[2], lerpf(f[3], g[3], 0.5)], shape, cracks, i, 1.0, 0.0)
		var run := Vector3(f[0].x - g[0].x, 0.0, f[0].z - g[0].z)
		# (its upper edge: between where it would stand going straight up, hang 1, and the next one's foot)
		var edge := _ring(g, next, cracks, i + 1, 1.0, 0.8)
		var ledge := 0.0
		var pts: PackedVector3Array = edge[0]
		var back: PackedVector3Array = foot_next[0]
		var at := _corners(m, cracks)
		var tall := levels[i + 1] - levels[i]
		var most := 2.6 + 0.045 * tall     # (a face leans with its wall: straight up it would end in a box with a wide lid)
		var worn := PackedFloat32Array()   # and its brink has slumped, here more, there less
		for k in m:
			worn.append(rng.randf_range(0.08, 0.7))
		for k in pts.size():
			var q: Vector3 = own[0][k] + run
			var h := _between(hang, at, k) if not last and k > 0 and k < pts.size() - 1 else 0.0
			var to := back[k].lerp(Vector3(q.x, back[k].y, q.z), h)
			var deep := Vector2(to.x - back[k].x, to.z - back[k].z).length()
			if deep > most:
				to = back[k].lerp(to, most / deep)
				deep = most
			if not last:
				to.y -= deep * _between(worn, at, k)
			pts[k] = to
			ledge = maxf(ledge, deep)
		if tall > wide * 0.7:   # a tall face is broken once more, and bulges a little there
			var t := rng.randf_range(0.34, 0.66)
			var mid: Array = [PackedVector3Array(), low[1], 0.0, true]
			var bulge: float = rng.randf_range(-0.05, 0.12) * proud
			var bend := PackedFloat32Array()     # (a crack is no plumb line)
			bend.resize(pts.size())
			for k: int in cracks:
				var by := rng.randf_range(-0.06, 0.06) * wide
				for j in 3:
					bend[at[k] + 1 + j] = by
			for k in pts.size():
				var q := (low[0][k] as Vector3).lerp(pts[k], t)
				var o: Vector2 = f[1]
				var by: float = bulge * rng.randf_range(0.4, 1.4) if k > 0 and k < pts.size() - 1 else 0.0
				q += Vector3(-o.y, 0.0, o.x) * bend[k]
				mid[0].append(q + Vector3(o.x * by, rng.randf_range(-0.07, 0.07) * tall if k > 0 and k < pts.size() - 1 else 0.0, o.y * by))
			rings.append(mid)
		if last:                # its head is chiselled off: it falls away to the front or to one side
			var fall := rng.randf_range(0.05, 0.4) if flat else rng.randf_range(0.6, 1.8)
			_tip(pts, g, fall, (rng.randf_range(0.0, 0.36) if flat else rng.randf_range(0.4, 1.2)) * (-1.0 if rng.randf() < 0.5 else 1.0))
			for k in range(1, pts.size() - 1):   # (no head is a table: every corner of it has worn down its own way)
				pts[k].y -= wide * 0.22 * pow(rng.randf(), 2.0)
			if not flat and rng.randf() < 0.6:   # and one shoulder stands lower than the other
				var o: Vector2 = g[1]
				var from_here := rng.randf_range(-0.5, 0.5) * float(g[3])
				var way := -1.0 if rng.randf() < 0.5 else 1.0
				var drop := wide * rng.randf_range(0.2, 0.75)
				for k in range(1, pts.size() - 1):
					if way * (Vector2(pts[k].x - g[0].x, pts[k].z - g[0].z).dot(Vector2(-o.y, o.x)) - from_here) > 0.0:
						pts[k].y -= drop
			edge[0] = pts
			rings.append(edge)
			var c := (g[0] as Vector3) + Vector3(0, 0.3 * float(g[2]) + 1.0, 0)
			rings.append(_ring([_at(path, minf(c.y, crest)), g[1], 0.0, float(g[3]) * 0.86], next, cracks, 99, 0.7, 0.7))
			if flat:
				ledges.append([pts, g[1], float(g[2]), pts])
		else:
			var lip := clampf(tall * 0.03, 0.6 * _fine, 1.5)     # the worn upper edge
			var under := edge.duplicate()
			under[0] = pts.duplicate()
			under[2] = 0.3
			under[3] = true
			for k in pts.size():
				var d := Vector2(pts[k].x - back[k].x, pts[k].z - back[k].z)
				var w := minf(lip, d.length() * 0.5)
				under[0][k] -= Vector3(0, w * 1.2, 0)
				if w > 0.01:
					d = d.normalized() * w
					pts[k] -= Vector3(d.x, 0, d.y)
			edge[0] = pts
			rings.append(under)
			rings.append(edge)
			if ledge > 2.4:
				ledges.append([pts, g[1], ledge, back])
		shape = next
	var grp := _group(p)
	_skin(grp.near, rings, grp)
	if kind != RIB:
		_skin(grp.far, _afar(rings, _corners(m, cracks)), {})
	pillars += 1
	y = y0
	while y <= y1:
		var c := _at(path, y)
		var k := Vector2i(floori(c.x / 48.0), floori(c.z / 48.0))
		if not _axis.has(k):
			_axis[k] = []
		_axis[k].append(Vector4(c.x, y, c.z, wide * 0.5 * lerpf(1.0, 0.62, (y - y0) / (y1 - y0))))
		y += 10.0 * _fine
	_mark(path, y0, y1, out, wide, proud)
	if kind != RIB:
		_grow(ledges, rng)
	if kind != FLAKE and rng.randf() < 0.5:   # what has come down lies before it, the largest from the largest walls
		var big := clampf(wide / 26.0, 0.8, 2.2)
		for i in rng.randi_range(1, 4):
			var q: Vector2 = p + out * (proud + rng.randf_range(2.0, 14.0) * big) + Vector2(-out.y, out.x) * wide * rng.randf_range(-0.6, 0.6)
			var size := (rng.randf_range(0.9, 1.9) + 3.0 * pow(rng.randf(), 3.0)) * big
			var at := Vector3(q.x, W.height_at(q.x, q.y), q.y)
			if _open(q.x, q.y) and _lie(q).length() < 1.0 and not _in_the_way(at, out, size, size):
				blocks.append([at, size])
	return false


## The ground under it, as far up as anything grows.
func _mark(path: PackedVector3Array, y0: float, y1: float, out: Vector2, wide: float, proud: float) -> void:
	var y := y0
	while y <= minf(y1, 190.0):
		var up := (y - y0) / (y1 - y0)
		var c := _at(path, y)
		var half := wide * 0.5 * lerpf(1.0, 0.62, up)
		var s := -half
		while s <= half:
			var t := -3.0
			while t <= proud * lerpf(1.08, 0.7, up) + 0.5:
				_cover(Vector2(c.x - out.y * s + out.x * t, c.z + out.x * s + out.y * t))
				t += 3.0
			s += 3.0
		y += 5.0


## What the wall has shed in a gully: half a cone against its foot, 28 to 34 degrees steep, flatter towards its toe.
func _fan(p: Vector2, rng: RandomNumberGenerator) -> void:
	var h := rng.randf_range(8.0, 22.0) if float(wall.step) == 0.0 else rng.randf_range(4.0, 10.0)
	var path := _climb(p)
	if path[path.size() - 1].y < path[0].y + 2.2 * h:
		return
	var apex := _at(path, path[0].y + h)
	var u := (path[0] - apex) * Vector3(1, 0, 1)
	var out := Vector2(u.x, u.z).normalized()
	var reach := h * rng.randf_range(1.5, 1.85)
	for q: Vector3 in _fans:
		if Vector2(q.x - apex.x, q.z - apex.z).length() < 0.9 * (reach + q.y):
			return
	if not _free(Vector3(p.x, path[0].y + 4.0, p.y), reach * 0.3, 0.7) or _in_the_way(path[0], out, reach, reach):
		return
	const SPOKES := 11
	const STEPS := [[0.0, 0.0], [0.3, 0.38], [0.62, 0.72], [1.0, 1.0]]     # share of its reach, of its height
	var rings: Array = []
	for s: Array in STEPS:
		rings.append(PackedVector3Array())
	for k in SPOKES:
		var way := out.rotated(lerpf(-1.75, 1.75, k / (SPOKES - 1.0)))
		var far := reach * rng.randf_range(0.86, 1.12)
		var toe := Vector2(apex.x, apex.z) + way * far
		var y: float = W.height_at(toe.x, toe.y)
		if way.dot(out) > 0.2 and (y < 1.6 or not _open(toe.x, toe.y) or not _open(lerpf(apex.x, toe.x, 0.6), lerpf(apex.z, toe.y, 0.6))):
			return
		for i in STEPS.size():
			var q := Vector2(apex.x, apex.z) + way * far * float(STEPS[i][0])
			rings[i].append(Vector3(q.x, lerpf(apex.y, minf(y, apex.y), float(STEPS[i][1])) - (0.6 if i == 3 else rng.randf_range(-0.05, 0.05) * h * signf(i)), q.y))
	_fans.append(Vector3(apex.x, reach, apex.z))
	var grp := _group(p)
	for lod in 2:
		var acc: Array = grp.near if lod == 0 else grp.far
		var o: int = acc[0].size()
		for i in STEPS.size():
			for k in SPOKES:
				var along: Vector3 = rings[i][mini(k + 1, SPOKES - 1)] - rings[i][maxi(k - 1, 0)]
				var down: Vector3 = rings[mini(i + 1, 3)][k] - rings[maxi(i - 1, 0)][k]
				var n := along.cross(down) if i > 0 else Vector3(out.x, 1.2, out.y)
				acc[0].append(rings[i][k])
				acc[1].append((n if n.y > 0.0 else -n).normalized())
				acc[3].append(Color(1, 1, 1, 1))
				if i > 0 and k > 0:
					var a := o + (i - 1) * SPOKES + k - 1
					var side: Vector3 = (rings[i][k - 1] - rings[i - 1][k]).cross(rings[i][k] - rings[i - 1][k])
					for t: int in ([0, 1, SPOKES, 1, SPOKES + 1, SPOKES] if side.y > 0.0 else [0, SPOKES, 1, 1, SPOKES, SPOKES + 1]):
						acc[2].append(a + t)
						if lod == 0:
							grp.faces.append(acc[0][a + t])
	# nothing the plan has set stands under it; a few pines and what rolled furthest do
	var s := -reach
	while s <= reach:
		var t := 0.0
		while t <= reach:
			var d := Vector2(s, t).length() / reach
			var q := Vector2(apex.x - out.y * s + out.x * t, apex.z + out.x * s + out.y * t)
			if d < 0.95 and lerpf(apex.y, path[0].y, d) - W.height_at(q.x, q.y) > 0.8:
				_cover(q)
			t += 3.0
		s += 3.0
	for i in rng.randi_range(1, 4):
		var way := out.rotated(rng.randf_range(-1.2, 1.2))
		var q := Vector2(apex.x, apex.z) + way * reach * rng.randf_range(0.8, 1.25)
		if _open(q.x, q.y) and _lie(q).length() < 1.0:
			blocks.append([Vector3(q.x, W.height_at(q.x, q.y), q.y), h * (0.06 + 0.24 * pow(rng.randf(), 2.0))])


func _cover(q: Vector2) -> void:
	cells.append(int((q.y + 2560.0) / CELL) * int(5120.0 / CELL) + int((q.x + 2560.0) / CELL))


func _group(p: Vector2) -> Dictionary:
	var key := Vector2i(floori(p.x / GROUP), floori(p.y / GROUP))
	if not groups.has(key):
		groups[key] = {"near": [PackedVector3Array(), PackedVector3Array(), PackedInt32Array(), PackedColorArray()],
			"far": [PackedVector3Array(), PackedVector3Array(), PackedInt32Array(), PackedColorArray()], "faces": PackedVector3Array()}
	return groups[key]


## A break follows the dip of the beds; fall, side: a chiselled head falls to the front, and to one side.
func _tip(pts: PackedVector3Array, f: Array, fall: float, side: float) -> void:
	var c: Vector3 = f[0]
	var o: Vector2 = f[1]
	for k in pts.size():
		var d := Vector2(pts[k].x - c.x, pts[k].z - c.z)
		pts[k].y += d.dot(wall.dip) * 1.3 - maxf(d.dot(o), 0.0) * fall + d.dot(Vector2(-o.y, o.x)) * side


## One ring round the pillar's front: [points, painted shade, weathered, only near by]. at: [on the wall, out, proud, half width]
func _ring(at: Array, shape: PackedVector2Array, cracks: Dictionary, level: int, shade: float, worn: float) -> Array:
	var c: Vector3 = at[0]
	var out: Vector2 = at[1]
	var proud: float = at[2]
	var half: float = at[3]
	var side := Vector2(-out.y, out.x)
	var pts := PackedVector3Array()
	var tone := PackedFloat32Array()
	for k in range(-1, shape.size() + 1):
		if k < 0 or k == shape.size():
			var way := -1.0 if k < 0 else 1.0
			var e := c + Vector3(side.x, 0, side.y) * half * 1.03 * way
			var o := minf(_wall_at(e, out, half * 0.7 + 8.0), 0.0) - BACK
			e += Vector3(out.x * o, 0, out.y * o)
			# (its flank is broken once, at every level elsewhere: else it is a board seen from the side)
			var front: Vector2 = shape[0 if k < 0 else shape.size() - 1]
			var far := proud * front.y if proud > 0.0 else -BACK
			var knee := e.lerp(c + Vector3(side.x * half * front.x + out.x * far, 0.0, side.y * half * front.x + out.y * far), 0.5 + 0.22 * sin(level * 7.1 + c.z))
			knee += Vector3(side.x, 0, side.y) * way * half * (0.01 + 0.11 * absf(sin(level * 12.9 + c.x)))
			for at_wall: bool in [k < 0, k >= 0]:
				pts.append(e if at_wall else knee)
				tone.append(0.2 if at_wall else 0.75 * shade)
			continue
		var q := shape[k]
		var o := proud * q.y
		if proud <= 0.0:   # (where it begins or ends it is inside the wall, whichever way the wall turns)
			o = minf(_wall_at(c + Vector3(side.x, 0.0, side.y) * half * q.x, out, half * 0.7 + 8.0), 0.0) - BACK
		pts.append(c + Vector3(side.x * half * q.x + out.x * o, 0.0, side.y * half * q.x + out.y * o))
		tone.append(shade)
		if cracks.has(k):
			var cr: Array = cracks[k]
			var open := level >= int(cr[2]) and level < int(cr[3]) and proud > 0.0
			var w := minf(0.05, 1.0 / half) * float(cr[5]) * (1.5 if level == int(cr[2]) else 0.6)    # (wide where it begins)
			for j in 3:
				var v := q.lerp(shape[k + 1], clampf(float(cr[0]) + float(cr[4]) * (level - int(cr[2])), 0.1, 0.9) + (j - 1) * w)
				o = proud * v.y - (float(cr[1]) * proud if j == 1 and open else 0.0) if proud > 0.0 else o
				pts.append(c + Vector3(side.x * half * v.x + out.x * o, 0.0, side.y * half * v.x + out.y * o))
				tone.append(0.0 if j == 1 and open else shade)
	return [pts, tone, worn, false]


## Where the plan's own corners are in a ring that has cracks in it.
static func _corners(m: int, cracks: Dictionary) -> PackedInt32Array:
	var out := PackedInt32Array()
	var at := 2          # (after its end in the wall and the knee of its flank)
	for k in m:
		out.append(at)
		at += 4 if cracks.has(k) else 1
	return out


static func _between(hang: PackedFloat32Array, at: PackedInt32Array, k: int) -> float:
	for i in at.size():
		if k == at[i]:
			return hang[i]
		if k < at[i]:
			return hang[0] if i == 0 else lerpf(hang[i - 1], hang[i], 0.5)
	return hang[hang.size() - 1]


## From afar: no cracks, no worn edges.
static func _afar(rings: Array, corners: PackedInt32Array) -> Array:
	var out := []
	for r: Array in rings:
		if r[3]:
			continue
		var last: int = r[0].size() - 1
		var pts := PackedVector3Array([r[0][0]])
		var tone := PackedFloat32Array([r[1][0]])
		for k in corners:
			pts.append(r[0][k])
			tone.append(r[1][k])
		pts.append(r[0][last])
		tone.append(r[1][last])
		out.append([pts, tone, r[2], false])
	return out


## Flat faces between the rings, each with edges of its own; a bent one breaks along the diagonal that stands out.
func _skin(acc: Array, rings: Array, grp: Dictionary) -> void:
	var v: PackedVector3Array = acc[0]
	var n: PackedVector3Array = acc[1]
	var idx: PackedInt32Array = acc[2]
	var cl: PackedColorArray = acc[3]
	var fc: PackedVector3Array = grp.get("faces", PackedVector3Array())
	for b in rings.size() - 1:
		var lo: PackedVector3Array = rings[b][0]
		var hi: PackedVector3Array = rings[b + 1][0]
		for a in lo.size() - 1:
			var q := PackedVector3Array([lo[a], lo[a + 1], hi[a], hi[a + 1]])
			var c := PackedColorArray([Color(1.0, 1.0 - rings[b][2], STONE, rings[b][1][a]), Color(1.0, 1.0 - rings[b][2], STONE, rings[b][1][a + 1]),
				Color(1.0, 1.0 - rings[b + 1][2], STONE, rings[b + 1][1][a]), Color(1.0, 1.0 - rings[b + 1][2], STONE, rings[b + 1][1][a + 1])])
			var n0 := (q[2] - q[0]).cross(q[1] - q[0])
			var t := PackedInt32Array([0, 1, 2, 1, 3, 2]) if (q[3] - q[0]).dot(n0) <= 0.0 else PackedInt32Array([0, 1, 3, 0, 3, 2])
			var na := (q[t[2]] - q[t[0]]).cross(q[t[1]] - q[t[0]])
			var nb := (q[t[5]] - q[t[3]]).cross(q[t[4]] - q[t[3]])
			var a0 := na.length()
			var b0 := nb.length()
			if a0 + b0 < 1e-2:
				continue
			var flat := na.dot(nb) > 0.955 * a0 * b0
			if (na + nb).y > 0.6 * (a0 + b0):   # a ledge: stone along its brink, turf behind it; a narrow one is stone
				c[0].b = BARE
				c[1].b = BARE
				if Vector2(hi[a].x - lo[a].x, hi[a].z - lo[a].z).length() < 3.0:
					c[2].b = BARE
					c[3].b = BARE
			var o := v.size()
			for k in 6:
				var tri := na if k < 3 else nb
				if not grp.is_empty():
					fc.append(q[t[k]])
				if flat:
					if k < 4:
						v.append(q[k])
						n.append((na + nb).normalized())
						cl.append(c[k])
					idx.append(o + t[k])
				else:
					v.append(q[t[k]])
					n.append(tri.normalized() if tri.length_squared() > 1e-9 else Vector3.UP)
					cl.append(c[t[k]])
					idx.append(o + k)


## Trees on the ledges, leaning out to the light: a few together here, none there.
func _grow(ledges: Array, rng: RandomNumberGenerator) -> void:
	for l: Array in ledges:
		var pts: PackedVector3Array = l[0]
		var out: Vector2 = l[1]
		var y := pts[pts.size() / 2].y
		if y < 4.0 or rng.randf() < 0.7 + 0.31 * smoothstep(190.0, 330.0, y):
			continue
		var at := rng.randi_range(1, pts.size() - 3)
		for i in rng.randi_range(1, 4):
			var k := clampi(at + rng.randi_range(-1, 1), 1, pts.size() - 3)
			var t := rng.randf()
			var q := pts[k].lerp(pts[k + 1], t)
			var rest: Vector3 = (l[3][k] as Vector3).lerp(l[3][k + 1], t) - q      # from the brink in to the wall
			var deep := Vector2(rest.x, rest.z).length()
			var back := rng.randf_range(0.8, maxf(1.0, minf(l[2] * 0.6, 6.0)))
			q += rest * minf(back / deep, 0.6) if deep > 0.5 else Vector3(-out.x, 0.0, -out.y) * back
			trees.append([rng.randf() < 0.03, q - Vector3(0, 0.3, 0), rng.randf_range(0.6, 1.4), out])
