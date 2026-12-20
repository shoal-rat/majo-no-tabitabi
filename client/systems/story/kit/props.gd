extends Node
## props — the story kit's props (data/story/<dir>/props.json, merged by the layer). A prop is up while the tracked step
## matches one of its `during` rows ("quest.step" | "quest" | "*") or the step names it (`prop`, `props`); it comes down
## after. Shapes are small primitives in the world toon look (bottle, jar, box, cylinder, sphere), a model, or a real
## craft part (`part`: the thread, knots and the rewind work on it; `broken` lies broken for the rewind). A prop with
## `precision` is a K2 precision prop (precision.gd). Seasons hide, show or tint a prop (K7). docs/systems/story.md
## "Story kit".
##
##   var PR = G.sys("story").layer.kit.props
##   PR.node(id) → Node3D | null (the part, or the prop's body) · PR.pos(id) → Vector3 (INF when not up) · PR.is_up(id)
##   PR.center(id) → its middle (a cast's target)
##   PR.row(id) · PR.precise(id) → the K2 node | null · PR.gusts(id) → [{t, element, strength, dist, verdict}]
##   PR.stage(quest, step, step_dict) · PR.clear() · PR.apply_season(s) · PR.widen(id, on)

const PRECISION := "res://systems/story/kit/precision.gd"

const SIZES := {"bottle": Vector3(0.09, 0.28, 0.09), "jar": Vector3(0.22, 0.26, 0.22), "box": Vector3(0.5, 0.5, 0.5),
	"cylinder": Vector3(0.4, 0.6, 0.4), "sphere": Vector3(0.4, 0.4, 0.4)}
const SURFACES := {"bottle": "glass", "jar": "ceramic", "box": "wood", "cylinder": "wood", "sphere": "stone"}

var S
var kit
var root: Node3D
## prop id -> {row, holder: Node3D (pivot at the base), body: Node3D, part: CraftPart | null, base: Vector3, yaw,
## mats: [StandardMaterial3D | ShaderMaterial], precise: Precision | null}
var up: Dictionary = {}
var _rows: Dictionary = {}
var _season := ""


func _init(story, k) -> void:
	S = story
	kit = k
	name = "props"


func rows() -> Dictionary:
	if _rows.is_empty():
		var L = S.get("layer") if S else null
		var d = L._data("props") if L else null
		_rows = d if d is Dictionary else {}
	return _rows


func row(id: String) -> Dictionary:
	var r = rows().get(id)
	return r if r is Dictionary else {}


func _root() -> Node3D:
	if root and is_instance_valid(root):
		return root
	root = Node3D.new()
	root.name = "story_kit_props"
	var parent: Node = G.world_root if G.world_root else self
	parent.add_child(root)
	return root


## Put up the props of this step, take down the rest.
func stage(qid: String, sid: String, st) -> void:
	var named := {}
	if st is Dictionary:
		if str(st.get("prop", "")) != "":
			named[str(st.prop)] = true
		for p in st.get("props", []) if st.get("props") is Array else []:
			named[str(p)] = true
	var rs := rows()
	for id in rs:
		var r = rs[id]
		if not (r is Dictionary):
			continue
		var want: bool = named.has(id) or _during(r, qid, sid)
		if want and not up.has(id):
			_build(str(id), r)
		elif not want and up.has(id):
			_remove(str(id))
	_pair_parts()
	for id in named:
		if not rs.has(id):
			push_warning("[kit] step %s names prop %s, which is in no props.json" % [sid, id])


func _pair_parts() -> void:
	for id in up:
		var mate := str(up[id].row.get("mate", ""))
		if not mate.is_empty():
			var p = node(id)
			if p is CraftPart:
				p.set_meta("recall_pair", true)
				p.mate = node(mate)


## Return both pieces of lost luggage. Do not disturb other player builds.
func return_pair(id: String) -> bool:
	var a := row(id)
	var mate := str(a.get("mate", ""))
	if mate.is_empty() or not (up.has(id) and up.has(mate)) or row(mate).get("mate") != id:
		return false
	_remove(id)
	_remove(mate)
	_build(id, a)
	_build(mate, row(mate))
	_pair_parts()
	return node(id) != null and node(mate) != null


static func _during(r: Dictionary, qid: String, sid: String) -> bool:
	var d = r.get("during")
	if d is String:
		d = [d]
	if not (d is Array):
		return false
	for k in d:
		var s := str(k)
		if s == "*" or s == qid or s == qid + "." + sid:
			return true
	return false


func clear() -> void:
	for id in up.keys():
		_remove(str(id))
	up.clear()
	_rows = {}


func is_up(id: String) -> bool:
	return up.has(id)


## The prop's live node: its craft part (re-bound after a rewind re-forms it), else its body.
func node(id: String):
	var u = up.get(id)
	if not (u is Dictionary):
		return null
	if u.part != null:
		return u.part if is_instance_valid(u.part) and u.part.alive else null
	return u.body


func pos(id: String) -> Vector3:
	var u = up.get(id)
	if not (u is Dictionary):
		return Vector3.INF
	var n = node(id)
	if n is Node3D and n.is_inside_tree():
		return n.global_position
	return u.base


## The prop's middle (what a cast aims at): a part's centre, a shape's base raised by half its height.
func center(id: String) -> Vector3:
	var u = up.get(id)
	if not (u is Dictionary):
		return Vector3.INF
	if u.part != null:
		return pos(id)
	var h := _size(u.row, str(u.row.get("shape", "box"))).y
	var b = u.body
	if b is Node3D and b.is_inside_tree():
		return (b as Node3D).global_transform * Vector3(0, h * 0.5, 0)
	return u.base + Vector3(0, h * 0.5, 0)


func precise(id: String):
	var u = up.get(id)
	return u.precise if u is Dictionary else null


func gusts(id: String) -> Array:
	var p = precise(id)
	return p.log_rows() if p else []


## Her casts and the elements' landings, for the precision props that are up (K2).
func gust_cast(p: Dictionary) -> void:
	for id in up:
		var pr = up[id].precise
		if pr:
			pr.gust_cast(p)


func gust_applied(p: Dictionary) -> void:
	for id in up:
		var pr = up[id].precise
		if pr:
			pr.gust_applied(p)


func widen(id: String, on: bool) -> void:
	var p = precise(id)
	if p:
		p.set_wide(on)


# ---- build ----------------------------------------------------------------------------------------------------------

func _base_of(r: Dictionary) -> Vector3:
	var a: Vector3 = S.anchor(str(r.get("at", ""))) if S else Vector3.INF
	if a == Vector3.INF:
		push_warning("[kit] prop place %s is unknown" % str(r.get("at", "")))
		return Vector3.INF
	return a + Vector3(0, float(r.get("y", 0.0)), 0)


func _build(id: String, r: Dictionary) -> void:
	var base := _base_of(r)
	if base == Vector3.INF:
		return
	var yaw := float(r.get("yaw", 0.0))
	var u := {"row": r, "holder": null, "body": null, "part": null, "base": base, "yaw": yaw, "mats": [], "precise": null}
	var ptype := str(r.get("part", ""))
	var C = G.sys("craft")
	if ptype != "":
		if C == null:
			return
		var lift := float(r.get("lift", 0.05))
		var p = C.spawn(ptype, base + Vector3.UP * lift, {"yaw": yaw, "persistent": true,
			"pattern": r.get("pattern", "")})
		p.set_meta("story_prop", id)
		u.part = p
		up[id] = u
		if r.get("broken", false):
			_break_later(id, p)
		_season_one(id)
		return
	var holder := Node3D.new()
	holder.name = "prop_" + id
	_root().add_child(holder)
	holder.global_position = base
	holder.rotation.y = yaw
	var body: Node3D
	if r.get("collide", true):
		body = StaticBody3D.new()
		(body as StaticBody3D).collision_layer = 1
		(body as StaticBody3D).collision_mask = 0
	else:
		body = Node3D.new()
	body.name = "body"
	holder.add_child(body)
	var shape := str(r.get("shape", "box"))
	var model := str(r.get("model", ""))
	if model != "" and ResourceLoader.exists(model):
		var scn = load(model)
		var inst: Node3D = scn.instantiate() if scn is PackedScene else Node3D.new()
		body.add_child(inst)
		Look.apply(inst)
		if body is StaticBody3D:
			var aabb := _aabb_of(inst)
			_collider(body, "box", aabb.size if aabb.size.length() > 0.01 else Vector3(0.4, 0.4, 0.4), aabb.position.y + aabb.size.y * 0.5)
	else:
		var size := _size(r, shape)
		var tint := Color(str(r.get("tint", "#d8cfb8")))
		if shape == "bottle" and r.has("sash"):
			preload("res://systems/story/kit/glasswork.gd").new().mount(body, size, tint, str(r.sash))
		elif not r.get("sensor", false):
			_mesh(body, shape, size, tint, u.mats)
		if body is StaticBody3D:
			_collider(body, shape, size, size.y * 0.5)
	u.holder = holder
	u.body = body
	up[id] = u
	if r.get("precision") is Dictionary and ResourceLoader.exists(PRECISION):
		var pr = load(PRECISION).new(id, holder, body, _size(r, shape), shape, r.precision)
		holder.add_child(pr)
		u.precise = pr
	_season_one(id)


func _break_later(id: String, p) -> void:
	# the part must be in the tree a frame before it breaks, so the rewind remembers where it stood
	await get_tree().process_frame
	await get_tree().process_frame
	if is_instance_valid(p) and p.alive and up.has(id):
		p.break_apart({"by": "story"})


static func _size(r: Dictionary, shape: String) -> Vector3:
	var s = r.get("size")
	if s is Array and s.size() >= 3:
		return Vector3(float(s[0]), float(s[1]), float(s[2]))
	return SIZES.get(shape, Vector3(0.4, 0.4, 0.4))


static func _aabb_of(n: Node3D) -> AABB:
	var out := AABB()
	var first := true
	for m in n.find_children("*", "MeshInstance3D", true, false):
		var bb: AABB = (m as MeshInstance3D).get_aabb()
		bb = (m as MeshInstance3D).transform * bb
		out = bb if first else out.merge(bb)
		first = false
	return out


func _mesh(body: Node3D, shape: String, size: Vector3, tint: Color, mats: Array) -> void:
	var mat := Look.toon(tint, {"surface": SURFACES.get(shape, "wood")})
	mats.append(mat)
	var parts: Array = []   # [mesh, y centre]
	match shape:
		"bottle":
			var b := CylinderMesh.new()
			b.top_radius = size.x * 0.5
			b.bottom_radius = size.x * 0.5
			b.height = size.y * 0.66
			var n := CylinderMesh.new()
			n.top_radius = size.x * 0.17
			n.bottom_radius = size.x * 0.36
			n.height = size.y * 0.34
			parts = [[b, size.y * 0.33], [n, size.y * 0.83]]
		"jar":
			var j := CylinderMesh.new()
			j.top_radius = size.x * 0.42
			j.bottom_radius = size.x * 0.5
			j.height = size.y
			parts = [[j, size.y * 0.5]]
		"cylinder":
			var c := CylinderMesh.new()
			c.top_radius = size.x * 0.5
			c.bottom_radius = size.x * 0.5
			c.height = size.y
			parts = [[c, size.y * 0.5]]
		"sphere":
			var s := SphereMesh.new()
			s.radius = size.x * 0.5
			s.height = size.y
			parts = [[s, size.y * 0.5]]
		_:
			var bx := BoxMesh.new()
			bx.size = size
			parts = [[bx, size.y * 0.5]]
	for pm in parts:
		var mi := MeshInstance3D.new()
		mi.mesh = pm[0]
		mi.material_override = mat
		mi.position.y = float(pm[1])
		body.add_child(mi)


static func _collider(body: Node3D, shape: String, size: Vector3, cy: float) -> void:
	var cs := CollisionShape3D.new()
	if shape in ["bottle", "jar", "cylinder"]:
		var c := CylinderShape3D.new()
		c.radius = size.x * 0.5
		c.height = size.y
		cs.shape = c
	elif shape == "sphere":
		var s := SphereShape3D.new()
		s.radius = size.x * 0.5
		cs.shape = s
	else:
		var b := BoxShape3D.new()
		b.size = size
		cs.shape = b
	cs.position.y = cy
	body.add_child(cs)


func _remove(id: String) -> void:
	var u = up.get(id)
	up.erase(id)
	if not (u is Dictionary):
		return
	if u.part != null and is_instance_valid(u.part):
		var C = G.sys("craft")
		if C:
			C.remove_part(u.part)
		else:
			u.part.queue_free()
	if u.holder != null and is_instance_valid(u.holder):
		u.holder.queue_free()


## A rewind re-formed a part where a story prop broke: bind the new part to the prop.
func rebind(at: Vector3) -> void:
	var C = G.sys("craft")
	if C == null:
		return
	for id in up:
		var u: Dictionary = up[id]
		if u.row.has("mate") or str(u.row.get("part", "")) == "" or (u.part != null and is_instance_valid(u.part) and u.part.alive):
			continue
		if Vector2(at.x - u.base.x, at.z - u.base.z).length() > 3.0:
			continue
		var best = null
		var bd := 2.5
		for p in C.parts_near(at, 2.5):
			if p.type == str(u.row.part) and p.alive and not p.has_meta("story_prop"):
				var d: float = p.global_position.distance_to(at)
				if d < bd:
					bd = d
					best = p
		if best:
			best.set_meta("story_prop", id)
			u.part = best


# ---- seasons (K7) ---------------------------------------------------------------------------------------------------

func apply_season(s: String) -> void:
	_season = s
	for id in up:
		_season_one(str(id))


func _season_one(id: String) -> void:
	var u = up.get(id)
	if not (u is Dictionary):
		return
	var ss = u.row.get("seasons")
	if not (ss is Dictionary):
		return
	var only := false
	for k in ss:
		if ss[k] is Dictionary and ss[k].get("show", false):
			only = true
	var rowk = ss.get(_season)
	var vis := not only
	if rowk is Dictionary:
		if rowk.get("show", false):
			vis = true
		if rowk.get("hide", false):
			vis = false
	var n = node(id)
	if u.holder != null and is_instance_valid(u.holder):
		u.holder.visible = vis
		if u.body is StaticBody3D:
			(u.body as StaticBody3D).collision_layer = 1 if vis else 0
	elif n is Node3D:
		n.visible = vis
	var tint = rowk.get("tint") if rowk is Dictionary else null
	var want := Color(str(tint if tint != null else u.row.get("tint", "#d8cfb8")))
	for m in u.mats:
		if m is ShaderMaterial:
			m.set_shader_parameter("albedo", want)
