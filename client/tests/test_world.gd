extends RefCounted
## systems/world: heights match the web build's heightAt, anchors resolve, chunks stream in and out, colliders stop a
## ray, the flooded trial lake swaps in, settle pins a place's ground. Needs a bake in assets/world (node tools/bake/bake.mjs).


func run(t) -> void:
	await t.boot()
	var g = t.root.get_node("G")
	var w = g.sys("world")
	t.ok(w != null, "world system registered")
	if w == null:
		return
	if not w.ready_ok:
		t.fail("world not ready: no bake in assets/world? (node tools/bake/bake.mjs)")
		return

	# The chapter route can finish on the other side of the flood.
	# Always compare the same dry bake and restore the incoming season.
	var prior: bool = w.flooded
	w.set_flooded(false)
	# heights at 300 random land points of the web build (web G.world.heightAt), and at its anchors
	var s = JSON.parse_string(FileAccess.get_file_as_string("res://assets/world/terrain/samples.json"))
	# (round 20's height patch is the client's own, docs/systems/map-design.md: compared without it; tests/test_map.gd)
	var errs: Array[float] = []
	for p in s.points:
		if w._mp and w._mp.deck_at(float(p[0]), float(p[1])) > -1000.0:
			continue   # a hill cut into paddies: height_at gives their floor (tests/test_regions.gd)
		var mp_d: float = w._mp.delta_at(float(p[0]), float(p[1])) if w._mp else 0.0
		errs.append(absf(w.height_at(float(p[0]), float(p[1])) - mp_d - float(p[2])))
	errs.sort()
	var p95: float = errs[int(errs.size() * 0.95)]
	t.ok(p95 < 0.1, "heights p95 within 0.1 m of the web (p95 %.3f m)" % p95)
	t.ok(errs[-1] < 1.5, "heights max within 1.5 m of the web (max %.3f m)" % errs[-1])
	var ab := 0
	for k in s.anchors:
		var a: Array = s.anchors[k]
		if absf(w.height_at(float(a[0]), float(a[1])) - float(a[2])) > 0.25 and w.anchor(k).y - float(a[2]) > 0.25:
			ab += 1
	t.eq(ab, 0, "anchor heights match the web")
	t.ok(w.ground_normal(2220, 50).y > 0.9, "ground normal at home points up")

	# anchors
	var home: Vector3 = w.anchor("home")
	t.ok(home.distance_to(Vector3(2220, 19, 50)) < 0.01, "anchor home = web JOURNEY_ANCHORS.home")
	t.ok(w.anchor("gate").distance_to(Vector3(-2160, 30, -459)) < 0.01, "anchor gate (City of Magic)")
	t.eq(w.anchor("no_such_place"), Vector3.INF, "unknown anchor is INF")
	var missing := []
	for k in s.anchors:
		if w.anchor(k) == Vector3.INF:
			missing.append(k)
	t.eq(missing, [], "every web anchor resolves")

	# streaming: home loaded, then the city; home drops out when far
	await _view(t, g, home)
	w.settle(home)
	var hk: String = w.chunk_key(home.x, home.z)
	t.ok(w.is_loaded("static", hk), "static chunk at home loaded")
	t.ok(w.is_loaded("instances", hk), "instances at home loaded")
	t.ok(w.is_loaded("colliders", hk), "colliders at home loaded")
	_moss(t, w, str(g.quality.get("name", "high")))
	var st: Dictionary = w.stats()
	t.ok(st.tiles == 400, "all 400 terrain tiles built (%d)" % st.tiles)
	t.ok(st.tile_lods[0] > 0 and st.tile_lods[4] > 0, "terrain LODs near and far %s" % str(st.tile_lods))
	var gate: Vector3 = w.anchor("gate")
	await _view(t, g, gate)
	w.settle(gate)
	var gk: String = w.chunk_key(gate.x, gate.z)
	t.ok(w.is_loaded("static", gk), "static chunk at the city gate loaded after moving")
	t.ok(not w.is_loaded("static", hk), "home chunk dropped 4.4 km away")
	t.ok(not w.is_loaded("instances", hk), "home instances dropped")
	_facades(t, w)

	# colliders: terrain heightfield and baked boxes stop a ray
	await t.frames(3)
	var space: PhysicsDirectSpaceState3D = w.root.get_world_3d().direct_space_state
	var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(-2000, 300, -300), Vector3(-2000, -50, -300)))
	t.ok(not hit.is_empty() and absf(hit.position.y - w.height_at(-2000, -300)) < 0.6, "ray hits the ground near the city (%s)" % str(hit.get("position")))
	var roof: Vector3 = w.anchor("roof") # a city roof (web anchor floor "roof")
	hit = space.intersect_ray(PhysicsRayQueryParameters3D.create(roof + Vector3(0, 60, 0), roof - Vector3(0, 30, 0)))
	t.ok(not hit.is_empty() and absf(hit.position.y - roof.y) < 0.6, "ray stops on the roof anchor %.2f m above the ground (%s)" % [roof.y - w.height_at(roof.x, roof.z), str(hit.get("position"))])

	# the flooded trial lake (episode two)
	var lc: Vector3 = Vector3(1712, 0, -42)
	var dry: float = w.height_at(lc.x, lc.z)
	# A crossing while the city is loading used to lose that very
	# chunk and resubmit all 400 tiles before displaying the lake.
	w.settle(gate)
	var distant: Mesh = w._tiles[Vector2i(1, 10)].node.mesh
	var builds: int = w.stats().tile_builds
	w._drop_static(gk)
	var sync: bool = w._sync_loads
	w._sync_loads = false
	w._request("static", gk, w.DIR + str(w._chunks[gk].file))
	w._sync_loads = sync
	t.ok(w._static[gk] is String, "city gate is still in flight")
	w.set_flooded(true)
	w.settle(gate)
	t.ok(w.is_loaded("static", gk), "a city request survives a distant change of shoreline")
	t.ok(w._tiles[Vector2i(1, 10)].node.mesh == distant, "unchanged distant terrain stays resident")
	var rebuilt: int = w.stats().tile_builds - builds
	t.ok(rebuilt > 0 and rebuilt <= 12, "only the lake and shared edges rebuild (%d tiles)" % rebuilt)
	var wet: float = w.height_at(lc.x, lc.z)
	t.ok(wet < 0.0 and dry > 0.0, "trial lake floods (dry %.2f m, flooded %.2f m)" % [dry, wet])
	t.eq(w.water_level_at(lc.x, lc.z), 0.0, "flooded lake is water at sea level")
	var fl = JSON.parse_string(FileAccess.get_file_as_string("res://assets/world/flooded/flooded.json"))
	var fc: Dictionary = fl.chunks[0]
	w.settle(Vector3(float(fc.centre[0]), 30, float(fc.centre[1])))
	t.ok(w.is_loaded("static", str(fc.key)), "flooded chunk %s loads" % fc.key)
	# Return with a wet mesh in flight. None of its geometry should
	# be attached to a dry lake (or wait 90 frames for another scan).
	var cell := Vector2i(16, 9)
	var tile: Dictionary = w._tiles[cell]
	var late: Array = w._build_tile(cell.x, cell.y, tile.lod, w._version)
	var banks: PackedVector2Array = late[4][Mesh.ARRAY_TEX_UV2]
	var grid: PackedVector3Array = late[4][Mesh.ARRAY_VERTEX]
	var span: int = (w.TILE_Q >> int(tile.lod)) + 1
	var probe: int = roundi((lc.z + w.HALF - cell.y*w.CHUNK)/(w.STEP*(1<<tile.lod)))*span \
			+ roundi((lc.x + w.HALF - cell.x*w.CHUNK)/(w.STEP*(1<<tile.lod)))
	var site: Vector3 = tile.node.position + grid[probe]
	w.lake_front(Vector2(lc.x,lc.z), 35.0)
	t.ok(banks.size() == grid.size() and banks[probe].y == 2.0, "wet surface includes shared dry offsets")
	t.ok(grid[probe].y < 0.0 and absf(w.height_at(site.x, site.z) - site.y) < 0.01, "collision uses wet heights during the reveal")
	var field_y: float = site.y + banks[probe].x
	var grove := "16_9"
	var old_grove = w._instances.get(grove)
	w.set_flooded(false)
	if old_grove:
		t.ok(old_grove == w._instances[grove] and w._queue_inst.has(grove), "keep the old treeline until handover")
	t.ok(absf(w.height_at(site.x, site.z) - field_y) < 0.01, "the wave starts on the actual dry field")
	t.ok(w._terrain_mat.get_shader_parameter("lake_front").z < 0, "loading another season releases the front")
	w._attach_tile(late)
	t.eq(tile.lod, -1, "late wet surface rejected")
	w.settle(lc)
	t.ok(tile.lod == 0 and tile.ver == w._version, "the current shore is ready at settle")
	t.ok(w._changing_groves.is_empty() and w._instances.get(grove) != old_grove, "the local grove changed")
	var field: Array = w._build_tile(cell.x, cell.y, late[2], w._version)
	var before: Vector2 = field[4][Mesh.ARRAY_TEX_UV2][probe]
	t.eq(before, Vector2(banks[probe].x, 3.0), "resident and incoming meshes know the same water depth")
	for dry_fraction in [0.0,0.38,1.0]:
		var y: float = field[4][Mesh.ARRAY_VERTEX][probe].y + before.x*(dry_fraction-1.0)
		t.ok(absf(y-(site.y+banks[probe].x*dry_fraction)) < 0.001, "same front on a deferred dry tile")
	var current = w._instances.get(grove)
	w.set_flooded(true)
	w.set_flooded(false)
	w.settle(lc)
	t.ok(w._changing_groves.is_empty() and w._instances.get(grove) == current, "rapid reversal cancels the queued grove swap")
	t.ok(absf(w.height_at(lc.x, lc.z) - dry) < 0.001, "dry again")
	t.eq(w.water_level_at(-1100, 320), 35.894, "reed tarn pool level")
	# the rooms' hearth fire (web journey-rooms.js): lit in the room she stands in, at its hearth, 17.5 cd / PI
	var Hh = load("res://systems/world/hearths.gd")
	t.eq(Hh.room_at(Vector3(2051, 24.2, -31)), 1, "Fran's parlour is a hearth room")
	t.eq(Hh.room_at(Vector3(2051, 40.0, -31)), -1, "not on her roof")
	var hh = w._hearth
	hh.update(Vector3(2051, 24.2, -31), 0.0)
	t.ok(hh.light.visible and hh.light.position.distance_to(Vector3(2055, 25.65, -41.1)) < 0.01, "hearth light at Fran's hearth (%s)" % str(hh.light.position))
	t.ok(absf(hh.light.light_energy - 17.5 / PI) < 0.01 and absf(hh.light.omni_attenuation - 1.55) < 1e-4, "hearth light 17.5 cd, decay 1.55")
	hh.update(Vector3(0, 30, 0), 0.0)
	t.ok(not hh.light.visible, "hearth light off outside the rooms")
	# lamp pools by night (web light r3): the baked lantern materials, one lamp per compact vertex cluster, the map
	var Lp = load("res://systems/world/lamps.gd")
	var lrows: Array = w._mat_rows.filter(func(r): return r is Dictionary and Lp.is_lamp_row(r))
	t.ok(lrows.size() >= 8, "lamp pools: the web's lantern materials found (%d)" % lrows.size())
	var lm = Lp.new()
	var box := BoxMesh.new()
	box.size = Vector3(0.5, 0.7, 0.5)
	var lmi := MeshInstance3D.new()
	var pane := BoxMesh.new()
	pane.size = Vector3(3.0, 2.0, 0.05)   # a window sheet: not a lantern
	var amesh := ArrayMesh.new()
	amesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, box.get_mesh_arrays())
	var parr := pane.get_mesh_arrays()
	var pv: PackedVector3Array = parr[Mesh.ARRAY_VERTEX]
	for i in pv.size():
		pv[i] += Vector3(20, 0, 0)
	parr[Mesh.ARRAY_VERTEX] = pv
	amesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, parr)
	lmi.mesh = amesh
	w.root.add_child(lmi)
	lmi.global_position = Vector3(5000, 33, 5000)
	lm.cluster(lmi, 0, Vector3(2.4, 1.09, 0.26))
	lm.cluster(lmi, 1, Vector3(2.4, 1.09, 0.26))
	t.eq(lm.lamps.size(), 1, "lamp pools: the lantern is a lamp, the pane is not")
	if lm.lamps.size() == 1:
		t.ok(Vector3(lm.lamps[0][0], lm.lamps[0][1], lm.lamps[0][2]).distance_to(Vector3(5000, 33, 5000)) < 0.05, "lamp at the lantern's centre")
		t.ok(absf(lm.lamps[0][3] - minf(6.0, 2.4 + 0.7 * 3.0)) < 0.01, "lamp reach 2.4 + 3 x size")
	var lpc: Vector3 = Lp.lamp_colour(Vector3(2.4, 1.09, 0.26), 0.7)
	t.ok(lpc.x > lpc.y and lpc.y > lpc.z and lpc.y <= 0.78 * lpc.x + 1e-4, "pool colour pushed toward amber (%s)" % lpc)
	lm._t = 5.0
	lm.update(Vector3(5000, 33, 5000), 1.0, 0.016, w)
	t.ok(lm.night_k > 0.99 and lm.used >= 1 and lm.bakes >= 1, "night: the map is baked (used %d, bakes %d)" % [lm.used, lm.bakes])
	var lbox: Vector4 = RenderingServer.global_shader_parameter_get("mv_lamp_box") if RenderingServer.global_shader_parameter_get("mv_lamp_box") != null else lm._box
	var lpx: Color = lm._img.get_pixel(int(5000.0 - lbox.x), int(5000.0 - lbox.y))
	var over := lpx.b / (lpx.r + lpx.g)
	t.ok(lpx.r > 1.0 and lpx.g == 0.0 and absf(over + lbox.z - 33.0) < 0.5 and absf(lpx.a / (lpx.r + lpx.g) - over * over) < 0.1, "a pool of flame under the lantern, its height and spread beside it (%s)" % lpx)
	lm.update(Vector3(5000, 33, 5000), 0.0, 0.016, w)
	t.ok(lm.night_k == 0.0, "day: no pools")
	lmi.queue_free()

	# settle pins a place's colliders: with the camera (and her) at the city gate, 4.3 km off, the next frames' scans keep
	# the trial ground's heightfield and chunk bodies, so the teleport after a settle finds ground (ground_ready)
	var ft: Vector3 = w.anchor("franTrial")
	w.settle(ft)
	await t.frames(3)
	t.ok(w.ground_ready(ft.x, ft.z), "settle pins the trial ground's physics while the camera is at the gate")
	t.ok(not w.ground_ready(0.0, 0.0), "ground_ready: nothing streamed in at the island's middle")
	t.ok(w.ground_ready(9000.0, 9000.0), "ground_ready: off the baked square there is nothing to wait for")
	w.settle(w._scan_at)   # the chunks round the camera come from worker threads: have them all up
	_casters(t, w)
	_plots(t, w)
	await _outfits(t, w)
	await _source_material(t, g, w)
	w.set_flooded(prior)


func _moss(t, w, tier: String) -> void:
	var field = w._static.get(w.chunk_key(2100.0, -84.0))
	t.ok(field is Node3D, "the ring above the house streams with it")
	if not field is Node3D:
		return
	var plants: Array = field.find_children("MossTips", "MultiMeshInstance3D", true, false)
	t.eq(plants.size(), 0 if tier == "low" else 1, "one close moss batch above low")
	if plants.is_empty():
		return
	var clump: MultiMeshInstance3D = plants[0]
	var batch := clump.multimesh
	t.ok(batch.instance_count > 50 and batch.instance_count <= w._moss.LIMIT, "clumps on the whole ring with a hard upper bound")
	t.ok(clump.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF and clump.visibility_range_end <= 54.0,
		"no distant or shadow pass for moss tips")
	w._apply_materials(field)
	t.eq(field.find_children("MossTips", "MultiMeshInstance3D", true, false).size(), 1, "a look refresh keeps the same clumps")
	t.ok(clump.multimesh == batch, "no replant on a material refresh")
	if DisplayServer.get_name() != "headless":
		var ok := true
		for i in batch.instance_count:
			var xf := batch.get_instance_transform(i)
			ok = ok and xf.is_finite() and xf.basis.y.normalized().y > 0.0 and xf.basis.determinant() > 0.0
		t.ok(ok, "every tuft grows out of the upper side of its own triangle")


## Sun-shadow casters (render/cast_gate.gdshaderinc, web flora.js): trees and rocks carry the shader gate's kind, plants
## never cast, a block box behind the camera or out of reach leaves the shadow pass; cast_gate off = the old casting.
func _casters(t, w) -> void:
	t.ok(w._cast_kind("flora_broad5") == 1 and w._cast_kind("flora_boulder2") == 2 and w._cast_kind("flora_flower1") == -1
		and w._cast_kind("im_siteTree_birch_7") == 0, "cast kinds: tree 1, rock 2, plant -1, site props 0")
	var bx := AABB(Vector3(100, 0, -10), Vector3(20, 10, 20))
	t.ok(absf(w._cast_box_dist(bx, Vector3(80, 50, 0)) - 20.0) < 1e-4 and w._cast_box_dist(bx, Vector3(110, 0, 0)) == 0.0,
		"cast box: xz distance to the box")
	t.ok(w._cast_box_out(bx, Vector4(-1, 0, 0, 90)) and not w._cast_box_out(bx, Vector4(1, 0, 0, -110)),
		"cast box: wholly outside a plane / straddling it")
	var plant: MultiMeshInstance3D = null
	var rock: MultiMeshInstance3D = null
	for key in w._instances:
		for m in w._instances[key].get_children():
			if m is MultiMeshInstance3D:
				if plant == null and w._cast_kind(String(m.name)) == -1:
					plant = m
				if rock == null and w._cast_kind(w._block_id(m)) == 2:
					rock = m
	t.ok(plant != null and plant.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, "plant blocks cast no shadow")
	var tm = rock.material_override if rock else null
	t.ok(rock != null and int((rock.get_meta("wm", []) as Array + [0, 0, 0, 0, 0, 0])[5]) == 2 and (not (tm is ShaderMaterial) or float(tm.get_shader_parameter("mv_cast_kind")) == 2.0),
		"rock blocks carry the gate's kind (in their material)")
	# the trees' shadows come from the grove's own list (tests/test_grove.gd)
	var shade := 0
	for k in w.grove._kinds.values():
		for i in k.tiers.size():
			var v = k.tiers[i].view
			if v and (v.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF) != (i == w.grove.SHADE):
				shade += 1
	t.eq(shade, 0, "of a tree's bodies only the shade tier casts")
	if plant == null or rock == null:
		return
	var h: Node = rock.get_parent()
	h.set_meta("cast", false)
	w._cast_block(rock)
	t.ok(rock.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, "a rock block whose chunk is out of view casts nothing")
	w.cast_gate = false
	t.ok(plant.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_ON and rock.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_ON,
		"cast_gate off: every block casts again")
	w.cast_gate = true
	t.ok(plant.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, "cast_gate back on: plants off again")


## set_source_material (K5, chapter three's flower sea): one source's instances drawn with a given material, loaded
## chunks at once and later ones as they load; null gives them their own back.
func _source_material(t, g, w) -> void:
	var at := Vector3(-1330.0, 0.0, 262.0)
	at.y = w.height_at(at.x, at.z) + 1.0
	await _view(t, g, at)
	w.settle(at)
	var heads := func() -> Array:
		var out := []
		for key in w._instances:
			var h = w._instances[key]
			if h is Node3D:
				for c in h.get_children():
					if c is MultiMeshInstance3D and str(w._protos.get(w._block_id(c), {}).get("source", "")) == "flowerSea:heads":
						out.append(c)
		return out
	var before: Array = heads.call()
	t.ok(before.size() > 0, "the flower sea's heads are loaded at the field (%d blocks)" % before.size())
	if before.is_empty():
		return
	var count := 0
	for bed in before:
		var bake: Array = bed.get_meta("bake")
		t.eq(bake[2], bed.multimesh.instance_count * 80, "the story reads this exact bed")
		count += bed.multimesh.instance_count
	t.eq(count, 36000, "no loss or duplication in the whole field")
	var m := StandardMaterial3D.new()
	w.set_source_material("flowerSea:heads", m)
	t.ok(heads.call().all(func(c): return c.material_override == m), "set_source_material: every loaded heads block takes it")
	t.eq(w.source_material("flowerSea:heads"), m, "and it is kept for chunks that load later")
	w._drop_instances(String(before[0].get_parent().name).trim_prefix("inst_"))
	await t.frames(2)
	w.settle(at)
	await t.frames(2)
	var again: Array = heads.call()
	t.ok(again.size() > 0 and again.all(func(c): return c.material_override == m), "a reloaded chunk takes it too (%d blocks)" % again.size())
	w.set_source_material("flowerSea:heads", null)
	# their own: each block's "wm" row as the world gives it now (a quality change may have rebuilt the cached material
	# since the test began), or none
	var own_now: Array = heads.call().filter(func(c): return c.material_override != w._own_material(c))
	t.ok(own_now.is_empty(), "null: their own material again (%d blocks differ)" % own_now.size())
	t.eq(w.source_material("flowerSea:heads"), null, "and nothing kept")
	_source_look(t, w, heads)


## set_source_look (the look's flower-sea heads): another mesh, its own material and no shadow for one source's blocks;
## set_source_material still overrides on top; null gives the bake's mesh, material and shadow back. The look's own
## (when the look system runs) is put back at the end.
func _source_look(t, w, heads: Callable) -> void:
	var had: Array = w.source_look("flowerSea:heads")
	var blocks: Array = heads.call()
	if blocks.is_empty():
		return
	var mesh := BoxMesh.new()
	var own := StandardMaterial3D.new()
	w.set_source_look("flowerSea:heads", mesh, own, false)
	t.ok(heads.call().all(func(c): return c.multimesh.mesh == mesh and c.material_override == own \
		and c.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF), "set_source_look: mesh, own material, no shadow")
	t.eq(w._own_material(blocks[0]), own, "the look's material is the blocks' own")
	var story := StandardMaterial3D.new()
	w.set_source_material("flowerSea:heads", story)
	t.ok(heads.call().all(func(c): return c.material_override == story and c.multimesh.mesh == mesh), "a story material goes on top")
	w.set_source_material("flowerSea:heads", null)
	t.ok(heads.call().all(func(c): return c.material_override == own), "and comes off to the look's own")
	w.set_source_look("flowerSea:heads", null)
	var baked: Array = heads.call()
	t.ok(baked.all(func(c): return c.multimesh.mesh != mesh and c.multimesh.mesh != null \
		and c.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_ON and c.material_override == w._own_material(c)), "null: the bake's mesh, material and shadow again")
	if had.size() == 3:
		w.set_source_look("flowerSea:heads", had[0], had[1], had[2])


## The game streams around its camera, which follows the player: take her (and so the camera) to where the test is about
## to settle, and let the camera arrive first, or the next frame's scan drops the chunks again around wherever it stood.
## Nothing to do in a world-only run.
func _view(t, g, at: Vector3) -> void:
	var p = g.sys("player")
	if p and p.has_method("teleport"):
		p.teleport(at)
	var c = g.sys("camera")
	if c and c.has_method("snap"):
		c.snap()
	await t.frames(2)

## The same streaming object owns all blocks. Each must still take the
## shared material, including the pieces outside the current camera.
func _facades(t, w) -> void:
	var row: Dictionary = w._chunks["1_7"]
	var tile = w._static.get(row.key)
	if not tile is Node3D or not row.has("layout"):
		t.fail("Missing city blocks. Re-bake static and flooded chunks, then import.")
		return
	var tris := 0
	var verts := 0
	var pieces := 0
	var surfaces := {}
	var bound := true
	for child in tile.get_node("chunk_" + str(row.key)).get_children():
		if not child is MeshInstance3D or not str(child.name).begins_with("wm"):
			continue
		var item := child as MeshInstance3D
		var id := str(item.name).get_slice("_", 0).substr(2).to_int()
		bound = bound and item.get_surface_override_material(0) == w.material(id)
		surfaces[id] = true
		pieces += 1
		tris += item.mesh.surface_get_array_index_len(0) / 3
		verts += item.mesh.surface_get_array_len(0)
	t.ok(bound and surfaces.size() == row.mats.size(), "all facade pieces retain their materials")
	t.ok(pieces > surfaces.size() and pieces < 3 * surfaces.size(), "bounded draw count for dense skyline")
	# eight triangles for each little roof that data/world_fixes.json takes out of a balcony
	var cut: Array = t.root.get_node("G").data("world_fixes", {}).cuts["1_7"]
	t.eq(tris + 8 * cut.size(), int(row.tris), "whole city tile triangle count preserved")
	t.ok(verts == int(row.verts) and verts < 2 * tris, "duplicate corners compacted")


## Chunks are read by workers (systems/world/plots.gd): what comes back is what a direct read gives, every tree is in the
## square it stands in, and a chunk asked for twice is read once.
func _plots(t, w) -> void:
	var P = w.plots
	var key := "18_11"
	var plain = P.read(P.NEAR, key, false)
	P.ask(P.NEAR, key, false)
	P.ask(P.NEAR, key, false)
	t.ok(P.busy(P.NEAR, key), "a chunk that is asked for is on its way")
	var got = null
	while got == null:
		got = P.take()
		if got and (got.key != key or got.kind != P.NEAR):   # one the world itself had asked for
			w._open_plot(got)
			got = null
		OS.delay_msec(2)
	t.ok(not P.busy(P.NEAR, key), "one that is taken is not on its way any more")
	var same: bool = got.blocks.size() == plain.blocks.size() and got.blocks.size() > 0
	for i in mini(got.blocks.size(), plain.blocks.size()):
		same = same and got.blocks[i][1] == plain.blocks[i][1] and got.blocks[i][2] == plain.blocks[i][2]
	t.ok(same, "a worker reads the same %d blocks as the main thread" % got.blocks.size())
	var held := 0
	var astray := 0
	for at: Vector2i in got.stand.squares:
		for slot: int in got.stand.squares[at]:
			var row: Array = got.stand.rows[slot / int(P.ROW)]
			var o: int = (slot % int(P.ROW)) * (int(row[2].size()) / int(row[3].size()))
			held += 1
			if floori(row[2][o + 3] / P.SQUARE) != at.x or floori(row[2][o + 11] / P.SQUARE) != at.y:
				astray += 1
	var trees := 0
	for row: Array in got.stand.rows:
		trees += row[3].size()
	t.ok(held == trees and trees > 0 and astray == 0, "every one of its %d trees is in its own square (%d astray)" % [trees, astray])
	var alone = P.stand(key, false)
	t.eq(alone.rows.size(), got.stand.rows.size(), "the trees read on their own are the same")


## A house chunk goes up bare and is finished over the next frames; its landmark relief and country site are filled by
## workers, and what they make is what the main thread would have made.
func _outfits(t, w) -> void:
	var key := "18_8"                                          # the three mills
	# stand by them: from anywhere else the next scan drops the chunk again while it is still being finished
	await _view(t, t.root.get_node("G"), Vector3(2176, w.height_at(2176, -384), -384))
	var n = w._static.get(key)
	if n is Node3D:
		w._drop_static(key)
	w.details._cache.erase("mills" + key)
	for row in w.country.sites.get(key, []):
		w.country.cache.erase(str(row.id))
	var sync: bool = w._sync_loads
	w._sync_loads = false
	w._request("static", key, w.DIR + str(w._chunks[key].file))
	var since := Time.get_ticks_msec()              # by the clock: the file is read on another thread, however fast the frames run
	while (w._outfits.size() > 0 or not (w._static.get(key) is Node3D)) and Time.get_ticks_msec() - since < 25000:
		await t.process_frame
	w._sync_loads = sync
	n = w._static.get(key)
	t.ok(n is Node3D, "the mills' chunk comes back (%d ms)" % (Time.get_ticks_msec() - since))
	if not (n is Node3D):
		return
	var made: MeshInstance3D = (n as Node3D).find_child("Relief_mills", true, false)
	t.ok(made != null, "with the mills' relief on it")
	var kit = w.details._kit(w.details.LAYOUT[key][0], w.height_at).build()
	t.ok(made != null and made.mesh.get_faces().size() == kit.get_faces().size(), "the same as built at once")
	t.eq(w._kit_jobs.size(), 0, "no filled kit is left lying about")
