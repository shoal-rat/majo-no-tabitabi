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
