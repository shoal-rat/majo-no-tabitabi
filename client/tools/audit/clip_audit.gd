extends SceneTree
## Clipping audit (穿模): what pokes through what in the baked world and the story's places. Headless, read-only.
##
##   tools/godot.sh --headless --path . -s res://tools/audit/clip_audit.gd -- [--out=<dir>] [--keys=8_7,9_7] [--top=40]
##     [--baked-field]       use the source path mask instead of the client's stamped streets
##     [--map=x0,z0,x1,z1]   also a character map of the floor cells there (map_<x0>_<z0>.txt)
##     [--probe=x,y,z;...]   only print what stands round each point (0.25 m cells) and the surfaces under it, then stop
##
## Boots the game like the tests, then walks the world chunk by chunk (a 3x3 window of chunks at a time) and builds its
## own collision in the default space on layers 21-24 (nothing of the game's own physics is read or changed):
##   web colliders (colliders/<key>.json; the trees' trunk cylinders on their own layer), the static chunks' solid
##   triangles (chunks/<key>.glb, toon / lambert / opaque basic materials; flora, water and glow materials left out) and
##   the parts (room shells, animated groups) as trimeshes, plus the instances from instances/<key>.bin (analytic:
##   trunk cylinder, crown / rock ellipsoid from protos.json).
## Checks (docs/systems/world.md "Clipping audit"):
##   a  every story place (data/story/**/places.json), web anchor (assets/world/anchors.json), cast home (stand_point)
##      and story prop spot: a 0.3 m capsule from 0.2 to 1.7 m over the feet inside a solid, feet floating > 0.25 m or
##      buried, closer than 0.4 m to a wall, a roof over a bare-terrain floor with grass; air points (flight routes): a
##      0.5 m ball inside a solid. A suggestion (nearest spot with 0.5 m clear, same level) comes with each.
##   b  grass blades (render/grass.gdshader, Look.grass_clear_at + the path / water terms) through the topmost solid
##      floor within 0.6 m of the terrain (paving, roads, floors, decks), and the drawn terrain (its triangles) over
##      such a floor where it shows lawn or blades, clustered; flora rooted under a floor.
##   c  tree trunks and crowns, rocks and props through static solids and colliders, fences through rocks and trunks,
##      trunks inside trunks, props floating over or half sunk into the ground.
## Ranked by severity (3 high … 1 low) x visibility (near story spots, roads, settlements). Writes report.json and
## REPORT.md to <out> (default: the folder majo-trailer-2/audit/clipworld beside this repo). The fix tables it checks
## against: data/world_fixes.json (applied by systems/world at load). tools/audit/clip_stills.gd renders the top items.

var Layer = null   # res://systems/story/layer.gd (loaded after the boot: it names the G autoload)
const DIR := "res://assets/world/"
const L_COL := 1 << 20      # web colliders (not flora)
const L_FLORA := 1 << 21    # web flora colliders (tree trunks)
const L_MESH := 1 << 22     # static chunk + part triangles (solid materials)
const L_PIECE := 1 << 23    # the solids of the story's own set pieces (a shelf holds a basket up)
const M_SOLID := L_COL | L_MESH
const CHUNK := 256.0
const HALF := 2560.0
const FLOOR_MAX := 0.6      # floors within this of the terrain (over: blades poke through; under: the terrain and its
                            # blades cover the floor)
const BLADE := 0.45         # tallest lawn blade (m) at grass factor 1 (render/grass.gdshader reach x lane x bh)
const FENCES := ["flora_fence", "flora_drywall", "flora_hedge"]
const LOW_PROPS := ["flora_haybale", "flora_log1", "flora_logMoss", "flora_fallen1", "flora_stump", "flora_fence",
	"flora_drywall"]

var g: Node
var W: Node
var S: Node
var C: Node
var LookCls = null
var out_dir := ""
var top_n := 40
var only_keys: Array = []
var probe_at: Array = []    # --probe=x,y,z[;x,y,z]: print a 5 x 5 m occupancy map round a point (spot fixing) and stop
var map_box: Array = []      # --map=x0,z0,x1,z1: a character map of the floor cells there (map_<x0>_<z0>.txt)

var mats: Array = []          # material id -> {solid, floor, name}
var protos: Dictionary = {}
var cols_index: Dictionary = {}
var inst_index: Dictionary = {}
var chunk_index: Dictionary = {}
var parts_by_key: Dictionary = {}
var col_tags: Array = []
var field: Image
var zones: Array = []

var spots: Array = []         # {id, pos, air, who, kinds, src}
var walks := {}  # key -> sampled on-foot leader segments, including the spaces between story markers
var spot_pts: PackedVector2Array = PackedVector2Array()
var settles: Array = []       # [Vector2 centre, r]
var items: Array = []
var counts: Dictionary = {}

var _holder: Node3D
var _win: Dictionary = {}     # key -> [Node]
var _faces: Dictionary = {}   # key -> {solid: PackedVector3Array, floor: PackedVector3Array, fmat: PackedInt32Array}
var _presence: Dictionary = {} # Vector2i (8 m cell) -> true: something solid there (static triangles, colliders)
var _inst: Dictionary = {}    # key -> Array of instance records
var _gcells: Dictionary = {}  # Vector2i (1 m) -> [floor offset, material id]
var _ss: PhysicsDirectSpaceState3D
var _q := PhysicsShapeQueryParameters3D.new()
var _ray := PhysicsRayQueryParameters3D.new()
var _cap03 := CapsuleShape3D.new()
var _cap04 := CapsuleShape3D.new()
var _cap05 := CapsuleShape3D.new()
var _ball05 := SphereShape3D.new()
var _cyl := CylinderShape3D.new()
var _unit := PackedVector3Array()  # points on the unit sphere (ellipsoid shapes scale them)
var _t0 := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_t0 = Time.get_ticks_msec()
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out_dir = a.substr(6)
		elif a.begins_with("--top="):
			top_n = int(a.substr(6))
		elif a.begins_with("--keys="):
			only_keys = Array(a.substr(7).split(","))
		elif a.begins_with("--probe="):
			for t in a.substr(8).split(";"):
				probe_at.append(Array(t.split(",")).map(func(v): return float(v)))
		elif a.begins_with("--map="):
			map_box = Array(a.substr(6).split(",")).map(func(v): return int(v))
	if out_dir == "":
		out_dir = ProjectSettings.globalize_path("res://").path_join("../majo-trailer-2/audit/clipworld").simplify_path()
	elif not out_dir.begins_with("/"):
		out_dir = ProjectSettings.globalize_path("res://").path_join(out_dir).simplify_path()
	DirAccess.make_dir_recursive_absolute(out_dir)
	await _boot()
	W = g.sys("world")
	S = g.sys("story")
	C = g.sys("cast")
	if W == null or not W.ready_ok:
		printerr("[audit] no world (bake in assets/world?)")
		quit(1)
		return
	LookCls = load("res://systems/look/look.gd")
	Layer = load("res://systems/story/layer.gd")
	_ss = root.world_3d.direct_space_state
	_cap03.radius = 0.3
	_cap03.height = 1.5
	_cap04.radius = 0.4
	_cap04.height = 1.4
	_cap05.radius = 0.5
	_cap05.height = 1.4
	_ball05.radius = 0.5
	_ray.hit_back_faces = true
	_ray.hit_from_inside = false
	_q.margin = 0.0
	_holder = Node3D.new()
	_holder.name = "clip_audit"
	root.add_child(_holder)
	_tables()
	_spots()
	_modules()
	print("[audit] %d spots, %d zones, tables %.1f s" % [spots.size(), zones.size(), _secs()])
	if probe_at.size() > 0:
		for pa: Array in probe_at:
			await _probe(Vector3(pa[0], pa[1], pa[2]))
		quit(0)
		return
	var keys := _order()
	var n := 0
	for key in keys:
		await _window(key)
		_check_spots(key)
		_check_walks(key)
		_check_pieces(key)
		_check_instances(key)
		_raster_floors(key)
		n += 1
		if n % 10 == 0:
			print("[audit] %d/%d chunks, %d items, %.0f s" % [n, keys.size(), items.size(), _secs()])
	for k in _win.keys():
		_drop(k)
	_grass_items()
	if map_box.size() == 4:
		_map()
	_finish()
	quit(0)


func _secs() -> float:
	return (Time.get_ticks_msec() - _t0) / 1000.0


func _boot() -> void:
	change_scene_to_file("res://scenes/boot.tscn")
	await process_frame
	g = root.get_node("G")
	if not g.booted_ok:
		await g.booted
	for i in 3:
		await process_frame


func _json(path: String, fallback):
	if not FileAccess.file_exists(path):
		return fallback
	var v = JSON.parse_string(FileAccess.get_file_as_string(path))
	return v if v != null else fallback


# ---- tables ------------------------------------------------------------------------------------------------------------

func _tables() -> void:
	for r in _json(DIR + "materials.json", {}).get("materials", []):
		var ty = r.get("type")
		var nm := str(r.get("name", ""))
		var transparent := bool(r.get("transparent", false)) and float(r.get("opacity", 1.0)) < 0.99
		var solid: bool = ty is String and (ty == "MeshToonMaterial" or ty == "MeshLambertMaterial" or ty == "MeshStandardMaterial"
			or ty == "MeshPhongMaterial" or (ty == "MeshBasicMaterial" and not transparent)) and not transparent \
			and nm != "flora-fields" and nm != "setpiece_pool"
		var id := int(r.get("id", mats.size()))
		while mats.size() <= id:
			mats.append({"solid": false, "floor": false, "name": ""})
		mats[id] = {"solid": solid, "floor": solid and nm != "rice field banks", "name": nm}
	for r in _json(DIR + "protos.json", {}).get("protos", []):
		protos[str(r.id)] = r
	var ci: Dictionary = _json(DIR + "colliders.json", {})
	col_tags = ci.get("tags", [])
	for r in ci.get("chunks", []):
		cols_index[str(r.key)] = r
	for r in _json(DIR + "instances.json", {}).get("chunks", []):
		inst_index[str(r.key)] = r
	for r in _json(DIR + "chunks.json", {}).get("chunks", []):
		chunk_index[str(r.key)] = r
	for r in _json(DIR + "parts.json", {}).get("parts", []):
		var k := str(r.key)
		if not parts_by_key.has(k):
			parts_by_key[k] = []
		parts_by_key[k].append(r)
	var t: Dictionary = _json(DIR + "world.json", {}).get("terrain", {})
	var d: Dictionary = t.get("data", {})
	if not d.is_empty():
		var dn := int(d.n)
		# Use the exact CPU tiles of the texture sent to grass and terrain, including
		# district paving. The headless renderer cannot read the GPU texture back.
		var size: int = W.understory.COUNT
		var tiles: Array = W.understory._fields
		var side := floori(float(dn) / size)
		if not OS.get_cmdline_user_args().has("--baked-field") and tiles.size() == side * side and size * side == dn:
			field = Image.create(dn, dn, false, Image.FORMAT_RGBAH)
			for j in side:
				for i in side:
					var pixels: PackedByteArray = tiles[j * side + i].decompress(size * size * 8, FileAccess.COMPRESSION_FASTLZ)
					var tile := Image.create_from_data(size, size, false, Image.FORMAT_RGBAH, pixels)
					field.blit_rect(tile, Rect2i(0, 0, size, size), Vector2i(i, j) * size)
			print("[audit] using live terrain and paving")
		else:
			field = Image.create_from_data(dn, dn, false, Image.FORMAT_RGBAH, FileAccess.get_file_as_bytes(DIR + str(d.file)))
	zones = W.grass_clear_zones()
	var poi: Dictionary = _json(DIR + "anchors.json", {}).get("poi", {})
	for k in poi:
		var p = poi[k]
		if p is Dictionary and p.has("r") and float(p.r) < 300.0 and k != "wilds" and k != "trialLake":
			settles.append([Vector2(float(p.x), float(p.z)), float(p.r)])
	for a in 12:
		for b in range(1, 6):
			var th := a * TAU / 12.0
			var ph := b * PI / 6.0
			_unit.append(Vector3(sin(ph) * cos(th), cos(ph), sin(ph) * sin(th)))
	_unit.append(Vector3.UP)
	_unit.append(Vector3.DOWN)


## Terrain data (web field): r height, g footpath distance (m, cap 30), b river distance (m, cap 120).
func _field(x: float, z: float) -> Color:
	if field == null:
		return Color(0, 99, 99, 0)
	var n := field.get_width()
	var u := clampf((x + HALF) / (2.0 * HALF) * n - 0.5, 0.0, n - 1.001)
	var v := clampf((z + HALF) / (2.0 * HALF) * n - 0.5, 0.0, n - 1.001)
	var i := int(u)
	var j := int(v)
	var fu := u - i
	var fv := v - j
	return field.get_pixel(i, j).lerp(field.get_pixel(i + 1, j), fu).lerp(
		field.get_pixel(i, j + 1).lerp(field.get_pixel(i + 1, j + 1), fu), fv)


## The grass shader's blade factor at (x, z): water, footpaths (wider in settlements), clear zones, plazas, farms.
func grass_amt(x: float, z: float) -> float:
	var f := _field(x, z)
	var gh: float = W.height_at(x, z)
	if gh < 0.3:
		return 0.0
	var in_set := 0.0
	for zn: Dictionary in zones:
		if str(zn.get("kind", "")) == "settle":
			var d := Vector2(x - float(zn.x), z - float(zn.z)).length()
			in_set = maxf(in_set, 1.0 - smoothstep(float(zn.r) * 0.8, float(zn.r), d))
	var pw := 1.3 + 0.7 * in_set
	var amt := smoothstep(pw * 0.5, pw * 1.5, f.g)
	if amt <= 0.0:
		return 0.0
	var nrm: Vector3 = W.ground_normal(x, z)
	return amt * LookCls.grass_clear_at(zones, x, z, gh, {"road": f.g, "river": f.b, "slope": 1.0 - nrm.y})


## 0..1: how much a player sees this spot (story places, roads, settlements).
func vis_at(p: Vector3) -> Dictionary:
	var best := 1e9
	var bi := -1
	var q := Vector2(p.x, p.z)
	for i in spot_pts.size():
		var d := q.distance_squared_to(spot_pts[i])
		if d < best:
			best = d
			bi = i
	best = sqrt(best)
	var path := _field(p.x, p.z).g
	var inset := 0.0
	for s in settles:
		if q.distance_to(s[0]) < float(s[1]):
			inset = 1.0
	var v := maxf(maxf(1.0 - best / 80.0, 0.85 * (1.0 - path / 30.0)), maxf(0.6 * inset, 0.2))
	return {"vis": clampf(v, 0.0, 1.0), "near": spots[bi].id if bi >= 0 else "", "near_m": best, "path_m": path}


# ---- spots ---------------------------------------------------------------------------------------------------------------

func _use(u: Dictionary, id, kind: String, extra := {}) -> void:
	if not (id is String) or id == "" or id == "none":
		return
	if not u.has(id):
		u[id] = {"kinds": {}, "who": [], "y": null, "src": []}
	u[id].kinds[kind] = true
	if extra.has("who") and not u[id].who.has(extra.who):
		u[id].who.append(extra.who)
	if extra.get("y") != null:
		u[id].y = float(extra.y)
	if extra.has("src") and not u[id].src.has(extra.src):
		u[id].src.append(extra.src)


func _walk(o, u: Dictionary, src: String, step := {}) -> void:
	if o is Dictionary:
		var st := step
		if o.has("kind") and o.has("id"):
			st = o
		for k in o:
			var v = o[k]
			if k == "anchor" and v is String:
				var kind := str(st.get("kind", "anchor"))
				if bool(st.get("broom", false)):
					kind = "air"
				_use(u, v, kind, {"src": src, "who": st.get("npc", "")} if st.get("npc") is String else {"src": src})
			elif k == "points" and v is Array:
				if st.get("kind") == "follow_trail" and st.has("npc") and not st.get("broom", false):
					_record_walk(st.id, v)
				for p in v:
					if p is String:
						_use(u, p, "air" if bool(st.get("broom", false)) else "route", {"src": src})
					elif p is Dictionary and p.get("at") is String:
						_use(u, p.at, "air" if p.get("y") != null or bool(st.get("broom", false)) else "route", {"src": src, "y": p.get("y")})
			elif k == "at" and v is String and not o.has("points"):
				_use(u, v, "prop" if src.ends_with("props.json") else "at", {"src": src, "y": o.get("y")})
			elif k == "homes" and v is Dictionary:
				for hk in v:
					_use(u, v[hk], "person", {"src": src, "who": str(o.get("_id", ""))})
			else:
				_walk(v, u, src, st)
	elif o is Array:
		for v in o:
			_walk(v, u, src, step)


func _spots() -> void:
	var u := {}
	var files: Array = []
	var stack := ["res://data/story"]
	while not stack.is_empty():
		var d: String = stack.pop_back()
		for f in DirAccess.get_files_at(d):
			if f.ends_with(".json"):
				files.append(d.path_join(f))
		for s in DirAccess.get_directories_at(d):
			stack.append(d.path_join(s))
	for f in files:
		var data = _json(f, null)
		if data == null:
			continue
		if f.ends_with("cast.json") and data is Dictionary:
			for id in data:
				if data[id] is Dictionary:
					data[id]["_id"] = id
		_walk(data, u, f.replace("res://", ""))
	# chapter modules name places in code: "c_e1_walk%d" etc.
	var code := {}
	var re := RegEx.create_from_string("\"(c_e\\d_[A-Za-z0-9_]*?)(%d)?\"")
	for f in DirAccess.get_files_at("res://systems/story/client"):
		if f.ends_with(".gd"):
			for m in re.search_all(FileAccess.get_file_as_string("res://systems/story/client/" + f)):
				code[m.get_string(1) + ("#" if m.get_string(2) != "" else "")] = f
	var places: Dictionary = Layer._data("places")
	for id in places:
		if id == "note" or not (places[id] is Dictionary):
			continue
		var used: Dictionary = u.get(id, {"kinds": {}, "who": [], "y": null, "src": []})
		if code.has(id):
			used.kinds["module"] = true
		for ck in code:
			if ck.ends_with("#") and id.begins_with(ck.trim_suffix("#")) and id.substr(ck.length() - 1).is_valid_int():
				used.kinds["module"] = true
		_add_spot(id, S.anchor(id), used, "place", places[id].get("y") != null)
	var an: Dictionary = _json(DIR + "anchors.json", {}).get("anchors", {})
	for id in an:
		if places.has(id):
			continue
		var used: Dictionary = u.get(id, {"kinds": {}, "who": [], "y": null, "src": []})
		used.kinds["web"] = true
		_add_spot(id, W.anchor(id), used, "anchor", true)
	# people moved aside from their anchor (cast.gd stand_point) and every client / step home
	var pairs := [["father", "home"], ["mother", "home"], ["father", "farewell"], ["saya", "innDesk"], ["saya", "roof"],
		["fran", "franTrial"]]
	if C:
		for id in C.client_homes:
			for hk in C.client_homes[id]:
				pairs.append([id, str(C.client_homes[id][hk])])
		for id in C.step_homes:
			for hk in C.step_homes[id]:
				pairs.append([id, str(C.step_homes[id][hk])])
	var seen := {}
	for pr in pairs:
		var k := "%s@%s" % pr
		if seen.has(k) or pr[1] == "none":
			continue
		seen[k] = true
		var a: Vector3 = S.anchor(pr[1])
		var sp: Vector3 = C.stand_point(pr[0], pr[1]) if C else a
		if Vector2(sp.x - a.x, sp.z - a.z).length() > 0.05:
			_add_spot(k, sp, {"kinds": {"person": true}, "who": [pr[0]], "y": null, "src": ["cast.stand_point"]}, "stand", false)
			spots[-1]["ytop"] = a.y + 0.75   # cast.gd stand_point: set down on the surface under it (S.ground)
		else:
			for s in spots:
				if s.id == pr[1]:
					s.kinds["person"] = true
					if not s.who.has(pr[0]):
						s.who.append(pr[0])
	# story props (kit props.json): their spot + y
	for s in spots:
		spot_pts.append(Vector2(s.pos.x, s.pos.z))


func _add_spot(id: String, p: Vector3, used: Dictionary, src: String, has_y: bool) -> void:
	if p == Vector3.INF or p == Vector3.ZERO:
		return
	var kinds: Dictionary = used.kinds
	var air := kinds.has("air") and not (kinds.has("person") or kinds.has("talk") or kinds.has("object") or kinds.has("route"))
	# a broom point whose people all fly (cast flyers, e.g. the roof children's race start): they hover there
	if kinds.has("air") and not kinds.has("object") and not kinds.has("route") and used.who.size() > 0 and C \
			and used.who.all(func(w): return (C.flyers as Array).has(w)):
		air = true
	var pos := p
	if used.y != null and (kinds.has("prop") or kinds.has("air")):
		pos.y += float(used.y)
	spots.append({"id": id, "pos": pos, "air": air, "who": used.who, "kinds": kinds, "src": src, "has_y": has_y,
		"files": used.src})


# ---- chunk order and window ------------------------------------------------------------------------------------------

func _ki(key: String) -> Vector2i:
	var p := key.split("_")
	return Vector2i(int(p[0]), int(p[1]))


func _key_of(x: float, z: float) -> String:
	return "%d_%d" % [int(floor((x + HALF) / CHUNK)), int(floor((z + HALF) / CHUNK))]


func _order() -> Array:
	var ks := {}
	for k in chunk_index:
		ks[k] = true
	for k in inst_index:
		ks[k] = true
	for k in parts_by_key:
		ks[k] = true
	for s in spots:
		ks[_key_of(s.pos.x, s.pos.z)] = true
	var arr: Array = []
	for k in ks:
		if only_keys.is_empty() or only_keys.has(k):
			arr.append(k)
	arr.sort_custom(func(a, b):
		var A := _ki(a)
		var B := _ki(b)
		if A.y != B.y:
			return A.y < B.y
		return A.x < B.x if A.y % 2 == 0 else A.x > B.x)
	return arr


func _window(key: String) -> void:
	var c := _ki(key)
	var want := {}
	for dj in [-1, 0, 1]:
		for di in [-1, 0, 1]:
			want["%d_%d" % [c.x + di, c.y + dj]] = true
	for k in _win.keys():
		if not want.has(k):
			_drop(k)
	var built := false
	for k in want:
		if not _win.has(k):
			_build(k)
			built = true
	if built:
		for i in 2:
			await physics_frame
	_ss = root.world_3d.direct_space_state


func _drop(k: String) -> void:
	for n in _win.get(k, []):
		if is_instance_valid(n):
			n.queue_free()
	_win.erase(k)
	_faces.erase(k)
	_inst.erase(k)


func _body(nm: String, layer: int) -> StaticBody3D:
	var b := StaticBody3D.new()
	b.name = nm
	b.collision_layer = layer
	b.collision_mask = 0
	_holder.add_child(b)
	return b


func _build(k: String) -> void:
	var nodes: Array = []
	var solid := PackedVector3Array()
	var flo := PackedVector3Array()
	var fmat := PackedInt32Array()
	# static chunk
	if chunk_index.has(k):
		var path := DIR + str(chunk_index[k].get("file", "chunks/" + k + ".glb"))
		if ResourceLoader.exists(path):
			var n: Node3D = (load(path) as PackedScene).instantiate()
			W.bake_fixes.cut(k, n)
			_collect(n, Transform3D.IDENTITY, solid, flo, fmat)
			n.free()
	var pf := PackedVector3Array()
	for r in parts_by_key.get(k, []):
		var path := DIR + str(r.file)
		if not ResourceLoader.exists(path):
			continue
		var a: Array = r.transform
		var xf := Transform3D(Vector3(a[0], a[1], a[2]), Vector3(a[3], a[4], a[5]), Vector3(a[6], a[7], a[8]), Vector3(a[9], a[10], a[11]))
		var n: Node = (load(path) as PackedScene).instantiate()
		var ps := PackedVector3Array()
		_collect(n, xf, ps, flo, fmat, true)
		n.free()
		if ps.size() >= 3:
			var b := _body("part " + str(r.id), L_MESH)
			b.set_meta("what", "part:" + str(r.id))
			var sh := ConcavePolygonShape3D.new()
			sh.backface_collision = true
			sh.set_faces(ps)
			var cs := CollisionShape3D.new()
			cs.shape = sh
			b.add_child(cs)
			nodes.append(b)
			pf.append_array(ps)
	if solid.size() >= 3:
		var b := _body("static " + k, L_MESH)
		b.set_meta("what", "static:" + k)
		var sh := ConcavePolygonShape3D.new()
		sh.backface_collision = true
		sh.set_faces(solid)
		var cs := CollisionShape3D.new()
		cs.shape = sh
		b.add_child(cs)
		nodes.append(b)
	for i in range(0, solid.size(), 3):
		_mark(solid[i], solid[i + 1], solid[i + 2])
	for i in range(0, pf.size(), 3):
		_mark(pf[i], pf[i + 1], pf[i + 2])
	_faces[k] = {"floor": flo, "fmat": fmat}
	# web colliders
	if cols_index.has(k):
		var data = W.bake_fixes.collision(k, _json(DIR + "colliders/" + str(cols_index[k].get("file", k + ".json")), {}))
		if data is Dictionary:
			var bc := _body("cols " + k, L_COL)
			var bf := _body("flora " + k, L_FLORA)
			var names_c: Array = []
			var names_f: Array = []
			for b in data.get("boxes", []) + data.get("plats", []):
				var y0 := float(b[1])
				var y1 := float(b[2])
				var cs := CollisionShape3D.new()
				var tag := _tag(b[7]) if b.size() > 7 else "?"
				if float(b[5]) < 0.0:
					var cy := CylinderShape3D.new()
					cy.radius = float(b[4])
					cy.height = maxf(y1 - y0, 0.02)
					cs.shape = cy
					cs.position = Vector3(float(b[0]), (y0 + y1) * 0.5, float(b[3]))
				else:
					var bx := BoxShape3D.new()
					bx.size = Vector3(float(b[4]) * 2.0, maxf(y1 - y0, 0.02), float(b[5]) * 2.0)
					cs.shape = bx
					cs.transform = Transform3D(Basis(Vector3.UP, float(b[6])), Vector3(float(b[0]), (y0 + y1) * 0.5, float(b[3])))
				var fl := tag == "flora"
				(bf if fl else bc).add_child(cs)
				(names_f if fl else names_c).append(tag)
				if not fl:
					var r := maxf(float(b[4]), absf(float(b[5])))
					_mark_box(float(b[0]), float(b[3]), r)
			for cyd in W.placed_cylinders(k, data.get("cyls", [])):
				var y0 := float(cyd[1])
				var y1 := float(cyd[2])
				var cs := CollisionShape3D.new()
				var cy := CylinderShape3D.new()
				cy.radius = float(cyd[4])
				cy.height = maxf(y1 - y0, 0.02)
				cs.shape = cy
				cs.position = Vector3(float(cyd[0]), (y0 + y1) * 0.5, float(cyd[3]))
				var tag := _tag(cyd[5]) if cyd.size() > 5 else "?"
				var fl := tag == "flora"
				(bf if fl else bc).add_child(cs)
				(names_f if fl else names_c).append(tag)
				if not fl:
					_mark_box(float(cyd[0]), float(cyd[3]), float(cyd[4]))
			bc.set_meta("names", names_c)
			bf.set_meta("names", names_f)
			bc.set_meta("what", "col:" + k)
			bf.set_meta("what", "flora:" + k)
			nodes.append(bc)
			nodes.append(bf)
	_win[k] = nodes


func _tag(t) -> String:
	if t is float or t is int:
		var i := int(t)
		return str(col_tags[i]) if i >= 0 and i < col_tags.size() else str(i)
	return str(t)


func _collect(n: Node, parent: Transform3D, solid: PackedVector3Array, flo: PackedVector3Array, fmat: PackedInt32Array, part := false) -> void:
	var xf := parent
	if n is Node3D:
		xf = parent * (n as Node3D).transform
	if n is MeshInstance3D and (n as MeshInstance3D).mesh:
		var mesh: Mesh = (n as MeshInstance3D).mesh
		for s in mesh.get_surface_count():
			var m := mesh.surface_get_material(s)
			var nm: String = m.resource_name if m else ""
			var mid := int(nm.substr(2)) if nm.begins_with("wm") else -1
			var row: Dictionary = mats[mid] if mid >= 0 and mid < mats.size() else {"solid": true, "floor": true}
			if not row.solid:
				continue
			var arr := mesh.surface_get_arrays(s)
			var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
			var ix = arr[Mesh.ARRAY_INDEX]
			var tri := PackedVector3Array()
			if ix is PackedInt32Array and ix.size() > 0:
				tri.resize(ix.size())
				for i in ix.size():
					tri[i] = xf * vs[ix[i]]
			else:
				tri.resize(vs.size())
				for i in vs.size():
					tri[i] = xf * vs[i]
			solid.append_array(tri)
			if row.floor:
				for i in range(0, tri.size() - 2, 3):
					var a := tri[i]
					var b := tri[i + 1]
					var c := tri[i + 2]
					var nrm := (b - a).cross(c - a)
					var l := nrm.length()
					if l < 1e-4 or absf(nrm.y) / l < 0.75:
						continue
					flo.append(a)
					flo.append(b)
					flo.append(c)
					fmat.append(mid)
	for ch in n.get_children():
		_collect(ch, xf, solid, flo, fmat, part)


func _mark(a: Vector3, b: Vector3, c: Vector3) -> void:
	var x0 := int(floor(minf(a.x, minf(b.x, c.x)) / 8.0))
	var x1 := int(floor(maxf(a.x, maxf(b.x, c.x)) / 8.0))
	var z0 := int(floor(minf(a.z, minf(b.z, c.z)) / 8.0))
	var z1 := int(floor(maxf(a.z, maxf(b.z, c.z)) / 8.0))
	if (x1 - x0) * (z1 - z0) > 64:
		return   # a huge triangle (a landform, a lake bed): its cells come from smaller neighbours
	for i in range(x0, x1 + 1):
		for j in range(z0, z1 + 1):
			_presence[Vector2i(i, j)] = true


func _mark_box(x: float, z: float, r: float) -> void:
	for i in range(int(floor((x - r) / 8.0)), int(floor((x + r) / 8.0)) + 1):
		for j in range(int(floor((z - r) / 8.0)), int(floor((z + r) / 8.0)) + 1):
			_presence[Vector2i(i, j)] = true


func _present(p: Vector3, r: float) -> bool:
	for i in range(int(floor((p.x - r) / 8.0)), int(floor((p.x + r) / 8.0)) + 1):
		for j in range(int(floor((p.z - r) / 8.0)), int(floor((p.z + r) / 8.0)) + 1):
			if _presence.has(Vector2i(i, j)):
				return true
	return false


# ---- queries --------------------------------------------------------------------------------------------------------

func _hits(shape: Shape3D, xf: Transform3D, mask: int, maxn := 6) -> Array:
	_q.shape = shape
	_q.transform = xf
	_q.collision_mask = mask
	var out: Array = []
	for h in _ss.intersect_shape(_q, maxn):
		out.append(_hit_name(h))
	return out


func _hit_name(h: Dictionary) -> String:
	var o = h.get("collider")
	if o is Node:
		var nm: Array = o.get_meta("names", [])
		var si := int(h.get("shape", 0))
		if si < nm.size():
			return "col:" + str(nm[si])
		return str(o.get_meta("what", o.name))
	return "?"


func _ray_hit(from: Vector3, to: Vector3, mask: int) -> Dictionary:
	_ray.from = from
	_ray.to = to
	_ray.collision_mask = mask
	var h := _ss.intersect_ray(_ray)
	if h.is_empty():
		return {}
	return {"y": (h.position as Vector3).y, "pos": h.position, "n": h.normal, "what": _hit_name(h)}


## The surface under (x, z) below y_top: the higher of the terrain and the first solid hit.
func _support(x: float, z: float, y_top: float, mask := L_MESH) -> Dictionary:
	var t: float = W.height_at(x, z)
	var h := _ray_hit(Vector3(x, y_top, z), Vector3(x, minf(t, y_top) - 1.0, z), mask)
	if not h.is_empty() and h.y > t - 0.02:
		return {"y": h.y, "what": h.what, "terrain": t}
	return {"y": t, "what": "terrain", "terrain": t}


# ---- instances ---------------------------------------------------------------------------------------------------------

func _inst_of(k: String) -> Array:
	if _inst.has(k):
		return _inst[k]
	var out: Array = []
	_inst[k] = out
	var row: Dictionary = inst_index.get(k, {})
	if row.is_empty():
		return out
	var bytes := FileAccess.get_file_as_bytes(DIR + "instances/" + str(row.file))
	if bytes.is_empty():
		return out
	for b in row.blocks:
		var pid := str(b.proto)
		var pr: Dictionary = protos.get(pid, {})
		var df: Dictionary = pr.get("def", {})
		var kind := str(df.get("kind", "inst" if str(pr.get("kind", "")) == "instanced" else "plant"))
		if pid.begins_with("im_siteTree"):
			kind = "sitetree"
		elif pid.begins_with("im_flowerSea"):
			kind = "plant"
		elif pid.begins_with("im_trial_basin"):
			kind = "shelf"
		var buf := bytes.slice(int(b.offset), int(b.offset) + int(b.count) * int(b.stride) * 4).to_float32_array()
		var st := int(b.stride)
		var ids := PackedInt32Array()
		buf = W.fix_block(k, pid, buf, st, ids)
		for slot in buf.size() / st:
			var i := slot if ids.is_empty() else ids[slot]
			var o := slot * st
			var xf := Transform3D(Basis(Vector3(buf[o], buf[o + 4], buf[o + 8]), Vector3(buf[o + 1], buf[o + 5], buf[o + 9]),
				Vector3(buf[o + 2], buf[o + 6], buf[o + 10])), Vector3(buf[o + 3], buf[o + 7], buf[o + 11]))
			var rec := {"key": k, "proto": pid, "i": i, "kind": kind, "xf": xf, "s": xf.basis.get_scale().y, "def": df,
				"crown": pr.get("crown", {}), "h": float(pr.get("height", 1.0)), "box": pr.get("box", {})}
			out.append(rec)
	return out


func _near_inst(p: Vector3, r: float) -> Array:
	var out: Array = []
	var k0 := _ki(_key_of(p.x - r, p.z - r))
	var k1 := _ki(_key_of(p.x + r, p.z + r))
	for i in range(k0.x, k1.x + 1):
		for j in range(k0.y, k1.y + 1):
			for rec in _inst_of("%d_%d" % [i, j]):
				var o: Vector3 = rec.xf.origin
				if absf(o.x - p.x) < r and absf(o.z - p.z) < r:
					out.append(rec)
	return out


## The trunk of a tree: [base, top, radius] (world).
func _trunk(rec: Dictionary) -> Array:
	var s: float = rec.s
	var cr: Dictionary = rec.crown
	var r := float(rec.def.get("trunkR", 0.3)) * s
	var top := clampf(float(cr.get("cy", 2.0)) - float(cr.get("ry", 1.0)), 0.8, 6.0)
	var o: Vector3 = rec.xf.origin
	return [o, o + rec.xf.basis.y.normalized() * top * s, r]


## Is world point w inside the instance's ellipsoid (crown / rock body) scaled by k and grown by g m?
func _in_ell(rec: Dictionary, w: Vector3, k: float, g := 0.0) -> bool:
	var cr: Dictionary = rec.crown
	if cr.is_empty():
		return false
	var q: Vector3 = rec.xf.affine_inverse() * w
	var s: float = maxf(rec.s, 0.01)
	var rx := float(cr.rx) * k + g / s
	var ry := float(cr.ry) * k + g / s
	var rz := float(cr.get("rz", cr.rx)) * k + g / s
	var d := Vector3((q.x - float(cr.cx)) / rx, (q.y - float(cr.cy)) / ry, (q.z - float(cr.get("cz", 0.0))) / rz)
	return d.length_squared() < 1.0


## Which instances a standing person (feet p, radius r, 0.2 .. 1.7 m) is inside.
func _inst_person(p: Vector3, r: float, y0 := 0.2) -> Array:
	var out: Array = []
	for rec in _near_inst(p, 12.0):
		match str(rec.kind):
			"tree", "sitetree":
				var t := _trunk(rec)
				var o: Vector3 = t[0]
				if Vector2(o.x - p.x, o.z - p.z).length() < float(t[2]) + r and p.y + 1.7 > o.y and p.y + y0 < (t[1] as Vector3).y:
					out.append("trunk:" + str(rec.proto))
					continue
				for h in [0.6, 1.2, 1.7]:
					if _in_ell(rec, p + Vector3(0, h, 0), 0.55, r):
						out.append("crown:" + str(rec.proto))
						break
			"rock":
				for h in [y0, 0.6, 1.1, 1.7]:
					if _in_ell(rec, p + Vector3(0, h, 0), 0.85, r):
						out.append("rock:" + str(rec.proto))
						break
			"plant":
				if str(rec.proto) == "flora_hedge" or str(rec.proto).begins_with("flora_bush"):
					for h in [0.4, 0.8]:
						if _in_ell(rec, p + Vector3(0, h, 0), 0.7, r * 0.5):
							out.append("bush:" + str(rec.proto))
							break
	return out


# ---- a: spots ----------------------------------------------------------------------------------------------------------

const STAND := ["person", "talk", "route", "lead", "reach", "web", "anchor"]
const OBJECT := ["object", "flag", "at", "choose", "deduce", "rewind", "carry_to", "listen", "tie"]
## web anchors that name a thing, not where someone stands (a book, a save point, a chest, a door …)
var WEB_THINGS := RegEx.create_from_string("(?i)book|bottle|save|chest|shrine|lantern|signs|repair|ring_start|door|spawn|snag|crossing|wilds|meadow|edge|practice|training")


## What a spot is for: "stand" (someone stands there), "object" (an interaction point / marker), "target" (a spell
## target on a set piece), "prop" (a story prop's place), "set" (only chapter code builds something there).
func spot_role(sp: Dictionary) -> String:
	var k: Dictionary = sp.kinds
	if k.has("web") and sp.who.is_empty() and k.size() == 1 and WEB_THINGS.search(str(sp.id)) != null:
		return "object"
	for s in STAND:
		if k.has(s):
			return "stand"
	if sp.who.size() > 0:
		return "stand"
	for s in OBJECT:
		if k.has(s):
			return "object"
	if k.has("cast_at"):
		return "target"
	if k.has("prop"):
		return "prop"
	return "set"


## A leader walks the whole segment. A waypoint at either side of a
## waist-high wall can be perfectly clear even while the walk clips it.
func _record_walk(id: String, points: Array) -> void:
	var prev := Vector3.INF
	for i in points.size():
		var a = points[i]
		var name := str(a.get("at", "")) if a is Dictionary else str(a)
		if name.is_empty():
			prev = Vector3.INF
			continue
		var p: Vector3 = S.anchor(name)
		if prev.is_finite() and p.is_finite():
			var span := Vector2(p.x - prev.x, p.z - prev.z).length()
			var steps := ceili(span / 0.15)
			for j in steps:
				var at := prev.lerp(p, float(j) / steps)
				at.y = W.height_at(at.x, at.z)
				walks.get_or_add(_key_of(at.x, at.z), []).append([at, id, i])
		prev = p


func _check_walks(key: String) -> void:
	var reported := {}
	for sample in walks.get(key, []):
		var leg := "%s/%d" % [sample[1], sample[2]]
		if reported.has(leg):
			continue
		var pos: Vector3 = sample[0]
		var xf := Transform3D(Basis(), pos + Vector3.UP * 0.95)
		var hits := _hits(_cap03, xf, L_MESH | L_COL | L_FLORA)
		if not hits.is_empty():
			_item("a", "walk_blocked", pos, 3, "walking %s: through %s" % [leg, _names(hits)], {"route": leg})
			reported[leg] = true


func _check_spots(key: String) -> void:
	for sp in spots:
		if _key_of(sp.pos.x, sp.pos.z) != key:
			continue
		var role := spot_role(sp)
		if role == "target":
			continue
		if sp.has("ytop"):
			sp.pos.y = float(_support(sp.pos.x, sp.pos.z, float(sp.ytop), L_MESH | L_COL).y)
		var r := spot_report(sp.pos, sp.air)
		var kinds: Array = sp.kinds.keys()
		var what := "%s [%s] %s%s" % [sp.id, role, ",".join(kinds), (" (" + ",".join(sp.who) + ")") if sp.who.size() > 0 else ""]
		var info := {"spot": sp.id, "role": role, "suggest": r.suggest, "hover": snappedf(r.hover, 0.01)}
		if sp.air:
			if r.inside.size() > 0:
				_item("a", "air_inside", sp.pos, 2, "%s: air point inside %s" % [what, _names(r.inside)], info)
			continue
		# an object spot marks a thing (a well, a desk, a window): inside that thing's own mesh is where it belongs
		var sev_in: int = {"stand": 3, "object": 1, "prop": 2, "set": 1}[role]
		if r.inside.size() > 0:
			_item("a", "spot_inside", sp.pos, sev_in, "%s: inside %s" % [what, _names(r.inside)], info)
		if r.hover < -0.25 and role != "set":
			_item("a", "spot_buried", sp.pos, 3 if role == "stand" else (1 if role == "object" else 2), "%s: %.2f m under %s" % [what, -r.hover, r.support], info)
		elif r.hover > 0.25 and r.hover < 3.0 and role == "stand":
			_item("a", "spot_floating", sp.pos, 3, "%s: feet %.2f m over %s" % [what, r.hover, r.support], info)
		elif r.hover > 0.25 and role == "prop":
			_item("a", "prop_floating", sp.pos, 1, "%s: %.2f m over %s (on a set piece?)" % [what, r.hover, r.support], info)
		if r.inside.is_empty() and r.cols.size() > 0 and role == "stand":
			_item("a", "spot_in_collider", sp.pos, 1, "%s: inside the collider %s (not drawn)" % [what, _names(r.cols)], info)
		if r.inside.is_empty() and r.near.size() > 0 and role == "stand":
			_item("a", "spot_wall", sp.pos, 1, "%s: within 0.4 m of %s" % [what, _names(r.near)], info)
		if r.roofed and r.bare and r.grass > 0.15 and r.inside.is_empty() and role != "set":
			_item("a", "spot_roof_grass", sp.pos, 2, "%s: under %s on bare terrain with grass %.2f" % [what, r.roof, r.grass], info)


func _names(a: Array) -> String:
	var u := {}
	for x in a:
		u[x] = true
	return ", ".join(u.keys())


## Everything the audit knows about a standing spot (also used by the fix pass and tests).
func spot_report(p: Vector3, air := false) -> Dictionary:
	var out := {"inside": [], "near": [], "cols": [], "hover": 0.0, "support": "", "roofed": false, "bare": false, "grass": 0.0,
		"roof": "", "suggest": null}
	if air:
		out.inside = _hits(_ball05, Transform3D(Basis(), p), L_MESH | L_FLORA)
		for rec in _near_inst(p, 12.0):
			if str(rec.kind) in ["rock", "tree", "sitetree"] and _in_ell(rec, p, 0.6, 0.3):
				out.inside.append(str(rec.kind) + ":" + str(rec.proto))
		if out.inside.size() > 0:
			out.suggest = _suggest(p, true)
		return out
	var sup := _support(p.x, p.z, p.y + 1.2)
	out.hover = p.y - float(sup.y)
	out.support = str(sup.what)
	out.inside = _hits(_cap03, Transform3D(Basis(), p + Vector3(0, 0.95, 0)), L_MESH | L_FLORA) + _inst_person(p, 0.3)
	out.near = _hits(_cap04, Transform3D(Basis(), p + Vector3(0, 1.0, 0)), L_MESH | L_FLORA) + _inst_person(p, 0.4, 0.3)
	out["cols"] = _hits(_cap03, Transform3D(Basis(), p + Vector3(0, 0.95, 0)), L_COL)
	var up := _ray_hit(p + Vector3(0, 1.9, 0), p + Vector3(0, 14.0, 0), L_MESH)
	out.roofed = not up.is_empty()
	out.roof = str(up.get("what", ""))
	out.bare = str(sup.what) == "terrain"
	out.grass = grass_amt(p.x, p.z) if out.bare else 0.0
	if out.inside.size() > 0 or absf(out.hover) > 0.25 or out.near.size() > 0 or out.cols.size() > 0:
		out.suggest = _suggest(p, false)
	return out


## The nearest point within 4 m that stands on a surface at the same level (±0.4 m) with 0.5 m clear all round.
func _suggest(p: Vector3, air: bool):
	for ri in range(1, 17):
		var r := ri * 0.25
		var n := 8 + ri * 2
		for a in n:
			var th := a * TAU / n
			var q := p + Vector3(cos(th) * r, 0, sin(th) * r)
			if air:
				if _hits(_ball05, Transform3D(Basis(), q), M_SOLID | L_FLORA, 1).is_empty():
					return [snappedf(q.x, 0.05), snappedf(q.y, 0.05), snappedf(q.z, 0.05)]
				continue
			var sup := _support(q.x, q.z, p.y + 1.2, L_MESH | L_COL)
			if absf(float(sup.y) - p.y) > 0.4:
				continue
			q.y = float(sup.y)
			if not _hits(_cap05, Transform3D(Basis(), q + Vector3(0, 1.0, 0)), M_SOLID | L_FLORA, 1).is_empty():
				continue
			if not _inst_person(q, 0.5, 0.3).is_empty():
				continue
			return [snappedf(q.x, 0.05), snappedf(q.y, 0.01), snappedf(q.z, 0.05)]
	return null



# ---- a: chapter set pieces (systems/story/client/ep1_props.gd: built from primitives at places) ------------------------

var pieces: Array = []   # {name, xf (world), aabb (mesh-local), root_y, own}


func _modules() -> void:
	var L = S.layer if S else null
	if L == null:
		return
	var m = L.module("ep1")
	if m == null or not ("props" in m) or m.props == null:
		return
	var pr = m.props
	for fn in ["_build_town", "_build_forest"]:
		if pr.has_method(fn):
			pr.call(fn)
	for r in pr.get_children():
		if not (r is Node3D):
			continue
		var own: Array[RID] = []   # its solids: other pieces may stand on them, it does not stand on itself
		for b: StaticBody3D in r.find_children("*", "StaticBody3D", true, false):
			b.collision_layer |= L_PIECE
			own.append(b.get_rid())
		var stack: Array = [[r, (r as Node3D).transform]]
		while not stack.is_empty():
			var e: Array = stack.pop_back()
			var n: Node = e[0]
			var xf: Transform3D = e[1]
			if n is MeshInstance3D and (n as MeshInstance3D).mesh:
				pieces.append({"name": "%s/%s" % [_place_near((r as Node3D).position), n.name], "xf": xf, "aabb": (n as MeshInstance3D).get_aabb(),
					"root_y": (r as Node3D).position.y, "own": own})
			for c in n.get_children():
				if c is Node3D:
					stack.append([c, xf * (c as Node3D).transform])
	print("[audit] %d chapter-one set piece meshes" % pieces.size())


func _place_near(p: Vector3) -> String:
	var best := 1e9
	var id := "?"
	for sp in spots:
		var d: float = Vector2(sp.pos.x - p.x, sp.pos.z - p.z).length()
		if d < best:
			best = d
			id = sp.id
	return id if best < 0.5 else "%s+%.0fm" % [id, best]


func _check_pieces(key: String) -> void:
	for pc in pieces:
		var xf: Transform3D = pc.xf
		var o := xf.origin
		if _key_of(o.x, o.z) != key:
			continue
		var bb: AABB = pc.aabb
		var cs: Array = []
		for i in 8:
			cs.append(xf * bb.get_endpoint(i))
		var lo := 1e9
		for c: Vector3 in cs:
			lo = minf(lo, c.y)
		var name := "set piece %s" % pc.name
		# (small things, threads and hands are hung or set on something: only pieces with a footprint stand)
		var foot_w := maxf(bb.size.x * xf.basis.get_scale().x, bb.size.z * xf.basis.get_scale().z)
		if absf(lo - float(pc.root_y)) < 0.06 and bb.size.y > 0.15 and foot_w >= 0.3:
			# stands on the ground of its place: each foot corner against the surface under it
			var gaps: Array = []
			var feet: Array = []
			_ray.exclude = pc.own
			for c: Vector3 in cs:
				if c.y < lo + 0.02:
					var sup := _support(c.x, c.z, c.y + 0.6, L_MESH | L_PIECE)
					gaps.append(c.y - float(sup.y))
					feet.append(c)
			_ray.exclude = []
			var mx: float = gaps.max()
			var mn: float = gaps.min()
			if mx > 0.12:
				var ft: Vector3 = feet[gaps.find(mx)]
				_item("a", "piece_floating", o, 3 if mx > 0.25 else 2, "%s: one foot %.2f m over the ground" % [name, mx], {"piece": pc.name,
					"gap": snappedf(mx, 0.01), "foot": [snappedf(ft.x, 0.01), snappedf(ft.y, 0.01), snappedf(ft.z, 0.01)],
					"size": [snappedf(bb.size.x, 0.01), snappedf(bb.size.y, 0.01), snappedf(bb.size.z, 0.01)]})
			elif mn < -0.3:
				_item("a", "piece_sunk", o, 1, "%s: sunk %.2f m at one foot" % [name, -mn], {"piece": pc.name})
		# deep through a wall or a roof (80 % of its box)
		var sz := bb.size * xf.basis.get_scale() * 0.8
		if sz.x > 0.05 and sz.y > 0.05 and sz.z > 0.05:
			var bx := BoxShape3D.new()
			bx.size = sz
			var hs := _hits(bx, Transform3D(xf.basis.orthonormalized(), xf * bb.get_center()), L_MESH, 3)
			if hs.size() > 0:
				_item("a", "piece_inside", o, 2, "%s: through %s" % [name, _names(hs)], {"piece": pc.name})

# ---- c: instances ------------------------------------------------------------------------------------------------------

func _check_instances(key: String) -> void:
	var recs := _inst_of(key)
	var trunks: Array = []
	var bodies: Array = []
	var fences: Array = []
	for rec in recs:
		var o: Vector3 = rec.xf.origin
		var kind := str(rec.kind)
		var pid := str(rec.proto)
		var reach: float = (maxf(float(rec.crown.get("rx", 1.0)), float(rec.crown.get("rz", 1.0))) * float(rec.s) + 1.0) if not rec.crown.is_empty() else 3.0
		var near_solid := _present(o, reach)
		var tag := "%s#%d" % [pid, rec.i]
		if kind == "tree" or kind == "sitetree":
			var t := _trunk(rec)
			trunks.append([rec, t])
			if near_solid:
				var b: Vector3 = t[0]
				var top: Vector3 = t[1]
				var len := b.distance_to(top) - 0.4
				if len > 0.2:
					_cyl.radius = maxf(float(t[2]) * 0.85, 0.05)
					_cyl.height = len
					var ax := (top - b).normalized()
					var xf := Transform3D(Basis(Quaternion(Vector3.UP, ax)), b + ax * (0.4 + len * 0.5))
					var hs := _hits(_cyl, xf, L_MESH, 3)
					if hs.size() > 0:
						_item("c", "trunk_through", o, 3, "tree trunk %s through %s" % [tag, _names(hs)], _irec(rec))
				if not rec.crown.is_empty():
					var deep := _hits(_ell_shape(rec, 0.45), _ell_xf(rec), L_MESH, 3)
					if deep.size() > 0:
						_item("c", "crown_deep", o, 3, "tree crown %s deep through %s" % [tag, ", ".join(deep)], _irec(rec))
					else:
						var hs2 := _hits(_ell_shape(rec, 0.75), _ell_xf(rec), L_MESH, 3)
						if hs2.size() > 0:
							_item("c", "crown_through", o, 2, "tree crown %s through %s" % [tag, ", ".join(hs2)], _irec(rec))
		elif kind == "rock":
			if FENCES.has(pid):
				fences.append(rec)
			else:
				bodies.append(rec)
			if near_solid and not rec.crown.is_empty():
				var deep := _hits(_ell_shape(rec, 0.5), _ell_xf(rec), L_MESH, 3)
				if deep.size() > 0:
					_item("c", "rock_deep", o, 3, "%s %s deep through %s" % ["fence" if FENCES.has(pid) else "rock/prop", tag, ", ".join(deep)], _irec(rec))
				else:
					var hs := _hits(_ell_shape(rec, 0.8), _ell_xf(rec), L_MESH, 3)
					if hs.size() > 0:
						_item("c", "rock_through", o, 2, "%s %s through %s" % ["fence" if FENCES.has(pid) else "rock/prop", tag, ", ".join(hs)], _irec(rec))
			_ground_fit(rec, tag)
		elif kind == "plant":
			if near_solid and not rec.crown.is_empty():
				# rooted under a floor / paving: the plant pokes up through it
				var top: float = o.y + float(rec.h) * float(rec.s)
				var h := _ray_hit(Vector3(o.x, top + 0.05, o.z), Vector3(o.x, o.y + 0.04, o.z), L_MESH)
				if not h.is_empty() and float(h.y) < top - 0.08:
					_item("b", "flora_under_floor", o, 2, "%s rooted %.2f m under %s (pokes %.2f m through)" % [tag, float(h.y) - o.y, h.what, top - float(h.y)], _irec(rec))
				elif pid == "flora_hedge" or pid.begins_with("flora_bush") or pid.begins_with("flora_reed"):
					var hs := _hits(_ell_shape(rec, 0.6), _ell_xf(rec), L_MESH, 3)
					if hs.size() > 0:
						_item("c", "plant_through", o, 1, "%s through %s" % [tag, ", ".join(hs)], _irec(rec))
		elif kind == "shelf" or kind == "inst":
			pass
	# instance against instance: trunks in trunks, fences through rocks and trunks
	for i in trunks.size():
		var a: Array = trunks[i][1]
		for j in range(i + 1, trunks.size()):
			var b: Array = trunks[j][1]
			var d := Vector2((a[0] as Vector3).x - (b[0] as Vector3).x, (a[0] as Vector3).z - (b[0] as Vector3).z).length()
			if d < (float(a[2]) + float(b[2])) * 0.9 and d < 2.0 and d > 0.05:
				var ra: Dictionary = trunks[i][0]
				_item("c", "trunk_in_trunk", a[0], 2, "trunks %s#%d and %s#%d %.2f m apart" % [ra.proto, ra.i, trunks[j][0].proto, trunks[j][0].i, d], _irec(ra))
	for f in fences:
		var fo: Vector3 = f.xf.origin
		for t in trunks:
			var tb: Vector3 = t[1][0]
			if fo.distance_to(tb) < 4.0 and _in_ell(f, tb + Vector3(0, 0.5, 0), 1.0, float(t[1][2]) * 0.8):
				_item("c", "fence_trunk", fo, 2, "fence %s#%d through trunk %s#%d" % [f.proto, f.i, t[0].proto, t[0].i], _irec(f))
		for b in bodies:
			var bo: Vector3 = b.xf.origin
			if fo.distance_to(bo) < 5.0 and str(b.proto) != str(f.proto):
				var c: Vector3 = b.xf * Vector3(float(b.crown.get("cx", 0.0)), float(b.crown.get("cy", 0.3)), float(b.crown.get("cz", 0.0)))
				var rr := minf(float(b.crown.get("rx", 0.3)), float(b.crown.get("rz", 0.3))) * float(b.s) * 0.6
				if rr > 0.12 and _in_ell(f, c, 1.0, rr):
					_item("c", "fence_rock", fo, 2, "fence %s#%d through %s#%d" % [f.proto, f.i, b.proto, b.i], _irec(f))


func _irec(rec: Dictionary) -> Dictionary:
	var o: Vector3 = rec.xf.origin
	return {"inst": {"key": rec.key, "proto": rec.proto, "i": rec.i, "at": [snappedf(o.x, 0.01), snappedf(o.y, 0.01), snappedf(o.z, 0.01)]}}


func _ell_shape(rec: Dictionary, k: float) -> ConvexPolygonShape3D:
	var cr: Dictionary = rec.crown
	var sh := ConvexPolygonShape3D.new()
	var pts := PackedVector3Array()
	var s: float = rec.s * k
	var rx := float(cr.rx) * s
	var ry := float(cr.ry) * s
	var rz := float(cr.get("rz", cr.rx)) * s
	for p: Vector3 in _unit:
		pts.append(Vector3(p.x * rx, p.y * ry, p.z * rz))
	sh.points = pts
	sh.margin = 0.0
	return sh


## Shapes take no scale: the instance's rotation, at the ellipsoid's centre (the scale is in the points).
func _ell_xf(rec: Dictionary) -> Transform3D:
	var cr: Dictionary = rec.crown
	var xf: Transform3D = rec.xf
	return Transform3D(xf.basis.orthonormalized(), xf * Vector3(float(cr.cx), float(cr.cy), float(cr.get("cz", 0.0))))


## Props and rocks against the terrain: floating ends, half sunk.
func _ground_fit(rec: Dictionary, tag: String) -> void:
	var pid := str(rec.proto)
	var box = rec.box
	if not (box is Dictionary) or not box.has("min"):
		return
	var xf: Transform3D = rec.xf
	var lo: Array = box.min
	var hi: Array = box.max
	var y0 := float(lo[1])
	var h: float = (float(hi[1]) - y0) * float(rec.s)
	if h < 0.25:
		return
	var gaps: Array = []
	var pts: Array = [Vector3((float(lo[0]) + float(hi[0])) * 0.5, y0, (float(lo[2]) + float(hi[2])) * 0.5)]
	if LOW_PROPS.has(pid):
		for cx in [float(lo[0]) * 0.85, float(hi[0]) * 0.85]:
			for cz in [float(lo[2]) * 0.85, float(hi[2]) * 0.85]:
				pts.append(Vector3(cx, y0, cz))
	for lp in pts:
		var w: Vector3 = xf * lp
		gaps.append(w.y - W.height_at(w.x, w.z))
	var mx: float = gaps.max()
	var mn: float = gaps.min()
	var o := xf.origin
	if LOW_PROPS.has(pid):
		if mx > 0.3:
			_item("c", "prop_floating", o, 2 if mx < 0.6 else 3, "%s floats %.2f m over the ground at one end (h %.1f m)" % [tag, mx, h], _irec(rec))
		elif mn < -0.45 * h and mx < -0.2 * h:
			_item("c", "prop_sunk", o, 2, "%s sunk %.2f m (of %.1f m)" % [tag, -mn, h], _irec(rec))
	elif float(gaps[0]) > 0.2:
		_item("c", "rock_floating", o, 2 if float(gaps[0]) < 0.5 else 3, "%s base %.2f m over the ground" % [tag, float(gaps[0])], _irec(rec))


# ---- b: grass over floors ------------------------------------------------------------------------------------------------

func _raster_floors(key: String) -> void:
	var fd: Dictionary = _faces.get(key, {})
	if fd.is_empty():
		return
	var flo: PackedVector3Array = fd.floor
	var fmat: PackedInt32Array = fd.fmat
	var fresh: Array = []
	for t in fmat.size():
		var a := flo[t * 3]
		var b := flo[t * 3 + 1]
		var c := flo[t * 3 + 2]
		var x0 := int(floor(minf(a.x, minf(b.x, c.x))))
		var x1 := int(ceil(maxf(a.x, maxf(b.x, c.x))))
		var z0 := int(floor(minf(a.z, minf(b.z, c.z))))
		var z1 := int(ceil(maxf(a.z, maxf(b.z, c.z))))
		if (x1 - x0) * (z1 - z0) > 262144:
			continue
		var ymax := maxf(a.y, maxf(b.y, c.y))
		var ymin := minf(a.y, minf(b.y, c.y))
		# quick reject: the whole triangle far over the terrain at its corners
		var tmin := minf(W.height_at(a.x, a.z), minf(W.height_at(b.x, b.z), W.height_at(c.x, c.z)))
		var tmax := maxf(W.height_at(a.x, a.z), maxf(W.height_at(b.x, b.z), W.height_at(c.x, c.z)))
		if ymin > tmax + FLOOR_MAX + 2.0 or ymax < tmin - 2.0:
			continue
		var d := (b.z - c.z) * (a.x - c.x) + (c.x - b.x) * (a.z - c.z)
		if absf(d) < 1e-6:
			continue
		for i in range(x0, x1):
			for j in range(z0, z1):
				var px := i + 0.5
				var pz := j + 0.5
				var l1 := ((b.z - c.z) * (px - c.x) + (c.x - b.x) * (pz - c.z)) / d
				var l2 := ((c.z - a.z) * (px - c.x) + (a.x - c.x) * (pz - c.z)) / d
				var l3 := 1.0 - l1 - l2
				if l1 < 0.0 or l2 < 0.0 or l3 < 0.0:
					continue
				var y := l1 * a.y + l2 * b.y + l3 * c.y
				var off: float = y - W.height_at(px, pz)
				if off < -FLOOR_MAX or off > FLOOR_MAX:
					continue
				var cell := Vector2i(i, j)
				var cur = _gcells.get(cell)
				if cur == null:
					_gcells[cell] = [off, fmat[t], -1.0, false, y, 0.0, 0.0]
					fresh.append(cell)
				elif off > float(cur[0]):   # the topmost floor near the ground is the one seen
					cur[0] = off
					cur[1] = fmat[t]
					cur[4] = y
	# the blade factor and a roof over each new cell, while this window's solids are loaded
	for cell: Vector2i in fresh:
		var cr: Array = _gcells[cell]
		var amt := grass_amt(cell.x + 0.5, cell.y + 0.5)
		cr[2] = amt
		cr[6] = float(cr[4]) - _th(cell.x + 0.5, cell.y + 0.5)
		cr[5] = maxf(lawn_amt(cell.x + 0.5, cell.y + 0.5), amt) if float(cr[6]) < -0.03 else 0.0
		if _blades_through(cr) or float(cr[5]) > 0.3:
			var y0 := float(cr[4]) + 0.3
			cr[3] = not _ray_hit(Vector3(cell.x + 0.5, y0, cell.y + 0.5), Vector3(cell.x + 0.5, y0 + 14.0, cell.y + 0.5), L_MESH).is_empty()


## Blades stand through a floor cell: they grow there (the blades sit on the bilinear field) and stand taller than the
## floor lies over that ground, while the drawn terrain (triangles, _th) is not itself over the floor (then the floor
## is buried: lawn_floor).
func _blades_through(cr: Array) -> bool:
	return float(cr[2]) > 0.1 and float(cr[2]) * BLADE - float(cr[0]) > 0.04 and float(cr[6]) >= -0.03


## The drawn terrain's height at (x, z): systems/world _build_tile's triangles at full detail (the diagonal from
## (i + 1, j) to (i, j + 1)); height_at is bilinear and stands up to a few cm off it.
func _th(x: float, z: float) -> float:
	var n: int = W._n
	var u := clampf((x + 2560.0) / 2.0, 0.0, n - 1.001)
	var v := clampf((z + 2560.0) / 2.0, 0.0, n - 1.001)
	var i := int(u)
	var j := int(v)
	var fu := u - i
	var fv := v - j
	if fu + fv <= 1.0:
		var h00: float = W._hs(i, j)
		return h00 + (float(W._hs(i + 1, j)) - h00) * fu + (float(W._hs(i, j + 1)) - h00) * fv
	var h11: float = W._hs(i + 1, j + 1)
	return h11 + (float(W._hs(i, j + 1)) - h11) * (1.0 - fu) + (float(W._hs(i + 1, j)) - h11) * (1.0 - fv)


func _grass_items() -> void:
	var hot := {}
	var low := {}
	for cell in _gcells:
		var cr: Array = _gcells[cell]
		var off := float(cr[0])
		var amt := float(cr[2])
		if _blades_through(cr):
			hot[cell] = [off, amt, cr[1], cr[3]]
		elif float(cr[6]) < -0.03 and float(cr[5]) > 0.3:
			low[cell] = [float(cr[6]), float(cr[5]), cr[1], cr[3]]
	counts["floor_cells"] = _gcells.size()
	counts["grass_cells"] = hot.size()
	counts["lawn_cells"] = low.size()
	for comp in _clusters(hot):
		var c := _cluster_info(comp, hot)
		var sev := 1 if c.n < 4 else (2 if c.n < 20 else 3)
		if c.roofed:
			sev = mini(sev, 2)   # a room's floor: seen through doors and windows only
		_item("b", "grass_floor", c.ctr, sev, "grass through %d m² of floor / paving %.2f m over the terrain, grass %.2f (%s)%s" % [
			c.n, c.off, c.v, c.mats, ", under a roof" if c.roofed else ""],
			{"cells": c.n, "box": c.box, "amt": snappedf(c.v, 0.01), "off": snappedf(c.off, 0.01), "roofed": c.roofed})
	for comp in _clusters(low):
		var c := _cluster_info(comp, low)
		var sev := 1 if c.n < 6 else (2 if c.n < 40 else 3)
		if c.roofed:
			sev = mini(sev, 2)
		_item("b", "lawn_floor", c.ctr, sev, "terrain lawn over %d m² of floor / paving (the floor %.2f m under the terrain, lawn %.2f, %s)%s" % [
			c.n, -c.off, c.v, c.mats, ", under a roof" if c.roofed else ""],
			{"cells": c.n, "box": c.box, "lawn": snappedf(c.v, 0.01), "off": snappedf(c.off, 0.01), "roofed": c.roofed})


## --probe: 0.25 m cells, x left to right, z top to bottom, round p: '#' a solid triangle within 0.12 m somewhere
## 0.3 / 0.9 / 1.5 m over p.y, 'f' a trunk, 'o' the point itself, '.' clear. Also the surface under p.
func _probe(p: Vector3) -> void:
	await _window(_key_of(p.x, p.z))
	var ball := SphereShape3D.new()
	ball.radius = 0.12
	print("[probe] %s: support %s" % [str(p), str(_support(p.x, p.z, p.y + 1.0, L_MESH | L_COL))])
	for j in range(-10, 11):
		var row := ""
		for i in range(-10, 11):
			var q := p + Vector3(i * 0.25, 0, j * 0.25)
			var ch := "o" if i == 0 and j == 0 else "."
			for h in [0.3, 0.9, 1.5]:
				var hs := _hits(ball, Transform3D(Basis(), q + Vector3(0, h, 0)), L_MESH | L_FLORA, 1)
				if hs.size() > 0:
					ch = "f" if str(hs[0]).contains("flora") or str(hs[0]).contains("trunk") else "#"
					break
			row += ch
		print("[probe] %+6.2f %s" % [j * 0.25, row])
	# the surface under each 0.5 m point (from 3 m over p), m over / under p.y
	for j in range(-6, 7):
		var row := ""
		for i in range(-6, 7):
			var sp := _support(p.x + i * 0.5, p.z + j * 0.5, p.y + 3.0, L_MESH | L_COL)
			row += " %+5.1f" % (float(sp.y) - p.y)
		print("[probe] y %+5.1f%s" % [j * 0.5, row])


## --map: one character per 1 m cell, rows north to south (z up the file): ' ' no floor near the ground, g / G blades
## through it (G under a roof), l / L the terrain's lawn over it, - floor under the terrain, = level, + over it.
func _map() -> void:
	var lines: Array = ["map x %d..%d (left to right), z %d..%d (top to bottom)" % map_box]
	for j in range(map_box[1], map_box[3]):
		var row := ""
		for i in range(map_box[0], map_box[2]):
			var cr = _gcells.get(Vector2i(i, j))
			if cr == null:
				row += " "
				continue
			var off := float(cr[0])
			var ch := "+" if off > 0.05 else ("-" if off < -0.03 else "=")
			if _blades_through(cr):
				ch = "G" if cr[3] else "g"
			elif float(cr[6]) < -0.03 and float(cr[5]) > 0.3:
				ch = "L" if cr[3] else "l"
			row += ch
		lines.append(row)
	var f := FileAccess.open(out_dir.path_join("map_%d_%d.txt" % [map_box[0], map_box[1]]), FileAccess.WRITE)
	f.store_string("\n".join(lines) + "\n")


## Connected groups of 1 m cells (gaps of one cell bridged).
func _clusters(cells: Dictionary) -> Array:
	var out: Array = []
	var seen := {}
	for cell in cells:
		if seen.has(cell):
			continue
		var comp: Array = []
		var st: Array = [cell]
		seen[cell] = true
		while not st.is_empty():
			var c: Vector2i = st.pop_back()
			comp.append(c)
			for dj in [-2, -1, 0, 1, 2]:
				for di in [-2, -1, 0, 1, 2]:
					var nb := Vector2i(c.x + di, c.y + dj)
					if cells.has(nb) and not seen.has(nb):
						seen[nb] = true
						st.append(nb)
		out.append(comp)
	return out


func _cluster_info(comp: Array, cells: Dictionary) -> Dictionary:
	var lo := Vector2i(1 << 30, 1 << 30)
	var hi := Vector2i(-(1 << 30), -(1 << 30))
	var sx := 0.0
	var sz := 0.0
	var sv := 0.0
	var so := 0.0
	var mats_seen := {}
	var roofed := 0
	for c: Vector2i in comp:
		var r: Array = cells[c]
		roofed += 1 if r[3] else 0
		lo = Vector2i(mini(lo.x, c.x), mini(lo.y, c.y))
		hi = Vector2i(maxi(hi.x, c.x), maxi(hi.y, c.y))
		sx += c.x + 0.5
		sz += c.y + 0.5
		sv += float(r[1])
		so += float(r[0])
		mats_seen[int(r[2])] = true
	var n := comp.size()
	# the cell nearest the centre stands for the group (a ring-shaped group's centre may lie off it)
	var mid := Vector2(sx / n, sz / n)
	var ctr := Vector3(mid.x, 0, mid.y)
	var best := 1e9
	for c: Vector2i in comp:
		var d := Vector2(c.x + 0.5, c.y + 0.5).distance_squared_to(mid)
		if d < best:
			best = d
			ctr = Vector3(c.x + 0.5, 0, c.y + 0.5)
	ctr.y = W.height_at(ctr.x, ctr.z)
	var names: Array = []
	for m in mats_seen:
		names.append("wm%d%s" % [m, ("(" + str(mats[m].name) + ")") if m >= 0 and m < mats.size() and str(mats[m].name) not in ["", "+vc", "+svc"] else ""])
	return {"n": n, "ctr": ctr, "box": [lo.x, lo.y, hi.x + 1, hi.y + 1], "v": sv / n, "off": so / n, "mats": ",".join(names),
		"roofed": roofed * 2 > n}


## The terrain shader's painted lawn at (x, z) (render/terrain.gdshader): not on footpaths, settlement plazas or farms.
func lawn_amt(x: float, z: float) -> float:
	var f := _field(x, z)
	var plaza := 0.0
	for zn: Dictionary in zones:
		if str(zn.get("kind", "")) == "settle":
			var d := Vector2(x - float(zn.x), z - float(zn.z)).length()
			var pr := fposmod(float(zn.w), 1.0) * float(zn.r)
			plaza = maxf(plaza, 1.0 - smoothstep(pr - 1.0, pr + 2.5, d))
	return (1.0 - plaza) * smoothstep(1.0, 2.0, f.g)


# ---- report ------------------------------------------------------------------------------------------------------------

var _dedupe := {}


func _item(cat: String, kind: String, p: Vector3, sev: int, what: String, extra := {}) -> void:
	var dk := "%s@%.1f,%.1f,%.1f" % [kind, p.x, p.y, p.z]
	if _dedupe.has(dk) and kind != "spot_inside" and kind != "spot_floating" and kind != "spot_buried":
		return   # the same place again (a site tree split into parts, a spot named twice)
	_dedupe[dk] = true
	var v := vis_at(p)
	var it := {"cat": cat, "kind": kind, "sev": sev, "vis": snappedf(v.vis, 0.01), "score": snappedf(sev * float(v.vis), 0.01),
		"pos": [snappedf(p.x, 0.01), snappedf(p.y, 0.01), snappedf(p.z, 0.01)], "what": what, "near": v.near,
		"near_m": snappedf(v.near_m, 0.1), "path_m": snappedf(v.path_m, 0.1)}
	it.merge(extra)
	items.append(it)
	counts[kind] = int(counts.get(kind, 0)) + 1


func high(it: Dictionary) -> bool:
	return int(it.sev) >= 3 and float(it.vis) >= 0.5


func _finish() -> void:
	items.sort_custom(func(a, b): return float(a.score) > float(b.score) if a.score != b.score else int(a.sev) > int(b.sev))
	var per := {}
	var nh := 0
	for it in items:
		var k := "%s/%s" % [it.cat, it.kind]
		if not per.has(k):
			per[k] = {"all": 0, "high": 0, "sev3": 0}
		per[k].all += 1
		if int(it.sev) >= 3:
			per[k].sev3 += 1
		if high(it):
			per[k].high += 1
			nh += 1
	var rep := {"generated": Time.get_datetime_string_from_system(), "seconds": snappedf(_secs(), 0.1), "spots": spots.size(),
		"high": nh, "per_kind": per, "counts": counts, "items": items}
	var f := FileAccess.open(out_dir.path_join("report.json"), FileAccess.WRITE)
	f.store_string(JSON.stringify(rep, " ", false))
	f.close()
	var md := PackedStringArray()
	md.append("# Clipping audit (穿模)\n")
	md.append("Generated %s by `tools/audit/clip_audit.gd` in %.0f s: %d story spots checked, %d findings, **%d high** (severity 3 and visibility >= 0.5).\n" % [rep.generated, _secs(), spots.size(), items.size(), nh])
	md.append("Severity 3 high, 2 medium, 1 low; visibility 0..1 from the nearest story spot (80 m), the nearest footpath (30 m) and settlements. Score = severity x visibility.\n")
	md.append("| category / kind | all | severity 3 | high |\n| --- | ---: | ---: | ---: |")
	var ks := per.keys()
	ks.sort()
	for k in ks:
		md.append("| %s | %d | %d | %d |" % [k, per[k].all, per[k].sev3, per[k].high])
	md.append("\n## Top %d\n" % top_n)
	md.append("| # | score | sev | vis | cat | where (x, y, z) | near | what |\n| ---: | ---: | ---: | ---: | --- | --- | --- | --- |")
	for i in mini(top_n, items.size()):
		var it: Dictionary = items[i]
		md.append("| %d | %.2f | %d | %.2f | %s/%s | %.1f, %.1f, %.1f | %s (%.0f m) | %s%s |" % [i + 1, it.score, it.sev, it.vis, it.cat, it.kind,
			it.pos[0], it.pos[1], it.pos[2], it.near, it.near_m, str(it.what).replace("|", "/"),
			(" → suggest %s" % str(it.suggest)) if it.get("suggest") != null else ""])
	var f2 := FileAccess.open(out_dir.path_join("REPORT.md"), FileAccess.WRITE)
	f2.store_string("\n".join(md) + "\n")
	f2.close()
	print("[audit] done in %.0f s: %d items, %d high -> %s" % [_secs(), items.size(), nh, out_dir])
	for k in ks:
		print("  %-28s all %5d  sev3 %4d  high %4d" % [k, per[k].all, per[k].sev3, per[k].high])
