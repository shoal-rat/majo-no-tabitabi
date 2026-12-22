extends RefCounted
## One region's content (systems/regions/regions.gd). A script in places/ extends this and overrides:
##
##   far()            worker thread: the landmark and whatever is seen from other lands. Kits from part(…).
##   near()           worker thread: the small places, props, paths. Kits from part(…).
##   wake()           main thread, once near() is in the world: solids, hotspots, water, sounds, life
##   tick(dt, her)    each frame while awake: no allocations, no scene walks
##   sleep()          main thread, before the near part is freed: undo wake()'s work outside near_root
##   begin()          a save was started or loaded: show what state() says
##
## A part is one mesh and one draw; keep a region under 6 draws and 60 k triangles from afar, 20 draws and 150 k near.
## part(name, {from, to, finish, shadow}) returns a kit (systems/world/wonder_mesh.gd): fill it in world coordinates.
##   from, to: metres at which it is drawn (0 = always; use two parts for two levels of detail)
##   finish: "paint" (render/ornament.gdshader, vertex colours, UV.x picks a finish) | "rock" (the terrain's own rock) |
##           a ShaderMaterial made in make_materials()

const Kit := preload("res://systems/world/wonder_mesh.gd")
const FABRIC := preload("res://render/ornament.gdshader")

var sys                         # regions.gd
var W                           # the world
var id := ""
var row: Dictionary             # its row of data/map/regions.json: centre, r, spots, trails, wells …
var low := false                # quality low or med: fewer pieces, no second level of detail up close
var root: Node3D                # what is always there
var near_root: Node3D           # what comes and goes with her
var near_state := 0             # 0 away, 1 being built, 2 here
var awake := false
var draws := 0
var tris := 0
var _parts: Array = []          # [name, kit, options] of the build under way
var _hot: Array = []
var _water: Array = []
var _body: StaticBody3D
static var _paint: ShaderMaterial


func adopt(regions, r: Dictionary) -> void:
	sys = regions
	W = regions.W
	row = r
	id = str(r.id)
	low = str(G.quality.get("name", "high")) in ["low", "med", "mobile"]
	root = Node3D.new()
	root.name = id
	regions.root.add_child(root)
	make_materials()


# ---- to override -----------------------------------------------------------------------------------------------------
func make_materials() -> void: pass
func far() -> void: pass
func near() -> void: pass
func wake() -> void: pass
func tick(_dt: float, _her: Vector3) -> void: pass
func sleep() -> void: pass
func begin() -> void: pass


# ---- for the scripts -------------------------------------------------------------------------------------------------
func part(part_name: String, options := {}) -> RefCounted:
	var k = Kit.new()
	k.rng.seed = hash(id + part_name)
	k.scatter.seed = hash(id + part_name) + 58037
	k.simple = low
	_parts.append([part_name, k, options])
	return k


func ground(x: float, z: float) -> float:
	return W.height_at(x, z)


func on_ground(x: float, z: float, up := 0.0) -> Vector3:
	return Vector3(x, W.height_at(x, z) + up, z)


## A named spot of the region (data/map/regions.json), on the ground as it is now.
func spot(spot_name: String) -> Vector3:
	for key in ["tree", "crest"]:
		if row.get(key) is Dictionary and str(row[key].get("id", key)) == spot_name:
			return on_ground(float(row[key].x), float(row[key].z))
	for s: Dictionary in row.get("spots", []):
		if str(s.id) == spot_name:
			return on_ground(float(s.x), float(s.z))
	push_error("[regions] %s has no spot %s" % [id, spot_name])
	return on_ground(float(row.centre[0]), float(row.centre[1]))


func state() -> Dictionary:
	return sys.state(id)


## The region's activity has been finished: saved, told once.
func done() -> void:
	var st := state()
	if bool(st.get("done", false)):
		return
	st["done"] = true
	G.emit("region:done", {"id": id})


## Solids of the near part (freed with it). layer as the world's structures.
func solid(shape: Shape3D, xf: Transform3D) -> CollisionShape3D:
	if _body == null:
		_body = StaticBody3D.new()
		_body.name = "solid"
		near_root.add_child(_body)
	var cs := CollisionShape3D.new()
	cs.shape = shape
	cs.transform = xf
	_body.add_child(cs)
	return cs


func solid_box(xf: Transform3D, size: Vector3) -> CollisionShape3D:
	var s := BoxShape3D.new()
	s.size = size
	return solid(s, xf)


func solid_cylinder(foot: Vector3, radius: float, height: float) -> CollisionShape3D:
	var s := CylinderShape3D.new()
	s.radius = radius
	s.height = height
	return solid(s, Transform3D(Basis(), foot + Vector3.UP * height * 0.5))


func solid_mesh(faces: PackedVector3Array) -> CollisionShape3D:
	var s := ConcavePolygonShape3D.new()
	s.backface_collision = true
	s.set_faces(faces)
	return solid(s, Transform3D())


## Still water at its own height (round, radius r). Freed with the near part unless keep.
func pool(x: float, z: float, r: float, level: float, calm := 1.0, keep := false) -> MeshInstance3D:
	var ws = G.sys("water")
	if ws == null or not ws.has_method("add_body"):
		return null
	var m: MeshInstance3D = ws.add_body(x, z, level, r * 2.0, r * 2.0, calm, true)
	m.visibility_range_end = 1400.0
	if not keep:
		_water.append(m)
	return m


## Something to press the interact key at. prompt: a locale key.
func hotspot(pos: Vector3, radius: float, prompt: String, call: Callable, enabled := Callable()) -> void:
	var I = G.sys("interact")
	if I == null:
		return
	var o := {"pos": pos, "radius": radius, "priority": 1, "prompt": G.t(prompt), "on_interact": call}
	if enabled.is_valid():
		o.enabled = enabled
	_hot.append(I.add(o))


# ---- run by regions.gd -----------------------------------------------------------------------------------------------
func build(is_near: bool) -> void:
	_parts = []
	if is_near:
		near()
	else:
		far()
	for p: Array in _parts:
		p.append(p[1].build() if p[1]._p.size() > 0 else null)


func attach(is_near: bool) -> void:
	var holder := root
	if is_near:
		near_root = Node3D.new()
		near_root.name = "near"
		root.add_child(near_root)
		holder = near_root
	for p: Array in _parts:
		var mesh: ArrayMesh = p[3]
		if mesh == null:
			continue
		var o: Dictionary = p[2]
		var mi := MeshInstance3D.new()
		mi.name = str(p[0])
		mi.mesh = mesh
		mi.material_override = _finish(o.get("finish", "paint"))
		mi.visibility_range_begin = float(o.get("from", 0.0))
		mi.visibility_range_end = float(o.get("to", 0.0))
		if mi.visibility_range_begin > 0.0:
			mi.visibility_range_begin_margin = 12.0
		if mi.visibility_range_end > 0.0:
			mi.visibility_range_end_margin = 12.0
		if not bool(o.get("shadow", true)):
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		holder.add_child(mi)
		draws += 1
		for s in mesh.get_surface_count():
			tris += mesh.surface_get_array_index_len(s) / 3
	_parts = []
	if is_near:
		near_state = 2
		awake = true
		wake()
		begin()
	else:
		begin()


func leave() -> void:
	awake = false
	near_state = 0
	sleep()
	var I = G.sys("interact")
	for h in _hot:
		if I:
			I.remove(h)
	_hot.clear()
	var ws = G.sys("water")
	for m in _water:
		if ws and is_instance_valid(m):
			ws.remove_body(m)
	_water.clear()
	_body = null
	if near_root:
		for mi in near_root.get_children():
			if mi is MeshInstance3D and mi.mesh:
				draws -= 1
				for s in mi.mesh.get_surface_count():
					tris -= mi.mesh.surface_get_array_index_len(s) / 3
		near_root.queue_free()
		near_root = null


func _finish(f) -> Material:
	if f is Material:
		return f
	if str(f) == "rock":
		return W._terrain_mat
	if _paint == null:
		_paint = ShaderMaterial.new()
		_paint.shader = FABRIC
	return _paint
