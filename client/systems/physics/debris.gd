extends RefCounted
## physics/debris — the pool of loose pieces a blast throws: stones, clods, sods, splinters, ice. Each piece is a Jolt
## rigid body made straight on the PhysicsServer3D (no node), with a convex hull of ≤ 12 points, real mass from its
## material's density, friction, restitution and damping, continuous collision (fast pieces never tunnel through the
## ground) and Jolt's own sleeping. A piece flies, bounces, rolls, settles, lies still for a few seconds, then sinks
## into the ground and its body goes back to the pool. In water it floats or sinks by its density, with drag.
##
## Drawn as one MultiMesh per hull kind (4 draws at most), lit by the game's toon shader with a colour per piece. The
## draw interpolates between the last two physics states, so pieces move smoothly at any frame rate.
##
## Bodies are made once (lazily, up to `cap` from data/quality.json debris_bodies); a full pool takes the piece that has
## rested longest, else the oldest. No allocation per frame: the step reads and writes preallocated pieces only.

const LAYER := 4               # physics layer 3: the spells' debris layer (never blocks her, never caught by her rays)
const MASK := 1 | 4 | 16       # the land and solid world, other debris, craft parts
const G_GODOT := 9.8
const GRAVITY := 22.0          # the game's gravity (web GRAVITY: props, people and debris fall alike)
const MASS_SCALE := 100.0      # mass = density (water 1) × volume (m³) × MASS_SCALE (as craft parts)
const SIZES := [0.04, 0.07, 0.11, 0.17, 0.26, 0.4, 0.6]    # piece radii (m): one hull per kind and size
const LENS_NEAR := 0.7         # a piece this close to the camera is drawn at nothing ...
const LENS_FAR := 2.0          # ... growing back to its size by here (draw(): no rock or clod fills the frame)
const KIND_ROCK := 0
const KIND_SLAB := 1
const KIND_CLOD := 2
const KIND_SPLINTER := 3
const KINDS := 4
## per material: density (water 1), friction, restitution, linear damp, angular damp, hull kind, toon surface
const MATS := {
	"stone": {"density": 2.6, "friction": 0.8, "bounce": 0.3, "lin": 0.05, "ang": 0.9, "kind": KIND_ROCK, "surface": "stone"},
	"slate": {"density": 2.6, "friction": 0.8, "bounce": 0.22, "lin": 0.05, "ang": 1.2, "kind": KIND_SLAB, "surface": "stone"},
	"earth": {"density": 1.5, "friction": 0.95, "bounce": 0.04, "lin": 0.1, "ang": 2.6, "kind": KIND_CLOD, "surface": "stone"},
	"sod": {"density": 1.2, "friction": 0.95, "bounce": 0.03, "lin": 0.12, "ang": 2.8, "kind": KIND_CLOD, "surface": "stone"},
	"wood": {"density": 0.55, "friction": 0.62, "bounce": 0.35, "lin": 0.08, "ang": 0.7, "kind": KIND_SPLINTER, "surface": "wood"},
	"ice": {"density": 0.9, "friction": 0.05, "bounce": 0.25, "lin": 0.04, "ang": 0.5, "kind": KIND_SLAB, "surface": "stone"},
}
const REST_V := 0.3            # m/s: slower than this (and spinning slower than REST_W) counts as resting
const REST_W := 1.2
const LINGER := [3.5, 6.5]     # s a piece lies at rest before it sinks
const SINK := 0.8              # s it takes to sink away
const MAX_LIFE := 16.0         # s: whatever happens, a piece is gone by then
const WATER_DRAG := 2.6        # 1/s linear drag at full immersion
const WATER_SPIN := 3.0        # 1/s spin drag at full immersion
const SPLASH_V := 2.6          # m/s into the water for a splash (craft WATER.splashSpeed)
const IMPACT_DV := 5.5         # m/s change of velocity in one step = an impact (a click / thud)


const HISTORY := 48


class Piece:
	extends RefCounted
	var i := 0                 # slot (body and MultiMesh instance)
	var rid: RID
	var live := false
	var kind := 0
	var size_i := -1
	var r := 0.1
	var mat := "stone"
	var buoy := 0.4            # 1 / density: > 1 floats
	var mass := 1.0
	var t := 0.0
	var rest := 0.0
	var linger := 4.0
	var sink := -1.0
	var wl := -INF
	var wl_t := 0
	var current := Vector3.ZERO
	var wet := false
	var wind := Vector3.ZERO
	var wind_t := 0
	var vprev := Vector3.ZERO
	var prev := Transform3D()
	var cur := Transform3D()
	var source := &""
	var emitter := Vector3.ZERO
	var path: Array[Transform3D] = []
	var used := 0
	var period := 0.04
	var sample_t := 0.0
	var back := 0.0
	var span := 1.0
	var kind_shown := -1       # the MultiMesh it is drawn in


const Immersion := preload("res://systems/physics/immersion.gd")
var cap := 48
var space: RID
var pieces: Array[Piece] = []
var live_n := 0
var root: Node3D
var stats := {"spawned": 0, "stolen": 0, "impacts": 0, "splashes": 0, "slept": 0, "peak": 0}
var _shapes: Array = []        # [kind][size] RID
var _vols: Array = []          # [kind] volume of the unit hull (m³ at r = 1)
var _mms: Array[MultiMesh] = []
var _mmis: Array[MultiMeshInstance3D] = []
var _rng := RandomNumberGenerator.new()
var _sfx_t := 0.0
var _splash_t := 0.0
var _hidden := Transform3D(Basis().scaled(Vector3.ONE * 1e-4), Vector3(0, -1e4, 0))
var _shown := [false, false, false, false]
var _any := [false, false, false, false]


func setup(parent: Node3D, n: int, world_space: RID) -> void:
	cap = maxi(0, n)
	space = world_space
	_rng.seed = 0x5eed
	root = Node3D.new()
	root.name = "debris"
	parent.add_child(root)
	_shapes.resize(KINDS)
	_vols.resize(KINDS)
	for k in KINDS:
		var pts := _hull(k)
		_vols[k] = _hull_volume(pts)
		var row := []
		row.resize(SIZES.size())
		_shapes[k] = row
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.mesh = _mesh(k, pts)
		mm.instance_count = cap
		for i in cap:
			mm.set_instance_transform(i, _hidden)
		var mi := MultiMeshInstance3D.new()
		mi.name = "debris_%d" % k
		mi.multimesh = mm
		mi.material_override = _material(k)
		mi.extra_cull_margin = 32.0
		mi.visible = false
		root.add_child(mi)
		_mms.append(mm)
		_mmis.append(mi)


func free_all() -> void:
	for p in pieces:
		if p.rid.is_valid():
			PhysicsServer3D.free_rid(p.rid)
	pieces.clear()
	for row in _shapes:
		if row is Array:
			for s in row:
				if s is RID and s.is_valid():
					PhysicsServer3D.free_rid(s)
	_shapes.clear()
	live_n = 0


# ---- the hulls ------------------------------------------------------------------------------------------------------

## The unit hull (radius ~1) of a kind: a squashed, jittered icosahedron (12 points) or a jittered box (8 points).
func _hull(k: int) -> PackedVector3Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7919 * (k + 3)
	var pts := PackedVector3Array()
	if k == KIND_SPLINTER:
		for c in [Vector3(-1, -1, -1), Vector3(1, -1, -1), Vector3(-1, 1, -1), Vector3(1, 1, -1),
				Vector3(-1, -1, 1), Vector3(1, -1, 1), Vector3(-1, 1, 1), Vector3(1, 1, 1)]:
			var j := Vector3(rng.randf_range(0.8, 1.0), rng.randf_range(0.7, 1.0), rng.randf_range(0.75, 1.0))
			pts.append(c * j * Vector3(1.0, 0.22, 0.3))
		return pts
	var ax: Vector3 = [Vector3(1.0, 0.72, 0.88), Vector3(1.0, 0.42, 0.82), Vector3(0.95, 0.8, 0.92)][k]
	var lo: float = [0.74, 0.8, 0.88][k]
	var ph := (1.0 + sqrt(5.0)) * 0.5
	for v in [Vector3(-1, ph, 0), Vector3(1, ph, 0), Vector3(-1, -ph, 0), Vector3(1, -ph, 0), Vector3(0, -1, ph), Vector3(0, 1, ph),
			Vector3(0, -1, -ph), Vector3(0, 1, -ph), Vector3(ph, 0, -1), Vector3(ph, 0, 1), Vector3(-ph, 0, -1), Vector3(-ph, 0, 1)]:
		pts.append(v.normalized() * rng.randf_range(lo, 1.0) * ax)
	return pts


const ICO := [0, 11, 5, 0, 5, 1, 0, 1, 7, 0, 7, 10, 0, 10, 11, 1, 5, 9, 5, 11, 4, 11, 10, 2, 10, 7, 6, 7, 1, 8,
	3, 9, 4, 3, 4, 2, 3, 2, 6, 3, 6, 8, 3, 8, 9, 4, 9, 5, 2, 4, 11, 6, 2, 10, 8, 6, 7, 9, 8, 1]
const BOX := [0, 2, 1, 1, 2, 3, 4, 5, 6, 5, 7, 6, 0, 1, 4, 1, 5, 4, 2, 6, 3, 3, 6, 7, 0, 4, 2, 2, 4, 6, 1, 3, 5, 3, 7, 5]


func _tris(k: int) -> Array:
	return BOX if k == KIND_SPLINTER else ICO


## Flat-shaded mesh of the hull (each face its own normal), white vertex colour (the instance colour tints it).
func _mesh(k: int, pts: PackedVector3Array) -> ArrayMesh:
	var tri: Array = _tris(k)
	var vs := PackedVector3Array()
	var ns := PackedVector3Array()
	var cs := PackedColorArray()
	for f in range(0, tri.size(), 3):
		var a := pts[tri[f]]
		var b := pts[tri[f + 1]]
		var c := pts[tri[f + 2]]
		var n := (b - a).cross(c - a)
		if n.dot(a + b + c) < 0.0:   # outward (the hull holds the origin)
			var tmp := b
			b = c
			c = tmp
			n = -n
		n = n.normalized()
		# Godot's front faces wind clockwise
		for x in [a, c, b]:
			vs.append(x)
			ns.append(n)
			cs.append(Color.WHITE)
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = vs
	arr[Mesh.ARRAY_NORMAL] = ns
	arr[Mesh.ARRAY_COLOR] = cs
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return m


func _hull_volume(pts: PackedVector3Array) -> float:
	# the star-shaped hull from its triangles (tetrahedra from the origin)
	var tri: Array = BOX if pts.size() == 8 else ICO
	var v := 0.0
	for f in range(0, tri.size(), 3):
		v += absf(pts[tri[f]].dot(pts[tri[f + 1]].cross(pts[tri[f + 2]]))) / 6.0
	return v


func _material(k: int) -> Material:
	var surface := "wood" if k == KIND_SPLINTER else "stone"
	var L = load("res://systems/look/look.gd") if ResourceLoader.exists("res://systems/look/look.gd") else null
	var m: Material = null
	if L and L.has_method("toon"):
		m = L.toon(Color.WHITE, {"vertex_color": true, "surface": surface})
	if m == null:
		var sm := StandardMaterial3D.new()
		sm.vertex_color_use_as_albedo = true
		sm.roughness = 0.9
		m = sm
	return m


func _shape(k: int, si: int) -> RID:
	var row: Array = _shapes[k]
	if row[si] is RID and (row[si] as RID).is_valid():
		return row[si]
	var pts := _hull(k)
	var s: float = SIZES[si]
	for i in pts.size():
		pts[i] = pts[i] * s
	var sh := PhysicsServer3D.convex_polygon_shape_create()
	PhysicsServer3D.shape_set_data(sh, pts)
	row[si] = sh
	return sh


static func size_index(r: float) -> int:
	var best := 0
	var bd := INF
	for i in SIZES.size():
		var d := absf(log(r / float(SIZES[i])))
		if d < bd:
			bd = d
			best = i
	return best


# ---- spawning -------------------------------------------------------------------------------------------------------

func _make_piece() -> Piece:
	var p := Piece.new()
	p.i = pieces.size()
	p.rid = PhysicsServer3D.body_create()
	PhysicsServer3D.body_set_mode(p.rid, PhysicsServer3D.BODY_MODE_RIGID)
	PhysicsServer3D.body_set_collision_layer(p.rid, LAYER)
	PhysicsServer3D.body_set_collision_mask(p.rid, MASK)
	PhysicsServer3D.body_set_param(p.rid, PhysicsServer3D.BODY_PARAM_GRAVITY_SCALE, GRAVITY / G_GODOT)
	PhysicsServer3D.body_set_param(p.rid, PhysicsServer3D.BODY_PARAM_LINEAR_DAMP_MODE, PhysicsServer3D.BODY_DAMP_MODE_REPLACE)
	PhysicsServer3D.body_set_param(p.rid, PhysicsServer3D.BODY_PARAM_ANGULAR_DAMP_MODE, PhysicsServer3D.BODY_DAMP_MODE_REPLACE)
	PhysicsServer3D.body_set_enable_continuous_collision_detection(p.rid, true)
	PhysicsServer3D.body_set_state(p.rid, PhysicsServer3D.BODY_STATE_CAN_SLEEP, true)
	pieces.append(p)
	return p


func _slot() -> Piece:
	for p in pieces:
		if not p.live:
			return p
	if pieces.size() < cap:
		return _make_piece()
	# full: the piece that has rested longest, else the oldest
	var best: Piece = null
	var bk := -INF
	for p in pieces:
		if p.back > 0.0:
			continue
		var k := p.t + (100.0 + p.rest * 10.0 if p.rest > 0.0 else 0.0) + (1000.0 if p.sink >= 0.0 else 0.0)
		if k > bk:
			bk = k
			best = p
	if best:
		_kill(best)
		stats.stolen += 1
	return best


## One piece: at pos with velocity vel and spin w; r its radius (m); mat a MATS key; col its colour.
func spawn(pos: Vector3, vel: Vector3, w: Vector3, r: float, mat: String, col: Color, kind := -1,
		emitter := Vector3.ZERO, source := &"") -> bool:
	if cap <= 0 or not space.is_valid():
		return false
	var p := _slot()
	if p == null:
		return false
	var m: Dictionary = MATS.get(mat, MATS.stone)
	p.mat = mat
	p.kind = int(m.kind) if kind < 0 else kind
	var si := size_index(maxf(r, 0.01))
	p.r = float(SIZES[si])
	if si != p.size_i or p.kind != p.kind_shown:
		PhysicsServer3D.body_clear_shapes(p.rid)
		PhysicsServer3D.body_add_shape(p.rid, _shape(p.kind, si))
	p.size_i = si
	var vol: float = float(_vols[p.kind]) * p.r * p.r * p.r
	p.mass = maxf(0.02, float(m.density) * vol * MASS_SCALE)
	p.buoy = 1.0 / float(m.density)
	PhysicsServer3D.body_set_param(p.rid, PhysicsServer3D.BODY_PARAM_MASS, p.mass)
	PhysicsServer3D.body_set_param(p.rid, PhysicsServer3D.BODY_PARAM_FRICTION, float(m.friction))
	PhysicsServer3D.body_set_param(p.rid, PhysicsServer3D.BODY_PARAM_BOUNCE, float(m.bounce))
	PhysicsServer3D.body_set_param(p.rid, PhysicsServer3D.BODY_PARAM_LINEAR_DAMP, float(m.lin))
	PhysicsServer3D.body_set_param(p.rid, PhysicsServer3D.BODY_PARAM_ANGULAR_DAMP, float(m.ang))
	var q := Quaternion(Vector3(_rng.randf() - 0.5, _rng.randf() - 0.5, _rng.randf() - 0.5).normalized(), _rng.randf() * TAU)
	var xf := Transform3D(Basis(q), pos)
	PhysicsServer3D.body_set_space(p.rid, space)
	PhysicsServer3D.body_set_state(p.rid, PhysicsServer3D.BODY_STATE_TRANSFORM, xf)
	PhysicsServer3D.body_set_state(p.rid, PhysicsServer3D.BODY_STATE_LINEAR_VELOCITY, vel)
	PhysicsServer3D.body_set_state(p.rid, PhysicsServer3D.BODY_STATE_ANGULAR_VELOCITY, w)
	PhysicsServer3D.body_set_state(p.rid, PhysicsServer3D.BODY_STATE_SLEEPING, false)
	p.live = true
	p.t = 0.0
	p.rest = 0.0
	p.sink = -1.0
	p.linger = _rng.randf_range(LINGER[0], LINGER[1])
	p.wl_t = 0
	p.current = Vector3.ZERO
	p.wet = false
	p.wind = Vector3.ZERO
	p.wind_t = 0
	p.vprev = vel
	p.prev = xf
	p.cur = xf
	p.source = source
	p.emitter = emitter
	p.used = 0
	p.back = 0.0
	if source != &"":
		if p.path.is_empty():
			p.path.resize(HISTORY)
		p.period = 0.04
		p.sample_t = 0.0
		p.path[0] = xf
		p.used = 1
	if p.kind_shown >= 0 and p.kind_shown != p.kind:
		_mms[p.kind_shown].set_instance_transform(p.i, _hidden)
	p.kind_shown = p.kind
	_mms[p.kind].set_instance_color(p.i, col)
	live_n += 1
	stats.spawned += 1
	stats.peak = maxi(int(stats.peak), live_n)
	return true


## Opt-in at the two emitters whose source can be restored. Keep the
## initial pose even if a rolling fragment lives longer than the buffer.
func _record(p: Piece, dt: float) -> void:
	if p.source == &"":
		return
	p.sample_t += dt
	if p.sample_t < p.period:
		return
	p.sample_t -= p.period
	if p.used >= HISTORY - 1:
		for i in range(1, HISTORY / 2):
			p.path[i] = p.path[i * 2]
		p.used = HISTORY / 2
		p.period *= 2.0
	p.path[p.used] = p.cur
	p.used += 1


## Pick by the emitter's origin, never the current chip position. Detach
## from Jolt before replay so returning chips can't push anything or splash.
func recall(kind: StringName, at: Vector3, duration: float) -> int:
	var n := 0
	for p in pieces:
		if not p.live or p.sink >= 0.0 or p.back > 0.0 or p.source != kind or p.used < 2:
			continue
		var d := p.emitter - at
		if absf(d.y) > (3.5 if kind == &"crater" else 0.36) or d.x * d.x + d.z * d.z > 0.36:
			continue
		p.path[p.used] = p.cur
		p.used += 1
		p.span = maxf(0.1, duration)
		p.back = p.span
		PhysicsServer3D.body_set_space(p.rid, RID())
		n += 1
	return n


func _reverse(p: Piece, dt: float) -> void:
	p.back = maxf(0.0, p.back - dt)
	if p.back <= 0.0:
		_kill(p)
		return
	var frame := smoothstep(0.0, 1.0, p.back / p.span) * float(p.used - 1)
	var i := mini(p.used - 2, floori(frame))
	p.prev = p.cur
	p.cur = p.path[i].interpolate_with(p.path[i + 1], frame - float(i))


func _kill(p: Piece) -> void:
	if not p.live:
		return
	p.live = false
	live_n -= 1
	PhysicsServer3D.body_set_space(p.rid, RID())
	if p.kind_shown >= 0:
		_mms[p.kind_shown].set_instance_transform(p.i, _hidden)


func clear() -> void:
	for p in pieces:
		_kill(p)


func rng() -> RandomNumberGenerator:
	return _rng


# ---- per physics tick -----------------------------------------------------------------------------------------------

## Quadratic drag over one tick, integrated with fixed air velocity. Even at
## low tick rates a light chip cannot overshoot the flow. Area / mass makes
## leaves of wood catch more air than a block of stone. Units match MASS_SCALE.
static func air_dv(relative: Vector3, r: float, mass: float, dt: float) -> Vector3:
	var h := 0.5 * 0.12 * PI * r * r * relative.length() * dt / maxf(mass, 0.02)
	return relative * (h / (1.0 + h))


## Spell updrafts support chips by projected area. Dense chunks still
## fall, and the target velocity keeps a sustained field bounded.
static func entrainment(wind: Vector3, velocity: Vector3, radius: float, mass: float, dt: float) -> Vector3:
	var lift := smoothstep(5.5, 14.0, wind.y)
	var load := clampf(2.4 * PI * radius * radius / maxf(mass, 0.02), 0.0, 1.0)
	var flow := wind.limit_length(19.0) * 0.68
	return (flow - velocity) * (1.0 - exp(-4.2 * dt * lift * load))


## Volume fraction of a submerged sphere from the submerged diameter fraction.
static func displaced(u: float) -> float:
	var a := clampf(u, 0.0, 1.0)
	return a * a * (3.0 - 2.0 * a)


## Advance ages, water forces, rest / sink. water: Callable(x, z) -> level (or -INF); feel: Callable(kind, pos, speed)
## for impacts and splashes (sound / spray), may be invalid.
func step(dt: float, water: Callable, feel: Callable, ear: Vector3) -> void:
	if live_n <= 0:
		return
	var elements = G.sys("elements")
	var field: bool = elements != null and elements.has_method("wind_at")
	_sfx_t -= dt
	_splash_t -= dt
	for p in pieces:
		if not p.live:
			continue
		if p.back > 0.0:
			_reverse(p, dt)
			continue
		p.t += dt
		var xf: Transform3D = PhysicsServer3D.body_get_state(p.rid, PhysicsServer3D.BODY_STATE_TRANSFORM)
		var v: Vector3 = PhysicsServer3D.body_get_state(p.rid, PhysicsServer3D.BODY_STATE_LINEAR_VELOCITY)
		var w: Vector3 = PhysicsServer3D.body_get_state(p.rid, PhysicsServer3D.BODY_STATE_ANGULAR_VELOCITY)
		var asleep: bool = PhysicsServer3D.body_get_state(p.rid, PhysicsServer3D.BODY_STATE_SLEEPING)
		p.prev = p.cur
		p.cur = xf
		if not asleep:
			_record(p, dt)
		var y := xf.origin.y
		if y < -80.0 or p.t > MAX_LIFE:
			_kill(p)
			continue
		if p.sink >= 0.0:   # it is out of the simulation: no water or wind pushes it any more
			p.sink += dt
			if p.sink >= SINK:
				_kill(p)
			continue
		# ---- water: buoyancy by density, drag, a splash on the way in ----------------------------------------------
		p.wl_t -= 1
		if (p.wl_t <= 0 or (not p.wet and y - p.r < p.wl)) and water.is_valid():
			p.wl_t = 2 if v.length_squared() > 36.0 else 8 + (p.i & 3)
			p.wl = water.call(xf.origin.x, xf.origin.z)
			p.current = Immersion.current(G.sys("water"), xf.origin, p.wl) if y - p.r < p.wl else Vector3.ZERO
		var u := 0.0
		if p.wl > -1e5 and y - p.r < p.wl:
			u = displaced((p.wl - (y - p.r)) / (2.0 * p.r))
		# Distant background breezes must not repeatedly wake settled bodies.
		# Spell updrafts can lift splinters, and gusts apply torque off-centre.
		if field and u < 1.0:
			p.wind_t -= 1
			if p.wind_t <= 0:
				p.wind_t = 3 + (p.i & 1)
				p.wind = elements.wind_at(xf.origin)
			if not asleep or p.wind.length_squared() > 36.0:
				var dv_air := air_dv(p.wind - v, p.r, p.mass, dt) * (1.0 - u)
				if p.wind.y > 5.5:
					dv_air += entrainment(p.wind, v + dv_air, p.r, p.mass, dt) * (1.0 - u)
				if dv_air.length_squared() > 1e-7:
					var arm := xf.basis.y * p.r * (0.32 if p.kind == KIND_SPLINTER else 0.08)
					PhysicsServer3D.body_apply_impulse(p.rid, dv_air * p.mass, arm)
		if u > 0.0:
			if not p.wet and v.y < -SPLASH_V and _splash_t <= 0.0 and feel.is_valid():
				_splash_t = 0.06
				stats.splashes += 1
				feel.call("splash", Vector3(xf.origin.x, p.wl, xf.origin.z), -v.y * sqrt(p.mass) * 0.25)
			p.wet = true
			var drag := (1.0 - exp(-WATER_DRAG * u * dt)) / maxf(dt, 1e-6)
			var f := Vector3(0.0, p.mass * p.buoy * GRAVITY * u, 0.0) - (v - p.current) * (p.mass * drag)
			PhysicsServer3D.body_apply_central_force(p.rid, f)
			PhysicsServer3D.body_apply_torque(p.rid, -w * (p.mass * p.r * p.r * 0.4 * WATER_SPIN * u))
			if asleep:
				PhysicsServer3D.body_set_state(p.rid, PhysicsServer3D.BODY_STATE_SLEEPING, false)
		else:
			p.wet = false
		# ---- impacts --------------------------------------------------------------------------------------------------
		var dv := (v - p.vprev).length()
		p.vprev = v
		if dv > IMPACT_DV and p.t > 0.05 and u <= 0.0:
			stats.impacts += 1
			if _sfx_t <= 0.0 and feel.is_valid() and xf.origin.distance_squared_to(ear) < 900.0:
				_sfx_t = 0.07
				feel.call(p.mat, xf.origin, dv * clampf(p.r * 5.0, 0.2, 1.5))
		# ---- rest, linger, sink --------------------------------------------------------------------------------------
		var floating := u > 0.0 and p.buoy > 1.0
		if asleep or (v.length_squared() < REST_V * REST_V and w.length_squared() < REST_W * REST_W):
			if p.rest == 0.0 and asleep:
				stats.slept += 1
			p.rest += dt
		elif not floating:
			p.rest = 0.0
		if floating:
			p.rest += dt * 0.5   # a floating chip drifts a while, then goes
		if p.rest > p.linger:
			p.sink = 0.0
			# it settles into the ground: out of the simulation, the draw sinks and shrinks it
			PhysicsServer3D.body_set_space(p.rid, RID())


## Draw: interpolate between the last two physics states (frac 0..1 into the current physics step).
## lens: the camera's position; a piece within LENS_FAR of it shrinks away (gone at LENS_NEAR), never a rock across the frame.
func draw(frac: float, lens := Vector3.INF) -> void:
	var any := _any
	any.fill(false)
	if live_n > 0:
		for p in pieces:
			if not p.live:
				continue
			var s := p.r
			if p.back > 0.0:
				s *= smoothstep(0.0, 0.17, p.back / p.span)
			var o := p.prev.origin.lerp(p.cur.origin, frac)
			var dl := o.distance_to(lens)
			if dl < LENS_FAR:
				s *= smoothstep(LENS_NEAR, LENS_FAR, dl)
			if p.sink >= 0.0:
				var k := clampf(p.sink / SINK, 0.0, 1.0)
				s *= 1.0 - k * k
				o = p.cur.origin - Vector3(0, p.r * 0.8 * k, 0)
				_mms[p.kind].set_instance_transform(p.i, Transform3D(p.cur.basis.scaled(Vector3.ONE * maxf(s, 1e-4)), o))
			else:
				var b := p.prev.basis.slerp(p.cur.basis, frac)
				_mms[p.kind].set_instance_transform(p.i, Transform3D(b.scaled(Vector3.ONE * s), o))
			any[p.kind] = true
	for k in KINDS:
		if any[k] != _shown[k]:
			_shown[k] = any[k]
			_mmis[k].visible = any[k]


func counts() -> Dictionary:
	var asleep := 0
	var resting := 0
	for p in pieces:
		if not p.live:
			continue
		if p.rest > 0.0:
			resting += 1
		if p.back <= 0.0 and p.sink < 0.0 and PhysicsServer3D.body_get_state(p.rid, PhysicsServer3D.BODY_STATE_SLEEPING):
			asleep += 1
	return {"bodies": pieces.size(), "live": live_n, "sleeping": asleep, "resting": resting, "cap": cap}
