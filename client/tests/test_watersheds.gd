extends RefCounted
## Physical and ecological connections across the landform, life and
## exploration systems. No media or external services required.

func run(t) -> void:
	await t.boot()
	var game = t.root.get_node("G")
	var w = game.sys("world")
	t.ok(w.landforms != null,"landform builder loads")
	if not w.landforms:
		return
	w.landforms.settle()
	var streams = w._mp.streams
	t.eq(streams.runs.size(),6,"delta arms, both sides of the divide and the glacier")
	t.eq(streams.outlets.size(),3,"two tepui ledges and one chalk spillway")
	for run in streams.runs:
		var points: PackedVector4Array = run.samples
		var downhill := true
		var covered := true
		var gap := 0.0
		for i in points.size():
			var p := points[i]
			if i:
				var q := points[i-1]
				downhill = downhill and p.y <= q.y+0.001 and p.w > 0 and p.is_finite()
			covered = covered and streams.submerged(p.x,p.z)
			if run.site != "alpine":
				gap = maxf(gap, w.height_at(p.x,p.z)-p.y)
		t.ok(downhill and covered, str(run.site)+" is downhill and excludes trees")
		t.ok(gap < 0.09, "%s water clears its bed (%.2f)" % [str(run.site),gap])
	t.ok(streams.submerged(92,-648) and not streams.submerged(92,-622),"the tarn has a dry margin")
	t.ok(w._mp.ground_cyl([92,85,96,-648,0.5,0],w).is_empty(),"a removed tree also loses its trunk collider")
	var peak: Dictionary = w.landforms.L.summit
	t.ok(absf(w.height_at(peak.x,peak.z)-peak.y)<0.1,"snow shoulder preserves the peak")
	t.ok(w.ground_normal(peak.x+1,peak.z-1).y > 0.84,"the crest has a landing")
	var crest := Vector3(peak.x,peak.y,peak.z)
	w.set_process(false)                       # the streaming follows her and takes a tile far from her away again
	w.settle(crest)
	await t.frames(3)
	for i in 2:
		await t.physics_frame                  # a new body answers rays after a physics step (three quick frames can hold none)
	var space: PhysicsDirectSpaceState3D = w.root.get_world_3d().direct_space_state
	var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(crest+Vector3.UP*9,crest-Vector3.UP*2))
	t.ok(not hit.is_empty() and absf(hit.position.y-crest.y)<0.12,"summit collision at the crest")
	w.set_process(true)
	for m in w.landforms.root.get_children():
		if m is MeshInstance3D and str(m.name).begins_with("wonder_alpine"):
			t.ok(m.get_aabb().end.y < crest.y,"no decorative shard above the landing")
	_connections(t,w)
	await t.frames(3)
	_fords(t,w)
	_island_rims(t,w)
	_observations(t,game)


func _island_rims(t,w) -> void:
	var space: PhysicsDirectSpaceState3D = w.root.get_world_3d().direct_space_state
	for island: Dictionary in w.landforms.L.isles:
		var spring := Vector3.ZERO
		for pool: Dictionary in w.landforms.L.pools:
			if pool.get("isle","") == island.id:
				spring = Vector3(pool.x,pool.level,pool.z)
		var under := space.intersect_ray(PhysicsRayQueryParameters3D.create(spring+Vector3.UP*2,spring-Vector3.UP*2))
		t.ok(not under.is_empty() and under.position.y<spring.y and under.position.y>spring.y-0.65,
			"wadeable contact below the spring "+island.id)
		for f: Dictionary in w.landforms.L.falls:
			if f.id != "fall_"+str(island.id):
				continue
			var p := Vector3(f.top[0],f.top[1],f.top[2])
			var out := Vector3(f.out[0],0,f.out[1]).normalized()
			for k in range(-2,3):
				var eye := p + out*7.0 + Vector3.UP.cross(out)*3.2*k
				var overhead := space.intersect_ray(PhysicsRayQueryParameters3D.create(eye+Vector3.UP*3,eye-Vector3.UP*8))
				t.ok(overhead.is_empty(),"clear of rock beyond the island lip "+str(eye))


func _fords(t,w) -> void:
	var body: StaticBody3D = w.landforms.root.get_node("landform_solid")
	var space: PhysicsDirectSpaceState3D = body.get_world_3d().direct_space_state
	var count := 0
	for child in body.get_children():
		if not str(child.name).begins_with("ford_"):
			continue
		var faces: PackedVector3Array = child.shape.get_faces()
		t.eq(faces.size(),5*8*9,"five octagonal stepping stones")
		for i in 5:
			var p := faces[i*8*9+7]
			var probe := p.lerp(faces[i*8*9+6],0.21)
			var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(probe+Vector3.UP,probe-Vector3.UP))
			t.ok(not hit.is_empty() and hit.collider == body and hit.normal.y > 0.95 and absf(hit.position.y-probe.y)<0.02,
				"solid underfoot at %s" % str(p))
			count += 1
	t.eq(count,10,"two creeks have crossings")
	var rocks := 0                                 # she walked through the boulders at the foot of the chalk and of the bays
	var soft := 0
	for child in body.get_children():
		if not str(child.name).begins_with("rocks_"):
			continue
		var faces: PackedVector3Array = child.shape.get_faces()
		for k in range(0,faces.size(),45*7):           # 15 faces a boulder, the third has its top for a corner
			var probe := faces[k+7].lerp(faces[k+6],0.2)
			var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(probe+Vector3.UP*0.5,probe-Vector3.UP))
			rocks += 1
			if hit.is_empty() or hit.position.y < probe.y-0.03:
				soft += 1
	t.ok(rocks > 40 and soft == 0,"the big boulders of the shores hold her (%d of %d do not)" % [soft,rocks])


func _connections(t,w) -> void:
	var mouths := PackedVector3Array()
	var crests := PackedVector3Array()
	var rims: Array[PackedVector3Array] = []
	var ends: Array[PackedVector3Array] = []
	var airborne := false
	for m in w.landforms.root.get_children():
		if not (m is MeshInstance3D and m.material_override is ShaderMaterial):
			continue
		if m.material_override.shader != preload("res://render/falls.gdshader"):
			continue
		var data: Array = m.mesh.surface_get_arrays(0)
		var v: PackedVector3Array = data[Mesh.ARRAY_VERTEX]
		var mode := int(m.material_override.get_shader_parameter("mode"))
		if mode == 0:
			var start: Vector3 = v[0]
			var n := 11 if w.landforms._q == "low" else 25
			var last := v.size()-1-n/2
			while last >= n and absf(v[last].y-start.y)>0.001:
				last -= n
			if last >= 0:
				crests.append(v[last])
				rims.append(v.slice(last-n/2,last+n/2+1))
		elif mode == 1:
			var uv2: PackedVector2Array = data[Mesh.ARRAY_TEX_UV2]
			airborne = airborne or uv2[-1].x < 0.0
		elif mode == 3:
			var uv: PackedVector2Array = data[Mesh.ARRAY_TEX_UV]
			var cols := roundi(1.0 / (uv[-1].x - uv[-2].x))
			var row := v.slice(v.size()-cols-1)
			var end := row[cols/2]
			for f in w.landforms.L.falls:
				var p := Vector3(f.top[0],f.top[1],f.top[2])
				if end.distance_to(p) < 17.0:
					mouths.append(end)
					ends.append(row)
					break
	t.ok(airborne,"impact drops share the mist mesh")
	t.eq(mouths.size(),5,"two springs, two delta arms and the cliff meet falling sheets")
	var matched := 0
	for i in mouths.size():
		var p := mouths[i]
		var d := INF
		var best := -1
		for j in crests.size():
			if p.distance_to(crests[j]) < d:
				best = j
				d = p.distance_to(crests[j])
		t.ok(d<0.7,"mouth %s overlaps the fall's first row (%.2f)" % [str(p),d])
		if best < 0 or ends[i].size() != rims[best].size():
			continue
		var gap := 0.0
		for j in ends[i].size():
			gap = maxf(gap, ends[i][j].distance_to(rims[best][j]))
		t.ok(gap<0.52,"full surveyed brink overlaps, including the outermost lanes")
		matched += 1
	t.eq(matched,3,"both forks and the coastal fall share full survey rows")


func _observations(t,game) -> void:
	var life = game.sys("life")
	var small = life.modules.small
	var wilds = game.sys("wilds")
	var w: Dictionary = wilds.wstate()
	var seen := {}
	var stars_before: int = w.stars.size()
	for site in small.refuges.sites:
		seen[site.id] = true
		t.ok(life.field_site(site.at)==site,"reachable field stop "+site.id)
		t.ok(life.field_site(site.at+Vector3.UP*15.0)==null,"no triggering from high above")
		small.clear()
		small._residents(site,12.0,0.0)
		small._residents(site,12.0,0.0)
		t.eq(small.groups.size(),1,"one local group "+site.id)
		var g = small.groups[0]
		t.eq(g.def.id,site.day,"day species")
		small.brains.dt = 0.04
		for i in 50:
			small.brains.time += 0.04
			small.brains.update_group(g)
		var supported := true
		for a in g.agents:
			supported = supported and is_finite(a.y) and a.y >= site.nest.y-0.1
		t.ok(supported,"residents stay above the spring, lake or ledge")
		small._residents(site,20.0,0.0)
		t.ok(g.leaving and (site.dusk.is_empty() or small.groups[0].def.id==site.dusk),"night shift "+site.id)
		small._residents(site,11.0,0.91)
		if site.id=="tarn":
			var frogs = small.groups[0]
			t.eq(frogs.def.id,"frogs","rain brings out frogs")
			var brain = small.brains
			brain.pvalid = true
			brain.px = site.at.x
			brain.py = site.at.y
			brain.pz = site.at.z
			brain.update_group(frogs)
			for frog in frogs.agents:
				t.ok(frog.into and frog.hz1 < site.at.z and absf(frog.hy1+0.05-site.at.y)<0.001,
					"startled frog dives at the tarn waterline")
			brain.pvalid = false
		else:
			t.ok(small.groups[0].leaving,"heavy rain suppresses flight")
	t.eq(seen.size(),9,"distinct observation sites")
	small.clear()
	var site = small.refuges.sites[0]
	var pos: Vector3 = site.at
	for i in 9:
		wilds._observe(pos,w,0.0,true)
	t.ok(not w.seen.has(site.key),"no flyby reward")
	for i in 5:
		wilds._observe(pos,w,0.0,false)
	wilds._observe(pos+Vector3.RIGHT*100.0,w,0.0,false)
	for i in 4:
		wilds._observe(pos,w,0.0,false)
	t.ok(not w.seen.has(site.key),"interrupting the pause resets it")
	for i in 8:
		wilds._observe(pos,w,0.0,false)
	t.ok(w.seen.has(site.key) and not w.sighted.is_empty(),"a quiet stop marks nearby stars")
	t.eq(w.stars.size(),stars_before,"sighting does not grant stars")
	var count: int = wilds.last_toasts.size()
	wilds._time += 9.0
	for i in 12:
		wilds._observe(pos,w,0.0,false)
	t.eq(wilds.last_toasts.size(),count,"one note per save per site")
