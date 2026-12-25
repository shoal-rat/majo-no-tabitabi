extends RefCounted

const Flower := preload("res://systems/look/flower_sea.gd")
const Bands := preload("res://systems/world/distance_mesh.gd")


func run(t) -> void:
	var close := Flower.head_mesh()
	var horizon := Flower.horizon_mesh()
	var a := close.surface_get_arrays(0)
	var b := horizon.surface_get_arrays(0)
	t.eq(a[Mesh.ARRAY_INDEX].size(), 360, "120 triangles in the local clump")
	t.eq(b[Mesh.ARRAY_INDEX].size(), 180, "60 triangles at distance")
	t.eq(close.get_aabb(), horizon.get_aabb(), "preserve shader displacement bounds")
	for kind in [Mesh.ARRAY_VERTEX, Mesh.ARRAY_TEX_UV, Mesh.ARRAY_TEX_UV2]:
		t.eq(a[kind].slice(0, 21), b[kind].slice(0, 21), "complete main cup for the scripted star")
	var fans := [0, 0, 0, 0, 0]
	var extras := 0
	for i in b[Mesh.ARRAY_VERTEX].size():
		var id := int(b[Mesh.ARRAY_TEX_UV2][i].x)
		if id == 16 or id == 24:
			extras += 1
		elif id > 0 and id < 5:
			fans[id] += 1
			var d: float = b[Mesh.ARRAY_TEX_UV][i].length()
			t.ok(d > 0.9 or d < 0.001, "no redundant collapsed inner ring")
		else:
			t.eq(id, 0, "avoid subpixel side stalks")
	t.eq(fans, [0, 9, 7, 7, 7], "keep every outer vertex on every side head")
	t.eq(extras, 8, "keep bunch and bed")
	var band := Bands.Band.new()
	band.near_mesh = close
	band.far_mesh = horizon
	band.box = AABB(Vector3(-48, 0, -27), Vector3(96, 7, 54))
	band.live = MultiMesh.new()
	band.live.mesh = close
	band.update(Vector3(61, 2, 0))
	t.eq(band.live.mesh, close, "nearest petals, not the chunk centre")
	band.update(Vector3(92, 0, 0))
	t.eq(band.live.mesh, horizon, "advance to the cheaper fans")
	band.update(Vector3(70, 0, 0))
	t.eq(band.live.mesh, horizon, "hysteresis on the way back")
	band.update(Vector3(67, 0, 0))
	t.eq(band.live.mesh, close, "full geometry before stalks reappear")
	band.fresh = close.get_meta("fresh_mesh")
	band.field = close.get_meta("field_mesh")
	band.speck = close.get_meta("speck_mesh")
	for pair in [[band.fresh, 40], [band.field, 26], [band.speck, 10]]:
		var part: Array = pair[0].surface_get_arrays(0)
		t.eq(part[Mesh.ARRAY_INDEX].size() / 3, pair[1], "reduced geometry only beyond the visible detail")
		t.eq(pair[0].get_aabb(), close.get_aabb(), "unchanged raw mesh bounds")
		t.eq(pair[0].custom_aabb, close.custom_aabb, "unchanged shader displacement bounds")
		t.eq(part[Mesh.ARRAY_TEX_UV2].slice(-8), b[Mesh.ARRAY_TEX_UV2].slice(-8), "keep the colour bands")
	var fresh: Array = band.fresh.surface_get_arrays(0)
	var rim: PackedVector2Array = b[Mesh.ARRAY_TEX_UV].slice(11)
	t.eq(fresh[Mesh.ARRAY_TEX_UV].slice(1), rim, "all five flower rims have the exact same angles")
	for row: Array in [[81, band.fresh], [93, band.field], [133, band.speck], [120, band.speck], [108, band.field], [81, band.fresh]]:
		band.update(Vector3(row[0], 2, 0))
		t.eq(band.live.mesh, row[1], "a desktop's flowers from %d m" % (row[0] - 48))
	band.steps = Bands.PLAIN[true]
	band.update(Vector3(81, 2, 0))
	t.eq(band.live.mesh, band.field, "medium clump")
	band.update(Vector3(152, 2, 0))
	t.eq(band.live.mesh, band.speck, "distant flowers")
	band.update(Vector3(130, 2, 0))
	t.eq(band.live.mesh, band.speck, "do not chatter between the far choices")
	band.grey = true
	band.update(Vector3(130, 2, 0))
	t.eq(band.live.mesh, horizon, "the story's star retains all its points without a camera move")
	band.grey = false
	band.update(Vector3(62, 2, 0))
	t.eq(band.live.mesh, close, "all 120 triangles at the flower")
	band.stem = float(Flower.stem_mesh().get_meta("stalk_limit"))
	band.live.instance_count = 3
	band.update(Vector3(86, 2, 0))
	t.eq(band.live.visible_instance_count, 0, "skip a whole bed of collapsed stems")
	band.update(Vector3(79, 2, 0))
	t.eq(band.live.visible_instance_count, -1, "restore before the first stem is visible")
