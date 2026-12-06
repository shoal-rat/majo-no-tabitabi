class_name TrialPages
extends RefCounted
## 残页试炼 — the page trials of the open country (web src/gameplay/wilds-pages.js; data PAGE_SITES / PAGE_SIGHT /
## PAGE_LEAVE / PAGE_DUST in data/gen/wilds.json; words gameplay.wilds.pages.*). One site per discovery region, east → west:
## wind, thunder, fire, earth, water, ice. Each site is one loop on the element rules:
##   1. sighted  a weathered marker stone (sculpt stele_<el>, its sigil lit in the element colour, pulsing while asleep)
##               and one far glint per unread site (one MultiMesh); within PAGE_SIGHT (85 m) → 'seen': toast, map pin,
##               journal note
##   2. seal     the mechanism answers that element from her team only (any form, the small one is enough):
##               harp (wind), rod (thunder, 10.5 m tall), candles (five 'lantern' reactors, all lit), lectern (earth,
##               immune to thunder), bud (water; a solid collider so beads burst on it), spring (material water, ice).
##               Not named (flag majo_named) → the sigil stirs + toast.asleep, nothing opens. Named → 'open' (saved),
##               the mechanism's own reaction, then the guardian wakes (combat.wake_guardian(id, INF, 1.7): the circle,
##               the motes, the rise, the banner, the slow beat and the arena ring are combat's guardians.gd)
##   3. fight    combat keeps the arena (she leaves 60 m / falls → it recedes, state stays 'open'); back within
##               arena − 6 m (or a look at the stone) wakes it again after 1.0 s
##   4. page     the kill (guardian:won) → 'won': the page flutters from the body to the stone; touching it (2.3 m, the
##               broom too) or the stone's prompt → 'read': spells.learn(el, 2) (the learn ceremony) or PAGE_DUST (160)
##               when level 2 is known already. Events wilds:pageWon {id, el}, wilds:page {id, el, knew}.
## State: save.state.wilds.pages[id] = seen | open | won | read. Wake, fight and the mechanisms' mid-states (a half-lit
## candle ring) are not saved.

const PAGE_COLOR := {
	"fire": Color("#ff8a2a"), "water": Color("#58c6ff"), "ice": Color("#aee9ff"), "wind": Color("#b6f5d0"),
	"thunder": Color("#b98cff"), "earth": Color("#d6a96a"),
}
const RANK := {"seen": 1, "open": 2, "won": 3, "read": 4}
const CULL := 300.0          # mechanisms tick within this box of the camera (web: 300 m)
const PAGE_TOUCH := 2.3
const WORLD_LAYER := 1

var T
var sites: Array = []
var by_id: Dictionary = {}
var time := 0.0
var _scan_t := 0.0
var _glints: MultiMeshInstance3D
var _root: Node3D
static var _flame_outer: ShaderMaterial
static var _flame_inner: ShaderMaterial


func _init(trials) -> void:
	T = trials
	G.on("wilds:guardian", _on_guardian)
	G.on("guardian:won", _on_won)
	G.on("guardian:recede", _on_recede)


func build(parent: Node3D) -> void:
	_root = Node3D.new()
	_root.name = "pages"
	parent.add_child(_root)
	for def in T.wd().get("PAGE_SITES", []):
		if not has_method("_mech_" + str(def.mech)):
			continue
		_build(def)
	if not sites.is_empty():
		_build_glints()


# ---- small helpers -----------------------------------------------------------------------------------------------------

func _h(x: float, z: float) -> float:
	var W = G.sys("world")
	return W.height_at(x, z) if W else 0.0


## world point at local (x, z) of a site (turned by its face), y = terrain + dy
func local(s: Dictionary, x: float, z: float, dy := 0.0) -> Vector3:
	var f: float = s.def.face
	var c := cos(f)
	var sn := sin(f)
	var wx: float = float(s.def.x) + x * c + z * sn
	var wz: float = float(s.def.z) - x * sn + z * c
	return Vector3(wx, _h(wx, wz) + dy, wz)


func _collider(at: Vector3, r: float, y0: float, y1: float, tag: String) -> StaticBody3D:
	var b := StaticBody3D.new()
	b.name = tag
	b.collision_layer = WORLD_LAYER
	b.collision_mask = 0
	var cs := CollisionShape3D.new()
	var sh := CylinderShape3D.new()
	sh.radius = r
	sh.height = maxf(0.1, y1 - y0)
	cs.shape = sh
	b.add_child(cs)
	_root.add_child(b)
	b.global_position = Vector3(at.x, (y0 + y1) * 0.5, at.z)
	return b


func _register(o: Dictionary):
	var E = G.sys("elements")
	return E.register(o) if E else null


## on.hit for a mechanism: her element (any form) answers the seal.
func _answer_on(s: Dictionary, want: String) -> Callable:
	return func(_r, el, _p, h):
		if el == want and _by_player(h):
			answer(s)


static func _by_player(h) -> bool:
	if not (h is Dictionary):
		return true
	var src = h.get("source")
	return str(h.get("team", "")) == "player" or (src is String and src == "player") or (src is Object and src == G.sys("player"))


func _mesh(m: Mesh, mat: Material, at := Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = m
	mi.material_override = mat
	mi.position = at
	return mi


func _box(sx: float, sy: float, sz: float, mat: Material, at: Vector3) -> MeshInstance3D:
	var b := BoxMesh.new()
	b.size = Vector3(sx, sy, sz)
	return _mesh(b, mat, at)


func _cyl(rt: float, rb: float, h: float, mat: Material, at: Vector3, seg := 8) -> MeshInstance3D:
	var c := CylinderMesh.new()
	c.top_radius = rt
	c.bottom_radius = rb
	c.height = h
	c.radial_segments = seg
	c.rings = 1
	return _mesh(c, mat, at)


func _cone(r: float, h: float, mat: Material, at: Vector3, seg := 8) -> MeshInstance3D:
	return _cyl(0.0, r, h, mat, at, seg)


func _torus(r: float, tube: float, mat: Material, at: Vector3) -> MeshInstance3D:
	var t := TorusMesh.new()
	t.inner_radius = r - tube
	t.outer_radius = r + tube
	t.rings = 28
	t.ring_segments = 6
	var mi := _mesh(t, mat, at)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi


## a carved sculpt piece under parent (local at / rot), Glow_* pieces lit by glow. false when missing.
func _carve(parent: Node3D, file: String, glow = null, at := Vector3.ZERO, rot := Vector3.ZERO) -> bool:
	var n := TrialSculpt.make(file, {"glow": glow, "k": 1.0})
	if n == null:
		return false
	n.position = at
	n.rotation = rot
	parent.add_child(n)
	return true


func _place(s: Dictionary, g: Node3D) -> Vector3:
	var at := local(s, 0, 0)
	g.position = at
	g.rotation.y = float(s.def.face)
	s.root.add_child(g)
	return at


func _flames() -> Array:
	if _flame_outer == null:
		_flame_outer = TrialSculpt.glow_material(Color("#ff8a2a"), 1.7, {"alpha": 0.9})
		_flame_inner = TrialSculpt.glow_material(Color("#ffe0a0"), 2.2, {"alpha": 0.95})
	return [_flame_outer, _flame_inner]


# ---- the marker stone (every site) -------------------------------------------------------------------------------------

func _build_marker(s: Dictionary) -> void:
	var el := str(s.def.el)
	s.sigil = TrialSculpt.glow_material(PAGE_COLOR[el], 1.6)
	var g := Node3D.new()
	g.name = "stele"
	if not _carve(g, "stele_" + el, s.sigil):
		var stone := TrialSculpt.toon(Color("#8c877c"), {"surface": "stone"})
		g.add_child(_box(1.05, 2.3, 0.34, stone, Vector3(0, 1.05, 0)))
		g.add_child(_box(1.25, 0.32, 0.56, TrialSculpt.toon(Color("#6f6a61"), {"surface": "stone"}), Vector3(0, 0.12, 0)))
		var ring := _torus(0.3, 0.035, s.sigil, Vector3(0, 1.45, 0.18))
		ring.rotation.x = PI / 2   # upright on the stone's face (web TorusGeometry lies in xy)
		g.add_child(ring)
	# beside the mechanism, not in front of it (it would stop a cast aimed past it), its carved face turned to it
	var at := local(s, 2.9, 3.1, -0.05)
	g.position = at
	g.rotation.y = atan2(float(s.def.x) - at.x, float(s.def.z) - at.z)
	s.root.add_child(g)
	s.marker_pos = at
	_collider(at, 0.6, at.y - 0.5, at.y + 2.4, "page_stone")


# ---- mechanisms ----------------------------------------------------------------------------------------------------------

func _mech_harp(s: Dictionary) -> void:
	var g := Node3D.new()
	g.name = "harp"
	if not _carve(g, "mech_harp"):
		var stone := TrialSculpt.toon(Color("#8f8a80"), {"surface": "stone"})
		var wood := TrialSculpt.toon(Color("#6e5844"), {"surface": "wood"})
		for x in [-1.5, 1.5]:
			g.add_child(_box(0.55, 4.2, 0.55, stone, Vector3(x, 1.3, 0)))
		g.add_child(_box(3.6, 0.32, 0.42, wood, Vector3(0, 3.3, 0)))
		g.add_child(_box(3.3, 0.22, 0.36, wood, Vector3(0, 0.55, 0)))
	s.gut = TrialSculpt.glow_material(Color("#f2e8cc"), 0.55)
	s.strings = []
	for k in 7:
		var st := _cyl(0.014, 0.014, 2.55, s.gut, Vector3(-1.05 + k * 0.35, 1.93, 0), 4)
		st.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		g.add_child(st)
		s.strings.append(st)
	var at := _place(s, g)
	_collider(at, 0.35, at.y - 0.5, at.y + 3.6, "page_harp")
	s.mech_pos = at + Vector3(0, 1.9, 0)
	s.ring = 0.0
	s.reactor = _register({"owner": s, "kind": "prop", "material": "wood", "pos": at, "center": false, "radius": 2.0,
		"height": 3.6, "flammable": 0.0, "on": {"hit": _answer_on(s, "wind")}})
	s.pose = func(open: bool, _anim: bool): TrialSculpt.set_glow(s.gut, 1.4 if open else 0.55)
	s.tick = func(dt: float):
		if s.ring <= 0.0:
			return
		s.ring = maxf(0.0, s.ring - dt)
		for k in s.strings.size():
			s.strings[k].position.z = sin(time * (38.0 + k * 5.0)) * 0.03 * s.ring
	s.react = func():
		s.ring = 3.5
		T.sfx("crystal_chime", {"vol": 0.8})
		T.sfx("gust", {"vol": 0.6})
		T.burst("hit_wind", s.mech_pos)


func _mech_rod(s: Dictionary) -> void:
	var g := Node3D.new()
	g.name = "rod"
	if not _carve(g, "mech_rod"):
		var stone := TrialSculpt.toon(Color("#8a857a"), {"surface": "stone"})
		var iron := TrialSculpt.toon(Color("#3e3a38"), {"surface": "metal"})
		g.add_child(_cyl(1.5, 1.75, 4.4, stone, Vector3(0, 1.2, 0), 10))
		g.add_child(_cyl(0.06, 0.08, 6.2, iron, Vector3(0, 6.5, 0), 6))
		g.add_child(_cone(0.12, 0.5, iron, Vector3(0, 9.85, 0), 6))
		g.add_child(_cyl(0.95, 1.05, 0.26, TrialSculpt.toon(Color("#6a655c"), {"surface": "stone"}), Vector3(0, 0.13, 2.6), 12))
	s.seal = TrialSculpt.glow_material(PAGE_COLOR.thunder, 0.4)
	g.add_child(_torus(0.62, 0.05, s.seal, Vector3(0, 0.28, 2.6)))   # TorusMesh lies flat (xz), as the web's turned one
	var at := _place(s, g)
	_collider(at, 1.75, at.y - 0.5, at.y + 3.9, "page_rod")
	s.rod_top = at + Vector3(0, 9.9, 0)
	s.seal_pos = local(s, 0, 2.6, 0.3)
	s.mech_pos = at + Vector3(0, 4, 0)
	s.reactor = _register({"owner": s, "kind": "prop", "material": "metal", "pos": at, "center": false, "radius": 2.6,
		"height": 10.5, "flammable": 0.0, "on": {"hit": _answer_on(s, "thunder")}})
	s.pose = func(open: bool, _anim: bool): TrialSculpt.set_glow(s.seal, 1.5 if open else 0.4)
	s.react = func():
		var fx = G.sys("fx")
		if fx:
			fx.bolt(s.rod_top + Vector3(0, 24, 0), s.rod_top, {"color": PAGE_COLOR.thunder, "branches": 4, "dur": 0.4})
			fx.bolt(s.rod_top, s.seal_pos, {"color": PAGE_COLOR.thunder, "branches": 2, "dur": 0.35})
			fx.flash(s.rod_top, PAGE_COLOR.thunder, 6.0, 0.3, 60.0)
		T.burst("hit_thunder", s.seal_pos, {"scale": 1.4})
		T.sfx("thunder", {"vol": 0.8})
		T.sfx("zap", {"vol": 0.6})


func _mech_candles(s: Dictionary) -> void:
	var g := Node3D.new()
	g.name = "candles"
	if not _carve(g, "mech_candles"):
		var stone := TrialSculpt.toon(Color("#8f8a80"), {"surface": "stone"})
		g.add_child(_box(0.8, 1.8, 0.6, stone, Vector3(0, 0.4, 0)))
		g.add_child(_box(1.1, 0.12, 0.8, stone, Vector3(0, 1.32, 0)))
	var at := _place(s, g)
	var fl: Array = _flames()
	s.candles = []
	for k in 5:
		# each stand on its own ground (the glade is not flat), its iron foot sunk a little
		var a := k / 5.0 * TAU + 0.3
		var h := 1.0 + (k % 2) * 0.35
		var cp := local(s, sin(a) * 3.3, cos(a) * 3.3)
		var cg := Node3D.new()
		cg.position = cp
		if not _carve(cg, "mech_candle_b" if k % 2 else "mech_candle_a", null, Vector3.ZERO, Vector3(0, a * 1.7, 0)):
			var iron := TrialSculpt.toon(Color("#3e3a38"), {"surface": "metal"})
			cg.add_child(_cyl(0.16, 0.22, h + 0.4, iron, Vector3(0, h / 2 - 0.2, 0), 6))
			cg.add_child(_cyl(0.15, 0.16, 0.7, TrialSculpt.toon(Color("#f0e6cc")), Vector3(0, h + 0.4, 0), 8))
		var flame := Node3D.new()
		var outer := _cone(0.13, 0.42, fl[0], Vector3(0, 0.21, 0))
		var inner := _cone(0.07, 0.26, fl[1], Vector3(0, 0.13, 0), 6)
		for m in [outer, inner]:
			m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			flame.add_child(m)
		flame.position = Vector3(0, h + 0.76, 0)
		flame.visible = false
		cg.add_child(flame)
		s.root.add_child(cg)
		var c := {"fl": flame, "outer": outer, "lit": false, "lx": k * 1.7, "pos": cp + Vector3(0, h + 0.76, 0)}
		var light_fn := func(_a = null, _b = null, _c = null): return _light_candle(s, c)
		c.reactor = _register({"owner": s, "kind": "lantern", "material": "wood", "pos": c.pos - Vector3(0, 0.4, 0),
			"radius": 0.7, "height": 0.8, "on": {"ignite": light_fn, "light": light_fn, "extinguish": func(_r = null, _i = null): return false}})
		_collider(c.pos, 0.22, c.pos.y - 2.0, c.pos.y + 0.1, "page_candle")
		s.candles.append(c)
	s.mech_pos = at + Vector3(0, 1.4, 0)
	_collider(at, 0.55, at.y - 0.5, at.y + 1.5, "page_lectern")
	s.pose = func(open: bool, anim: bool):
		for c in s.candles:
			c.lit = (c.lit or open) if anim else open
			c.fl.visible = c.lit
	s.tick = func(_dt: float):
		for c in s.candles:
			if c.lit:
				c.outer.scale = Vector3(1, 1 + 0.18 * sin(time * 11.0 + c.lx), 1)
				c.fl.rotation.y = time * 1.3
	s.react = func():
		T.burst("embers", s.mech_pos, {"scale": 1.2})
		T.sfx("lantern_ignite", {"vol": 0.8})
		for c in s.candles:
			T.burst("ignite", c.pos, {"scale": 0.9})


func _light_candle(s: Dictionary, c: Dictionary) -> bool:
	if c.lit:
		return true
	c.lit = true
	c.fl.visible = true
	T.burst("ignite", c.pos, {"scale": 0.6})
	T.sfx("ignite", {"vol": 0.5, "pos": c.pos})
	var all := true
	for x in s.candles:
		all = all and x.lit
	if all:
		answer(s)
	return true


func _mech_lectern(s: Dictionary) -> void:
	var g := Node3D.new()
	g.name = "lectern"
	var dark := TrialSculpt.toon(Color("#6d685f"), {"surface": "stone"})
	if not _carve(g, "mech_lectern_ring"):
		for k in 9:
			var a := k / 9.0 * TAU
			var st := _box(0.9, 0.7, 0.55, dark, Vector3(sin(a) * 2.3, -0.2, cos(a) * 2.3))
			st.rotation.y = a
			g.add_child(st)
	# the lectern itself sinks into the ground; only its slanted top shows until earth lifts it
	var lec := Node3D.new()
	s.leaf = TrialSculpt.glow_material(PAGE_COLOR.earth, 0.35)
	if _carve(lec, "mech_lectern"):
		var glyph := _torus(0.15, 0.022, s.leaf, Vector3(0, 1.35 + 0.228 * cos(-0.32), 0.05 + 0.228 * sin(-0.32)))
		glyph.rotation.x = -0.32
		lec.add_child(glyph)
	else:
		lec.add_child(_box(0.7, 1.3, 0.6, TrialSculpt.toon(Color("#8f8a80"), {"surface": "stone"}), Vector3(0, 0.65, 0)))
		var top := _box(1.1, 0.16, 0.8, dark, Vector3(0, 1.35, 0.05))
		top.rotation.x = -0.32
		lec.add_child(top)
	lec.position.y = -1.0
	g.add_child(lec)
	s.lec = lec
	var at := _place(s, g)
	s.mech_pos = at + Vector3(0, 0.6, 0)
	s.base = at
	s.col = null
	s.rise = -1.0
	s.reactor = _register({"owner": s, "kind": "prop", "material": "stone", "pos": at, "center": false, "radius": 2.0,
		"height": 1.6, "flammable": 0.0, "immune": ["thunder"],
		"on": {"hit": _answer_on(s, "earth")}})
	s.pose = func(open: bool, anim: bool):
		TrialSculpt.set_glow(s.leaf, 1.3 if open else 0.35)
		if open and not anim:
			s.rise = 1.0
			s.lec.position.y = 0.0
		if not open:
			s.rise = -1.0
			s.lec.position.y = -1.0
			if s.col:
				s.col.queue_free()
				s.col = null
		if open and s.col == null:
			s.col = _collider(s.base, 0.55, s.base.y - 0.5, s.base.y + 1.45, "page_lectern")
	s.tick = func(dt: float):
		if s.rise < 0.0 or s.rise >= 1.0:
			return
		s.rise = minf(1.0, s.rise + dt * 0.7)
		s.lec.position.y = -1.0 * pow(1.0 - s.rise, 2.0)
		s.lec.rotation.z = sin(time * 30.0) * 0.01 * (1.0 - s.rise)
		if randf() < 0.3:
			T.burst("dust", s.mech_pos)
	s.react = func():
		s.rise = 0.0
		T.sfx("rumble", {"vol": 0.8})
		T.sfx("rock_fall", {"vol": 0.5})
		T.burst("dust_ring", s.base, {"scale": 1.3})
		var fx = G.sys("fx")
		if fx:
			fx.shake(0.25, 0.5)


func _mech_bud(s: Dictionary) -> void:
	var g := Node3D.new()
	g.name = "bud"
	var carved := _carve(g, "mech_basin")
	if not carved:
		var stone := TrialSculpt.toon(Color("#8f8a80"), {"surface": "stone"})
		for k in 14:
			var a := k / 14.0 * TAU
			var st := _box(0.95, 1.0, 0.5, stone, Vector3(sin(a) * 2.7, -0.1, cos(a) * 2.7))
			st.rotation.y = a
			g.add_child(st)
		g.add_child(_cyl(2.6, 2.6, 0.06, TrialSculpt.toon(Color("#6e5a44")), Vector3(0, 0.02, 0), 24))
	if not _carve(g, "mech_bud_stem"):
		g.add_child(_cyl(0.12, 0.16, 1.0, TrialSculpt.toon(Color("#5d7a3e")), Vector3(0, 0.5, 0), 6))
	s.pad_mat = TrialSculpt.toon(Color("#8a7a52"), {"surface": "leaf"})   # recoloured when it blooms: its own material
	var pad := _lily_pad()
	for k in 4:
		var a := k * 1.7 + 0.4
		var p := _mesh(pad, s.pad_mat, Vector3(sin(a) * 1.5, 0.08, cos(a) * 1.5))
		p.rotation.y = a * 2.3
		g.add_child(p)
	# five petals hinged at the base of the bud; closed they make a tall pale bud, open they fan out
	s.petals = []
	var bud := Node3D.new()
	bud.position.y = 1.0
	for k in 5:
		var hinge := Node3D.new()
		hinge.rotation.y = k / 5.0 * TAU
		var tilt := Node3D.new()
		if not _carve(tilt, "mech_bud_petal"):
			var petal := MeshInstance3D.new()
			var sm := SphereMesh.new()
			sm.radius = 0.36
			sm.height = 0.72
			petal.mesh = sm
			petal.material_override = TrialSculpt.toon(Color("#f4dce6"), {"emission": Color("#3a2030")})
			petal.position = Vector3(0, 0.62, 0.12)
			petal.scale = Vector3(0.7, 1.7, 0.3)
			tilt.add_child(petal)
		hinge.add_child(tilt)
		bud.add_child(hinge)
		s.petals.append(tilt)
	s.heart = TrialSculpt.glow_material(PAGE_COLOR.water, 0.2)
	var hs := SphereMesh.new()
	hs.radius = 0.2
	hs.height = 0.4
	bud.add_child(_mesh(hs, s.heart, Vector3(0, 0.35, 0)))
	g.add_child(bud)
	s.water_mat = TrialSculpt.glow_material(Color("#6fb8d8"), 0.9, {"alpha": 0.78})
	s.water = _cyl(2.55, 2.55, 0.05, s.water_mat, Vector3.ZERO, 28)
	s.water.visible = false
	s.water.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	g.add_child(s.water)
	var at := _place(s, g)
	s.mech_pos = at + Vector3(0, 1.2, 0)
	_collider(at, 0.55, at.y - 0.5, at.y + 2.3, "page_bud")
	s.bloom = 0.0
	s.blooming = false
	s.reactor = _register({"owner": s, "kind": "prop", "material": "wood", "pos": at, "center": false, "radius": 2.8,
		"height": 2.2, "flammable": 0.0, "on": {"hit": _answer_on(s, "water")}})
	_bud_open(s, 0.0)
	s.pose = func(open: bool, anim: bool):
		if anim:
			return
		s.blooming = false
		s.bloom = 1.0 if open else 0.0
		_bud_open(s, s.bloom)
		s.pad_mat.set_shader_parameter("albedo", Color("#6a9a48") if open else Color("#8a7a52"))
	s.tick = func(dt: float):
		if not s.blooming or s.bloom >= 1.0:
			return
		s.bloom = minf(1.0, s.bloom + dt * 0.45)
		_bud_open(s, 1.0 - pow(1.0 - s.bloom, 2.0))
	s.react = func():
		s.blooming = true
		s.bloom = 0.0
		s.pad_mat.set_shader_parameter("albedo", Color("#6a9a48"))
		T.sfx("splash", {"vol": 0.7})
		T.sfx("bubble", {"vol": 0.6})
		T.burst("splash", s.mech_pos, {"scale": 1.4})


func _bud_open(s: Dictionary, k: float) -> void:
	for p in s.petals:
		p.rotation.x = 0.12 + k * 1.05
	s.water.visible = k > 0.0
	s.water.position.y = -0.1 + 0.32 * k
	TrialSculpt.set_glow(s.heart, 0.2 + 1.4 * k)


## a lily pad: a disc with a notch cut to its middle, its rim curled up a little (radius 0.5)
static func _lily_pad() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := 20
	var a0 := 0.22
	var span := TAU - 0.44
	for i in n:
		var a := a0 + span * i / n
		var b := a0 + span * (i + 1) / n
		for v in [Vector3.ZERO, Vector3(cos(b), 0, sin(b)) * 0.5, Vector3(cos(a), 0, sin(a)) * 0.5]:
			var r := Vector2(v.x, v.z).length()
			st.set_normal(Vector3.UP)
			st.add_vertex(Vector3(v.x, 0.015 + 0.05 * pow(r / 0.5, 3.0), v.z))
	st.generate_normals()
	return st.commit()


func _mech_spring(s: Dictionary) -> void:
	var g := Node3D.new()
	g.name = "spring"
	if not _carve(g, "mech_spring"):
		var rock := TrialSculpt.toon(Color("#7f7a72"), {"surface": "stone"})
		for p in [[0, 1.6, -1.6, 2.4, 2.0, 1.4], [-1.9, 1.0, -1.4, 1.5, 1.4, 1.3], [1.8, 1.2, -1.5, 1.4, 1.6, 1.2]]:
			var b := _box(1, 1, 1, rock, Vector3(p[0], p[1], p[2]))
			b.scale = Vector3(p[3], p[4], p[5])
			g.add_child(b)
		g.add_child(_cyl(1.25, 1.35, 0.42, TrialSculpt.toon(Color("#8f8a80"), {"surface": "stone"}), Vector3(0, 0.21, 1.0), 14))
	# the falling sheet: a narrow ribbon with scrolling streaks; frozen it holds still and turns to rime
	s.sheet = ShaderMaterial.new()
	s.sheet.shader = load("res://systems/trials/spring_sheet.gdshader")
	s.sheet.render_priority = 2
	var q := QuadMesh.new()
	q.size = Vector2(0.62, 2.85)
	var sheet := _mesh(q, s.sheet, Vector3(0, 1.55, 0.2))
	sheet.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	g.add_child(sheet)
	s.basin = TrialSculpt.toon(Color("#6fb8d8"), {"surface": "none", "look": {"spec": 1.0, "specPower": 70.0, "rim": 0.5}})
	g.add_child(_cyl(1.12, 1.12, 0.04, s.basin, Vector3(0, 0.36, 1.0), 20))
	s.icicles = Node3D.new()
	s.icicles.visible = false
	var ice := TrialSculpt.toon(Color("#dff4ff"), {"emission": Color("#204050")})
	for k in 5:
		var ic := _cone(0.07, 0.5 + (k % 3) * 0.2, ice, Vector3(-0.2 + k * 0.1, 2.75, -0.05), 5)
		ic.rotation.x = PI
		s.icicles.add_child(ic)
	g.add_child(s.icicles)
	_place(s, g)
	var back := local(s, 0, -1.6)
	_collider(back, 2.4, back.y - 0.5, back.y + 4.2, "page_spring")
	s.mech_pos = local(s, 0, 0.2, 1.4)
	s.ice = 0.0
	s.freezing = false
	s.reactor = _register({"owner": s, "kind": "prop", "material": "water", "pos": local(s, 0, 0.4), "center": false,
		"radius": 1.5, "height": 3.2, "flammable": 0.0, "on": {"hit": _answer_on(s, "ice")}})
	s.pose = func(open: bool, anim: bool):
		if anim:
			return
		s.freezing = false
		s.ice = 1.0 if open else 0.0
		s.sheet.set_shader_parameter("ice", s.ice)
		s.icicles.visible = open
		s.basin.set_shader_parameter("albedo", Color("#d6eefa") if open else Color("#6fb8d8"))
	s.tick = func(dt: float):
		s.sheet.set_shader_parameter("t", time)
		if s.freezing and s.ice < 1.0:
			s.ice = minf(1.0, s.ice + dt * 1.4)
			s.sheet.set_shader_parameter("ice", s.ice)
			if s.ice >= 1.0:
				s.icicles.visible = true
	s.react = func():
		s.freezing = true
		s.ice = 0.0
		s.basin.set_shader_parameter("albedo", Color("#d6eefa"))
		T.sfx("freeze", {"vol": 0.8})
		T.burst("shatter_ice", s.mech_pos, {"scale": 1.2})
		T.burst("steam", s.mech_pos)


# ---- the far glint (one quad per site, one draw) ---------------------------------------------------------------------------

func _build_glints() -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	var q := QuadMesh.new()
	q.size = Vector2(2, 2)
	mm.mesh = q
	mm.instance_count = sites.size()
	for s in sites:
		mm.set_instance_transform(s.slot, Transform3D(Basis(), s.marker_pos + Vector3(0, 3.2, 0)))
		var c: Color = PAGE_COLOR[str(s.def.el)]
		mm.set_instance_custom_data(s.slot, Color(c.r, c.g, c.b, 1.0))
	_glints = MultiMeshInstance3D.new()
	_glints.name = "page_glints"
	_glints.multimesh = mm
	var m := ShaderMaterial.new()
	m.shader = load("res://systems/trials/glint.gdshader")
	_glints.material_override = m
	_glints.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_glints.extra_cull_margin = 16384.0
	_root.add_child(_glints)


func _glint_on(s: Dictionary, on: bool) -> void:
	s.glint = on
	if _glints == null:
		return
	var c: Color = PAGE_COLOR[str(s.def.el)]
	_glints.multimesh.set_instance_custom_data(s.slot, Color(c.r, c.g, c.b, 1.0 if on else 0.0))


func glint_on(id: String) -> bool:
	var s = by_id.get(id)
	return s != null and _glints != null and bool(s.get("glint", true))


# ---- the page ----------------------------------------------------------------------------------------------------------------

func _build_page(s: Dictionary) -> void:
	var g := Node3D.new()
	g.name = "page_" + str(s.def.id)
	var paper := TrialSculpt.toon(Color("#f3e8cc"), {"emission": Color("#3a3020"), "surface": "paper"})
	var q := QuadMesh.new()
	q.size = Vector2(0.42, 0.56)
	for flip in [0.0, PI]:
		var sheet := _mesh(q, paper)
		sheet.rotation.y = flip
		sheet.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		g.add_child(sheet)
	s.page_glow = TrialSculpt.glow_material(PAGE_COLOR[str(s.def.el)], 1.2, {"alpha": 0.5})
	g.add_child(_mesh(_annulus(0.36, 0.5, 28), s.page_glow, Vector3(0, 0, -0.01)))
	g.visible = false
	_root.add_child(g)
	s.page = g
	s.page_from = s.center
	s.page_to = s.center
	s.page_t = 1.0


static func _annulus(r0: float, r1: float, n: int) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in n:
		var a := TAU * i / n
		var b := TAU * (i + 1) / n
		var p := [Vector3(cos(a) * r0, sin(a) * r0, 0), Vector3(cos(a) * r1, sin(a) * r1, 0), Vector3(cos(b) * r1, sin(b) * r1, 0), Vector3(cos(b) * r0, sin(b) * r0, 0)]
		for v in [p[0], p[1], p[2], p[0], p[2], p[3]]:
			st.set_normal(Vector3.BACK)
			st.add_vertex(v)
	return st.commit()


func _show_page(s: Dictionary, from) -> void:
	s.page.visible = true
	var f: Vector3 = from if from is Vector3 else s.center
	f.y = maxf(f.y, _h(f.x, f.z) + 1.4)
	s.page_from = f
	s.page_to = Vector3(s.center.x, _h(s.center.x, s.center.z) + 1.5, s.center.z)
	s.page_t = 0.0 if from is Vector3 else 1.0


# ---- state -------------------------------------------------------------------------------------------------------------------

func state(id: String):
	var w = T.wstate()
	var v = w.pages.get(id) if w else null
	return v if v is String else null


func rank(s: Dictionary) -> int:
	return int(RANK.get(state(str(s.def.id)), 0))


func _set_state(s: Dictionary, v: String) -> void:
	var w = T.wstate()
	if w:
		w.pages[str(s.def.id)] = v
	T.markers_dirty = true
	var wl = G.sys("wilds")
	if wl and "markers_dirty" in wl:
		wl.markers_dirty = true


func _named() -> bool:
	return T.flag("majo_named")


func _name(s: Dictionary) -> String:
	return T.tt("pages." + str(s.def.id) + ".name")


func _guardian_name(s: Dictionary) -> String:
	var id := str(s.def.id)
	return G.t("combat.elite." + id) + G.t("combat.enemy." + id)


# ---- the loop ----------------------------------------------------------------------------------------------------------------

## The mechanism heard its element. A sleeping seal (not yet a witch) only stirs; else the guardian wakes.
func answer(s: Dictionary) -> void:
	if rank(s) >= RANK.open or s.phase != "idle":
		return
	var el := str(s.def.el)
	if not _named():
		if time - float(s.get("stir_t", -99.0)) > 6.0:
			s.stir_t = time
			T.toast(T.tt("pages.toast.asleep"), {"icon": el, "dur": 4.5})
			T.burst("charge_done", s.mech_pos, {"color": PAGE_COLOR[el]})
			TrialSculpt.set_glow(s.sigil, 2.4)
		return
	_set_state(s, "open")
	if s.has("react"):
		s.react.call()
	if s.has("pose"):
		s.pose.call(true, true)   # anim: a mechanism with its own animation (lectern, bud, spring) is left to react()
	TrialSculpt.set_glow(s.sigil, 2.2)
	T.toast(T.tt("pages.toast.seal"), {"icon": el, "dur": 3.5})
	_wake(s, 1.7)
	G.emit("wilds:seal", {"id": str(s.def.id), "el": el})


func _wake(s: Dictionary, delay: float) -> void:
	var C = G.sys("combat")
	if C == null or not C.has_method("wake_guardian"):
		return
	var id := str(s.def.id)
	s.phase = "waking"
	var e = C.wake_guardian(id, Vector3.INF, delay)
	if e != null:
		s.phase = "fight"
		s.guardian = e
	elif C.get("guardians") and C.guardians.phase_of(id) == "idle":
		s.phase = "idle"   # it could not rise (no such combat type): the seal stays open, the stone can try again


func _site_of(ev):
	if not (ev is Dictionary):
		return null
	return by_id.get(str(ev.get("id", "")))


func _on_guardian(ev) -> void:
	var s = _site_of(ev)
	if s == null:
		return
	s.phase = "fight"
	s.guardian = ev.get("enemy")


func _on_won(ev) -> void:
	var s = _site_of(ev)
	if s == null:
		return
	s.guardian = null
	s.phase = "page"
	_set_state(s, "won")
	var p = ev.get("pos")
	_show_page(s, p if p is Vector3 else s.center)
	T.sfx("stinger_victory", {"vol": 0.7})
	T.toast_later(1.4, func(): return T.tt("pages.toast.page"), {"icon": "journal", "dur": 4.0})
	G.emit("wilds:pageWon", {"id": str(s.def.id), "el": str(s.def.el)})


func _on_recede(ev) -> void:
	var s = _site_of(ev)
	if s == null or s.phase == "page":
		return
	s.guardian = null
	s.phase = "idle"


func read(s: Dictionary, o: Dictionary = {}) -> bool:
	if rank(s) >= RANK.read:
		return false
	var el := str(s.def.el)
	var id := str(s.def.id)
	_set_state(s, "read")
	s.page.visible = false
	s.phase = "idle"
	TrialSculpt.set_glow(s.sigil, 1.0)
	_glint_on(s, false)
	var SP = G.sys("spells")
	var knew: bool = SP != null and int(SP.level(el)) >= 2
	var silent: bool = o.get("silent", false)
	var at: Vector3 = s.page_to
	if not silent:
		T.burst("levelup", at)
		T.sfx("ui_page", {"vol": 0.7})
		T.toast(T.tt("pages." + id + ".page"), {"icon": "journal", "dur": 8.0})
	if knew:
		T.pay({"dust": int(T.wd().get("PAGE_DUST", 160))}, at)
		if not silent:
			T.toast_later(1.2, func(): return T.tt("pages.toast.known", {"name": G.t("spells.book." + el + ".big")}), {"icon": el, "dur": 4.5})
	elif SP:
		SP.learn(el, 2, silent)
	G.emit("wilds:page", {"id": id, "el": el, "knew": knew})
	T.save_quiet()
	return true


func sight(s: Dictionary, o: Dictionary = {}) -> bool:
	if rank(s) >= RANK.seen:
		return false
	_set_state(s, "seen")
	if not o.get("silent", false):
		T.toast(T.tt("pages.toast.seen", {"name": _name(s)}), {"icon": str(s.def.el), "dur": 4.5})
		T.sfx("ui_page", {"vol": 0.5})
	return true


func look(s: Dictionary) -> void:
	var st = state(str(s.def.id))
	var el := str(s.def.el)
	var id := str(s.def.id)
	if st == "read":
		T.toast(T.tt("pages." + id + ".after"), {"icon": el, "dur": 5.0})
	elif st == "won":
		read(s)
	elif not _named():
		T.toast(T.tt("pages.toast.asleep"), {"icon": el, "dur": 5.0})
	elif st == "open" and s.phase == "idle":
		_wake(s, 1.0)
	elif G.sys("spells") == null or int(G.sys("spells").level(el)) < 1:
		T.toast(T.tt("pages.toast.unknown", {"el": G.t("core.element." + el)}), {"icon": el, "dur": 5.0})
	else:
		T.toast(T.tt("pages." + id + ".hint"), {"icon": el, "dur": 6.0})


# ---- build -------------------------------------------------------------------------------------------------------------------

func _build(def: Dictionary) -> void:
	var s := {"def": def, "phase": "idle", "guardian": null, "slot": sites.size(), "region": _region_of(float(def.x), float(def.z))}
	s.center = Vector3(float(def.x), _h(float(def.x), float(def.z)), float(def.z))
	var r := Node3D.new()
	r.name = "site_" + str(def.id)
	_root.add_child(r)
	s.root = r
	_build_marker(s)
	call("_mech_" + str(def.mech), s)
	_build_page(s)
	var I = G.sys("interact")
	if I:
		s.interact = I.add({
			"get_pos": func(_o = null): return s.marker_pos + Vector3(0, 1.2, 0),
			"radius": 2.8, "priority": 2,
			"enabled": func(): return s.phase != "waking" and s.phase != "fight",
			"prompt": func(): return T.tt("prompt.pageTake") if state(str(def.id)) == "won" else T.tt("prompt.pageStone"),
			"on_interact": func(): look(s),
		})
	sites.append(s)
	by_id[str(def.id)] = s


static func _region_of(x: float, z: float) -> String:
	if x >= 1850.0:
		return "coast"
	if x >= 850.0:
		return "moor"
	if x >= -150.0:
		return "heart"
	if x >= -1450.0:
		return "crags" if z < -150.0 else "vale"
	return "west"


# ---- system ------------------------------------------------------------------------------------------------------------------

func start() -> void:
	var C = G.sys("combat")
	for s in sites:
		if (s.phase == "fight" or s.phase == "waking") and C:
			var e = C.guardians.foe_of(str(s.def.id)) if C.get("guardians") else null
			if e:
				C.guardian_recede(e, true)
		var r := rank(s)
		if s.has("pose"):
			s.pose.call(r >= RANK.open, false)
		TrialSculpt.set_glow(s.sigil, 1.0 if r >= RANK.read else (2.2 if r >= RANK.open else 0.8))
		_glint_on(s, r < RANK.read)
		s.page.visible = false
		s.phase = "idle"
		s.guardian = null
		if r == RANK.won:
			_show_page(s, null)
			s.phase = "page"


func update(dt: float, playing: bool) -> void:
	time += dt
	var cam := G.camera.global_position if G.camera and G.camera.is_inside_tree() else Vector3.INF
	var P = G.sys("player")
	for s in sites:
		var near: bool = cam != Vector3.INF and absf(cam.x - s.center.x) < CULL and absf(cam.z - s.center.z) < CULL
		if near:
			if s.has("tick"):
				s.tick.call(dt)
			if rank(s) < RANK.open:
				TrialSculpt.set_glow(s.sigil, 0.6 + 0.35 * sin(time * 2.2 + s.slot))
		if s.phase == "page" and s.page.visible:
			s.page_t = minf(1.0, s.page_t + dt * 0.5)
			var k: float = 1.0 - pow(1.0 - s.page_t, 2.0)
			var p: Vector3 = (s.page_from as Vector3).lerp(s.page_to, k)
			p.y += sin(time * 1.8) * 0.08 + (1.0 - k) * sin(time * 5.0) * 0.2
			s.page.position = p
			s.page.rotation = Vector3(sin(time * 1.3) * 0.15, time * 0.9, sin(time * 0.8) * 0.1)
			TrialSculpt.set_glow(s.page_glow, 0.9 + 0.4 * sin(time * 3.0))
			if playing and P and p.distance_to(P.pos + Vector3(0, 0.9, 0)) < PAGE_TOUCH:
				read(s)
		elif s.phase == "idle" and playing and P and state(str(s.def.id)) == "open" and _named() \
				and Vector2(P.pos.x - s.center.x, P.pos.z - s.center.z).length() < float(s.def.arena) - 6.0 \
				and absf(P.pos.y - s.center.y) < 20.0:
			_wake(s, 1.0)
	if playing and P:
		_scan_t -= dt
		if _scan_t <= 0.0:
			_scan_t = 0.4
			var sight_m := float(T.wd().get("PAGE_SIGHT", 85))
			for s in sites:
				if rank(s) < RANK.seen and Vector2(P.pos.x - s.center.x, P.pos.z - s.center.z).length() < sight_m \
						and absf(P.pos.y - s.center.y) < 140.0:
					sight(s)


# ---- providers ---------------------------------------------------------------------------------------------------------------

func markers(out: Array) -> void:
	for s in sites:
		var r := rank(s)
		if r == 0:
			continue
		out.append({"x": s.center.x, "z": s.center.z, "icon": str(s.def.el), "label": _name(s),
			"kind": "place" if r >= RANK.read else "collectible",
			"color": "#9b8a6a" if r >= RANK.read else "#" + (PAGE_COLOR[str(s.def.el)] as Color).to_html(false)})


## Journal (lore provider): one note per site sighted — where it is, what the seal wants, what the page said.
func notes() -> Array:
	var out: Array = []
	for s in sites:
		var id := str(s.def.id)
		var st = state(id)
		if st == null:
			continue
		var text := ""
		if st == "read":
			text = T.tt("pages." + id + ".page")
		elif st == "won":
			text = T.tt("pages.journal.won")
		elif st == "open":
			text = T.tt("pages.journal.open", {"name": _guardian_name(s), "trick": T.tt("pages." + id + ".trick")})
		else:
			text = T.tt("pages." + id + ".hint") + ("" if _named() else T.tt("pages.journal.asleep"))
		out.append({"id": id, "title": T.tt("pages.journal.title", {"name": _name(s), "region": T.tt("region." + str(s.region))}), "text": text})
	return out


## Journal page places (the 「旅途见闻」 page lists them per region).
func places(region: String) -> Array:
	var out: Array = []
	for s in sites:
		if s.region == region and rank(s) >= RANK.seen:
			out.append({"id": str(s.def.id), "name": _name(s), "scale": "large"})
	return out


func counts() -> Dictionary:
	var n := 0
	for s in sites:
		if rank(s) >= RANK.read:
			n += 1
	return {"read": n, "of": sites.size()}


func get_site(id: String):
	return by_id.get(id)


func phase(id: String) -> String:
	var s = by_id.get(id)
	return str(s.phase) if s else ""


func guardian(id: String):
	var s = by_id.get(id)
	return s.guardian if s else null


# tests / debug
func sight_id(id: String, o: Dictionary = {}) -> bool:
	return sight(by_id[id], o) if by_id.has(id) else false


func answer_id(id: String) -> void:
	if by_id.has(id):
		answer(by_id[id])


func read_id(id: String, o: Dictionary = {}) -> bool:
	return read(by_id[id], o) if by_id.has(id) else false
