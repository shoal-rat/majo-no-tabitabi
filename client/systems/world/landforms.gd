extends RefCounted
## Round 20's landforms (docs/systems/map-design.md): what the height patch cannot make, from data/map/landforms.json
## (tools/map/gen-map.mjs). Built once at load on a worker thread, attached on the main thread (poll / settle):
##   - rock: the Pillar Bay's towers, ridges, needles and knobs, the South Cliffs' stacks and arch, the stone bridge,
##     the floating isles: jointed, ledged, leaning columns and sweeps, drawn with the terrain's own material (so the
##     stratified rock, moss, snow, sea bed and the grass on flat tops are the ground's), near and far meshes per 160 m
##     group, trimesh colliders from the far mesh
##   - water: the falls (ribbon, spray puffs, foam pool: render/falls.gdshader), the brooks, the rock pools (tarn, the
##     isles' springs: water bodies), the bay's mist layers (render/mist.gdshader)
##   - flora: the bake's own tree and boulder prototypes in MultiMeshes: trees on tower tops and ledges, the forest
##     belt of the Frostwatch and the tepui's top wood (only where the patch made new ground), the lone waytree,
##     fallen blocks; trunks get colliders
## Nothing here runs per frame.

const Wonders := preload("res://systems/world/wonder_detail.gd")
const Crags := preload("res://systems/world/crags.gd")
const Dykes := preload("res://systems/world/dykes.gd")
const Skerries := preload("res://systems/world/skerries.gd")
const WAYTREE := "waytree"
const SQUARE := 160.0            # m: what lies within one is one draw (_squares)
const GROUP := 160.0
const NEAR := 560.0
const PINES := ["flora_pine1", "flora_pine2", "flora_pine3"]
const TINT := {
	"flora_pine1": Color(0.07, 0.181, 0.093), "flora_pine2": Color(0.07, 0.22, 0.136), "flora_pine3": Color(0.07, 0.22, 0.136),
	"flora_maple1": Color(0.44, 0.072, 0.13), "flora_maple2": Color(0.44, 0.072, 0.13), "flora_ginkgo1": Color(0.624, 0.386, 0.07),
	"flora_broad3": Color(0.171, 0.366, 0.084), "flora_broad2": Color(0.171, 0.366, 0.084), "flora_birch": Color(0.107, 0.296, 0.107),
	"flora_oak": Color(0.15, 0.33, 0.08),
}

var W
var MP
var L: Dictionary = {}
var root: Node3D
var ready_ok := false
var crag := false
var stats := {}
var _wonders: Wonders
var _crags: Array[Crags] = []
var _crag_task := -1
var _task := -1
var _q := "high"
# worker results
var _groups: Dictionary = {}     # Vector2i -> {near: [v, n, i], far: [v, n, i], faces: PackedVector3Array}
var _inst: Dictionary = {}       # proto -> PackedFloat32Array (stride 20)
var _cyls: Array = []            # [x, y0, y1, z, r]
var _water: Array = []           # [mode, arrays, params]
var _brinks := {}                 # outlet -> surveyed shared row
var _feet: Image
var _fixed: Dictionary = {}      # tower ids a bridge stands on (no fused columns there)
var _foam_v := PackedVector3Array()   # r21: the surf ring round every tower foot in the sea (falls.gdshader mode 4)
var _foam_uv := PackedVector2Array()
var _foam_i := PackedInt32Array()


## The pillars of the great walls, on worker threads while the rest of the world is set up. They need the ground, the paths
## and the districts, no more; and they are done (hewn) before the first plant is read, for none grows under them.
func hew(world, mp) -> void:
	W = world
	MP = mp
	L = mp.L
	var ways := Crags.kept(W)
	for k in Crags.WALLS.size():
		_crags.append(Crags.new(W, k, L.get("falls", []), ways))
	_crags.append(Dykes.new(W, L.get("falls", []), ways))
	_crag_task = WorkerThreadPool.add_group_task(func(k: int) -> void: _crags[k].build(), _crags.size())


func hewn() -> void:
	if _crag_task < 0:
		return
	WorkerThreadPool.wait_for_group_task_completion(_crag_task)
	_crag_task = -1
	var side := int(5120.0 / Crags.CELL)
	MP.rock.resize(side * side / 8)
	for c: Crags in _crags:
		for k in c.cells:
			MP.rock[k >> 3] |= 1 << (k & 7)


func setup(world, mp) -> void:
	W = world
	MP = mp
	L = mp.L
	_q = str(_game().quality.get("name", "high"))
	root = Node3D.new()
	root.name = "Landforms"
	W.root.add_child(root)
	_wonders = Wonders.new()
	_wonders.low = _q == "low"
	# Only replace the legacy ribbon if this bake includes its pool.
	for pool in world._pools:
		if pool.get("landmark") == "setpiece_crag_falls":
			crag = true
	_ground_look()
	if world._grass:
		for sn: Dictionary in L.get("snow", []):
			var limit := Vector4(sn.x,sn.z,sn.r,sn.line)
			for ring in world._grass.get_children():
				if ring is MultiMeshInstance3D and ring.material_override is ShaderMaterial:
					ring.material_override.set_shader_parameter("map_snow",limit)
	_task = WorkerThreadPool.add_task(_build)


## The G autoload, looked up (tools/map/bake.gd builds the landforms off-line, where there is none)
func _game():
	return (Engine.get_main_loop() as SceneTree).root.get_node_or_null("G")


## The terrain shader's round-20 terms: the Frostwatch's snow and each landform's rock tint.
func _ground_look() -> void:
	var skin: RefCounted = W.skin
	for sn: Dictionary in L.get("snow", []):
		skin.put("map_snow", Vector4(float(sn.x), float(sn.z), float(sn.r), float(sn.line)))
	if MP.snow:
		var sm: Dictionary = L.snow_mask
		skin.put("map_snow_tex", ImageTexture.create_from_image(MP.snow))
		skin.put("map_snow_rect", Vector4(float(sm.x0) - float(sm.step) * 0.5, float(sm.z0) - float(sm.step) * 0.5,
			1.0 / (float(sm.step) * MP.snow.get_width()), 1.0))
	var tp := PackedVector4Array()
	var tc := PackedVector3Array()
	var ts := PackedVector4Array()   # r21: the rock's style (drip streaks, flint bands, joints, green on ledges)
	for t: Dictionary in L.get("tint", []):
		if tp.size() < 4:
			tp.append(Vector4(float(t.x), float(t.z), float(t.r), float(t.get("scree", 0.0))))   # w: talus (r21)
			tc.append(Vector3(float(t.col[0]), float(t.col[1]), float(t.col[2])))
			var st: Array = t.get("style", [0.0, 0.0, 0.6, 0.4])
			ts.append(Vector4(float(st[0]), float(st[1]), float(st[2]), float(st[3])))
	var n := tp.size()
	while tp.size() < 4:
		tp.append(Vector4.ZERO)
		tc.append(Vector3.ONE)
		ts.append(Vector4(0.0, 0.0, 0.6, 0.4))
	skin.put("map_tint", tp)
	skin.put("map_tint_col", tc)
	skin.put("map_tint_style", ts)
	var wet := PackedVector4Array()   # r21: the rock each fall runs down
	for f: Dictionary in L.get("falls", []):
		if wet.size() < 6:
			wet.append(Vector4(float(f.top[0]), float(f.top[2]), float(f.w) * 0.9 + 4.0, float(f.top[1])))
	skin.put("map_wet_n", wet.size())
	while wet.size() < 6:
		wet.append(Vector4.ZERO)
	skin.put("map_wet", wet)
	skin.put("map_tint_n", n)
	# the dry holes in the cloud deck (render/look.gdshaderinc mv_map_dry_cut)
	var dry: Array = L.get("dry", [])
	for k in 2:
		var d: Dictionary = dry[k] if k < dry.size() else {}
		RenderingServer.global_shader_parameter_set("mv_map_dry_" + "ab"[k],
			Vector4(float(d.get("x", 0.0)), float(d.get("z", 0.0)), float(d.get("r", 1.0)), float(d.get("cut", 0.0))))


func poll() -> void:
	if not ready_ok and _task >= 0 and WorkerThreadPool.is_task_completed(_task):
		settle()


func settle() -> void:
	if ready_ok or _task < 0:
		return
	join_build()
	_attach()
	ready_ok = true


# The worker samples the world's height arrays. During an early quit only
# join it. Attaching its meshes to a departing scene would be unsafe.
func join_build() -> void:
	if _task >= 0:
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1
	hewn()


# =================================================================================================================
# worker: geometry
# =================================================================================================================

func _build() -> void:
	var t0 := Time.get_ticks_msec()
	var nz := FastNoiseLite.new()
	nz.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	nz.frequency = 1.0
	nz.fractal_type = FastNoiseLite.FRACTAL_FBM
	nz.fractal_octaves = 3
	for b: Dictionary in L.get("bridges", []):
		_fixed[str(b.get("ta", ""))] = true
		_fixed[str(b.get("tb", ""))] = true
	for t: Dictionary in L.get("towers", []) + Skerries.towers():
		_tower(t, nz)
	for b: Dictionary in L.get("bridges", []):
		_bridge(b, nz)
	for a: Dictionary in L.get("arches", []):
		_arch(a, nz)
	for i: Dictionary in L.get("isles", []):
		_isle(i, nz)
	for f: Dictionary in L.get("falls", []):
		_fall(f)
	if crag:
		# Lip and pool measured from wm2 and water.json. Keep the drop
		# between the two wet ribs, then fan into the existing pool.
		_fall({"id": "crag_falls", "top": [-299.98,115.42,-759.77], "bottom": [-299.63,85.634,-754.86],
			"w": 4.25, "out": [0.06976,0.99756], "spray": 2, "breakup": 0.51,
			"strands": [[0.0,1.0], [-1.83,0.34,0.19], [2.04,0.24,0.12]]})
	for run: Dictionary in MP.streams.runs:
		_channel(run.site, run.samples, _brinks.get(run.outlet, PackedVector3Array()))
	_brinks.clear()
	for s: Dictionary in L.get("surf", []):
		_surf(s)
	for z: Dictionary in L.get("flora", []):
		_forest(z)
	for tr: Dictionary in L.get("trees", []):
		var rng := RandomNumberGenerator.new()
		rng.seed = int(tr.get("seed", 1))
		var x := float(tr.x)
		var z := float(tr.z)
		var pid := "flora_broad3" if str(tr.get("kind", "")) == "broadleaf" else "flora_pine1"
		var landmark: bool = tr.get("id") == WAYTREE and pid == "flora_broad3"
		# Visibility uses the entire instance group's centre. Keep the
		# distant waytree out of the scattered broadleaf group's bounds.
		# The offline bake still expects prototype keys in its instance map.
		_tree(WAYTREE if landmark and _wonders else pid, Vector3(x, W.height_at(x,z) - 0.3, z),
			float(tr.get("scale",2.0)), rng, 0.0, Color(0.67,0.217,0.296) if landmark else Color(0.2,0.38,0.09),
			Vector2.ZERO, false, float(tr.get("height_scale", tr.get("scale", 2.0))))
	for b in L.get("boulders", []):
		var rng := RandomNumberGenerator.new()
		rng.seed = int(b[3])
		var x := float(b[0])
		var z := float(b[1])
		_rock(Vector3(x, W.height_at(x, z), z), float(b[2]), rng)
	for m: Dictionary in L.get("mist", []):
		_mist_map(m)
	if not _foam_v.is_empty():
		_water.append([4, _arrays(_foam_v, _foam_uv, PackedColorArray(), _foam_i), {}])
	if _wonders:
		_wonders.ground(W, L)
	stats["build_ms"] = Time.get_ticks_msec() - t0


func _group(x: float, z: float) -> Dictionary:
	var k := Vector2i(floori(x / GROUP), floori(z / GROUP))
	if not _groups.has(k):
		_groups[k] = {"near": [PackedVector3Array(), PackedVector3Array(), PackedInt32Array(), PackedColorArray()],
			"far": [PackedVector3Array(), PackedVector3Array(), PackedInt32Array(), PackedColorArray()], "faces": PackedVector3Array(), "at": Vector3(x, 0, z)}
	return _groups[k]


## Quads between consecutive rings of one strip (all rings the same size), normals smooth inside the strip.
## closed: the rings wrap round. paint(vertex) -> Color: the terrain shader's v_col (r 0 = hanging roots, g 1 - weathered
## top); white without it. up: how far the normals lean to the sky (turf that lies over its edge).
func _strip(acc: Array, rings: Array, closed: bool, fg: Dictionary = {}, paint := Callable(), up := 0.0) -> void:
	if rings.size() < 2:
		return
	var v: PackedVector3Array = acc[0]
	var n: PackedVector3Array = acc[1]
	var idx: PackedInt32Array = acc[2]
	var cl: PackedColorArray = acc[3]
	for r: PackedVector3Array in rings:
		for p: Vector3 in r:
			cl.append((paint.call(p) as Color) * STONE if paint.is_valid() else STONE)
	var faces := fg.has("faces")
	var fc: PackedVector3Array = fg["faces"] if faces else PackedVector3Array()
	var m: int = (rings[0] as PackedVector3Array).size()
	var o := v.size()
	for r: PackedVector3Array in rings:
		v.append_array(r)
	var nn := PackedVector3Array()
	nn.resize(m * rings.size())
	var cols := m if closed else m - 1
	for b in rings.size() - 1:
		for a in cols:
			var a1 := (a + 1) % m
			var k00 := b * m + a
			var k01 := b * m + a1
			var k10 := (b + 1) * m + a
			var k11 := (b + 1) * m + a1
			# Godot's front face: (c - a) x (b - a) points out; rings run with the angle, strips upward / inward
			for tri: Array in [[k00, k01, k10], [k01, k11, k10]]:
				var p0: Vector3 = v[o + tri[0]]
				var p1: Vector3 = v[o + tri[1]]
				var p2: Vector3 = v[o + tri[2]]
				var fn := (p2 - p0).cross(p1 - p0)
				nn[tri[0]] += fn
				nn[tri[1]] += fn
				nn[tri[2]] += fn
				idx.append(o + tri[0])
				idx.append(o + tri[1])
				idx.append(o + tri[2])
				if faces:
					fc.append(p0)
					fc.append(p1)
					fc.append(p2)
	for k in nn.size():
		n.append((nn[k].normalized() + Vector3.UP * up).normalized() if nn[k].length_squared() > 1e-12 else Vector3.UP)


# v_col.b for the terrain shader: 1 = the ground's own tiles (they carry no colours), 0.5 = a landform's mesh, 0.25 = its
# ledge narrower than 3 m, which holds turf only in clumps, 0 = an outcrop (wonder_mesh.gd), bare all over
const STONE := Color(1.0, 1.0, 0.5, 1.0)
const SHELF := Color(1.0, 1.0, 0.25, 1.0)


## The rock's own strip between consecutive rings: every quad is one flat face with edges round it, and a bent
## quad breaks into two along the diagonal that stands out. Same winding and paint as _strip. along: the rings follow each
## other along a path, not up a wall, and a ledge is as wide as the step within its ring.
func _hewn(acc: Array, rings: Array, fg: Dictionary = {}, paint := Callable(), closed := true, along := false) -> void:
	var v: PackedVector3Array = acc[0]
	var n: PackedVector3Array = acc[1]
	var idx: PackedInt32Array = acc[2]
	var cl: PackedColorArray = acc[3]
	var fc: PackedVector3Array = fg.get("faces", PackedVector3Array())
	for b in rings.size() - 1:
		var lo: PackedVector3Array = rings[b]
		var hi: PackedVector3Array = rings[b + 1]
		for a in lo.size() if closed else lo.size() - 1:
			var a1 := (a + 1) % lo.size()
			var q := PackedVector3Array([lo[a], lo[a1], hi[a], hi[a1]])
			var n0 := (q[2] - q[0]).cross(q[1] - q[0])
			var t := PackedInt32Array([0, 1, 2, 1, 3, 2]) if (q[3] - q[0]).dot(n0) <= 0.0 else PackedInt32Array([0, 1, 3, 0, 3, 2])
			var na := (q[t[2]] - q[t[0]]).cross(q[t[1]] - q[t[0]])
			var nb := (q[t[5]] - q[t[3]]).cross(q[t[4]] - q[t[3]])
			var a0 := na.length()
			var b0 := nb.length()
			var o := v.size()
			var deep := (lo[a1] if along else hi[a]) - lo[a]
			var tone := SHELF if (na + nb).y > 0.6 * (a0 + b0) and Vector2(deep.x, deep.z).length() < 3.0 else STONE
			if a0 < 1e-3 or b0 < 1e-3:   # a triangle, or nothing
				if maxf(a0, b0) < 1e-3:
					continue
				t = t.slice(0, 3) if a0 > b0 else t.slice(3, 6)
				for k in t:
					v.append(q[k])
					n.append((na if a0 > b0 else nb).normalized())
					cl.append((paint.call(q[k]) as Color) * tone if paint.is_valid() else tone)
				idx.append_array([o, o + 1, o + 2])
			elif na.dot(nb) > 0.955 * a0 * b0:
				na = (na + nb).normalized()
				for k in 4:
					v.append(q[k])
					n.append(na)
					cl.append((paint.call(q[k]) as Color) * tone if paint.is_valid() else tone)
				for k in t:
					idx.append(o + k)
			else:
				for k in 6:
					v.append(q[t[k]])
					n.append((na if k < 3 else nb).normalized())
					cl.append((paint.call(q[t[k]]) as Color) * tone if paint.is_valid() else tone)
					idx.append(o + k)
			if not fg.is_empty():
				for k in t:
					fc.append(q[k])


## n points along a ring, on its straight sides: what grows on a hewn wall is placed by these.
static func _even(ring: PackedVector3Array, n: int) -> PackedVector3Array:
	var out := PackedVector3Array()
	out.resize(n)
	for i in n:
		var u := float(i) * ring.size() / n
		out[i] = ring[int(u)].lerp(ring[(int(u) + 1) % ring.size()], u - int(u))
	return out


## How far the ring's side stands from c along the angle a.
static func _edge(ring: PackedVector3Array, c: Vector3, a: float) -> float:
	var d := Vector2.from_angle(a)
	var at := Vector2(c.x, c.z)
	for i in ring.size():
		var p := Vector2(ring[i].x, ring[i].z) - at
		var q := Vector2(ring[(i + 1) % ring.size()].x, ring[(i + 1) % ring.size()].z) - at
		if d.cross(p) <= 0.0 and d.cross(q) > 0.0:
			return p.cross(q) / maxf(d.cross(q - p), 1e-4)
	return 0.0


## A tower / stack / knob, lofted as one surface from the water to the cap (no stacked drums): a plan of a few straight
## sides with their corners, a break on the long ones and deep V joints that wander a little, kept the whole height; beds
## of varied thickness, each one a block with its own setback and its own turn of every corner, so no two faces lie in
## one plane; shelves where a slab has fallen from one side (the face steps back above: ledges for clinging trees) and
## undercuts under an overhanging lip; taper, lean, a wave notch at the waterline, a turf cap hanging over the rim.
## The silhouettes (Wulingyuan, Ha Long): a profile per tower (column with shoulders, cone, bottle with a waist, needle),
## a crown split by a cleft, buttresses leaning on one side up to a ledge, an overhanging crown lip over an undercut, and
## smaller columns fused to the bigger towers in pairs and triples.
func _tower(t: Dictionary, nz: FastNoiseLite) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = int(t.seed)
	var kind := str(t.kind)
	var base := float(t.base)
	var top := float(t.top)
	var r := float(t.r)
	var hgt := top - base
	var taper := float(t.get("taper", 0.7))
	var lean := Vector2(float(t.lean[0]), float(t.lean[1])) if t.get("lean") is Array else Vector2.ZERO
	if kind == "stack" and lean == Vector2.ZERO:
		lean = Vector2.from_angle(rng.randf() * TAU) * rng.randf_range(0.0, 0.06)
	var sides := int(t.get("sides", 7))
	var x := float(t.x)
	var z := float(t.z)
	var k0 := rng.randi_range(4, 7) if kind == "karst" else (rng.randi_range(5, 8) if kind == "stack" else maxi(4, sides + rng.randi_range(-1, 1)))
	var poly: Array = []
	var pv := 0.26 if kind == "stack" else 0.2   # the sea stacks: a ragged plan, buttresses and bays
	for i in k0:
		poly.append([TAU * (i + rng.randf_range(-0.32, 0.32)) / k0, rng.randf_range(1.0 - pv, 1.0 + pv)])
	var joints: Array = []
	for i in (rng.randi_range(3, 6) if kind == "karst" else rng.randi_range(1, 3)):
		joints.append([rng.randf() * TAU, rng.randf_range(0.05, 0.11), rng.randf_range(0.14, 0.3) if kind == "karst" else rng.randf_range(0.06, 0.16),
			rng.randf_range(9.0, 30.0)])
	var shelves: Array = []
	var n_sh := 0
	match kind:
		"karst": n_sh = rng.randi_range(1, 2 + int(hgt / 70.0)) if hgt > 30.0 else rng.randi_range(0, 1)
		"stack": n_sh = rng.randi_range(0, 2)
	for i in n_sh:
		shelves.append({"y": base + hgt * rng.randf_range(0.22, 0.86), "a": rng.randf() * TAU, "w": rng.randf_range(0.5, 1.4),
			"d": rng.randf_range(0.12, 0.28), "over": rng.randf() < 0.3})
	var beds: Array = []
	var yb := base - 2.0
	while yb < top:
		var th := rng.randf_range(1.6, 7.5) if kind == "stack" else rng.randf_range(5.0, 26.0)
		beds.append([yb, yb + th, rng.randf()])
		yb += th
	var spec := {"poly": poly, "joints": joints, "shelves": shelves, "beds": beds, "rot": rng.randf() * TAU,
		"bed_k": 0.11 if kind == "stack" else 0.055, "id": float(int(t.seed) % 977)}
	# r21: the silhouette, from a second stream (the r20 draws above and the trees below keep theirs)
	var r2 := RandomNumberGenerator.new()
	r2.seed = int(t.seed) * 31 + 7
	var tall := kind == "karst" and not t.has("spire")
	if kind != "knob":
		spec["flat"] = true
		var u := r2.randf()
		spec["shape"] = (0 if u < 0.34 else (1 if u < 0.62 else (2 if u < 0.84 else 3))) if tall else ((1 if u < 0.5 else 3) if t.has("spire") else (0 if u < 0.5 else 2))
		spec["base"] = base
		spec["waist"] = r2.randf_range(0.08, 0.2)
		if tall and r2.randf() < 0.5:   # a face broken by more joints
			var more := r2.randi_range(7, 15) / 4
			var deep := r2.randf_range(0.06, 0.13)
			var at := r2.randf() * TAU
			for i in more:
				joints.append([at + TAU * i / more, 0.08, deep, 23.0 + i * 9.0])
		if (tall or kind == "stack") and hgt > 40.0 and r > 4.5 and r2.randf() < 0.38:   # a crown split by a cleft
			spec["split"] = [r2.randf() * TAU, top - hgt * r2.randf_range(0.14, 0.34), r2.randf_range(0.72, 0.88), r2.randf_range(0.17, 0.27)]
		if tall and r2.randf() < 0.3:   # an overhanging crown lip over an undercut (Ha Long)
			spec["flare"] = [r2.randf_range(0.08, 0.16), clampf(r2.randf_range(5.0, 11.0) / hgt, 0.04, 0.16)]
		var butt: Array = []
		if tall and r > 7.0:
			for i in r2.randi_range(0, 3):   # buttresses leaning on the tower up to a ledge
				butt.append([r2.randf() * TAU, r2.randf_range(0.22, 0.42), r2.randf_range(0.22, 0.5), base + hgt * r2.randf_range(0.22, 0.6)])
		spec["butt"] = butt
		_norm(spec)
	var g := _group(x, z)
	# the weathered crown: the top fifth of the wall bleaches paler (terrain shader v_col.g)
	var paint := func(p: Vector3) -> Color:
		return Color(1.0, 1.0 - 0.85 * smoothstep(top - maxf(hgt * 0.2, 6.0), top + 1.0, p.y), 1.0, 1.0)
	var turns := _turns(spec, 0.55 if r > 6.0 and _q != "low" else 0.8)
	var rings: Array = []
	for yy: float in _levels(spec, base, top, kind):
		rings.append(_ring(x, z, yy, base, hgt, r, taper, lean, kind, spec, turns, nz))
	_hewn(g.near, rings, g, paint)
	# from afar the same block without its joints and half its beds
	var keep := PackedInt32Array()
	for k in turns.size():
		if turns[k].y == 0.0:
			keep.append(k)
	var afar: Array = []
	for i in rings.size():
		if i % 2 == 0 or i == rings.size() - 1:
			var row := PackedVector3Array()
			for k in keep:
				row.append(rings[i][k])
			afar.append(row)
	_hewn(g.far, afar, {}, paint)
	# the cap: a low uneven dome of grass, its turf torn along the rim, hanging over it here more, there less
	var last: PackedVector3Array = rings[rings.size() - 1]
	var c := _centre(x, z, top, base, hgt, lean)
	var capH := clampf(r * 0.12, 0.8, 4.0) if kind != "knob" else clampf(r * 0.08, 0.6, 2.5)
	var brow := clampf(r * 0.05, 0.12, 0.5)
	var rt := r * _prof(top, base, hgt, taper, kind, spec)
	var fray := RandomNumberGenerator.new()
	fray.seed = int(t.seed) * 17 + 3
	if t.has("bald"):       # (a needle: nothing but stone, broken off slantwise)
		var way := Vector2.from_angle(fray.randf() * TAU) * fray.randf_range(0.5, 1.1)
		for lod in 2:
			var from: PackedVector3Array = last if lod == 0 else afar[afar.size() - 1]
			var head: Array = [from, PackedVector3Array(), PackedVector3Array()]
			for q in from:
				var o := Vector2(q.x - c.x, q.z - c.z)
				head[1].append(Vector3(c.x + o.x * 0.72, q.y + 0.35 * rt + 0.6 * o.dot(way), c.z + o.y * 0.72))
				head[2].append(Vector3(c.x + way.x * 0.3 * rt, q.y + 0.95 * rt, c.z + way.y * 0.3 * rt))
			_hewn(g.near if lod == 0 else g.far, head, g if lod == 0 else {}, paint)
	for lod in 0 if t.has("bald") else 2:
		var cap: Array = []
		var rim: PackedVector3Array = afar[afar.size() - 1]
		if lod == 0:
			rim = _even(last, last.size() * (clampi(roundi(TAU * rt / 1.4 / last.size()), 1, 60 / last.size() + 1) if _q != "low" else 1))
		for f: Array in [[-0.5, 1.0], [0.12, 1.0], [0.62, 0.55], [1.0, 0.0]]:
			var ring := PackedVector3Array()
			for i in rim.size():
				var out := (rim[i] - c) * Vector3(1, 0, 1)
				var torn := fray.randf() if f[0] < 0.0 else 0.5
				var q := c + out * float(f[1]) + out.normalized() * (brow * (0.4 + 1.2 * torn) if f[0] < 0.0 else (brow * 0.6 if f[1] == 1.0 else 0.0))
				q.y = top + (capH * float(f[0]) if f[0] > 0.0 else -brow * (0.7 + 4.0 * torn * torn)) + (nz.get_noise_2d(q.x * 0.3, q.z * 0.3) * 0.6 if f[1] > 0.0 else 0.0)
				ring.append(q)
			cap.append(ring)
		_strip(g.near if lod == 0 else g.far, cap, true, g if lod == 0 else {}, Callable(), 1.4)
		if lod == 0 and _wonders and not t.has("plain"):      # (the wonders' own small forms: a draw or two each)
			var rows: Array = []
			for i in rings.size():
				if i % maxi(1, rings.size() / 9) == 0 or absf(rings[i][0].y) < 1.5:
					rows.append(_even(rings[i], clampi(int(r * 1.4) + 12, 14, 44)))
			_wonders.tower(t, rows, [_even(cap[1], 40), _even(cap[2], 40)])
	# trees: on the cap, and clinging to the shelves
	var nt := int(t.get("trees", 1))
	if kind == "karst" and rt > 3.0:
		nt = maxi(nt, 2) + mini(int(rt * rt / 24.0), 16)   # the tops are crowded with pines (Zhangjiajie)
	for i in nt:
		var a := rng.randf() * TAU
		var d := sqrt(rng.randf()) * rt * 0.72
		var pid := _pick(rng, (bool(t.get("autumn", false)) and i == 0) or rng.randf() < 0.12)
		var sc := rng.randf_range(0.6, 1.35) * clampf(rt / 6.0, 0.6, 1.3)
		d = minf(d, _edge(last, c, a) * 0.82)   # within the crown's own plan, off the cleft
		_tree(pid, Vector3(c.x + cos(a) * d, top + 0.3, c.z + sin(a) * d), sc, rng, 0.08, Color())
	# a broken crown: a few small spires stand on the bigger tops
	if kind == "karst" and rt > 4.5 and not t.has("spire"):
		for i in rng.randi_range(1, 3):
			var a := rng.randf() * TAU
			var d := sqrt(rng.randf()) * rt * 0.5
			var rs := rt * rng.randf_range(0.16, 0.3)
			_tower({"kind": "karst", "x": c.x + cos(a) * d, "z": c.z + sin(a) * d, "base": top - 1.0,
				"top": top + rng.randf_range(4.0, 13.0) * clampf(rt / 8.0, 0.6, 1.6), "r": rs, "taper": rng.randf_range(0.4, 0.65),
				"sides": 5, "seed": int(t.seed) * 7 + i, "trees": 1, "spire": true}, nz)
	for sh: Dictionary in shelves:
		if bool(sh.over):
			continue
		var ysh := float(sh.y)
		var cl := _centre(x, z, ysh, base, hgt, lean)
		var R := r * _prof(ysh, base, hgt, taper, kind, spec)
		var under := _ring(x, z, ysh - 0.15, base, hgt, r, taper, lean, kind, spec, turns, nz)
		var above := _ring(x, z, ysh + 0.15, base, hgt, r, taper, lean, kind, spec, turns, nz)
		for i in rng.randi_range(1, 3 if R * float(sh.d) < 3.0 else 5):
			var a := float(sh.a) + rng.randf_range(-0.45, 0.45) * float(sh.w)
			var outer := _edge(under, cl, a)
			var inner := _edge(above, cl, a)
			if outer - inner < 1.0:
				continue
			var d := lerpf(inner, outer, rng.randf_range(0.3, 0.6))
			_tree(_pick(rng, rng.randf() < 0.35), Vector3(cl.x + cos(a) * d, ysh - 0.25, cl.z + sin(a) * d), rng.randf_range(0.5, 1.0) * clampf(R / 14.0, 0.7, 1.3),
				rng, 0.22, Color(), Vector2(cos(a), sin(a)))
	# r21: the surf round the foot (the waves break on every tower standing in the sea)
	if base < -0.5 and top > 1.5:
		_foot_foam(_even(_ring(x, z, 0.4, base, hgt, r, taper, lean, kind, spec, turns, nz), clampi(int(r * 1.2) + 14, 16, 48)), Vector2(x, z), 3.0 + r * 0.12)
	# r21: trees on the buttresses' ledges
	for b: Array in spec.get("butt", []):
		var yy := float(b[3]) - (float(b[3]) - base) * 0.1
		var cl := _centre(x, z, yy, base, hgt, lean)
		var R := r * _prof(yy, base, hgt, taper, kind, spec)
		var row := _ring(x, z, yy, base, hgt, r, taper, lean, kind, spec, turns, nz)
		for i in r2.randi_range(1, 2):
			var a := float(b[0]) + r2.randf_range(-0.5, 0.5) * float(b[1])
			var d := _edge(row, cl, a) * r2.randf_range(0.82, 0.92)
			_tree(_pick(r2, r2.randf() < 0.3), Vector3(cl.x + cos(a) * d, yy - 0.4, cl.z + sin(a) * d), r2.randf_range(0.55, 1.0) * clampf(R / 12.0, 0.7, 1.3),
				r2, 0.18, Color(), Vector2(cos(a), sin(a)))
	# r21: smaller columns fused to the bigger towers in pairs and triples (not where a bridge or an isle needs the air)
	if tall and not t.has("partner") and not t.has("ridge") and r > 6.0 and hgt > 50.0 and not _fixed.has(str(t.get("id", ""))) and r2.randf() < 0.42:
		for i in (2 if r2.randf() < 0.35 else 1):
			var a := r2.randf() * TAU
			var rp := r * r2.randf_range(0.42, 0.62)
			var d := r * r2.randf_range(0.55, 0.78)
			var px := x + cos(a) * d
			var pz := z + sin(a) * d
			var tp := base + hgt * r2.randf_range(0.42, 0.82)
			var clear := true
			for il: Dictionary in L.get("isles", []):
				if Vector2(px - float(il.x), pz - float(il.z)).length() < float(il.r) + rp + 12.0 and tp > float(il.y) - float(il.depth) - 14.0:
					clear = false
			if clear:
				_tower({"kind": "karst", "x": px, "z": pz, "base": base, "top": tp, "r": rp, "taper": r2.randf_range(0.5, 0.8),
					"lean": [lean.x, lean.y], "sides": 6, "seed": int(t.seed) * 13 + i * 101, "trees": 1, "partner": true,
					"autumn": r2.randf() < 0.3}, nz)
	# talus at the foot: a few fallen blocks just awash
	if kind != "knob" and not t.has("spire") and not t.has("partner"):
		for i in rng.randi_range(1, 2 + int(r / 6.0)):
			var a := rng.randf() * TAU
			var d := r * rng.randf_range(0.95, 1.35) + rng.randf_range(0.0, 3.0)
			var px := x + cos(a) * d
			var pz := z + sin(a) * d
			_rock(Vector3(px, maxf(W.height_at(px, pz), -0.8), pz), rng.randf_range(0.8, 2.6) * clampf(r / 8.0, 0.6, 1.5), rng)


## A ring of surf on the sea round a foot: from just inside the rock (u = 1 in the shader) out w metres (u = 0).
func _foot_foam(ring: PackedVector3Array, c: Vector2, w: float) -> void:
	var o := _foam_v.size()
	var n := ring.size()
	var along := 0.0
	for k in n + 1:
		var p := ring[k % n]
		var d := Vector2(p.x - c.x, p.z - c.y).normalized()
		var pin := Vector3(p.x - d.x * 0.6, 0.05, p.z - d.y * 0.6)
		if k > 0:
			along += pin.distance_to(_foam_v[_foam_v.size() - 2])
		_foam_v.append(pin)
		_foam_uv.append(Vector2(0.0, along))
		_foam_v.append(Vector3(p.x + d.x * w, 0.05, p.z + d.y * w))
		_foam_uv.append(Vector2(1.0, along))
	for k in n:
		var a := o + k * 2
		_foam_i.append_array([a, a + 2, a + 1, a + 1, a + 2, a + 3])


## The radius profile up the tower (0 = foot .. 1 = top): shape 0 a column with rounded shoulders, 1 a cone, 2 a
## bottle (a waist, the crown wider again), 3 a needle; a flared crown lip over an undercut on top of any.
func _prof(y: float, base: float, hgt: float, taper: float, kind: String, spec := {}) -> float:
	var yn := clampf((y - base) / hgt, 0.0, 1.0)
	if kind == "knob":
		return maxf(pow(maxf(1.0 - pow(yn, 2.6), 0.0), 0.5), 0.22)
	var p := lerpf(1.0, taper, pow(yn, 1.3))
	match int(spec.get("shape", 1)):
		0: p = lerpf(1.0, lerpf(1.0, taper, 0.5), yn) * lerpf(1.0, 0.82, smoothstep(0.8, 1.0, yn))
		2: p = lerpf(1.0, taper, pow(yn, 1.3)) * (1.0 - float(spec.get("waist", 0.12)) * sin(PI * clampf((yn - 0.12) / 0.62, 0.0, 1.0)))
		3: p = lerpf(1.0, taper * 0.62, pow(yn, 0.85))
	if spec.has("flare"):
		var fl: Array = spec.flare
		var fh := float(fl[1])
		p *= 1.0 + float(fl[0]) * smoothstep(1.0 - fh * 1.15, 1.0 - fh * 0.55, yn) - float(fl[0]) * 1.1 * exp(-pow((yn - (1.0 - fh * 1.35)) / (fh * 0.45), 2.0))
	return p


func _centre(x: float, z: float, y: float, base: float, hgt: float, lean: Vector2) -> Vector3:
	var yn := clampf((y - base) / hgt, 0.0, 1.0)
	var off := lean * (y - base) * sqrt(yn)
	return Vector3(x + off.x, y, z + off.y)


## The tower's radius multiplier at angle th and height y: plan, joints, shelves and undercuts, cleft, buttresses, bulges.
func _rad(th: float, y: float, x: float, z: float, R: float, kind: String, spec: Dictionary, nz: FastNoiseLite) -> float:
	var poly: Array = spec.poly
	var la := fposmod(th - float(spec.rot), TAU)
	var rr := 1.0
	for i in poly.size():
		var a0: float = poly[i][0]
		var a1: float = poly[(i + 1) % poly.size()][0] + (TAU if i + 1 == poly.size() else 0.0)
		var lx := la if la >= a0 else la + TAU
		if lx >= a0 and lx < a1:
			var f := (lx - a0) / (a1 - a0)
			var q0 := float(poly[i][1])
			var q1 := float(poly[(i + 1) % poly.size()][1])
			if spec.has("flat"):   # a straight face between the corners (polar line), a little hollowed
				var A := a1 - a0
				rr = q0 * q1 * sin(A) / maxf(q0 * sin(lx - a0) + q1 * sin(A - (lx - a0)), 1e-4) / float(spec.get("norm", 1.0))
				rr *= 1.0 - 0.03 * sin(PI * f)
			else:
				rr = lerpf(q0, q1, f)
				rr *= 1.0 - 0.06 * sin(PI * f)   # a face sags a little between its corners
			break
	for j: Array in spec.joints:
		var d := absf(angle_difference(th, float(j[0]) + 0.07 * sin(y / float(j[3]))))
		rr *= 1.0 - float(j[2]) * exp(-pow(d / float(j[1]), 2.0))
	for sh: Dictionary in spec.shelves:
		var d := absf(angle_difference(th, float(sh.a)))
		var sect := 1.0 - smoothstep(float(sh.w) * 0.55, float(sh.w), d)
		if sect <= 0.0:
			continue
		var ysh := float(sh.y)
		if bool(sh.over):   # an undercut under an overhanging lip
			rr *= 1.0 - float(sh.d) * sect * smoothstep(ysh - 18.0, ysh - 8.0, y) * (1.0 - smoothstep(ysh - 1.2, ysh, y))
		else:   # the face steps back above the shelf
			rr *= 1.0 - float(sh.d) * sect * smoothstep(ysh - 0.1, ysh + 0.1, y)
	if spec.has("split"):   # a cleft through the crown from both sides
		var sp: Array = spec.split
		var d := absf(angle_difference(th, float(sp[0]) + 0.04 * sin(y / 9.0)))
		d = minf(d, PI - d)
		rr *= 1.0 - float(sp[2]) * smoothstep(float(sp[1]), float(sp[1]) + 7.0, y) * exp(-pow(d / float(sp[3]), 2.0))
	for b: Array in spec.get("butt", []):   # a buttress leaning on one side, its top sloping back into the face
		var d := absf(angle_difference(th, float(b[0])))
		var yt := float(b[3])
		rr *= 1.0 + float(b[2]) * (1.0 - smoothstep(yt - (yt - float(spec.base)) * 0.3, yt, y)) * exp(-pow(d / float(b[1]), 2.0))
	var px := x + cos(th) * R
	var pz := z + sin(th) * R
	rr *= 1.0 + 0.14 * nz.get_noise_3d(px * 0.05, y * 0.02, pz * 0.05) + 0.045 * nz.get_noise_3d(px * 0.42, y * 0.035, pz * 0.42)
	return rr


## The flat plan's mean radius (straight faces sit inside the corners): divided out so the tower keeps its size.
func _norm(spec: Dictionary) -> void:
	var poly: Array = spec.poly
	var acc := 0.0
	for k in 64:
		var la := TAU * (k + 0.5) / 64.0
		for i in poly.size():
			var a0: float = poly[i][0]
			var a1: float = poly[(i + 1) % poly.size()][0] + (TAU if i + 1 == poly.size() else 0.0)
			var lx := la if la >= a0 else la + TAU
			if lx >= a0 and lx < a1:
				var q0 := float(poly[i][1])
				var q1 := float(poly[(i + 1) % poly.size()][1])
				var A := a1 - a0
				acc += q0 * q1 * sin(A) / maxf(q0 * sin(lx - a0) + q1 * sin(A - (lx - a0)), 1e-4)
				break
	spec["norm"] = maxf(acc / 64.0, 0.5)


## The plan's turning points round the tower, x = angle, y = the length (m) in which a joint's point wanders (0: a corner
## or a break of a face, which the far mesh keeps too). No gap wider than `wide` rad.
func _turns(spec: Dictionary, wide: float) -> PackedVector2Array:
	var at: Array = []
	for j: Array in spec.joints:
		for e: float in [-1.7, 0.0, 1.7]:
			at.append(Vector2(fposmod(float(j[0]) + e * float(j[1]), TAU), float(j[3])))
	var plain: Array = []
	for p: Array in spec.poly:
		plain.append(float(p[0]) + float(spec.rot))
	for sh: Dictionary in spec.shelves:
		plain.append_array([float(sh.a) - float(sh.w) * 0.8, float(sh.a) + float(sh.w) * 0.8])
	for b: Array in spec.get("butt", []):
		plain.append_array([float(b[0]) - float(b[1]) * 1.5, float(b[0]), float(b[0]) + float(b[1]) * 1.5])
	if spec.has("split"):
		for e: float in [-1.8, 0.0, 1.8]:
			for half: float in [0.0, PI]:
				plain.append(float(spec.split[0]) + half + e * float(spec.split[3]))
	for a: float in plain:
		var free := true
		for q: Vector2 in at:
			free = free and absf(angle_difference(a, q.x)) > 0.14
		if free:
			at.append(Vector2(fposmod(a, TAU), 0.0))
	at.sort_custom(func(a: Vector2, b: Vector2) -> bool: return a.x < b.x)
	var out := PackedVector2Array()
	for i in at.size():
		var a: Vector2 = at[i]
		var gap := fposmod(at[(i + 1) % at.size()].x - a.x, TAU)
		out.append(a)
		var n := ceili(gap / wide)
		for k in range(1, n):   # uneven parts
			out.append(Vector2(a.x + gap * (k + 0.24 * sin(a.x * 9.0 + k)) / n, 0.0))
	return out


## The heights of its rings: the beds' ends in pairs, the shelves' and undercuts' edges, the buttresses' tops, the crown
## lip, the wave notch; no plain wall longer than a seventh of the height or 14 m.
func _levels(spec: Dictionary, base: float, top: float, kind: String) -> Array:
	var ys: Array = [base, top]
	var gap := 0.14 if kind == "stack" else 0.3
	for b: Array in spec.beds:
		ys.append_array([float(b[0]) - gap, float(b[0]) + gap])
	for sh: Dictionary in spec.shelves:
		var y := float(sh.y)
		ys.append_array([y - 16.0, y - 8.0, y - 1.2, y] if bool(sh.over) else [y - 0.11, y + 0.11])
	for b: Array in spec.get("butt", []):
		ys.append_array([float(b[3]) - (float(b[3]) - base) * 0.3, float(b[3])])
	if spec.has("split"):
		ys.append_array([float(spec.split[1]), float(spec.split[1]) + 7.0])
	if spec.has("flare"):
		for f: float in [1.8, 1.35, 1.05, 0.55]:
			ys.append(top - float(spec.flare[1]) * (top - base) * f)
	if base < -0.5:
		ys.append_array([-1.2, 0.5, 1.5, 3.2])
	ys = ys.filter(func(y: float) -> bool: return y >= base and y <= top)
	ys.sort()
	var out: Array = [ys[0]]
	var span := clampf((top - base) / 7.0, 2.0, 14.0)
	for i in range(1, ys.size()):
		var y0: float = out[out.size() - 1]
		var y1: float = ys[i]
		if y1 - y0 < 0.2 and y1 < top:
			continue
		var n := ceili((y1 - y0) / span)
		for k in range(1, n):
			out.append(lerpf(y0, y1, float(k) / n))
		out.append(y1)
	return out


func _ring(x: float, z: float, y: float, base: float, hgt: float, r: float, taper: float, lean: Vector2, kind: String,
		spec: Dictionary, turns: PackedVector2Array, nz: FastNoiseLite) -> PackedVector3Array:
	var c := _centre(x, z, y, base, hgt, lean)
	var R: float = r * _prof(y, base, hgt, taper, kind, spec)
	# the wave notch: the sea has cut a groove just above the waterline (Ha Long's knobs, the stacks)
	R *= 1.0 - 0.17 * (1.0 - smoothstep(0.4, 2.2, absf(y - 1.0)))
	# the bed: a soft one stands back between two harder ones, and each turns its corners its own way
	var bed := 0.0
	for i in spec.beds.size():
		var b: Array = spec.beds[i]
		if y >= float(b[0]) and y < float(b[1]):
			R *= 1.0 - float(spec.bed_k) * smoothstep(0.4, 1.0, float(b[2]))
			bed = i * 5.7 + 1.3 * (y - float(b[0])) / (float(b[1]) - float(b[0]))
			break
	var turn := 0.1 if kind == "stack" else 0.075
	var ring := PackedVector3Array()
	ring.resize(turns.size())
	for k in turns.size():
		var th := turns[k].x + (0.07 * sin(y / turns[k].y) if turns[k].y > 0.0 else 0.0)
		var rr := _rad(th, y, x, z, R, kind, spec, nz) * (1.0 + turn * nz.get_noise_2d(float(spec.id) + k * 3.7, bed))
		ring[k] = Vector3(c.x + cos(th) * R * rr, y, c.z + sin(th) * R * rr)
	return ring


func _pick(rng: RandomNumberGenerator, autumn: bool) -> String:
	if autumn:
		return ["flora_maple1", "flora_maple2", "flora_ginkgo1"][rng.randi() % 3]
	return PINES[rng.randi() % 3]


## One tree: the bake's prototype at `at`, scaled, its tint from the bake's palette (jittered), leaning `tilt` rad
## (outward along `out` when given); a trunk collider for the bigger ones.
func _tree(pid: String, at: Vector3, sc: float, rng: RandomNumberGenerator, tilt: float, col: Color, out := Vector2.ZERO, omit := false, height_scale := -1.0) -> void:
	var b := Basis(Vector3.UP, rng.randf() * TAU)
	var dir := out if out != Vector2.ZERO else Vector2.from_angle(rng.randf() * TAU)
	var tl := tilt * rng.randf_range(0.3, 1.0)
	if tl > 0.0:
		b = Basis(Vector3(-dir.y, 0.0, dir.x), -tl) * b
	var sy := height_scale if height_scale > 0.0 else sc
	b = b.scaled(Vector3(sc, sy, sc))
	var c: Color = TINT.get(pid, Color(0.15, 0.33, 0.08)) if col == Color() else col
	c = Color(c.r * rng.randf_range(0.88, 1.12), c.g * rng.randf_range(0.9, 1.1), c.b * rng.randf_range(0.9, 1.1), 0.0)
	if omit:  # consume the same draws so removing a flooded tree does not move its neighbours
		return
	_push(pid, b, at, c, Color(1, 1, 1, 0))
	if sc > 0.9:
		_cyls.append([at.x, at.y, at.y + 4.0 * sy, at.z, 0.22 * sc])


func _rock(at: Vector3, s: float, rng: RandomNumberGenerator) -> void:
	var pid: String = ["flora_boulder4", "flora_boulder5", "flora_cliff1"][rng.randi() % 3]
	var k := s / (3.3 if pid == "flora_cliff1" else (1.1 if pid == "flora_boulder5" else 0.8))
	var b := Basis(Vector3.UP, rng.randf() * TAU) * Basis(Vector3.RIGHT, rng.randf_range(-0.3, 0.3))
	b = b.scaled(Vector3(k, k * rng.randf_range(0.6, 0.9), k))
	var g := rng.randf_range(0.36, 0.46)
	_push(pid, b, at - Vector3(0, s * 0.25, 0), Color(1, 1, 1, 0), Color(g, g, g * 0.85, 0))


func _push(pid: String, b: Basis, at: Vector3, col: Color, cust: Color) -> void:
	if not _inst.has(pid):
		_inst[pid] = PackedFloat32Array()
	var buf: PackedFloat32Array = _inst[pid]
	buf.append_array([b.x.x, b.y.x, b.z.x, at.x, b.x.y, b.y.y, b.z.y, at.y, b.x.z, b.y.z, b.z.z, at.z,
		col.r, col.g, col.b, col.a, cust.r, cust.g, cust.b, cust.a])


## The rings of a sweep: a rounded section along a path. sec(s) -> [lateral half width, y bottom, y top] around path(s).
func _sweep(path: Callable, sec: Callable, steps: int, around: int, nz: FastNoiseLite) -> Array:
	var rings: Array = []
	for i in steps + 1:
		var s := float(i) / steps
		var p: Vector3 = path.call(s)
		var p2: Vector3 = path.call(minf(s + 0.01, 1.0)) if s < 1.0 else p
		var p1: Vector3 = path.call(maxf(s - 0.01, 0.0)) if s >= 1.0 else p
		var fwd := (p2 - p1) if s >= 1.0 else (p2 - p)
		fwd.y = 0.0
		fwd = fwd.normalized()
		var side := Vector3(-fwd.z, 0.0, fwd.x)
		var q: Array = sec.call(s)
		var ring := PackedVector3Array()
		for k in around:
			# round the rectangle (hw x [y0, y1]) counter-clockwise seen along the path
			var th := TAU * k / around
			var cx := cos(th)
			var cy := sin(th)
			var lat := signf(cx) * pow(absf(cx), 0.45) * float(q[0])
			var yy := lerpf(q[1], q[2], signf(cy) * pow(absf(cy), 0.45) * 0.5 + 0.5)
			var w := p + side * lat + Vector3(0, yy - p.y, 0)
			var nv := 1.0 + 0.12 * nz.get_noise_3d(w.x * 0.12, w.y * 0.12, w.z * 0.12)
			ring.append(p + side * lat * nv + Vector3(0, yy - p.y + 0.8 * nz.get_noise_3d(w.x * 0.3, w.y * 0.3, w.z * 0.3), 0))
		rings.append(ring)
	return rings


func _bridge(b: Dictionary, nz: FastNoiseLite) -> void:
	var a := Vector3(float(b.a[0]), float(b.a[1]), float(b.a[2]))
	var e := Vector3(float(b.b[0]), float(b.b[1]), float(b.b[2]))
	var sag := float(b.get("sag", -3.0))
	var hw := float(b.w) * 0.5
	var th := float(b.t)
	var path := func(s: float) -> Vector3:
		return a.lerp(e, s) + Vector3(0, -sag * sin(PI * s), 0)
	var sec := func(s: float) -> Array:
		var p: Vector3 = a.lerp(e, s)
		var mid := sin(PI * s)
		return [hw * (1.25 - 0.3 * mid), p.y - th * (1.4 - 0.55 * mid) - sag * mid, p.y + 0.6 - sag * mid]
	var g := _group((a.x + e.x) * 0.5, (a.z + e.z) * 0.5)
	var rings := _sweep(path, sec, 12, 11, nz)
	_hewn(g.near, rings, g)
	_hewn(g.far, rings.filter(func(r: PackedVector3Array) -> bool: return rings.find(r) % 2 == 0))


## The arch: one buttress swept from the cliff out to its sea pier, an elliptical opening cut under it. Its walls are big
## planes that turn a few degrees at every joint and run through all the beds; the beds dip seaward and swell, and three
## of them end in a real ledge.
func _arch(a: Dictionary, nz: FastNoiseLite) -> void:
	var p0 := Vector3(float(a.a[0]), 0.0, float(a.a[2]))
	var p1 := Vector3(float(a.b[0]), 0.0, float(a.b[2]))
	var top := float(a.top)
	var hw := float(a.width) * 0.5
	var hole_w := float(a.hole[0])
	var hole_h := float(a.hole[1])
	var span := p0.distance_to(p1)
	var hs := hole_w / span * 0.5
	var path := func(s: float) -> Vector3:
		return p0.lerp(p1, s)
	var sec := func(s: float) -> Array:
		var d := (s - 0.53) / hs
		var bot := -6.0
		if absf(d) < 1.0:
			bot = hole_h * sqrt(1.0 - d * d) - 1.0
		var y1 := top - 7.0 * s - 2.5 * sin(s * 9.0)
		# (the piers flare out over 9 m from the opening's edge: all at once, a pillar would stand there from the sea to the top)
		var w := hw * (1.0 + 0.35 * smoothstep(1.0, 1.0 + 18.0 / hole_w, absf(d)))
		return [w * (0.85 + 0.15 * (1.0 - s)), bot, y1]
	var fwd := (p1 - p0).normalized()
	var side := Vector3(-fwd.z, 0.0, fwd.x)
	var rng := RandomNumberGenerator.new()
	rng.seed = int(a.seed)
	# the joints of either wall: metres along it, how far the rock stands back there
	var joints: Array = []
	for w in 2:
		var line := PackedVector2Array([Vector2(-1.0, 0.8)])
		while line[-1].x < span:
			line.append(Vector2(line[-1].x + rng.randf_range(4.5, 11.0), 0.4 + (1.9 if line.size() % 2 else 0.0) * rng.randf_range(0.4, 1.0)))
		joints.append(line)
	# the beds: top at mid span, how far they stand back
	var beds: Array = [[4.2, 0.0], [12.5, 0.9], [14.6, 0.25], [24.0, 0.5], [32.5, 1.5], [99.0, 0.6]]
	var bed := func(j: int, s: float) -> float:
		return float(beds[j][0]) + (0.0 if j == beds.size() - 1 else 3.4 * (0.5 - s) + 0.9 * sin(s * 7.0 + j * 2.1))
	# (where the rings stand: at the joints, close together round the opening)
	var at_s := PackedFloat32Array([0.0, 1.0])
	for k in 19:
		at_s.append(0.53 - 0.998 * hs * cos(PI * k / 18.0))
	for line: PackedVector2Array in joints:
		for q in line:
			if q.x > 0.8 and q.x < span - 0.8:
				at_s.append(q.x / span)
	at_s.sort()
	var rings: Array = []
	var run := PackedFloat32Array()
	for i in at_s.size():
		var s := at_s[i]
		if i > 0 and i < at_s.size() - 1 and (s - at_s[i - 1]) * span < 0.25:
			continue
		run.append(s)
		var q: Array = sec.call(s)
		var bot: float = q[1]
		var y1: float = q[2]
		var walls: Array = []
		for w in 2:
			var line: PackedVector2Array = joints[w]
			var u := 0
			while line[u + 1].x < s * span:
				u += 1
			var plan := lerpf(line[u].y, line[u + 1].y, (s * span - line[u].x) / (line[u + 1].x - line[u].x))
			var wall := PackedVector3Array()
			var ys := PackedFloat32Array([bot, bot + 1.0])
			for j in beds.size():
				ys.append_array([clampf(bed.call(j, s) - 0.15, bot + 1.0, y1 - 0.9), clampf(bed.call(j, s) + 0.15, bot + 1.0, y1 - 0.9)])
			ys.append_array([y1 - 0.9, y1])
			for k in ys.size():
				var j := 0
				while bed.call(j, s) < ys[k]:
					j += 1
				var back := plan + float(beds[j][1])
				var lat := float(q[0]) * 1.06 - back - (0.8 if k == 0 or k == ys.size() - 1 else 0.0)
				var at: Vector3 = path.call(s) + side * lat * (1.0 if w == 0 else -1.0)
				if i == at_s.size() - 1:   # the pier's own end: its beds step back too
					at -= fwd * float(beds[j][1])
				at.y = ys[k] + (0.5 * nz.get_noise_2d(at.x * 0.3, at.z * 0.3) if k == ys.size() - 1 else 0.0)
				wall.append(at)
			walls.append(wall)
		var ring: PackedVector3Array = walls[0]
		ring.append(path.call(s) + Vector3.UP * (y1 + 0.45))
		walls[1].reverse()
		ring.append_array(walls[1])
		rings.append(ring)
	# the pier's end: the same beds, one joint down all of them
	var last: PackedVector3Array = rings[-1]
	var top_k := (last.size() - 1) / 2
	var prow: Array = []
	for k in top_k:
		var l := last[last.size() - 1 - k]
		prow.append(PackedVector3Array([l, l.lerp(last[k], 0.62) + fwd * 1.6, last[k]]))
	prow.append(PackedVector3Array([last[top_k], last[top_k], last[top_k]]))
	var g := _group(p1.x, p1.z)
	for lod in 2:
		_hewn(g.near if lod == 0 else g.far, rings, g if lod == 0 else {}, Callable(), true, true)
		_hewn(g.near if lod == 0 else g.far, prow, g if lod == 0 else {}, Callable(), false)
	# what grows on it and the foam round its feet keep to the same rock
	var rows: Array = []
	var r := 0
	for i in 47:
		while run[r + 1] < i / 46.0 - 1e-4:
			r += 1
		var row := PackedVector3Array()
		for k in 20:
			row.append(_on_arch(rings[r], k).lerp(_on_arch(rings[r + 1], k), (i / 46.0 - run[r]) / (run[r + 1] - run[r])))
		rows.append(row)
	if _wonders:
		_wonders.arch(rows)
	_arch_surf(rows)


## Point k of 20 round a ring of the arch: from half way up one wall over the crest (5), down the other and back under it.
static func _on_arch(ring: PackedVector3Array, k: int) -> Vector3:
	var m := (ring.size() - 1) / 2   # the points of a wall
	if k == 5 or k == 15:
		return ring[m] if k == 5 else ring[0].lerp(ring[-1], 0.5)
	var high := 0.5 + k / 8.0 if k < 5 else 1.75 - k / 8.0 if k < 15 else k / 8.0 - 2.0
	var wall := ring.slice(m + 1) if k > 5 and k < 15 else ring.slice(0, m)
	if k > 5 and k < 15:
		wall.reverse()
	var y := lerpf(wall[0].y, wall[-1].y, high)
	var j := 0
	while j < m - 2 and wall[j + 1].y < y:
		j += 1
	return wall[j].lerp(wall[j + 1], clampf((y - wall[j].y) / maxf(wall[j + 1].y - wall[j].y, 1e-3), 0.0, 1.0))


## Trace the actual two sea contacts of the arch, including the
## landward stump. Never lay foam across the navigable opening.
func _arch_surf(rows: Array) -> void:
	var edge := PackedVector3Array()
	var back := PackedVector3Array()
	for i in rows.size() + 1:
		var row: PackedVector3Array = rows[i] if i < rows.size() else PackedVector3Array()
		var ends := PackedVector3Array()
		for j in row.size():
			var a := row[j]
			var b := row[(j+1) % row.size()]
			if (a.y > 0) != (b.y > 0):
				ends.append(a.lerp(b, a.y / (a.y-b.y)))
		if ends.size() == 2:
			edge.append(ends[0])
			back.append(ends[1])
		elif not edge.is_empty():
			back.reverse()
			edge.append_array(back)
			var center := Vector3.ZERO
			for p in edge:
				center += p
			center /= edge.size()
			_foot_foam(edge, Vector2(center.x,center.z), 3.8)
			edge.clear()
			back.clear()


## A floating isle: a grassed top over the broken rock it was torn from: tiers of hewn blocks under the rim, each one
## smaller than the one above it (ledges seen from below), two to four short spurs below, roots and vines hanging from
## the rim and the ledges (terrain shader v_col.r = 0), turf hanging over the edge, the spring in a hollow of the grass
## and its trickle running to the lip where the fall leaves.
func _isle(i: Dictionary, nz: FastNoiseLite) -> void:
	var x := float(i.x)
	var z := float(i.z)
	var y := float(i.y)
	var r := float(i.r)
	var depth := float(i.depth)
	var g := _group(x, z)
	var rng := RandomNumberGenerator.new()
	rng.seed = int(i.get("seed", 1))
	# the plan: a few lobes; the underside: the broken rock it was torn from, hanging in spurs of different lengths
	var lobes: Array = []
	for k in rng.randi_range(4, 6):
		lobes.append([rng.randf() * TAU, rng.randf_range(0.5, 1.1), rng.randf_range(0.12, 0.3)])
	var spurs: Array = []
	for k in rng.randi_range(3, 5):
		spurs.append([rng.randf() * TAU, rng.randf_range(0.25, 0.55), rng.randf_range(0.45, 1.0), rng.randf_range(0.25, 0.7)])
	var r2 := RandomNumberGenerator.new()
	r2.seed = int(i.get("seed", 1)) * 31 + 5
	var fa := float(i.get("fall", 0.0))
	var spring := Vector2(x,z) + Vector2.from_angle(fa)*r*0.35
	var level := y+0.45
	for pool: Dictionary in L.get("pools",[]):
		if pool.get("isle","") == i.id:
			spring = Vector2(pool.x,pool.z)
			level = pool.level
	var lip := Vector2(x,z) + Vector2.from_angle(fa)*r
	var spill := y+0.3
	var width := 2.5
	for fall: Dictionary in L.get("falls",[]):
		if fall.id == "fall_"+str(i.id):
			lip = Vector2(fall.top[0],fall.top[2])
			spill = fall.top[1]
			width = float(fall.w)*0.5
	var flow := spring.direction_to(lip)
	var cross_flow := flow.orthogonal()
	var source := Vector2(x,z)
	var brink := (lip-source).dot(flow)
	var reach := spring.distance_to(lip)
	r2.randf()
	# a point of the rock: angle, how far down its own depth (0 the rim .. 1 the lowest point), radius factor, how far
	# behind the fall's brink it must stay. Clip along the radius: moving along the flow instead folds the adjacent
	# sectors over one another on wide lobes.
	var rock := func(th: float, down: float, k: float, back: float) -> Vector3:
		var plan := 1.0
		for lb: Array in lobes:
			plan += float(lb[2]) * exp(-pow(angle_difference(th, float(lb[0])) / float(lb[1]), 2.0))
		var hang := 0.0
		for sp: Array in spurs:
			var w := exp(-pow(angle_difference(th, float(sp[0])) / float(sp[1]), 2.0))
			hang = maxf(hang, (float(sp[2]) - 0.45) / 0.55 * w)
		# a round bowl to under half the depth, the spurs below it (0.78 of the depth at most)
		var yn := 1.0 - pow(down, 1.0 / 1.05)
		var yy := y - depth * (0.45 + 0.33 * hang) * down
		var rad := r * plan * pow(sin(PI * 0.5 * yn), 0.75 + 0.9 * hang) * k
		var px := x + cos(th) * rad
		var pz := z + sin(th) * rad
		rad *= 1.0 + 0.14 * nz.get_noise_3d(px * 0.07, yy * 0.05, pz * 0.07) + 0.05 * nz.get_noise_3d(px * 0.35, yy * 0.15, pz * 0.35)
		yy += 1.2 * nz.get_noise_3d(px * 0.2, 3.0, pz * 0.2) * down
		var spoke := Vector2.from_angle(th) * rad
		var pos := source + spoke
		var station := spoke.dot(flow)
		var limit := brink - back
		if station > limit:
			var shoulder := absf((source + spoke * (brink / station) - lip).dot(cross_flow))
			pos -= spoke * ((station - limit) / station) * (1.0 - smoothstep(width + 0.38, width + 10.2, shoulder))
		return Vector3(pos.x, yy, pos.y)
	var under := func(p: Vector3) -> Color:   # the underside a touch paler (the bay's light thrown back up)
		return Color(1.0, 1.0 - 0.3 * smoothstep(y - 4.0, y - depth * 0.6, p.y), 1.0, 1.0)
	var sides := 20 + int(r * 0.2)
	var turns := PackedFloat32Array()
	for k in sides:
		turns.append(flow.angle() + TAU * (k + 0.3 * sin(k * 5.1 + float(i.get("seed", 1)))) / sides)
	var tiers := [0.02, 0.1, 0.22, 0.31, 0.45, 0.56, 0.7, 0.84, 0.97]
	var ledge_rings: Array = []
	var blocks: Array = []
	for t in tiers.size() - 1:
		var mid := lerpf(tiers[t], tiers[t + 1], 0.45)
		for e in 2:
			var ring := PackedVector3Array()
			for k in sides:
				var turn := 1.0 + 0.16 * nz.get_noise_2d(k * 3.7 + e * 0.4, t * 5.7)
				var p: Vector3 = rock.call(turns[k], mid, (1.02 if e == 0 else 0.93) * turn, 1.2 + 0.5 * t)
				p.y = y - (y - p.y) * tiers[t + e] / mid
				ring.append(p)
			blocks.append(ring)
			if e == 1 and t in [1, 3, 4]:
				ledge_rings.append(_even(ring, 120))
	var foot := PackedVector3Array()
	foot.resize(sides)
	foot.fill(Vector3(x, y - depth * 0.5, z))
	blocks.append(foot)
	blocks.reverse()   # strips run upward
	_hewn(g.near, blocks, g, under)
	_hewn(g.far, blocks.filter(func(row: PackedVector3Array) -> bool: return blocks.find(row) % 2 == 0), {}, under)
	var rim_ring := PackedVector3Array()
	for lod in 2:
		var segs := 120 if lod == 0 else 60
		var skirt: Array = [PackedVector3Array(), PackedVector3Array(), PackedVector3Array()]
		for k in segs:
			var th := TAU * k / segs
			var lips := 0.8 + 0.7 * nz.get_noise_2d(th * 9.0, r)
			for e in 3:
				var p: Vector3 = rock.call(th, 0.0, [0.9, 1.055, 1.05][e], [1.7, 0.5, 0.42][e])
				p.y -= [lips + 0.7, lips, 0.0][e]
				skirt[e].append(p)
		var top: PackedVector3Array = skirt[2]
		if lod == 0:
			rim_ring = top
		# the grassed top: a low dome, a hollow where the spring rises and a shallow runnel to the fall's lip
		var cap: Array = [top]
		var sections := 29 if lod == 0 else 15
		for row in sections:
			var f := 1.0-float(row+1)/sections
			var ring := PackedVector3Array()
			for p: Vector3 in top:
				var q := Vector3(x, y, z) + (p - Vector3(x, y, z)) * f
				q.y = y + 1.4 * (1.0 - f * f) + nz.get_noise_2d(q.x * 0.25, q.z * 0.25) * 0.5 * f
				var delta := Vector2(q.x,q.z)-spring
				var edge := delta.length()-3.0+0.12*sin(delta.angle()*5.0)
				q.y = minf(q.y,lerpf(y+0.06,q.y,smoothstep(-0.69,0.79,edge)))
				var t := clampf(delta.dot(flow)/reach,0.0,1.0)
				var across := absf(delta.dot(cross_flow)-_bend(t))-_half_width(t,width)
				if t > 0.0:
					q.y = minf(q.y,lerpf(y+0.04,q.y,smoothstep(-0.31,0.84,across)))
				ring.append(q)
			cap.append(ring)
		# Both sides of the brink use the close mesh for collision. A
		# coarse cap would bridge the narrow bed and leave feet in the air.
		_strip(g.near if lod == 0 else g.far, skirt, true, g if lod == 0 else {}, Callable(), 0.8)
		_strip(g.near if lod == 0 else g.far, cap, true, g if lod == 0 else {})
		if lod == 0 and _wonders:
			_wonders.island(i, cap, ledge_rings, spring, lip, width)
	# roots and vines: from the rim and the ledges, swaying a little, the longest from the rim
	var roots := 22 + int(r)
	for k in roots:
		var src: PackedVector3Array = rim_ring if (k % 3 != 0 or ledge_rings.is_empty()) else ledge_rings[k % ledge_rings.size()]
		var p: Vector3 = src[r2.randi() % src.size()]
		if (Vector2(p.x,p.z)-lip).length() < width+1.6:
			continue
		var d := Vector2(p.x - x, p.z - z).normalized()
		var at := Vector3(p.x - d.x * 0.5, p.y - 0.6, p.z - d.y * 0.5)
		var ln := r2.randf_range(3.0, 7.0) * (1.6 if src == rim_ring else 1.0) * (1.0 + r / 30.0)
		_root(g.near, at, ln, r2.randf_range(0.14, 0.3), d, r2)
	# trees (as before) and the spring's trickle to the lip
	for k in 4 + int(r / 6.0):
		var a := rng.randf() * TAU
		var d := sqrt(rng.randf()) * r * 0.7
		var p := Vector3(x + cos(a) * d, y + 1.4 * (1.0 - pow(d / r, 2.0)) - 0.25, z + sin(a) * d)
		if absf(Vector2(p.x - x, p.z - z).angle_to(Vector2.from_angle(fa))) < 0.6 and d > r * 0.2:
			continue
		_tree(_pick(rng, k == 0), p, rng.randf_range(0.9, 1.4), rng, 0.05, Color())
	var samples := PackedVector4Array()
	for k in 33:
		var t := lerpf(1.62/reach,1.0,k/32.0)
		var q := spring.lerp(lip,t)+cross_flow*_bend(t)
		samples.append(Vector4(q.x,lerpf(level,spill,t),q.y,_half_width(t,width)))
	_channel("isle",samples)


func _bend(t: float) -> float:
	return sin(t*PI)*sin(t*3.7)*0.76


func _half_width(t: float, width: float) -> float:
	return lerpf(1.21,width,smoothstep(0.42,1.0,t))


## A hanging root or vine: a thin three-sided strand of a few segments, tapering, swinging out and back.
func _root(acc: Array, at: Vector3, ln: float, w: float, out: Vector2, rng: RandomNumberGenerator) -> void:
	var segs := 5
	var ph := rng.randf() * TAU
	var rings: Array = []
	for s in segs + 1:
		var t := float(s) / segs
		var c := at + Vector3(out.x, 0.0, out.y) * (sin(t * 2.6 + ph) * 0.5 * t) + Vector3(0, -ln * t, 0)
		var rr := w * (1.0 - 0.75 * t) + 0.03
		var ring := PackedVector3Array()
		for k in 3:
			var a := TAU * k / 3.0 + ph
			ring.append(c + Vector3(cos(a), 0.0, sin(a)) * rr)
		rings.append(ring)
	_strip(acc, rings, true, {}, func(_p: Vector3) -> Color: return Color(0.0, 1.0, 1.0, 1.0))


## A fall: one ribbon per strand (f.strands: [offset along the rim m, share of w, drop of its lip m]; one by default),
## spray puffs at the foot (spray 3: a tall cloud, as the big plunges throw up) and the foam pool.
func _fall(f: Dictionary) -> void:
	var top := Vector3(float(f.top[0]), float(f.top[1]), float(f.top[2]))
	var bot := Vector3(float(f.bottom[0]), float(f.bottom[1]), float(f.bottom[2]))
	var out := Vector3(float(f.out[0]), 0.0, float(f.out[1])).normalized() if f.get("out") is Array else Vector3.FORWARD
	var side := Vector3(-out.z, 0.0, out.x)
	# The frost fall hits a bench at 130 m. Its authored 88.4 m
	# endpoint is the water level inside the hillside. Continue in the
	# exposed gully and turn east below the rock spur to meet the tarn.
	if f.id == "frost_fall":
		for run: Dictionary in MP.streams.runs:
			if run.site == "alpine":
				var start: Vector4 = run.samples[0]
				bot = Vector3(start.x,start.y,start.z)
	var h := top.y - bot.y
	var w := float(f.w)
	var throw := clampf(h * 0.06, 1.5, 24.0)
	var seed := float(absi(hash(str(f.id))) % 1000) / 1000.0
	var brk := float(f.get("breakup", 0.45 if h > 80.0 else 0.62))
	var strands: Array = f.get("strands", [[0.0, 1.0]])
	for k in strands.size():
		var st: Array = strands[k]
		var drop := float(st[2]) if st.size() > 2 else 0.0
		var off := side * float(st[0])
		var id := str(f.id) + str(k)
		var lip: Vector3 = MP.streams.outlets.get(id,top + off - Vector3(0, drop, 0))
		var width := w * float(st[1])
		var brink := PackedVector3Array()
		if MP.streams.outlets.has(id):
			brink = _survey(lip, side, out, width)
			_brinks[id] = brink
		_ribbon(lip, bot + off, out, side, width, throw, fposmod(seed + 0.37 * k, 1.0), brk, brink)
	# spray puffs at the foot and the foam pool
	var spray := int(f.get("spray", 1))
	if spray > 0:
		var big := spray >= 3
		var foot := bot
		var pv := PackedVector3Array()
		var puv := PackedVector2Array()
		var puv2 := PackedVector2Array()
		var pidx := PackedInt32Array()
		var n := (18 if big else (10 if spray > 1 else 6)) * (1 if _q == "low" else 2)
		var ws := minf(w, 20.0)
		var rng := RandomNumberGenerator.new()
		rng.seed = int(seed * 1000.0) + 7
		for i in n:
			var c := foot + Vector3(rng.randf_range(-1, 1) * w, rng.randf_range(0.5, 4.0), rng.randf_range(-1, 1) * w)
			var size := rng.randf_range(0.32, 0.87) * ws * (1.4 if h > 80.0 else 1.0)
			if big:   # the cloud a big plunge throws up: wider at the base, rising a fifth of the drop, drifting out
				var e := rng.randf()
				c = foot + side * rng.randf_range(-0.8, 0.8) * w + out * rng.randf_range(-0.2, 1.0) * w * 0.7 + Vector3(0, 1.0 + e * e * h * 0.2, 0)
				size = rng.randf_range(0.36, 0.79) * ws * (1.2 - 0.44 * e)
			var ph := rng.randf()
			var o := pv.size()
			for corner: Vector2 in [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)]:
				pv.append(c)
				puv.append(corner)
				puv2.append(Vector2(size, ph))
			pidx.append_array([o, o + 1, o + 2, o, o + 2, o + 3])
		# UV2.x < 0 tags impact droplets. One ballistic parabola per
		# droplet, using the same mesh and draw as the soft spray.
		for i in ((26 if _q == "low" else 85) * (3 if big else 1)):
			var o := pv.size()
			var c := foot + side*rng.randf_range(-0.54,0.54)*w + out*rng.randf_range(-0.5,0.6)
			var ph := rng.randf()
			var rise := rng.randf_range(0.42,1.87) * (1.97 if big else 1.0)
			for corner: Vector2 in [Vector2(0,0),Vector2(1,0),Vector2(0.5,1)]:
				pv.append(c)
				puv.append(corner)
				puv2.append(Vector2(-rise,ph))
			pidx.append_array([o,o+1,o+2])
		var arr := _arrays(pv, puv, PackedColorArray(), pidx)
		arr[Mesh.ARRAY_TEX_UV2] = puv2
		_water.append([1, arr, {}])
		# foam pool
		var fv := PackedVector3Array()
		var fuv := PackedVector2Array()
		var fidx := PackedInt32Array()
		var fr := 1.74 if f.id == "frost_fall" else ws * 1.17
		var y0 := bot.y + 0.06
		fv.append(foot * Vector3(1, 0, 1) + Vector3(0, y0, 0))
		fuv.append(Vector2.ZERO)
		for k in 49:
			var th := TAU * k / 48
			var rr := fr*(0.91+0.07*sin(3.0*th)+0.085*cos(7.0*th+seed*TAU))
			var rim := foot+side*cos(th)*rr+out*sin(th)*rr*0.73
			rim.y = W.height_at(rim.x,rim.z)+0.26 if f.id == "frost_fall" else y0
			fv.append(rim)
			fuv.append(Vector2(cos(th), sin(th)))
		for k in 48:
			fidx.append_array([0, k + 2, k + 1])
		_water.append([2, _arrays(fv, fuv, PackedColorArray(), fidx), {}])


## A wide curtain cannot start at the same setback across a broken
## cliff. Survey the carved ground once and stitch both meshes to it.
func _survey(lip: Vector3, side: Vector3, out: Vector3, width: float) -> PackedVector3Array:
	var row := PackedVector3Array()
	var steps := 10 if _q == "low" else 24
	for k in steps + 1:
		var p := lip + side * (float(k)/steps - 0.5) * width
		var lo := -11.0
		var hi := 5.0
		for j in 9:
			var d := (lo + hi) * 0.5
			var q := p + out * d
			if W.height_at(q.x,q.z) > lip.y - 1.35:
				lo = d
			else:
				hi = d
		row.append(p + out * (lo + 0.22))
	return row


## One falling sheet: a curved ribbon from the lip (COLOR.r = 0) to the foot (1), thrown out a little as it falls,
## widening as it goes.
func _ribbon(top: Vector3, bot: Vector3, out: Vector3, side: Vector3, w: float, throw: float, seed: float, brk: float, brink: PackedVector3Array) -> void:
	var h := top.y - bot.y
	var v := PackedVector3Array()
	var uv := PackedVector2Array()
	var cl := PackedColorArray()
	var idx := PackedInt32Array()
	var rows := clampi(ceili(h / 1.72), 18, 288)
	if _q == "low":
		rows = maxi(14, rows*2/3)
	# Independently curved, thin filaments detach at the edges. They
	# share the sheet's draw call and begin at its lip, under the crest.
	var strands := 2 if _q == "low" else (6 if w > 8.0 else 4)
	for j in strands:
		var sign_x := -1.0 if j % 2 else 1.0
		var bias := fposmod(seed + 0.618 * j, 1.0)
		var x := sign_x * (0.32 + 0.097 * bias)
		var start := v.size()
		var shift := Vector3.ZERO
		if not brink.is_empty():
			var lane := (x + 0.5) * (brink.size()-1)
			shift = brink[floori(lane)].lerp(brink[ceili(lane)],fposmod(lane,1.0)) - top - side*x*w
		for b in rows + 1:
			var s := pow(float(b)/rows,1.68)
			var reach := sqrt(s)
			var drift := (0.8 + bias * 0.67) * throw * (reach - s) + bias * 0.18 * w * s
			var mid := top.lerp(Vector3(bot.x, top.y, bot.z), reach) + out * drift
			mid += shift * (1.0 - reach)
			mid.y -= s * h
			mid += side * w * (x * (1.0 + reach * (0.38 + bias * 0.68)) + 0.037 * sin(7.0*s + bias*TAU) * s)
			var width := minf(1.3, w * (0.048 + 0.071 * bias)) * (0.78 + s * 0.57)
			for k in 2:
				v.append(mid + side * (k - 0.5) * width)
				uv.append(Vector2(float(k),h*s))
				cl.append(Color(s,bias,1,1))
			if b:
				var pos := start + 2 * b
				idx.append_array([pos-2,pos,pos-1,pos-1,pos,pos+1])
	var offset := v.size()
	var cols := 10 if _q == "low" else 24
	for b in rows + 1:
		var s := pow(float(b)/rows,1.68)
		# Both edges taper back to the authored impact, shared with the
		# foam and spray. Pull the sheet clear of the vertical cliff.
		var horiz := top.lerp(Vector3(bot.x, top.y, bot.z), sqrt(s)) + out * throw * (sqrt(s) - s)
		var p := Vector3(horiz.x, top.y - h * s, horiz.z)
		var ww := w * (1.0 - 0.085 * sin(s * PI) + 0.43 * s * s)
		for a in cols + 1:
			var u := float(a) / cols
			var ph := (u - 0.5) * 2.4
			var arc := smoothstep(0.0,0.12,s)
			var q := p + side * lerpf(u-0.5,0.5*sin(ph),arc) * ww
			if not brink.is_empty():
				q += (brink[a] - top - side*(u-0.5)*w) * (1.0 - sqrt(s))
			q += out * ((cos(ph)-1.0)*ww*0.28*arc - 0.44*(1.0-arc))
			var rill := sin(31.0 * u + seed * 47.0 + 3.1 * s) * 0.67 + 0.33 * sin(73.0 * u - 5.0 * s)
			q += out * w * (0.041 + 0.069*s) * rill * sin(s * PI)
			q += side * w * 0.037 * sin(8.7*s+u*5.7+seed*31.0)*sin(PI*s)
			v.append(q)
			uv.append(Vector2(u, h * s))
			cl.append(Color(s, seed, 0, 1))
	for b in rows:
		for a in cols:
			var k := offset + b * (cols + 1) + a
			idx.append_array([k, k + cols + 1, k + 1, k + 1, k + cols + 1, k + cols + 2])
	_water.append([0, _arrays(v, uv, cl, idx), {"breakup": brk}])


## A connected set of stations. Follow the thalweg through the steep
## hanging valley. Other streams have a carved bed below a level section.
func _channel(site: String, samples: PackedVector4Array, brink := PackedVector3Array()) -> void:
	var v := PackedVector3Array()
	var uv := PackedVector2Array()
	var idx := PackedInt32Array()
	var length := 0.0
	var slices := 12 if site == "mesa" else 6
	var mouth := samples[-1]
	var end := Vector2(mouth.x,mouth.z)
	var delta := PackedVector2Array()
	if not brink.is_empty():
		slices = brink.size()-1
		var prev := samples[-2]
		var side := Vector2(prev.z-mouth.z,mouth.x-prev.x).normalized()
		for j in brink.size():
			var p := brink[j]
			delta.append(Vector2(p.x,p.z) - end - side * (2.0*j/slices-1.0) * mouth.w)
	for i in samples.size():
		var a := samples[maxi(0,i-1)]
		var b := samples[mini(i+1,samples.size()-1)]
		var p := samples[i]
		var normal := Vector2(a.z-b.z,b.x-a.x).normalized()
		length += Vector3(p.x-a.x,p.y-a.y,p.z-a.z).length()
		var pull := 1.0 - smoothstep(0.0,22.0,Vector2(p.x,p.z).distance_to(end))
		for j in slices+1:
			var u := float(j)/slices
			var offset := 2.0*u-1.0
			var q := Vector2(p.x,p.z) + normal * offset * p.w
			var along := length
			if not delta.is_empty():
				q += delta[j] * pull
				along += delta[j].dot(Vector2(normal.y,-normal.x)) * pull
			var y := p.y
			if site == "alpine":
				var bed: float = W.height_at(q.x,q.y) + 0.18
				y = lerpf(bed, p.y, smoothstep(0.75,1.0,float(i)/(samples.size()-1)))
			v.append(Vector3(q.x, y - 0.043*offset*offset, q.y))
			uv.append(Vector2(u,along))
			if i and j:
				var k := v.size()-1
				var prev := k-slices-1
				idx.append_array([prev-1,k-1,prev,prev,k-1,k])
	_water.append([3, _arrays(v, uv, PackedColorArray(), idx), {}])
	if _wonders:
		_wonders.banks(W,site,samples)


func _surf(s: Dictionary) -> void:
	var pts: Array = s.pts
	var w := float(s.get("w", 2.5))
	var v := PackedVector3Array()
	var uv := PackedVector2Array()
	var idx := PackedInt32Array()
	var along := 0.0
	var rows := 0
	var slices := 1
	for i in pts.size() - 1:
		var a := Vector2(float(pts[i][0]), float(pts[i][1]))
		var b := Vector2(float(pts[i + 1][0]), float(pts[i + 1][1]))
		var n := maxi(2, int(a.distance_to(b) / 2.0))
		for k in n + (1 if i == pts.size() - 2 else 0):
			var p := a.lerp(b, float(k) / n)
			var d := (b - a).normalized()
			var sd := Vector2(-d.y, d.x) * w * 0.5
			var wob := sin(along * 0.11) * 0.8
			for j in slices + 1:
				var e := 2.0 * j / slices - 1.0
				var q := p + sd * e + Vector2(-d.y, d.x) * wob
				v.append(Vector3(q.x, 0.05, q.y))
				uv.append(Vector2(e * 0.5 + 0.5, along))
			along += p.distance_to(a.lerp(b, float(k + 1) / n))
			rows += 1
	for r in rows - 1:
		for j in slices:
			var a := r * (slices + 1) + j
			var b := a + slices + 1
			idx.append_array([a, b, a + 1, a + 1, b, b + 1])
	_water.append([4, _arrays(v, uv, PackedColorArray(), idx), {}])


func _arrays(v: PackedVector3Array, uv: PackedVector2Array, cl: PackedColorArray, idx: PackedInt32Array) -> Array:
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	var n := PackedVector3Array()
	n.resize(v.size())
	n.fill(Vector3.UP)
	arr[Mesh.ARRAY_NORMAL] = n
	arr[Mesh.ARRAY_TEX_UV] = uv
	if not cl.is_empty():
		arr[Mesh.ARRAY_COLOR] = cl
	arr[Mesh.ARRAY_INDEX] = idx
	return arr


## The mist's density map over its rect: r = closeness to a tower foot, g = inside the bay's water (the mist's extent).
func _mist_map(m: Dictionary) -> void:
	var x0 := float(m.x) - float(m.rx) * 1.15
	var z0 := float(m.z) - float(m.rz) * 1.15
	var wx := float(m.rx) * 2.3
	var wz := float(m.rz) * 2.3
	var n := 128
	_feet = Image.create(n, n, false, Image.FORMAT_RG8)
	var ts: Array = []
	for t: Dictionary in L.towers:
		if str(t.kind) != "stack":
			ts.append([float(t.x), float(t.z), float(t.r)])
	for j in n:
		for i in n:
			var x := x0 + (i + 0.5) / n * wx
			var z := z0 + (j + 0.5) / n * wz
			var f := 0.0
			for t in ts:
				var d := Vector2(x - t[0], z - t[1]).length() - float(t[2])
				f = maxf(f, exp(-pow(maxf(d, 0.0) / (18.0 + float(t[2])), 2.0)))
			var wet := 1.0 - smoothstep(-1.0, 1.5, W.height_at(x, z))
			var e := Vector2((x - float(m.x)) / float(m.rx), (z - float(m.z)) / float(m.rz)).length()
			var inside := wet * (1.0 - smoothstep(0.85, 1.25, e))
			_feet.set_pixel(i, j, Color(f, inside, 0))
	m["_rect"] = Vector4(x0, z0, 1.0 / wx, 1.0 / wz)


## Trees on the new ground of a zone: a jittered grid thinned by noise into clumps and glades, only where the patch
## raised the ground (never on the old paths and places) and the slope and height suit the zone.
func _forest(zn: Dictionary) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = int(zn.get("seed", 1))
	var fn := FastNoiseLite.new()
	fn.seed = int(zn.get("seed", 1))
	fn.frequency = 1.0 / 70.0
	var step := sqrt(1.0 / float(zn.density)) * (1.25 if _q == "low" else 1.0)
	var cx := float(zn.x)
	var cz := float(zn.z)
	var rx := float(zn.rx)
	var rz := float(zn.rz)
	var y0 := float(zn.y0)
	var y1 := float(zn.y1)
	var kinds: Dictionary = zn.kinds
	var x := cx - rx
	while x < cx + rx:
		var z := cz - rz
		while z < cz + rz:
			var px := x + rng.randf_range(-0.45, 0.45) * step
			var pz := z + rng.randf_range(-0.45, 0.45) * step
			z += step
			if Vector2((px - cx) / rx, (pz - cz) / rz).length() > 1.0:
				continue
			if MP.delta_at(px, pz) < 2.0:
				continue
			var y: float = W.height_at(px, pz)
			var n: Vector3 = W.ground_normal(px, pz)
			if y < y0 or y > y1 or n.y < 0.82:
				continue
			var cl := fn.get_noise_2d(px, pz) * 0.5 + 0.5
			# thinner toward the tree line, clumped
			var keep := cl * 1.25 - smoothstep(y1 - 30.0, y1, y) * 0.6 - (0.0 if zn.has("clump") else 0.1)
			if rng.randf() > keep:
				continue
			var r := rng.randf()
			var pid := "flora_pine" + str(1 + rng.randi() % 3)
			var acc := 0.0
			for k in kinds:
				acc += float(kinds[k])
				if r < acc:
					match str(k):
						"pine": pid = PINES[rng.randi() % 3]
						"larch": pid = "flora_birch"
						"broadleaf": pid = ["flora_broad3", "flora_broad2", "flora_oak"][rng.randi() % 3]
						"autumn": pid = ["flora_maple1", "flora_maple2", "flora_ginkgo1"][rng.randi() % 3]
					break
			_tree(pid, Vector3(px, y - 0.25, pz), rng.randf_range(1.0, 1.7) * (1.0 - 0.35 * smoothstep(y1 - 40.0, y1, y)), rng, 0.03, Color(),Vector2.ZERO,MP.streams.submerged(px,pz))
		x += step


# =================================================================================================================
# main thread: nodes
# =================================================================================================================

## The rock of each group: a mesh near by, one for afar, what it is touched by. Returns the near triangles.
func _rocks(groups: Dictionary, called: String, body: StaticBody3D, near := NEAR) -> int:
	var tris := 0
	for k in groups:
		var g: Dictionary = groups[k]
		for lod in 2:
			var a: Array = g.near if lod == 0 else g.far
			if (a[0] as PackedVector3Array).is_empty():
				continue
			var arr := []
			arr.resize(Mesh.ARRAY_MAX)
			arr[Mesh.ARRAY_VERTEX] = a[0]
			arr[Mesh.ARRAY_NORMAL] = a[1]
			arr[Mesh.ARRAY_INDEX] = a[2]
			if (a[3] as PackedColorArray).size() == (a[0] as PackedVector3Array).size():
				arr[Mesh.ARRAY_COLOR] = a[3]
			var m := ArrayMesh.new()
			m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
			var mi := MeshInstance3D.new()
			mi.name = "%s_%d_%d_%s" % [called, k.x, k.y, "near" if lod == 0 else "far"]
			mi.mesh = m
			if lod == 0:
				mi.visibility_range_end = near      # (no margins: whoever arrived within them saw neither of the two)
				tris += (a[2] as PackedInt32Array).size() / 3
			else:
				mi.visibility_range_begin = near
			root.add_child(mi)
			W.skin.wear(mi)
		if not (g.faces as PackedVector3Array).is_empty():
			var sh := ConcavePolygonShape3D.new()
			sh.set_faces(g.faces)
			var cs := CollisionShape3D.new()
			cs.name = "%s_%d_%d" % [called, k.x, k.y]
			cs.shape = sh
			body.add_child(cs)
	return tris


## What of a block of trees still stands free now that the walls have pillars.
func _outside(buf: PackedFloat32Array) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	for o in range(0, buf.size(), 20):
		var p := Vector3(buf[o + 3], buf[o + 7] + 1.0, buf[o + 11])
		if not MP.under_rock(p.x, p.z):
			out.append_array(buf.slice(o, o + 20))
	return out


## The rows of a batch by squares of the country. The engine measures how far a draw is from its middle, and hands all of it
## to every shadow map it touches: one draw for the whole country is never near.
static func _squares(buf: PackedFloat32Array) -> Array:
	var out := {}
	for o in range(0, buf.size(), 20):
		var key := Vector2i(floori(buf[o + 3] / SQUARE), floori(buf[o + 11] / SQUARE))
		if not out.has(key):
			out[key] = PackedFloat32Array()
		out[key].append_array(buf.slice(o, o + 20))
	return out.values()


func _attach() -> void:
	var body := StaticBody3D.new()
	body.name = "landform_solid"
	root.add_child(body)
	var tris := _rocks(_groups, "rock", body)
	for pid in _inst:
		_inst[pid] = _outside(_inst[pid])
	for c: Crags in _crags:
		stats["pillars"] = int(stats.get("pillars", 0)) + c.pillars
		stats["pillar_tris"] = int(stats.get("pillar_tris", 0)) + _rocks(c.groups, "crag_" + str(c.wall.id).replace(" ", "_"), body, float(c.wall.get("near", NEAR)))
		stats["crag_ms"] = maxi(int(stats.get("crag_ms", 0)), c.ms)
		stats["crag_trees"] = int(stats.get("crag_trees", 0)) + c.trees.size()
		stats["crag_blocks"] = int(stats.get("crag_blocks", 0)) + c.blocks.size()
		var rng := RandomNumberGenerator.new()
		rng.seed = int(c.wall.seed)
		for t: Array in c.trees:
			_tree(_pick(rng, t[0]), t[1], t[2], rng, 0.24, Color(), t[3])
	for c in _cyls:
		if MP.under_rock(c[0], c[3]):
			continue
		var sh := CylinderShape3D.new()
		sh.radius = float(c[4])
		sh.height = float(c[2]) - float(c[1])
		var cs := CollisionShape3D.new()
		cs.shape = sh
		cs.position = Vector3(float(c[0]), (float(c[1]) + float(c[2])) * 0.5, float(c[3]))
		body.add_child(cs)
	# flora: the bake's prototypes, the world's own instance materials
	var ninst := 0
	for pid in _inst:
		var buf: PackedFloat32Array = _inst[pid]
		var count := buf.size() / 20
		ninst += count
		var proto: String = "flora_broad3" if pid == WAYTREE else pid
		if W.grove.takes(proto) and pid != WAYTREE:
			W.grove.add("landforms", proto, buf, PackedInt32Array(), 1.4)
			continue
		for square: PackedFloat32Array in _squares(buf):
			for part in W._proto(proto):
				var mm := MultiMesh.new()
				mm.transform_format = MultiMesh.TRANSFORM_3D
				mm.use_colors = true
				mm.use_custom_data = true
				mm.mesh = part[0]
				mm.instance_count = square.size() / 20
				mm.buffer = square
				var mmi := MultiMeshInstance3D.new()
				mmi.multimesh = mm
				mmi.layers = preload("res://systems/world/room_portal.gd").GARDEN
				mmi.name = "waytree_%d" % part[1] if pid == WAYTREE else pid
				if int(part[1]) >= 0:
					mmi.material_override = W._inst_material(int(part[1]), bool(part[2]), int(part[3]), str(part[4]), float(part[5]))
				var vis: float = W._range_for(proto)
				mmi.visibility_range_end = _wonders.far_range() + 32.0 if pid == WAYTREE else vis * 1.4
				mmi.visibility_range_end_margin = 72.0 if pid == WAYTREE else vis * 0.08
				mmi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
				root.add_child(mmi)
				W.botany.index_block("landforms", proto, part, mmi, square, W._protos)
	# water
	var fs: Shader = load("res://render/falls.gdshader")
	var noise = W._look_cls.noise() if W._look_cls and W._look_cls.has_method("noise") else null
	for w in _water:
		if int(w[0]) == 4 and _q != "low":
			continue   # the sea lays its own foam round whatever stands in it (render/water.gdshader w_contact)
		var m := ArrayMesh.new()
		m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, w[1])
		var sm := ShaderMaterial.new()
		sm.shader = fs
		sm.set_shader_parameter("mode", int(w[0]))
		sm.set_shader_parameter("look_noise", noise)
		for p in w[2]:
			sm.set_shader_parameter(p, w[2][p])
		sm.render_priority = 1 if int(w[0]) == 1 else 0
		var mi := MeshInstance3D.new()
		mi.mesh = m
		mi.material_override = sm
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.name = ["fall", "spray", "foam", "brook", "surf"][int(w[0])]
		if int(w[0]) == 1:   # puffs grow and rise in the vertex shader
			mi.extra_cull_margin = 40.0
		root.add_child(mi)
	var ws = _game().sys("water") if _game().has_sys("water") else null
	var cb: Dictionary = L.get("clear", {})
	if ws and ws.has_method("set_clear_bay") and not cb.is_empty():
		ws.set_clear_bay(Vector4(float(cb.x), float(cb.z), float(cb.rx), float(cb.rz)))
	if ws and ws.has_method("add_body"):
		for p: Dictionary in L.get("pools", []):
			var r := float(p.r)
			ws.add_body(float(p.x), float(p.z), float(p.level), r * 2.0, r * 2.0, 1.0, true)
	# mist
	var ms: Shader = load("res://render/mist.gdshader")
	var layers := 2 if _q == "low" else (3 if _q == "med" else 4)
	for m: Dictionary in L.get("mist", []):
		if _feet == null:
			continue
		var tex := ImageTexture.create_from_image(_feet)
		for i in layers:
			var f := float(i) / maxf(layers - 1, 1)
			var pm := PlaneMesh.new()
			pm.size = Vector2(float(m.rx) * 2.3, float(m.rz) * 2.3)
			var sm := ShaderMaterial.new()
			sm.shader = ms
			sm.set_shader_parameter("look_noise", noise)
			sm.set_shader_parameter("feet", tex)
			sm.set_shader_parameter("rect", m.get("_rect", Vector4.ZERO))
			sm.set_shader_parameter("layer", f)
			# Denser near the base, broken apart by the lee of each spire.
			sm.set_shader_parameter("strength", lerpf(0.37, 0.14, f) * (4.0 / layers))
			var mi := MeshInstance3D.new()
			mi.name = "mist_%d" % i
			mi.mesh = pm
			mi.material_override = sm
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			mi.position = Vector3(float(m.x), lerpf(float(m.y0) + 3.0, float(m.y1), f), float(m.z))
			root.add_child(mi)
	if _wonders:
		_wonders.attach(root, body, W._terrain_mat, noise, stats)
	stats["near_tris"] = tris
	stats["groups"] = _groups.size()
	stats["instances"] = ninst
	stats["trunks"] = _cyls.size()
	print("[landforms] %d rock groups (%d near tris), %d pillars (%d tris, %d ms, %d trees, %d blocks), %d trees and blocks, %d water meshes, built in %d ms" % [
		_groups.size(), tris, int(stats.get("pillars", 0)), int(stats.get("pillar_tris", 0)), int(stats.get("crag_ms", 0)), int(stats.get("crag_trees", 0)), int(stats.get("crag_blocks", 0)), ninst, _water.size(), int(stats.get("build_ms", -1))])
	_groups.clear()
	_inst.clear()
	_water.clear()
	_crags.clear()
