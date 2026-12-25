extends RefCounted
## Lays the pieces of house_kit.gd on the houses and joins them into a few still meshes, so that a square of the town is
## one draw with its own cull box and range and no two houses need share a piece. The layers: the roofs; what people keep
## outside (balconies, washing, signs, things by the walls); the trim round the windows; the fine parts of all three,
## leaves and slats, which only show near by; the shadow of the first two, in a tenth of their triangles; and the roofs from
## over the way (Crest: their large faces, which take over ACROSS metres off).
## A square is there only while the camera is within its range and AHEAD: what one sees to 24 m need not fill the memory
## for a whole town.
## Where the pieces go: data/city_parts.json and data/village_parts.json (tools/world/city_parts.py and village_parts.py,
## tested there by rays against the bake) and, for the City's windows, the recipes of facades.gd. A worker thread sorts them
## into squares and builds the arrays, the nearest first; prepare() hangs up a few meshes a frame.
## See docs/systems/districts.md "City fronts".
const DATA := ["res://data/city_parts.json", "res://data/village_parts.json"]
const Kit := preload("res://systems/world/house_kit.gd")
const SQUARES := [4, 8, 10, 10, 4, 4]  # to a side of a chunk, by layer
const NAMES := ["Roofline", "Lived", "Trim", "Fine", "Shade", "Crest"]
const BITE := 20000                 # triangles hung up in one frame, and about as many built in one task
const AHEAD := 56.0                 # metres beyond its range at which a square is built; twice as far off it goes again
const STEP := 4.0                   # metres the camera moves before the squares of a chunk are looked at again
const ROW := 7                      # x, y, z, yaw, measure, roof pigment 0xRRGGBB, seed 0 .. 255
const DRY := 1 << 17                # left out of the water's mirror
enum {ROOF, LIFE, TRIM, FINE, SHADE, CREST}
const PART := [0, 0, 0, 1, 2, 3]    # which part of a piece (house_kit.gd take()) a layer shows
## Piece in the data -> [layer, variants, step the measure is rounded to]
const PIECES := {
	"stack": [ROOF, 3, 0.35], "dormer": [ROOF, 12, 0.1], "finial": [ROOF, 6, 0.0], "vane": [ROOF, 4, 0.0], "mast": [ROOF, 4, 0.0],
	"arbour": [ROOF, 3, 0.0], "loft": [ROOF, 4, 0.0], "scope": [ROOF, 1, 0.0], "turret": [ROOF, 4, 0.0], "stair": [ROOF, 8, 0.25], "pipe": [ROOF, 3, 0.05],
	"bal_garden": [LIFE, 5, 0.0], "bal_linen": [LIFE, 3, 0.0], "bal_parlour": [LIFE, 3, 0.0], "bal_herbs": [LIFE, 3, 0.0],
	"bal_witch": [LIFE, 3, 0.0], "awning": [LIFE, 4, 0.0], "wash": [LIFE, 3, 0.5], "flags": [LIFE, 3, 0.5], "sign": [LIFE, 16, 0.0], "board": [LIFE, 16, 0.0],
	"crates": [LIFE, 6, 0.0], "barrels": [LIFE, 4, 0.0], "tubs": [LIFE, 5, 0.0], "posters": [LIFE, 9, 0.0],
	"buttress": [LIFE, 3, 0.0],
	"logs": [LIFE, 4, 0.0], "bench": [LIFE, 6, 0.0], "bed": [LIFE, 5, 0.0], "creeper": [LIFE, 4, 0.5], "footing": [LIFE, 3, 0.25], "torch": [LIFE, 1, 0.0],
	"pennon": [ROOF, 2, 0.5], "crown_gate": [ROOF, 2, 0.0], "front": [ROOF, 2, 0.0], "inn": [ROOF, 2, 0.0], "cradle": [LIFE, 1, 0.0], "border": [LIFE, 2, 0.0]}
## What stops her, in the street and on the roofs: size and middle; the height of a chimney grows with its measure.
const SOLID := {"crates": [Vector3(1.30, 0.86, 0.56), Vector3(0.02, 0.43, 0.36)], "barrels": [Vector3(1.10, 0.84, 0.60), Vector3(0.0, 0.42, 0.37)],
	"tubs": [Vector3(1.24, 0.60, 0.56), Vector3(-0.02, 0.30, 0.34)], "logs": [Vector3(1.94, 1.50, 0.62), Vector3(0, 0.75, 0.31)],
	"bench": [Vector3(1.55, 0.46, 0.38), Vector3(0, 0.23, 0.36)], "stack": [Vector3(0.96, 1.9, 0.64), Vector3(0, 0.5, 0)],
	"dormer": [Vector3(1.40, 1.9, 0.9), Vector3(0, 0.55, -0.16)], "loft": [Vector3(1.60, 2.3, 1.60), Vector3(0, 1.15, 0)],
	"turret": [Vector3(1.75, 4.4, 1.75), Vector3(0, 1.0, 0.18)], "buttress": [Vector3(0.70, 3.4, 0.52), Vector3(0, 1.7, 0.26)]}
const TOWER := 1.22                  # radius of a stair tower: a round pillar, 3 m higher than its measure
## Balcony sets that fill the floor: nobody else stands or lands there.
const FULL := ["bal_linen", "bal_parlour", "bal_herbs", "bal_witch"]
## Metres at which each layer goes, by tier; the Crest begins where the Roofline ends. 0: not built.
const REACH := {"phone": [40.0, 0.0, 0.0, 0.0, 0.0, 180.0], "low": [40.0, 26.0, 0.0, 0.0, 0.0, 180.0],
	"med": [50.0, 60.0, 32.0, 18.0, 80.0, 240.0], "high": [64.0, 74.0, 40.0, 24.0, 130.0, 300.0], "ultra": [110.0, 150.0, 80.0, 46.0, 180.0, 600.0]}

var towers: Dictionary = {}         # house of data/city_houses.json -> where a stair tower stands along its back
var piers: Dictionary = {}          # house -> its faces with a buttress at either end
var _rows: Dictionary = {}
var _hash: Dictionary = {}
var _cache: Dictionary = {}         # piece, variant, measure -> its parts and their boxes; the worker's own
var _lots: Array[Dictionary] = []   # what hangs under one node: its pieces, the squares they lie in, where the camera was last
var _made: Array[Array] = []        # meshes on their way from the worker: [lot, square, arrays, lamps, their sizes]
var _task := -1
var _turn := 0
var _reach: Array = []
var _slab: Array = []
var _full: Dictionary = {}          # the middles of the FULL balconies by the metre


## A square of one layer: its pieces (numbers in the lot's put), their box in the world, its mesh while it is up.
class Square:
	var layer := 0
	var put := PackedInt32Array()
	var tris := 0
	var lo := Vector3.INF
	var hi := -Vector3.INF
	var node: MeshInstance3D

	func hold(box: AABB) -> void:
		lo = lo.min(box.position)
		hi = hi.max(box.end)


## Arrays that grow piece by piece.
class Heap:
	var p := PackedVector3Array()
	var n := PackedVector3Array()
	var c := PackedColorArray()
	var uv := PackedVector2Array()
	var tri := PackedInt32Array()
	var lamps := PackedVector3Array()
	var sizes := PackedFloat32Array()

	func add(part: Array, at: Transform3D, roof: Color, seed: float) -> void:
		var base := p.size()
		p.append_array(at * (part[0] as PackedVector3Array))
		n.append_array(Transform3D(at.basis, Vector3.ZERO) * (part[1] as PackedVector3Array))
		c.append_array(part[2])
		uv.append_array(part[3])
		_join(part[4], base)
		for i: int in part[5]:                          # tiles: the house's own, painted from its own eave up
			c[base + i] = roof
			uv[base + i] += Vector2(0.0, at.origin.y)
		for i: int in part[6]:                          # every pane its own evening
			uv[base + i] = Vector2(uv[base + i].x, seed)

	func _join(t: PackedInt32Array, base: int) -> void:
		var k := tri.size()
		tri.resize(k + t.size())
		for i in t:
			tri[k] = i + base
			k += 1

	## A plain slab in one pigment (linear).
	func slab(box: Array, at: Transform3D, pigment: Color) -> void:
		var base := p.size()
		p.append_array(at * (box[0] as PackedVector3Array))
		n.append_array(Transform3D(at.basis, Vector3.ZERO) * (box[1] as PackedVector3Array))
		var fill := PackedColorArray()
		fill.resize(box[0].size())
		fill.fill(pigment)
		c.append_array(fill)
		uv.append_array(box[3])
		_join(box[4], base)

	func arrays() -> Array:
		var a := []
		a.resize(Mesh.ARRAY_MAX)
		a[Mesh.ARRAY_VERTEX] = p
		a[Mesh.ARRAY_NORMAL] = n
		a[Mesh.ARRAY_COLOR] = c
		a[Mesh.ARRAY_TEX_UV] = uv
		a[Mesh.ARRAY_INDEX] = tri
		return a


func _init() -> void:
	for path in DATA:
		var doc = JSON.parse_string(FileAccess.get_file_as_string(path)) if FileAccess.file_exists(path) else null
		if doc is Dictionary:
			_rows.merge(doc.parts)
			_hash.merge(doc.chunks)
			towers.merge(doc.get("towers", {}))
			piers.merge(doc.get("piers", {}))


## Hang what belongs to a chunk under its node. fittings: rows of TRIM_ROW numbers from facades.gd.
func attach(local: Node3D, chunk: Dictionary, fittings: Array, material: Material) -> void:
	var key := str(chunk.get("key", ""))
	hang(local, _rows.get(key, {}) if _hash.get(key) == chunk.get("hash") else {}, fittings, Vector3(chunk.centre[0], 0.0, chunk.centre[1]), material)


## The same for pieces from elsewhere: rows by piece like those of the data, round an origin the node stands at.
func hang(local: Node3D, rows: Dictionary, fittings: Array, origin: Vector3, material: Material) -> void:
	if material == null or rows.is_empty() and fittings.is_empty():
		return
	if _reach.is_empty():
		_reach = REACH.get("phone" if G.quality.get("compact_world", false) else str(G.quality.get("name")), REACH.high)
	_solids(local, rows, origin)
	_lots.append({"local": local, "rows": rows, "fit": fittings, "origin": origin, "material": material, "put": [], "squares": [], "eye": Vector3.INF, "sorted": false})


## Whether somebody's furniture takes the floor round a point of a balcony.
func lived_in(at: Vector3) -> bool:
	if _full.is_empty():
		for key: String in _rows:
			for piece: String in FULL:
				var v: Array = _rows[key].get(piece, [])
				for k in range(0, v.size(), ROW):
					var p := Vector3(v[k], v[k + 1], v[k + 2]) + Basis(Vector3.UP, v[k + 3]).z * 0.8
					_full[Vector3i(p.round())] = p
	var c := Vector3i(at.round())
	for x in [-1, 0, 1]:
		for y in [-1, 0, 1]:
			for z in [-1, 0, 1]:
				if _full.get(c + Vector3i(x, y, z), Vector3.INF).distance_squared_to(at) < 0.4:
					return true
	return false


## Each frame: hang up what is built, then the next squares the camera has come near to. all: everything within reach of
## `at` (or of the camera) now.
func prepare(all := false, at := Vector3.INF) -> void:
	if _task >= 0:
		if not all and not WorkerThreadPool.is_task_completed(_task):
			return
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1
	var left := BITE
	while not _made.is_empty() and (all or left > 0):
		left -= _hang(_made.pop_front())
	if _lots.is_empty() or not _made.is_empty():
		return
	for i in range(_lots.size() - 1, -1, -1):
		if not is_instance_valid(_lots[i].local):
			_lots.remove_at(i)
	var eye := at
	if not at.is_finite():
		if not G.camera:
			return
		eye = G.camera.global_position
	for k in _lots.size():
		_turn = (_turn + 1) % _lots.size()
		var lot := _lots[_turn]
		if not lot.sorted:
			lot.sorted = true
			if not all:
				_task = WorkerThreadPool.add_task(_sort.bind(lot), false, "house parts")
				return
			_sort(lot)
		if eye.distance_squared_to(lot.eye) < STEP * STEP:
			continue
		var due := _due(lot, eye)
		lot.eye = eye if all or due.is_empty() else Vector3.INF
		if all:
			_build(lot, due)
			while not _made.is_empty():
				_hang(_made.pop_front())
			continue
		if not due.is_empty():
			var some: Array[Square] = []
			for q in due:
				some.append(q)
				left -= q.tris
				if left <= 0:
					break
			_task = WorkerThreadPool.add_task(_build.bind(lot, some), false, "house parts")
		return                                      # one lot a frame


## The squares of a lot that are not up and should be, the nearest first. Those left far behind go.
func _due(lot: Dictionary, eye: Vector3) -> Array[Square]:
	var out: Array[Square] = []
	var way := {}
	for q: Square in lot.squares:
		var d: float = eye.distance_to(eye.clamp(q.lo, q.hi)) - _reach[q.layer]
		if q.node == null:
			if d < AHEAD:
				way[q] = d
				out.append(q)
		elif d > 2.0 * AHEAD:
			q.node.queue_free()
			q.node = null
	if out.size() > 1:
		out.sort_custom(func(a: Square, b: Square): return way[a] < way[b])
	return out


## How many chunks still wait for squares within the camera's reach.
func pending() -> int:
	if _task >= 0:
		return 1
	var n := _made.size()
	if G.camera:
		for lot in _lots:
			n += int(not lot.sorted or not (lot.eye as Vector3).is_finite())
	return n


## Hang up one square; gives its triangles.
func _hang(made: Array) -> int:
	var lot: Dictionary = made[0]
	var q: Square = made[1]
	if not is_instance_valid(lot.local):
		return 0
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, made[2])
	if not made[3].is_empty():
		mesh.set_meta("lamps", made[3])        # systems/world/lamps.gd casts their light
		mesh.set_meta("lamp_sizes", made[4])
	var node := MeshInstance3D.new()
	node.name = "%s_%d" % [NAMES[q.layer], (lot.squares as Array).find(q)]
	node.mesh = mesh
	node.custom_aabb = AABB(q.lo - lot.origin, q.hi - q.lo)
	node.material_override = lot.material
	node.extra_cull_margin = 0.4
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY if q.layer == SHADE else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var half := 0.5 * q.lo.distance_to(q.hi)
	node.visibility_range_end = _reach[q.layer] + half
	node.visibility_range_end_margin = 10.0
	if q.layer == CREST:
		node.visibility_range_begin = _reach[ROOF] + half
		node.visibility_range_begin_margin = 10.0
	node.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
	if q.layer == SHADE:
		node.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	if not q.layer in [ROOF, CREST]:
		node.layers = DRY
	(lot.local as Node3D).add_child(node)
	q.node = node
	return maxi(1500, q.tris)


## On the worker: which pieces lie in which square of each layer.
func _sort(lot: Dictionary) -> void:
	var kit := Kit.new()
	var by := {}
	for piece: String in lot.rows:
		if not PIECES.has(piece):
			continue
		var spec: Array = PIECES[piece]
		if _reach[spec[0]] == 0.0:
			continue
		var v = lot.rows[piece]                         # numbers from a file or packed ones
		for k in range(0, v.size(), ROW):
			var m := snappedf(v[k + 4], spec[2]) if float(spec[2]) > 0.0 else 0.0
			var pig := int(v[k + 5])
			_put(lot, by, spec[0], _piece(kit, piece, int(v[k + 6]) % int(spec[1]), m),
				Transform3D(Basis(Vector3.UP, v[k + 3]), Vector3(v[k], v[k + 1], v[k + 2]) - (lot.origin as Vector3)),
				Color8(pig >> 16, pig >> 8 & 255, pig & 255).srgb_to_linear() * 0.9, v[k + 6] * 0.031)
	if _reach[TRIM] > 0.0:
		if _slab.is_empty():
			_slab = _open_box(kit)
		var pipes = lot.rows.get("pipe", [])
		for f: Array in lot.fit:                        # [transform, pigment] a slab, [transform, null, variant] a flower box
			var at: Transform3D = f[0]
			if f[1] == null:
				if not _behind_pipe(at, pipes, lot.origin):
					_put(lot, by, TRIM, _piece(kit, "box", f[2], 0.0), at)
			else:
				var q := _square(by, TRIM, at.origin)
				q.put.append(lot.put.size())
				q.tris += _slab[4].size() / 3
				q.hold(Transform3D(at.basis, at.origin + lot.origin) * AABB(Vector3(-0.5, -0.5, 0.0), Vector3.ONE))
				lot.put.append(f)
	for id: Vector2i in by:                             # a roof and its crest change places at one distance
		if id.x == CREST and by.has(Vector2i(ROOF, id.y)):
			var near: Square = by[Vector2i(ROOF, id.y)]
			near.hold(AABB(by[id].lo, by[id].hi - by[id].lo))
			by[id].hold(AABB(near.lo, near.hi - near.lo))
	lot.squares = by.values()
	lot.erase("fit")


## One piece of the kit: its parts (house_kit.gd take()) and the box round each.
func _piece(kit: Kit, piece: String, which: int, m: float) -> Array:
	var id := "%s %d %.2f" % [piece, which, m]
	if not _cache.has(id):
		var made: Array = kit.make(piece, which, m)
		var boxes := []
		for part: Array in made.slice(0, 4):
			var box := AABB()
			if not part[0].is_empty():
				box.position = part[0][0]
				for p: Vector3 in part[0]:
					box = box.expand(p)
			boxes.append(box)
		made.append(boxes)
		_cache[id] = made
	return _cache[id]


## Note a piece in its square of every layer it has a part in.
func _put(lot: Dictionary, by: Dictionary, layer: int, piece: Array, at: Transform3D, roof := Color.WHITE, seed := 0.0) -> void:
	for part in [[layer, 0], [FINE, 1], [SHADE, 2], [CREST, 3]]:
		var to: int = part[0]
		if _reach[to] == 0.0 or piece[part[1]][0].is_empty() or to == SHADE and layer == TRIM or to == CREST and layer != ROOF:
			continue
		var q := _square(by, to, at.origin)
		q.put.append(lot.put.size())
		q.tris += piece[part[1]][4].size() / 3
		q.hold(Transform3D(at.basis, at.origin + lot.origin) * (piece[6][part[1]] as AABB))
	lot.put.append([at, piece, roof, seed])


func _square(by: Dictionary, layer: int, at: Vector3) -> Square:
	var n: int = SQUARES[layer]
	var id := Vector2i(layer, clampi(int((at.x + 128.0) * n / 256.0), 0, n - 1) + n * clampi(int((at.z + 128.0) * n / 256.0), 0, n - 1))
	if not by.has(id):
		by[id] = Square.new()
		by[id].layer = layer
	return by[id]


## On the worker: the meshes of some squares.
func _build(lot: Dictionary, some: Array[Square]) -> void:
	for q in some:
		var heap := Heap.new()
		var part: int = PART[q.layer]
		for i in q.put:
			var row: Array = lot.put[i]
			if row[1] is Color:
				heap.slab(_slab, row[0], row[1])
				continue
			heap.add(row[1][part], row[0], row[2], row[3])
			if part == 0 and not row[1][4].is_empty():
				heap.lamps.append_array((row[0] as Transform3D) * (row[1][4] as PackedVector3Array))
				heap.sizes.append_array(row[1][5])
		_made.append([lot, q, heap.arrays(), heap.lamps, heap.sizes])


## Where a rain pipe runs down, nobody hangs a box.
static func _behind_pipe(at: Transform3D, pipes, origin: Vector3) -> bool:
	for k in range(0, pipes.size(), ROW):
		var d := Vector3(pipes[k], 0.0, pipes[k + 2]) - origin - at.origin
		if absf(d.x) + absf(d.z) < 3.0 and d.y < 0.0 and d.y + float(pipes[k + 1]) + float(pipes[k + 4]) > 0.0:
			var q := at.basis.inverse() * Vector3(d.x, 0.0, d.z)
			if absf(q.x) < 0.5 + 0.12 / at.basis.x.length() and absf(q.z) < 0.4:
				return true
	return false


## One metre each way, its back in the wall left open: x and y about the middle, z 0 .. 1.
static func _open_box(kit: Kit) -> Array:
	var r := Vector3.RIGHT * 0.5
	var u := Vector3.UP * 0.5
	var f := Vector3.BACK
	kit.face(f - r - u, f + r - u, f + r + u, f - r + u, Color.WHITE, Kit.HEWN, Kit.OUTER, Kit.OUTER)
	kit.face(f - r + u, f + r + u, r + u, u - r, Color.WHITE, Kit.HEWN, Kit.OUTER, Kit.OUTER)
	kit.face(-r - u, r - u, f + r - u, f - r - u, Color.WHITE, Kit.HEWN, Kit.OUTER, Kit.OUTER)
	kit.face(f + r - u, r - u, r + u, f + r + u, Color.WHITE, Kit.HEWN, Kit.OUTER, Kit.OUTER)
	kit.face(-r - u, f - r - u, f - r + u, u - r, Color.WHITE, Kit.HEWN, Kit.OUTER, Kit.OUTER)
	return kit.take()[0]


func _solids(local: Node3D, rows: Dictionary, origin: Vector3) -> void:
	var body: StaticBody3D = null
	for piece: String in SOLID.keys() + ["stair"]:
		if _reach[PIECES[piece][0]] == 0.0:
			continue
		var v = rows.get(piece, [])
		for k in range(0, v.size(), ROW):
			if body == null:
				body = StaticBody3D.new()
				body.name = "HouseThings"
				body.collision_mask = 0
				body.set_meta("climb", false)
				local.add_child(body)
			var shape: Shape3D
			var middle := Vector3(0, float(v[k + 4]) * 0.5 + 1.5, 0.2)
			if piece == "stair":
				shape = CylinderShape3D.new()
				shape.radius = TOWER
				shape.height = middle.y * 2.0
			else:
				var lift := Vector3.UP * (float(v[k + 4]) if piece == "stack" else 0.0)
				shape = BoxShape3D.new()
				shape.size = SOLID[piece][0] + lift
				middle = SOLID[piece][1] + lift * 0.5
			var owner := body.create_shape_owner(body)
			body.shape_owner_set_transform(owner, Transform3D(Basis(Vector3.UP, v[k + 3]), Vector3(v[k], v[k + 1], v[k + 2]) - origin).translated_local(middle))
			body.shape_owner_add_shape(owner, shape)


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE and _task >= 0:
		WorkerThreadPool.wait_for_task_completion(_task)
