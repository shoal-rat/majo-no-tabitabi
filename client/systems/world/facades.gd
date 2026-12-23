extends RefCounted
## The City of Magic's 540 house fronts and the upper storeys of the two inns. The bake painted one window grid on every wall above the shops; here each house
## gets a recipe by its own number (wall materials, windows floor by floor, shutters, bands, blind bays, a mural, ivy),
## written into a small plan texture, and one instanced quad per free wall that render/facade.gdshader paints.
## data/city_houses.json (tools/world/city_houses.py) says where the houses stand; a chunk whose hash differs keeps the
## bake's own walls. What stands off the wall (sills, hoods, bands, flower boxes, and all that data/city_parts.json puts
## on the houses) is systems/world/house_parts.gd.
## See docs/systems/districts.md "City fronts".

const DATA := "res://data/city_houses.json"
const SHADER := preload("res://render/facade.gdshader")
const BAKED := ["wm38", "wm39", "wm41", "wm44"]     # the bake's painted window grid
const FLOOR := 3.9          # shop floor
const FH := 3.15            # storey above it
const COLS := 67            # plan texels per house: 4 faces x 11 storeys, 2 gables, 2 oriel storeys, 2 x 4 face headers,
							# 11 balconies
const GABLE_COL := 44
const ORIEL_COL := 46
const HEAD_COL := 48        # mural: motif, x (of 255 across), height (dm over the street), size (2 cm)
const IVY_COL := 52         # ivy: cover (of 255), root x, height (dm), kind
const BAL_COL := 56         # balcony at the storey's floor on the street side: middle (of 255 across), width (dm)
const PROUD := 0.02         # the painted walls stand before the plaster they cover
const FLUSH := 0.105        # and by as much more between the City's modelled timbers: level with short braces of the bake
							# that end in the air, so that only posts and rails stand out
const GABLE_LIFT := 0.09    # crow-stepped gables: their stones stand 7 cm proud of the wall
const DIGITS := "0123456789abcdefghijklmno"
enum {PLASTER, TIMBER, BRICK, ASHLAR, PAINTED, SHINGLE, GROUND}
enum {TALL, ROUND, TWIN, LEADED, FRENCH, LANCET, SEGMENT, OCULUS, SMALL, LOGGIA, BARRED, ARCADE}
enum {NONE, NICHE, SUNDIAL, TIES, MEDAL, WALLED}
## Window openings of facade.gdshader: half width, sill, head or spring line, top (0 flat, 1 round, 2 pointed, 3 segment,
## 4 circle, 5 twin arches).
const WIN := [[0.43, 0.78, 2.50, 0], [0.42, 0.74, 2.08, 1], [0.52, 0.80, 2.05, 5], [0.42, 1.02, 2.24, 0], [0.47, 0.14, 2.52, 0],
	[0.33, 0.72, 1.96, 2], [0.46, 0.86, 2.28, 3], [0.44, 1.62, 1.62, 4], [0.33, 1.10, 1.98, 0], [0.42, 0.14, 2.10, 1]]
const TRIM := [Color(0.72, 0.64, 0.50), Color(0.55, 0.57, 0.62), Color(0.66, 0.46, 0.36), Color(0.82, 0.78, 0.68),
	Color(0.50, 0.44, 0.36), Color(0.42, 0.50, 0.50), Color(0.74, 0.60, 0.36), Color(0.60, 0.50, 0.58)]
const OAK := Color(0.142, 0.070, 0.041)
## Pigments by quarter, sRGB. Neighbours take different ones; a quarter keeps its family.
const LIME := [
	["f1dcab", "e8b768", "efd9b8", "e59f72", "f3e6c4", "dcae7e"],     # sun: butter, ochre, apricot
	["e3a99a", "d98d74", "f0cdb4", "c97f79", "efdcc0", "e7b98d"],     # rose: shell, brick rose
	["a9c3b0", "bcd0a8", "ece2c2", "8fb7b4", "d9d3a4", "c6d6c6"],     # herb: sage, celadon, straw
	["a9bfd8", "b9b1d2", "e6dfd6", "8fa9c9", "cdbfd6", "d8dde0"]]     # dusk: powder blue, lilac
const BRICKS := ["a4543a", "b4694a", "8d4a41", "bd7c55", "99604f"]
const STONES := ["cdbf9f", "b9b4aa", "d6c08f", "aeb2b8", "c3a98c"]
const SLATES := ["6f8296", "8d5e4a", "5f7f76", "7f6d8c", "566a80"]
## Lower wall, upper wall, windows of the main, middle and top floors, chance of shutters, of flower boxes, of a blind
## bay, bands of the three kinds of floor, blind pieces, trims.
const RECIPES := {
	"burgher": [PLASTER, PLASTER, FRENCH, TALL, SMALL, 0.8, 0.45, 0.10, [2, 1, 1], [NICHE, SUNDIAL, MEDAL], [0, 3, 6]],
	"palazzo": [PLASTER, PLASTER, TWIN, ROUND, OCULUS, 0.3, 0.35, 0.12, [1, 1, 2], [NICHE, MEDAL], [0, 3, 2]],
	"brick": [BRICK, BRICK, SEGMENT, SEGMENT, SMALL, 0.25, 0.30, 0.22, [1, 1, 1], [WALLED, TIES, NICHE], [3, 0, 1]],
	"tower": [ASHLAR, ASHLAR, ROUND, TALL, SMALL, 0.12, 0.22, 0.34, [2, 0, 1], [NICHE, MEDAL], [4, 1, 7]],
	"painted": [PAINTED, PAINTED, LOGGIA, TALL, SMALL, 0.55, 0.45, 0.22, [3, 3, 3], [SUNDIAL, MEDAL, NICHE], [3, 0, 6]],
	"slate": [PLASTER, SHINGLE, TALL, TALL, SMALL, 0.45, 0.35, 0.10, [1, 1, 1], [NICHE, TIES], [3, 5, 1]],
	"lodge": [ASHLAR, PLASTER, LANCET, ROUND, OCULUS, 0.15, 0.30, 0.16, [2, 1, 1], [MEDAL, SUNDIAL], [7, 1, 5]],
	"frame_brick": [BRICK, TIMBER, SEGMENT, LEADED, LEADED, 0.2, 0.55, 0.12, [1, 0, 0], [TIES, WALLED], [0, 4]],
	"frame_plaster": [PLASTER, TIMBER, LEADED, LEADED, LEADED, 0.3, 0.60, 0.12, [1, 0, 0], [NICHE, SUNDIAL], [0, 4]],
	"frame_stone": [ASHLAR, TIMBER, ROUND, LEADED, LEADED, 0.2, 0.55, 0.15, [2, 0, 0], [NICHE], [4, 1]],
	"cottage": [PLASTER, PLASTER, TALL, TALL, SMALL, 0.95, 0.80, 0.10, [1, 0, 0], [SUNDIAL, NICHE, WALLED], [0, 3, 6]],
	"mews": [ASHLAR, PLASTER, SEGMENT, TALL, SMALL, 0.90, 0.75, 0.12, [1, 1, 0], [NICHE, SUNDIAL, MEDAL], [3, 0, 1]]}
const MIX := ["burgher", "palazzo", "brick", "burgher", "painted", "tower", "slate", "palazzo", "brick", "lodge", "burgher", "painted"]
const FRAMED := ["frame_plaster", "frame_brick", "frame_plaster", "frame_stone"]
const SPELL := 2500         # microseconds of a frame for the houses of a chunk
const CELL := 192.0         # metres to a side of the squares the outer districts' fronts are drawn in

var houses: Array = []
var material: ShaderMaterial
var plan: Image
var parts := preload("res://systems/world/house_parts.gd").new()
var _by_chunk: Dictionary = {}       # chunk key -> [house rows]
var _hash: Dictionary = {}
var _tex: ImageTexture
var _quad: ArrayMesh
var _hour := 12.0
var _fit: Array = []                 # what stands off the walls of the chunk in hand: house_parts.gd rows
var _buf := PackedFloat32Array()     # and its painted walls
var _busy := 0                       # its node's instance id
var _done := 0                       # how many of its houses are ready
var _face: Transform3D               # the wall in hand: the middle of its foot, +Z out


func _init() -> void:
	var doc = JSON.parse_string(FileAccess.get_file_as_string(DATA)) if FileAccess.file_exists(DATA) else null
	if not doc is Dictionary:
		return
	_hash = doc.chunks
	houses = doc.houses
	for i in houses.size():
		var key: String = houses[i].c
		if not _by_chunk.has(key):
			_by_chunk[key] = []
		_by_chunk[key].append(i)


## Same integers as facade.gdshader's rnd(): 0..1 by four small whole numbers.
static func rnd(a: int, b: int, c: int, d: int) -> float:
	var h := (a * 73856093) ^ (b * 19349663) ^ (c * 83492791) ^ (d * 50331653)
	h = ((h & 0xffffffff) ^ ((h & 0xffffffff) >> 13)) * 1274126177 & 0xffffffff
	return float((h ^ (h >> 16)) & 0xffff) / 65535.0


## Open metres in front of storey s (0 = shop floor) of a face: its left, middle or right part (-1, 0, 1), or the most
## open of them.
static func open_at(row: String, s: int, part := 9) -> float:
	var k := mini(s * 3, row.length() - 3)
	if part < 9:
		return DIGITS.find(row[k + 1 + part]) * 0.5
	return maxi(DIGITS.find(row[k]), maxi(DIGITS.find(row[k + 1]), DIGITS.find(row[k + 2]))) * 0.5


## Whether a wall is on show: the street front, or a side with a square or a wide street before it.
static func on_show(h: Dictionary, f: int) -> bool:
	if f % 2 == 0:
		return f == 0
	var row: String = h.free[f]
	var far := 0
	for s in range(1, row.length() / 3):
		far += int(open_at(row, s, 0) >= 9.0)
	return far >= 2 and far * 5 >= row.length() / 3 * 2


static func _pick(from: Array, r: float):
	return from[mini(int(r * from.size()), from.size() - 1)]


func _setup() -> void:
	material = ShaderMaterial.new()
	material.shader = SHADER
	material.set_shader_parameter("look_noise", load("res://render/tex/noise4.png"))
	material.set_shader_parameter("wall_tex", load("res://render/tex/wall.png"))
	material.set_shader_parameter("hour", _hour)
	material.set_shader_parameter("rich", str(G.quality.get("name")) != "low")
	plan = Image.create_empty(COLS, houses.size(), false, Image.FORMAT_RGBA8)
	_tex = ImageTexture.create_from_image(plan)
	material.set_shader_parameter("plan", _tex)
	_quad = ArrayMesh.new()
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = PackedVector3Array([Vector3.ZERO, Vector3(1, 0, 0), Vector3(1, 1, 0), Vector3(0, 1, 0)])
	a[Mesh.ARRAY_NORMAL] = PackedVector3Array([Vector3.BACK, Vector3.BACK, Vector3.BACK, Vector3.BACK])
	a[Mesh.ARRAY_TEX_UV] = PackedVector2Array([Vector2.ZERO, Vector2(1, 0), Vector2.ONE, Vector2(0, 1)])
	a[Mesh.ARRAY_INDEX] = PackedInt32Array([0, 2, 1, 0, 3, 2])
	_quad.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)


func set_hour(h: float) -> void:
	_hour = h
	if material:
		material.set_shader_parameter("hour", h)


## Dress one city chunk: its node, chunks.json row, the material of modelled fittings; false while houses are left for the
## next frame (all: none). The bake's painted walls stay in the tree, hidden. An inn's upper storeys come the same way, as a
## row {key, centre, hash} made up by window_trim.gd.
func attach(all: bool, local: Node3D, chunk: Dictionary, relief: Material) -> bool:
	var key := str(chunk.get("key", ""))
	if not _by_chunk.has(key) or _hash.get(key) != chunk.get("hash"):
		parts.attach(local, chunk, [], relief)      # the villages
		return true
	if material == null:
		_setup()
	if _busy != local.get_instance_id():
		_busy = local.get_instance_id()
		_done = 0
		_fit = []
		_buf = PackedFloat32Array()
	var origin := Vector3(chunk.centre[0], 0.0, chunk.centre[1])
	var rows: Array = _by_chunk[key]
	var late := Time.get_ticks_usec() + SPELL
	while _done < rows.size():
		_buf.append_array(_house(rows[_done], origin))
		_done += 1
		if not all and Time.get_ticks_usec() > late:
			return false
	_busy = 0
	_tex.update(plan)
	parts.attach(local, chunk, _fit, relief)
	_quads(local, _buf)
	for c in local.get_children():
		if c is MeshInstance3D and str(c.name).get_slice("_", 0) in BAKED:
			c.visible = false
	return true


## The houses of the outer districts (districts.gd): rows like those of data/city_houses.json with the shop floor as storey
## -1 in "a" and the storeys above in "b"; low, tall: where those begin and how high each is, as the kit built the house.
func dress(root: Node3D, rows: Array, relief: Material) -> void:
	var cells := {}
	_busy = 0
	for i in rows.size():
		var c := Vector2i((Vector2(rows[i].p[0], rows[i].p[1]) / CELL).floor())
		if not cells.has(c):
			cells[c] = []
		cells[c].append(houses.size() + i)
	houses.append_array(rows)
	if material == null:
		_setup()
	else:
		plan.crop(COLS, houses.size())
		_tex = ImageTexture.create_from_image(plan)
		material.set_shader_parameter("plan", _tex)
	for c: Vector2i in cells:
		var origin := Vector3(c.x + 0.5, 0.0, c.y + 0.5) * CELL
		var local := Node3D.new()
		local.name = "Fronts_%d_%d" % [c.x, c.y]
		local.position = origin
		root.add_child(local)
		_fit = []
		var things := {}
		var buf := PackedFloat32Array()
		for i: int in cells[c]:
			buf.append_array(_house(i, origin))
			_things(i, things)
		_quads(local, buf).visibility_range_end = 1800.0
		parts.hang(local, things, _fit, origin, relief)
	_tex.update(plan)


func _quads(local: Node3D, buf: PackedFloat32Array) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.use_custom_data = true
	mm.mesh = _quad
	mm.instance_count = buf.size() / 20
	mm.buffer = buf
	var node := MultiMeshInstance3D.new()
	node.name = "Facades"
	node.multimesh = mm
	node.material_override = material
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF     # the plaster blocks behind cast it
	local.add_child(node)
	return node


func _texel(house: int, col: int, r: int, g: int, b: int, a: int) -> void:
	plan.set_pixel(col, house, Color8(r, g, b, a))


## One wall: a quad from its lower left corner (seen from outside), its pigment and its numbers.
func _wall(buf: PackedFloat32Array, at: Vector3, yaw: float, wide: float, high: float, pig: Color, foot: float,
		house: int, code: int, storeys: int, tail: int) -> void:
	var c := cos(yaw)
	var s := sin(yaw)
	buf.append_array(PackedFloat32Array([c * wide, 0, s, at.x, 0, high, 0, at.y, -s * wide, 0, c, at.z,
		pig.r, pig.g, pig.b, foot, house, code, storeys, tail]))


## The recipe of house i: what every one of its walls is made of. Deterministic, no state.
func recipe(i: int) -> Dictionary:
	var h: Dictionary = houses[i]
	var x: float = h.p[0]
	var z: float = h.p[1]
	var quarter := 1.9 * sin(x * 0.021 + 1.3) + 1.7 * sin(z * 0.027 - x * 0.011) + 0.6 * sin(z * 0.06 + 2.0)
	var fam := clampi(int(2.0 + quarter * 0.75 + 0.9 * (rnd(i, 1, 0, 0) - 0.5)), 0, 3)
	var name: String = _pick(FRAMED, rnd(i, 2, 0, 0)) if h.tim else _pick(MIX, rnd(i, 3, 0, 0))
	if h.has("step") and not h.tim and rnd(i, 4, 0, 0) < 0.6:
		name = "brick" if rnd(i, 5, 0, 0) < 0.55 else "tower"      # crow steps belong to the brick and stone houses
	name = h.get("as", name)
	var r: Array = RECIPES[name]
	var lime: Array = LIME[fam]
	var k := i % lime.size()
	var wall := func(mat: int, salt: int) -> Color:
		match mat:
			BRICK: return Color(str(_pick(BRICKS, rnd(i, 6, salt, 0)))).srgb_to_linear()
			ASHLAR: return Color(str(_pick(STONES, rnd(i, 7, salt, 0)))).srgb_to_linear()
			SHINGLE: return Color(str(_pick(SLATES, rnd(i, 8, salt, 0)))).srgb_to_linear()
		return Color(str(lime[(k + salt * 2) % lime.size()])).srgb_to_linear()
	var lo: Color = wall.call(r[0], 0)
	var up: Color = wall.call(r[1], 1 if r[1] == TIMBER else 0)
	if r[1] == TIMBER:
		up = up.lerp(Color(0.86, 0.80, 0.66), 0.45)               # limewashed panels between the beams
	if h.has("turc") and r[1] in [PLASTER, PAINTED]:              # one wash with the bake's own corner turret
		up = Color(h.turc[0] * 0.001, h.turc[1] * 0.001, h.turc[2] * 0.001)
		if r[0] == r[1]:
			lo = up
	return {"name": name, "r": r, "lo": lo, "up": up, "trim": int(_pick(r[10], rnd(i, 9, 0, 0))),
		"leaf": int(rnd(i, 10, 0, 0) * 7.99), "seed": int(rnd(i, 11, 0, 0) * 15.99), "fam": fam,
		"shut": rnd(i, 12, 0, 0) < r[5], "gable_wall": rnd(i, 13, 0, 0)}


func _house(i: int, origin: Vector3) -> PackedFloat32Array:
	var h: Dictionary = houses[i]
	var q := recipe(i)
	var r: Array = q.r
	var buf := PackedFloat32Array()
	var yaw: float = h.yaw
	var fwd := Vector3(sin(yaw), 0, cos(yaw))
	var foot := Vector3(h.p[0], h.y, h.p[1]) - origin
	var blocks := [h.a] if h.b == null else [h.a, h.b]
	var kit: bool = h.has("low")
	var total: int = h.a[2] + (0 if h.b == null else h.b[2]) - int(kit)
	var tail: int = q.leaf + 16 * q.seed
	for f in 4:
		var fy := yaw + f * PI * 0.5
		var n := Vector3(sin(fy), 0, cos(fy))
		var right := Vector3(cos(fy), 0, -sin(fy))
		var free: String = h.free[f]
		var show := on_show(h, f)
		_header(i, h, q, f, total)
		var first := -int(kit)
		for bi in blocks.size():
			var b: Array = blocks[bi]
			var wide: float = (b[0] if f % 2 == 0 else b[1]) + 2.0 * PROUD
			var half: float = (b[1] if f % 2 == 0 else b[0]) * 0.5 + PROUD
			var mat: int = r[1] if bi == 1 or blocks.size() == 1 and h.tim else r[0]
			var pig: Color = q.up if bi == 1 else q.lo
			if f > 0 and mat == PAINTED:
				mat = PLASTER
			if not show:
				# party walls and backs are plainer: brick, rubble or the front's own lime a little greyer
				if mat == TIMBER and f % 2 == 1:
					mat = PLASTER
				if q.gable_wall < 0.30 and mat == PLASTER and f % 2 == 1:
					mat = BRICK if q.gable_wall < 0.16 else ASHLAR
					pig = Color(str(_pick(BRICKS if mat == BRICK else STONES, q.gable_wall * 3.3))).srgb_to_linear()
				elif mat == PLASTER:
					pig = pig.lerp(Color(0.52, 0.47, 0.39), 0.22)
			var bays := _bays(i, h, q, f, b, mat)
			var centre := foot + fwd * (float(h.j) if bi == 1 else 0.0)
			var lift := _lift(h, bi)
			var plane := Transform3D(Basis(Vector3.UP, fy).scaled_local(Vector3(1.0, lift.x, 1.0)), centre + n * half + Vector3.UP * lift.y)
			var framed: bool = mat == TIMBER and f % 2 == 0 and h.tim and not kit and not h.has("lift")
			var s0 := -2
			var out := 0.0
			for s in range(first, first + int(b[2]) + 1):
				var open: bool = s < first + int(b[2]) and open_at(free, s + 1) > 0.45
				var flush := FLUSH if framed and (f == 2 or not _balcony(h, s)) else 0.0
				if s0 > -2 and (not open or flush != out):
					var y := FLOOR + s0 * FH
					_wall(buf, centre + n * (half + out) - right * wide * 0.5 + Vector3.UP * (y * lift.x + lift.y), fy, wide, (s - s0) * FH * lift.x, pig, y,
						i, bays + 8 * f + 64 * mat, (s0 & 15) + 16 * total + 256 * int(q.trim), tail)
					s0 = -2
				if open:
					out = flush
					_face = plane.translated_local(Vector3(0.0, 0.0, out))
					if s < 0:
						_shopfront(i, h, q, f, bays, wide, mat)
					else:
						_storey(i, h, q, f, s, total, bays, wide, mat)
					if s0 < -1:
						s0 = s
			first += int(b[2])
		# the shop floor's blind sides, over the plinth
		if f > 0 and open_at(free, 0) > 0.45 and h.has("s"):
			var wide: float = (h.a[0] if f % 2 == 0 else h.a[1]) + 0.1
			var deep: float = (h.a[1] if f % 2 == 0 else h.a[0]) * 0.5 + 0.075
			var back := 1.9 if h.has("arc") else 0.0
			var at := foot
			if back > 0.0 and f % 2 == 1:
				wide -= back
				at -= fwd * back * 0.5
			var bays := clampi(roundi(wide / 2.3), 2, 5)
			_face = Transform3D(Basis(Vector3.UP, fy), at + n * deep)
			_ground(i, h, q, f, bays, wide)
			_wall(buf, at + n * deep - right * wide * 0.5 + Vector3.UP * 0.5, fy, wide, FLOOR - 0.55,
				Color(h.s[0] * 0.001, h.s[1] * 0.001, h.s[2] * 0.001), 0.5, i, bays + 8 * f + 64 * GROUND,
				16 * total + 256 * int(q.trim), tail)
	# the bake's arcades are open between the capital and the beam: a stone there over every pier
	for k in range(0, int(h.arc) + 1 if h.has("arc") else 0):
		var x: float = lerpf(-1.0, 1.0, float(k) / h.arc) * (float(h.a[0]) * 0.5 - 0.20)
		var pier := foot + Vector3(cos(yaw), 0, -sin(yaw)) * x + fwd * (float(h.a[1]) * 0.5 - 0.20) + Vector3.UP * 3.04
		for f in 4:
			if f == 1 and k < int(h.arc) or f == 3 and k > 0:
				continue                              # the arches lean against it there
			var fy := yaw + f * PI * 0.5
			_wall(buf, pier + Vector3(sin(fy), 0, cos(fy)) * 0.25 - Vector3(cos(fy), 0, -sin(fy)) * 0.25, fy, 0.5, 0.82,
				Color(h.s[0] * 0.001, h.s[1] * 0.001, h.s[2] * 0.001), 3.04, i, 1 + 64 * GROUND, 16 * total + 256 * int(q.trim), tail)
	_gables(buf, i, h, q, foot, fwd, total, tail)
	for b in h.get("bal", h.get("over", [])):
		var s := roundi((b[1] - FLOOR) / FH)
		if s >= 0 and s < 11:
			var wide: float = h.b[0] if h.b != null and s >= int(h.a[2]) else h.a[0]
			_texel(i, BAL_COL + s, int(clampf(b[0] / wide + 0.5, 0.0, 1.0) * 255.0), int(b[2] * 10.0), 0, 0)
	if h.has("ori"):
		var o: Array = h.ori
		var wide: float = o[1]
		var painted := rnd(i, 40, 0, 0) < 0.4
		var pig: Color = Color(str(LIME[(int(q.fam) + 2) % 4][i % 6])).srgb_to_linear() if painted else Color(0.80, 0.70, 0.52)
		for s in 2:
			_texel(i, ORIEL_COL + s, 2 + 3 * 4, (3 if painted else 1) << 6, (TALL if painted else LEADED), 128 if s == 0 else 0)
		_wall(buf, foot + fwd * (float(h.a[1]) * 0.5 + 0.92) + Vector3(cos(yaw), 0, -sin(yaw)) * (float(o[0]) - wide * 0.5)
			+ Vector3.UP * (FLOOR + FH), yaw, wide, 2.0 * FH, pig, FLOOR + FH, i, 2 + 8 * 6 + 64 * (PAINTED if painted else TIMBER),
			1 + 16 * total + 256 * int(q.trim), tail)
	return buf


## Painted heights are the City's own (FLOOR, FH); where they come to stand on a house: x times the height plus y.
func _lift(h: Dictionary, block: int) -> Vector2:
	if not h.has("low"):
		return Vector2(1.0, 0.0)
	var k: float = (float(h.low) if block == 0 else float(h.tall)) / FH
	return Vector2(k, (FH - FLOOR) * k if block == 0 else float(h.low) - FLOOR * k)


func _bays(i: int, h: Dictionary, q: Dictionary, f: int, b: Array, mat: int) -> int:
	if f % 2 == 1:
		return clampi(roundi(float(b[1]) / 2.35), 2, 7)
	if mat == TIMBER or h.tim or h.has("low"):
		return int(b[3])                                  # the modelled posts stand on the bake's bay lines
	var pitch: float = lerpf(1.55, 2.25, rnd(i, 21, 0, 0))
	if q.name in ["palazzo", "painted", "lodge"]:
		pitch += 0.15
	return clampi(roundi(float(h.a[0]) / pitch), 2, 6)


## Open metres before a bay.
func _room(h: Dictionary, f: int, s: int, bays: int, b: int) -> float:
	return open_at(h.free[f], s + 1, clampi(roundi(((b + 0.5) / bays - 0.5) * 2.8), -1, 1))


## What each bay of one storey holds.
func _storey(i: int, h: Dictionary, q: Dictionary, f: int, s: int, total: int, bays: int, wide: float, mat: int) -> void:
	var r: Array = q.r
	var front := on_show(h, f)
	var top := s == total - 1
	var main := s == 0
	var win: int = r[2] if main else (r[4] if top else r[3])
	if mat == TIMBER:
		win = LEADED
	elif win == LEADED:
		win = TALL
	if s == 1 and not top and r[2] == FRENCH and rnd(i, 22, 0, 0) < 0.4:
		win = FRENCH
	if not front:
		win = SMALL if f % 2 == 1 and rnd(i, 23, f, 0) < 0.6 else (SEGMENT if mat == BRICK else (LEADED if mat == TIMBER else TALL))
		if win == TALL and r[3] in [ROUND, SEGMENT]:
			win = r[3]
	var pitch := wide / bays
	if pitch < 1.35 and win in [TWIN, FRENCH]:
		win = TALL
	var row := 0
	var blank_col := -1
	if front and rnd(i, 24, f, 0) < r[7] * 1.6:
		blank_col = 0 if rnd(i, 25, 0, 0) < 0.5 else bays - 1
	var decor := NONE
	var at := 0
	var wide_at := -1
	var tower: float = parts.towers.get(str(i), INF)
	if front and bays >= 3 and (main or mat == TIMBER) and rnd(i, 26, 0 if mat != TIMBER else s % 2, 0) < (0.75 if mat == TIMBER else 0.55):
		wide_at = (bays - 1) / 2 if bays % 2 == 0 else int(rnd(i, 27, 0, 0) * (bays - 1))
		var tries := bays - 1
		while tries and minf(_room(h, f, s, bays, wide_at), _room(h, f, s, bays, wide_at + 1)) <= 1.2:      # both its bays in the open
			wide_at = (wide_at + 1) % (bays - 1)
			tries -= 1
		if tries == 0:
			wide_at = -1
	for b in bays:
		var x := (b + 0.5) * pitch - wide * 0.5
		var room := _room(h, f, s, bays, b)
		var kind := 1
		if front:
			if b == blank_col and not top or rnd(i, 28, s, b + 9 * f) < (0.05 if f == 0 else 0.16) or room < 1.2:
				kind = 0
			elif top and win == SMALL and bays > 3 and b % 2 == int(rnd(i, 29, 0, 0) * 1.99):
				kind = 0
		elif f == 2:
			kind = 0 if rnd(i, 30, s if rnd(i, 31, 0, 0) < 0.4 else 0, b) < 0.32 or room < 1.2 else 1
		else:
			# side walls: a stair window column and a stray one; the rest is wall
			var stair := int(rnd(i, 32, f, 0) * bays)
			kind = 1 if room > 1.4 and (b == stair or rnd(i, 33, s * 4 + f, b) < 0.30) else 0
		if f == 0 and kind == 1 and _taken(h, s, x, 0.40 if win != TWIN else 0.5) or f == 2 and absf(x - tower) < 1.75 \
				or _signed(i, f, wide, x, WIN[win][0] + 0.25, s, WIN[win][1] - 0.2, WIN[win][2] + 0.7):
			kind = -1
		if kind == 0 and decor == NONE and (front or f == 2) and room > 1.5:
			decor = _pick(r[9], rnd(i, 34, s, b))
			at = b
			if (b == blank_col and rnd(i, 35, s, 0) < 0.35) or f == 2 and rnd(i, 35, s, 1) < 0.6:
				decor = WALLED
			if mat in [TIMBER, SHINGLE] and decor in [NICHE, WALLED, TIES]:
				decor = NONE
		if kind == 1 and b == wide_at and b + 1 < bays and not (f == 0 and _taken(h, s, x + pitch * 0.5, pitch * 0.5 + 0.4)) \
				and not _signed(i, f, wide, x + pitch * 0.5, pitch * 0.5 + 0.7, s, 0.0, FH):
			row |= 2 << (2 * b) | 3 << (2 * b + 2)
		elif kind == 1 and not (b == wide_at + 1 and wide_at >= 0 and (row >> (2 * b)) & 3 == 3):
			row |= 1 << (2 * b)
	var band: int = r[8][2] if top else (r[8][0] if main else r[8][1])
	if mat == TIMBER:
		band = 0
	elif not front:
		band = 1 if band > 0 and rnd(i, 36, 0, 0) < 0.6 else 0
	elif not main and not top and rnd(i, 37, 0, 0) < 0.3 or _signed(i, f, wide, 0.0, wide * 0.5, s, 0.0, 0.35):
		band = 0
	var leaves := 0
	if q.shut and win in [TALL, FRENCH, SEGMENT, LEADED, ROUND] and (front or f == 2) and pitch > 1.5:
		leaves = 1 if rnd(i, 38, 0, 0) < 0.55 else 2
	var boxes := 1 if front and win != OCULUS and rnd(i, 39, s, 0) < r[6] * (0.4 if top else 1.0) else 0
	var rail := 1 if win in [FRENCH, LOGGIA] else 0
	_texel(i, f * 11 + s + 1, row & 255, (row >> 8) & 63 | band << 6, win | leaves << 4 | rail << 6, decor | at << 4 | boxes << 7)
	_relief(i, q, f, front, s, bays, wide, mat, win, row, band, boxes, rail)


func _slab(x: float, y: float, size: Vector3, pigment: Color, roll := 0.0) -> void:
	_fit.append([Transform3D(_face.basis * Basis(Vector3.BACK, roll) * Basis.from_scale(size), _face * Vector3(x, y, 0.0)), pigment])


## Sills, hoods, pediments, bands and flower boxes of one storey, where the shader paints them.
func _relief(i: int, q: Dictionary, f: int, show: bool, s: int, bays: int, wide: float, mat: int, win: int, row: int, band: int, boxes: int, rail: int) -> void:
	var trim: Color = TRIM[int(q.trim)] * (0.94 + 0.12 * int(q.seed) / 16.0)
	var floor_y := FLOOR + s * FH
	var pitch := wide / bays
	var wooden := mat == TIMBER or win == LEADED
	var ivy := plan.get_pixel(IVY_COL + f, i)
	if s == 0 and mat == TIMBER and houses[i].has("low"):       # the beam the upper floors stand on
		_slab(0.0, floor_y + 0.02, Vector3(wide + 0.10, 0.30, 0.15), OAK)
	if band in [1, 2] and (show or f == 2) and not (ivy.r > 0.0 and ivy.b * 25.5 > floor_y):
		_slab(0.0, floor_y + 0.085, Vector3(wide, 0.17, 0.10), trim * 0.94)
		if band == 2:
			_slab(0.0, floor_y + 0.255, Vector3(wide, 0.17, 0.19), trim)
		else:
			_slab(0.0, floor_y + 0.185, Vector3(wide, 0.05, 0.14), trim)
	for b in bays:
		var kind := row >> (2 * b) & 3
		if kind == 0 or kind == 3:
			continue
		var w: Array = WIN[win]
		var x := (b + (0.5 if kind == 1 else 1.0)) * pitch - wide * 0.5
		var half: float = w[0] + (0.0 if kind == 1 else pitch * 0.5)
		var top: int = 3 if w[3] == 5 and kind == 2 else w[3]
		if top != 4 and float(w[1]) > 0.3:
			_slab(x, floor_y + float(w[1]) - 0.07, Vector3(2.0 * half + 0.42, 0.12, 0.19), OAK if wooden else trim)
		if not show:
			continue
		if not wooden and top in [0, 3, 5] and s >= 0:
			var y: float = floor_y + float(w[2]) + (0.5 * half if top == 5 else 0.0) + 0.17
			_slab(x, y + 0.04, Vector3(2.0 * half + 0.42, 0.08, 0.13), trim * 0.92)
			_slab(x, y + 0.10, Vector3(2.0 * half + 0.52, 0.05, 0.19), trim)
			if win == FRENCH and s == 0:
				for e in [-1.0, 1.0]:
					_slab(x + e * (half + 0.17), y - 0.10, Vector3(0.09, 0.20, 0.12), trim * 0.96)
					_slab(x + e * (half + 0.25) * 0.5, y + 0.255, Vector3(half + 0.32, 0.06, 0.19), trim, -e * atan(0.26 / (half + 0.25)))
		if boxes == 1:
			_fit.append([Transform3D(_face.basis * Basis.from_scale(Vector3(2.0 * half + 0.12, 1.0, 1.0)), _face * Vector3(x, floor_y + float(w[1]) + 0.62 * rail, 0.0)),
				null, (i * 5 + s) % 5])


## The shop floor of an outer district's house: a wide window on either side of the door, which the kit models, and small
## ones round the sides and at the back.
func _shopfront(i: int, h: Dictionary, q: Dictionary, f: int, bays: int, wide: float, mat: int) -> void:
	var row := 0
	var win := SMALL
	var decor := NONE
	var at := 0
	if f == 0:
		win = SEGMENT if mat == BRICK or rnd(i, 50, 0, 0) < 0.4 else TALL
		row = 2 | 3 << 2 | 2 << 8 | 3 << 10
	else:
		for b in bays:
			var k := rnd(i, 51, f, b)
			if k < 0.40 and open_at(h.free[f], 0, clampi(roundi(((b + 0.5) / bays - 0.5) * 2.8), -1, 1)) > 1.2:
				row |= 1 << (2 * b)
			elif decor == NONE and k > 0.55:
				decor = WALLED if k < 0.85 else TIES
				at = b
	_texel(i, f * 11, row & 255, (row >> 8) & 63, win, decor | at << 4)
	_relief(i, q, f, f == 0, -1, bays, wide, mat, win, row, 0, 0, 0)


## Whether what stands x from the wall's middle, half as wide to each side and from lo to hi over a storey's floor, would
## run into the mural of that wall or the scroll under it.
func _signed(i: int, f: int, wide: float, x: float, half: float, s: int, lo: float, hi: float) -> bool:
	var m := plan.get_pixel(HEAD_COL + f, i)
	if m.r == 0.0:
		return false
	var r := m.a * 5.1
	var dx := maxf(absf(x - wide * (m.g - 0.5)) - half, 0.0) / r
	var up := FLOOR + s * FH - m.b * 25.5
	return dx < 1.27 and up + hi > -1.60 * r and up + lo < -1.0 * r or Vector2(dx, maxf(maxf(up + lo, -up - hi), 0.0) / r).length() < 1.08


## Whether one of the bake's balcony doors is in this storey.
static func _balcony(h: Dictionary, s: int) -> bool:
	for b in h.get("bal", []):
		if roundi((b[1] - FLOOR) / FH) == s:
			return true
	return false


## The balcony doors, the oriel and the corner turret of the bake stand here: no window behind them.
static func _taken(h: Dictionary, s: int, x: float, half: float) -> bool:
	for b in h.get("bal", []):
		if roundi((b[1] - FLOOR) / FH) == s and absf(x - b[0]) < half + 0.56:
			return true
	if h.has("ori") and s in [1, 2] and absf(x - h.ori[0]) < half + h.ori[1] * 0.5 + 0.1:
		return true
	if h.has("tur") and s >= int(h.a[2]) - 1 and h.b != null:
		return absf(x - h.tur * h.b[0] * 0.5) < half + 1.15
	return false


func _ground(i: int, h: Dictionary, q: Dictionary, f: int, bays: int, wide: float) -> void:
	var row := 0
	var tower: float = parts.towers.get(str(i), INF) if f == 2 else INF
	var pier := 1.45 if parts.piers.get(str(i), []).has(float(f)) else 0.0
	var spare := -1
	var decor := NONE
	var at := 0
	var arch := int(rnd(i, 50, f, 0) * bays * 1.6)
	var win := BARRED
	for b in bays:
		var k := rnd(i, 51, f, b)
		var x := ((b + 0.5) / bays - 0.5) * wide
		var room := _room(h, f, -1, bays, b)
		if absf(x - tower) < 1.75 or absf(x) > wide * 0.5 - pier:
			continue
		if room > 0.9 and k < 0.58:
			row |= 1 << (2 * b)
		elif room > 2.0 and spare < 0:
			spare = b
		elif decor == NONE:
			decor = WALLED if k < 0.75 else TIES
			at = b
	if row == 0 and spare >= 0:                         # no wall in the open stays blind
		row = 1 << (2 * spare)
	var mid := ((arch + 0.5) / bays - 0.5) * wide
	if arch < bays and absf(mid - tower) > 2.2 and absf(mid) < wide * 0.5 - pier - 0.2 and _room(h, f, -1, bays, arch) > 1.4 \
			and rnd(i, 52, f, 0) < (0.7 if on_show(h, f) else 0.4):
		win = ARCADE
		row = 1 << (2 * arch)
		decor = NONE
	_texel(i, f * 11, row & 255, (row >> 8) & 63, win, decor | at << 4)
	if win == BARRED:
		for b in bays:
			if row >> (2 * b) & 1:
				_slab(((b + 0.5) / bays - 0.5) * wide, 1.14, Vector3(1.14, 0.12, 0.13), TRIM[int(q.trim)])


## Murals on blank walls and ivy: one of each at most per wall, where people can see it.
func _header(i: int, h: Dictionary, q: Dictionary, f: int, total: int) -> void:
	var free: String = h.free[f]
	var storeys := free.length() / 3
	var open := 0
	for s in storeys:
		if open_at(free, s, 0) > 3.0:
			open += 1
	var motif := 0
	var chance := 0.16 if f == 0 else (0.28 if on_show(h, f) else 0.42)
	if open >= 3 and f != 0 and not h.has("low") and int(q.r[1]) != SHINGLE and (int(q.r[1]) != TIMBER or f % 2 == 1 and not on_show(h, f)) \
			and rnd(i, 60, f, 0) < chance:
		motif = 1 + int(rnd(i, 61, f, 0) * 5.99)
	var low := 0
	while low < storeys and open_at(free, low, 0) <= 3.0:
		low += 1
	var deep := FLOOR + clampf(low + 1.2 + rnd(i, 62, f, 0) * 1.5, 1.6, maxf(total - 1.0, 1.0)) * FH
	_texel(i, HEAD_COL + f, motif, int(255 * lerpf(0.32, 0.68, rnd(i, 63, f, 0))), mini(int(deep * 10.0), 255), int(lerpf(55, 85, rnd(i, 64, f, 0))))
	var ivy := 0.0
	if open_at(free, 0) > 1.2 and rnd(i, 65, f, 0) < (0.16 if f == 0 else 0.30):
		ivy = lerpf(0.45, 1.0, rnd(i, 66, f, 0))
	var side := rnd(i, 67, f, 0)
	if h.has("vine") and f % 2 == 1:
		_texel(i, IVY_COL + f, 235, 60 if f == 1 else 200, 78, int(h.vine))
		return
	_texel(i, IVY_COL + f, int(ivy * 255), int(255 * (0.06 if side < 0.4 else (0.94 if side < 0.8 else side))),
		int(clampf(lerpf(5.5, 17.0, rnd(i, 68, f, 0)), 4.0, 25.0) * 10.0), int(rnd(i, 69, f, 0) * 3.99))


## What the people of an outer district's house keep outside, as rows for house_parts.gd.
func _things(i: int, out: Dictionary) -> void:
	var h: Dictionary = houses[i]
	var yaw: float = h.yaw
	var b := Basis(Vector3.UP, yaw)
	var foot := Vector3(h.p[0], h.y, h.p[1])
	var put := func(piece: String, at: Vector3, turn: float, m: float, seed: float) -> void:
		var row: PackedFloat32Array = out.get(piece, PackedFloat32Array())
		row.append_array([at.x, at.y, at.z, turn, m, 0.0, int(seed * 255.0)])
		out[piece] = row
	var half := Vector3(h.a[0], 0.0, h.a[1]) * 0.5
	var front := half.z + 0.03
	put.call("sign", foot + b * Vector3(half.x * 0.92, float(h.low) * 0.92, front), yaw, 0.0, rnd(i, 80, 0, 0))
	for e in [-1.0, 1.0]:                 # under the shop windows
		var k := rnd(i, 81, int(e), 0)
		var piece := "crates" if k < 0.22 else ("barrels" if k < 0.36 else ("tubs" if k < 0.58 else ("bench" if k < 0.74 else "")))
		if piece != "" and int(h.put) & (1 if e < 0.0 else 2):
			put.call(piece, foot + b * Vector3(e * half.x * 0.667, 0.05, half.z * 1.018), yaw, 0.0, rnd(i, 82, int(e), 0))
	var top: float = foot.y + h.low + h.b[2] * h.tall + float(h.roof[1])
	var ridge: float = h.roof[2]
	if rnd(i, 83, 0, 0) < 0.5:
		var tip := "vane" if rnd(i, 84, 0, 0) < 0.3 else "finial"
		for e in [-1.0, 1.0]:
			if tip == "finial" or e > 0.0:
				put.call(tip, foot + b * Vector3(e * (ridge - 0.12), top - foot.y + 0.10, 0.0), yaw, 0.0, rnd(i, 85, 0, 0))
	for f in [1, 3]:                      # bills on a side wall that people pass
		if rnd(i, 86, f, 0) < 0.35 and open_at(h.free[f], 0, 0) > 2.0 and (plan.get_pixel(f * 11, i).r8 >> 2 & 3) == 0:
			var fb := Basis(Vector3.UP, yaw + f * PI * 0.5)
			var bays := clampi(roundi(float(h.a[1]) / 2.35), 2, 7)
			put.call("posters", foot + fb * Vector3((1.5 / bays - 0.5) * float(h.a[1]), 0.05, half.x + 0.03), yaw + f * PI * 0.5, 0.0, rnd(i, 87, f, 0))


func _gables(buf: PackedFloat32Array, i: int, h: Dictionary, q: Dictionary, foot: Vector3, fwd: Vector3, total: int, tail: int) -> void:
	var kind: String = h.roof[0]
	if kind != "gable" and kind != "side":
		return
	var b: Array = h.a if h.b == null else h.b
	var rise: float = h.roof[1]
	var side := kind == "side"
	var wide: float = b[1] if side else b[0]
	var deep: float = (b[0] if side else b[1]) * 0.5
	var centre := foot + fwd * float(h.j if h.b != null else 0.0) + Vector3.UP * (FLOOR + total * FH)
	if h.has("low"):                    # the kit's roof hangs over: its gables stand at the ends of the ridge
		wide = b[1] * 1.122
		deep = b[0] * 0.5575
		centre = foot + Vector3.UP * (float(h.low) + total * float(h.tall))
	var r: Array = q.r
	for e in 2:
		var stepped: bool = h.has("step") and e == 0
		var fy: float = h.yaw + (PI * 0.5 if side else 0.0) + e * PI
		var n := Vector3(sin(fy), 0, cos(fy))
		var right := Vector3(cos(fy), 0, -sin(fy))
		var mat: int = r[1] if h.b != null or h.tim else r[0]
		var pig: Color = q.up
		if h.b == null and not h.tim:
			pig = q.lo
		if mat == TIMBER and side or mat == PAINTED:
			mat = PLASTER
		if stepped and mat in [PLASTER, TIMBER]:
			mat = BRICK if q.name == "frame_brick" else mat
		# r: 1 = crow steps, 2 = the bake's own attic light stands here; b: window kind
		var baked := not side and e == 0 and rise > 2.2
		_texel(i, GABLE_COL + e, (1 if stepped else 0) + (2 if baked else 0), 0, ROUND if rnd(i, 70, e, 0) < 0.5 else SMALL, int(rnd(i, 71, e, 0) * 3.99))
		_wall(buf, centre + n * (deep + (GABLE_LIFT if stepped else float(h.get("lift", 0.02)))) - right * wide * 0.5, fy, wide,
			rise + (1.15 if stepped else 0.0), pig, FLOOR + total * FH, i, 3 + 8 * (4 + e) + 64 * mat,
			16 * total + 256 * int(q.trim), tail)
