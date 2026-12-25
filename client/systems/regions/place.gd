extends RefCounted
## One region's content (systems/regions/regions.gd). A script in places/ extends this and overrides:
##
##   far()            worker thread: the landmark and whatever is seen from other lands. Kits from part(…).
##   near()           worker thread: the small places, props, paths. Kits from part(…).
##   wake()           main thread, once near() is in the world: solids, hotspots, water, sounds, life
##   tick(dt, her)    each frame while awake: no allocations, no scene walks
##   drift(dt)        each frame, always: the landmark's own slow motion (a few transforms at most)
##   sleep()          main thread, before the near part is freed: undo wake()'s work outside near_root
##   begin()          a save was started or loaded: show what state() says
##
## guests(kind, spots, from, to), called in wake(): the small life that belongs here (systems/life/small_kinds.gd: cranes,
## dragonflies, frogs, glowmoths, gulls …) keeps to those spots between the two hours.
##
## A part is one mesh and one draw; keep a region under 6 draws and 60 k triangles from afar, 20 draws and 150 k near.
## part(name, {from, to, finish, shadow}) returns a kit (systems/world/wonder_mesh.gd): fill it in world coordinates.
##   from, to: metres at which it is drawn (0 = always; use two parts for two levels of detail)
##   finish: "paint" (render/ornament.gdshader, vertex colours, UV.x picks a finish) | "rock" (the terrain's own rock) |
##           a ShaderMaterial made in make_materials()
## surface(name, arrays, {…}) is the same for ready-made surface arrays; sow(name, mesh, rows, {to, cell, finish, lite, fine})
## sets out many copies of a small mesh in cells: a cell of the near part stands in the world only while the eye is close
## enough to see it, and beyond `fine` metres it draws the plainer mesh `lite`. forms.gd has houses, benches, lamps, boats
## and paths to put into a kit.

const Kit := preload("res://systems/world/wonder_mesh.gd")
const Forms := preload("res://systems/regions/forms.gd")
const Shop := preload("res://systems/collect/shop.gd")      # (its day)
const FABRIC := preload("res://render/ornament.gdshader")

var sys                         # regions.gd
var W                           # the world
var id := ""
var tongue := ""                # its texts are regions.<tongue>.…: the id, or the script's name where several places share one
var row: Dictionary             # its row of data/map/regions.json: centre, r, spots, trails, wells …
var near_at := 300.0            # metres beyond its radius at which its near part is built (a site may ask for less)
var low := false                # quality low or med: fewer pieces, no second level of detail up close
var root: Node3D                # what is always there
var near_root: Node3D           # what comes and goes with her
var near_state := 0             # 0 away, 1 being built, 2 here
var far_ready := false          # far() has been built and stands in the world
var awake := false
var draws := 0
var tris := 0
var _near_cost := Vector2i.ZERO   # draws, triangles of the near part
var _parts: Array = []          # [name, kit | surface arrays | [mesh, rows], options] of the build under way
var _shapes: Array = []         # collision shapes made on the worker thread, set into the world one a frame
var _cells: Array = []          # of the near part: [name, copies, options, middle, its node or null]
var _hot: Array = []
var _guests: Array = []         # [kind, spots, from, to, group or null, s to wait]
var _guest_t := 0.0
var _water: Array = []
var _body: StaticBody3D
static var _paint: ShaderMaterial


func adopt(regions, r: Dictionary) -> void:
	sys = regions
	W = regions.W
	row = r
	id = str(r.id)
	tongue = str(r.get("script", id))
	near_at = float(r.get("near", sys.NEAR))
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
func drift(_dt: float) -> void: pass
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


func surface(part_name: String, arrays: Array, options := {}) -> void:
	if not arrays.is_empty():
		_parts.append([part_name, arrays, options])


## rows: twelve numbers a copy, a MultiMesh transform (its basis rows with x, y, z at 3, 7, 11).
func sow(part_name: String, mesh: Mesh, rows: PackedFloat32Array, options := {}) -> void:
	var cell := float(options.get("cell", 40.0))
	var by := {}
	for i in rows.size() / 12:
		var key := Vector2i(floori(rows[i * 12 + 3] / cell), floori(rows[i * 12 + 11] / cell))
		if not by.has(key):
			by[key] = PackedFloat32Array()
		by[key].append_array(rows.slice(i * 12, i * 12 + 12))
	var fine := float(options.get("fine", 0.0))
	for key: Vector2i in by:
		var mid := Vector3.ZERO
		for i in range(0, by[key].size(), 12):
			mid += Vector3(by[key][i + 3], by[key][i + 7], by[key][i + 11])
		mid /= by[key].size() / 12
		var place_ := "%s %d %d" % [part_name, key.x, key.y]
		if fine <= 0.0:
			_parts.append([place_, _copies(mesh, by[key]), options, mid])
			continue
		var close := options.duplicate()
		close["to"] = fine
		_parts.append([place_, _copies(mesh, by[key]), close, mid])
		var away := options.duplicate()
		away["from"] = fine
		away["shadow"] = false
		_parts.append([place_ + " lite", _copies(options.lite, by[key]), away, mid])


static func _copies(mesh: Mesh, rows: PackedFloat32Array) -> MultiMesh:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = rows.size() / 12
	mm.buffer = rows
	return mm


## The ground's normal, measured e metres to each side.
func normal_at(x: float, z: float, e := 1.0) -> Vector3:
	return Vector3(ground(x - e, z) - ground(x + e, z), 2.0 * e, ground(x, z - e) - ground(x, z + e)).normalized()


## What lies on a slope with normal n and looks along yaw: its y is the normal, its z runs up or down with the ground.
static func lying(n: Vector3, yaw: float) -> Basis:
	var f := Vector3(sin(yaw), 0.0, cos(yaw))
	f = (f - n * f.dot(n)).normalized()
	return Basis(n.cross(f), n, f)


## A smooth round body: radius r, high from top to bottom. (No SphereMesh: a worker that asks one for its arrays waits for
## the main thread, which may be waiting for the worker.)
static func orb(r: float, high: float, sides := 14, rows := 7) -> ArrayMesh:
	return _turned(sides, rows, func(u: float, v: float) -> Array:
		var d := Vector3(cos(u) * sin(v * PI), -cos(v * PI), sin(u) * sin(v * PI))
		return [Vector3(d.x * r, d.y * high * 0.5, d.z * r), Vector3(d.x / r, d.y / (high * 0.5), d.z / r).normalized()])


## A ring lying flat: the middle of its round at radius r, thick.
static func band(r: float, thick: float, sides := 28, rows := 6) -> ArrayMesh:
	return _turned(sides, rows, func(u: float, v: float) -> Array:
		var a := v * TAU - PI * 0.5
		var d := Vector3(cos(u) * cos(a), sin(a), sin(u) * cos(a))
		return [Vector3(cos(u), 0, sin(u)) * r + d * thick, d])


## An open tube standing up, its middle at 0: a rope, a beam of light.
static func tube(r: float, high: float, sides := 8) -> ArrayMesh:
	return _turned(sides, 1, func(u: float, v: float) -> Array:
		return [Vector3(cos(u) * r, (v - 0.5) * high, sin(u) * r), Vector3(cos(u), 0, sin(u))])


## One sheet, size metres wide and high, in the frame's x and y, its lower left corner at UV 0. For surface().
static func sheet(frame: Transform3D, size: Vector2) -> Array:
	var x := frame.basis.x * size.x * 0.5
	var y := frame.basis.y * size.y * 0.5
	var o := frame.origin
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = PackedVector3Array([o - x - y, o + x - y, o + x + y, o - x + y])
	arrays[Mesh.ARRAY_NORMAL] = PackedVector3Array([frame.basis.z, frame.basis.z, frame.basis.z, frame.basis.z])
	arrays[Mesh.ARRAY_TEX_UV] = PackedVector2Array([Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)])
	arrays[Mesh.ARRAY_INDEX] = PackedInt32Array([0, 2, 1, 0, 3, 2])
	return arrays


## Ground mist for render/fen_mist.gdshader: a soft-rimmed oval sheet at each of these heights over the middle.
static func mist_sheets(mid: Vector3, wide: Vector2, ups: Array, few := false) -> Array:
	var p := PackedVector3Array()
	var n := PackedVector3Array()
	var uv := PackedVector2Array()
	var uv2 := PackedVector2Array()
	var tri := PackedInt32Array()
	for q in ups.size():
		if few and q % 2:
			continue
		var first := p.size()
		for r in 7:
			var k := r / 6.0
			for s in 48:
				var a := TAU * s / 48.0
				var out_ := k * (1.0 + 0.05 * sin(a * 3.0 + q) + 0.04 * sin(a * 7.0 - q * 2.0))
				p.append(mid + Vector3(cos(a) * wide.x * out_, float(ups[q]), sin(a) * wide.y * out_))
				n.append(Vector3.UP)
				uv.append(Vector2(1.0 - smoothstep(0.55, 1.0, k), 0.0))
				uv2.append(Vector2(float(q) / maxi(1, ups.size() - 1), 0.0))
				if r:
					var e := (s + 1) % 48
					var lo := first + (r - 1) * 48
					var hi := first + r * 48
					tri.append_array(PackedInt32Array([lo + s, hi + s, hi + e, lo + s, hi + e, lo + e]))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = p
	arrays[Mesh.ARRAY_NORMAL] = n
	arrays[Mesh.ARRAY_TEX_UV] = uv
	arrays[Mesh.ARRAY_TEX_UV2] = uv2
	arrays[Mesh.ARRAY_INDEX] = tri
	return arrays


static func _turned(sides: int, rows: int, at: Callable) -> ArrayMesh:
	var p := PackedVector3Array()
	var n := PackedVector3Array()
	var tri := PackedInt32Array()
	for j in rows + 1:
		for i in sides + 1:
			var q: Array = at.call(TAU * i / sides, float(j) / rows)
			p.append(q[0])
			n.append(q[1])
			if j and i:
				var a := (j - 1) * (sides + 1) + i - 1
				var b := a + sides + 1
				tri.append_array(PackedInt32Array([a, a + 1, b + 1, a, b + 1, b]))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = p
	arrays[Mesh.ARRAY_NORMAL] = n
	arrays[Mesh.ARRAY_INDEX] = tri
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return m


static func row_of(xf: Transform3D) -> PackedFloat32Array:
	var b := xf.basis
	var o := xf.origin
	return PackedFloat32Array([b.x.x, b.y.x, b.z.x, o.x, b.x.y, b.y.y, b.z.y, o.y, b.x.z, b.y.z, b.z.z, o.z])


## Collision for a large surface, from near() on the worker thread: cut it into pieces of a few thousand triangles.
func solid_faces(faces: PackedVector3Array) -> void:
	if faces.is_empty():
		return
	var s := ConcavePolygonShape3D.new()
	s.backface_collision = true
	s.set_faces(faces)
	_shapes.append(s)


## A boulder: the hull round its corners (what Forms.sack hands back).
func solid_hull(corners: PackedVector3Array) -> void:
	var s := ConvexPolygonShape3D.new()
	s.points = corners
	solid(s, Transform3D())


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


## A saved list of things by number (found, fitted, gone out): ints, each once. JSON gives them back as floats, and
## Array.has(1) does not find 1.0.
func numbers(key: String) -> Array:
	var st := state()
	if not (st.get(key) is Array):
		st[key] = []
	var l: Array = st[key]
	if not l.is_empty() and l[0] is float:
		var whole: Array = []
		for v in l:
			if not whole.has(int(v)):
				whole.append(int(v))
		st[key] = whole
	return st[key]


## Seconds of the game's time so far, the hours she has waited through included (systems/byways rest()).
func clock() -> float:
	var B = G.sys("byways")
	return B.clock() if B else 0.0


## The number of the game day, as the shops count it (systems/collect/shop.gd day()): a night waited through counts, and it
## turns at dawn. From the save, which knows it before the sky has followed a load. The story may set the sun back, and the
## number with it: ask whether it is another day, not whether it is a later one.
func today() -> int:
	var sv = G.sys("save")
	if sv == null or not (sv.state is Dictionary):
		return 0
	var s := float(sv.state.get("playTime", 0.0)) + float(sv.flags().get("journey_sun_offset", 0.0))
	return floori((Shop.DAWN + s * TAU / Shop.DAY) / TAU)


## A line on the slip at the screen's edge: regions.<tongue>.<what>.
func say(what: String, args := {}, seconds := 4.6) -> void:
	var ui = G.sys("ui")
	if ui:
		ui.toast(G.t("regions.%s.%s" % [tongue, what], args), {"dur": seconds})


func sound(what: String, at: Vector3, vol := 0.5, pitch := 1.0, delay := 0.0) -> void:
	var au = G.sys("audio")
	if au:
		au.sfx(what, {"pos": at, "vol": vol, "pitch": pitch, "delay": delay})


## The region's activity has been finished: saved, paid (regions.gd PAY) and told once.
func done() -> void:
	var st := state()
	if bool(st.get("done", false)):
		return
	st["done"] = true
	G.emit("region:done", {"id": id, "pay": sys.pay(row)})


## Solids of the near part (freed with it). layer as the world's structures. Asked for while the part is still being
## built (near(), on the worker) it goes into the world a little later and null is returned.
func solid(shape: Shape3D, xf: Transform3D) -> CollisionShape3D:
	if near_root == null:
		_shapes.append([shape, xf])
		return null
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


## The slopes and gables of Forms.roof_on, with the same measures: whoever lands on a roof stands on its straw.
func solid_roof(top: Vector3, b: Basis, hx: float, hz: float, tiles := false, over := 0.75, gables := true) -> void:
	var deep := hz + over
	var rise := deep * (0.98 if not tiles else 0.78)
	var low := (0.34 if not tiles else 0.14) - over * rise / deep
	var faces := PackedVector3Array()
	for s in [-1.0, 1.0]:
		var e0 := top + b * Vector3(-hx - over, low, s * deep)
		var e1 := top + b * Vector3(hx + over, low, s * deep)
		var r0 := top + b * Vector3(-hx - over * 0.8, low + rise, 0)
		var r1 := top + b * Vector3(hx + over * 0.8, low + rise, 0)
		faces.append_array([e0, e1, r1, e0, r1, r0])
		if gables:
			var g := top + b * Vector3(s * hx, 0, 0)
			faces.append_array([g + b * Vector3(0, 0, hz), g - b * Vector3(0, 0, hz), g + Vector3.UP * (hz * rise / deep)])
	solid_mesh(faces)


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


## Small life that belongs to these places (x, z) while the clock is between the two hours (to < from: over midnight).
func guests(kind: String, spots: PackedVector2Array, from := 0.0, to := 24.0) -> void:
	_guests.append([kind, spots, from, to, null, 1.0 + _guests.size() * 0.7])


## Something to press the interact key at. prompt: a locale key.
## Returns the handle (its o.prompt may be changed), null without the interact system.
func hotspot(pos: Vector3, radius: float, prompt: String, call: Callable, enabled := Callable()):
	var I = G.sys("interact")
	if I == null:
		return null
	var o := {"pos": pos, "radius": radius, "priority": 1, "prompt": G.t(prompt), "on_interact": call}
	if enabled.is_valid():
		o.enabled = enabled
	_hot.append(I.add(o))
	return _hot[-1]


# ---- run by regions.gd -----------------------------------------------------------------------------------------------
func build(is_near: bool) -> void:
	_parts = []
	if is_near:
		near()
	else:
		far()
	for p: Array in _parts:
		if p[1] is Array:
			var m := ArrayMesh.new()
			m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, p[1])
			p[1] = m
		elif not p[1] is MultiMesh:
			p[1] = p[1].build() if p[1]._p.size() > 0 else null


func attach(is_near: bool) -> void:
	if is_near:
		near_root = Node3D.new()
		near_root.name = "near"
		root.add_child(near_root)
	for p: Array in _parts:
		if is_near and p.size() > 3 and float(p[2].get("to", 0.0)) > 0.0:      # (sown)
			p.append(null)
			_cells.append(p)
		elif p[1] != null:
			_set_out(p, near_root if is_near else root)
	open_cells(sys._her)
	_parts = []
	if is_near:
		near_state = 2
		awake = true
		wake()
		begin()
	else:
		far_ready = true
		begin()


## A lamp so wide that what it lights shows from beyond the sun's shadow maps: the ground there goes on taking its light.
func wide_lamp(l: OmniLight3D) -> void:
	if W and W.get("skin"):
		W.skin.lamp.call_deferred(l.position, l.omni_range)


## A part steps into the world.
func _set_out(p: Array, holder: Node3D) -> GeometryInstance3D:
	var o: Dictionary = p[2]
	var mi: GeometryInstance3D
	if p[1] is MultiMesh:
		mi = MultiMeshInstance3D.new()
		mi.multimesh = p[1]
	else:
		mi = MeshInstance3D.new()
		mi.mesh = p[1]
	mi.name = str(p[0])
	mi.material_override = _finish(o.get("finish", "paint"))
	mi.visibility_range_begin = float(o.get("from", 0.0))
	mi.visibility_range_end = float(o.get("to", 0.0))
	# (no margins: a pair that meets at a border would both keep away from whoever arrives within them, off a broom or out
	# of a saved game)
	mi.extra_cull_margin = float(o.get("margin", 0.0))     # m its shader may move it out of its place
	if not bool(o.get("shadow", true)):
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.visible = not bool(o.get("hidden", false))
	holder.add_child(mi)
	_tally(p, 1, holder == near_root)
	return mi


func _tally(p: Array, sign_: int, is_near: bool) -> void:
	var mesh: Mesh = p[1].mesh if p[1] is MultiMesh else p[1]
	var many: int = p[1].instance_count if p[1] is MultiMesh else 1
	var n := 0
	for s in mesh.get_surface_count():
		n += many * mesh.surface_get_array_index_len(s) / 3
	draws += sign_
	tris += sign_ * n
	if is_near:
		_near_cost += Vector2i(1, n) * sign_


## Every 0.2 s: the sown cells that can be seen from `eye` stand in the world, the others wait.
func open_cells(eye: Vector3) -> void:
	for p: Array in _cells:
		var far_off := eye.distance_to(p[3])
		var reach := float(p[2].to) + 24.0
		if p[4] == null:
			if far_off < reach:
				p[4] = _set_out(p, near_root)
		elif far_off > reach + 24.0:
			p[4].queue_free()
			p[4] = null
			_tally(p, -1, true)


## A sown part shows or waits for its hour, those of its cells too that come into the world later.
func show_sown(part_name: String, shown: bool) -> void:
	for p: Array in _cells:
		if str(p[0]).begins_with(part_name):
			p[2]["hidden"] = not shown
			if p[4]:
				p[4].visible = shown


## Once every 0.5 s: a group that has left comes again, at the nearest spot that is not under her eyes.
func call_guests(dt: float, her: Vector3) -> void:
	_guest_t -= dt
	if _guest_t > 0.0 or _guests.is_empty():
		return
	_guest_t = 0.5
	var life = G.sys("life")
	var small = life.modules.get("small") if life and "modules" in life else null
	var sky = G.sys("sky")
	if small == null or sky == null:
		return
	var hour: float = sky.hour()
	for g: Array in _guests:
		if g[4] != null and small.groups.has(g[4]):
			continue
		g[4] = null
		g[5] -= 0.5
		var due: bool = (hour >= g[2] and hour < g[3]) if g[2] <= g[3] else (hour >= g[2] or hour < g[3])
		if g[5] > 0.0 or not due:
			continue
		g[5] = 12.0
		var best := Vector2.INF
		var least := 110.0
		for s: Vector2 in g[1]:
			var d := s.distance_to(Vector2(her.x, her.z))
			if d > 18.0 and d < least:
				least = d
				best = s
		if best != Vector2.INF:
			g[4] = life.spawn(g[0], best.x, best.y, true)


## The next waiting collision shape goes into the world (regions.gd, once a frame while there are any).
func settle_shape() -> bool:
	if _shapes.is_empty() or near_root == null:
		return false
	var s = _shapes.pop_front()
	if s is Array:
		solid(s[0], s[1])
	else:
		solid(s, Transform3D())
	return true


func leave() -> void:
	awake = false
	_shapes.clear()
	near_state = 0
	sleep()
	var I = G.sys("interact")
	for h in _hot:
		if I:
			I.remove(h)
	_hot.clear()
	_guests.clear()
	var ws = G.sys("water")
	for m in _water:
		if ws and is_instance_valid(m):
			ws.remove_body(m)
	_water.clear()
	_body = null
	_cells.clear()
	if near_root:
		draws -= _near_cost.x
		tris -= _near_cost.y
		_near_cost = Vector2i.ZERO
		near_root.queue_free()
		near_root = null


func _finish(f) -> Material:
	if f is Material:
		return f
	if str(f) == "rock":
		return W._terrain_mat
	return paint()


static func paint() -> ShaderMaterial:
	if _paint == null:
		_paint = ShaderMaterial.new()
		_paint.shader = FABRIC
	return _paint
