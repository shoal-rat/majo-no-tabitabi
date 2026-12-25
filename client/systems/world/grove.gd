extends RefCounted
## Draws every tree and shrub that has a body in tree_kit.gd. The streamed world hands over whole blocks of instances
## (world._load_instances, landforms.gd); this keeps them in 64 m cells and, when the camera has moved or turned a
## little, gathers the cells in view into one MultiMesh per species and tier. A tree far off, behind the camera or
## closer than its next tier therefore costs nothing, however dense the wood. See docs/systems/grove.md.
##
## Tiers by distance: near + wood (fine crown, forked limbs, roots), mid + trunk, far, speck. render/crown_body.gdshaderinc
## blends each into the next, so the lists may overlap. far_out is the far body past the end of the sun's shadow maps, lit at
## its corners (render/crown_out.gdshader). In the shadow maps every tree is the far body: shade where its shadow falls near
## the camera and shows the leaves, shade_far beyond, where solid figures of the same size throw it
## (render/crown_shade*.gdshader).

const TreeKit := preload("res://systems/world/tree_kit.gd")
const CELL := 64.0
const STRIDE := 20         # floats per tree: transform 12, leaf tint 4, land tint 4
const STEP := 2.0          # m the camera moves before the lists are gathered again
const TURN := 0.0025       # squared change of a view plane's normal (about 3 deg)
const SHADE_H := 16.0      # m: how tall a tree is taken to be when its shadow reaches into the view
const LEAFY := 45.0        # m from the camera: a shadow that falls nearer shows its leaves
const TIERS := ["near", "wood", "mid", "trunk", "far", "speck", "far_out", "shade", "shade_far"]
enum {NEAR, WOOD, MID, TRUNK, FAR, SPECK, FAR_OUT, SHADE, SHADE_FAR}

class Tier:
	var view: MultiMeshInstance3D
	var mm: MultiMesh
	var beds: Array[Bed] = []
	var whole := 0                   # how many of `beds` are drawn with all their trees (they come first)
	var ones: Array[Vector2i] = []   # single trees: which of `beds`, which row
	var n := 0
	var sig := 0
	var shown := -1

	func start() -> void:
		beds.clear()
		whole = 0
		ones.clear()
		n = 0
		sig = 17

	func add(bed: Bed) -> void:   # all of them before the first single tree
		beds.append(bed)
		whole = beds.size()
		n += bed.n
		sig = (sig * 31 + bed.uid) & 0xffffffffffff

	func add_one(bed: Bed, i: int) -> void:
		if beds.size() == whole or beds[-1] != bed:
			beds.append(bed)
		ones.append(Vector2i(beds.size() - 1, i))
		n += 1
		sig = (sig * 31 + bed.uid * 1009 + i) & 0xffffffffffff

	func flush(force: bool) -> bool:   # nothing is copied or sent while the same trees stay in view
		if sig == shown and not force:
			return false
		shown = sig
		view.visible = n > 0
		if n == 0:
			return false
		var buf := PackedFloat32Array()
		var box := beds[0].box
		for i in beds.size():
			box = box.merge(beds[i].box)
			if i < whole:
				buf.append_array(beds[i].data)
		for one in ones:
			buf.append_array(beds[one.x].data.slice(one.y * STRIDE, (one.y + 1) * STRIDE))
		if mm.instance_count < n or mm.instance_count > n * 4 + 64:
			mm.instance_count = maxi(16, nearest_po2(n))
		buf.resize(mm.instance_count * STRIDE)
		mm.custom_aabb = box
		mm.buffer = buf
		mm.visible_instance_count = n
		return true


class Kind:               # one species as the world plants it
	var id: String
	var species: String
	var tree: bool
	var tiers: Array[Tier] = []
	var reach := 0.0      # m: the close body
	var thin := Vector2.ZERO
	var few := Vector2.ZERO
	var end := 0.0


class Bed:                # the trees of one kind in one cell
	var uid: int
	var kind: Kind
	var data: PackedFloat32Array
	var ids: PackedInt32Array      # each tree's index in its streamed block
	var proto: String
	var n := 0
	var top := 1.0        # the largest scale
	var least := 9.0      # the smallest
	var box: AABB         # the feet, padded by the crown


class Cell:
	var box: AABB
	var tall := SHADE_H   # m: how far up its shadows start
	var d := 0.0          # m from the camera to its box, at the last gathering
	var leafy := false    # and whether some of its shadows fell near enough to show their leaves
	var beds: Array[Bed] = []


class Tile:               # what one streamed chunk brought
	var box: AABB
	var cells: Dictionary = {}


var _root: Node3D
var _look: Script
var _tier := 0
var _quality := "high"
var _ranges := {"tree": 900.0, "plant": 300.0, "shade": 170.0, "lit": INF}   # lit: m, where the sun's shadow maps end
var _tiles := {}
var _kinds := {}
var _uid := 0
var _at := Vector3.INF
var _planes := Projection.IDENTITY
var _sun := Vector3.UP
var _dirty := true
var _force := false
var stats := {"us": 0, "us_all": 0, "sent": 0, "gathers": 0}


func setup(root: Node3D, look: Script, quality: String, ranges: Dictionary) -> void:
	_root = root
	_look = look
	_quality = quality
	_tier = 1 if quality == "low" else 2 if quality == "med" else 3
	_ranges.merge(ranges, true)


## Whether a prototype of the bake is drawn here. A place's own tree comes as two prototypes, stem and crown on the
## same spots: the crown's brings the whole tree and the stem's is dropped (mute).
func takes(proto: String) -> bool:
	return _look != null and TreeKit.species_of(proto) != ""


static func mute(row: Dictionary) -> bool:
	if not str(row.get("id", "")).begins_with("im_siteTree_"):
		return false
	for pr in row.get("parts", []):
		if pr.get("card", false):
			return false
	return true


## A block of `buf` (STRIDE floats per tree) under `key`; ids = the trees' stream indices when some were left out.
func add(key: String, proto: String, buf: PackedFloat32Array, ids := PackedInt32Array(), far := 1.0) -> AABB:
	return hang(key, proto, pack(proto, buf, ids), far)


## How far a crown reaches beyond its foot (m, at a scale of 1).
static func _pad(species: String) -> float:
	var r := TreeKit.row(species)
	return maxf(float(r.R[0]), float(r.R[2])) + (1.2 if float(r.trunkR) > 0.0 else 0.3)


## The block's trees sorted into cells, on any thread: Vector2i -> Bed, for hang().
static func pack(proto: String, buf: PackedFloat32Array, ids := PackedInt32Array()) -> Dictionary:
	var species := TreeKit.species_of(proto)
	TreeKit.prepare(species)
	var pad := _pad(species)
	var height := float(TreeKit.row(species).height)
	var site := proto.begins_with("im_siteTree_")
	var beds := {}
	for i in buf.size() / STRIDE:
		var a := i * STRIDE
		var foot := Vector3(buf[a + 3], buf[a + 7], buf[a + 11])
		var at := Vector2i(floori(foot.x / CELL), floori(foot.z / CELL))
		var bed: Bed = beds.get(at)
		if bed == null:
			bed = Bed.new()
			bed.proto = proto
			bed.box = AABB(foot, Vector3.ZERO)
			beds[at] = bed
		var row := buf.slice(a, a + STRIDE)
		if site:   # their leaf tint travels in the last four (Look.site_tree_tints); the kit reads it as the forest's
			var own := row[19] > 0.5
			row[12] = row[16] if own else TreeKit.SITE_TINT.x
			row[13] = row[17] if own else TreeKit.SITE_TINT.y
			row[14] = row[18] if own else TreeKit.SITE_TINT.z
			row[16] = 1.0
			row[17] = 1.0
			row[18] = 1.0
		else:
			var leaf := TreeKit.leaf(species, foot.x, foot.z, Vector3(row[12], row[13], row[14]))
			row[12] = leaf.x
			row[13] = leaf.y
			row[14] = leaf.z
		bed.data.append_array(row)
		bed.ids.append(ids[i] if not ids.is_empty() else i)
		bed.n += 1
		var grown := Vector3(row[1], row[5], row[9]).length()
		bed.top = maxf(bed.top, grown)
		bed.least = minf(bed.least, grown)
		bed.box = bed.box.expand(foot)
	for bed: Bed in beds.values():
		var wide := pad * bed.top
		bed.box = AABB(bed.box.position - Vector3(wide, 1.0, wide), bed.box.size + Vector3(wide * 2.0, 1.0 + height * bed.top, wide * 2.0))
	return beds


func hang(key: String, proto: String, beds: Dictionary, far := 1.0) -> AABB:
	var k := _kind(proto, far)
	var tile: Tile = _tiles.get(key)
	if tile == null:
		tile = Tile.new()
		_tiles[key] = tile
	var out := AABB()
	for at: Vector2i in beds:
		var bed: Bed = beds[at]
		_uid += 1
		bed.uid = _uid
		bed.kind = k
		var cell: Cell = tile.cells.get(at)
		if cell == null:
			cell = Cell.new()
			cell.box = bed.box
			tile.cells[at] = cell
		cell.beds.append(bed)
		cell.box = cell.box.merge(bed.box)
		cell.tall = maxf(cell.tall, float(TreeKit.row(k.species).height) * bed.top * 0.8 if TreeKit.stature(k.species) > 1.0 else 0.0)
		out = bed.box if out.size == Vector3.ZERO else out.merge(bed.box)
	tile.box = out if tile.box.size == Vector3.ZERO else tile.box.merge(out)
	_dirty = true
	return out


func drop(key: String) -> void:
	if _tiles.erase(key):
		_dirty = true


## One tree's row changed (felled: a scale of nothing; charred: other tints).
func change(key: String, proto: String, index: int, xf: Transform3D, tint = null, land = null) -> bool:
	var tile: Tile = _tiles.get(key)
	if tile == null:
		return false
	for cell: Cell in tile.cells.values():
		for bed: Bed in cell.beds:
			if bed.proto != proto:
				continue
			var i := bed.ids.find(index)
			if i < 0:
				continue
			var a := i * STRIDE
			var b := xf.basis
			var row := [b.x.x, b.y.x, b.z.x, xf.origin.x, b.x.y, b.y.y, b.z.y, xf.origin.y, b.x.z, b.y.z, b.z.z, xf.origin.z]
			for j in 12:
				bed.data[a + j] = row[j]
			if tint is Color:
				for j in 4:
					bed.data[a + 12 + j] = tint[j]
			if land is Color:
				for j in 4:
					bed.data[a + 16 + j] = land[j]
			_dirty = true
			_force = true
			return true
	return false


## The tree `index` of a streamed block as it is drawn now: {xf, tint, land}, or {} when it is not here.
func tree(key: String, proto: String, index: int) -> Dictionary:
	var tile: Tile = _tiles.get(key)
	if tile == null:
		return {}
	for cell: Cell in tile.cells.values():
		for bed: Bed in cell.beds:
			var i := bed.ids.find(index) if bed.proto == proto else -1
			if i >= 0:
				var d := bed.data.slice(i * STRIDE, (i + 1) * STRIDE)
				return {"xf": Transform3D(Basis(Vector3(d[0], d[4], d[8]), Vector3(d[1], d[5], d[9]), Vector3(d[2], d[6], d[10])), Vector3(d[3], d[7], d[11])),
					"tint": Color(d[12], d[13], d[14], d[15]), "land": Color(d[16], d[17], d[18], d[19])}
	return {}


## The close body of a species, for one tree that leaves the wood (a fall, a rewind): [[mesh, material], ...].
func body(proto: String) -> Array:
	var species := TreeKit.species_of(proto)
	var season := _season(species)
	var out := []
	for tier in ["near", "wood"]:
		if TreeKit.has_tier(species, tier):
			var m := TreeKit.crown(species, 1, _look, season[0], season[1], _quality) if tier == "near" else TreeKit.wood(species, _look, true)
			m.set_shader_parameter("reach", 1e6 if tier == "near" else 0.0)
			out.append([TreeKit.mesh(species, tier), m])
	return out


## One tree that stands for itself, outside the streamed woods (bake_fixes.gd `trees`): its close body at every distance and
## the shadow the woods' trees throw. `at` in its parent's frame, `foot` on the island, hue 0..1 as in the plan of the woods.
func lone(proto: String, at: Transform3D, foot: Vector3, hue: float) -> Node3D:
	var species := TreeKit.species_of(proto)
	var leaf := TreeKit.leaf(species, foot.x, foot.z, Vector3(0.14 + 0.16 * hue, 0.34 + 0.12 * hue, 0.10))
	var season := _season(species)
	var root := Node3D.new()
	root.name = "Lone_" + species
	for part: Array in body(proto) + [[TreeKit.mesh(species, "shade"), TreeKit.shade(species, false, season[0], _look)]]:
		var one := MultiMesh.new()
		one.transform_format = MultiMesh.TRANSFORM_3D
		one.use_colors = true
		one.use_custom_data = true
		one.mesh = part[0]
		one.instance_count = 1
		one.set_instance_transform(0, at)
		one.set_instance_color(0, Color(leaf.x, leaf.y, leaf.z, 0.0))
		one.set_instance_custom_data(0, Color(1.0, 1.0, 1.0, 0.0))
		var view := MultiMeshInstance3D.new()
		view.multimesh = one
		view.material_override = part[1]
		view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY if root.get_child_count() == 2 else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		view.layers = preload("res://systems/world/room_portal.gd").GARDEN
		root.add_child(view)
	return root


static func _season(species: String) -> Array:
	var r := TreeKit.row(species)
	if r.get("evergreen", false):
		return [1, 0.0]
	if float(r.get("trunkR", 0.0)) <= 0.0:
		return [3, 0.4]
	return [2, 0.0 if species == "birch" or species.begins_with("ginkgo") else 1.0 if species.begins_with("maple") else 0.5]


func _kind(proto: String, far: float) -> Kind:
	var species := TreeKit.species_of(proto)
	var id := species + ("" if far == 1.0 else "@%d" % int(far * 10.0))
	if _kinds.has(id):
		return _kinds[id]
	var r := TreeKit.row(species)
	var k := Kind.new()
	k.id = id
	k.species = species
	k.tree = float(r.trunkR) > 0.0
	k.thin = TreeKit.THIN.get(_quality, TreeKit.THIN.high) * (TreeKit.stature(species) if k.tree else 0.42)
	k.few = Vector2(k.thin.y * 1.75, k.thin.y * 2.3)
	k.end = (float(_ranges.tree) * TreeKit.stature(species) if k.tree else float(_ranges.plant)) * far
	if _tier > 1:
		k.reach = (clampf(23.0 + maxf(float(r.R[0]), float(r.R[2])) * 1.62, 25.0, 68.0) if k.tree else 16.0) * (0.74 if _tier == 2 else 1.0)
	var season := _season(species)
	for i in TIERS.size():
		var name: String = TIERS[i]
		var t := Tier.new()
		k.tiers.append(t)
		if not TreeKit.has_tier(species, name) or (k.reach <= 0.0 and i <= WOOD) or (i >= SHADE and not k.tree):
			continue
		var m: ShaderMaterial
		if i == WOOD or i == TRUNK:
			m = TreeKit.wood(species, _look, i == WOOD)
			m.set_shader_parameter("reach", k.reach)
			if i == TRUNK:
				m.set_shader_parameter("thin", k.thin)
		elif i >= SHADE:
			m = TreeKit.shade(species, i == SHADE_FAR, season[0], _look)
		else:
			m = TreeKit.crown(species, [1, 0, 0, 0, 2, 3, 2][i], _look, season[0], season[1], _quality, i == FAR_OUT)
			m.set_shader_parameter("reach", k.reach)
			m.set_shader_parameter("thin", k.thin)
			m.set_shader_parameter("few", k.few)
			m.set_shader_parameter("vanish", Vector2(k.end * 0.82, k.end))
		t.mm = MultiMesh.new()
		t.mm.transform_format = MultiMesh.TRANSFORM_3D
		t.mm.use_colors = true
		t.mm.use_custom_data = true
		t.mm.mesh = TreeKit.mesh(species, name)
		m.set_shader_parameter("ball", TreeKit.ball(t.mm.mesh))
		t.view = MultiMeshInstance3D.new()
		t.view.name = "Grove_%s_%s" % [id.replace("@", "_"), name]
		t.view.multimesh = t.mm
		t.view.material_override = m
		t.view.visible = false
		t.view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY if i >= SHADE else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		# the close bodies stay out of the water's mirror; the common ones fill in there (their shaders know the pass)
		t.view.layers = 1 << 17 if i <= WOOD else preload("res://systems/world/room_portal.gd").GARDEN
		_root.add_child(t.view)
	_kinds[id] = k
	return k


static func _turned(a: Vector4, b: Vector4) -> bool:
	return Vector3(a.x, a.y, a.z).distance_squared_to(Vector3(b.x, b.y, b.z)) > TURN


static func _out(box: AABB, plane: Vector4, slack: float) -> bool:
	var dir := Vector3(plane.x, plane.y, plane.z)
	return box.get_support(dir).dot(dir) + plane.w < -slack


## Gather for a camera at p. planes = its left, right, top and bottom planes, inward normals (world._cast_view). The top
## plane is left out: a wood above the frame still stands in the water's mirror.
func follow(p: Vector3, planes := Projection.IDENTITY, sun := Vector3.UP) -> void:
	if _look == null:
		return
	var open := planes == Projection.IDENTITY
	if not _dirty and p.distance_squared_to(_at) < STEP * STEP and sun.dot(_sun) > 0.9997 \
			and not (_turned(planes.x, _planes.x) or _turned(planes.y, _planes.y) or _turned(planes.w, _planes.w)):
		return
	var t0 := Time.get_ticks_usec()
	_dirty = false
	_at = p
	_planes = planes
	_sun = sun
	for k: Kind in _kinds.values():
		for t in k.tiers:
			t.start()
	var side_l := planes.x
	var side_r := planes.y
	var low := planes.w
	var reach_shade: float = _ranges.shade
	var fall := Vector3(-sun.x, 0.0, -sun.z) / maxf(sun.y, 0.16)   # how far a shadow reaches for each metre of height
	var seen_cells: Array[Cell] = []
	var seen_keys := PackedInt64Array()   # distance or height towards the sun above the cell's place in the list
	var shade_cells: Array[Cell] = []
	var shade_keys := PackedInt64Array()
	for tile: Tile in _tiles.values():
		var td := p.distance_to(p.clamp(tile.box.position, tile.box.end))
		var tile_in := open or not (_out(tile.box, side_l, 5.0) or _out(tile.box, side_r, 5.0) or _out(tile.box, low, 5.0))
		if not tile_in and td > reach_shade:
			continue
		for cell: Cell in tile.cells.values():
			var box := cell.box
			var d := p.distance_to(p.clamp(box.position, box.end))
			# slack: how far the view may move or turn before the next gathering
			var slack := STEP + 0.055 * minf(d + CELL, 400.0)
			var seen := tile_in and (open or not (_out(box, side_l, slack) or _out(box, side_r, slack) or _out(box, low, slack)))
			var shades := reach_shade > 0.0 and d < reach_shade
			if shades:
				var swept := box.merge(AABB(box.position + fall * cell.tall, box.size))
				shades = seen or open or not (_out(swept, side_l, slack) or _out(swept, side_r, slack) or _out(swept, low, slack))
				cell.leafy = p.distance_to(p.clamp(swept.position, swept.end)) < LEAFY
			if seen:
				cell.d = d
				seen_keys.append(int(d / 24.0) << 32 | seen_cells.size())
				seen_cells.append(cell)
			if shades:
				shade_keys.append(int(4096.0 - box.get_center().dot(sun) / 8.0) << 32 | shade_cells.size())
				shade_cells.append(cell)
	seen_keys.sort()
	shade_keys.sort()
	var lit: float = _ranges.lit + STEP
	for key in shade_keys:
		if not shade_cells[key & 0xffffffff].leafy:
			for bed in shade_cells[key & 0xffffffff].beds:
				if bed.kind.tree:
					bed.kind.tiers[SHADE_FAR].add(bed)
	for key in shade_keys:
		if shade_cells[key & 0xffffffff].leafy:
			for bed in shade_cells[key & 0xffffffff].beds:
				if bed.kind.tree:
					_shades(bed, p, fall)
	for key in seen_keys:
		var cell := seen_cells[key & 0xffffffff]
		var d := cell.d
		var away := ((p - cell.box.get_center()).abs() + cell.box.size * 0.5).length()   # to its farthest corner
		for bed in cell.beds:
			var k := bed.kind
			if d > k.end:
				continue
			var size := clampf(bed.top, 0.75, 2.2)
			if d < k.reach + STEP:
				_close(k, bed, p)
			if d < k.thin.y * size:
				k.tiers[MID].add(bed)
				if k.tree:
					k.tiers[TRUNK].add(bed)
				continue
			# from the far body to the smallest each tree changes at a distance of its own size (crown_body.gdshaderinc, few): while
			# some of the bed have and some have not, it stands in both lists, or the small ones would be gone in between
			if d < k.few.y * size or not k.tree:
				k.tiers[FAR_OUT if d > lit else FAR].add(bed)
			if k.tree and away > k.few.x * clampf(bed.least, 0.75, 2.2):
				k.tiers[SPECK].add(bed)
	stats.us = Time.get_ticks_usec() - t0
	stats.sent = 0
	for k: Kind in _kinds.values():
		for t in k.tiers:
			if t.view and t.flush(_force):
				stats.sent += 1
	_force = false
	stats.us_all = Time.get_ticks_usec() - t0
	stats.gathers += 1


## The trees of a bed whose shadows may fall near the camera (the ground between the foot and the tip's shadow, as wide
## as the crown) and the others.
func _shades(bed: Bed, p: Vector3, fall: Vector3) -> void:
	var data := bed.data
	var r := TreeKit.row(bed.kind.species)
	var tall := float(r.height)
	var wide := LEAFY + maxf(float(r.R[0]), float(r.R[2])) * bed.top + STEP
	var way := Vector2(fall.x, fall.z)
	var steep := maxf(way.length_squared(), 1e-6)
	var near := bed.kind.tiers[SHADE]
	var off := bed.kind.tiers[SHADE_FAR]
	for i in bed.n:
		var a := i * STRIDE
		var to := Vector2(p.x - data[a + 3], p.z - data[a + 11])
		var along := way * clampf(to.dot(way) / steep, 0.0, tall * data[a + 5])
		(near if to.distance_squared_to(along) < wide * wide else off).add_one(bed, i)


func _close(k: Kind, bed: Bed, p: Vector3) -> void:
	var data := bed.data
	var r2 := (k.reach + STEP) * (k.reach + STEP)
	for i in bed.n:
		var a := i * STRIDE
		var up := Vector3(data[a + 1], data[a + 5], data[a + 9])
		var dx := data[a + 3] - p.x
		var dy := (data[a + 7] - p.y) / clampf(up.length(), 1.0, 2.35)   # botanical_lod.gdshaderinc
		var dz := data[a + 11] - p.z
		if dx * dx + dy * dy + dz * dz < r2 and up.length_squared() > 1e-5:
			k.tiers[NEAR].add_one(bed, i)
			if k.tree:
				k.tiers[WOOD].add_one(bed, i)


## Numbers for the debug overlay and the tests: tier name -> trees drawn.
func count() -> Dictionary:
	var out := {}
	for i in TIERS.size():
		out[TIERS[i]] = 0
		for k: Kind in _kinds.values():
			if k.tiers[i].view:
				out[TIERS[i]] += k.tiers[i].n
	return out
