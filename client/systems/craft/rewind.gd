extends Node3D
## 「溯光」 the back-light (web src/craft/rewind.js): aim at one damaged thing and its history runs backwards in a pale
## silver-blue light under a ring of tick marks that turns the wrong way: logs fly back into the trunk and the tree
## stands up, scorch drains out of the ground, a crater's earth flows back in, a broken part gathers itself on the
## spot it broke. Better than the web: a fine screen-space ripple rolls inward to the target while it runs.
##
## History is what other systems keep: craft's wreck records (trees.gd), magic's burns / scars (G.sys("magic"); the
## stand-in in stand_in.gd until magic is merged) and the parts broken this session ('prop:broken', KEEP by tier).
## Same rules and numbers as the web: RANGE 34, PICK 2.5, mana MANA + PER_M × min(10, size + height), DUR 1.8, CD 1.2.

const BLUE := Color(0.749, 0.902, 1.0)
const WOOD := [Color("8b5a3c"), Color("a77b52"), Color("6b4a33")]
const STONE := [Color("9a99a2"), Color("86848e"), Color("a9a7ae")]
const EARTH := [Color("6e5038"), Color("7d5d40"), Color("5d8a3a")]
const MOTES := 96
const DEBRIS := 40

var C
var mode := "off"
var run: Dictionary = {}
var cd := 0.0
var broken: Array = []           # {type, x, y, z, quat, t} parts broken this session
var sites: Array = []            # remembered breaks nobody made this session (a craft site's ruined post)
var offers: Array = []           # a story's own targets (offer / withdraw): a person, a memory; picked like a site
var stats := {"runs": 0, "kinds": {}}
var busy: bool:
	get: return mode != "off" or not run.is_empty()
var running: bool:
	get: return not run.is_empty()

var _scan_t := 0.0
var _has_t := false
var T := {"kind": "", "x": 0.0, "y": 0.0, "z": 0.0, "r": 1.0, "h": 1.0, "rec": null}
var _spin := 0.0
var _glow := 0.0
var _flash := 0.0
var _watch := preload("res://systems/craft/watch.gd").new()
var _ring: MeshInstance3D
var _ring_mat: ShaderMaterial
var _shards: MultiMeshInstance3D
var _sh: Array = []
var _sh_n := 0
var _motes: CraftSprites
var _mo: Array = []
var _deb: MultiMeshInstance3D
var _db: Array = []
var _warp: CanvasLayer
var _warp_mat: ShaderMaterial
var _rng := RandomNumberGenerator.new()


func _init(c) -> void:
	C = c
	name = "craft_rewind"


func _ready() -> void:
	_ring = MeshInstance3D.new()
	_ring.name = "rewind_ring"
	_ring.mesh = _ring_mesh()
	_ring_mat = ShaderMaterial.new()
	_ring_mat.shader = load("res://systems/craft/ring.gdshader")
	_ring.material_override = _ring_mat
	_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_ring.extra_cull_margin = 64.0
	_ring.visible = false
	add_child(_ring)
	add_child(_watch)
	var ico := _ico_mesh()
	_shards = _pool(ico, int(CraftData.REWIND.SHARDS), "rewind_shards")
	for i in int(CraftData.REWIND.SHARDS):
		_sh.append({"a": Vector3.ZERO, "b": Vector3.ZERO, "s": 1.0, "r": 0.0})
	_deb = _pool(ico, DEBRIS, "rewind_debris")
	for i in DEBRIS:
		_db.append({"p": Vector3.ZERO, "v": Vector3.ZERO, "t": 0.0, "life": 0.0, "s": 0.2, "r": 0.0, "w": 0.0})
	_motes = CraftSprites.new(MOTES, "res://systems/craft/mote.gdshader", "rewind_motes")
	add_child(_motes)
	for i in MOTES:
		_mo.append({"a": Vector3.ZERO, "b": Vector3.ZERO, "t": 0.0, "life": 0.0, "s": 0.2, "c": BLUE, "up": 0.0})
	# the screen ripple: under the UI (layers ≥ 0), over the 3D
	_warp = CanvasLayer.new()
	_warp.name = "rewind_warp"
	_warp.layer = -5
	var rect := ColorRect.new()
	rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_warp_mat = ShaderMaterial.new()
	_warp_mat.shader = load("res://systems/craft/warp.gdshader")
	rect.material = _warp_mat
	_warp.add_child(rect)
	_warp.visible = false
	add_child(_warp)


func _pool(mesh: Mesh, n: int, nm: String) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = mesh
	mm.instance_count = n
	mm.visible_instance_count = 0
	var mi := MultiMeshInstance3D.new()
	mi.name = nm
	mi.multimesh = mm
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.vertex_color_is_srgb = true
	m.albedo_color = Color.WHITE
	m.emission_enabled = true
	m.emission = Color("436781")
	m.emission_energy_multiplier = 0.82
	m.roughness = 0.9
	mi.material_override = m
	mi.extra_cull_margin = 16384.0
	add_child(mi)
	return mi


## 36 ticks (every third long) on a thin circle and 96 dashes just outside it, flat, unit radius (web tickRing).
static func _ring_mesh() -> ArrayMesh:
	var quads := []
	for i in 36:
		var long := i % 3 == 0
		quads.append([i / 36.0 * TAU, 0.8 if long else 0.9, 1.0, 0.02 if long else 0.012])
	for i in 96:
		quads.append([i / 96.0 * TAU, 1.03, 1.05, 0.034])
	var v := PackedVector3Array()
	var idx := PackedInt32Array()
	for q in quads:
		var c := cos(q[0])
		var s := sin(q[0])
		var px: float = -s * q[3]
		var pz: float = c * q[3]
		var n := v.size()
		v.append(Vector3(c * q[1] + px, 0, s * q[1] + pz))
		v.append(Vector3(c * q[2] + px, 0, s * q[2] + pz))
		v.append(Vector3(c * q[2] - px, 0, s * q[2] - pz))
		v.append(Vector3(c * q[1] - px, 0, s * q[1] - pz))
		idx.append_array([n, n + 1, n + 2, n, n + 2, n + 3])
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_INDEX] = idx
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return m


## A flat-shaded icosahedron of radius 0.5 (web IcosahedronGeometry(0.5, 0)).
static func _ico_mesh() -> ArrayMesh:
	var t := (1.0 + sqrt(5.0)) / 2.0
	var p := [Vector3(-1, t, 0), Vector3(1, t, 0), Vector3(-1, -t, 0), Vector3(1, -t, 0), Vector3(0, -1, t), Vector3(0, 1, t),
		Vector3(0, -1, -t), Vector3(0, 1, -t), Vector3(t, 0, -1), Vector3(t, 0, 1), Vector3(-t, 0, -1), Vector3(-t, 0, 1)]
	var f := [[0, 11, 5], [0, 5, 1], [0, 1, 7], [0, 7, 10], [0, 10, 11], [1, 5, 9], [5, 11, 4], [11, 10, 2], [10, 7, 6],
		[7, 1, 8], [3, 9, 4], [3, 4, 2], [3, 2, 6], [3, 6, 8], [3, 8, 9], [4, 9, 5], [2, 4, 11], [6, 2, 10], [8, 6, 7], [9, 8, 1]]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for tri in f:
		var a: Vector3 = p[tri[0]].normalized() * 0.5
		var b: Vector3 = p[tri[1]].normalized() * 0.5
		var c: Vector3 = p[tri[2]].normalized() * 0.5
		st.set_normal((c - a).cross(b - a).normalized())
		for x in [a, c, b]:
			st.add_vertex(x)
	return st.commit()


func _keep() -> int:
	var k: Dictionary = CraftData.REWIND.KEEP
	return int(k.get(str(G.quality.get("name", "med")), k.get("med", 16)))


## Magic's burns / scars, or the stand-in while magic is not there.
func _src():
	var M = G.sys("magic")
	if M and M.has_method("scars"):
		return M
	return C.stand_in


# ---- remembering ----------------------------------------------------------------------------------------------------

func on_broken(e) -> void:
	if not (e is Dictionary) or e.get("recall_pair", false) or not e.get("pos") is Vector3 or str(e.get("type", "")) == "" or str(e.get("by", "")) == "craft":
		return
	while broken.size() >= _keep():
		broken.pop_front()
	var p: Vector3 = e.pos
	broken.append({"type": str(e.type), "x": p.x, "y": p.y, "z": p.z, "quat": e.get("quat"), "t": C.time})


## A break the world remembers without anyone having broken it this session (a craft site's ruined post).
func remember(rec: Dictionary):
	for s in sites:
		if rec.has("site") and s.get("site") == rec.site:
			return null
	sites.append(rec)
	return rec


## A story's own target that is not a broken thing (a person, a memory): the scan picks it like a remembered break,
## a rewind of it costs mana as any and plays the usual light, and the world is left as it is; `craft:restored` carries
## `kind` and the returned rec. It stays until withdraw(rec).
func offer(kind: String, pos: Vector3, r := 0.8, h := 1.7) -> Dictionary:
	var rec := {"offer": kind, "x": pos.x, "y": pos.y, "z": pos.z, "r": maxf(0.2, r), "h": maxf(0.2, h)}
	offers.append(rec)
	return rec


func withdraw(rec) -> void:
	offers.erase(rec)
	if is_same(T.rec, rec):
		T.kind = ""
		_has_t = false


func toggle(on: bool) -> void:
	if on and not C.knows("rewind"):
		C._toast("unknown")
		return
	mode = "aim" if on else "off"
	G.emit("craft:mode", {"mode": "rewind" if on else "off"})


# ---- what is under her aim ------------------------------------------------------------------------------------------

func _set_t(kind: String, x: float, y: float, z: float, r: float, h: float, rec) -> void:
	T.kind = kind
	T.x = x
	T.y = y
	T.z = z
	T.r = r
	T.h = h
	T.rec = rec


## The damaged thing nearest point A (within PICK beyond its own size), into T. True when there is one.
func scan(A: Vector3) -> bool:
	T.kind = ""
	var P = G.sys("player")
	if P == null or A == Vector3.INF or A.distance_to(P.pos) > float(CraftData.REWIND.RANGE):
		return false
	var best := float(CraftData.REWIND.PICK)
	var W = G.sys("world")
	if C.trees:
		for rec in C.trees.wrecks_near(A.x, A.z, best + 3.0):
			var t: Dictionary = rec.t
			# a felled tree is found a little way along where it lay, a charred one at its trunk
			var d: float = Vector2(t.x - A.x, t.z - A.z).length() - (2.0 if rec.bits & 2 else 0.5)
			if d < best:
				best = d
				_set_t("flora", t.x, t.y, t.z, maxf(1.2, float(t.trunk_r) * 3.0 + 0.8), float(t.h), rec)
	for k in broken.size() + sites.size():
		var b: Dictionary = broken[k] if k < broken.size() else sites[k - broken.size()]
		var d := Vector2(float(b.x) - A.x, float(b.z) - A.z).length() - 0.4
		if d < best:
			best = d
			_set_t("prop", b.x, b.y, b.z, 1.1, 1.0, b)
	for o in offers:
		var d := Vector2(float(o.x) - A.x, float(o.z) - A.z).length() - float(o.r) * 0.5
		if d < best:
			best = d
			_set_t(str(o.offer), o.x, o.y, o.z, float(o.r), float(o.h), o)
	var S = _src()
	if S:
		var scars: Array = S.scars()
		for i in range(scars.size() - 1, -1, -1):
			var s: Array = scars[i]
			if absf(float(s[3])) < 0.3:
				continue
			var d := Vector2(float(s[0]) - A.x, float(s[1]) - A.z).length() - float(s[2]) * 0.6 - 1.0
			if d < best:
				best = d
				_set_t("crater", s[0], W.height_at(s[0], s[1]) if W else A.y, s[1], float(s[2]) * 1.3, absf(float(s[3])), null)
		# a crater under the aim takes its own scorch with it: burns only count where there is no crater
		if T.kind != "crater":
			for b in S.burns:
				if float(b.s) < 0.08:
					continue
				var d := Vector2(float(b.x) - A.x, float(b.z) - A.z).length() - float(b.r) * 0.7
				if d < best:
					best = d
					_set_t("burn", b.x, W.height_at(b.x, b.z) if W else A.y, b.z, float(b.r) + 1.2, float(b.s), b)
	return T.kind != ""


# ---- running one rewind -------------------------------------------------------------------------------------------

func _start() -> bool:
	var P = G.sys("player")
	var R: Dictionary = CraftData.REWIND
	var cost := roundf(float(R.MANA) + float(R.PER_M) * minf(10.0, float(T.r) + float(T.h)))
	if P == null or not P.spend_mana(cost):
		C._toast("noMana")
		return false
	var at := Vector3(T.x, T.y, T.z)
	var r := {"kind": T.kind, "pos": at, "r": float(T.r), "h": float(T.h), "t": 0.0, "dur": float(R.DUR), "step": 0,
		"logs": [], "from": [], "rec": T.rec, "sub": "", "done": false, "mt": 0.0, "s0": 0.0, "cost": cost}
	var offered: bool = T.rec is Dictionary and (T.rec as Dictionary).has("offer")
	if offered:
		_shards_from(at + Vector3(0, float(T.h) * 0.5, 0), float(T.r) + 0.4, [BLUE, Color.WHITE], 10)
	match "" if offered else str(T.kind):
		"flora":
			var res: Dictionary = C.trees.restore(T.rec, r.dur * 0.75)
			if res.is_empty():
				P.add_mana(cost)
				return false
			r.sub = res.kind
			# its logs (this session) fly back into the trunk; otherwise splinters gather from round it
			if res.kind == "rise":
				for p in T.rec.logs:
					if is_instance_valid(p) and p.alive:
						_take(p)
						r.logs.append(p)
						r.from.append(p.global_position)
				T.rec.logs = []
			if r.logs.is_empty() and res.kind != "unchar":
				_shards_from(at + Vector3(0, 0.4, 0), 2.0, WOOD, 10)
		"prop":
			broken.erase(T.rec)
			sites.erase(T.rec)
			var cols = CraftData.CATALOG.get(T.rec.type, {}).get("debrisColor")
			var pal := WOOD
			if cols is Array and not cols.is_empty():
				pal = []
				for c in cols:
					pal.append(CraftData.col(c))
			_shards_from(at, 1.2, pal, 12)
		"crater":
			_shards_from(at, float(T.r) * 0.7, EARTH, 18)
			var S = _src()
			if S:
				S.uncarve(at.x, at.z, 0.8, 1.0)   # remember it as dug
		"burn":
			r.s0 = float(T.h)
	if not offered and (r.kind == "prop" or r.kind == "crater"):
		var physics = G.sys("physics")
		if physics and physics.has_method("recall"):
			r["returning"] = physics.recall(r.kind, at, r.dur * 0.96)
			_sh_n = maxi(0, _sh_n - int(r.returning))
	run = r
	_flash = 0.0
	_watch.begin(at, r.r, r.h, P.pos)
	cd = float(R.CD)
	stats.runs += 1
	stats.kinds[T.kind] = int(stats.kinds.get(T.kind, 0)) + 1
	C._act("cast_raise")
	C._sfx("bell_small", at + Vector3(0, 1, 0), 0.7, 0.62)
	C._sfx("whoosh", at + Vector3(0, 1, 0), 0.5, 0.7)
	var cam = G.sys("camera")
	if cam and cam.has_method("fov_kick"):
		cam.fov_kick(-0.25)
	G.emit("craft:rewind", {"kind": r.kind, "sub": r.sub, "pos": at, "radius": r.r, "duration": r.dur})
	return true


## A log the rewind pulls back: off the thread, untied, flown on rails (no collisions with her).
func _take(p: CraftPart) -> void:
	if C.holding and C._hold.set.has(p):
		C.release(false)
	C.snip(p)
	p.held = true
	p.persistent = true
	p.freeze_mode = RigidBody3D.FREEZE_MODE_KINEMATIC
	p.freeze = true


func _step(dt: float) -> void:
	var r := run
	r.t += dt
	var k := clampf(r.t / r.dur, 0.0, 1.0)
	var at: Vector3 = r.pos
	# motes drawn backwards out of the ground into the target
	r.mt -= dt
	if r.mt <= 0.0:
		r.mt = 0.09
		var n := 2 if float(G.quality.get("particles", 1.0)) >= 0.7 else 1
		for i in n:
			var a := _rng.randf() * TAU
			var d: float = r.r * (0.6 + _rng.randf() * 0.6)
			var from := Vector3(at.x + cos(a) * d, at.y + 0.15 + _rng.randf() * 0.3, at.z + sin(a) * d)
			_mote(from, at + Vector3(0, 0.3 + _rng.randf() * r.h, 0), 0.75, 0.16 + _rng.randf() * 0.1, BLUE)
	match "" if r.rec is Dictionary and (r.rec as Dictionary).has("offer") else str(r.kind):
		"flora":
			# logs fly to where the trunk stands up, then go into it
			var e := clampf(k / 0.7, 0.0, 1.0)
			for i in r.logs.size():
				var p = r.logs[i]
				if not is_instance_valid(p) or not p.alive:
					continue
				if e < 1.0:
					var target := Vector3(at.x, at.y + 1.0 + e * 1.5, at.z)
					var u := e * e * (3.0 - 2.0 * e)
					var fly: Vector3 = (r.from[i] as Vector3).lerp(target, u)
					fly.y += sin(e * PI) * 1.2
					p.global_position = fly
				else:
					sparkle(p.global_position, BLUE, 0.6)
					C.remove_part(p)
		"crater":
			# the earth flows back in three steps
			var want := 0 if k < 0.35 else (1 if k < 0.65 else (2 if k < 0.95 else 3))
			var S = _src()
			while r.step < want:
				r.step += 1
				if S:
					S.uncarve(at.x, at.z, 0.8, [1.0, 0.6, 0.25, 0.0][r.step])
		"burn":
			var want := floori(k * 6.0)
			var S = _src()
			while r.step < want:
				r.step += 1
				if S:
					S.unburn(at.x, at.z, r.r, r.s0 * (1.0 - r.step / 6.0))
	_draw_shards(1.0 if r.kind == "burn" else k / 0.9)
	if k >= 1.0 and not r.done:
		r.done = true
		var offered: bool = r.rec is Dictionary and (r.rec as Dictionary).has("offer")
		var S = _src() if not offered else null
		if r.kind == "prop" and r.rec and not offered:
			var q = r.rec.get("quat")
			var p: CraftPart = C.spawn(r.rec.type, Vector3(r.rec.x, r.rec.y + 0.05, r.rec.z),
				{"basis": Basis(q) if q is Quaternion else Basis(), "sleep": true, "fixed": r.rec.has("site"), "persistent": r.rec.has("site")})
			if p:
				for i in 6:
					sparkle(p.global_position + Vector3(_rng.randf_range(-0.4, 0.4), _rng.randf_range(0.0, 0.6), _rng.randf_range(-0.4, 0.4)), BLUE, 0.7)
		if S and r.kind == "burn":
			S.unburn(at.x, at.z, r.r, 0.0)
		if S and r.kind == "crater":
			S.uncarve(at.x, at.z, 0.8, 0.0)
			S.unburn(at.x, at.z, r.r, 0.0)
		_flash = 0.6
		C._sfx("bell_small", at, 0.6, 1.25)
		G.emit("craft:restored", {"kind": r.kind, "sub": r.sub, "rec": r.rec, "pos": at})
		_draw_shards(1.0)
		run = {}


## Rewind the nearest restorable thing within REWIND.PICK of p (tests and scripted scenes; costs mana, no cooldown).
func restore_at(p: Vector3) -> bool:
	return run.is_empty() and scan(p) and _start()


# ---- shards, motes, debris ------------------------------------------------------------------------------------------

func _shards_from(at: Vector3, r: float, cols: Array, n: int) -> void:
	var W = G.sys("world")
	n = mini(int(CraftData.REWIND.SHARDS), roundi(n * clampf(float(G.quality.get("particles", 1.0)), 0.4, 1.0)))
	_sh_n = n
	var mm := _shards.multimesh
	for i in n:
		var s: Dictionary = _sh[i]
		var a := _rng.randf() * TAU
		var d := r * (0.8 + _rng.randf() * 1.2)
		var x := at.x + cos(a) * d
		var z := at.z + sin(a) * d
		s.a = Vector3(x, (W.height_at(x, z) if W else at.y) + 0.15, z)
		s.b = Vector3(at.x + (_rng.randf() - 0.5) * r * 0.4, at.y + _rng.randf() * r * 0.8, at.z + (_rng.randf() - 0.5) * r * 0.4)
		s.s = 0.12 + _rng.randf() * 0.22 * minf(2.0, r)
		s.r = _rng.randf() * 6.0
		mm.set_instance_color(i, (cols[i % cols.size()] as Color).lerp(BLUE, 0.47))


func _draw_shards(k: float) -> void:
	var mm := _shards.multimesh
	if k >= 1.0 or _sh_n == 0:
		mm.visible_instance_count = 0
		_sh_n = 0
		return
	# The splinters lift in waves. They follow a contracting arc, lose
	# their spin and arrive in sequence instead of moving as one slab.
	for i in _sh_n:
		var s: Dictionary = _sh[i]
		var delay := float(i % 6) * 0.033
		var u := clampf((k - delay) / 0.835, 0.0, 1.0)
		var e := u * u * (3.0 - 2.0 * u)
		var lift := sin(u * PI) * (0.67 + 0.17 * float(i % 5))
		var fade := maxf(0.001, 1.0 - smoothstep(0.78, 1.0, u))
		var offset: Vector3 = s.a - s.b
		var p: Vector3 = s.b + offset.rotated(Vector3.UP, e * 1.8) * (1.0 - e) + Vector3.UP * lift
		var b := Basis.from_euler(Vector3(s.r * (1.0 - e), s.r * 0.7 * (1.0 - e), 0)).scaled(Vector3.ONE * s.s * fade)
		mm.set_instance_transform(i, Transform3D(b, p))
	mm.visible_instance_count = _sh_n


func _mote(from: Vector3, to: Vector3, life: float, size: float, c: Color) -> void:
	for m in _mo:
		if m.t >= m.life:
			m.a = from
			m.b = to
			m.t = 0.0
			m.life = life
			m.s = size
			m.c = c
			m.up = 0.0
			return


## A small burst of light (craft's fallback when there is no fx system): a few motes drifting up.
func sparkle(at: Vector3, c: Color, scale: float) -> void:
	for i in 4:
		var o := Vector3(_rng.randf_range(-0.3, 0.3), _rng.randf_range(0.0, 0.2), _rng.randf_range(-0.3, 0.3)) * maxf(0.5, scale * 2.0)
		_mote(at + o, at + o * 2.0 + Vector3(0, 0.6 * scale + 0.3, 0), 0.55, 0.12 + scale * 0.25, c)


## Splinters from a broken part: a handful of pieces thrown out, falling, gone in about a second.
func debris(at: Vector3, c: Color, r: float) -> void:
	var n := roundi(clampf(4.0 + r * 8.0, 4.0, 12.0) * clampf(float(G.quality.get("particles", 1.0)), 0.4, 1.0))
	var mm := _deb.multimesh
	for i in DEBRIS:
		if n <= 0:
			break
		var d: Dictionary = _db[i]
		if d.t < d.life:
			continue
		var a := _rng.randf() * TAU
		d.p = at + Vector3(cos(a), _rng.randf() * 0.6, sin(a)) * r * 0.5
		d.v = Vector3(cos(a) * _rng.randf_range(1.5, 4.0), _rng.randf_range(2.0, 5.0), sin(a) * _rng.randf_range(1.5, 4.0))
		d.t = 0.0
		d.life = _rng.randf_range(0.8, 1.3)
		d.s = clampf(r * 0.35, 0.08, 0.3) * _rng.randf_range(0.6, 1.2)
		d.r = _rng.randf() * TAU
		d.w = _rng.randf_range(-9.0, 9.0)
		mm.set_instance_color(i, c.lerp(Color.BLACK, _rng.randf() * 0.25))
		n -= 1


func _draw_pools(dt: float) -> void:
	# motes
	_motes.begin()
	for m in _mo:
		if m.t >= m.life:
			continue
		m.t += dt
		var u: float = minf(1.0, m.t / m.life)
		var e := u * u * (3.0 - 2.0 * u)
		var a := minf(1.0, u * 5.0) * (1.0 - u * u)
		_motes.add((m.a as Vector3).lerp(m.b, e), m.s * (1.0 - 0.4 * u), Color(m.c.r, m.c.g, m.c.b, a))
	_motes.finish()
	# debris (falls with the game's gravity, bounces off nothing: short-lived)
	var mm := _deb.multimesh
	var live := 0
	for i in DEBRIS:
		var d: Dictionary = _db[i]
		if d.t >= d.life:
			mm.set_instance_transform(i, Transform3D(Basis().scaled(Vector3.ONE * 0.0001), Vector3(0, -1000, 0)))
			continue
		d.t += dt
		d.v.y -= CraftData.GRAVITY * dt
		d.p += d.v * dt
		d.r += d.w * dt
		var k := 1.0 - maxf(0.0, (d.t - d.life * 0.7) / (d.life * 0.3))
		mm.set_instance_transform(i, Transform3D(Basis(Vector3(0.3, 1, 0.2).normalized(), d.r).scaled(Vector3.ONE * d.s * k), d.p))
		live += 1
	mm.visible_instance_count = DEBRIS if live > 0 else 0


# ---- per frame ------------------------------------------------------------------------------------------------------

func update(dt: float, inp) -> void:
	cd = maxf(0.0, cd - dt)
	if not run.is_empty():
		_step(dt)
	var has := false
	if mode == "aim" and run.is_empty():
		_scan_t -= dt
		if _scan_t <= 0.0:
			_scan_t = float(CraftData.REWIND.SCAN)
			_has_t = scan(C.aim.point)
		has = _has_t
		if inp and inp.pressed("attack"):
			inp.consume("attack")
			if not has:
				C._toast("noPast", {}, 1.6)
			elif cd <= 0.0:
				_scan_t = 0.0
				_start()
	else:
		_has_t = false
	if _flash > 0.0:
		_flash = maxf(0.0, _flash - dt)
	if not run.is_empty():
		_ring_at(run.pos, run.r, 1.0, dt)
	elif has:
		_ring_at(Vector3(T.x, T.y, T.z), T.r, 0.45 + 0.15 * sin(C.time * 5.0), dt)
	elif _flash > 0.0:
		var u := 1.0 - _flash / 0.6
		_ring_at(_ring.position - Vector3(0, 0.08, 0), _ring.scale.x * (1.0 + dt * 0.35), (1.0 - u) * 1.2, dt)
	else:
		_ring_at(_ring.position - Vector3(0, 0.08, 0), _ring.scale.x, 0.0, dt)
	if not run.is_empty():
		_watch.show_at(run.t / run.dur)
	elif _watch.visible:
		_watch.show_at(1.0 + (0.6 - _flash) * 0.5 if _flash > 0.0 else -1.0)
	_warp_update()
	_draw_pools(dt)


func _ring_at(p: Vector3, r: float, k: float, dt: float) -> void:
	_spin -= dt * (2.6 if not run.is_empty() else 0.6)   # it turns the wrong way
	_ring.position = p + Vector3(0, 0.08, 0)
	_ring.rotation = Vector3(0, _spin, 0)
	_ring.scale = Vector3.ONE * maxf(0.6, r)
	_glow += (maxf(k, 0.0) - _glow) * minf(1.0, dt * 8.0)
	_ring_mat.set_shader_parameter("glow", 0.8 * _glow)
	_ring.visible = _glow > 0.02


## The ripple follows the target on screen while history runs (strength rises and falls with the run).
func _warp_update() -> void:
	var on := false
	if not run.is_empty():
		var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
		var at: Vector3 = run.pos + Vector3(0, minf(run.h, 3.0) * 0.4, 0)
		if cam and not cam.is_position_behind(at):
			var k := clampf(run.t / run.dur, 0.0, 1.0)
			var vs := get_viewport().get_visible_rect().size
			var sp := cam.unproject_position(at)
			var dist := maxf(1.0, cam.global_position.distance_to(at))
			var rad: float = maxf(2.2, float(run.r) * 1.1) / (dist * tan(deg_to_rad(cam.fov) * 0.5)) * 0.5
			_warp_mat.set_shader_parameter("center", sp / vs)
			_warp_mat.set_shader_parameter("radius", clampf(rad, 0.04, 0.6))
			_warp_mat.set_shader_parameter("strength", sin(k * PI) * 0.9)
			_warp_mat.set_shader_parameter("phase", k)
			_warp_mat.set_shader_parameter("aspect", vs.x / maxf(1.0, vs.y))
			on = k > 0.0 and k < 1.0
	_warp.visible = on


func stats_row() -> Dictionary:
	return {"mode": mode, "running": not run.is_empty(), "broken": broken.size(), "runs": stats.runs, "kinds": stats.kinds}
