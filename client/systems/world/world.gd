extends Node
## systems/world — the island of the web edition, baked out of the running web build by tools/bake/bake.mjs into
## assets/world/ and streamed around the camera. Nothing here ports the web's procedural builders. See
## docs/systems/world.md for the file layout, the numbers carried over and what is still missing.
##
##   height_at(x, z) -> float        ground height (the web's heightAt on its 2 m grid; the flooded state is applied)
##   terrain_top_at(x, z) -> float  the higher of the LOD 0 face and height_at for stone foundations
##   loose(x, z, r) -> Array / off(things, x, z) -> float   the field walls, fences, hedges, crops and bushes round a place,
##                                   which have no body, and how far a point is from the nearest
##   ground_normal(x, z) -> Vector3
##   anchor(name) -> Vector3         JOURNEY_ANCHORS + world anchors (y = the topmost surface); Vector3.INF if unknown
##   water_level_at(x, z) -> float   sea level where the ground is below it, a rock pool's level inside it, else -INF
##   grass_clear_zones() -> Array    room floors and pool water the look's grass leaves bare (Look.grass_clear)
##   set_flooded(on)                 episode-two state (flag majo_trial_lake): the flooded trial lake east of home
##   settle(pos)                     load everything a position needs, now (teleports, captures); its colliders stay
##                                   PIN_MS after, so the teleport that follows finds them wherever the camera is
##   ground_ready(x, z, terrain_only = false) -> bool   the physics ground there is in (terrain heightfield +
##                                   chunk colliders, or the heightfield alone): the player's loading guard waits on it
##   fit(pos, radius = 0.4, height = 1.6) -> bool   room for a body with its feet there (no solid touches it)
##   reach(pos)                      settle(pos) if the place is not loaded yet (player.gd put)
##   chunk_key(x, z) / is_loaded(kind, key) / stats()
##   deform_offset_at / base_height_at / deform_read / base_read / deform_write / deform_batch / deform_clear /
##   deform_flush                    the hook magic digs craters through (systems/elements/destruction.gd)
##   carve_guard(x, z) / protection_at(x, z) / guard_near(x, z, R)   story places magic must not reshape
##   set_fade(source, k, how) / fade_of(source)   dull / droop a baked instanced proto by k (episode three's flower sea)
##   set_source_look(source, mesh, m, shadow)    the default mesh + material of a baked instanced proto (the look's
##                                   flower-sea heads); set_source_material(source, m) overrides the material on top
## Debug camera: `-- --fly` (WASD, Q/E down/up, hold the right mouse button to look, Shift ×6) and/or
## `-- --cam=px,py,pz,tx,ty,tz [--fov=50]`. `-- --flooded` starts in the flooded state.

const DIR := "res://assets/world/"
const HALF := 2560.0          # the baked square is [-HALF, HALF]² (web ATLAS_HALF)
const STEP := 2.0             # height grid spacing (m)
const SPAN := 8               # grid steps: ground_span keeps the lowest and highest ground by blocks of 16 m
const CHUNK := 256.0          # streaming chunk / terrain tile size (m)
const NC := 20                # chunks per side
const TILE_Q := 128           # grid steps per tile at terrain LOD 0
const LODS := 5               # terrain LOD k: one vertex every 2^k grid steps
const SEA := 0.0
const ROOM_MIN := 4.0         # a group of room shells at least this many m across is a room (grass_clear_zones)
## Where the web's grass stays off, beyond rooms and pools (grass_clear_zones; places from anchors.json poi):
## web terrain/shader.js SETTLE: poi id, kind + plaza radius fraction (1 raked gravel, 2 stone plaza, 3 dirt yard,
## 4 dirt + leaves, 5 stone palace, 6 snowy stone)
const GRASS_SETTLE := [["hometown", 1.62], ["bellcrown", 2.34], ["gate", 3.2], ["inn", 4.26], ["bellkeep", 5.78],
	["roof", 6.7], ["practice", 3.1], ["trial", 2.18]]
## web bellcrown.js BELL (CITY + (3, -89), half 234 x 157): the city keeps no grass, smoothstep(-0.2, 1.2) at its edge
const GRASS_CITY_BOX := [-2157.0, -609.0, 234.0, 157.0]
const GRASS_CROWN_R := 40.0   # web journey-map.js CROWN.r: no grass inside the crown country's ring wall (±1.5 m)

## Streaming radii in metres by quality tier; a `world` dictionary in the data/quality.json tier row overrides keys.
const TIERS := {
	"high": {"static": 1500.0, "parts": 900.0, "tree": 900.0, "rock": 500.0, "plant": 300.0, "inst": 600.0,
		"collider": 192.0, "lod": [384.0, 768.0, 1536.0, 3072.0], "per_frame": 3},
	"med": {"static": 1150.0, "parts": 700.0, "tree": 650.0, "rock": 400.0, "plant": 260.0, "inst": 450.0,
		"collider": 176.0, "lod": [288.0, 576.0, 1152.0, 2304.0], "per_frame": 2},
	"low": {"static": 850.0, "parts": 500.0, "tree": 450.0, "rock": 300.0, "plant": 220.0, "inst": 320.0,
		"collider": 160.0, "lod": [224.0, 448.0, 896.0, 1792.0], "per_frame": 2},
}

## Optional: a Callable(row: Dictionary) -> Material that the look system sets to give the baked surfaces its toon
## materials (row = one entry of materials.json). Without it, StandardMaterial3D placeholders are built.
var material_factory: Callable:
	set(v):
		material_factory = v
		if ready_ok:
			_refresh_materials()
var flooded := false
var region := ""                ## the journey's place she is in, "" on open land (systems/travel_notes tells it)
var ready_ok := false
var root: Node3D
var camera: Camera3D            ## the debug camera, when this system made one
var water_node: MeshInstance3D  ## placeholder sea plane (systems/water replaces it)
var fallback_light: Node3D      ## basic sun + environment, only when no sky system exists
var R: Dictionary = {}          ## the active radii

var _meta: Dictionary = {}
var _h := PackedFloat32Array()
var _n := 0
var _patch := PackedFloat32Array()
var _spans := PackedVector2Array()  # per block (lowest, highest), x > y: not asked for yet
var _pi0 := 0
var _pj0 := 0
var _pnx := 0
var _pnz := 0
var _fl_range := Rect2i()        # chunk index range of the flooded overrides
var _chunks: Dictionary = {}     # key -> row (chunks.json)
var _fl_chunks: Dictionary = {}
var _inst: Dictionary = {}       # key -> row (instances.json)
var _fl_inst: Dictionary = {}
var _cols: Dictionary = {}       # key -> row (colliders.json)
var _col_key: Dictionary = {}    # Vector2i(i, j) -> key of a collider chunk (ground_ready: no String per call)
var _fl_cols: Dictionary = {}
var _parts: Dictionary = {}      # key -> [rows] (parts.json)
var _fl_parts: Dictionary = {}
var _replacement_parts := {}
var _changing_groves := {}
var _protos: Dictionary = {}     # id -> row (protos.json)
# No material rows in the GLB for these two secondary pigments.
const MOSS_TINT := -2
const FUNGUS_TINT := -3
var _proto_mesh: Dictionary = {} # id -> [[Mesh, material id], ...]
var _mat_rows: Array = []
var _tex_rows: Array = []
var _mats: Dictionary = {}       # material id -> Material
var _texs: Dictionary = {}       # texture id -> Texture2D
var _anchors: Dictionary = {}
var _water: Dictionary = {}
var _pools: Array = []
var _terrain_mat: ShaderMaterial     # what the ground wears close by
var skin: RefCounted = null          ## the ground's three materials (systems/world/ground_skin.gd): its parameters are set there
var _data_tex: ImageTexture          # the web terrain data texture (r height, g path m, b river m, a wall shade)
var _wall_tex: ImageTexture          # which way a whole wall faces: the normals of its heights smoothed over 16 m, at 8 m a texel
var districts = preload("res://systems/world/districts.gd").new()
var _cut := false                       # a hill is cut into paddies: their floors lie over the height grid
var _mp: RefCounted = null           # round 20's height patch (systems/world/map_patch.gd), null without data/map
var landforms: RefCounted = null     ## round 20's landforms (systems/world/landforms.gd): towers, falls, mist, trees
var _contacts := preload("res://systems/world/foot_contacts.gd").new()
var _hearth = preload("res://systems/world/hearths.gd").new()   # the rooms' shared hearth fire light (web)
var _lamps = preload("res://systems/world/lamps.gd").new()   # the lanterns' pools of light by night (web light r3)
var _grass: Node3D                   # the look's grass rings, when the look system exists
var _grass_at := Vector3(INF, INF, INF)
var _floors: Array = []              # room floors and the web's fixed clearings for the grass (grass_clear_zones)
var _ground_noise: ImageTexture      # the bake's terrain noise (the grass's plaza rims and yard islands read it)
var _look_cls: Script                # systems/look's script (class Look) when present: static hooks

# live state
var _static: Dictionary = {}     # key -> Node3D | "loading"
var details := preload("res://systems/world/place_detail.gd").new()
var trim := preload("res://systems/world/window_trim.gd").new()
var skyline := preload("res://systems/world/skyline.gd").new()
var country := preload("res://systems/world/countryside.gd").new()
var _moss := preload("res://systems/world/moss.gd").new()
var _notes := preload("res://systems/world/mesh_notes.gd").new()
var meadow := preload("res://systems/world/meadow_motion.gd").new()
var botany := preload("res://systems/world/botany.gd").new()
var grove := preload("res://systems/world/grove.gd").new()
var field_stones := preload("res://systems/world/field_stones.gd").new()   # those of the meadows round the trial lake
var plots := preload("res://systems/world/plots.gd").new()   ## reads the instance chunks on worker threads
var understory := preload("res://systems/world/understory.gd").new()
var _distance_mesh := preload("res://systems/world/distance_mesh.gd").new()
var _instances: Dictionary = {}  # key -> Node3D
var _part_nodes: Dictionary = {} # key -> Node3D | "loading"
var _old_caps: Dictionary = {} # key -> retired rock supports, only on the active tile
var _city_shells: Dictionary = {} # key -> Array of RID: a town's true surfaces in pieces, beside the primitive compound
const LowWalls := preload("res://systems/world/low_walls.gd")
var _low: Dictionary = {}         # key -> RID, the field walls and fences she hops over
var _bodies: Dictionary = {}     # key -> RID (static collider body of a chunk)
var _raising: Dictionary = {}    # the chunk whose bodies are going up: key, data, at = the next shape (_raise)
var _tiles: Dictionary = {}      # Vector2i -> {lod, node, task, body}
var _pending: Dictionary = {}    # resource path -> [kind, key, version]
## Headless runs (tests) use the dummy renderer, whose mesh storage is not thread-safe: a chunk GLB loading on a loader
## thread while the main thread builds terrain meshes corrupts it ("mesh_add_surface: Parameter m is null" at setup,
## then a segfault at exit). There the chunks load on the main thread; the game keeps its threaded streaming.
var _sync_loads := DisplayServer.get_name() == "headless"
var _queue_inst: Array = []
var _hanging: Array = []        # chunks read by plots.gd whose blocks go up now, a few per frame
var _outfits: Array = []        # house chunks just put up, still to be finished (_outfit)
var _kit_jobs := {}             # house chunk -> [worker task, what it fills]
var _queue_col: Array = []
var _done_tiles: Array = []     # built on worker threads (under _mutex)
var _ready_tiles: Array = []    # waiting for their upload on the main thread
var _done_cols: Array = []      # parsed collider chunks (under _mutex): [key, version, data]
var _col_tasks: Dictionary = {} # key -> WorkerThreadPool task id
var _queue_tbody: Array = []    # terrain tiles waiting for their heightfield body
var _mutex := Mutex.new()
var _version := 0
var _scan_at := Vector3(INF, INF, INF)
var _scan_frames := 0
## Colliders (terrain heightfields, chunk bodies) stream around the camera and also around her feet (a cinematic camera
## far off must not take the ground from under her) and a settle() pin for PIN_MS (the teleport after it).
const PIN_MS := 5000
var _her := Vector3(INF, INF, INF)   # the player's feet at the last scan
## The solids of the last firm ground she stood on stay in too, however far she flies: the water, a fall or a lost fight puts
## her back there (player.gd put), on the roof or the bridge she left and not on the land under it.
const BACK_R := 8.0
var _back := Rect2i()                # the chunks within BACK_R of it, at the last scan
var _pin := Vector3(INF, INF, INF)
var _pin_until := 0                  # Time.get_ticks_msec() the pin lasts to; 0 = none
var _space: RID
var _fly := false
var _look := false
var _yaw := 0.0
var _pitch := 0.0
var _bench := 0.0               # `-- --world-bench=seconds`: fly home → city gate and print frame / streaming times
var _bench_t := 0.0
var _bench_n := 0
var _bench_dt := PackedFloat32Array()
var _bench_work := PackedFloat32Array()
var _cost := {"scan": 0.0, "tiles": 0.0, "static": 0.0, "parts": 0.0, "instances": 0.0, "colliders": 0.0, "tile_bodies": 0.0} # max ms per step
# deform hook (craters and heaps dug by magic; systems/elements/destruction.gd keeps the stamps and does the maths)
var _dg := PackedFloat32Array()  # height offsets on the cells of _h, empty until the first crater
var _dg_tiles: Dictionary = {}   # Vector2i -> true: tiles whose heights carry deform
var _dg_batch := 0               # > 0 while deform_batch(true) is open: refresh and event wait for the close
var _dg_rect := Rect2i()         # cells written while batching
var _guard: Array = []           # [x, z, r]: discs magic never reshapes (web ground.js STORY_GUARD)
var _story := PackedVector2Array() # the web JOURNEY_ANCHORS (protectionAt)
var _fix: Dictionary = {}        # chunk key -> [fix rows] (data/world_fixes.json "instances": drop / move one instance)
var trunks := preload("res://systems/world/trunk_layout.gd").new()
var stones := preload("res://systems/world/trunk_layout.gd").new()   # the same link for the boulders that were moved
var bake_fixes := preload("res://systems/world/bake_fixes.gd").new()   # what is cut from the static chunks, and solids they lack
const Woods := preload("res://systems/world/woods.gd")
const StillShadow := preload("res://systems/world/still_shadow.gd")
var woods := Woods.new()
var _fix_zones: Array = []       # data/world_fixes.json "grass_clear": paved ground the bake's clearings miss
var _camps: Dictionary = {}      # set_grass_zone: id -> zone
var _fit: Dictionary = {}        # proto -> "x" | "z": long props pitched to the ground along that axis (world_fixes "fit")
var _flora_tag := -1             # colliders.json tag index of the trees' trunk cylinders
var _anchor_fix: Dictionary = {}  # anchor name -> {x, y, z}: world_fixes "anchors", web places moved clear of a wall / tree
var _fades: Dictionary = {}      # protos.json source -> [k, how] (set_fade: applied to loaded and later chunks)
var _src_mats: Dictionary = {}   # protos.json source -> Material (set_source_material: loaded and later chunks)
var _src_looks: Dictionary = {}  # protos.json source -> [Mesh, Material, cast shadow] (set_source_look: their own look)
var _stats := {"tile_builds": 0, "chunk_loads": 0, "inst_loads": 0, "col_loads": 0, "load_ms_max": 0.0}
# sun-shadow casters of the instance blocks (render/cast_gate.gdshaderinc; web world/flora.js shadowD / impShadowD)
const CAST_CHUNK := 32.0          # the web's flora chunk (cast_gate MV_CAST_CHUNK)
const CAST_PAD := 6.0             # its crown pad (cast_gate MV_CAST_PAD)
var _cast_boxes: Dictionary = {}  # instance chunk key -> AABB holding every instance's padded flora chunk
var _cast_kinds: Dictionary = {}  # proto -> _cast_kind
var _cast_at := Vector3.INF       # camera position and forward at the last block pass
var _cast_fwd := Vector3.ZERO
## false = every block casts in full, plants too (the casting before round 11; A/B runs: tools/perf part "castgate")
var cast_gate := true:
	set(v):
		cast_gate = v
		_cast_at = Vector3.INF
		for key in _instances:
			var h = _instances[key]
			if h is Node3D:
				h.set_meta("cast", true)
				for m in h.get_children():
					if m is MultiMeshInstance3D:
						_cast_block(m)


# =================================================================================================================
# setup
# =================================================================================================================

func _progress(frac: float, key: String) -> void:
	G.emit("boot:progress", {"frac": frac, "text": G.t("core.boot." + key)})
	await get_tree().process_frame


func _unpacked() -> int:
	return maxi(0, _tiles.size() - int(_stats.tile_builds)) + _pending.size() + _queue_inst.size() + _hanging.size() + plots.count() + _outfits.size() \
		+ _queue_col.size() + _col_tasks.size() + int(not _raising.is_empty()) + _queue_tbody.size() + skyline.queue.size()


# Use the actual streaming queues. Bound uploads to a slice, yielding early
# when the workers are still busy. settle() remains the final barrier.
func _open_world(at: Vector3) -> void:
	_scan(at)
	var count := _unpacked()
	var total := maxi(count, 1)
	var last := -1
	while count > 0 or (landforms and not landforms.ready_ok):
		var until := Time.get_ticks_usec() + 18000
		for i in 32:
			var before := count
			if landforms:
				landforms.poll()
			_pump()
			count = _unpacked()
			if count == 0 or count >= before or Time.get_ticks_usec() > until:
				break
		# Don't relayout fresh labels when workers have nothing new to show.
		var step := floori(36.0 * (1.0 - float(count) / total))
		if step > last:
			await _progress(0.52 + 0.01 * step, "structures" if count else "landforms")
			last = step
		else:
			await get_tree().process_frame


func setup() -> void:
	var q: Dictionary = G.quality
	_distance_mesh.compact = q.get("compact_world", false)
	R = (TIERS.get(str(q.get("name", "high")), TIERS["high"]) as Dictionary).duplicate(true)
	var over = q.get("world")
	if over is Dictionary:
		for k in over:
			R[k] = over[k]
	# flora sun-shadow reach (data/quality.json flora_shadows: rocks / near models, trees with the web's impostor shadows)
	var fs = q.get("flora_shadows", [52.0, 170.0])
	R["cast_rock"] = float(fs[0]) if fs is Array else -1.0
	R["cast_tree"] = float(fs[1]) if fs is Array else -1.0
	_meta = _json("world.json", {})
	if _meta.is_empty():
		push_warning("[world] no bake in %s (run: node tools/bake/bake.mjs)" % DIR)
		return
	root = Node3D.new()
	root.name = "World"
	G.world_root.add_child(root)
	_space = root.get_world_3d().space
	_hearth.setup(root, details.material())
	if not _sync_loads:
		_contacts.setup(root)
	var opening: bool = G.preparing_title() and G.has_sys("ui")
	if opening:
		# Save's deferred title is constructed before the next scene tick.
		await get_tree().process_frame
		await _progress(0.08, "terrain")
	understory.setup(str(q.get("name", "high")))
	await _load_terrain(opening)
	if opening:
		await _progress(0.26, "props")
	_load_tables()
	if _mp:
		landforms = preload("res://systems/world/landforms.gd").new()
		landforms.hew(self, _mp)
	country.setup(self)
	if q.get("name") != "low":
		preload("res://systems/world/sea_stacks.gd").coast(root, details.material())
	skyline.setup(float(R.tree), str(q.get("name", "high")))
	if opening:
		await _progress(0.34, "flora")
	_hook_look()
	skin = preload("res://systems/world/ground_skin.gd").new(_terrain_mat, _look_cls.ground_shader(true) if _look_cls else null,
		_look_cls.ground_beyond() if _look_cls else null, float(q.get("shadow_distance", 200.0)))
	grove.setup(root, _look_cls, str(q.get("name", "high")), {"tree": R.tree, "plant": R.plant, "shade": R.cast_tree,
		"lit": INF if q.get("name", "high") == "ultra" else float(q.get("shadow_distance", 200.0))})
	for id: String in _protos:   # readers of a crown's box see the body that is drawn; height and stem radius are the bake's
		if grove.takes(id) and id.begins_with("flora_"):
			var body := TreeKit.row(TreeKit.species_of(id))
			_protos[id]["crown"] = {"cx": body.C[0], "cy": body.C[1], "cz": body.C[2], "rx": body.R[0], "ry": body.R[1], "rz": body.R[2]}
	field_stones.setup(self, str(q.get("name", "high")) == "low")
	plots.setup(self)
	meadow.setup(_grass, understory._material)
	botany.setup(root, _look_cls, str(q.get("name", "high")), meadow, _proto)
	if landforms:
		landforms.setup(self, _mp)
	if not G.has_sys("water"):
		_make_water()
	if not G.has_sys("sky"):
		_make_fallback_light()
	RenderingServer.frame_pre_draw.connect(_cast_pre_draw)
	_fly = G.params.has("fly")
	if G.params.has("flooded"):
		flooded = true
	if G.params.has("world-bench"):
		_bench = float(G.params["world-bench"])
		_bench_dt.resize(int(_bench * 240.0) + 16)
		_bench_work.resize(_bench_dt.size())
	if _fly or G.params.has("cam") or _bench > 0.0:
		_make_camera()
	if opening:
		await _progress(0.46, "landforms")
	for pid in _protos: # instance prototypes are small (81, ~25 MB in all): load them once, up front
		if not grove.takes(pid):
			_proto(pid)
	if landforms:
		landforms.hewn()
	var c := _camera()
	var at: Vector3 = c.global_position if c else anchor("home")
	if at == Vector3.INF:
		at = Vector3.ZERO
	if opening:
		await _progress(0.52, "structures")
		await _open_world(at)
		await _progress(0.91, "player")
	ready_ok = true
	settle(at)
	print("[world] ready: %d static chunks, %d instance chunks, %d collider chunks, %d protos, %d materials; flooded %s" % [
		_chunks.size(), _inst.size(), _cols.size(), _protos.size(), _mat_rows.size(), flooded])


func _json(rel: String, fallback):
	var p := DIR + rel
	if not FileAccess.file_exists(p):
		return fallback
	var v = JSON.parse_string(FileAccess.get_file_as_string(p))
	return fallback if v == null else v


func _load_terrain(opening: bool) -> void:
	var t: Dictionary = _meta.get("terrain", {})
	_n = int(t.get("n", 0))
	_h = FileAccess.get_file_as_bytes(DIR + str(t.get("file", "terrain/height_f32.bin"))).to_float32_array()
	if _h.size() != _n * _n:
		push_error("[world] terrain heights: %d samples, want %d" % [_h.size(), _n * _n])
		_n = 0
	var fl: Dictionary = _json("flooded/flooded.json", {})
	var hp: Dictionary = fl.get("heightPatch", {})
	if not hp.is_empty():
		_patch = FileAccess.get_file_as_bytes(DIR + str(hp.file)).to_float32_array()
		_pi0 = int(hp.i0)
		_pj0 = int(hp.j0)
		_pnx = int(hp.nx)
		_pnz = int(hp.nz)
		var cr: Array = fl.get("chunkRange", [0, 0, -1, -1])
		_fl_range = Rect2i(int(cr[0]), int(cr[1]), int(cr[2]) - int(cr[0]) + 1, int(cr[3]) - int(cr[1]) + 1)
		for row in fl.get("chunks", []):
			_fl_chunks[row.key] = row
		for row in fl.get("instances", []):
			_fl_inst[row.key] = row
		for row in fl.get("colliders", []):
			_fl_cols[row.key] = row
		for row in fl.get("parts", []):
			if not _fl_parts.has(row.key):
				_fl_parts[row.key] = []
			_fl_parts[row.key].append(row)
	# round 20's landforms (docs/systems/map-design.md): the height patch goes on before anything reads the heights
	if _n > 0 and not G.params.has("no-map"):
		var mp = preload("res://systems/world/map_patch.gd").new()
		if mp.load_data():
			_mp = mp
			_cut = not mp.cuts.is_empty()
			_mp.apply_heights(_h, _n, [_patch, _pi0, _pj0, _pnx, _pnz])
			districts.grade(_mp, _h, _n)
			districts.setup(self)
		woods.load_data()
	if opening:
		await _progress(0.18, "structures")
	_terrain_mat = ShaderMaterial.new()
	_terrain_mat.shader = load("res://systems/world/terrain_basic.gdshader")
	_terrain_mat.set_shader_parameter("half_extent", HALF)
	var d: Dictionary = t.get("data", {})
	if not d.is_empty() and FileAccess.file_exists(DIR + str(d.file)):
		var dn := int(d.n)
		var db := FileAccess.get_file_as_bytes(DIR + str(d.file))
		if _mp:
			_mp.apply_data(db, dn, _h, _n)
			districts.pave(db, dn)
		var ground := preload("res://systems/world/yard_ground.gd").new()
		ground.stamp(db, dn, G.data("landmarks", {}).get("LANDMARKS", []))
		field_stones.survey(db, dn)
		var img := Image.create_from_data(dn, dn, false, Image.FORMAT_RGBAH, db)
		understory.index_map(img, false)
		_data_tex = ImageTexture.create_from_image(img)
		_terrain_mat.set_shader_parameter("data_tex", _data_tex)
		img.convert(Image.FORMAT_RF)
		for _k in 3:
			img.shrink_x2()
		img.resize(dn / 4, dn / 4, Image.INTERPOLATE_CUBIC)
		img.bump_map_to_normal_map(1.0 / (4.0 * STEP))
		_wall_tex = ImageTexture.create_from_image(img)
	var nz: Dictionary = t.get("noise", {})
	if not nz.is_empty() and FileAccess.file_exists(DIR + str(nz.file)):
		var img := Image.create_from_data(int(nz.n), int(nz.n), false, Image.FORMAT_RGBA8, FileAccess.get_file_as_bytes(DIR + str(nz.file)))
		img.generate_mipmaps()
		_ground_noise = ImageTexture.create_from_image(img)
		_terrain_mat.set_shader_parameter("noise_tex", _ground_noise)
	var wd: Dictionary = t.get("woodland", {})
	if not wd.is_empty() and FileAccess.file_exists(DIR + str(wd.file)):
		var img := Woods.floor_image() if woods.ok else null
		if img == null:
			img = Image.create_from_data(int(wd.n), int(wd.n), false, Image.FORMAT_R8, FileAccess.get_file_as_bytes(DIR + str(wd.file)))
		_terrain_mat.set_shader_parameter("wood_tex", ImageTexture.create_from_image(img))
		if img.get_width() != int(wd.n):
			img.resize(int(wd.n), int(wd.n), Image.INTERPOLATE_BILINEAR)
		understory.index_map(img, true)
		_terrain_mat.set_shader_parameter("has_wood", true)
	var mt: Dictionary = _json("anchors.json", {}).get("mountain", {})
	if not mt.is_empty():
		_terrain_mat.set_shader_parameter("mountain", Vector4(float(mt.x), float(mt.z), float(mt.rx), float(mt.rz)))


## The second export numbers parts again (e.g. the same front wall
## and mill get a different id). Retain the original address for a
## matching structure, check the full placement, bounds and triangle
## count, and leave genuinely moved or missing parts to the new bake.
static func _matching_parts(original: Array, wet: Array) -> bool:
	if original.size() != wet.size():
		return false
	for i in original.size():
		var a: Dictionary = original[i].duplicate()
		var b: Dictionary = wet[i].duplicate()
		if a.cat != "shell" and not str(a.place).contains("mill"):
			return false
		for field in ["id","file"]:
			a.erase(field)
			b.erase(field)
		if a != b:
			return false
	return true


func _lake_variants() -> void:
	# Baked chunks include content hashes. Reusing an identical block
	# also keeps its window relief, orchard and indexed harvest points.
	for key in _fl_chunks.keys():
		if _chunks.has(key) and _fl_chunks[key] == _chunks[key] and _chunks[key].has("hash"):
			_fl_chunks.erase(key)
	for key in _fl_inst.keys():
		if _inst.has(key) and _fl_inst[key] == _inst[key] and _inst[key].has("hash"):
			_fl_inst.erase(key)
	for tj in range(_fl_range.position.y, _fl_range.end.y):
		for ti in range(_fl_range.position.x, _fl_range.end.x):
			var key := "%d_%d" % [ti, tj]
			if not _matching_parts(_parts.get(key, []), _fl_parts.get(key, [])):
				_replacement_parts[key] = true


func _load_tables() -> void:
	for row in _json("chunks.json", {}).get("chunks", []):
		_chunks[row.key] = row
	for row in _json("instances.json", {}).get("chunks", []):
		_inst[row.key] = row
	var ci: Dictionary = _json("colliders.json", {})
	for row in ci.get("chunks", []):
		_cols[row.key] = row
		_col_key[Vector2i(int(row.i), int(row.j))] = str(row.key)
	bake_fixes.tags = ci.get("tags", [])
	_flora_tag = bake_fixes.tags.find("flora")
	for row in _json("parts.json", {}).get("parts", []):
		if not _parts.has(row.key):
			_parts[row.key] = []
		_parts[row.key].append(row)
	_lake_variants()
	for row in _json("protos.json", {}).get("protos", []):
		_protos[row.id] = row
	if woods.ok:
		woods.enlist(_protos, [_inst, _fl_inst])
	_load_fixes()
	var m: Dictionary = _json("materials.json", {})
	_mat_rows = m.get("materials", [])
	_tex_rows = m.get("textures", [])
	var an: Dictionary = _json("anchors.json", {})
	_anchors = an.get("anchors", {})
	for k in _anchor_fix:
		var a: Dictionary = (_anchors.get(k, {}) as Dictionary).duplicate()
		a.merge(_anchor_fix[k], true)
		_anchors[k] = a
	_build_guard(an)
	_water = _json("water.json", {})
	_pools = _water.get("pools", [])


# =================================================================================================================
# public API
# =================================================================================================================

## Ground height at (x, z): bilinear on the baked 2 m grid (the web's heightAt; 95% of points within 2.4 cm).
func height_at(x: float, z: float) -> float:
	if _n == 0:
		return 0.0
	var u := clampf((x + HALF) / STEP, 0.0, _n - 1.001)
	var v := clampf((z + HALF) / STEP, 0.0, _n - 1.001)
	var i := int(u)
	var j := int(v)
	var fu := u - i
	var fv := v - j
	var h := lerpf(lerpf(_hs(i, j), _hs(i + 1, j), fu), lerpf(_hs(i, j + 1), _hs(i + 1, j + 1), fu), fv)
	return maxf(h, _mp.deck_at(x, z)) if _cut else h


## The lowest and highest ground in a rect (m, world), the trial lake dry or full: how tall a box has to be for what grows
## there. From blocks of SPAN grid steps, each looked through once.
func ground_span(rect: Rect2) -> Vector2:
	var m := (_n + SPAN - 1) / SPAN
	if _spans.size() != m * m:
		_spans.resize(m * m)
		_spans.fill(Vector2(1.0, -1.0))
	var a := Vector2i(((rect.position + Vector2(HALF, HALF)) / (STEP * SPAN)).floor()).clampi(0, m - 1)
	var b := Vector2i(((rect.end + Vector2(HALF, HALF)) / (STEP * SPAN)).floor()).clampi(0, m - 1)
	var out := Vector2(INF, -INF)
	for bz in range(a.y, b.y + 1):
		for bx in range(a.x, b.x + 1):
			var s := _spans[bz * m + bx]
			if s.x > s.y:
				s = _block_span(bx * SPAN, bz * SPAN)
				_spans[bz * m + bx] = s
			out = Vector2(minf(out.x, s.x), maxf(out.y, s.y))
	return out


func _block_span(i0: int, j0: int) -> Vector2:
	var out := Vector2(INF, -INF)
	for j in range(j0, mini(j0 + SPAN, _n - 1) + 1):
		for i in range(i0, mini(i0 + SPAN, _n - 1) + 1):
			var h := _h[j * _n + i]
			out = Vector2(minf(out.x, h), maxf(out.y, h))
			if i >= _pi0 and j >= _pj0 and i < _pi0 + _pnx and j < _pj0 + _pnz:
				h = _patch[(j - _pj0) * _pnx + (i - _pi0)]
				out = Vector2(minf(out.x, h), maxf(out.y, h))
	return out


## Higher of the walker's bilinear sample and the fine terrain triangles.
## Use when setting a foundation. The high corner can otherwise poke
## through the paving at the diagonal even on a closely sampled road.
func terrain_top_at(x: float, z: float) -> float:
	if _n == 0:
		return 0.0
	var u := clampf((x + HALF) / STEP, 0.0, _n - 1.001)
	var v := clampf((z + HALF) / STEP, 0.0, _n - 1.001)
	var i := int(u)
	var j := int(v)
	u -= i
	v -= j
	var nw := _hs(i, j)
	var ne := _hs(i + 1, j)
	var sw := _hs(i, j + 1)
	var se := _hs(i + 1, j + 1)
	var bilinear := lerpf(lerpf(nw, ne, u), lerpf(sw, se, u), v)
	var diagonal := maxf(0.0, ne + sw - nw - se)
	return bilinear + minf(u * v, (1.0 - u) * (1.0 - v)) * diagonal


## What the bake has scattered that has no body of its own, so fit() does not see it.
const LOOSE := ["flora_drywall", "flora_fence", "flora_hedge", "flora_haybale", "flora_wheat", "flora_hawthorn", "flora_gorse",
	"flora_bush1", "flora_bush3", "flora_bushBerry", "flora_logMoss", "flora_log1", "flora_fallen1", "flora_stump",
	"flora_boulder3", "flora_boulder4", "flora_boulder5"]

## The ground that field walls, fences, hedges, bales, standing crops, bushes and logs take up within r metres of (x, z): for
## each its place, its two axes and its box in them, for off(). Read from the chunk files: for putting a place up, not per frame.
func loose(x: float, z: float, r: float) -> Array:
	var out := []
	for j in range(floori((z - r + HALF) / CHUNK), floori((z + r + HALF) / CHUNK) + 1):
		for i in range(floori((x - r + HALF) / CHUNK), floori((x + r + HALF) / CHUNK) + 1):
			var key := "%d_%d" % [i, j]
			for row in pieces(key, LOOSE, _use_flooded(key)):
				var box: Dictionary = row[1]
				var buf: PackedFloat32Array = row[2]
				for o in range(0, buf.size(), int(row[3])):
					var at := Vector2(buf[o + 3], buf[o + 11])
					if absf(at.x - x) < r and absf(at.y - z) < r:
						var u := Vector2(buf[o], buf[o + 8])
						var v := Vector2(buf[o + 2], buf[o + 10])
						out.append([at, u.normalized(), v.normalized(), Vector2(box.min[0], box.max[0]) * u.length(), Vector2(box.min[2], box.max[2]) * v.length()])
	return out


## The scattered pieces of some kinds in a chunk as they stand on this ground: [[kind, its box, floats, floats a row]].
## Read from the chunk file, on any thread. fl: the country with the lake in flood.
func pieces(key: String, kinds: Array, fl: bool) -> Array:
	fl = fl and _fl_inst.has(key)
	var out := []
	var row: Dictionary = _fl_inst[key] if fl else _inst.get(key, {})
	var f: FileAccess = null
	for b in row.get("blocks", []):
		var box = _protos.get(b.proto, {}).get("box")
		if not b.proto in kinds or not box is Dictionary:
			continue
		if f == null:
			f = FileAccess.open(DIR + ("flooded/" if fl else "") + "instances/" + str(row.file), FileAccess.READ)
		if f == null:
			break
		var stride := int(b.stride)
		f.seek(int(b.offset))
		out.append([b.proto, box, fix_block(key, b.proto, f.get_buffer(int(b.count) * stride * 4).to_float32_array(), stride), stride])
	return out


## How far (x, z) is from the nearest of them; 0 on top of one.
static func off(things: Array, x: float, z: float) -> float:
	var best := INF
	for q in things:
		var d := Vector2(x, z) - (q[0] as Vector2)
		var u := d.dot(q[1])
		var v := d.dot(q[2])
		best = minf(best, Vector2(maxf(maxf(q[3].x - u, u - q[3].y), 0.0), maxf(maxf(q[4].x - v, v - q[4].y), 0.0)).length())
	return best


func ground_normal(x: float, z: float) -> Vector3:
	var e := 1.0
	return Vector3(height_at(x - e, z) - height_at(x + e, z), 2.0 * e, height_at(x, z - e) - height_at(x, z + e)).normalized()


## A named place of the web map (JOURNEY_ANCHORS and the world's anchors), on its topmost surface.
func anchor(anchor_name: String) -> Vector3:
	var a = _anchors.get(anchor_name)
	if a == null:
		return Vector3.INF
	return Vector3(float(a.x), float(a.y), float(a.z))


func anchor_names() -> Array:
	return _anchors.keys()


func water_level_at(x: float, z: float) -> float:
	var h := height_at(x, z)
	if h < SEA:
		return SEA
	for p in _pools:
		if Vector2(x - float(p.x), z - float(p.z)).length() < float(p.r) and h < float(p.level) + 0.5:
			return float(p.level)
	return -INF


## Where the look's grass stays off or short (Look.grass_clear, zone format there):
##   floor: every room's shells (parts.json walls and roof, one transform per room) give its box, rounded out to
##       whole metres; for her home and Fran's house that is the web's own pair of 9 m boxes (grass.js homeEdge /
##       cabinEdge)
##   pool: the water system's bodies (the bake's rock pools, crater ponds), else water.json's pools; y = water level
##   settle: the web's settlements (GRASS_SETTLE): bare plazas, yards, wider paths, trimmed rims
##   city: the city's box · crown: the crown country's ring · flowersea: lower turf (0.62) under the flower sea
##   farm: the plots round the hometown (web trFarm: hometown r + 6 to 170 m)
func grass_clear_zones() -> Array:
	if _floors.is_empty():
		_floors = _room_floors() + _web_clearings() + _fix_zones
	var out: Array = _floors.duplicate()
	out.append_array(_camps.values())
	var water = G.sys("water")
	if water and "bodies" in water:
		for b: Dictionary in water.bodies:
			var w := float(b.w) * 0.5
			if bool(b.get("round", false)):
				out.append({"kind": "pool", "x": float(b.x), "z": float(b.z), "r": w, "y": float(b.y)})
			else:
				out.append({"kind": "pool", "x": float(b.x), "z": float(b.z), "hx": w, "hz": float(b.d) * 0.5, "y": float(b.y)})
	else:
		for p in _pools:
			out.append({"kind": "pool", "x": float(p.x), "z": float(p.z), "r": float(p.r), "y": float(p.level)})
	return out


## Room shells grouped by their transform; a group counts as a room when its box is at least ROOM_MIN m across.
func _room_floors() -> Array:
	var boxes := {}
	for src: Dictionary in [_parts, _fl_parts]:
		for key in src:
			for row: Dictionary in src[key]:
				if str(row.get("cat", "")) != "shell" or not (row.get("box") is Array) or not (row.get("transform") is Array):
					continue
				var t: Array = row.transform
				var id := "%.2f,%.2f" % [float(t[9]), float(t[11])]
				var b := Rect2(Vector2(float(row.box[0][0]), float(row.box[0][2])), Vector2.ZERO)
				b = b.expand(Vector2(float(row.box[1][0]), float(row.box[1][2])))
				boxes[id] = boxes[id].merge(b) if boxes.has(id) else b
	var out: Array = []
	for id in boxes:
		var b: Rect2 = boxes[id]
		if b.size.x < ROOM_MIN or b.size.y < ROOM_MIN:
			continue   # a lone shell piece (a post, a door frame), not a room
		var c := b.get_center()
		out.append({"kind": "floor", "x": c.x, "z": c.y, "hx": ceilf(b.size.x * 0.5), "hz": ceilf(b.size.y * 0.5)})
	return out


## The web's fixed clearings (grass.js gGround) at the bake's places.
func _web_clearings() -> Array:
	var poi: Dictionary = _json("anchors.json", {}).get("poi", {})
	var out: Array = []
	for s: Array in GRASS_SETTLE:
		var p = poi.get(s[0])
		if p is Dictionary:
			out.append({"kind": "settle", "x": float(p.x), "z": float(p.z), "r": float(p.r), "w": float(s[1])})
	out.append({"kind": "city", "x": GRASS_CITY_BOX[0], "z": GRASS_CITY_BOX[1], "hx": GRASS_CITY_BOX[2],
		"hz": GRASS_CITY_BOX[3], "band": [-0.2, 1.2]})
	var c = poi.get("crown")
	if c is Dictionary:
		out.append({"kind": "crown", "x": float(c.x), "z": float(c.z), "r": GRASS_CROWN_R, "band": [-1.5, 1.5]})
	var f = poi.get("flowersea")
	if f is Dictionary:
		out.append({"kind": "flowersea", "x": float(f.x), "z": float(f.z), "r": float(f.r), "band": [-12.0, 6.0], "inside": 0.62})
	var h = poi.get("hometown")
	if h is Dictionary:
		out.append({"kind": "farm", "x": float(h.x), "z": float(h.z), "r0": float(h.r) + 6.0, "r1": 170.0})
	return out


## data/world_fixes.json: the client's small corrections to the baked world, found by tools/audit/clip_audit.gd (docs/
## systems/world.md "Clipping fixes"). instances: {key: [{proto, at: [x, z], drop: true | offset: [dx, dy, dz], why}]}
## (0.02 m for trunks and their collision centres, 0.15 m for other props);
## grass_clear: [{x, z, hx, hz | r, why}] paved ground where the grass stays off (grass_clear_zones kind "paved").
func _load_fixes() -> void:
	var f = G.data("world_fixes", {})
	if not (f is Dictionary):
		return
	var inst = f.get("instances", {})
	if inst is Dictionary:
		for k in inst:
			if inst[k] is Array:
				for row in inst[k]:
					if _is_tree(str(row.proto)):
						trunks.add(str(k), row)
						continue
					_fix.get_or_add(str(k), []).append(row)
					if _protos.get(str(row.proto), {}).get("def", {}).get("kind", "") == "rock":
						stones.add(str(k), row)
	bake_fixes.details = G.quality.get("name") != "low"
	bake_fixes.setup(f)
	var fit = f.get("fit", {})
	if fit is Dictionary:
		for k in fit:
			if str(k) != "note":
				_fit[str(k)] = str(fit[k])
	var anc = f.get("anchors", {})
	if anc is Dictionary:
		for k in anc:
			if anc[k] is Dictionary:
				var a: Dictionary = (anc[k] as Dictionary).duplicate()
				a.erase("why")
				_anchor_fix[str(k)] = a
	for z in f.get("grass_clear", []):
		if z is Dictionary and z.has("x") and z.has("z"):
			var zn: Dictionary = z.duplicate()
			zn.erase("why")
			zn["kind"] = "paved"
			_fix_zones.append(zn)


func _is_tree(pid: String) -> bool:
	return _protos.get(pid, {}).get("def", {}).get("kind", "") == "tree"


## Shared by the renderer, craft index, distant silhouettes and clipping audit.
## ids is empty for identity. Otherwise it maps each surviving tree back to
## its original save index, including detail parts and the orchard extension.
func fix_block(key: String, proto: String, buf: PackedFloat32Array, stride: int,
		ids := PackedInt32Array()) -> PackedFloat32Array:
	var patch: bool = _mp != null and _mp.touches(key)
	var garden := key == "18_10" and stride == 20 and trim.GARDEN.has(proto)
	var pid := proto.trim_suffix("_detail")
	var tree := _is_tree(pid)
	var planned := woods.ok and (tree or Woods.BUSH.has(pid))
	if Woods.FLOOR.has(pid):
		buf = woods.swept(buf, stride)
	if not (patch or garden or planned or trunks.has(key) or _fix.has(key) or _fit.has(proto)):
		return buf
	var count := buf.size() / stride
	if tree:
		ids.resize(count)
		for i in count:
			ids[i] = i
	var out := buf
	if planned:
		out = woods.thin(pid, out, stride, ids)
	if patch:
		out = _mp.ground_block(out, stride, self, proto.begins_with("flora_"), ids)
	if tree and trunks.has(key):
		trunks.place(self, key, pid, out, stride, ids)
	if garden:
		trim.orchard(proto, out, height_at)
		if tree:
			for i in trim.GARDEN[proto].size():
				ids.append(count + i)
	if planned and stride == 20 and woods.has(key, proto):
		woods.grow(self, key, proto, out, ids)
	if tree:
		if ids.size() == count and (count == 0 or ids[-1] == count - 1):
			ids.clear()   # nothing went, nothing came: a row is its own index
		return out
	if _fit.has(proto):
		out = _fit_block(proto, out, stride)
	for f: Dictionary in _fix.get(key, []):
		if str(f.get("proto", "")) != proto or not (f.get("at") is Array):
			continue
		var at: Array = f.at
		for i in out.size() / stride:
			var o := i * stride
			if absf(out[o + 3] - float(at[0])) > 0.15 or absf(out[o + 11] - float(at[1])) > 0.15:
				continue
			if f.get("offset") is Array:
				var d := trunks.displacement(self, f)
				out[o + 3] += d.x
				out[o + 7] += d.y
				out[o + 11] += d.z
			else:
				var cut := out.slice(0, o)
				cut.append_array(out.slice(o + stride))
				out = cut
			break
	return out


func on_slope(at: Transform3D, ai: int, half: float) -> Transform3D:
	var b := at.basis
	var org := at.origin
	var a: Vector3 = b.x if ai == 0 else b.z
	var flat := Vector2(a.x, a.z)
	if flat.length() < 1e-4:
		return at
	var dir := Vector3(a.x, 0.0, a.z).normalized()
	var l := half * a.length()
	var h0 := height_at(org.x - dir.x * l, org.z - dir.z * l)
	var h1 := height_at(org.x + dir.x * l, org.z + dir.z * l)
	var hc := height_at(org.x, org.z)
	var pitch := clampf(atan2(h1 - h0, 2.0 * l), -0.6, 0.6)
	b = Basis(dir.cross(Vector3.UP).normalized(), pitch - atan2(a.y, flat.length())) * b
	org.y = maxf((h0 + h1) * 0.5, hc - 0.12) + (org.y - hc)
	return Transform3D(b, org)


## A short round log on a bank also rolls across the slope. Pitch alone
## can leave the downhill side hanging even when both ends touch. Sample
## the local tangent and check the footprint after the rotation.
func _bank_log(xf: Transform3D, half_x: float, half_z: float) -> Transform3D:
	var p := xf.origin
	var r := 0.65
	var dx := height_at(p.x - r, p.z) - height_at(p.x + r, p.z)
	var dz := height_at(p.x, p.z - r) - height_at(p.x, p.z + r)
	var normal := Vector3(dx, 2.0 * r, dz).normalized()
	xf.basis = Basis(Quaternion(xf.basis.y.normalized(), normal)) * xf.basis
	var ground := height_at(p.x, p.z)
	var gap := p.y - ground
	for i in [-half_x, half_x]:
		for j in [-half_z, half_z]:
			var q: Vector3 = xf * Vector3(i, 0, j)
			gap = maxf(gap, q.y - height_at(q.x, q.z))
	# Keep the middle of the trunk visible on convex ground.
	xf.origin.y = maxf(ground - 0.19, p.y - maxf(gap - 0.13, 0.0))
	return xf


## "fit": the web lays logs level wherever they fall, so on a hillside one end hangs in the air and the other runs into
## the slope. Each is pitched along its long axis to the ground under its two ends (at most 0.6 rad) and set down on
## them, keeping the bake's set-down under the middle.
func _fit_block(proto: String, buf: PackedFloat32Array, stride: int) -> PackedFloat32Array:
	var box = _protos.get(proto, {}).get("box", {})
	if not (box is Dictionary) or not box.has("min"):
		return buf
	var ai := 0 if _fit[proto] == "x" else 2
	var half := maxf(absf(float(box.min[ai])), absf(float(box.max[ai]))) * 0.8
	for i in buf.size() / stride:
		var o := i * stride
		var b := Basis(Vector3(buf[o], buf[o + 4], buf[o + 8]), Vector3(buf[o + 1], buf[o + 5], buf[o + 9]),
			Vector3(buf[o + 2], buf[o + 6], buf[o + 10]))
		var org := Vector3(buf[o + 3], buf[o + 7], buf[o + 11])
		var aligned: Transform3D
		if proto in ["flora_logMoss", "flora_log1"]:
			aligned = _bank_log(Transform3D(b, org), float(box.max[0]) * 0.85, float(box.max[2]) * 0.85)
		else:
			aligned = on_slope(Transform3D(b, org), ai, half)
		b = aligned.basis
		org = aligned.origin
		buf[o] = b.x.x
		buf[o + 1] = b.y.x
		buf[o + 2] = b.z.x
		buf[o + 3] = org.x
		buf[o + 4] = b.x.y
		buf[o + 5] = b.y.y
		buf[o + 6] = b.z.y
		buf[o + 7] = org.y
		buf[o + 8] = b.x.z
		buf[o + 9] = b.y.z
		buf[o + 10] = b.z.z
		buf[o + 11] = org.z
	return buf


## Identical population for Jolt and the scene audit. An unrelated flower or
## a tree within the old 2-radius search circle cannot remove a neighbour.
func placed_cylinders(key: String, raw: Array) -> Array:
	var patch: bool = _mp != null and _mp.touches(key)
	var garden := key == "18_10"
	if not (patch or garden or woods.ok or trunks.has(key) or stones.has(key)):
		return raw
	var out := field_stones.solids(self, key, _flora_tag)
	for c in raw:
		if _flora_tag >= 0 and c.size() > 5 and int(c[5]) == _flora_tag:
			if woods.ok and (c.size() < 7 or int(c[6]) == 0) and woods.goes(c[0], c[3]):
				continue
			if patch:
				c = _mp.ground_cyl(c, self)
			if not c.is_empty() and trunks.has(key) and (c.size() < 7 or int(c[6]) == 0):
				c = trunks.collider(self, key, c)
			elif not c.is_empty() and stones.has(key):
				c = stones.collider(self, key, c)
			if c.is_empty():
				continue
		out.append(c)
	if garden:
		for pid in trim.GARDEN:
			if not _is_tree(pid):
				continue
			var pr: Dictionary = _protos[pid]
			for p in trim.GARDEN[pid]:
				var y := height_at(p[0], p[1]) - 0.11
				out.append([p[0], y - 1.0, y + pr.height * p[2], p[1], pr.def.trunkR * p[2], _flora_tag, 0])
	if woods.ok:
		woods.cylinders(self, key, out)
	return out


## A place that comes and goes (the pedlar's wagon) keeps the grass down: a zone as in grass_clear_zones(), null lifts it.
func set_grass_zone(id: String, zone) -> void:
	if zone == null:
		_camps.erase(id)
	else:
		_camps[id] = zone
	_grass_clear_refresh()


## Ground that somebody keeps bare: a fire in the meadow finds nothing there either (nor, where the zone has a "stop",
## in the short grass round it, up to that radius).
func bare_at(x: float, z: float) -> bool:
	for id in _camps:
		var c: Dictionary = _camps[id]
		if c.get("kind") == "paved" and (x - float(c.x)) ** 2 + (z - float(c.z)) ** 2 < float(c.get("stop", c.r)) ** 2:
			return true
	return false


func _grass_clear_refresh(_payload = null) -> void:
	if _grass and is_instance_valid(_grass) and _look_cls and _look_cls.has_method("grass_clear"):
		_look_cls.grass_clear(_grass, grass_clear_zones())


func chunk_key(x: float, z: float) -> String:
	return "%d_%d" % [_ci(x), _ci(z)]


func is_loaded(kind: String, key: String) -> bool:
	match kind:
		"static": return _static.get(key) is Node3D
		"instances": return _instances.has(key)
		"colliders": return _bodies.has(key) and _raising.get("key") != key
		"parts": return _part_nodes.get(key) is Node3D
	return false


## The physics ground at (x, z) is in: the terrain tile's heightfield body and the chunk's colliders (boxes, slabs,
## trunks); terrain_only: the heightfield alone. The player's loading guard waits on it. True off the baked square and
## without a bake (nothing will come).
func ground_ready(x: float, z: float, terrain_only := false) -> bool:
	if not ready_ok or absf(x) >= HALF or absf(z) >= HALF:
		return true
	var k := Vector2i(_ci(x), _ci(z))
	var t = _tiles.get(k)
	if not (t is Dictionary) or not (t.body as RID).is_valid():
		return false
	var ck = _col_key.get(k)
	return terrain_only or ck == null or is_loaded("colliders", ck)


var _fit_shape := CapsuleShape3D.new()
var _fit_query := PhysicsShapeQueryParameters3D.new()

## Is there room for a body at `pos` (its feet)? True when an upright capsule of this radius and height touches nothing
## solid there: houses, trunks, rocks, furniture, the land. The capsule is a little slimmer and starts a little higher than
## the body, so a step, a slope up to 40° or the wall at a shoulder does not count. Ask only where the solids are in
## (ground_ready): beyond their radius every place looks free.
func fit(pos: Vector3, radius := 0.4, height := 1.6) -> bool:
	var r := radius * 0.85
	var foot := radius * 0.275
	_fit_shape.radius = r
	_fit_shape.height = maxf(height - foot, r * 2.0)
	_fit_query.shape = _fit_shape
	_fit_query.collision_mask = 1
	_fit_query.transform.origin = pos + Vector3.UP * (foot + _fit_shape.height * 0.5)
	return PhysicsServer3D.space_get_direct_state(_space).intersect_shape(_fit_query, 1).is_empty()


func set_flooded(on: bool) -> void:
	if on == flooded:
		return
	lake_front(Vector2.ZERO, -1.0)
	flooded = on
	_version += 1
	# Keep unrelated threaded requests alive. Otherwise a building
	# outside the valley can be left marked "loading" indefinitely.
	for request: Array in _pending.values():
		var table := _fl_chunks if request[0] == "static" else _replacement_parts
		if not table.has(request[1]):
			request[2] = _version
	for tj in range(_fl_range.position.y, _fl_range.end.y):
		for ti in range(_fl_range.position.x, _fl_range.end.x):
			var key := "%d_%d" % [ti, tj]
			if _fl_chunks.has(key):
				_drop_static(key)
			if _fl_inst.has(key):
				skyline.drop(key)
				# Continue to display this cell until the replacement
				# actually arrives. A distant reload can also undo it.
				if _instances.has(key):
					if _changing_groves.erase(key):
						_queue_inst.erase(key)
					else:
						_changing_groves[key] = true
						_queue_inst.append(key)
			_drop_body(key)
			if _replacement_parts.has(key):
				_drop_parts(key)
	# Only twelve of the 400 tiles touch this patch. A global generation
	# check queued the entire world ahead of the actual impact. Include a
	# normal's reach on the coarsest grid and both shared boundary samples.
	var changed := Rect2i(_pi0, _pj0, _pnx, _pnz).grow(1 << (LODS - 1))
	for k: Vector2i in _tiles:
		var t: Dictionary = _tiles[k]
		if changed.intersects(Rect2i(k * TILE_Q, Vector2i.ONE * (TILE_Q + 1))):
			t["lake"] = _version
			t.lod = -1
			if t.body.is_valid():
				_free_body(t.body)
				t.body = RID()
	_scan_at = Vector3(INF, INF, INF)
	_grass_flood()


## Visual front of the one-shot impact, in metres from the strike.
## The save and physics already use the final flooded heights. A skip
## clears the front even when uploads haven't reached the screen yet.
func lake_front(origin: Vector2, radius: float) -> void:
	if skin:
		skin.put("lake_front", Vector3(origin.x, origin.y, radius))


## The look's grass stands on the flooded heights while the lake is flooded (its rings read the dry field otherwise).
func _grass_flood() -> void:
	if _grass and is_instance_valid(_grass) and _look_cls and _look_cls.has_method("grass_flood"):
		var on := flooded and not _patch.is_empty()
		_look_cls.grass_flood(_grass, _patch if on else PackedFloat32Array(), _pnx, _pnz,
			Vector2(-HALF + _pi0 * STEP, -HALF + _pj0 * STEP))


## Load everything the position needs, synchronously (after a teleport, before a capture). The next frames scan from the
## camera again: the position's colliders stay pinned PIN_MS (the rest streams around the camera as ever).
func settle(pos: Vector3) -> void:
	if not ready_ok:
		return
	_pin = pos
	_pin_until = Time.get_ticks_msec() + PIN_MS
	# This call explicitly promises synchronous streaming. Avoid immediately
	# joining newly requested threaded resources from inside the load callback.
	var was_sync := _sync_loads
	_sync_loads = true
	_scan(pos)
	_sync_loads = was_sync
	# terrain tiles on this thread
	for k in _tiles:
		var t: Dictionary = _tiles[k]
		if t.task >= 0:
			WorkerThreadPool.wait_for_task_completion(t.task)
			t.task = -1
	_mutex.lock()
	_ready_tiles.append_array(_done_tiles)
	_done_tiles.clear()
	_mutex.unlock()
	while not _ready_tiles.is_empty():
		_attach_tile(_ready_tiles.pop_back())
	for k in _tiles:
		var t: Dictionary = _tiles[k]
		if t.want >= 0 and t.lod != t.want:
			_attach_tile(_build_tile(k.x, k.y, t.want, _version))
	for path in _pending.keys():
		var res = ResourceLoader.load_threaded_get(path)
		_on_loaded(path, res)
	plots.join()
	_receive_plots()
	while not _hanging.is_empty():
		_hang(_hanging.pop_back())
	while not _queue_inst.is_empty():
		_load_instances(_queue_inst.pop_back())
	while not skyline.queue.is_empty():
		var sk: String = skyline.queue.pop_back()
		skyline.hang(self, sk, plots.read(plots.FAR, sk, _wet_plot(sk)).far)
	while not _queue_col.is_empty():
		_load_colliders(_queue_col.pop_back())
	for ck in _col_tasks.keys():
		WorkerThreadPool.wait_for_task_completion(_col_tasks[ck])
	_col_tasks.clear()
	_mutex.lock()
	var dcs := _done_cols.duplicate()
	_done_cols.clear()
	_mutex.unlock()
	for dc in dcs:
		if int(dc[1]) == _version:
			_build_colliders(dc[0], dc[2])
	_raise()
	while not _queue_tbody.is_empty():
		var tk: Vector2i = _queue_tbody.pop_back()
		if not _tiles[tk].body.is_valid():
			_tiles[tk].body = _tile_body(tk.x, tk.y)
	for path in _pending.keys():
		_on_loaded(path, ResourceLoader.load_threaded_get(path))
	_outfit_all()
	if landforms:
		landforms.settle()
	botany.prepare(true)
	trim.prepare(true, pos)


## settle(pos), but only when the place is not here yet: its ground is out, or it lies so far from where the world was last
## looked round that its houses and trees are out too.
func reach(pos: Vector3) -> void:
	var off := Vector2(pos.x - _scan_at.x, pos.z - _scan_at.z).length()
	if not ground_ready(pos.x, pos.z) or not off < float(R["parts"]) * 0.5:
		settle(pos)


func stats() -> Dictionary:
	var s := _stats.duplicate()
	var st := 0
	for k in _static:
		if _static[k] is Node3D:
			st += 1
	s["static_loaded"] = st
	s["instance_chunks"] = _instances.size()
	s["collider_chunks"] = _bodies.size()
	s["parts_loaded"] = _part_nodes.size()
	var tl := 0
	var lods := [0, 0, 0, 0, 0]
	for k in _tiles:
		var t: Dictionary = _tiles[k]
		if t.node:
			tl += 1
			lods[t.lod] += 1
	s["tiles"] = tl
	s["tile_lods"] = lods
	s["pending"] = _pending.size() + _queue_inst.size() + _hanging.size() + plots.count() + _outfits.size() + skyline.queue.size() + _queue_col.size()
	s["deform_tiles"] = _dg_tiles.size()
	s["pending"] += trim.pending()
	return s


# =================================================================================================================
# deform hook: craters and heaps dug by magic. systems/elements/destruction.gd keeps the stamps and does the web
# maths (ground.js deform / slump) on a block of cells; the world stores the offsets, rebuilds the touched tiles and
# says so. Cell (i, j) is the height sample at x = -HALF + i * STEP, z = -HALF + j * STEP (the cells of height_at).
# =================================================================================================================

## Height offset dug (< 0) or heaped (> 0) by magic at (x, z); 0 on untouched ground.
func deform_offset_at(x: float, z: float) -> float:
	if _dg.is_empty():
		return 0.0
	var u := clampf((x + HALF) / STEP, 0.0, _n - 1.001)
	var v := clampf((z + HALF) / STEP, 0.0, _n - 1.001)
	var i := int(u)
	var j := int(v)
	var k := j * _n + i
	return lerpf(lerpf(_dg[k], _dg[k + 1], u - i), lerpf(_dg[k + _n], _dg[k + _n + 1], u - i), v - j)


## The ground at (x, z) as it was before magic reshaped it.
func base_height_at(x: float, z: float) -> float:
	if _n == 0:
		return 0.0
	var u := clampf((x + HALF) / STEP, 0.0, _n - 1.001)
	var v := clampf((z + HALF) / STEP, 0.0, _n - 1.001)
	var i := int(u)
	var j := int(v)
	return lerpf(lerpf(_hb(i, j), _hb(i + 1, j), u - i), lerpf(_hb(i, j + 1), _hb(i + 1, j + 1), u - i), v - j)


func deform_cells() -> int:
	return _n


## A copy of the offsets of the cell block [i0, i0 + w) × [j0, j0 + h) (row-major, zeros where nothing was dug).
func deform_read(i0: int, j0: int, w: int, h: int) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(w * h)
	if _dg.is_empty():
		return out
	for b in h:
		var j := clampi(j0 + b, 0, _n - 1)
		for a in w:
			out[b * w + a] = _dg[j * _n + clampi(i0 + a, 0, _n - 1)]
	return out


## The heights before magic of the same block.
func base_read(i0: int, j0: int, w: int, h: int) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(w * h)
	for b in h:
		for a in w:
			out[b * w + a] = _hb(i0 + a, j0 + b)
	return out


## Write a block of offsets back (deform_read, changed). The touched tiles get their heightfield collider patched now
## (she never falls through a fresh crater) and their mesh rebuilt on a worker (deform_flush() waits for it). Emits
## terrain:deformed: `ev` (x, z, r, amount, kind …) plus the block's rectangle x0 x1 z0 z1 in metres. Returns that.
func deform_write(i0: int, j0: int, w: int, h: int, block: PackedFloat32Array, ev: Dictionary = {}) -> Dictionary:
	if _n == 0 or block.size() < w * h:
		return {}
	var c := Rect2i(i0, j0, w, h).intersection(Rect2i(0, 0, _n, _n))
	if c.size.x <= 0 or c.size.y <= 0:
		return {}
	if _dg.is_empty(): # built aside, then swapped in: a tile build on a worker sees no grid or the whole zeroed one
		var fresh := PackedFloat32Array()
		fresh.resize(_n * _n)
		fresh.fill(0.0)
		_mutex.lock()
		_dg = fresh
		_mutex.unlock()
	# a tile build running on a worker may read these cells half written: its result is dropped (tile "dv" serial)
	for j in range(c.position.y, c.end.y):
		var b := (j - j0) * w - i0
		var row := j * _n
		for i in range(c.position.x, c.end.x):
			_dg[row + i] = block[b + i]
	if _dg_batch > 0:
		_dg_rect = c if _dg_rect.size.x <= 0 else _dg_rect.merge(c)
		return {}
	_dg_refresh(c)
	var e := ev.duplicate()
	e.merge({"x0": -HALF + c.position.x * STEP, "x1": -HALF + (c.end.x - 1) * STEP,
		"z0": -HALF + c.position.y * STEP, "z1": -HALF + (c.end.y - 1) * STEP}, true)
	G.emit("terrain:deformed", e)
	return e


## Hold tile refreshes while many blocks are written (a replay of saved stamps); the close refreshes the union once
## and emits one terrain:deformed {kind: "restore"}.
func deform_batch(on: bool) -> void:
	_dg_batch = maxi(0, _dg_batch + (1 if on else -1))
	if on or _dg_batch > 0 or _dg_rect.size.x <= 0:
		return
	var c := _dg_rect
	_dg_rect = Rect2i()
	_dg_refresh(c)
	var x0 := -HALF + c.position.x * STEP
	var x1 := -HALF + (c.end.x - 1) * STEP
	var z0 := -HALF + c.position.y * STEP
	var z1 := -HALF + (c.end.y - 1) * STEP
	G.emit("terrain:deformed", {"kind": "restore", "x": (x0 + x1) * 0.5, "z": (z0 + z1) * 0.5,
		"r": Vector2(x1 - x0, z1 - z0).length() * 0.5, "amount": 0.0, "x0": x0, "x1": x1, "z0": z0, "z1": z1})


## Every crater and heap gone: the land as baked (tiles that carried deform rebuild; the grid stays allocated).
func deform_clear() -> void:
	if _dg.is_empty():
		return
	var tiles := _dg_tiles.keys()
	_dg.fill(0.0) # kept allocated: a build on a worker reads zeros, or old offsets in a tile rebuilt below
	for k in tiles:
		_dg_refresh(Rect2i(k.x * TILE_Q, k.y * TILE_Q, TILE_Q + 1, TILE_Q + 1))
	_dg_tiles.clear()
	G.emit("terrain:deformed", {"kind": "reset", "x": 0.0, "z": 0.0, "r": HALF * 1.5, "amount": 0.0,
		"x0": -HALF, "x1": HALF, "z0": -HALF, "z1": HALF})


## Finish the tile meshes deform is rebuilding, now (tests, captures).
func deform_flush() -> void:
	for n in 4:
		var waited := false
		for k in _tiles:
			var t: Dictionary = _tiles[k]
			if t.task >= 0:
				WorkerThreadPool.wait_for_task_completion(t.task)
				t.task = -1
				waited = true
		_mutex.lock()
		_ready_tiles.append_array(_done_tiles)
		_done_tiles.clear()
		_mutex.unlock()
		while not _ready_tiles.is_empty():
			_attach_tile(_ready_tiles.pop_front()) # a build older than the last write starts again
		if not waited:
			return


## The tiles holding cells c (± a normal's reach): heightfield patched now, mesh rebuilt on a worker (the tile's
## "dv" serial counts the writes: a build started before the last one is dropped when it comes back).
func _dg_refresh(c: Rect2i) -> void:
	var a := c.grow(2)
	for tj in range(clampi((a.position.y - 1) / TILE_Q, 0, NC - 1), clampi((a.end.y - 1) / TILE_Q, 0, NC - 1) + 1):
		for ti in range(clampi((a.position.x - 1) / TILE_Q, 0, NC - 1), clampi((a.end.x - 1) / TILE_Q, 0, NC - 1) + 1):
			var k := Vector2i(ti, tj)
			_dg_tiles[k] = true
			var t: Dictionary = _tiles.get(k, {})
			if t.is_empty():
				continue
			t["dv"] = int(t.get("dv", 0)) + 1
			if t.body.is_valid():
				_patch_body(t.body, k, a)
			var lod: int = t.want if t.want >= 0 else t.lod
			if lod >= 0 and t.task < 0: # (a build in flight comes back stale and starts again: _attach_tile)
				t.task = WorkerThreadPool.add_task(_build_tile_task.bind(ti, tj, lod, _version, t.dv))


func _patch_body(body: RID, k: Vector2i, a: Rect2i) -> void:
	var shape := PhysicsServer3D.body_get_shape(body, 0)
	var d: Dictionary = PhysicsServer3D.shape_get_data(shape)
	var hs: PackedFloat32Array = d.get("heights", PackedFloat32Array())
	var w := TILE_Q + 1
	if hs.size() != w * w:
		return
	var i0 := k.x * TILE_Q
	var j0 := k.y * TILE_Q
	var lo := float(d.get("min_height", INF))
	var hi := float(d.get("max_height", -INF))
	for j in range(maxi(a.position.y, j0), mini(a.end.y, j0 + w)):
		for i in range(maxi(a.position.x, i0), mini(a.end.x, i0 + w)):
			var h := _hs(i, j)
			hs[(j - j0) * w + (i - i0)] = h
			lo = minf(lo, h)
			hi = maxf(hi, h)
	PhysicsServer3D.shape_set_data(shape, {"width": w, "depth": w, "heights": hs, "min_height": lo, "max_height": hi})


# ---- story places magic must not reshape (web ground.js carveGuard / protectionAt, from anchors.json) ----------------

## The web JOURNEY_ANCHORS (data/journey-map.js); anchors.json also holds the world's other anchors.
const STORY_ANCHORS := ["home", "book", "homeDoor", "townWitch", "franDoor", "franLesson", "franTrial", "lakeCrossing",
	"farewell", "wilds", "gate", "roof", "repair", "innDoor", "innDesk", "innRoom", "shop", "practice"]
const GUARD_FADE := 10.0


func _build_guard(an: Dictionary) -> void:
	_guard.clear()
	_story.clear()
	var poi: Dictionary = an.get("poi", {})
	var anc: Dictionary = an.get("anchors", {})
	var city = poi.get("bellcrown") # web CITY.x, CITY.z - 90: the city and its fields
	if city is Dictionary:
		_guard.append([float(city.x), float(city.z), 265.0])
	for p in [["hometown", 12.0], ["trial", 8.0], ["farewell", 8.0]]:
		var o = poi.get(p[0])
		if o is Dictionary:
			_guard.append([float(o.x), float(o.z), float(o.r) + float(p[1])])
	var fd = anc.get("franDoor")
	if fd is Dictionary:
		_guard.append([float(fd.x), float(fd.z) - 6.0, 26.0]) # Fran's cottage and her practice ground
	for id in STORY_ANCHORS:
		var a = anc.get(id)
		if a is Dictionary:
			_guard.append([float(a.x), float(a.z), 14.0])
			_story.append(Vector2(float(a.x), float(a.z)))


static func _sstep(a: float, b: float, x: float) -> float:
	var t := clampf((x - a) / (b - a), 0.0, 1.0)
	return t * t * (3.0 - 2.0 * t)


## 0..1: how strongly (x, z) is warded (settlements, shrines, quest spots: 1 within 4 m of a story anchor and inside
## the two story houses, 0 about 10 m out). The city's paving lies inside its carve_guard disc.
func protection_at(x: float, z: float) -> float:
	if districts.cleared(x, z):
		return 1.0
	if (absf(x - 2220.0) < 13.0 and absf(z - 48.0) < 12.0) or (absf(x - 2055.0) < 13.0 and absf(z + 35.0) < 13.0):
		return 1.0 # web journeyIndoor(x, z, 3): her home, Fran's cottage
	var best := INF
	for p in _story:
		best = minf(best, (p.x - x) * (p.x - x) + (p.y - z) * (p.y - z))
	return _sstep(10.0, 4.0, sqrt(best))


## 0..1: how firmly (x, z) refuses to be carved, burnt bare or wrecked by magic (1 = untouchable).
func carve_guard(x: float, z: float) -> float:
	if districts.cleared(x, z):
		return 1.0
	var g := 0.0
	for s in _guard:
		var dx: float = x - s[0]
		var dz: float = z - s[1]
		var R: float = s[2] + GUARD_FADE
		if dx * dx + dz * dz >= R * R:
			continue
		g = maxf(g, _sstep(R, s[2], sqrt(dx * dx + dz * dz)))
		if g >= 1.0:
			return 1.0
	return 1.0 if g > 0.999 else maxf(g, protection_at(x, z))


## True when a guard disc reaches within R of (x, z) (web guardNear).
func guard_near(x: float, z: float, R: float) -> bool:
	for s in _guard:
		if Vector2(x - s[0], z - s[1]).length() < R + float(s[2]) + GUARD_FADE:
			return true
	return false


# =================================================================================================================
# per frame: scan when the camera moved, then a few loads per frame
# =================================================================================================================

func _process(dt: float) -> void:
	if not ready_ok:
		return
	if landforms and not landforms.ready_ok:
		landforms.poll()
	if _fly and camera:
		_fly_move(dt)
	var t0 := Time.get_ticks_usec()
	if _bench > 0.0 and camera:
		_bench_move(dt)
	var c := _camera()
	var p: Vector3 = c.global_position if c else _scan_at
	if not p.is_finite():
		return
	_scan_frames += 1
	var her := _player_feet()
	var moved := her.is_finite() != _her.is_finite() or (her.is_finite() and her.distance_squared_to(_her) > 64.0)
	if _pin_until > 0 and Time.get_ticks_msec() > _pin_until:
		_pin_until = 0   # the settle pin is over: scan without it
		moved = true
	if _scan_part == SCANS and (p.distance_squared_to(_scan_at) > 64.0 or moved or _scan_frames > 90):
		_scan_begin(p)
	if _scan_part < SCANS:   # one part a frame
		_scan_next()
		_cost_mark("scan", t0)
	_pump()
	botany.prepare()
	trim.prepare()
	var pl = G.sys("player")
	if G.mode == "play" and her.is_finite() and not get_tree().paused:
		meadow.advance(dt, her, pl.grounded and not pl.on_broom and not pl.holding, pl.vel.y)
	_hearth.update(pl.pos if pl else p, Time.get_ticks_msec() * 0.001)
	_contacts.update(p, pl, G.sys("cast"), _hearth.room, _hearth.ROOMS)
	var sk = G.sys("sky")
	if c:
		var view: Viewport = sk.view if sk and sk.get("view") else c.get_viewport()   # (the one that draws the world)
		skin.follow(p, c.fov, view.size.y * view.scaling_3d_scale)
	if sk and districts.active:
		districts.tick(sk)
	_lamps.update(p, maxf(float(sk.weather.night), float(sk.weather.eclipse) * 0.8) if sk else 0.0, dt, self)
	if _grass and (absf(p.x - _grass_at.x) > 0.5 or absf(p.z - _grass_at.z) > 0.5 or absf(p.y - _grass_at.y) > 1.0):
		_grass_at = p
		_look_cls.grass_follow(_grass, p, p.y - height_at(p.x, p.z), ground_span)
	if water_node and (absf(p.x - water_node.position.x) > 64.0 or absf(p.z - water_node.position.z) > 64.0):
		water_node.position = Vector3(snappedf(p.x, 64.0), SEA, snappedf(p.z, 64.0))
	if _bench > 0.0 and _bench_n < _bench_dt.size():
		_bench_dt[_bench_n] = dt * 1000.0
		_bench_work[_bench_n] = (Time.get_ticks_usec() - t0) / 1000.0
		_bench_n += 1
		if _bench_n == 10: # warm-up over (window, first shader compiles)
			for ck in _cost:
				_cost[ck] = 0.0


## Bench path: the home anchor to the city gate (4.4 km west) at broom height, BENCH_SPEED m/s.
const BENCH_SPEED := 90.0

func _bench_move(dt: float) -> void:
	_bench_t += dt
	var a := Vector3(2220, 0, 50)
	var b := Vector3(-2160, 0, -459)
	var f := clampf(_bench_t * BENCH_SPEED / a.distance_to(b), 0.0, 1.0)
	var p := a.lerp(b, f)
	var ahead := a.lerp(b, minf(f + 0.02, 1.0))
	p.y = maxf(height_at(p.x, p.z), SEA) + 45.0
	ahead.y = maxf(height_at(ahead.x, ahead.z), SEA) + 25.0
	camera.look_at_from_position(p, ahead)
	if _bench_t >= _bench or f >= 1.0:
		_bench = 0.0
		_bench_report()


func _bench_report() -> void:
	var dts := _bench_dt.slice(10, _bench_n) # skip the first frames (window, shader compiles)
	var work := _bench_work.slice(10, _bench_n)
	dts.sort()
	work.sort()
	var n := dts.size()
	var hitch := 0
	for v in dts:
		if v > 33.4:
			hitch += 1
	print("[world] bench: %d frames over %.1f s, %.0f m at %d m/s" % [n, _bench_t, _bench_t * BENCH_SPEED, int(BENCH_SPEED)])
	print("[world] bench frame ms: p50 %.1f p95 %.1f p99 %.1f max %.1f; frames over 33 ms: %d" % [
		dts[n / 2], dts[int(n * 0.95)], dts[int(n * 0.99)], dts[n - 1], hitch])
	print("[world] bench streaming work on the main thread ms: p50 %.2f p95 %.2f p99 %.2f max %.1f" % [
		work[n / 2], work[int(n * 0.95)], work[int(n * 0.99)], work[n - 1]])
	print("[world] bench stats: ", stats())
	print("[world] bench worst main-thread ms per step: ", _cost)
	print("[world] bench render: %d draw calls, %d primitives, %d objects in the last frame" % [
		Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),
		Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME),
		Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME)])
	get_tree().quit()


func _camera() -> Camera3D:
	if camera:
		return camera
	if G.camera and is_instance_valid(G.camera):
		return G.camera
	var vp := get_viewport()
	return vp.get_camera_3d() if vp else null


func _ci(v: float) -> int:
	return clampi(int(floor((v + HALF) / CHUNK)), 0, NC - 1)


func _rect_dist(p: Vector3, i: int, j: int) -> float:
	var x0 := -HALF + i * CHUNK
	var z0 := -HALF + j * CHUNK
	var dx := maxf(maxf(x0 - p.x, p.x - (x0 + CHUNK)), 0.0)
	var dz := maxf(maxf(z0 - p.z, p.z - (z0 + CHUNK)), 0.0)
	return sqrt(dx * dx + dz * dz)


## Distance from the nearest collider centre (the camera at the last scan, her feet, a settle pin) to tile / chunk (i, j);
## 0 where the solids stay in for her way back.
func _col_dist(i: int, j: int) -> float:
	if _back.has_point(Vector2i(i, j)):
		return 0.0
	var d := _rect_dist(_scan_at, i, j)
	if _her.is_finite():
		d = minf(d, _rect_dist(_her, i, j))
	if _pin_until > 0:
		d = minf(d, _rect_dist(_pin, i, j))
	return d


func _col_key_dist(key: String) -> float:
	var ij := key.split("_")
	return _col_dist(int(ij[0]), int(ij[1]))


## The player's feet (INF without a player): colliders stream around her too.
func _player_feet() -> Vector3:
	var pl = G.sys("player")
	if pl == null or pl.get("body") == null:
		return Vector3(INF, INF, INF)
	return pl.pos


func _back_cells() -> Rect2i:
	var pl = G.sys("player")
	var at = pl.get("safe") if pl else null
	if not (at is Vector3) or not (absf(at.x) < HALF and absf(at.z) < HALF):
		return Rect2i()
	var a := Vector2i(_ci(at.x - BACK_R), _ci(at.z - BACK_R))
	return Rect2i(a, Vector2i(_ci(at.x + BACK_R), _ci(at.z + BACK_R)) - a + Vector2i.ONE)


func _box_dist(p: Vector3, box: Array) -> float:
	var lo: Array = box[0]
	var hi: Array = box[1]
	var dx := maxf(maxf(float(lo[0]) - p.x, p.x - float(hi[0])), 0.0)
	var dz := maxf(maxf(float(lo[2]) - p.z, p.z - float(hi[2])), 0.0)
	return sqrt(dx * dx + dz * dz)


func _use_flooded(key: String) -> bool:
	if not flooded:
		return false
	var ij := key.split("_")
	return _fl_range.has_point(Vector2i(int(ij[0]), int(ij[1])))


const SCANS := 4               # parts of a look round: terrain, houses, plants, bodies
var _scan_part := SCANS

func _scan_begin(p: Vector3) -> void:
	_scan_at = p
	_scan_frames = 0
	_her = _player_feet()
	_back = _back_cells()
	_scan_part = 0


## All of it at once.
func _scan(p: Vector3) -> void:
	_scan_begin(p)
	while _scan_part < SCANS:
		_scan_next()


func _scan_next() -> void:
	match _scan_part:
		0: _scan_tiles(_scan_at)
		1: _scan_houses(_scan_at)
		2: _scan_plants(_scan_at)
		3: _scan_bodies(_scan_at)
	_scan_part += 1


func _scan_tiles(p: Vector3) -> void:
	var lod_d: Array = R["lod"]
	var r_col := float(R["collider"])
	# terrain tiles: LOD by distance from the camera, heightfield collision near the camera, her and a settle pin
	for tj in NC:
		for ti in NC:
			var k := Vector2i(ti, tj)
			var d := _rect_dist(p, ti, tj)
			var want := LODS - 1
			for l in lod_d.size():
				if d < float(lod_d[l]):
					want = l
					break
			if _mp and _mp.lod_tiles.has(k):   # round 20's landforms keep their silhouettes from afar
				want = mini(want, 2)
			var t: Dictionary = _tiles.get(k, {})
			if t.is_empty():
				t = {"lod": -1, "want": -1, "node": null, "task": -1, "body": RID(), "ver": -1}
				_tiles[k] = t
			t.want = want
			if t.task < 0 and t.lod != want:
				t.task = WorkerThreadPool.add_task(_build_tile_task.bind(ti, tj, want, _version, int(t.get("dv", 0))))
			var dc := _col_dist(ti, tj)
			if dc < r_col:
				if not t.body.is_valid() and not _queue_tbody.has(k):
					_queue_tbody.append(k)
			elif dc > r_col * 1.25 and t.body.is_valid():
				_free_body(t.body)
				t.body = RID()
	_queue_tbody.sort_custom(func(a, b): return _col_dist(a.x, a.y) > _col_dist(b.x, b.y))


func _scan_houses(p: Vector3) -> void:
	var r_static := float(R["static"])
	for key in _chunks:
		var wet: bool = flooded and _fl_chunks.has(key)
		var row: Dictionary = _fl_chunks[key] if wet else _chunks[key]
		var d := _box_dist(p, row.aabb)
		if d < r_static and not _static.has(key):
			_request("static", key, DIR + ("flooded/" if wet else "") + str(row.file))
		elif d > r_static * 1.15 and _static.has(key):
			_drop_static(key)
	for key in _fl_chunks: # a flooded-only chunk (nothing there when dry)
		if not _chunks.has(key) and _use_flooded(key) and not _static.has(key) and _box_dist(p, _fl_chunks[key].aabb) < r_static:
			_request("static", key, DIR + "flooded/" + str(_fl_chunks[key].file))
	var r_parts := float(R["parts"])
	for key in _parts:
		var ij: PackedStringArray = key.split("_")
		var d := _rect_dist(p, int(ij[0]), int(ij[1]))
		if d < r_parts and not _part_nodes.has(key):
			var tp := Time.get_ticks_usec()
			_load_parts(key)
			_cost_mark("parts", tp)
		elif d > r_parts * 1.15 and _part_nodes.has(key):
			_drop_parts(key)


func _scan_plants(p: Vector3) -> void:
	# instances (load out to the tree range; each block hides itself by its own visibility range)
	var r_inst := maxf(float(R["tree"]), float(R["inst"]))
	for key in _inst:
		var row: Dictionary = _inst[key]
		var d := _rect_dist(p, int(row.i), int(row.j))
		skyline.consider(key, d)
		if d < r_inst and not _instances.has(key) and not _queue_inst.has(key) and not plots.busy(plots.NEAR, key):
			_queue_inst.append(key)
		elif d > r_inst * 1.15 and _instances.has(key):
			_drop_instances(key)
	# nearest first (popped from the back)
	_queue_inst.sort_custom(func(a, b): return _key_dist(p, a) > _key_dist(p, b))


func _scan_bodies(_p: Vector3) -> void:
	var r_col := float(R["collider"])
	for key in _cols:
		var row: Dictionary = _cols[key]
		var d := _col_dist(int(row.i), int(row.j))
		if d < r_col and not _bodies.has(key) and not _queue_col.has(key):
			_queue_col.append(key)
		elif d > r_col * 1.25 and _bodies.has(key):
			_drop_body(key)
	# nearest first: the ground under her before the ground around her
	_queue_col.sort_custom(func(a, b): return _col_key_dist(a) > _col_key_dist(b))


func _key_dist(p: Vector3, key: String) -> float:
	var ij := key.split("_")
	return _rect_dist(p, int(ij[0]), int(ij[1]))


const TILE_ATTACH_PER_FRAME := 2 # terrain tile meshes uploaded per frame (each ~17k vertices at LOD 0)
const HANG_US := 1500           # a frame's share for hanging up plants and stones (at least one block goes up)
const RAISE_US := 1500          # and for the bodies of a collider chunk (at least one piece of a town's shell goes up)
const LOW := -400.0             # the ground's bounds for the physics server (m)
const HIGH := 1200.0

func _pump() -> void:
	var budget := int(R.get("per_frame", 3))
	var t0 := Time.get_ticks_usec()
	# finished terrain tiles (worker threads) → a few uploads per frame
	_mutex.lock()
	if not _done_tiles.is_empty():
		_ready_tiles.append_array(_done_tiles)
		_done_tiles.clear()
	_mutex.unlock()
	var a := 0
	while not _ready_tiles.is_empty() and a < TILE_ATTACH_PER_FRAME:
		_attach_tile(_ready_tiles.pop_front())
		a += 1
	var t1 := _cost_mark("tiles", t0)
	# threaded resource loads (static chunks)
	if not _pending.is_empty():
		var n := 0
		for path in _pending.keys():
			var st := ResourceLoader.load_threaded_get_status(path)
			if st == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
				continue
			var res = ResourceLoader.load_threaded_get(path) if st == ResourceLoader.THREAD_LOAD_LOADED else null
			_on_loaded(path, res)
			n += 1
			if n >= budget:
				break
	_outfit()
	t1 = _cost_mark("static", t1)
	_receive_plots()
	var lanes := 2 if ready_ok else 4
	while plots.count() < lanes and not _queue_inst.is_empty():
		var ik: String = _queue_inst.pop_back()
		plots.ask(plots.NEAR, ik, _wet_plot(ik))
	while plots.count() < lanes and not skyline.queue.is_empty():
		var sk: String = skyline.queue.pop_back()
		skyline.cells[sk] = null
		plots.ask(plots.FAR, sk, _wet_plot(sk))
	var until := t1 + (HANG_US if ready_ok else 12000)
	while not _hanging.is_empty() and _hang(_hanging[0], until):
		_hanging.pop_front()
		if Time.get_ticks_usec() > until:
			break
	t1 = _cost_mark("instances", t1)
	if not _queue_col.is_empty() and _col_tasks.size() < 2:
		var ck: String = _queue_col.pop_back()
		var cp := _col_path(ck)
		if cp != "" and not _col_tasks.has(ck):
			_col_tasks[ck] = WorkerThreadPool.add_task(_parse_cols_task.bind(ck, cp, _version))
	if not _raising.is_empty():
		_raise(t1 + (RAISE_US if ready_ok else 12000))
	elif not _col_tasks.is_empty():
		_mutex.lock()
		var dc: Array = _done_cols.pop_front() if not _done_cols.is_empty() else []
		_mutex.unlock()
		if not dc.is_empty():
			WorkerThreadPool.wait_for_task_completion(_col_tasks[dc[0]])
			_col_tasks.erase(dc[0])
			var cdist := _col_key_dist(dc[0])
			if int(dc[1]) == _version and cdist < float(R["collider"]) * 1.25:
				_build_colliders(dc[0], dc[2])
			elif cdist < float(R["collider"]) and not _bodies.has(dc[0]) and not _queue_col.has(dc[0]):
				# parsed before a lake change (set_flooded): read it again now, not at the next scan (≤ 90 frames)
				_queue_col.append(dc[0])
	t1 = _cost_mark("colliders", t1)
	# terrain heightfield bodies near the camera and her, one per frame
	if not _queue_tbody.is_empty():
		var tk: Vector2i = _queue_tbody.pop_back()
		var tt: Dictionary = _tiles[tk]
		if not tt.body.is_valid() and _col_dist(tk.x, tk.y) < float(R["collider"]):
			tt.body = _tile_body(tk.x, tk.y)
	_cost_mark("tile_bodies", t1)


func _cost_mark(step: String, since: int) -> int:
	var now := Time.get_ticks_usec()
	_cost[step] = maxf(_cost[step], (now - since) / 1000.0)
	return now


# =================================================================================================================
# terrain
# =================================================================================================================

func _hs(i: int, j: int) -> float:
	i = clampi(i, 0, _n - 1)
	j = clampi(j, 0, _n - 1)
	var d := 0.0 if _dg.is_empty() else _dg[j * _n + i]
	if flooded and i >= _pi0 and j >= _pj0 and i < _pi0 + _pnx and j < _pj0 + _pnz:
		return _patch[(j - _pj0) * _pnx + (i - _pi0)] + d
	return _h[j * _n + i] + d


## The sample before magic dug it (the flooded lake applied).
func _hb(i: int, j: int) -> float:
	i = clampi(i, 0, _n - 1)
	j = clampi(j, 0, _n - 1)
	if flooded and i >= _pi0 and j >= _pj0 and i < _pi0 + _pnx and j < _pj0 + _pnz:
		return _patch[(j - _pj0) * _pnx + (i - _pi0)]
	return _h[j * _n + i]


func _build_tile_task(ti: int, tj: int, lod: int, ver: int, dv := 0) -> void:
	var r := _build_tile(ti, tj, lod, ver, dv)
	_mutex.lock()
	_done_tiles.append(r)
	_mutex.unlock()


## Mesh arrays of one terrain tile (worker thread): a (q+1)² grid + a skirt round the edge against LOD cracks.
func _build_tile(ti: int, tj: int, lod: int, ver: int, dv := -1) -> Array:
	var s := 1 << lod
	var q := TILE_Q / s
	var i0 := ti * TILE_Q
	var j0 := tj * TILE_Q
	var cx := -HALF + (ti + 0.5) * CHUNK
	var cz := -HALF + (tj + 0.5) * CHUNK
	var w := q + 1
	var nv := w * w
	var skirt := 1.5 * s + 1.0
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	verts.resize(nv + 4 * w)
	norms.resize(nv + 4 * w)
	# Store the same pair of heights on both sides of the handover.
	# An old dry tile and its wet replacement must show the exact
	# same wave even at 15 Hz. Both heights share any terrain edits.
	var bank := PackedVector2Array()
	var wet := flooded
	if not _patch.is_empty() and Rect2i(_pi0, _pj0, _pnx, _pnz).intersects(Rect2i(i0, j0, TILE_Q+1, TILE_Q+1)):
		bank.resize(verts.size())
	var ds := 2.0 * s * STEP
	for b in w:
		var gj := j0 + b * s
		for a in w:
			var gi := i0 + a * s
			var k := b * w + a
			verts[k] = Vector3(-HALF + gi * STEP - cx, _hs(gi, gj), -HALF + gj * STEP - cz)
			if not bank.is_empty() and gi >= _pi0 and gj >= _pj0 and gi < _pi0+_pnx and gj < _pj0+_pnz:
				var dry := _h[gj*_n+gi]
				var depth := dry - _patch[(gj-_pj0)*_pnx+gi-_pi0]
				bank[k] = Vector2(depth, 2.0 if wet else 3.0)
			norms[k] = Vector3(_hs(gi - s, gj) - _hs(gi + s, gj), ds, _hs(gi, gj - s) - _hs(gi, gj + s)).normalized()
	var idx := PackedInt32Array()
	idx.resize(q * q * 6 + 4 * q * 12)
	var o := 0
	for b in q:
		for a in q:
			var k := b * w + a
			# clockwise seen from above (Godot's front face)
			idx[o] = k; idx[o + 1] = k + 1; idx[o + 2] = k + w
			idx[o + 3] = k + 1; idx[o + 4] = k + w + 1; idx[o + 5] = k + w
			o += 6
	# skirt: the four edges, each vertex copied `skirt` metres down; strips drawn from both sides
	var edges := [[0, 1], [w * (w - 1), 1], [0, w], [w - 1, w]]
	var sv := nv
	for e in edges:
		var start: int = e[0]
		var stride: int = e[1]
		for a in w:
			var k: int = start + a * stride
			verts[sv + a] = verts[k] - Vector3(0, skirt, 0)
			norms[sv + a] = norms[k]
			if not bank.is_empty():
				bank[sv+a] = bank[k]
		for a in q:
			var t0: int = start + a * stride
			var t1: int = start + (a + 1) * stride
			var b0 := sv + a
			var b1 := sv + a + 1
			for tri in [[t0, t1, b0], [t1, b1, b0], [t0, b0, t1], [t1, b0, b1]]:
				idx[o] = tri[0]; idx[o + 1] = tri[1]; idx[o + 2] = tri[2]
				o += 3
		sv += w
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = norms
	if not bank.is_empty():
		arrays[Mesh.ARRAY_TEX_UV2] = bank
	arrays[Mesh.ARRAY_INDEX] = idx
	# Read the same triangles that will be uploaded. Keep the vegetation
	# in this result so a stale deformation discards both together.
	var plants := understory.scatter(ti, tj, verts) if lod == 0 else []
	return [ti, tj, lod, ver, arrays, dv, plants]


func _attach_tile(r: Array) -> void:
	var k := Vector2i(r[0], r[1])
	var t: Dictionary = _tiles.get(k, {})
	if t.is_empty():
		return
	if t.task >= 0: # the task that made r (one per tile at a time) has finished: release it
		WorkerThreadPool.wait_for_task_completion(t.task)
		t.task = -1
	if int(r[3]) < int(t.get("lake", 0)):
		# The old job was still in flight at impact. Request its new
		# surface on the next scan even when the camera is stationary.
		# Synchronous settle also sees lod -1 and rebuilds it in place.
		_scan_frames = 91
		return
	if int(r[5]) >= 0 and int(r[5]) != int(t.get("dv", 0)): # magic reshaped the tile while it was built: again
		t.task = WorkerThreadPool.add_task(_build_tile_task.bind(k.x, k.y, t.want if t.want >= 0 else int(r[2]), _version, t.dv))
		return
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, r[4])
	var mi: MeshInstance3D = t.node
	if mi == null:
		mi = MeshInstance3D.new()
		mi.name = "terrain_%d_%d" % [k.x, k.y]
		mi.position = Vector3(-HALF + (k.x + 0.5) * CHUNK, 0, -HALF + (k.y + 0.5) * CHUNK)
		root.add_child(mi)
		t.node = mi
	mi.mesh = mesh
	skin.wear(mi)
	understory.attach(mi, r[6])
	t.lod = r[2]
	t.ver = r[3]
	_stats.tile_builds += 1


## Heightfield collision for one tile (129² samples of the 2 m grid, scaled ×2 in x and z).
func _tile_body(ti: int, tj: int) -> RID:
	var w := TILE_Q + 1
	var i0 := ti * TILE_Q
	var j0 := tj * TILE_Q
	var lo := INF
	var hi := -INF
	var hs := PackedFloat32Array()
	if i0 + w <= _n and j0 + w <= _n and _dg.is_empty() and not (flooded and Rect2i(_pi0, _pj0, _pnx, _pnz).intersects(Rect2i(i0, j0, w, w))):
		for b in w:   # nothing dug, no lake: the rows as they lie in the grid
			hs.append_array(_h.slice((j0 + b) * _n + i0, (j0 + b) * _n + i0 + w))
	else:
		hs.resize(w * w)
		for b in w:
			for a in w:
				hs[b * w + a] = _hs(i0 + a, j0 + b)
	for h in hs:
		lo = minf(lo, h)
		hi = maxf(hi, h)
	var shape := PhysicsServer3D.heightmap_shape_create()
	PhysicsServer3D.shape_set_data(shape, {"width": w, "depth": w, "heights": hs, "min_height": lo, "max_height": hi})
	var body := PhysicsServer3D.body_create()
	PhysicsServer3D.body_set_mode(body, PhysicsServer3D.BODY_MODE_STATIC)
	PhysicsServer3D.body_set_space(body, _space)
	var xf := Transform3D(Basis.from_scale(Vector3(STEP, 1.0, STEP)), Vector3(-HALF + (ti + 0.5) * CHUNK, 0, -HALF + (tj + 0.5) * CHUNK))
	PhysicsServer3D.body_add_shape(body, shape, xf)
	return body


func _free_body(body: RID) -> void:
	var shapes: Array[RID] = []
	for s in PhysicsServer3D.body_get_shape_count(body):
		shapes.append(PhysicsServer3D.body_get_shape(body, s))
	PhysicsServer3D.free_rid(body)
	for sh in shapes:
		PhysicsServer3D.free_rid(sh)


# =================================================================================================================
# static chunks and parts (imported GLB scenes, threaded loads)
# =================================================================================================================

func _request(kind: String, key: String, path: String) -> void:
	if kind == "static":
		_static[key] = "loading"
	if _pending.has(path):
		# A quick load/rewind can ask for the very same file again.
		_pending[path] = [kind, key, _version]
		return
	if ResourceLoader.exists(path):
		_pending[path] = [kind, key, _version]
		if _sync_loads:
			_on_loaded(path, ResourceLoader.load(path))
		else:
			ResourceLoader.load_threaded_request(path, "", false)
			if kind == "static" and not _kit_jobs.has(key) and not path.contains("/flooded/"):
				var marks: Array = details.missing(key)
				var places: Array = country.missing(key)
				if marks.size() + places.size() > 0:
					var kits := {}
					_kit_jobs[key] = [WorkerThreadPool.add_task(_fill_kits.bind(key, marks, places, G.quality.get("name") == "low", kits)), kits]
	else:
		push_warning("[world] not imported: %s" % path)
		if kind == "static":
			_static.erase(key)


func _on_loaded(path: String, res) -> void:
	var info: Array = _pending.get(path, [])
	_pending.erase(path)
	if info.is_empty():
		return
	var kind: String = info[0]
	var key: String = info[1]
	if kind == "part":
		var holder = _part_nodes.get(key)
		if int(info[2]) != _version or not (holder is Node3D) or not (res is PackedScene):
			return
		var row: Dictionary = info[3]
		var pn: Node3D = (res as PackedScene).instantiate()
		_notes.hand_out(path, pn)
		_apply_materials(pn)
		pn.name = str(row.id)
		pn.transform = _xf12(row.transform)
		pn.set_meta("part", row)
		if row.get("cat") == "shell":
			trim.shell(pn, row, details.material())
		(holder as Node3D).add_child(pn)
		return
	if kind == "static":
		if int(info[2]) != _version or not (_static.get(key) is String):
			return
		if not (res is PackedScene):
			_static.erase(key)
			return
		var t0 := Time.get_ticks_usec()
		var n: Node3D = (res as PackedScene).instantiate()
		_notes.hand_out(path, n)
		bake_fixes.cut(key, n)
		_apply_materials(n)
		var fields: Array = []
		if _mp and _mp.touches(key):
			_fields(n, Transform3D.IDENTITY, fields)
		root.add_child(n)
		for r: Dictionary in bake_fixes.trees.get(key, []):
			var foot := Vector3(r.at[0], height_at(r.at[0], r.at[1]) - 0.08, r.at[1])
			n.add_child(grove.lone(str(r.proto), n.global_transform.affine_inverse() * Transform3D(Basis(Vector3.UP, float(r.yaw)).scaled(Vector3.ONE * float(r.size)), foot), foot, float(r.hue)))
		_static[key] = n
		var job: Array = _kit_jobs.get(key, [-1, {}])
		_kit_jobs.erase(key)
		_outfits.append({"node": n, "key": key, "plain": path.contains("/flooded/"), "fields": fields, "task": job[0], "kits": job[1], "step": 0})
		if _sync_loads:
			_outfit_all()
		_stats.chunk_loads += 1
		_stats.load_ms_max = maxf(_stats.load_ms_max, (Time.get_ticks_usec() - t0) / 1000.0)


## One more thing for the oldest house chunk that waits: its crop parcels laid on the ground, its window joinery, its
## landmarks, its country sites. The kits and the parcels are computed by workers; this makes their meshes, one step a
## frame. False: nothing could be done.
func _outfit(wait := false) -> bool:
	for i in _outfits.size():
		var o: Dictionary = _outfits[i]
		if not is_instance_valid(o.node) or _static.get(o.key) != o.node:   # dropped meanwhile
			_finish_task(o)
			_outfits.remove_at(i)
			return true
		if o.task >= 0 and not wait and not WorkerThreadPool.is_task_completed(o.task):
			continue
		_finish_task(o)
		o.step += 1
		match int(o.step):
			1:
				if not o.fields.is_empty():
					o.task = WorkerThreadPool.add_task(_lay_fields.bind(o.fields))
			2:
				_hang_fields(o.fields)
				if o.plain:
					o.step = 9
			3:
				trim.attach(o.node, _chunks.get(o.key, {}), material_factory, details.material())
			4:
				details.attach(o.node, _chunks.get(o.key, {}), height_at, o.kits.get("details", {}))
			5:
				country.attach(o.node, o.key, height_at, details.material(), o.kits.get("country", {}))
		if int(o.step) >= 5:
			_outfits.remove_at(i)
		return true
	return false


static func _finish_task(o: Dictionary) -> void:
	if o.task >= 0:
		WorkerThreadPool.wait_for_task_completion(o.task)
		o.task = -1


func _outfit_all() -> void:
	while _outfit(true):
		pass


## Worker thread: the kits of what is added to a house chunk.
func _fill_kits(key: String, marks: Array, places: Array, low: bool, out: Dictionary) -> void:
	out["details"] = details.fill(marks, key, height_at)
	out["country"] = country.fill(places, height_at, low)


## Worker thread: crop parcels laid on the ground.
func _lay_fields(fields: Array) -> void:
	for f: Dictionary in fields:
		f.arrays = _mp.drape_arrays(f.arrays, f.xf, self)


func _hang_fields(fields: Array) -> void:
	for f: Dictionary in fields:
		if not is_instance_valid(f.node):
			continue
		f.node.mesh = null
		if not f.arrays.is_empty():
			var mesh := ArrayMesh.new()
			mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, f.arrays)
			f.node.mesh = mesh
			f.node.set_surface_override_material(0, material(f.id))


func _drop_static(key: String) -> void:
	var n = _static.get(key)
	_static.erase(key)
	if n is Node3D:
		n.queue_free()


func _load_parts(key: String) -> void:
	var wet := flooded and _replacement_parts.has(key)
	var rows: Array = _fl_parts.get(key, []) if wet else _parts.get(key, [])
	var holder := Node3D.new()
	holder.name = "parts_" + key
	root.add_child(holder)
	_part_nodes[key] = holder
	var pre := "flooded/" if wet else ""
	for row in rows:
		var path: String = DIR + pre + str(row.file)
		if not ResourceLoader.exists(path):
			continue
		var joined := _pending.has(path)
		_pending[path] = ["part", key, _version, row]
		if not joined:
			if _sync_loads:
				_on_loaded(path, ResourceLoader.load(path))
			else:
				ResourceLoader.load_threaded_request(path, "", false)


func _drop_parts(key: String) -> void:
	var n = _part_nodes.get(key)
	_part_nodes.erase(key)
	if n is Node3D:
		n.queue_free()


## Column-major basis + origin (12 floats) → Transform3D.
func _xf12(a: Array) -> Transform3D:
	return Transform3D(Vector3(a[0], a[1], a[2]), Vector3(a[3], a[4], a[5]), Vector3(a[6], a[7], a[8]), Vector3(a[9], a[10], a[11]))


func _apply_materials(n: Node) -> void:
	if n is MeshInstance3D:
		var mi := n as MeshInstance3D
		if mi.mesh:
			for s in mi.mesh.get_surface_count():
				var m := mi.mesh.surface_get_material(s)
				var nm: String = m.resource_name if m else String(mi.name)
				if nm.begins_with("wm"):
					var finish := material(int(nm.substr(2)))
					mi.set_surface_override_material(s, finish)
					if finish and finish.has_meta(&"moss_cap") and G.quality.get("name") != "low":
						_moss.attach(mi, s, details.material())
			StillShadow.hand_over(mi)
	for c in n.get_children():
		if c.name != StillShadow.TWIN:
			_apply_materials(c)


## The crop parcels of a static chunk lie on the ground, so they follow it (map_patch.gd drape_arrays()): gathered here.
func _fields(n: Node, to: Transform3D, out: Array) -> void:
	if n is Node3D:
		to *= (n as Node3D).transform
	var mi := n as MeshInstance3D
	if mi and mi.mesh and mi.mesh.get_surface_count() == 1:
		var m := mi.mesh.surface_get_material(0)
		var id := int((m.resource_name if m else String(mi.name)).trim_prefix("wm"))
		if id >= 0 and id < _mat_rows.size() and str(_mat_rows[id].get("name", "")) == "flora-fields":
			out.append({"node": mi, "xf": to, "id": id,
				"arrays": (mi.get_meta(&"parcel") as Array).duplicate(true) if mi.has_meta(&"parcel") else mi.mesh.surface_get_arrays(0)})
	for c in n.get_children():
		_fields(c, to, out)


## The client material of a web material id (materials.json row), shared by every chunk.
func material(id: int) -> Material:
	if _mats.has(id):
		return _mats[id]
	var row: Dictionary = _mat_rows[id] if id >= 0 and id < _mat_rows.size() else {}
	if str(row.get("name", "")) == "landforms_fall" and landforms and landforms.crag:
		_mats[id] = _hidden_material()
		return _mats[id]
	if str(row.get("name", "")) == "setpiece_pool" and G.has_sys("water"): # systems/water draws the rock pools
		_mats[id] = _hidden_material()
		return _mats[id]
	var m: Material = material_factory.call(row) if material_factory.is_valid() else null
	if m == null:
		m = _glow_glass(row) if _is_glow(row) else _placeholder(row)
	_mats[id] = m
	return m


## The web's glow materials that draw solid globes and flames.
static func _is_glow(row: Dictionary) -> bool:
	return str(row.get("type", "")) == "MeshBasicMaterial" and row.get("toneMapped", true) == false \
		and not bool(row.get("transparent", false)) and row.get("map") == null and row.get("colorLinear", [0]).max() > 1.0


func _glow_glass(row: Dictionary) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = preload("res://render/glow_glass.gdshader")
	m.set_shader_parameter("glow", Vector3(row.colorLinear[0], row.colorLinear[1], row.colorLinear[2]))
	m.resource_name = "wm%d %s" % [int(row.get("id", -1)), str(row.get("name", ""))]
	return m


## systems/look hooks (class Look, static): the toon terrain material and the grass rings, both fed by the baked data
## texture. The look sets material_factory itself in its setup(). Looked up at run time, so the world also runs
## without the look system.
func _hook_look() -> void:
	var lk = G.sys("look")
	_look_cls = lk.get_script() if lk else null
	if _look_cls == null or _data_tex == null:
		_look_cls = null
		return
	var rect := Vector4(-HALF, -HALF, 2.0 * HALF, 2.0 * HALF)
	if _look_cls.has_method("terrain_material"):
		var tm = _look_cls.terrain_material(_data_tex, rect)
		if tm is ShaderMaterial:
			_terrain_mat = tm
			_terrain_mat.set_shader_parameter("wall_n", _wall_tex)
			if _look_cls.has_method("terrain_ground"):
				_look_cls.terrain_ground(_terrain_mat, _web_clearings(), _ground_noise)
	if _look_cls.has_method("grass") and _look_cls.has_method("grass_follow"):
		_grass = _look_cls.grass(_data_tex, rect, G.quality, 0.0, _ground_noise)
		if _grass:
			root.add_child(_grass)
			_grass_clear_refresh()
			_grass_flood()
			G.on("water:bodies", _grass_clear_refresh)


## Material ids re-resolve after the factory changes: every loaded chunk, part and instance block takes the new ones.
func _refresh_materials() -> void:
	_mats.clear()
	for key in _static:
		if _static[key] is Node3D:
			_apply_materials(_static[key])
	for key in _part_nodes:
		if _part_nodes[key] is Node3D:
			_apply_materials(_part_nodes[key])
	for key in _instances:
		for mmi in (_instances[key] as Node3D).get_children():
			if mmi.has_meta("wm"):
				mmi.material_override = _own_material(mmi)
			_src_material(mmi)


func _hidden_material() -> ShaderMaterial:
	var sm := ShaderMaterial.new()
	var sh := Shader.new()
	sh.code = "shader_type spatial;\nrender_mode unshaded, cull_disabled;\nvoid vertex() { POSITION = vec4(2.0, 2.0, 2.0, 1.0); }\nvoid fragment() { ALBEDO = vec3(0.0); }\n"
	sm.shader = sh
	return sm


func _placeholder(row: Dictionary) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.resource_name = "wm%d %s" % [int(row.get("id", -1)), str(row.get("name", ""))]
	m.roughness = 1.0
	m.metallic_specular = 0.2
	var col := Color.WHITE
	if row.get("color") is String:
		col = Color.html(row.color)
	if bool(row.get("vertexColors", false)):
		m.vertex_color_use_as_albedo = true
		m.vertex_color_is_srgb = false
	var ty := str(row.get("type", ""))
	if ty == "MeshBasicMaterial" or ty == "ShaderMaterial":
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	match str(row.get("side", "front")):
		"double": m.cull_mode = BaseMaterial3D.CULL_DISABLED
		"back": m.cull_mode = BaseMaterial3D.CULL_FRONT
	var op := float(row.get("opacity", 1.0))
	if bool(row.get("transparent", false)) and op < 0.999:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		col.a = op
	if float(row.get("alphaTest", 0.0)) > 0.0:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
		m.alpha_scissor_threshold = float(row.alphaTest)
	m.albedo_color = col
	if row.get("emissive") is String and row.emissive != "#000000":
		m.emission_enabled = true
		m.emission = Color.html(row.emissive)
		m.emission_energy_multiplier = float(row.get("emissiveIntensity", 1.0))
	if row.get("map") != null:
		var tex := _texture(int(row.map))
		if tex:
			m.albedo_texture = tex
			var tr: Dictionary = _tex_rows[int(row.map)]
			var rp: Array = tr.get("repeat", [1, 1])
			m.uv1_scale = Vector3(float(rp[0]), float(rp[1]), 1.0)
			if bool(tr.get("nearest", false)):
				m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST_WITH_MIPMAPS
	return m


func _texture(id: int) -> Texture2D:
	if _texs.has(id):
		return _texs[id]
	var t: Texture2D = null
	if id >= 0 and id < _tex_rows.size() and _tex_rows[id].get("file") is String:
		var path := DIR + str(_tex_rows[id].file)
		if ResourceLoader.exists(path):
			t = load(path)
		elif FileAccess.file_exists(path):
			var img := Image.load_from_file(path)
			if img:
				t = ImageTexture.create_from_image(img)
	_texs[id] = t
	return t


# =================================================================================================================
# instances (MultiMesh per chunk and proto part; the bake wrote the MultiMesh buffer layout)
# =================================================================================================================

## The meshes of an instance prototype: [[Mesh, material id, is foliage cards, texture id], ...].
func _proto(id: String) -> Array:
	if _proto_mesh.has(id):
		return _proto_mesh[id]
	var parts := []
	var row: Dictionary = _protos.get(id, {})
	var info := {} # mesh name -> [cards, texture id, season kind, autumn hue]
	for pr in row.get("parts", []):
		var sk := _season_of(id, pr)
		info[str(pr.mesh)] = [bool(pr.get("card", false)), int(pr.map) if pr.get("map") != null else -1, sk[0], sk[1]]
	var path := DIR + str(row.get("file", "protos/%s.glb" % id))
	if ResourceLoader.exists(path):
		var n: Node = (load(path) as PackedScene).instantiate()
		var stack := [n]
		while not stack.is_empty():
			var c: Node = stack.pop_back()
			if c is MeshInstance3D and (c as MeshInstance3D).mesh:
				var mesh: Mesh = (c as MeshInstance3D).mesh
				var mat_id := -1
				var m := mesh.surface_get_material(0)
				if m and m.resource_name.begins_with("wm"):
					mat_id = int(m.resource_name.substr(2))
				var inf: Array = info.get(String(c.name), [false, -1, "", 0.0])
				if mat_id < 0 and String(c.name) != "part0":
					if id in ["flora_log1", "flora_stump", "flora_logMoss"]:
						mat_id = MOSS_TINT if String(c.name) == "part1" else FUNGUS_TINT
					elif id == "flora_mushSmall1":
						mat_id = FUNGUS_TINT
				parts.append([mesh, mat_id, inf[0], inf[1], inf[2], inf[3]])
			for cc in c.get_children():
				stack.append(cc)
		n.free()
	_proto_mesh[id] = parts
	return parts


func _range_for(proto: String) -> float:
	var row: Dictionary = _protos.get(proto, {})
	match str(row.get("kind", "")):
		"instanced":
			return float(R["inst"])
		"flora_detail":
			return minf(float(R["plant"]), 140.0)
	var def = row.get("def")
	var kind := str(def.get("kind", "tree")) if def is Dictionary else "tree"
	match kind:
		"tree", "shroom":
			return float(R["tree"])
		"plant":
			return float(R["plant"])
	return float(R["rock"])


## How the story seasons treat a prototype part (systems/look/seasons.gd; Look._world_flora): [kind, autumn hue].
## Kinds: conifer (needle crowns: snow on top), broadleaf (crown cards: autumn colours, bare in winter), bush (cards:
## dusted, thinned), trunk (stems, bare crowns: snow on top), fern, plant (flowers, reeds, crops: gone under snow),
## rock (boulders, logs, walls: snow on top), "" (untouched). Hue 0 gold (birch, ginkgo) … 0.5 copper … 1 red (maple).
func _season_of(proto_id: String, part: Dictionary) -> Array:
	var id := proto_id.trim_suffix("_detail")
	var row: Dictionary = _protos.get(id, _protos.get(proto_id, {}))
	var crown := bool((part.get("rule", {}) if part.get("rule") is Dictionary else {}).get("crown", false))
	var card := bool(part.get("card", false))
	var hue := 0.0 if (id.contains("birch") or id.contains("ginkgo")) else 1.0 if id.contains("maple") else 0.5
	if id.begins_with("im_siteTree_"):
		return ["broadleaf" if card else "trunk", hue]
	if id in ["flora_logMoss", "flora_log1", "flora_stump", "flora_fallen1"] and part.mesh == "part0":
		return ["trunk", hue]
	var def = row.get("def")
	if str(row.get("kind", "")) != "flora" or not (def is Dictionary):
		return ["", 0.0]
	match str(def.get("kind", "")):
		"tree":
			if not crown:
				return ["trunk", hue]
			if str(def.get("far", "")) == "cone":
				return ["conifer", hue]
			return ["broadleaf", hue] if card else ["trunk", hue]
		"plant":
			if card:
				return ["bush", hue]
			return ["fern", hue] if id.contains("fern") else ["plant", hue]
		"rock":
			return ["rock", hue]
	return ["", 0.0]


## The material of an instanced part: the per-instance colour (MultiMesh colours) is part of the albedo, and foliage
## cards turn to the camera (flora_card.gdshader). The factory gets the row with "instanced" and "card" set, and the
## part's "season" kind and "season_hue" (_season_of: how the story seasons treat it, systems/look/seasons.gd).
## cast: the block's shadow-gate kind (_cast_kind; render/cast_gate.gdshaderinc mv_cast_kind), a uniform of the
## material so that no block takes a slot of the engine's instance-uniform buffer (4096 instances by default, which
## the broom's view of the whole island used to exceed)
func _inst_material(id: int, card: bool, map: int, season := "", hue := 0.0, cast := 0) -> Material:
	cast = maxi(cast, 0)
	var key := "i%d_%s_%d_%s_%d" % [id, card, map, season, cast]
	if _mats.has(key):
		return _mats[key]
	var row: Dictionary = (_mat_rows[id] as Dictionary).duplicate() if id >= 0 and id < _mat_rows.size() else {}
	if id == MOSS_TINT:
		row["color"] = "#6e9f49"
	elif id == FUNGUS_TINT:
		row["color"] = "#ff9461"
	row["instanced"] = true
	row["card"] = card
	if season != "":
		row["season"] = season
		row["season_hue"] = hue
	if map >= 0:
		row["map"] = map
	var m: Material = material_factory.call(row) if material_factory.is_valid() else null
	if m == null and card:
		var sm := ShaderMaterial.new()
		sm.shader = load("res://systems/world/flora_card.gdshader")
		if row.get("color") is String:
			sm.set_shader_parameter("albedo", Color.html(row.color))
		if row.get("map") != null:
			var tex := _texture(int(row.map))
			if tex:
				sm.set_shader_parameter("albedo_tex", tex)
				sm.set_shader_parameter("has_tex", true)
		if float(row.get("alphaTest", 0.0)) > 0.0:
			sm.set_shader_parameter("alpha_cut", float(row.alphaTest))
		m = sm
	elif m == null:
		m = (_placeholder(row) as StandardMaterial3D)
		(m as StandardMaterial3D).vertex_color_use_as_albedo = true
		(m as StandardMaterial3D).vertex_color_is_srgb = false
		if map >= 0: # flora sprites (flowers, ferns): cut-out, both sides
			(m as StandardMaterial3D).transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
			(m as StandardMaterial3D).alpha_scissor_threshold = 0.5
			(m as StandardMaterial3D).cull_mode = BaseMaterial3D.CULL_DISABLED
	if cast > 0 and m is ShaderMaterial and _has_uniform(m as ShaderMaterial, "mv_cast_kind"):
		(m as ShaderMaterial).set_shader_parameter("mv_cast_kind", float(cast))
	_mats[key] = m
	return m


static func _has_uniform(m: ShaderMaterial, uname: String) -> bool:
	if m.shader == null:
		return false
	for u: Dictionary in m.shader.get_shader_uniform_list():
		if str(u.get("name", "")) == uname:
			return true
	return false


## Whether a chunk's plants are the flooded lake's.
func _wet_plot(key: String) -> bool:
	return _use_flooded(key) and _fl_inst.has(key)


## A chunk's plants and stones, all at once (settle).
func _load_instances(key: String) -> void:
	if _instances.has(key) and not _changing_groves.has(key):
		return
	var plot = plots.read(plots.NEAR, key, _wet_plot(key))
	if _open_plot(plot):
		_hang(plot)


## Chunks that came back from the workers: put up if they are still wanted.
func _receive_plots() -> void:
	var plot = plots.take()
	while plot:
		var key: String = plot.key
		var right: bool = plot.wet == _wet_plot(key)
		if plot.kind == plots.FAR:
			if skyline.cells.has(key) and not skyline.cells[key]:   # (dropped meanwhile: gone too far, or the lake changed)
				if right:
					skyline.hang(self, key, plot.far)
				else:
					skyline.cells.erase(key)
					skyline.queue.append(key)
		elif not right:
			if (not _instances.has(key) or _changing_groves.has(key)) and not _queue_inst.has(key):
				_queue_inst.append(key)
		elif (_instances.has(key) and _changing_groves.has(key)) or (not _instances.has(key) \
				and _key_dist(_scan_at, key) < maxf(float(R["tree"]), float(R["inst"])) * 1.15):
			var swap := _instances.has(key)
			if _open_plot(plot):
				if swap:
					_hang(plot)   # the old treeline goes in the frame the new one comes
				else:
					_hanging.append(plot)
		plot = plots.take()


func _open_plot(plot) -> bool:
	var key: String = plot.key
	if _changing_groves.has(key):
		_drop_instances(key)
	if plot.file == "":
		return false
	var holder := Node3D.new()
	holder.name = "inst_" + key
	holder.set_meta("cast", true)
	root.add_child(holder)
	_instances[key] = holder
	plots.keep(plot)
	return true


## The blocks of a chunk that is read, until the clock says stop (at least one). True when all are up.
func _hang(plot, until := -1) -> bool:
	var key: String = plot.key
	var holder: Node3D = _instances[key]
	var box: AABB = holder.get_meta("box", AABB())
	while plot.next < plot.blocks.size():
		var it: Array = plot.blocks[plot.next]
		plot.next += 1
		if it[3] != null:
			var b2: AABB = grove.hang(key, str(it[0].proto), it[3])
			box = b2 if box.size == Vector3.ZERO else box.merge(b2)
		else:
			box = _add_block(holder, key, it[0], it[1], int(it[0].stride), plot.file, box)
		if until >= 0 and Time.get_ticks_usec() > until:
			break
	holder.set_meta("box", box)
	# _cast_view's test box: every instance's 32 m flora chunk (cast_gate) lies within one chunk + pad of its origin
	_cast_boxes[key] = box.grow(CAST_CHUNK + CAST_PAD)
	_cast_at = Vector3.INF
	if plot.next < plot.blocks.size():
		return false
	_stats.inst_loads += 1
	return true


const TreeKit := preload("res://systems/world/tree_kit.gd")
const Lands := preload("res://systems/world/lands.gd")


func _add_block(holder: Node3D, key: String, b: Dictionary, buf: PackedFloat32Array, stride: int,
		file: String, box: AABB) -> AABB:
	var count := buf.size() / stride
	var vis := _range_for(str(b.proto))
	for part in _proto(str(b.proto)):
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.use_custom_data = true
		mm.mesh = part[0]
		mm.instance_count = count
		mm.buffer = buf
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mm
		mmi.name = str(b.proto)
		mmi.set_meta("proto", str(b.proto))
		if str(b.proto).begins_with("flora_") or str(b.proto).begins_with("im_siteTree_"):
			mmi.layers = preload("res://systems/world/room_portal.gd").GARDEN
		# Logs, stumps and tiny mushrooms have vertex pigments but
		# no web material id. The default GLB material loses those.
		if int(part[1]) >= 0 or (b.get("kind", "") == "flora" and part[4] != ""):
			var ck := _cast_kind(str(b.proto))
			mmi.material_override = _inst_material(int(part[1]), bool(part[2]), int(part[3]), str(part[4]), float(part[5]), ck)
			mmi.set_meta("wm", [int(part[1]), bool(part[2]), int(part[3]), str(part[4]), float(part[5]), ck])
		if not _src_looks.is_empty():
			mmi.set_meta("mesh", part[0])
			_src_look(mmi)
		_src_material(mmi)
		mmi.visibility_range_end = vis
		mmi.visibility_range_end_margin = vis * 0.08
		mmi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
		holder.add_child(mmi)
		box = mmi.get_aabb() if box.size == Vector3.ZERO else box.merge(mmi.get_aabb())
		_cast_block(mmi)
		if stride == 20:
			botany.index_block(key, str(b.proto), part, mmi, buf, _protos)
		if _protos.get(str(b.proto), {}).has("source"):   # set_fade re-reads the baked block (never the GPU's copy)
			mmi.set_meta("bake", [file, int(b.offset), int(b.count) * stride * 4, key])
			if not _fades.is_empty():
				_fade_mmi(mmi)
	return box


func _drop_instances(key: String) -> void:
	_changing_groves.erase(key)
	_hanging = _hanging.filter(func(plot): return plot.key != key)
	plots.forget(key)
	botany.drop(key)
	grove.drop(key)
	var n = _instances.get(key)
	if n is Node3D:
		_distance_mesh.drop(n)
	_instances.erase(key)
	_cast_boxes.erase(key)
	_queue_inst.erase(key)
	if n is Node3D:
		n.queue_free()


## Story hook (K5, the chapter-three flower sea): every instance of protos.json `source` drawn with material m instead
## of its own (loaded chunks now, later chunks as they load); null gives them back their own. The material must keep the
## look (ep3_flowersea.gd: the toon shader plus a vertex block), as only the motion is the caller's.
func set_source_material(source: String, m: Material) -> void:
	if m == null and not _src_mats.has(source):
		return
	if m == null:
		_src_mats.erase(source)
	else:
		_src_mats[source] = m
	for key in _instances:
		var h = _instances[key]
		if h is Node3D:
			for c in h.get_children():
				if c is MultiMeshInstance3D and str(_protos.get(_block_id(c), {}).get("source", "")) == source:
					if m == null:
						c.material_override = _own_material(c)
					else:
						_src_material(c)


func source_material(source: String) -> Material:
	return _src_mats.get(source)


## Look hook (the flower sea's heads, systems/look/flower_sea.gd): every instance of protos.json `source` drawn with
## `mesh` and `m` as its own (loaded chunks now, later chunks as they load); `shadow` false: they cast none. The
## instance buffers stay the bake's (set_fade still rewrites them); set_source_material still overrides the material on
## top. A null mesh gives them back the baked mesh, material and shadow.
func set_source_look(source: String, mesh: Mesh, m: Material = null, shadow := true) -> void:
	if mesh == null and not _src_looks.has(source):
		return
	if mesh == null:
		_src_looks.erase(source)
	else:
		_src_looks[source] = [mesh, m, shadow]
	for key in _instances:
		var h = _instances[key]
		if h is Node3D:
			for c in h.get_children():
				if c is MultiMeshInstance3D and str(_protos.get(_block_id(c), {}).get("source", "")) == source:
					if not c.has_meta("mesh"):
						c.set_meta("mesh", c.multimesh.mesh)
					_src_look(c)
					_src_material(c)


func source_look(source: String) -> Array:
	return _src_looks.get(source, [])


## Multiple parts and sectors share their prototype but not their node
## names. Godot renames same-name siblings as soon as they enter the tree.
static func _block_id(mmi: MultiMeshInstance3D) -> String:
	return str(mmi.get_meta("proto", mmi.name))


## The source's look on one block (or the baked mesh back): mesh, shadow and its own material; _src_material follows.
func _src_look(mmi: MultiMeshInstance3D) -> void:
	var lk = _src_looks.get(str(_protos.get(_block_id(mmi), {}).get("source", "")))
	mmi.multimesh.mesh = lk[0] if lk != null else mmi.get_meta("mesh", mmi.multimesh.mesh)
	if mmi.multimesh.mesh != null and (mmi.multimesh.mesh.has_meta("horizon_mesh")
			or mmi.multimesh.mesh.has_meta("stalk_limit") or mmi.is_inside_tree()):
		_distance_mesh.bind(mmi)
	_cast_block(mmi)
	if lk != null or mmi.has_meta("wm"):
		mmi.material_override = _own_material(mmi)


## An instance block's own material: the source's look (set_source_look), else its "wm" row's instanced material, or
## null when the bake gave it none.
func _own_material(mmi: MultiMeshInstance3D) -> Material:
	var lk = _src_looks.get(str(_protos.get(_block_id(mmi), {}).get("source", "")))
	if lk != null and lk[1] != null:
		return lk[1]
	if not mmi.has_meta("wm"):
		return null
	var w: Array = mmi.get_meta("wm")
	var mat := _inst_material(int(w[0]), bool(w[1]), int(w[2]), str(w[3]), float(w[4]),
		int(w[5]) if w.size() > 5 else 0)
	return botany.undercoat(mat, float(mmi.get_meta("botanical_reach", 0.0)))


## Which instance blocks cast sun shadows: 1 trees (out to the tree reach), 2 rocks (the near reach), -1 never (plants:
## web flora.js castShadow = kind !== 'plant'), 0 as before (site trees and props, the trial basin's shelves).
func _cast_kind(proto: String) -> int:
	if _cast_kinds.has(proto):
		return _cast_kinds[proto]
	var k := 0
	var row: Dictionary = _protos.get(proto, {})
	if str(row.get("kind", "")) == "flora":
		var def = row.get("def")
		match str(def.get("kind", "tree")) if def is Dictionary else "tree":
			"tree", "shroom":
				k = 1
			"rock":
				k = 2
			"plant":
				k = -1
	_cast_kinds[proto] = k
	return k


## A block's sun-shadow casting: off for plants and for a source look without shadows (set_source_look); a tree or
## rock block also while _cast_view finds its whole chunk out of reach or out of the view. Inside, the shader gate
## (render/cast_gate.gdshaderinc) keeps the instances the web would pack.
func _cast_block(mmi: MultiMeshInstance3D) -> void:
	var lk = _src_looks.get(str(_protos.get(_block_id(mmi), {}).get("source", "")))
	var k := _cast_kind(_block_id(mmi))
	var h := mmi.get_parent()
	var on := (lk == null or bool(lk[2])) and (not cast_gate or (k >= 0 and (k == 0 or h == null or bool(h.get_meta("cast", true)))))
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if on else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


## Right before each draw, after every system moved the camera: the view the 3D viewport draws (systems/sky mirrors
## the root's current camera into it at the same point; its size gives the aspect, the root window may be 1 x 1).
func _cast_pre_draw() -> void:
	if not ready_ok or not is_inside_tree():
		return
	var c := get_viewport().get_camera_3d()
	if c == null:
		return
	var sk = G.sys("sky")
	var v = sk.get("view") if sk else null
	_cast_view(c, Vector2(v.size) if v is SubViewport else get_viewport().get_visible_rect().size)


## The camera's view for render/cast_gate.gdshaderinc (globals mv_cast, mv_cast_planes, mv_cast_near), and after a
## move of 1 m or a turn of 2 deg the tree / rock blocks whose whole chunk is out of reach or out of the view leave
## the shadow pass (web flora.js packs only the chunks in view: what is behind the camera casts nothing).
func _cast_view(c: Camera3D, sz: Vector2) -> void:
	var far := float(R.get("cast_tree", -1.0)) if cast_gate else -1.0
	var near := float(R.get("cast_rock", -1.0)) if cast_gate else -1.0
	var t := c.global_transform
	var p := t.origin
	var fwd := -t.basis.z.normalized()
	var rt := t.basis.x.normalized()
	var up := t.basis.y.normalized()
	var asp := sz.x / maxf(sz.y, 1.0)
	var tv := tan(deg_to_rad(c.fov) * 0.5)
	var th := tv * asp
	if c.keep_aspect == Camera3D.KEEP_WIDTH:
		th = tv
		tv = th / asp
	var pl := Projection(_cast_plane(rt + fwd * th, p), _cast_plane(fwd * th - rt, p), _cast_plane(fwd * tv - up, p),
		_cast_plane(up + fwd * tv, p))
	var np := Vector4(fwd.x, fwd.y, fwd.z, -fwd.dot(p) - c.near)
	_distance_mesh.follow(p)
	botany.follow(p, pl)
	var sk = G.sys("sky")
	grove.follow(p, pl, sk.sun_dir if sk and "sun_dir" in sk and sk.sun_dir is Vector3 else Vector3.UP)
	RenderingServer.global_shader_parameter_set("mv_cast", Vector4(p.x, p.z, far, near))
	RenderingServer.global_shader_parameter_set("mv_cast_planes", pl)
	RenderingServer.global_shader_parameter_set("mv_cast_near", np)
	if p.distance_squared_to(_cast_at) < 1.0 and fwd.dot(_cast_fwd) > 0.9994:
		return
	_cast_at = p
	_cast_fwd = fwd
	for key in _cast_boxes:
		var h = _instances.get(key)
		if not (h is Node3D):
			continue
		var bx: AABB = _cast_boxes[key]
		var on := far < 0.0 or (_cast_box_dist(bx, p) < far and not (_cast_box_out(bx, pl.x) or _cast_box_out(bx, pl.y)
			or _cast_box_out(bx, pl.z) or _cast_box_out(bx, pl.w) or _cast_box_out(bx, np)))
		if on != bool(h.get_meta("cast", true)):
			h.set_meta("cast", on)
			for m in h.get_children():
				if m is MultiMeshInstance3D:
					_cast_block(m)


static func _cast_plane(n: Vector3, p: Vector3) -> Vector4:
	var u := n.normalized()
	return Vector4(u.x, u.y, u.z, -u.dot(p))


## the xz distance from p to the box
static func _cast_box_dist(b: AABB, p: Vector3) -> float:
	var dx := maxf(maxf(b.position.x - p.x, p.x - b.end.x), 0.0)
	var dz := maxf(maxf(b.position.z - p.z, p.z - b.end.z), 0.0)
	return sqrt(dx * dx + dz * dz)


## true = the box lies wholly on the outer side of the plane (inward normal xyz, w)
static func _cast_box_out(b: AABB, q: Vector4) -> bool:
	var x := b.end.x if q.x >= 0.0 else b.position.x
	var y := b.end.y if q.y >= 0.0 else b.position.y
	var z := b.end.z if q.z >= 0.0 else b.position.z
	return q.x * x + q.y * y + q.z * z + q.w < 0.0


func _src_material(mmi: MultiMeshInstance3D) -> void:
	if _src_mats.is_empty():
		return
	var m = _src_mats.get(str(_protos.get(_block_id(mmi), {}).get("source", "")))
	if m != null:
		mmi.material_override = m


## Story hook (web flower-lands setFade, flowers_beats.gd): instances of protos.json `source` dulled / drooped by k per `how`, rewritten once per change and on chunk load.
func set_fade(source: String, k: float, how: Dictionary = {}) -> void:
	k = clampf(k, 0.0, 1.0)
	if k <= 0.0 and not _fades.has(source):
		return
	_fades[source] = [k, how]
	for key in _instances:
		var h = _instances[key]
		if h is Node3D:
			for c in h.get_children():
				if c is MultiMeshInstance3D and str(_protos.get(_block_id(c), {}).get("source", "")) == source:
					_fade_mmi(c)
	if k <= 0.0:
		_fades.erase(source)


func fade_of(source: String) -> float:
	return float(_fades[source][0]) if _fades.has(source) else 0.0


func _fade_mmi(mmi: MultiMeshInstance3D) -> void:
	var f = _fades.get(str(_protos.get(_block_id(mmi), {}).get("source", "")))
	var mm := mmi.multimesh
	var src = mmi.get_meta("bake", null)
	var k: float = f[0] if f != null else 0.0
	if mm == null or not (src is Array) or (k <= 0.0 and float(mmi.get_meta("fade_k", 0.0)) <= 0.0):
		return
	var fa := FileAccess.open(str(src[0]), FileAccess.READ)
	if fa == null:
		return
	fa.seek(int(src[1]))
	var base := fa.get_buffer(int(src[2])).to_float32_array()
	if src.size() > 3 and (_fix.has(str(src[3])) or _fit.has(_block_id(mmi)) or (_mp and _mp.touches(str(src[3])))):
		base = fix_block(str(src[3]), _block_id(mmi), base, 20)
	mmi.set_meta("fade_k", k)
	_distance_mesh.fade(mmi, k > 0.0)
	if k <= 0.0 or base.size() < mm.instance_count * 20:
		mm.buffer = base
		return
	var how: Dictionary = f[1]
	var b := base
	var grey: Color = how.get("grey", Color(0.37, 0.34, 0.28))
	var mix: float = float(how.get("mix", 0.0)) * k
	var dim: float = 1.0 - float(how.get("dim", 0.0)) * k
	var droop: float = float(how.get("droop", 0.0)) * k
	var shrink: float = 1.0 - float(how.get("shrink", 0.0)) * k
	var sink: float = 1.0 - float(how.get("sink", 0.0)) * k
	var tint: Color = how.get("tint", Color.WHITE) if k > float(how.get("tint_at", 0.5)) else Color.WHITE
	var stem: bool = how.get("stem", false)
	for i in mm.instance_count:
		var o := i * 20   # row-major 3×4 transform, colour, custom (the bake's stride)
		if stem:
			for r in 3:
				b[o + r * 4 + 1] *= sink   # the Y column: the stem's height
		else:
			var basis := Basis(Vector3(b[o], b[o + 4], b[o + 8]), Vector3(b[o + 1], b[o + 5], b[o + 9]), Vector3(b[o + 2], b[o + 6], b[o + 10]))
			var side := Vector3(basis.x.x, 0.0, basis.x.z)
			side = side.normalized() if side.length_squared() > 1e-8 else Vector3.RIGHT
			basis = Basis(side, droop) * basis.scaled(Vector3.ONE * shrink) if droop != 0.0 else basis.scaled(Vector3.ONE * shrink)
			for r in 3:
				b[o + r * 4] = basis.x[r]
				b[o + r * 4 + 1] = basis.y[r]
				b[o + r * 4 + 2] = basis.z[r]
			var gy := height_at(b[o + 3], b[o + 11])
			b[o + 7] = gy + (b[o + 7] - gy) * sink
		b[o + 12] = lerpf(b[o + 12], grey.r, mix) * dim * tint.r
		b[o + 13] = lerpf(b[o + 13], grey.g, mix) * dim * tint.g
		b[o + 14] = lerpf(b[o + 14], grey.b, mix) * dim * tint.b
	mm.buffer = b


# =================================================================================================================
# colliders: one static body per chunk with the web's boxes / cylinders / walkable slabs (G.world.colliders + platforms)
# =================================================================================================================

const SHELL := 1500              # triangles in a piece of a town's shell: about 1.5 ms in the physics server

func _load_colliders(key: String) -> void:
	if _bodies.has(key):
		return
	var path := _col_path(key)
	if path != "":
		_build_colliders(key, _parse_cols(key, path))


func _col_path(key: String) -> String:
	var fl := _use_flooded(key) and _fl_cols.has(key)
	var row: Dictionary = _fl_cols[key] if fl else _cols.get(key, {})
	return "" if row.is_empty() else DIR + ("flooded/" if fl else "") + "colliders/" + str(row.file)


## Worker thread: read and parse one collider chunk; the bodies go up on the main thread.
func _parse_cols_task(key: String, path: String, ver: int) -> void:
	var data = _parse_cols(key, path)
	_mutex.lock()
	_done_cols.append([key, ver, data])
	_mutex.unlock()


## One collider chunk ready to go up: the trunks on the new ground, the low field walls, a town's shell in pieces.
func _parse_cols(key: String, path: String):
	var data = bake_fixes.collision(key, _read_colliders(path))
	if data is Dictionary:
		data.slabs = data.get("boxes", []) + data.get("plats", [])
		data.cyls = placed_cylinders(key, data.get("cyls", []))
		data.low = LowWalls.boxes(pieces(key, LowWalls.TALL.keys(), path.contains("/flooded/")))
		data.shell = shell_pieces(data.contacts) if data.has("contacts") else []
	return data


## A town's shell in pieces of about SHELL triangles, sorted by squares of 32 m. The parts that hang together (a wall, a
## roof, a dome) stay whole: a seam across a surface would catch her feet, as the edges inside one mesh do not.
static func shell_pieces(faces: PackedVector3Array) -> Array[PackedVector3Array]:
	var n := faces.size() / 3
	var seen := {}                      # corner -> a triangle that has it
	var up := PackedInt32Array()        # triangle -> an earlier one of its part, the first of a part -> itself
	up.resize(n)
	for i in n:
		up[i] = i
		var a := i
		for j in 3:
			var at := Vector3i((faces[i * 3 + j] * 128.0).round())
			var b: int = seen.get(at, -1)
			if b < 0:
				seen[at] = i
				continue
			while up[b] != b:
				up[b] = up[up[b]]
				b = up[b]
			if a != b:
				up[maxi(a, b)] = mini(a, b)
				a = mini(a, b)
	var order := PackedInt64Array()     # square, part, triangle
	order.resize(n)
	for i in n:
		var a := up[i]
		while up[a] != a:
			a = up[a]
		var at := faces[a * 3] / 32.0
		order[i] = (((int(at.x) + 512) << 10 | (int(at.z) + 512)) << 21 | a) << 21 | i
	order.sort()
	var out: Array[PackedVector3Array] = []
	var piece := PackedVector3Array()
	var part := -1
	for o in order:
		var i := (o & 0x1FFFFF) * 3
		if part != o >> 21:
			part = o >> 21
			if piece.size() >= SHELL * 3:
				out.append(piece)
				piece = PackedVector3Array()
		piece.append(faces[i])
		piece.append(faces[i + 1])
		piece.append(faces[i + 2])
	if not piece.is_empty():
		out.append(piece)
	return out


## Read with the same flood variant and generation as the coarse collision.
## The source mesh can extend across chunk boundaries, as can a single roof.
## A sorted signed index list replaces platforms (i) and cylinders (~i).
## Old bakes contain only nonnegative platform indices.
static func _read_colliders(path: String):
	var data = JSON.parse_string(FileAccess.get_file_as_string(path))
	var file := path.replace("/colliders/", "/contacts/").get_basename() + ".bin"
	if not (data is Dictionary) or not FileAccess.file_exists(file):
		return data
	var f := FileAccess.open(file, FileAccess.READ)
	if not f or f.get_length() < 4:
		return data
	var n := f.get_32()
	var size: int = f.get_length() - 4 * (n + 1)
	if n > data.plats.size() + data.cyls.size() or size <= 0 or size % 36:
		push_error("[world] invalid contact file " + file)
		return data
	var ids := f.get_buffer(4 * n).to_int32_array()
	var faces := f.get_buffer(size).to_vector3_array()
	if faces.size() * 12 != size or (n > 0 and (ids[-1] >= data.plats.size() or ids[0] < -data.cyls.size())):
		return data
	# Both arrays must be edited in descending order of the original index.
	var start := 0
	if n and ids[0] < 0:
		data.old_caps = []
	while start < n and ids[start] < 0:
		var old: Array = data.cyls[~ids[start]]
		data.old_caps.append(Vector4(old[0], old[2], old[3], old[4]))
		data.cyls.remove_at(~ids[start])
		start += 1
	for j in range(n - 1, start - 1, -1):
		data.plats.remove_at(ids[j])
	# The broad church box reached the nave height over both side aisles.
	# Keep a solid core. The two lower roofs now catch the player themselves.
	for box in data.boxes:
		if box[0] == -2160 and box[3] == -680 and is_equal_approx(box[4], 20.155):
			box[4] = 10.15
			box[5] = 18.85
	data.contacts = faces
	return data


## A chunk's bodies: one static compound of its boxes, slabs and cylinders, the low field walls, and a town's shell beside
## them (that mesh and thousands of coarse shapes together exhaust Jolt's sub-shape index bits on dense tiles).
func _build_colliders(key: String, data) -> void:
	_raise()
	if not (data is Dictionary) or _bodies.has(key):
		return
	var body := PhysicsServer3D.body_create()
	PhysicsServer3D.body_set_mode(body, PhysicsServer3D.BODY_MODE_STATIC)
	_bodies[key] = body
	if data.has("old_caps"):
		_old_caps[key] = data.old_caps
	_raising = {"key": key, "data": data, "at": 0}


## Go on with the bodies in work, until the clock says so (0: to the end). The shapes go in before the compound joins the
## space (Jolt builds it anew on every add while it is in one); then the shell, piece by piece: a town's whole mesh in one
## go held a frame up for 60 ms.
func _raise(until := 0) -> void:
	if _raising.is_empty():
		return
	var key: String = _raising.key
	var data: Dictionary = _raising.data
	var body: RID = _bodies[key]
	var slabs: Array = data.slabs
	var all: int = slabs.size() + data.cyls.size()
	while _raising.at < all:
		var at: int = _raising.at
		_raising.at = at + 1
		var row: Array = slabs[at] if at < slabs.size() else data.cyls[at - slabs.size()]
		var y0 := float(row[1])
		var y1 := float(row[2])
		var shape: RID
		var xf := Transform3D(Basis(), Vector3(float(row[0]), (y0 + y1) * 0.5, float(row[3])))
		if at >= slabs.size() or float(row[5]) < 0.0:   # a trunk, a disc slab
			shape = PhysicsServer3D.cylinder_shape_create()
			PhysicsServer3D.shape_set_data(shape, {"radius": float(row[4]), "height": y1 - y0})
		else:
			shape = PhysicsServer3D.box_shape_create()
			PhysicsServer3D.shape_set_data(shape, Vector3(float(row[4]), (y1 - y0) * 0.5, float(row[5])))
			xf.basis = Basis(Vector3.UP, float(row[6]))
		PhysicsServer3D.body_add_shape(body, shape, xf)
		if until and at % 32 == 0 and Time.get_ticks_usec() > until:
			return
	if _raising.at == all:
		_raising.at = all + 1
		PhysicsServer3D.body_set_space(body, _space)
		if data.low:
			_low[key] = LowWalls.body(data.low, _space)
	while not data.shell.is_empty():
		if until and Time.get_ticks_usec() > until:
			return
		var mesh := PhysicsServer3D.concave_polygon_shape_create()
		PhysicsServer3D.shape_set_data(mesh, {"faces": data.shell.pop_back(), "backface_collision": true})
		var piece := PhysicsServer3D.body_create()
		PhysicsServer3D.body_set_mode(piece, PhysicsServer3D.BODY_MODE_STATIC)
		PhysicsServer3D.body_add_shape(piece, mesh)
		PhysicsServer3D.body_set_space(piece, _space)
		_city_shells.get_or_add(key, []).append(piece)
	_raising = {}
	_stats.col_loads += 1


func _drop_body(key: String) -> void:
	_queue_col.erase(key)
	if not _bodies.has(key):
		return
	if _raising.get("key") == key:
		_raising = {}
	for body: RID in [_bodies[key]] + ([_low[key]] if _low.has(key) else []) + _city_shells.get(key, []):
		_free_body(body)
	_bodies.erase(key)
	_low.erase(key)
	_city_shells.erase(key)
	_old_caps.erase(key)


# =================================================================================================================
# water placeholder, fallback light, debug camera
# =================================================================================================================

func _make_water() -> void:
	var pm := PlaneMesh.new()
	pm.size = Vector2(9000, 9000)
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.16, 0.48, 0.62, 0.78)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.roughness = 0.15
	m.metallic_specular = 0.6
	pm.material = m
	water_node = MeshInstance3D.new()
	water_node.name = "water_placeholder"
	water_node.mesh = pm
	water_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(water_node)


func _make_fallback_light() -> void:
	fallback_light = Node3D.new()
	fallback_light.name = "world_fallback_light"
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-52, -35, 0)
	sun.light_energy = 1.1
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 400.0
	fallback_light.add_child(sun)
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	var sm := ProceduralSkyMaterial.new()
	sm.sky_top_color = Color(0.36, 0.56, 0.86)
	sm.sky_horizon_color = Color(0.74, 0.84, 0.94)
	sm.ground_horizon_color = Color(0.74, 0.84, 0.94)
	sky.sky_material = sm
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.9
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.fog_enabled = true
	env.fog_light_color = Color(0.74, 0.82, 0.92)
	env.fog_density = 0.00018
	env.fog_aerial_perspective = 0.4
	var we := WorldEnvironment.new()
	we.environment = env
	fallback_light.add_child(we)
	root.add_child(fallback_light)


func _make_camera() -> void:
	camera = Camera3D.new()
	camera.name = "world_debug_camera"
	camera.near = 0.2
	camera.far = 7000.0
	camera.fov = float(G.params.get("fov", "50"))
	root.add_child(camera)
	var spec := str(G.params.get("cam", ""))
	var v := spec.split_floats(",")
	if v.size() >= 6:
		camera.look_at_from_position(Vector3(v[0], v[1], v[2]), Vector3(v[3], v[4], v[5]))
	else:
		var h := anchor("home")
		if h == Vector3.INF:
			h = Vector3.ZERO
		camera.look_at_from_position(h + Vector3(0, 30, 60), h)
	_yaw = camera.rotation.y
	_pitch = camera.rotation.x
	camera.current = true
	G.camera = camera


func _unhandled_input(e: InputEvent) -> void:
	if not _fly or camera == null:
		return
	if e is InputEventMouseButton and (e as InputEventMouseButton).button_index == MOUSE_BUTTON_RIGHT:
		_look = (e as InputEventMouseButton).pressed
	elif e is InputEventMouseMotion and _look:
		var mm := e as InputEventMouseMotion
		_yaw -= mm.relative.x * 0.004
		_pitch = clampf(_pitch - mm.relative.y * 0.004, -1.5, 1.5)
		camera.rotation = Vector3(_pitch, _yaw, 0)


func _fly_move(dt: float) -> void:
	var dir := Vector3.ZERO
	if Input.is_key_pressed(KEY_W): dir -= camera.global_basis.z
	if Input.is_key_pressed(KEY_S): dir += camera.global_basis.z
	if Input.is_key_pressed(KEY_A): dir -= camera.global_basis.x
	if Input.is_key_pressed(KEY_D): dir += camera.global_basis.x
	if Input.is_key_pressed(KEY_E): dir += Vector3.UP
	if Input.is_key_pressed(KEY_Q): dir -= Vector3.UP
	if dir == Vector3.ZERO:
		return
	var speed := 40.0 * (6.0 if Input.is_key_pressed(KEY_SHIFT) else 1.0)
	camera.global_position += dir.normalized() * speed * dt


## Quitting while chunks stream: finish every threaded load and worker task first (a load still running when the engine
## shuts down aborts the process on exit).
func _exit_tree() -> void:
	if landforms:
		landforms.join_build()
	botany.prepare(true)
	G.off("water:bodies", _grass_clear_refresh)
	if RenderingServer.frame_pre_draw.is_connected(_cast_pre_draw):
		RenderingServer.frame_pre_draw.disconnect(_cast_pre_draw)
	for path in _pending.keys():
		ResourceLoader.load_threaded_get(path)
	_pending.clear()
	for ck in _col_tasks:
		WorkerThreadPool.wait_for_task_completion(_col_tasks[ck])
	plots.join()
	for o: Dictionary in _outfits:
		_finish_task(o)
	for key in _kit_jobs:
		WorkerThreadPool.wait_for_task_completion(_kit_jobs[key][0])
	for k in _tiles:
		var t: Dictionary = _tiles[k]
		if t.task >= 0:
			WorkerThreadPool.wait_for_task_completion(t.task)
		if t.body.is_valid():
			_free_body(t.body)
	for key in _bodies.keys():
		_drop_body(key)


func room_exit(at: Vector3) -> Vector3:
	return _hearth.Contacts.threshold(_hearth.ROOMS, at)


## Check old save coordinates against the same fittings used by the lens.
func clear_room_spawn(player, at: Vector3) -> Vector3:
	if not _old_caps.is_empty() and player.body:
		at = _seat_on_rock(player, at)
	return _hearth.Contacts.recover(root, _hearth.ROOMS, player, at)


## Before these surfaces were fitted, a save could stand on a flat
## cylinder inside a peak or over a cleft. Place just those old positions
## on a nearby walkable facet. Keep the saved horizontal location if safe.
func _seat_on_rock(player, at: Vector3) -> Vector3:
	for row: Array in _old_caps.values():
		for cap: Vector4 in row:
			if absf(at.y - cap.y) > 0.06 or Vector2(at.x - cap.x, at.z - cap.z).length() > cap.w + player.radius:
				continue
			for ring in 9:
				for i in (12 if ring else 1):
					var angle := TAU * float(i) / 12.0
					var p := at + Vector3(sin(angle), 0.0, cos(angle)) * ring * 0.19
					var hit: Dictionary = player.ray(p + Vector3.UP * 1.9, p - Vector3.UP * 1.55)
					if hit.is_empty() or hit.normal.y < 0.79:
						continue
					var t: Transform3D = player.body.global_transform
					t.origin = hit.position + Vector3.UP * (0.012 + player.radius * (1.0 / hit.normal.y - 1.0))
					if not player.body.test_move(t, Vector3.ZERO, null, 0.001, true):
						return at if t.origin.distance_to(at) < 0.026 else t.origin
			return at
	return at
