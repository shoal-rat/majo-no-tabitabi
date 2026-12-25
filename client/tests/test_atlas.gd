extends RefCounted
## The new layers are generated resources. Exercise them on the same terrain,
## lamp collector and landmark rows used by a streaming session.
const Shop := preload("res://systems/world/shop.gd")
const FieldPlants := preload("res://systems/world/field_plants.gd")
const Understory := preload("res://systems/world/understory.gd")
const Lamps := preload("res://systems/world/lamps.gd")


func _valid(m: Mesh) -> bool:
	if not m or m.get_surface_count() != 1:
		return false
	var a := m.surface_get_arrays(0)
	var p: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var n: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
	var indices: PackedInt32Array = a[Mesh.ARRAY_INDEX]
	if p.is_empty() or n.size() != p.size() or indices.is_empty() or indices.size() % 3 != 0:
		return false
	for i in p.size():
		if not p[i].is_finite() or not n[i].is_normalized() or not a[Mesh.ARRAY_TEX_UV][i].is_finite():
			return false
	for i in indices:
		if i < 0 or i >= p.size():
			return false
	return true


func _garden(t) -> void:
	for kit in [Shop.LATTICE, Shop.BOWER, Shop.SHUTTER, Shop.BASKET, Shop.WISTERIA]:
		var builder := Shop.new()
		var mesh := builder.make(kit)
		var count := mesh.surface_get_array_index_len(0)
		var v: PackedVector3Array = mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
		var uv: PackedVector2Array = mesh.surface_get_arrays(0)[Mesh.ARRAY_TEX_UV]
		var valid := builder._mid.size() < count and builder._far.size() < builder._mid.size()
		for tier: PackedInt32Array in [builder._mid, builder._far]:
			var petals := 0
			var wood := 0
			valid = valid and tier.size() % 3 == 0
			for i in tier:
				if i < 0 or i >= v.size():
					valid = false
					break
				# The hanging basket also carries its lens tag in the high bits.
				var finish := roundi(uv[i].x) % 32
				if finish == builder.BLOOM:
					petals += 1
				elif finish == builder.BASE:
					wood += 1
			valid = valid and petals > 0 and wood > 0
		print("  [garden] ", kit, " indices ", count, " / ", builder._mid.size(), " / ", builder._far.size())
		t.ok(valid, "street flowers keep wood, stems and coloured cups at both reduced levels %d" % kit)


func _sites(t, world, low: bool) -> void:
	var count := 0
	var triangles := 0
	for key in world.country.sites:
		t.ok(world._chunks.has(key), "static parent exists " + key)
		if not world._chunks.has(key):
			continue
		var row: Dictionary = world._chunks[key]
		var parent := Node3D.new()
		var holder := Node3D.new()
		holder.name = "chunk_" + key
		holder.position = Vector3(row.centre[0], 0, row.centre[1])
		parent.add_child(holder)
		var sites: Array = world.country.sites[key]
		world.country.attach(parent, key, world.height_at, world.details.material())
		t.eq(holder.get_child_count(), sites.size(), "one batch per site " + key)
		for site in sites:
			var mi := holder.get_node_or_null("Country_" + site.id) as MeshInstance3D
			t.ok(mi != null and _valid(mi.mesh), site.id + " drawable mesh")
			if not mi:
				continue
			var p: Vector3 = (holder.transform * mi.transform).origin
			t.ok(p.distance_to(Vector3(site.x, world.height_at(site.x, site.z), site.z)) < 0.002, site.id + " world anchor")
			t.ok(mi.mesh == world.country.cache[site.id] and mi.get_child_count() == 0, site.id + " cached and visual only")
			triangles += mi.mesh.surface_get_array_index_len(0) / 3
			count += 1
		parent.free()
	print("[atlas] ", count, " sites, ", triangles, " triangles")
	t.eq(count, 7 if low else 45, "coverage by tier")
	t.ok(triangles < (70000 if low else 580000), "bounded island detail")


func _slope(world, verts: PackedVector3Array, groups: Array) -> int:
	var field: PackedByteArray = world.understory._fields[194].decompress(128 * 128 * 8, FileAccess.COMPRESSION_FASTLZ)
	var count := 0
	for k in groups.size():
		var batch: PackedFloat32Array = groups[k]
		var square: int = k / Understory.TYPES
		var su := square % Understory.BINS
		var sv := square / Understory.BINS
		if batch.size() % 12:
			return -1
		for i in range(0, batch.size(), 12):
			var x := (batch[i + 3] + 128.0) * 0.5
			var z := (batch[i + 11] + 128.0) * 0.5
			var u := floori(x)
			var v := floori(z)
			var du := (u >> 4) - su      # its own 32 m square, or a scarce kind's 64 m one
			var dv := (v >> 4) - sv
			if u < 0 or u > 127 or v < 0 or v > 127 or du < 0 or du > 1 - su % 2 or dv < 0 or dv > 1 - sv % 2:
				return -2
			if field.decode_half(8 * (v * 128 + u) + 2) < 1.62:
				return -3
			var q := v * 129 + u
			var a := x - u
			var b := z - v
			var y := (verts[q].y * (1.0 - a - b) + a * verts[q + 1].y + b * verts[q + 129].y
				if a + b < 1.0 else verts[q + 130].y * (a + b - 1.0) + (1.0 - b) * verts[q + 1].y + (1.0 - a) * verts[q + 129].y)
			if absf(y - 0.052 - batch[i + 7]) > 0.0001:
				return -4
			count += 1
	return count


func _plants(t, world, low: bool) -> void:
	var built: Array = world._build_tile(14, 9, 0, world._version)
	var groups: Array = built[6]
	var far: Array = world._build_tile(14, 9, 1, world._version)
	t.ok(far[6].is_empty(), "coarse tile never carries herbs")
	if low:
		t.ok(world.understory._material.get_shader_parameter("reach") <= 30.0, "compact ground cover radius")
	t.eq(groups.size(), Understory.TYPES * Understory.BINS * Understory.BINS, "every kind in every square")
	var verts: PackedVector3Array = built[4][Mesh.ARRAY_VERTEX]
	t.ok(groups == world.understory.scatter(14, 9, verts), "stable after streaming")
	var count := _slope(world, verts, groups)
	print("[atlas] road tile ", count, " plants and stones")
	t.ok(count > 0 and count < 3600, "same triangles as terrain and clear path centre")
	var tile := MeshInstance3D.new()
	world.understory.attach(tile, groups)
	var seen := 0
	for m in tile.get_node("Understory").get_children():
		seen += m.multimesh.instance_count
	t.eq(seen, count, "batch packing")
	world.understory.attach(tile, [])
	t.eq(tile.get_child_count(), 0, "no stale detail on LOD switch")
	tile.free()
	for i in verts.size():
		verts[i].y -= 3.0
	var buried := 0
	for a in world.understory.scatter(14, 9, verts):
		buried += a.size()
	t.eq(buried, 0, "reject excavated ground")


func _streets(t, world, phone: bool) -> void:
	world.settle(world.anchor("home"))
	for i in 3:                # let Jolt see the freshly loaded shell (three drawn frames can pass between two of its steps)
		await t.physics_frame
	var batches := 0
	var points := 0
	var roots := []
	var bases := 0
	var supported := true
	for node in world.root.find_children("Street_*", "MultiMeshInstance3D", true, false):
		batches += 1
		if node.name == "Street_%d" % Shop.BOWER or node.name == "Street_%d" % Shop.LATTICE:
			var feet: StaticBody3D = node.get_node_or_null("PlanterBases")
			bases += node.multimesh.instance_count
			supported = supported and feet != null and feet.get_child_count() == node.multimesh.instance_count
		elif node.has_node("PlanterBases"):
			supported = false
		if node.has_meta("lanterns"):
			points += node.get_meta("lanterns").size()
			roots.append(node)
	t.ok((batches == 0 and points == 0) if phone else (batches >= 5 and points > 2), "street furniture follows tier")
	t.ok(supported and (bases == 0 if phone else bases > 0), "solid planters only where their instances were drawn")
	if not phone:
		# Standing in front of the herbalist, looking up and back across
		# the street. The former lens centre was *inside* the planter.
		var camera = t.root.get_node("G").sys("camera")
		var start := Vector3(2200.32, 20.35, 36.16)
		var lens: Vector3 = camera._safe_follow(start, Vector3(2202.467, 19.35, 32.901))
		t.ok(lens.z > 33.42 and lens.z < 34.18, "low orbit clears the wooden planter without collapsing: %s" % lens)
	var pool := Lamps.new()
	pool._scan(roots)
	pool._scan(roots)
	t.eq(pool.lamps.size(), points, "all lamps collected exactly once")
	var anchored := true
	for lamp in pool.lamps:
		anchored = anchored and Lamps.alive(lamp) and is_finite(lamp[1])
	t.ok(anchored, "valid light sources")


func _gorge(t) -> void:
	# Independent random rolls used to leave a ring of sky between
	# adjacent strata. Every lower vertex must recur in the next band.
	var stage := preload("res://systems/story/client/ep2_stage.gd").new(null)
	var rng := RandomNumberGenerator.new()
	rng.seed = 2202
	for sides in [7, 9, 11]:
		var lower := SurfaceTool.new()
		var upper := SurfaceTool.new()
		lower.begin(Mesh.PRIMITIVE_TRIANGLES)
		upper.begin(Mesh.PRIMITIVE_TRIANGLES)
		var joint := stage._frustum(lower, Vector3.ZERO, 6.0, 3.5, 2.73, sides, 2.53, false, rng)
		stage._frustum(upper, Vector3.UP * 6.0, 5.2, 2.73, 3.1, sides, 0.27, true, rng, joint)
		var vertices: PackedVector3Array = upper.commit_to_arrays()[Mesh.ARRAY_VERTEX]
		var closed := true
		for v in joint:
			closed = closed and vertices.has(v)
		t.ok(closed and joint.size() == sides, "no daylight through %d-sided columns" % sides)
	stage.free()


func run(t) -> void:
	await t.boot()
	var g = t.root.get_node("G")
	var world = g.sys("world")
	var low: bool = g.quality.get("name") == "low"
	print("[atlas] quality ", g.quality.get("name"))
	for k in Understory.TYPES:
		t.ok(_valid(FieldPlants.new().make(k)), "field specimen %d" % k)
	for k in 10:
		var mesh := Shop.new().make(k)
		t.ok(_valid(mesh), "street kit %d" % k)
		var fits := [Shop.SIGN, Shop.SIGN_RED, Shop.PORCH, Shop.ROOF, Shop.BASKET]
		var tag := 2 if k == Shop.PORCH else (3 if k == Shop.ROOF else (4 if k in fits else 0))
		var tagged := true
		for attr: Vector2 in mesh.surface_get_arrays(0)[Mesh.ARRAY_TEX_UV]:
			if floori(roundf(attr.x) / 32.0) != tag:
				tagged = false
				break
		t.ok(tagged, "only hanging fixtures fade as a unit, including their brackets (%d)" % k)
	var corolla := preload("res://systems/look/flower_sea.gd").head_mesh()
	t.eq(corolla.surface_get_array_index_len(0), 360, "both flower states share 120 triangles")
	var uv: PackedVector2Array = corolla.surface_get_arrays(0)[Mesh.ARRAY_TEX_UV]
	var petals := 0
	for i in range(11, 21):
		if cos(uv[i].angle() * 5.0) > 0.999:
			petals += 1
	t.eq(petals, 5, "five alternating valleys and tips")
	_garden(t)
	_gorge(t)
	_sites(t, world, low)
	_plants(t, world, low)
	await _streets(t, world, g.quality.get("compact_world", false))
