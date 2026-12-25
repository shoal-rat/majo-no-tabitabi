extends RefCounted
## The land map (docs/systems/lands.md): data/map/lands.bin follows the table in lands.json, every land stands at its
## places and none rules the island, borders are blends, flowers gather in drifts, each land grows its own small plants.

const Lands := preload("res://systems/world/lands.gd")
const Understory := preload("res://systems/world/understory.gd")
const FieldPlants := preload("res://systems/world/field_plants.gd")

var _raw := PackedByteArray()
var _n := 0


# One texel of the file, 0..1.
func _tap(layer: int, cell: int) -> Color:
	var k := (layer * _n * _n + cell) * 4
	return Color(_raw[k] / 255.0, _raw[k + 1] / 255.0, _raw[k + 2] / 255.0, _raw[k + 3] / 255.0)


# How far a colour in the file is from the table's (there as the square root of linear light).
func _off(at: Color, hex: String) -> float:
	var c := Color.html(hex).srgb_to_linear()
	return maxf(maxf(absf(at.r - sqrt(c.r)), absf(at.g - sqrt(c.g))), absf(at.b - sqrt(c.b)))


func _file(t) -> void:
	var stale := []
	var met := {}
	for cell in _n * _n:
		var own := _raw[cell * 4]
		if _raw[cell * 4 + 2] < 255 or met.has(own):      # (a full share: no other land reaches in)
			continue
		met[own] = true
		var land: Dictionary = Lands.table[own]
		var worst := 0.0
		for pair in [[1, land.ground], [2, land.second], [3, land.rock], [4, land.tip], [6, land.flowers.a], [7, land.flowers.b]]:
			worst = maxf(worst, _off(_tap(pair[0], cell), pair[1]))
		worst = maxf(worst, absf(_tap(0, cell).a * 2.0 - float(land.grass.height)))
		worst = maxf(worst, absf(_tap(5, cell).b - float(land.grass.dry)))
		if worst > 0.006:
			stale.append("%s %.3f" % [land.id, worst])
	t.eq(met.size(), Lands.table.size(), "every land has ground of its own")
	t.eq(stale, [], "lands.bin follows lands.json (regenerate: node tools/map/gen-lands.mjs)")


func _places(t, w) -> void:
	var lost := []
	for land: Dictionary in Lands.table:
		if not land.at.any(func(p): return Lands.id_at(p[0], p[1]) == land.id):
			lost.append(land.id)
	t.eq(lost, [], "every land stands at a place of its own")
	t.eq([Lands.id_at(2220.0, 50.0), Lands.id_at(-2157.0, -609.0)], ["home", "home"], "the hometown and the City of Magic keep the home meadow")
	var area := {}
	var dry := 0
	for j in _n:
		for i in _n:
			var x := (i + 0.5) * 5120.0 / _n - 2560.0
			var z := (j + 0.5) * 5120.0 / _n - 2560.0
			if w.height_at(x, z) > 0.5:
				dry += 1
				var id: String = Lands.id_at(x, z)
				area[id] = int(area.get(id, 0)) + 1
	var most: int = area.values().max()
	var least: int = area.values().min()
	print("  [lands] %% of the dry ground: %s" % str(area.keys().map(func(k): return "%s %.1f" % [k, 100.0 * area[k] / dry])))
	t.ok(most < 0.2 * dry, "no land covers a fifth of the island (%.1f %%)" % (100.0 * most / dry))
	t.ok(least > 0.004 * dry, "none is a mere spot (%.2f %%)" % (100.0 * least / dry))


# Along a border the ground changes over ~70 m, and in the scatterers' eyes the two lands mix.
func _borders(t) -> void:
	var step := 0.0
	var range_k := 0.0
	for j in _n:
		for i in range(1, _n):
			var a := _tap(1, j * _n + i - 1)
			var b := _tap(1, j * _n + i)
			step = maxf(step, maxf(maxf(absf(a.r - b.r), absf(a.g - b.g)), absf(a.b - b.b)))
	for land: Dictionary in Lands.table:
		range_k = maxf(range_k, _off(Color(0.0, 0.0, 0.0), land.ground))
	t.ok(step < 0.45 * range_k, "no ground colour jumps from one texel to the next (%.2f of %.2f)" % [step, range_k])
	var x := -2500.0
	while x < 2500.0 and Lands.at(x, 0.0, 0.0) == Lands.at(x, 0.0, 1.0):
		x += 5.0
	t.ok(x < 2500.0, "at a border the neighbour's plants come up too")


func _drifts(t) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	for id in ["heather", "vale", "hay"]:
		var land: Dictionary = Lands.table.filter(func(l): return l.id == id)[0]
		var inside := 0
		var edge := 0
		var n := 0
		for k in 60000:
			var x := rng.randf_range(-2400.0, 2400.0)
			var z := rng.randf_range(-1500.0, 1000.0)
			if Lands.id_at(x, z) != id:
				continue
			var d := Lands.drift(x, z)
			n += 1
			inside += 1 if d > 0.0 else 0
			edge += 1 if d > 0.0 and d < 0.35 else 0
		var share := float(inside) / n
		t.ok(absf(share - float(land.flowers.cover)) < 0.13, "%s: drifts on %.2f of the ground, the table asks %.2f" % [id, share, land.flowers.cover])
		t.ok(edge < 0.75 * inside, "%s: most of a drift is flowers, not its thin rim" % id)
	# The bake's single flowers: same rows, those outside the drifts gone, the rest of the land's own colour.
	var rows := PackedFloat32Array()
	for k in 400:
		rows.append_array([1.0, 0, 0, -700.0 + 7.0 * (k % 20), 0, 1.0, 0, 20.0, 0, 0, 1.0, 400.0 + 7.0 * (k / 20), 0.5, 0.5, 0.5, 1.0])
	var got := Lands.gather(rows.duplicate(), 16)
	var kept := 0
	var tinted := true
	for o in range(0, got.size(), 16):
		if got[o] == 0.0:
			continue
		kept += 1
		tinted = tinted and Vector3(got[o + 12], got[o + 13], got[o + 14]).distance_to(Vector3(0.5, 0.5, 0.5)) > 0.05
	t.ok(got.size() == rows.size() and kept > 20 and kept < 320, "the baked flowers gather in the drifts, their rows stay (%d of 400)" % kept)
	t.ok(tinted, "... in the land's own colours")


func _plants(t, w) -> void:
	var U = Understory.new()
	U.setup("high")
	var wrong := []
	for k in Lands.table.size():
		var land: Dictionary = Lands.table[k]
		var seen := {}
		for i in 900:
			var kind: String = Understory.KINDS[U.species(k, 37.0 * (i % 30), 41.0 * (i / 30), fposmod(i * 0.618, 1.0))]
			seen[kind] = int(seen.get(kind, 0)) + 1
		for kind in seen:
			if not land.plants.has(kind):
				wrong.append("%s in %s" % [kind, land.id])
		for kind in land.plants:
			if kind != "cover" and not seen.has(kind) and float(land.plants[kind]) >= 0.1:
				wrong.append("no %s in %s" % [kind, land.id])
	t.eq(wrong, [], "every land grows its own plants, all of them")
	for k in Understory.TYPES:
		var made = FieldPlants.new()
		var mesh: ArrayMesh = made.make(k)
		var far: int = made._tri.size() + made._plain.size()
		for j in range(0, made._fine.size(), 2):
			far -= made._fine[j + 1] - made._fine[j]
		var near := mesh.surface_get_array_index_len(0)
		t.ok(near <= 3 * 700 and far <= 3 * 400 and far < near, "%s: %d triangles near, %d from 20 m on" % [Understory.KINDS[k], near / 3, far / 3])
	if w.understory == null or not w.understory._tier:
		return
	# A tile of the heather moor: heather above all, and nothing on its paths.
	var tile: Array = w._build_tile(15, 9, 0, w._version)
	var groups: Array = tile[6]
	var count := {}
	for bin in groups.size():
		var kind: String = Understory.KINDS[bin % Understory.TYPES]
		count[kind] = int(count.get(kind, 0)) + groups[bin].size() / 12
	print("  [lands] tile of the heather moor: ", count)
	t.ok(int(count.heath) > 60 and int(count.heath) > int(count.bracken) and int(count.heath) > int(count.gorse), "the moor is heather, with bracken and gorse in it")


func run(t) -> void:
	await t.boot()
	var w = t.root.get_node("G").sys("world")
	if w == null or not bool(w.get("ready_ok")):
		t.fail("world not ready: no bake in assets/world? (node tools/bake/bake.mjs)")
		return
	t.ok(Lands.publish(), "the land map loads")
	t.eq(Lands.table.size(), 20, "twenty lands")
	_n = Lands._size
	_raw = FileAccess.get_file_as_bytes(Lands.BIN_PATH).decompress(_n * _n * 4 * Lands.LAYERS, FileAccess.COMPRESSION_DEFLATE)
	_file(t)
	_places(t, w)
	_borders(t)
	_drifts(t)
	_plants(t, w)
