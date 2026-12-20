extends RefCounted
## Contacts, displaced volume and energy limits for the close character pass.
const Immersion := preload("res://systems/physics/immersion.gd")


class River:
	func flow_at(_x: float, _z: float) -> Vector3:
		return Vector3(2.0, -0.8, 0.75)


func _geometry(t, a: Actor) -> void:
	var part := a.skeleton.get_node_or_null("CostumeDetail") as MeshInstance3D
	t.ok(part != null and part.skin != null, "%s has skinned close detail" % a.asset_id)
	if not part:
		return
	var count := 0
	var valid := true
	for i in part.mesh.get_surface_count():
		var arrays := part.mesh.surface_get_arrays(i)
		var joints: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
		var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
		var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
		var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		count += indices.size()
		valid = valid and part.get_active_material(i) is ShaderMaterial
		for j in points.size():
			var sum := 0.0
			for k in 4:
				var idx := j * 4 + k
				sum += weights[idx]
				valid = valid and joints[idx] >= 0 and joints[idx] < part.skin.get_bind_count()
			valid = valid and absf(sum - 1.0) < 0.001 and points[j].is_finite() and normals[j].is_normalized()
	print("[atelier] %s detail %d triangles, %d surfaces" % [a.asset_id, count / 3, part.mesh.get_surface_count()])
	t.ok(valid and count > 300 and count <= 18000, "normals, weights, materials and detail budget")


func run(t) -> void:
	var river := River.new()
	t.ok(Immersion.current(river, Vector3.ZERO, 0.0).is_equal_approx(Vector3(1.5, 0, -0.6)), "flow RG maps to XZ at the bank")
	t.eq(Immersion.current(river, Vector3.ZERO, 4.0), Vector3.ZERO, "no current from a river below a pool")
	t.eq(Immersion.current(null, Vector3.ZERO, 0.0), Vector3.ZERO, "absent water has no current")
	t.ok(absf(Immersion.cylinder(-0.5, 1.0, 0.0) - 0.195501) < 1e-5, "circular segment of a log")
	t.ok(absf(Immersion.cylinder(-0.5, 0.0, 1.0) - 0.25) < 1e-5, "standing log")
	t.ok(absf(Immersion.box(-1.0, 1, 1, 1) - 1.0 / 6.0) < 1e-5, "tetrahedral corner of a tipped box")
	t.ok(absf(Immersion.box(-1.0, 1, 0, 1) - 0.125) < 1e-5, "triangular wedge of a rolled box")
	for axis in [0.0, 0.00001, 0.1, 0.5, 1.0]:
		var last := Vector2.ZERO
		var ok := true
		for i in range(-40, 41):
			var d := i * 0.05
			var u := Vector2(Immersion.box(d, 0.7, axis, 0.22), Immersion.cylinder(d, 1.0 - axis, axis))
			var r := Vector2(Immersion.box(-d, 0.7, axis, 0.22), Immersion.cylinder(-d, 1.0 - axis, axis))
			ok = ok and u.is_finite() and u.x >= last.x and u.y >= last.y and (u + r).is_equal_approx(Vector2.ONE)
			last = u
		t.ok(ok and last == Vector2.ONE, "immersion monotone and complementary at projection %s" % axis)
	var v := Vector3(3.0, -1.0, -20.0)
	t.eq(Broom.slide_velocity(v, Vector3.BACK), Vector3(3, -1, 0), "wall retains tangent and vertical velocity")
	t.eq(Broom.slide_velocity(v, Vector3.FORWARD), v, "moving away is free")
	t.eq(Broom.slide_velocity(v, Vector3.UP), v, "ground is handled separately")
	var floor_limit := cos(PlayerSystem.CLIFF)
	t.ok(not Broom.can_land(0.01, 0.0, 0.0, 0.0644, floor_limit), "Pillar Bay rock wall is not a landing")
	t.ok(not Broom.can_land(-0.48, 0.0, 0.0, 1.0, floor_limit), "a ray above the rider cannot dismount her")
	t.ok(not Broom.can_land(0.02, 3.0, 4.2, 1.0, floor_limit), "keep riding while sliding across a bank")
	t.ok(Broom.can_land(0.05, 0.5, 0.2, 1.0, floor_limit), "resting on level ground still lands")
	var start := Vector2(-0.04, -1.1)
	var split := start
	for i in 24:
		split = PlayerSystem.landing_response(split.x, split.y, 1.0 / 120)
	var once := PlayerSystem.landing_response(start.x, start.y, 0.2)
	t.ok(once.distance_to(split) < 1e-5, "a 200 ms hitch equals 24 small spring steps")
	await t.boot()
	var g = t.root.get_node("G")
	var player = g.sys("player")
	var water = g.sys("water")
	if player == null or water == null or player.actor == null:
		t.fail("player and water required for integration checks")
		return
	if g.quality.get("name") != "low":
		_geometry(t, player.actor)
		var sleeve := player.actor.skeleton.get_node_or_null("apprentice_blouse") as MeshInstance3D
		t.ok(sleeve and sleeve.mesh.surface_get_array_len(0) == 1850, "25 eased sections on each sleeve")
		if sleeve:
			var arr := sleeve.mesh.surface_get_arrays(0)
			var skin_ok := true
			for j in arr[Mesh.ARRAY_VERTEX].size():
				var w := 0.0
				for k in 4:
					w += arr[Mesh.ARRAY_WEIGHTS][4 * j + k]
				skin_ok = skin_ok and absf(w - 1.0) < 0.001
			t.ok(skin_ok, "sleeve weights preserve unit sum")
		for id in ["elaina", "fran"]:
			var actor := Actor.create("char_" + id, "res://assets/web/models/journey/%s.glb" % id)
			_geometry(t, actor)
			if id == "elaina":
				t.eq(actor._climb_panels.size(), 4, "coat, facing, hem and its raised trim share the wall fold")
				for mi in actor._climb_panels:
					var shape := mi.mesh.surface_get_blend_shape_arrays(0)
					var base: PackedVector3Array = mi.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
					var gathered: PackedVector3Array = shape[1][Mesh.ARRAY_VERTEX]
					var valid := gathered.size() == base.size()
					var max_lift := 0.0
					for j in base.size():
						if base[j].y >= 0.916:
							valid = valid and base[j].is_equal_approx(gathered[j])
						max_lift = maxf(max_lift, gathered[j].y - base[j].y)
					t.ok(valid and max_lift > 0.12 and max_lift < 0.155, "%s gathers only below the waist, lift %.3f m" % [mi.name, max_lift])
			actor.free()
	else:
		t.ok(not player.actor.skeleton.has_node("CostumeDetail"), "low skips extra surfaces")
		var original := player.actor.skeleton.get_node_or_null("apprentice_blouse") as MeshInstance3D
		t.ok(original and original.mesh.surface_get_array_len(0) == 518, "low keeps the original sleeve mesh")
	var sky = g.sys("sky")
	var lens := Camera3D.new()
	g.world_root.add_child(lens)
	lens.fov = 32.0
	sky._portrait_frame = -1
	sky.offer_portrait(lens, lens.global_position + Vector3.BACK)
	sky.offer_portrait(lens, lens.global_position + Vector3(1, 0, -1))
	sky.offer_portrait(lens, lens.global_position + Vector3.FORWARD * 6.0)
	t.eq(sky._portrait_frame, -1, "background and off-screen heads do not set focus")
	lens.fov = 60.0
	sky.offer_portrait(lens, lens.global_position + Vector3.FORWARD)
	t.eq(sky._portrait_frame, -1, "gameplay lens stays clear")
	lens.fov = 32.0
	sky.offer_portrait(lens, lens.global_position + Vector3.FORWARD * 1.2)
	t.eq(sky._portrait_frame >= 0, g.quality.get("name") in ["high", "ultra"], "close focus only on high and ultra")
	lens.free()
	var pool = water.add_body(50.0, 50.0, 12.0, 8.0, 8.0, 1.0, true)
	t.eq(player.water_surface_at(50.0, 50.0), 12.0, "local pool is above sea level")
	t.eq(player.sea_level(), 0.0, "ocean datum stays unchanged")
	water.remove_body(pool)
	var craft = g.sys("craft")
	var physics = g.sys("physics")
	var site := Vector3(-455.0, player.height_at(-455.0, 150.0) + 4.0, 150.0)
	var temp = water.add_body(site.x, site.z, site.y, 10.0, 10.0)
	var crate: CraftPart = craft.spawn("crate", site + Vector3.RIGHT * 2.0)
	t.ok(is_equal_approx(crate.water_level(), site.y), "craft sees a live elevated pool")
	t.ok(is_equal_approx(physics._water_at(site.x, site.z), site.y), "debris sees a live elevated pool")
	player.teleport(site)
	t.ok(player.state == "swim" and is_equal_approx(player.pos.y, site.y), "teleport swims on the visible pool")
	craft.remove_part(crate)
	water.remove_body(temp)
	t.eq(physics._water_at(site.x, site.z), -INF, "temporary pool releases dry ground")
	var o: Vector3 = player.use_arena()
	var old_mode: String = g.mode
	g.mode = "play"
	var p := o + Vector3(0.0, 20.0, -38.0)
	player.teleport(p)
	for i in 48:
		await t.physics_frame
	var pose: ActorPose = player.actor.pose
	t.ok(pose.support > 0.8 and pose.sole_l.z > 0.15 and pose.sole_r.z > 0.15, "both feet follow the 0.3 rad hill")
	t.ok(player.actor.skeleton.get_bone_global_pose(pose._b.footL).is_finite(), "finite leg solver on slope")
	player.teleport(p + Vector3.UP * 18.0, false)
	t.eq(pose.support, 0.0, "warp releases contacts")
	t.eq(player.actor._relative_wind, Vector3.ZERO, "warp clears apparent wind")
	player.use_world()
	g.mode = old_mode
	await t.settle_crowds()
