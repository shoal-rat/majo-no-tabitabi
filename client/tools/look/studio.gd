extends "res://tools/audit/sweep/probe.gd"
## The look studio: one running game that takes orders, so a shader or mesh change is on a frame in seconds instead of
## a fresh boot per try.
##   tools/look/studio.sh <name> do '<order as JSON>'      send an order, wait for it, print what it said
## An order: {"reload": [shader / shaderinc paths], "kit": true (tree meshes and leaf atlas from disk),
##   "rows": <setups file> , "views": ["name", …] or [row, …], "prefix": "a_", "post": {post uniform: value},
##   "parade": {"at": [x, z], "species": ["oak", …] (default: all), "gap": 11, "row": 5, "back": 20, "hour": 10}  the kit's trees in rows,
##   "globals": {global shader uniform: value}, "expr": "GDScript expression, inputs G and R", "fast": true (short waits), "quit": true,
##   "who": [u, v] (of the last view, 0..1 from the top left): what the ray there passes through, nearest first, by node and shader}
## Rows are those of tools/audit/sweep/probe.gd (cam, look, rel, hour, weather, fov, her, npc …); frames go to
## .tmp/sweep/img/<prefix><name>.png. It leaves by itself after 3 idle minutes.

const IDLE_S := 180.0
var _dir := ""


func setup(R) -> void:
	_R = R
	_dir = ProjectSettings.globalize_path("res://.tmp/studio/" + str(G.params.get("studio", "a")))
	DirAccess.make_dir_recursive_absolute(_dir)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://.tmp/sweep/img"))
	R.cam.rig = _pose_probe
	var last := ""
	var idle := Time.get_ticks_msec()
	_say("ready", "")
	while true:
		var f := FileAccess.get_file_as_string(_dir + "/order.json") if FileAccess.file_exists(_dir + "/order.json") else ""
		var o = JSON.parse_string(f) if f != "" else null
		if not (o is Dictionary) or str(o.get("id", "")) == last:
			if Time.get_ticks_msec() - idle > IDLE_S * 1000.0:
				break
			OS.delay_msec(60)
			continue
		last = str(o.id)
		if o.get("quit", false):
			_say(last, "bye")
			break
		var said: String = await _do(R, o)
		_say(last, said)
		idle = Time.get_ticks_msec()
	R.get_tree().quit()


func _say(id: String, text: String) -> void:
	var f := FileAccess.open(_dir + "/done.tmp", FileAccess.WRITE)
	f.store_string(id + "\n" + text)
	f.close()
	DirAccess.rename_absolute(_dir + "/done.tmp", _dir + "/done.txt")


func _do(R, o: Dictionary) -> String:
	var said := PackedStringArray()
	for p in o.get("reload", []):
		var r = load(str(p))
		if r is Shader or r is ShaderInclude:
			r.code = FileAccess.get_file_as_string(str(p))
		else:
			said.append("not a shader: " + str(p))
	if o.get("kit", false):
		load("res://systems/world/tree_kit.gd").reload()
	for k in o.get("post", {}):
		R.sky.post_mat.set_shader_parameter(k, _value(o.post[k]))
	for k in o.get("globals", {}):
		RenderingServer.global_shader_parameter_set(k, _value(o.globals[k]))
	if o.has("expr"):
		var e := Expression.new()
		if e.parse(str(o.expr), ["G", "R"]) == OK:
			said.append(str(e.execute([G, R], self)))
		else:
			said.append(e.get_error_text())
	if o.has("count"):
		said.append(_count(R, int(o.count)))
	var rows: Array = []
	var from = JSON.parse_string(FileAccess.get_file_as_string(str(o.rows))) if o.has("rows") else []
	for v in o.get("views", []):
		if v is Dictionary:
			rows.append(v)
		else:
			rows.append_array(from.filter(func(r): return str(r.name) == str(v)))
	var pre := str(o.get("prefix", "s_"))
	if o.has("parade"):
		rows.append_array(_parade(o.parade))
	for row in rows:
		if row.has("plant"):
			_plant(R, row)
		await _view(R, row, bool(o.get("fast", false)))
		if o.has("post"):   # the sky writes its own grade every frame
			for k in o.post:
				R.sky.post_mat.set_shader_parameter(k, _value(o.post[k]))
		RenderingServer.force_draw(false, 0.0)
		RenderingServer.force_draw(false, 0.0)
		R.get_viewport().get_texture().get_image().save_png(ProjectSettings.globalize_path("res://.tmp/sweep/img/%s%s.png" % [pre, row.name]))
		if row.has("mirror"):      # what the water's mirror holds
			var M = G.sys("water").mirror
			M.vp.get_texture().get_image().save_png(ProjectSettings.globalize_path("res://.tmp/sweep/img/%s%s_mirror.png" % [pre, row.name]))
			said.append("mirror %s level %.2f near %.2f far %.0f fov %.1f eye %s look %s crop %s" % [M.vp.size, M.level, M.cam.near, M.cam.far, M.cam.size, M.cam.global_position, -M.cam.global_basis.z, M.crop])
		var vr: RID = R.sky.view.get_viewport_rid()
		said.append("%s%s prims %d + %d" % [pre, row.name,
			RenderingServer.viewport_get_render_info(vr, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE, RenderingServer.VIEWPORT_RENDER_INFO_PRIMITIVES_IN_FRAME),
			RenderingServer.viewport_get_render_info(vr, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_SHADOW, RenderingServer.VIEWPORT_RENDER_INFO_PRIMITIVES_IN_FRAME)])
	if o.has("who"):
		said.append(_who(R, Vector2(o.who[0], o.who[1])))
	return "\n".join(said)


## Everything whose box the ray through that point of the picture crosses.
func _who(R, uv: Vector2) -> String:
	var cam: Camera3D = R.get_viewport().get_camera_3d()
	var at: Vector2 = uv * R.get_viewport().get_visible_rect().size
	var from := cam.project_ray_origin(at)
	var dir := cam.project_ray_normal(at)
	var hits := []
	var stack: Array = [R.get_tree().root]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		stack.append_array(n.get_children())
		if not (n is GeometryInstance3D) or not (n as GeometryInstance3D).is_visible_in_tree():
			continue
		var g := n as GeometryInstance3D
		var box: AABB = g.global_transform * (g.custom_aabb if g.custom_aabb.size != Vector3.ZERO else g.get_aabb())
		var hit = box.intersects_ray(from, dir)
		if hit == null:
			continue
		var m: Material = g.material_override
		if m == null and g is MeshInstance3D and g.mesh and g.mesh.get_surface_count():
			m = (g as MeshInstance3D).get_active_material(0)
		elif m == null and g is MultiMeshInstance3D and g.multimesh and g.multimesh.mesh and g.multimesh.mesh.get_surface_count():
			m = g.multimesh.mesh.surface_get_material(0)
		var what: String = m.shader.resource_path.get_file() if m is ShaderMaterial and m.shader else m.get_class() if m else "-"
		hits.append([from.distance_to(hit), "%7.0f m  %-24s %s  box %s" % [from.distance_to(hit), what, str(g.get_path()).right(80), box]])
	hits.sort_custom(func(a, b): return a[0] < b[0])
	return "\n".join(hits.slice(0, 40).map(func(h): return h[1]))


## Triangles the current view submits, by who draws them: the `top` largest groups. Whole MultiMeshes count when their
## box touches the view, as the engine draws them. "s" = also a shadow caster.
func _count(R, top: int) -> String:
	var cam: Camera3D = R.get_viewport().get_camera_3d()
	var planes := cam.get_frustum()
	var sums := {}
	var stack: Array = [R.get_tree().root]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		stack.append_array(n.get_children())
		if not (n is GeometryInstance3D) or not (n as GeometryInstance3D).is_visible_in_tree():
			continue
		var g := n as GeometryInstance3D
		var tris := 0
		var many := 1
		var mesh: Mesh = null
		if g is MultiMeshInstance3D and g.multimesh:
			mesh = g.multimesh.mesh
			many = g.multimesh.visible_instance_count if g.multimesh.visible_instance_count >= 0 else g.multimesh.instance_count
		elif g is MeshInstance3D:
			mesh = g.mesh
		if mesh == null:
			continue
		for i in mesh.get_surface_count():
			var len := (mesh as ArrayMesh).surface_get_array_index_len(i) if mesh is ArrayMesh else 0
			if len <= 0 and mesh is ArrayMesh:
				len = (mesh as ArrayMesh).surface_get_array_len(i)
			tris += len / 3
		if tris * many == 0:
			continue
		var box := g.global_transform * g.get_aabb()
		var d := box.get_center().distance_to(cam.global_position)
		var seen := (g.visibility_range_end <= 0.0 or d < g.visibility_range_end + g.visibility_range_end_margin) and d >= g.visibility_range_begin
		if seen:
			for pl in planes:
				if pl.distance_to(box.get_support(-pl.normal)) > 0.0:
					seen = false
					break
		var key := str(g.name).rstrip("0123456789_")
		var up := g.get_parent()
		key = (str(up.name).rstrip("0123456789_-") if up else "") + "/" + key
		var row: Array = sums.get_or_add(key, [0, 0, 0, 0])
		if seen:
			row[0] += tris * many
			row[1] += 1
			row[3] += many
		if g.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
			row[2] += tris * many
	var keys := sums.keys()
	keys.sort_custom(func(a, b): return sums[a][0] + sums[a][2] > sums[b][0] + sums[b][2])
	var out := PackedStringArray(["%-46s %9s %6s %8s %9s" % ["group", "seen k", "draws", "inst", "casters k"]])
	for k in keys.slice(0, top):
		out.append("%-46s %9.1f %6d %8d %9.1f" % [k.right(46), sums[k][0] / 1000.0, sums[k][1], sums[k][3], sums[k][2] / 1000.0])
	return "\n".join(out)


## One view per handful of species; each is planted on the same spot just before its picture is taken.
func _parade(o: Dictionary) -> Array:
	var names: Array = o.get("species", load("res://systems/world/tree_kit.gd")._rows().keys().filter(func(k): return k != ""))
	var per := int(o.get("row", 5))
	var out := []
	for i in range(0, names.size(), per):
		var row := o.duplicate()
		row.merge({"name": "row%d" % (i / per), "plant": names.slice(i, i + per), "hour": 10.0, "fov": 50.0}, false)
		out.append(row)
	return out


func _plant(R, o: Dictionary) -> void:
	var W = G.sys("world")
	W.grove.drop("parade")
	var n: int = o.plant.size()
	var x0 := float(o.at[0])
	var z := float(o.at[1])
	var s := float(o.get("scale", 1.2))
	for i in n:
		var id := str(o.plant[i])
		var x := x0 + (i - (n - 1) * 0.5) * float(o.get("gap", 11.0))
		W.grove.add("parade", "flora_" + id, PackedFloat32Array([s, 0, 0, x, 0, s, 0, W.height_at(x, z), 0, 0, s, z,
			0.68 if id.begins_with("ginkgo") else 0.22, 0.40, 0.10, 0, 1, 1, 1, 0]))
	var back := float(o.get("back", 20.0))
	var y: float = W.height_at(x0, z)
	o["cam"] = [x0, maxf(y, W.height_at(x0, z + back)) + float(o.get("eye", 1.9)), z + back]
	o["look"] = [x0, y + float(o.get("up", 4.0)), z]


func _value(v) -> Variant:
	if v is Array:
		return Vector4(v[0], v[1], v[2], v[3]) if v.size() == 4 else Vector3(v[0], v[1], v[2]) if v.size() == 3 else Vector2(v[0], v[1])
	return v


var _line: Node3D            # the people of a line-up


## "people": {"ids": ["fran", "saya", "her:elaina"], "at": [x, z], "yaw", "gap", "pose", "face": [name, weight], "view", "d", "h",
## "lh"}: people of systems/cast (or her in an outfit) side by side on one spot, in their own colours, wherever the story is.
func _line_up(o: Dictionary, mid: Vector3, yaw: float) -> void:
	var C = G.sys("cast")
	var Cast = C.get_script()
	_line = Node3D.new()
	G.sys("world").root.add_child(_line)
	var side := Vector3(cos(yaw), 0.0, -sin(yaw)) * float(o.get("gap", 0.8))
	for i in o.ids.size():
		var id := str(o.ids[i])
		var asset := ""
		var path := ""
		if id.begins_with("her:"):
			for w: Dictionary in load("res://systems/player/wardrobe.gd").OUTFITS:
				if w.id == id.substr(4):
					asset = w.asset
					path = "res://assets/web/models/" + w.file
		else:
			for n in C.list:
				if n.id == id:
					asset = n.asset
					path = n.path
		var a = load("res://actors/actor.gd").create(asset, path, load("res://actors/groom.gd").OWN.get(id, "")) if path else null
		if a == null:
			continue
		load("res://actors/faces.gd").wear(a, id)
		a.use_pose_palette()
		var stand := Node3D.new()
		_line.add_child(stand)
		stand.add_child(a)
		stand.position = mid + side * (i - (o.ids.size() - 1) * 0.5)
		stand.position.y = G.sys("world").height_at(stand.position.x, stand.position.z)
		stand.rotation.y = yaw
		a.blink_enabled = false
		a.fidgets = false
		a.play(str(o.get("pose", "idle")))
		if a.current in ["sit", "sit_ground"]:      # the cloth laid over the lap, as systems/cast/cast.gd does it
			var folds = load("res://actors/bench_cloth.gd").new()
			folds.install(a)
			folds.tick(a, 1.0)
		if o.has("face"):
			a.set_expression(str(o.face[0]), float(o.face[1]), 30.0)
		if C.tint.has(id):
			C.Travellers.paint(a, C.tint[id])
		if C.hair.get(id) != null:
			Cast.set_colour(a, "Hair", int(C.hair[id]))
		for r in C.paint_set.get(id, []):
			Cast.set_colour(a, str(r[0]), int(r[1]))


var _at := ""

func _view(R, row: Dictionary, fast: bool) -> void:
	var h := float(row.get("hour", 12.0))
	var here := JSON.stringify([row.get("cam"), row.get("look"), row.get("rel"), row.get("her"), row.get("npc"), row.get("people")])
	_wx = row.get("weather", null)
	_hold_water(float(row.wtime) if row.has("wtime") else -1.0)
	var wx := {"cover": float(_wx.cover), "rain": float(_wx.rain)} if _wx is Dictionary else {"cover": 0.3, "rain": 0.0}
	if here == _at:   # the same stand: only the light may have changed
		R.weather(wx)
		await _tick(R, h, 24)   # (the sky in the water follows within a third of a second)
		return
	_cur = {}
	if _line:
		_line.queue_free()
		_line = null
	_clean(R)
	R.weather(wx)
	var cam := Vector3.ZERO
	var look := Vector3.ZERO
	if row.has("story"):
		await R.story(str(row.story[0]), str(row.story[2]))
		await _tick(R, h, 240)
	if row.has("npc"):
		var n: Dictionary = row.npc
		await _tick(R, h, 20)
		var C = G.sys("cast")
		var p = C.pos_of(str(n.id)) if C else null
		if p == null:
			return
		var d := Vector3(sin(float(n.face)), 0, cos(float(n.face)))
		await R.place(Vector3(p.x + d.x * 5.0, 0.0, p.z + d.z * 5.0), float(n.face) + PI)
		await _tick(R, h, 60)
		var q: Vector3 = C.pos_of(str(n.id))
		cam = q + d * float(n.get("d", 1.9)) + Vector3(d.z, 0, -d.x) * float(n.get("side", 0.0)) + Vector3(0, float(n.get("h", 1.5)), 0)
		look = q + Vector3(0, float(n.get("lh", 1.35)), 0)
	elif row.has("people"):
		var o: Dictionary = row.people
		await _tick(R, h, 10)
		var yaw := float(o.get("yaw", 0.0))
		var d := yaw + float(o.get("view", 0.0))
		var mid := Vector3(float(o.at[0]), 0.0, float(o.at[1]))
		await R.place(mid - Vector3(sin(d), 0.0, cos(d)) * 14.0, yaw)
		mid.y = R.ground(mid.x, mid.z)
		_line_up(o, mid, yaw)
		await _tick(R, h, 60)
		cam = mid + Vector3(sin(d), 0.0, cos(d)) * float(o.get("d", 5.0)) + Vector3.UP * float(o.get("h", 1.3))
		look = mid + Vector3.UP * float(o.get("lh", 0.85))
	elif row.has("her"):
		var hr: Dictionary = row.her
		await _tick(R, h, 10)
		var hy := float(hr.get("yaw", 0.0)) + (atan2(R.sky.sun_dir.x, R.sky.sun_dir.z) if hr.has("sun") else 0.0)
		if hr.has("outfit"):
			await R.P.set_outfit(str(hr.outfit), true)
		await R.place(Vector3(float(hr.at[0]), 0.0, float(hr.at[1])), hy)
		var ha = R.P.actor
		if ha and "blink_enabled" in ha:
			ha.blink_enabled = false
			ha.fidgets = false
			ha.set_expression("blink", 0.0)
		await _tick(R, h, 40)
		var va := hy + float(hr.get("view", 0.0))
		cam = R.P.pos + Vector3(sin(va), 0, cos(va)) * float(hr.get("d", 3.0)) + Vector3(0, float(hr.get("h", 1.2)), 0)
		look = R.P.pos + Vector3(0, float(hr.get("lh", 0.9)), 0)
	else:
		var ac := _abs_cam(row)
		cam = ac.cam
		look = ac.look
		if row.get("rel", false):
			cam.y += R.ground(cam.x, cam.z)
			look.y += R.ground(look.x, look.z)
		var dd := Vector2(look.x - cam.x, look.z - cam.z).normalized()
		var pp := Vector2(cam.x, cam.z) - dd * 7.0
		if row.has("hero"):
			R.P.teleport(Vector3(row.hero[0], row.hero[1], row.hero[2]), true)
		else:
			await R.place(Vector3(pp.x, 0.0, pp.y), atan2(dd.x, dd.y))
	_cur = {"cam": cam, "look": look, "fov": float(row.get("fov", 50.0))}
	R.settle(cam)
	var places = G.sys("regions")
	if places:
		places.settle(R.P.pos)
	await _tick(R, h, 45 if fast else 110)
	R.settle(cam)
	await _tick(R, h, 12)
	_at = here
