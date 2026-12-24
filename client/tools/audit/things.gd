extends SceneTree
## What one sees against what stops one, place by place (stands.gd). Everything drawn near a place that looks hard (walls, rock,
## timber, furniture; no leaves, cloth, water, light, people) is set up a second time as a body on a layer of its own, and rays
## go through both worlds. Headless, read-only.
##
##   tools/godot.sh --headless --fixed-fps 30 --path . -s res://tools/audit/things.gd -- --nosave --god --seed=1 --of=3
##       [--only=<regex>] [--out=<rows.jsonl>] [--dump=<folder>: the triangles, for hanging.py] [--survey: shaders met, hard or soft]
##
## Rows (cells of 2 m, with how many rays):
##   ghost    a drawn thing in her way that lets her through: seen within 1.4 m of a place where she can stand, no solid behind it
##   unseen   a solid she would run into where nothing is drawn         nofloor  a drawn top (roof, deck, rock) that does not hold her
##   air      a solid top with nothing drawn on it                      overlap  a solid deep in another body's
##   lens     (--lens) the follow camera in or right at a drawn surface, or under the land; `behind`: her head hidden from it

const Stands := preload("res://tools/audit/stands.gd")
const SEEN := 1 << 22
const HARD_ALPHA := 0.99
## Shaders of what gives way, by the words of the file's name.
const SOFT := ["grass", "flower", "petal", "stem", "leaf", "crown", "card", "water", "sea", "mist", "wisp", "vapor", "steam", "glow", "flame",
	"shaft", "patch", "falls", "stream", "aurora", "bird", "seabird", "wind", "breath", "column", "sky", "mote", "cloth", "silk", "paper",
	"feather", "cloud", "rune", "glint", "contact", "veil", "rain", "bead", "fish", "frog", "insect", "jelly", "rush", "cel", "strand", "wool",
	"picture", "ink", "still", "pale", "gem", "sail", "star", "light", "smoke", "window", "pane", "lake", "understory", "regalia", "body",
	"highlight", "outline", "impact", "sprite", "particles", "beam", "circle", "litter", "coat", "flora", "botany", "facade", "projector",
	"butterflies", "gecko", "dial", "knot", "linen", "rays", "sun", "glimmer", "keep", "tell", "stains", "marks"]

var g
var P
var W
var rows := {}
var bodies := {}                 # instance id → {body, box, name, faces}
var cache := {}
var survey := {}
var label := ""
var out := ""
var dump := ""
var _bin: FileAccess
var _index: FileAccess
var _put := {}                   # instance id → [offset, triangles] in the dump
var _ray := PhysicsRayQueryParameters3D.new()
var _shape := PhysicsShapeQueryParameters3D.new()
var _ss: PhysicsDirectSpaceState3D
var _holder: Node3D
var _eyes := false
var _rng := RandomNumberGenerator.new()


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var opts := {}
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--"):
			var kv := a.substr(2).split("=", true, 1)
			opts[kv[0]] = kv[1] if kv.size() > 1 else "1"
	change_scene_to_file("res://scenes/boot.tscn")
	await process_frame
	g = root.get_node("G")
	if not g.booted_ok:
		await g.booted
	P = g.sys("player")
	W = g.sys("world")
	var sv = g.sys("save")
	sv.disabled = true
	await sv.flow.start_journey("new")
	var at := str(opts.get("story", "flowers.woods")).split(".")
	g.sys("quests").debug_skip_to(at[0], at[1])
	g.sys("combat").camps_enabled = true
	for i in 40:
		await process_frame
	_holder = Node3D.new()
	root.add_child(_holder)
	out = str(opts.get("out", ""))
	dump = str(opts.get("dump", ""))
	_eyes = opts.has("lens")
	_rng.seed = 4242
	if dump != "":
		DirAccess.make_dir_recursive_absolute(dump)
		_bin = FileAccess.open("%s/faces_%s.bin" % [dump, opts.get("seed", "1")], FileAccess.WRITE)
		_index = FileAccess.open("%s/stands_%s.jsonl" % [dump, opts.get("seed", "1")], FileAccess.WRITE)
	var list: Array = Stands.places(g, W)
	if opts.has("only"):
		var re := RegEx.create_from_string(str(opts.only))
		list = list.filter(func(r): return re.search(r[0]) != null)
	list.sort_custom(func(a, b): return snappedf(a[1].x, 400.0) < snappedf(b[1].x, 400.0) or (snappedf(a[1].x, 400.0) == snappedf(b[1].x, 400.0) and a[1].y < b[1].y))
	var n := int(opts.get("seed", "1")) - 1
	var of := int(opts.get("of", "1"))
	var t0 := Time.get_ticks_msec()
	for i in list.size():
		if i * of / list.size() == n:
			await _stand(list[i])
			_write()
	_write()
	if opts.has("survey"):
		var by := survey.keys()
		by.sort_custom(func(a, b): return survey[a][1] > survey[b][1])
		for k in by:
			print("[survey] %s %s  %d nodes, %d triangles: %s" % ["hard" if survey[k][3] else "soft", k, survey[k][0], survey[k][1], survey[k][2]])
	print("[things] %d rows in %.1f min" % [rows.size(), (Time.get_ticks_msec() - t0) / 60000.0])
	quit()


func _stand(row: Array) -> void:
	label = row[0]
	var mid: Vector2 = row[1]
	var r := clampf(float(row[2]) + 10.0, 18.0, 30.0)
	P.put(Vector3(mid.x, W.height_at(mid.x, mid.y), mid.y), true)
	for i in 26:
		await process_frame
	_look(mid, r + 2.0)
	for i in 2:
		await physics_frame
	_ss = root.world_3d.direct_space_state
	_walk_round(mid, r)
	_overlaps(mid, r)
	if dump != "":
		_store(mid, r)
	if _eyes:
		await _through_the_lens(mid, r)


## She stands here and there, the lens goes round her.
func _through_the_lens(mid: Vector2, r: float) -> void:
	var cam = g.sys("camera")
	var stood := 0
	for k in 40:
		if stood >= 5:
			break
		var q := mid + Vector2.RIGHT.rotated(_rng.randf() * TAU) * r * 0.6 * sqrt(_rng.randf())
		var land: float = W.height_at(q.x, q.y)
		var foot := _cast(Vector3(q.x, land + 2.4, q.y), Vector3(q.x, land - 3.0, q.y), 1, false)
		if foot.is_empty() or foot.normal.y < 0.75 or not W.fit(foot.position + Vector3.UP * 0.03):
			continue
		stood += 1
		P.teleport(foot.position + Vector3.UP * 0.02)
		for a in 8:
			cam.yaw = TAU * a / 8.0
			cam.pitch = [-0.18, -0.42, 0.12][a % 3]
			cam.snap()
			await process_frame
			await process_frame
			var eye: Vector3 = cam.cam.global_position
			var head: Vector3 = P.visual_pos + Vector3.UP * 1.38
			var close := INF
			var by := ""
			var inside := 0
			for d: Vector3 in [Vector3.UP, Vector3.DOWN, Vector3.LEFT, Vector3.RIGHT, Vector3.FORWARD, Vector3.BACK]:
				var h := _cast(eye, eye + d * 30.0, SEEN)
				if h.is_empty():
					continue
				if h.normal.dot(d) > 0.0:
					inside += 1
				if eye.distance_to(h.position) < close:
					close = eye.distance_to(h.position)
					by = _seen_name(h)
			if inside >= 5 or close < 0.07:
				_note("lens", eye, ("in " if inside >= 5 else "at ") + by, snappedf(close, 0.01))
			elif eye.y < W.height_at(eye.x, eye.z) + 0.02:
				_note("lens", eye, "under the land", 0.0)
			var see := _cast(eye, head, SEEN)
			if not see.is_empty():
				_note("behind", see.position, _seen_name(see), snappedf(eye.distance_to(see.position), 0.1))


# ---- the drawn world as bodies ---------------------------------------------------------------------------------------
func _look(mid: Vector2, r: float) -> void:
	for id in bodies.keys():
		if not is_instance_id_valid(id) or not _near(bodies[id].box, mid, r):
			if bodies[id].body:
				bodies[id].body.queue_free()
			bodies.erase(id)
	for n: GeometryInstance3D in g.world_root.find_children("*", "GeometryInstance3D", true, false):
		if not n.is_visible_in_tree() or n.visibility_range_begin > 12.0 or bodies.has(n.get_instance_id()):
			continue
		var box: AABB = n.global_transform * n.get_aabb()
		if not _near(box, mid, r):
			continue
		var faces := PackedVector3Array()
		if n is MeshInstance3D and n.mesh:
			if n.skin == null and n.skeleton.is_empty() or n.get_node_or_null(n.skeleton) == null or not n.get_node(n.skeleton) is Skeleton3D:
				faces = n.global_transform * _faces(n.mesh, n)
		elif n is MultiMeshInstance3D and n.multimesh and n.multimesh.mesh:
			var one := _faces(n.multimesh.mesh, n)
			if one.size() and n.multimesh.transform_format == MultiMesh.TRANSFORM_3D:
				var size: float = n.multimesh.mesh.get_aabb().size.length()
				var rows_: PackedFloat32Array = n.multimesh.buffer          # (without a renderer only this gives the places back)
				var wide := 12 + (4 if n.multimesh.use_colors else 0) + (4 if n.multimesh.use_custom_data else 0)
				var many: int = n.multimesh.visible_instance_count if n.multimesh.visible_instance_count >= 0 else n.multimesh.instance_count
				for i in mini(many, rows_.size() / wide):
					var o := i * wide
					var xf: Transform3D = n.global_transform * Transform3D(Basis(Vector3(rows_[o], rows_[o + 4], rows_[o + 8]), Vector3(rows_[o + 1], rows_[o + 5], rows_[o + 9]),
						Vector3(rows_[o + 2], rows_[o + 6], rows_[o + 10])), Vector3(rows_[o + 3], rows_[o + 7], rows_[o + 11]))
					if absf(xf.origin.x - mid.x) < r + size and absf(xf.origin.z - mid.y) < r + size and absf(xf.basis.determinant()) > 1e-6:
						faces.append_array(xf * one)
		var b: StaticBody3D = null
		if faces.size():
			b = StaticBody3D.new()
			b.collision_layer = SEEN
			b.collision_mask = 0
			b.set_meta("of", _path(n))
			var cs := CollisionShape3D.new()
			var sh := ConcavePolygonShape3D.new()
			sh.set_faces(faces)
			cs.shape = sh
			b.add_child(cs)
			_holder.add_child(b)
		# a MultiMesh is cut to this place: the next place cuts it anew
		bodies[n.get_instance_id()] = {"body": b, "box": box if n is MeshInstance3D else AABB(Vector3(mid.x, 0, mid.y), Vector3.ZERO), "name": _path(n), "faces": faces if dump != "" else PackedVector3Array()}


func _near(box: AABB, mid: Vector2, r: float) -> bool:
	return box.position.x < mid.x + r and box.end.x > mid.x - r and box.position.z < mid.y + r and box.end.z > mid.y - r


func _path(n: Node) -> String:
	return str(n.get_path()).trim_prefix(str(g.world_root.get_path()) + "/")


## The hard-looking triangles of a mesh, in its own frame.
func _faces(mesh: Mesh, n: GeometryInstance3D) -> PackedVector3Array:
	var ok := PackedInt32Array()
	for s in mesh.get_surface_count():
		var m: Material = n.material_override
		if m == null and n is MeshInstance3D:
			m = n.get_surface_override_material(s)
		if m == null:
			m = mesh.surface_get_material(s)
		if _hard(m, n, mesh, s):
			ok.append(s)
	if ok.is_empty():
		return PackedVector3Array()
	var key := "%d %s" % [mesh.get_instance_id(), ok]
	if not cache.has(key):
		if cache.size() > 900:
			cache.clear()
		if ok.size() == mesh.get_surface_count():
			cache[key] = mesh.get_faces()
		else:
			var a := ArrayMesh.new()
			for s in ok:
				a.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, mesh.surface_get_arrays(s))
			cache[key] = a.get_faces()
	return cache[key]


func _hard(m: Material, n: Node, mesh: Mesh, s: int) -> bool:
	var what := "none"
	var hard := true
	if "/terrain_" in str(n.get_path()):
		what = "land"                       # (its heights are the ground's own: the rays ask those)
		hard = false
	elif m is ShaderMaterial and m.shader:
		what = m.shader.resource_path.get_file() if m.shader.resource_path != "" else "own"
		for w in what.get_basename().split("_"):
			if w in SOFT:
				hard = false
	elif m is BaseMaterial3D:
		what = "standard" + str(m.transparency)
		hard = m.transparency == BaseMaterial3D.TRANSPARENCY_DISABLED and m.albedo_color.a > HARD_ALPHA
	if not survey.has(what):
		survey[what] = [0, 0, _path(n).left(90), hard]
	survey[what][0] += 1
	if mesh is ArrayMesh:
		survey[what][1] += maxi(mesh.surface_get_array_index_len(s), 0) / 3
	return hard


# ---- rays through both worlds ----------------------------------------------------------------------------------------
func _cast(a: Vector3, b: Vector3, mask: int, back := true) -> Dictionary:
	_ray.from = a
	_ray.to = b
	_ray.collision_mask = mask
	_ray.exclude = [P.body.get_rid()]
	_ray.hit_back_faces = back
	return _ss.intersect_ray(_ray)


func _walk_round(mid: Vector2, r: float) -> void:
	const REACH := 1.4
	const LOOSE := 0.45
	var n := int(r)
	for j in range(-n, n + 1):
		for i in range(-n, n + 1):
			if i * i + j * j > n * n:
				continue
			var x := mid.x + i
			var z := mid.y + j
			var land: float = W.height_at(x, z)
			# from above: what looks like a roof, a deck, a rock holds her; nothing invisible does
			var top_seen := _cast(Vector3(x, land + 34.0, z), Vector3(x, land + 0.5, z), SEEN, false)
			var top := _cast(Vector3(x, land + 34.0, z), Vector3(x, land + 0.5, z), 1, false)
			if not top_seen.is_empty() and (top.is_empty() or top.position.y < top_seen.position.y - 0.5) and top_seen.normal.y > 0.5:
				_note("nofloor", top_seen.position, _seen_name(top_seen), snappedf(top_seen.position.y - (top.position.y if not top.is_empty() else land), 0.1))
			elif not top.is_empty() and (top_seen.is_empty() or top_seen.position.y < top.position.y - 0.5):
				_note("air", top.position, Stands.name_of(g, top), snappedf(top.position.y - (top_seen.position.y if not top_seen.is_empty() else land), 0.1))
			# where she can stand: what is in her way
			var foot := _cast(Vector3(x, land + 2.4, z), Vector3(x, land - 3.0, z), 1, false)
			if foot.is_empty() or foot.normal.y < 0.7 or not W.fit(foot.position + Vector3.UP * 0.03):
				continue
			for h: float in [0.45, 0.85, 1.3]:
				var from: Vector3 = foot.position + Vector3.UP * h
				for k in 8:
					var d := Vector3(cos(TAU * k / 8.0), 0, sin(TAU * k / 8.0))
					var s := _cast(from, from + d * REACH, SEEN)
					var c := _cast(from, from + d * (REACH + LOOSE), 1)
					if not s.is_empty() and (c.is_empty() or from.distance_to(c.position) > from.distance_to(s.position) + LOOSE):
						_note("ghost", s.position, _seen_name(s), h)
					elif not c.is_empty() and from.distance_to(c.position) < REACH - LOOSE:
						if s.is_empty() or from.distance_to(s.position) > from.distance_to(c.position) + LOOSE:
							var nm := Stands.name_of(g, c)
							if nm != "land":
								_note("unseen", c.position, nm, h)


func _seen_name(h: Dictionary) -> String:
	return str(h.collider.get_meta("of")) if h.collider is Node and h.collider.has_meta("of") else "?"


# ---- solids in solids --------------------------------------------------------------------------------------------------
func _overlaps(mid: Vector2, r: float) -> void:
	for b: StaticBody3D in g.world_root.find_children("*", "StaticBody3D", true, false):
		if b.collision_layer & 1 == 0:
			continue
		for owner_ in b.get_shape_owners():
			var xf: Transform3D = b.global_transform * b.shape_owner_get_transform(owner_)
			if absf(xf.origin.x - mid.x) > r or absf(xf.origin.z - mid.y) > r:
				continue
			for i in b.shape_owner_get_shape_count(owner_):
				var sh: Shape3D = b.shape_owner_get_shape(owner_, i)
				var small: Shape3D = null
				if sh is BoxShape3D:
					small = BoxShape3D.new()
					small.size = (sh.size - Vector3.ONE * 0.36).max(sh.size * 0.4)
				elif sh is CylinderShape3D:
					small = CylinderShape3D.new()
					small.radius = maxf(sh.radius - 0.18, sh.radius * 0.4)
					small.height = maxf(sh.height - 0.36, sh.height * 0.4)
				elif sh is SphereShape3D:
					small = SphereShape3D.new()
					small.radius = maxf(sh.radius - 0.18, sh.radius * 0.4)
				if small == null:
					continue
				_shape.shape = small
				_shape.transform = xf.orthonormalized()
				_shape.collision_mask = 1
				_shape.exclude = [b.get_rid(), P.body.get_rid()]
				for h in _ss.intersect_shape(_shape, 6):
					var nm := Stands.name_of(g, h)
					if nm != "land":
						_note("overlap", xf.origin, _path(b) + " #%d x %s" % [owner_, nm], 0.0)


func _note(kind: String, at: Vector3, name_: String, h: float) -> void:
	var key := "%s %d %d %d %s" % [kind, roundi(at.x / 2.0), roundi(at.y / 3.0), roundi(at.z / 2.0), name_]
	if rows.has(key):
		rows[key].n += 1
		if not h in rows[key].h:
			rows[key].h.append(h)
		return
	rows[key] = {"kind": kind, "by": name_, "at": [snappedf(at.x, 0.01), snappedf(at.y, 0.01), snappedf(at.z, 0.01)], "over": snappedf(at.y - W.height_at(at.x, at.z), 0.01),
		"h": [h], "place": label, "n": 1}


func _write() -> void:
	if out == "":
		return
	var f := FileAccess.open(out, FileAccess.WRITE)
	for k in rows:
		f.store_line(JSON.stringify(rows[k]))
	f.close()


# ---- triangles for hanging.py ------------------------------------------------------------------------------------------
func _store(mid: Vector2, r: float) -> void:
	var parts := []
	for id in bodies:
		var b: Dictionary = bodies[id]
		if b.faces.is_empty():
			continue
		if not _put.has(id) or b.box.size == Vector3.ZERO:
			_put[id] = [_bin.get_position(), b.faces.size() / 3]
			_bin.store_buffer(b.faces.to_byte_array())
		parts.append([b.name, _put[id][0], _put[id][1]])
	var n := int(r * 2.0) * 2 + 1
	var land := PackedFloat32Array()
	for j in n:
		for i in n:
			var x := mid.x + (i - n / 2) * 0.5
			var z := mid.y + (j - n / 2) * 0.5
			var h: float = W.height_at(x, z)
			land.append(maxf(h, P.water_surface_at(x, z)) if P.world_is_water(x, z) else h)
	var at := _bin.get_position()
	_bin.store_buffer(land.to_byte_array())
	_index.store_line(JSON.stringify({"name": label, "mid": [mid.x, mid.y], "r": r, "parts": parts, "land": [at, n]}))
	_index.flush()
	_bin.flush()
