extends RefCounted
## systems/world: heights match the web build's heightAt, anchors resolve, chunks stream in and out, colliders stop a
## ray, the flooded trial lake swaps in. Needs a bake in assets/world (node tools/bake/bake.mjs).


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

	# heights at 300 random land points of the web build (web G.world.heightAt), and at its anchors
	var s = JSON.parse_string(FileAccess.get_file_as_string("res://assets/world/terrain/samples.json"))
	var errs: Array[float] = []
	for p in s.points:
		errs.append(absf(w.height_at(float(p[0]), float(p[1])) - float(p[2])))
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
	w.set_flooded(true)
	var wet: float = w.height_at(lc.x, lc.z)
	t.ok(wet < 0.0 and dry > 0.0, "trial lake floods (dry %.2f m, flooded %.2f m)" % [dry, wet])
	t.eq(w.water_level_at(lc.x, lc.z), 0.0, "flooded lake is water at sea level")
	var fl = JSON.parse_string(FileAccess.get_file_as_string("res://assets/world/flooded/flooded.json"))
	var fc: Dictionary = fl.chunks[0]
	w.settle(Vector3(float(fc.centre[0]), 30, float(fc.centre[1])))
	t.ok(w.is_loaded("static", str(fc.key)), "flooded chunk %s loads" % fc.key)
	w.set_flooded(false)
	t.ok(absf(w.height_at(lc.x, lc.z) - dry) < 0.001, "dry again")
	t.eq(w.water_level_at(-1100, 320), 35.894, "reed tarn pool level")
	await _source_material(t, g, w)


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
					if c is MultiMeshInstance3D and str(w._protos.get(String(c.name), {}).get("source", "")) == "flowerSea:heads":
						out.append(c)
		return out
	var before: Array = heads.call()
	t.ok(before.size() > 0, "the flower sea's heads are loaded at the field (%d blocks)" % before.size())
	if before.is_empty():
		return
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
