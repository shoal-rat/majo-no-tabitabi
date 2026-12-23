extends RefCounted
## Lays the pieces of house_kit.gd on the houses and joins them into a few still meshes, so that a square of the town is
## one draw with its own cull box and range and no two houses need share a piece. The layers: the roofs; what people keep
## outside (balconies, washing, signs, things by the walls); the trim round the windows; the fine parts of all three,
## leaves and slats, which only show near by; and the shadow of the first two, in a tenth of their triangles.
## Where they go: data/city_parts.json and data/village_parts.json (tools/world/city_parts.py and village_parts.py, tested
## there by rays against the bake) and, for the City's windows, the recipes of facades.gd. A worker thread builds the arrays, prepare() hangs up a few meshes a frame.
## See docs/systems/districts.md "City fronts".
const DATA := ["res://data/city_parts.json", "res://data/village_parts.json"]
const Kit := preload("res://systems/world/house_kit.gd")
const SQUARES := [4, 8, 16, 16, 4]  # to a side of a chunk, by layer
const NAMES := ["Roofline", "Lived", "Trim", "Fine", "Shade"]
const BITE := 20000                 # triangles hung up in one frame
const ROW := 7                      # x, y, z, yaw, measure, roof pigment 0xRRGGBB, seed 0 .. 255
const DRY := 1 << 17                # left out of the water's mirror
enum {ROOF, LIFE, TRIM, FINE, SHADE}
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
## Metres at which each layer goes, by tier. 0: not built.
const REACH := {"low": [230.0, 0.0, 0.0, 0.0, 0.0], "med": [330.0, 80.0, 40.0, 22.0, 80.0], "high": [470.0, 100.0, 58.0, 32.0, 130.0],
	"ultra": [620.0, 150.0, 80.0, 46.0, 180.0]}

var towers: Dictionary = {}         # house of data/city_houses.json -> where a stair tower stands along its back
var piers: Dictionary = {}          # house -> its faces with a buttress at either end
var _rows: Dictionary = {}
var _hash: Dictionary = {}
var _cache: Dictionary = {}         # piece, variant, measure -> arrays; the worker's own
var _jobs: Array[Dictionary] = []
var _reach: Array = []
var _slab: Array = []
var _full: Dictionary = {}          # the middles of the FULL balconies by the metre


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
		_reach = REACH.get(str(G.quality.get("name")), REACH.high)
	_solids(local, rows, origin)
	_jobs.append({"local": local, "rows": rows, "fit": fittings, "origin": origin, "material": material, "task": -1, "out": []})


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


## Each frame: start the next chunk, hang up what is built. all: finish everything now.
func prepare(all := false) -> void:
	var left := BITE
	while not _jobs.is_empty() and (all or left > 0):
		var job := _jobs[0]
		if int(job.task) < 0 and not job.has("done"):
			job.task = WorkerThreadPool.add_task(_build.bind(job), false, "house parts")
		if not job.has("done"):
			if not all and not WorkerThreadPool.is_task_completed(job.task):
				return
			WorkerThreadPool.wait_for_task_completion(job.task)
			job.done = true
		if job.out.is_empty() or not is_instance_valid(job.local):
			_jobs.pop_front()
			continue
		var next: Array = job.out.pop_back()
		_hang(job, next)
		left -= maxi(1500, next[2][Mesh.ARRAY_INDEX].size() / 3)


func _hang(job: Dictionary, piece: Array) -> void:
	var layer: int = piece[0]
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, piece[2])
	if not piece[3].is_empty():
		mesh.set_meta("lamps", piece[3])       # systems/world/lamps.gd casts their light
		mesh.set_meta("lamp_sizes", piece[4])
	var node := MeshInstance3D.new()
	node.name = "%s_%d" % [NAMES[layer], piece[1]]
	node.mesh = mesh
	node.material_override = job.material
	node.extra_cull_margin = 0.4
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY if layer == SHADE else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.visibility_range_end = _reach[layer] + 0.5 * mesh.get_aabb().size.length()
	node.visibility_range_end_margin = 10.0
	node.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
	if layer != ROOF:
		node.layers = DRY
	(job.local as Node3D).add_child(node)


func _build(job: Dictionary) -> void:
	var heaps := {}
	var kit := Kit.new()
	for piece: String in job.rows:
		if not PIECES.has(piece):
			continue
		var spec: Array = PIECES[piece]
		if _reach[spec[0]] == 0.0:
			continue
		var v = job.rows[piece]                         # numbers from a file or packed ones
		for k in range(0, v.size(), ROW):
			var at := Vector3(v[k], v[k + 1], v[k + 2]) - (job.origin as Vector3)
			var m := snappedf(v[k + 4], spec[2]) if float(spec[2]) > 0.0 else 0.0
			var which := int(v[k + 6]) % int(spec[1])
			var id := "%s %d %.2f" % [piece, which, m]
			if not _cache.has(id):
				_cache[id] = kit.make(piece, which, m)
			var pig := int(v[k + 5])
			_lay(heaps, spec[0], _cache[id], Transform3D(Basis(Vector3.UP, v[k + 3]), at),
				Color8(pig >> 16, pig >> 8 & 255, pig & 255).srgb_to_linear() * 0.9, v[k + 6] * 0.031)
	if _reach[TRIM] > 0.0:
		if _slab.is_empty():
			_slab = _open_box(kit)
		var pipes = job.rows.get("pipe", [])
		for f: Array in job.fit:                        # [transform, pigment] a slab, [transform, null, variant] a flower box
			var at: Transform3D = f[0]
			if f[1] == null:
				if _behind_pipe(at, pipes, job.origin):
					continue
				var id := "box %d" % f[2]
				if not _cache.has(id):
					_cache[id] = kit.make("box", f[2])
				_lay(heaps, TRIM, _cache[id], at)
			else:
				_heap(heaps, TRIM, at.origin).slab(_slab, at, f[1])
	for id: Vector2i in heaps:
		job.out.append([id.x, id.y, heaps[id].arrays(), heaps[id].lamps, heaps[id].sizes])


## Where a rain pipe runs down, nobody hangs a box.
static func _behind_pipe(at: Transform3D, pipes, origin: Vector3) -> bool:
	for k in range(0, pipes.size(), ROW):
		var d := Vector3(pipes[k], 0.0, pipes[k + 2]) - origin - at.origin
		if absf(d.x) + absf(d.z) < 3.0 and d.y < 0.0 and d.y + float(pipes[k + 1]) + float(pipes[k + 4]) > 0.0:
			var q := at.basis.inverse() * Vector3(d.x, 0.0, d.z)
			if absf(q.x) < 0.5 + 0.12 / at.basis.x.length() and absf(q.z) < 0.4:
				return true
	return false


func _lay(heaps: Dictionary, layer: int, piece: Array, at: Transform3D, roof := Color.WHITE, seed := 0.0) -> void:
	for part in [[layer, 0], [FINE, 1], [SHADE, 2]]:
		if _reach[part[0]] > 0.0 and not piece[part[1]][0].is_empty() and not (part[0] == SHADE and layer == TRIM):
			_heap(heaps, part[0], at.origin).add(piece[part[1]], at, roof, seed)
	if not piece[3].is_empty():
		var heap := _heap(heaps, layer, at.origin)
		heap.lamps.append_array(at * (piece[3] as PackedVector3Array))
		heap.sizes.append_array(piece[4])


func _heap(heaps: Dictionary, layer: int, at: Vector3) -> Heap:
	var n: int = SQUARES[layer]
	var id := Vector2i(layer, clampi(int((at.x + 128.0) * n / 256.0), 0, n - 1) + n * clampi(int((at.z + 128.0) * n / 256.0), 0, n - 1))
	if not heaps.has(id):
		heaps[id] = Heap.new()
	return heaps[id]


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
	if what == NOTIFICATION_PREDELETE:
		for job in _jobs:
			if int(job.task) >= 0 and not job.has("done"):
				WorkerThreadPool.wait_for_task_completion(job.task)
