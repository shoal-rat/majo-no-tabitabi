extends RefCounted
## Detail is owned by LOD 0 terrain. Keep immutable, compressed 256 m slices
## of the two maps used by the grass. Workers never touch textures or nodes.
## What grows is the land's (data/map/lands.json `plants`, systems/world/lands.gd): the shares of its open ground, and how
## much of it they cover; colonies of one kind follow the noise, the flowering kinds the flower drifts of the grass.
const Plants := preload("res://systems/world/field_plants.gd")
const Lands := preload("res://systems/world/lands.gd")
const SURFACE := preload("res://render/understory.gdshader")
const COUNT := 128
const KINDS := ["herbs", "bracken", "rush", "thrift", "scree", "spires", "heath", "gorse", "plume", "cotton", "cushion", "iris", "toadstool"]
const NAMES := ["Herbs", "Bracken", "Reeds", "SeaPinks", "Shingle", "Foxgloves", "Heath", "Gorse", "FeatherGrass", "CottonGrass", "Cushions", "Irises", "Toadstools"]
const TYPES := 13
const HERBS := 0
const BRACKEN := 1
const RUSH := 2
const THRIFT := 3
const SCREE := 4
const SPIRES := 5
const HEATH := 6
const CUSHION := 10
const IRIS := 11
const TOADSTOOL := 12
const IN_DRIFTS := [HERBS, SPIRES, HEATH, IRIS]
const BINS := 8          # a side of a tile: one draw per kind and 32 m square, so little is drawn past the reach or the view ..
const COMMON := 400      # .. where a tile has this many plants of the kind; the scarcer ones go in squares of 64 m
const CLOSE := 12.0      # the full mesh once the camera is within this (m) of a square, the plain one from there on
const LAYER := "Understory"
var _surfaces := []
var _taken: Array[Vector3] = []      # x, z, r²: ground that something stands on now and then (_stood_on)
var _material: ShaderMaterial
var _fields: Array[PackedByteArray] = []
var _wood: Array[PackedByteArray] = []
var _tier := 0
var _sets: Array[PackedFloat32Array] = []   # per land: the running sum of its kinds' shares
var _cover := PackedFloat32Array()          # per land: share of the open cells that hold a plant


func setup(quality: String) -> void:
	_tier = 1 if quality == "low" else 2 if quality == "med" else 3
	Lands.publish()
	_sets.clear()
	_cover.clear()
	for land: Dictionary in Lands.table:
		var plants: Dictionary = land.plants
		var sum := 0.0
		var set := PackedFloat32Array()
		for kind: String in KINDS:
			sum += float(plants.get(kind, 0.0))
			set.append(sum)
		_sets.append(set)
		_cover.append(float(plants.cover))
	_material = ShaderMaterial.new()
	_material.shader = SURFACE
	_material.set_shader_parameter("look_noise", preload("res://render/tex/noise4.png"))
	_material.set_shader_parameter("reach", 28.0 if _tier == 1 else 49.0 if _tier == 2 else 76.0)
	for i in TYPES:
		_surfaces.append(Plants.new().make(i))
	_stood_on()


## The pedlar's waysides, the wells and the hour plates (data/shops.json, arts_sources.json), the fires beside the road and
## the ground that feet keep bare (data/regions.json): nothing grows up through them.
func _stood_on() -> void:
	_taken.clear()
	var toby: Dictionary = G.data("shops", {}).get("pedlar", {})
	for s: Dictionary in toby.get("stops", []):
		var wagon := Transform3D(Basis(Vector3.UP, s.yaw), Vector3(s.x, 0, s.z))
		for p: Array in toby.get("plot", []):
			var c := wagon * Vector3(p[0], 0, p[1])
			_taken.append(Vector3(c.x, c.z, p[2] ** 2))
	var arts: Dictionary = G.data("arts_sources", {})
	for s: Dictionary in arts.get("wells", []) + arts.get("dials", []):
		_taken.append(Vector3(s.x, s.z, (float(s.get("r", 1.0)) + 1.4) ** 2))
	for r in G.data("regions", {}).values():
		if r is Dictionary and r.get("script") == "fireside":
			_taken.append(Vector3(r.site[0] + 1.4 * cos(r.yaw), r.site[1] - 1.4 * sin(r.yaw), 4.1 ** 2))
		for c: Array in r.get("bare", []) if r is Dictionary else []:
			var p := Basis(Vector3.UP, float(r.get("yaw", 0.0))) * Vector3(c[0], 0, c[1])
			_taken.append(Vector3(r.site[0] + p.x, r.site[1] + p.z, float(c[2]) ** 2))


static func _on(taken: Array[Vector3], x: float, z: float) -> bool:
	for p in taken:
		if (x - p.x) ** 2 + (z - p.y) ** 2 < p.z:
			return true
	return false


func index_map(img: Image, woodland: bool) -> void:
	if not _tier or img.get_size() != Vector2i(2560, 2560):
		return
	var layer := _wood if woodland else _fields
	layer.clear()
	for j in 20:
		for i in 20:
			var bytes := img.get_region(Rect2i(i * COUNT, j * COUNT, COUNT, COUNT)).get_data()
			layer.append(bytes.compress(FileAccess.COMPRESSION_FASTLZ))


## The land's plant for (x, z): one kind to a colony some 20-40 m across, with a few of the land's others among it.
## r: the cell's own number 0..1.
func species(land: int, x: float, z: float, r: float) -> int:
	if land < 0 or _sets.is_empty():
		return HERBS
	var set := _sets[land]
	var pick := fposmod(1.7 * Lands.noise(x / 134.0 + 0.6, z / 134.0 + 0.1, 0) + 0.28 * r, 1.0) * set[TYPES - 1]
	for k in TYPES:
		if pick < set[k]:
			return k
	return HERBS


# The cell's four heights also describe the actual pair of triangles.
# Reject a dug hole, steep overhang or submerged root, even after a flood.
func scatter(i: int, j: int, vertices: PackedVector3Array) -> Array:
	if not _tier or _fields.is_empty() or _wood.is_empty():
		return []
	var k := j * 20 + i
	var data := _fields[k].decompress(COUNT * COUNT * 8, FileAccess.COMPRESSION_FASTLZ)
	var woods := _wood[k].decompress(COUNT * COUNT, FileAccess.COMPRESSION_FASTLZ)
	if data.is_empty() or woods.is_empty():
		return []
	var batches: Array[PackedFloat32Array] = []
	for _t in TYPES * BINS * BINS:
		batches.append(PackedFloat32Array())
	var rng := RandomNumberGenerator.new()
	rng.seed = k * 73547 + 721
	var off_x := i * 256 - 2560
	var off_z := j * 256 - 2560
	var taken := _taken.filter(func(p): return absf(p.x - off_x - 128) < 134.0 and absf(p.y - off_z - 128) < 134.0)
	for v in COUNT:
		var z := off_z + v * 2 + 1
		for u in COUNT:
			var cell := v * COUNT + u
			var chance := rng.randf()
			if chance > (0.56 if _tier == 3 else 0.32 if _tier == 2 else 0.074):
				continue
			var x := off_x + u * 2 + 1
			var q := cell + v
			var y := vertices[q].y
			if y < -1.0 or y > 240.0:
				continue
			var addr := cell * 8
			var path := data.decode_half(addr + 2)
			if path < 1.62 or data.decode_half(addr + 6) > 0.13:
				continue
			var river := data.decode_half(addr + 4)
			var shade := woods[cell]
			var shore := y < 4.6
			var open := path > 4.9 and shade <= 92 and river >= 17.0 and not shore
			var land := -1
			if open:
				land = Lands.at(x, z, float((cell * 97) & 255) / 255.0)
				if land < 0 or chance > 1.7 * _cover[land]:
					continue
			elif Lands.bare(x, z):                       # no shore flowers on sand, clay or ice
				continue
			# Town squares, rooms, paddy plots and authored flower beds.
			if (absi(x + 2157) < 238 and absi(z + 609) < 163) or (absi(x + 1250) < 42 and absi(z - 420) < 42):
				continue
			if absi(x - 2055) < 7 and absi(z + 34) < 8:
				continue
			if (x - 2220) ** 2 + (z - 50) ** 2 < 170 * 170 and (path > 3.4 or (x - 2220) ** 2 + (z - 50) ** 2 < 64 * 64):
				continue
			if (x + 1330) ** 2 + (z - 255) ** 2 < 65 * 65 or (x - 2100) ** 2 + (z + 84) ** 2 < 13 * 13:
				continue
			if not taken.is_empty() and _on(taken, x, z):
				continue
			var dx := vertices[q + 1].y - y
			var dz := vertices[q + 129].y - y
			var bend := vertices[q + 130].y - y - dx - dz
			if absf(bend) > 0.62 or maxf(absf(dx), absf(dz)) > 1.38:
				continue
			var pool := sin(x * 0.23 + sin(z * 0.43)) + sin(z * 0.56 + x * 0.16) * 0.71
			var kind := -1
			var size := 1.0
			if shore or river < 11.8:
				if y < 0.98 and river < 18.0 and chance < 0.35 + 0.15 * pool:
					kind = SCREE
					size = 1.67 + 0.37 * pool
				elif y < 1.65 and river > 18.0 and chance < 0.12 + pool * 0.073:
					kind = SCREE
				elif river < 15.0 and chance < 0.11 + pool * 0.135:
					kind = RUSH if pool > 0.3 or cell % 3 else IRIS
				elif y > 1.54 and chance < 0.125 + pool * 0.16:
					kind = THRIFT
			elif path < 4.9 and chance < 0.24 + pool * 0.20:
				kind = SCREE if pool < -0.35 or path < 1.95 else species(Lands.at(x, z), x, z, chance * 4.0)
				size = clampf((path - 1.0) * 0.72, 0.44, 1.05)
			elif shade > 92 and chance < (0.114 + pool * 0.109) * float(shade) / 162.0:
				kind = SCREE if pool <= -0.39 else TOADSTOOL if cell % 7 == 0 else BRACKEN
				size = 1.18
			elif river < 17.0 and chance < 0.038 + pool * 0.057:
				kind = RUSH
			elif open:
				kind = species(land, x, z, fposmod(chance * 97.0, 1.0))
				var here := Lands.drift(x, z) if kind in IN_DRIFTS else clampf(0.5 + 0.45 * pool, 0.0, 1.0)
				if chance > _cover[land] * (0.12 + 1.58 * here):
					continue
				if maxf(absf(dx), absf(dz)) > 0.85 and kind != HEATH and kind != CUSHION:
					kind = SCREE
				size = 0.85 + 0.3 * here
			if kind < 0 or (y > 157.0 and kind != CUSHION and kind != SCREE and kind != HEATH):
				continue
			# Jitter inside the cell. No additional RNG calls in this branch:
			# a local edit cannot reshuffle the rest of the hillside.
			var h := (x * 371 + z * 107 + cell * 89 + cell * cell * 31) & 1023
			var a := 0.5 + (float(h & 31) / 31.0 - 0.5) * 0.51
			var b := 0.5 + (float(h >> 5) / 31.0 - 0.5) * 0.51
			y += a * dx + b * dz + maxf(0, a + b - 1.0) * bend
			if y < (-0.12 if kind == SCREE else 0.07) or absf(y - data.decode_half(addr)) > 0.91:
				continue
			var at := Vector3((u + a) * 2.0 - COUNT, y - 0.052, (v + b) * 2.0 - COUNT)
			var n := Vector3(-dx, 2.0, -dz).normalized()
			var yaw := TAU * float((h * 573) & 1023) / 1024.0
			size *= 0.81 + float((h * 131) & 1023) * 0.00053
			var basis := Basis(Quaternion(Vector3.UP, n)) * Basis(Vector3.UP, yaw)
			var rot := basis.scaled(Vector3.ONE * size)
			var bin := kind + TYPES * ((u >> 4) + BINS * (v >> 4))
			batches[bin].append_array(PackedFloat32Array([
				rot.x.x, rot.y.x, rot.z.x, at.x, rot.x.y, rot.y.y, rot.z.y, at.y,
				rot.x.z, rot.y.z, rot.z.z, at.z]))
	for kind in TYPES:
		var floats := 0
		for bin in range(kind, batches.size(), TYPES):
			floats += batches[bin].size()
		if floats < COMMON * 12:
			for square in BINS * BINS:
				if square & 1 or square & BINS:
					batches[kind + TYPES * (square & ~(BINS + 1))].append_array(batches[kind + TYPES * square])
					batches[kind + TYPES * square] = PackedFloat32Array()
	return batches


func attach(tile: MeshInstance3D, groups: Array) -> void:
	var old := tile.get_node_or_null(NodePath(LAYER))
	if old:
		tile.remove_child(old)
		old.queue_free()
	var layer: Node3D
	for bin in groups.size():
		var k := bin % TYPES
		var batch: PackedFloat32Array = groups[bin]
		if batch.is_empty():
			continue
		if not layer:
			layer = Node3D.new()
			layer.name = LAYER
			tile.add_child(layer)
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = _surfaces[k]
		mm.instance_count = int(batch.size() / 12.0)
		mm.buffer = batch
		var m := MultiMeshInstance3D.new()
		m.multimesh = mm
		m.name = NAMES[k] + str(bin)
		m.material_override = _material
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var box := mm.get_aabb()
		m.custom_aabb = box.grow(CLOSE)   # (the engine takes the full mesh when the camera is inside this box)
		m.visibility_range_end = (31.0 if _tier == 1 else 52.0 if _tier == 2 else 80.0) + box.size.length() * 0.5
		layer.add_child(m)
