extends RefCounted
## The landmark puzzles of the open country: the web's 17 (src/gameplay/wilds-puzzles.js; PUZZLES in data/gen/wilds.json)
## and the chains of this client (data/wilds_extra.json).
## Every puzzle is answered by the element system's own rules (G.sys("elements") reactors), never by a scripted key:
##   beacon  fire / sun lights the basket or lamp (a 'lantern' reactor)        → the sealed chest beside it opens
##   bramble fire burns the dry thicket away (wood, burnout)                    → the chest it hid
##   rubble  thunder on stone, earth ≥ 1.1 or a heavy blow shatters it          → the chest under it
##   drift   ice on the pool (a water reactor) freezes the drifting chest       → open it before the ice melts
##   ember   water or ice (or rain) quenches the embers                         → the chest cools
##   circle  wet stones conduct: one thunder strike charging all 13 stones       → the chest rises
##   wheel   gusts spin the wind wheel (three in quick succession)              → the lid lifts
##   lantern fire warms the sky lantern: it rises and drifts on the wind         → catch it (never lost)
##   chain   several things one after the other (systems/regions/chain.gd)       → the chest rises
## State wstate().puzzles[id]: "solved" (mechanism done, chest unopened) | "open" (looted). Mid-states (a frozen pool,
## a flying lantern) are not saved: they are physical and simply happen again. Positions: data/wilds_sites.json.

const Props = preload("res://systems/wilds/props.gd")
const VIS := 260.0                       # puzzle props draw within this (web chest cull 220 m + a margin)
const RUBBLE_TINT := {"pass_rockfall": Color("#908b82"), "old_quarry": Color("#a3977f"), "south_aqueduct": Color("#a09a8e")}
const NEUTRAL := 0.608                   # the sculpt GLB's neutral grey (web rock-family NEUTRAL ~#9b9b9b)
const DEEP := 1.4                        # m a hidden chest comes up from
const KNOTTED := 3                       # the chains that have a knot in the box: the first three she opens

var W                                    # the wilds system
var list: Array = []                     # runtime records {def, kind, pos, chest, ...}
var by_id: Dictionary = {}
var time := 0.0
var _sites: Dictionary = {}
var _briar_mats: Dictionary = {}
var _fresh := false                      # built and not yet started: start() need not rebuild


func _init(wilds) -> void:
	W = wilds


func _E():
	return G.sys("elements")


func init() -> void:
	for r in W.SITES.get("puzzles", []):
		_sites[str(r.id)] = r
	for def in W.puzzle_defs():
		if not W.LM.has(str(def.lm)) or not has_method("_k_" + str(def.kind)):
			continue
		var p := _build(def)
		list.append(p)
		by_id[p.id] = p
	_fresh = true


func _build(def: Dictionary) -> Dictionary:
	var id := str(def.id)
	var p := {"def": def, "id": id, "kind": str(def.kind), "lm": str(def.lm), "seen": false, "site": _sites.get(id, {}),
		"root": Node3D.new()}
	p.root.name = id
	W.root.add_child(p.root)
	call("_k_" + p.kind, p)
	_cap_range(p.root)
	return p


## Take a puzzle out of the world: its nodes, reactors, hotspots and light.
func _teardown(p: Dictionary) -> void:
	var E = _E()
	_unregister(p)
	for s in p.get("stones", []):
		if s is Dictionary and s.get("reactor") != null and E:
			E.unregister(s.reactor)
			s.reactor = null
	var I = G.sys("interact")
	for k in ["interact", "look"]:
		if p.get(k) != null and I:
			I.remove(p[k])
		p[k] = null
	if p.get("light_h") != null and E and E.has_method("remove_light"):
		E.remove_light(p.light_h)
	p.light_h = null
	var r = p.get("root")
	if r is Node and is_instance_valid(r):
		if r.get_parent():
			r.get_parent().remove_child(r)
		r.queue_free()
	# The callbacks on this retired record close over the same dictionary.
	# Dropping the node alone leaves the rune mesh and its material alive.
	p.clear()


## Every journey: the puzzles as the save has them. The first one finds them as built; later ones (a new journey or
## a load in the same session) rebuild every puzzle first, so what an earlier journey burnt, froze or broke is back.
func start() -> void:
	if not _fresh:
		for i in list.size():
			var old: Dictionary = list[i]
			var def: Dictionary = old.def
			_teardown(old)
			var p := _build(def)
			list[i] = p
			by_id[p.id] = p
	_fresh = false
	for p in list:
		var fn = p.get("restore")
		if fn is Callable and (fn as Callable).is_valid():
			fn.call()


# ---- state ------------------------------------------------------------------------------------------------------------

func state(id: String):
	var s = W.wstate().puzzles.get(id)
	return s if s != null else null


func _st(p: Dictionary) -> String:
	return str(W.wstate().puzzles.get(p.id, ""))


func _solved(p: Dictionary) -> bool:
	var s := _st(p)
	return s == "solved" or s == "open"


func _set_state(p: Dictionary, s: String) -> void:
	W.wstate().puzzles[p.id] = s


func get_p(id: String):
	return by_id.get(id)


## A solved mechanism and the actual chest can stand on different rocks.
## Only offer rewards that the player has already revealed.
func nearby_reward(at: Vector3) -> Vector3:
	var found := Vector3.INF
	var best := 36.0 * 36.0
	var states: Dictionary = W.wstate().puzzles
	for id in states:
		if states[id] != "solved":
			continue
		var p = by_id.get(id)
		if not p or not p.get("chest") or not p.chest.group.visible:
			continue
		var pos: Vector3 = p.chest.group.global_position
		var d := at.distance_squared_to(pos)
		if d < best:
			found = pos
			best = d
	return found


func counts() -> Dictionary:
	var n := 0
	for p in list:
		if _st(p) == "open":
			n += 1
	return {"open": n, "of": list.size()}


# ---- placement --------------------------------------------------------------------------------------------------

func _v(a) -> Vector3:
	return Vector3(float(a[0]), float(a[1]), float(a[2])) if a is Array and a.size() >= 3 else Vector3.INF


## the exported world position for key (pos / chest / center / home), else the record resolved here
func _at(p: Dictionary, key: String, rec_key: String) -> Vector3:
	var v := _v(p.site.get(key))
	if v != Vector3.INF:
		return v
	var rec = p.def.get(rec_key)
	return W.resolve_at(p.lm, rec) if rec is Dictionary else W.resolve_at(p.lm, {"x": 0, "z": 0, "y": ["h0", 0]})


func _yaw_to(from: Vector3, lm: String) -> float:
	var l: Dictionary = W.LM.get(lm, {})
	return atan2(float(l.x) - from.x, float(l.z) - from.z) if not l.is_empty() else 0.0


func _cap_range(n: Node) -> void:
	for c in n.find_children("*", "GeometryInstance3D", true, false):
		var gi := c as GeometryInstance3D
		if gi.visibility_range_end <= 0.0 or gi.visibility_range_end > VIS:
			gi.visibility_range_end = VIS


func _add(p: Dictionary, n: Node3D, at: Vector3) -> Node3D:
	p.root.add_child(n)
	n.global_position = at
	return n


# ---- shared pieces -----------------------------------------------------------------------------------------------

func _make_chest(p: Dictionary, pos: Vector3, yaw: float, solid := true):
	var h = Props.chest()
	_add(p, h.group, pos)
	h.group.rotation.y = yaw
	Look.grass_hold(h.group)   # no blades through its base (the box of its meshes)
	if solid:
		p.chest_col = Props.collider(p.root, pos + Vector3(0, 0.125, 0), 0.5, pos.y - 0.5, pos.y + 0.75, "chest")
	return h


## a chest interact: unsolved → a hint (the puzzle's own words), solved → open it
func _chest_interact(p: Dictionary, get_pos: Callable) -> void:
	var I = G.sys("interact")
	if I == null:
		return
	var act := func():
		if _solved(p) or _openable(p):
			_open_chest(p)
		else:
			W._toast(W.tt("hint." + p.kind), {"icon": "eye", "dur": 4.5})
			p.seen = true
	p.interact = I.add({"get_pos": func(_o): return get_pos.call() + Vector3(0, 0.5, 0), "radius": 2.7, "priority": 2, "broom": true,
		"enabled": func(): return _st(p) != "open" and p.get("chest") != null and p.chest.group.visible and (not p.has("can_touch") or p.can_touch.call()),
		"prompt": func(): return W.tt("prompt.open") if (_solved(p) or _openable(p)) else W.tt("prompt.look"),
		"on_interact": act})


func _openable(p: Dictionary) -> bool:
	return p.has("openable") and (p.openable as Callable).call()


func _open_chest(p: Dictionary, o := {}) -> bool:
	if _st(p) == "open":
		return false
	_set_state(p, "open")
	var quiet: bool = o.get("silent", false)
	if p.get("chest"):
		p.chest.open(quiet)
	var at: Vector3 = p.chest.group.global_position if p.get("chest") else p.pos
	if not quiet:
		W._burst("levelup", at)
		W._sfx("chest_open", {"pos": at})
		W._sfx("ui_chime", {"vol": 0.6})
		W._toast(W.tt("toast.chest"), {"icon": "chest", "dur": 3.0})
	W.grant(p.def.get("loot", {}), at, o)
	G.emit("wilds:chest", {"id": p.id, "lm": p.lm})
	if p.has("on_opened"):
		p.on_opened.call()
	W.markers_dirty = true
	return true


func _solve(p: Dictionary, o := {}) -> bool:
	if _solved(p):
		return false
	_set_state(p, "solved")
	if not o.get("silent", false):
		W._toast(G.t(p.said) if p.has("said") else W.tt("toast.solved." + p.kind), {"icon": "quest", "dur": 4.0})
		W._sfx("crystal_chime", {})
	if p.has("on_solved"):
		p.on_solved.call(o)
	G.emit("wilds:solved", {"id": p.id, "kind": p.kind, "lm": p.lm})
	W.markers_dirty = true
	return true


func _register(o: Dictionary):
	var E = _E()
	return E.register(o) if E and E.has_method("register") else null


func _unregister(p: Dictionary) -> void:
	var E = _E()
	if E and p.get("reactor") != null:
		E.unregister(p.reactor)
	p.reactor = null


func _col_off(p: Dictionary, key := "col") -> void:
	var c = p.get(key)
	if c is Node and is_instance_valid(c):
		c.queue_free()
	p[key] = null


# ---- kinds -------------------------------------------------------------------------------------------------------

func _k_beacon(p: Dictionary) -> void:
	var lh: bool = p.lm == "cape_lighthouse"
	p.pos = _at(p, "pos", "target")
	var cpos := _at(p, "chest", "chest")
	p.chest = _make_chest(p, cpos, float(p.site.get("chestYaw", _yaw_to(cpos, p.lm) + PI)))
	# a faded seal over the lid until the fire is lit (a ring of pale glyph light)
	var tm := TorusMesh.new()
	tm.inner_radius = 0.585
	tm.outer_radius = 0.655
	tm.rings = 28
	tm.ring_segments = 6
	tm.material = Props.glow(Color("#ffc07a"), 1.1, {"alpha": 0.7})
	p.seal = _add(p, Props.mesh_node(tm, Vector3.ZERO, false), cpos + Vector3(0, 0.95, 0))
	p.flame = Props.flame(0.7 if lh else 1.9)
	_add(p, p.flame, p.pos - Vector3(0, 0.4 if lh else 0.5, 0))
	p.flame.visible = false
	if lh:
		# the lamp's sweep: two long soft beams that turn slowly once it is lit
		var g := Node3D.new()
		var bm := Props.glow(Color("#fff0c8"), 0.32, {"alpha": 0.22, "add": true, "both": true})
		for s in [1.0, -1.0]:
			var c := CylinderMesh.new()
			c.top_radius = 0.0
			c.bottom_radius = 4.5
			c.height = 70.0
			c.radial_segments = 14
			c.cap_bottom = false
			c.cap_top = false
			c.material = bm
			var mi := Props.mesh_node(c, Vector3(s * 35.5, 0, 0), false)
			mi.rotation.z = s * PI / 2.0
			g.add_child(mi)
		_add(p, g, p.pos)
		g.visible = false
		p.sweep = g
	p.col = Props.collider(p.root, p.pos, 1.4 if lh else 1.0, p.pos.y - 1.0, p.pos.y + 0.6, "beacon")
	var lit := func() -> bool:
		if not p.get("lit", false):
			_light(p)
		return true
	p.reactor = _register({"owner": p, "kind": "lantern", "material": "metal", "pos": p.pos - Vector3(0, 0.8, 0), "radius": 1.6,
		"height": 1.8, "on": {"ignite": lit, "light": lit, "extinguish": func() -> bool: return false}})
	_chest_interact(p, func(): return cpos)
	p.on_solved = func(_o):
		p.seal.visible = false
	p.restore = func():
		if _solved(p):
			_light(p, true)
		if _st(p) == "open":
			p.chest.open(true)


func _k_bramble(p: Dictionary) -> void:
	p.pos = _at(p, "pos", "at")
	p.chest = _make_chest(p, p.pos, float(p.site.get("chestYaw", _yaw_to(p.pos, p.lm) + PI)))
	var rng := RandomNumberGenerator.new()
	rng.seed = int(round(p.pos.x * 7.0 + p.pos.z * 13.0))
	if _briar_mats.is_empty():
		_briar_mats = {"BriarCane_bark": Props.prop_mat(Color("#6e4537"), "bark", {"detail": 0.25, "rim": 0.25, "wrap": 0.35}),
			"BriarLeaf_none": Props.prop_mat(Color("#66763f"), "none", {"trans": 0.45, "rim": 0.3, "wrap": 0.5}, Color.WHITE, true)}
	var th = Props.sculpted("briar_thicket", _briar_mats)
	p.thicket_k = 0.95 + rng.randf() * 0.1
	if th == null:
		th = _old_thicket(rng)
		p.thicket_k = 1.0
	th.rotation.y = rng.randf() * TAU
	th.scale = Vector3.ONE * p.thicket_k
	p.thicket = _add(p, th, p.pos)
	p.col = Props.collider(p.root, p.pos, 1.55, p.pos.y - 1.0, p.pos.y + 2.2, "bramble")
	p.reactor = _register({"owner": p, "kind": "prop", "material": "wood", "pos": p.pos, "center": false, "radius": 1.7,
		"height": 2.0, "flammable": 1.0, "burn_time": 6.0, "on": {"burnout": func(): _solve(p)}})
	_chest_interact(p, func(): return p.pos)
	p.can_touch = func(): return _solved(p)
	p.on_solved = func(o): _clear_thicket(p, o)
	p.restore = func():
		if _solved(p):
			_clear_thicket(p, {"silent": true})
		if _st(p) == "open":
			p.chest.open(true)


func _k_rubble(p: Dictionary) -> void:
	p.pos = _at(p, "pos", "at")
	p.chest = _make_chest(p, p.pos, float(p.site.get("chestYaw", _yaw_to(p.pos, p.lm) + PI)))
	var rng := RandomNumberGenerator.new()
	rng.seed = int(round(p.pos.x * 11.0 + p.pos.z * 5.0))
	var tint: Color = RUBBLE_TINT.get(p.lm, Color("#968f84")) / NEUTRAL
	tint.a = 1.0
	var mats := {"Rubble_rock": Props.prop_mat(Color("#a59c90"), "stone", {"detail": 0.35, "bump": 0.4, "rim": 0.22, "wrap": 0.3}, tint),
		"Moss_none": Props.prop_mat(Color("#6c8a4a"), "none", {"rim": 0.3, "wrap": 0.5})}
	var pile = Props.sculpted("rubble_heap", mats)
	if pile == null:
		pile = _old_pile(rng)
	pile.rotation.y = rng.randf() * TAU
	p.pile = _add(p, pile, p.pos)
	p.col = Props.collider(p.root, p.pos, 1.6, p.pos.y - 1.0, p.pos.y + 1.9, "rubble")
	var smash := func() -> bool:
		_solve(p)
		return true
	var hit := func(_r, el, power, info):
		var heavy: bool = info is Dictionary and info.get("heavy", false) == true
		if (el == "earth" and float(power) >= 1.1) or (heavy and el != "water" and el != "wind"):
			smash.call()
	p.reactor = _register({"owner": p, "kind": "prop", "material": "stone", "pos": p.pos, "center": false, "radius": 1.8,
		"height": 1.8, "on": {"shatter": smash, "hit": hit}})
	_chest_interact(p, func(): return p.pos)
	p.can_touch = func(): return _solved(p)
	p.on_solved = func(o): _break_pile(p, o)
	p.restore = func():
		if _solved(p):
			_break_pile(p, {"silent": true})
		if _st(p) == "open":
			p.chest.open(true)


func _k_drift(p: Dictionary) -> void:
	p.center = _at(p, "center", "at")
	p.pos = p.center
	p.ang = 0.0
	p.orbit = float(p.site.get("orbit", 2.5))
	p.vel = 0.25
	p.pool_r = float(p.site.get("poolR", 5.0))
	p.slip_t = -99.0
	p.chest = _make_chest(p, p.pos, 0.0, false)
	p.chest.group.scale = Vector3.ONE * 0.85
	var bottom := float(p.site.get("bottom", p.center.y - 0.5))
	# the ice sheet over the pool once frozen
	var R: float = p.pool_r + 0.7
	var disc := CylinderMesh.new()
	disc.top_radius = R
	disc.bottom_radius = R
	disc.height = 0.04
	disc.radial_segments = 32
	disc.rings = 1
	var im := StandardMaterial3D.new()
	im.albedo_color = Color(0.85, 0.94, 1.0, 0.82)
	im.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	im.metallic_specular = 0.9
	im.roughness = 0.15
	im.rim_enabled = true
	im.rim = 0.6
	disc.material = im
	p.ice = _add(p, Props.mesh_node(disc, Vector3.ZERO, false), p.center + Vector3(0, 0.05, 0))
	p.ice.visible = false
	p.frozen = false
	p.plat = null
	var freeze := func(rr):
		rr.frozen = maxf(rr.frozen, 40.0)
		_set_frozen(p, true)
	p.reactor = _register({"owner": p, "kind": "prop", "material": "water", "pos": Vector3(p.center.x, bottom - 0.2, p.center.z),
		"center": false, "radius": R, "height": p.center.y - bottom + 0.9, "flammable": 0.0,
		"on": {"freeze": freeze, "thaw": func(): _set_frozen(p, false)}})
	p.openable = func(): return p.frozen
	_chest_interact(p, func(): return p.chest.group.global_position)
	p.on_opened = func(): _set_frozen(p, p.frozen)
	p.restore = func():
		if _st(p) == "open":
			p.chest.open(true)
			p.chest.group.visible = false
	p.tick = func(dt: float, near: bool):
		if _st(p) == "open" or p.frozen or not near:
			return
		# drift round the pool; when she reaches for it, it slips to the far side
		var P = G.sys("player")
		var target: float = p.ang + p.vel * dt
		if P and "pos" in P:
			var dx: float = P.pos.x - p.pos.x
			var dz: float = P.pos.z - p.pos.z
			if dx * dx + dz * dz < 25.0 and absf(P.pos.y - p.pos.y) < 4.0:
				var away := atan2(p.center.x - P.pos.x, p.center.z - P.pos.z)
				var da: float = away - p.ang
				da = atan2(sin(da), cos(da))
				target = p.ang + signf(da) * minf(absf(da), 1.6 * dt)
				if time - p.slip_t > 3.0:
					p.slip_t = time
					W._sfx("splash", {"vol": 0.3, "pos": p.pos})
					W._burst("splash", p.pos)
		p.ang = target
		p.pos = Vector3(p.center.x + sin(p.ang) * p.orbit, p.center.y - 0.18 + sin(time * 1.7) * 0.06, p.center.z + cos(p.ang) * p.orbit)
		p.chest.group.global_position = p.pos
		p.chest.group.rotation = Vector3(sin(time * 1.3) * 0.06, p.ang * 1.5, cos(time * 1.1) * 0.05)


func _k_ember(p: Dictionary) -> void:
	p.pos = _at(p, "pos", "at")
	p.chest = _make_chest(p, p.pos, float(p.site.get("chestYaw", _yaw_to(p.pos, p.lm) + PI)))
	# the ember bed: dark ash with glowing coals, small flames licking the chest's flanks
	var bed := ArrayMesh.new()
	Props.add_prim(bed, Props.cyl(1.25, 1.35, 0.12, 14), Look.toon(Color("#2e2622")), Transform3D(Basis(), Vector3(0, 0.03, 0)))
	p.coal_mat = Props.glow(Color("#ff6a20"), 1.4)
	var rng := RandomNumberGenerator.new()
	rng.seed = 77
	for k in 14:
		var a := rng.randf() * TAU
		var d0 := 0.55 + rng.randf() * 0.65
		Props.add_sphere(bed, 0.1 + rng.randf() * 0.08, p.coal_mat, Vector3(sin(a) * d0, 0.1, cos(a) * d0), 4, 5)
	p.bed = _add(p, Props.mesh_node(bed), p.pos)
	p.flames = [Props.flame(0.45), Props.flame(0.35)]
	_add(p, p.flames[0], p.pos + Vector3(0.7, 0.1, 0.3))
	_add(p, p.flames[1], p.pos + Vector3(-0.6, 0.1, -0.4))
	var quench := func() -> bool:
		_solve(p)
		return true
	var hit := func(_r, el, _pw, _i):
		if el == "water" or el == "ice":
			quench.call()
	p.reactor = _register({"owner": p, "kind": "prop", "material": "stone", "pos": p.pos, "center": false, "radius": 1.5,
		"height": 1.2, "on": {"wet": quench, "hit": hit}})
	_chest_interact(p, func(): return p.pos)
	p.on_solved = func(o): _cool_embers(p, o)
	p.restore = func():
		if _solved(p):
			_cool_embers(p, {"silent": true})
		if _st(p) == "open":
			p.chest.open(true)


func _k_circle(p: Dictionary) -> void:
	p.stones = []
	var raw: Array = p.site.get("stones", [])
	var l: Dictionary = W.LM[p.lm]
	if raw.is_empty():
		# no export: the thirteen stones on their ring (web stoneCircle(): R 11 m, the eighth one fallen)
		var Wd = G.sys("world")
		for k in 13:
			var a := float(k) / 13.0 * TAU
			var x := float(l.x) + sin(a) * 11.0
			var z := float(l.z) + cos(a) * 11.0
			raw.append([x, (Wd.height_at(x, z) if Wd else 0.0) - 0.4, z, 0.8 if k == 7 else 2.5, a, k])
	for s in raw:
		p.stones.append({"x": float(s[0]), "g": float(s[1]), "z": float(s[2]), "h": float(s[3]), "a": float(s[4]), "k": int(s[5]), "charged": -99.0, "reactor": null})
	# a rune band on each stone's inner face: dark until charged
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	var q := QuadMesh.new()
	q.size = Vector2(0.42, 1.0)
	var rm := ShaderMaterial.new()
	rm.shader = preload("res://systems/wilds/rune.gdshader")
	q.material = rm
	mm.mesh = q
	mm.instance_count = p.stones.size()
	for i in p.stones.size():
		var s: Dictionary = p.stones[i]
		var inward: float = s.a + PI
		var off := 0.45 if s.k == 7 else 0.48
		var y: float = s.g + 0.9 if s.k == 7 else s.g + minf(s.h * 0.55, 1.6)
		var b := Basis(Vector3.UP, inward)
		if s.k == 7:
			b = b * Basis(Vector3.RIGHT, -PI / 2.0)
		mm.set_instance_transform(i, Transform3D(b, Vector3(s.x - sin(s.a) * off, y, s.z - cos(s.a) * off)))
		mm.set_instance_color(i, Color("#202a33"))
		var idx: int = i
		var hit := func(_rr, el, _pw, _i):
			if el == "thunder":
				p.stones[idx].charged = time
				_rune_color(p, idx)
		var dry := func(rr):
			rr.immune["thunder"] = true
		s.reactor = _register({"owner": p, "kind": "prop", "material": "stone", "pos": Vector3(s.x, s.g, s.z), "center": false,
			"radius": 0.9 if s.k == 7 else 0.55, "height": s.h, "immune": ["thunder"], "flammable": 0.0,
			"on": {"wet": func(rr): rr.immune.erase("thunder"), "dry": dry, "hit": hit}})
	var runes := MultiMeshInstance3D.new()
	runes.name = "wilds_runes"
	runes.multimesh = mm
	runes.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.root.add_child(runes)
	p.runes = mm
	p.pos = _at(p, "pos", "")
	# the centre stone: a look tells what the runes want
	var I = G.sys("interact")
	if I:
		var look := func():
			W._toast(W.tt("hint.circle"), {"icon": "eye", "dur": 5.0})
			p.seen = true
		p.look = I.add({"pos": p.pos, "radius": 2.8, "priority": 1, "enabled": func(): return not _solved(p),
			"prompt": func(): return W.tt("prompt.look"), "on_interact": look})
	var cpos := _at(p, "chest", "chest")
	p.chest_y = float(p.site.get("chestY", cpos.y))
	cpos.y = p.chest_y
	p.chest = _make_chest(p, cpos, float(p.site.get("chestYaw", _yaw_to(cpos, p.lm) + PI)))
	_bury(p)
	_chest_interact(p, func(): return p.chest.group.global_position)
	p.can_touch = func(): return _solved(p)
	p.on_solved = func(o):
		_raise(p, o.get("silent", false))
		for i in p.stones.size():
			_rune_color(p, i)
	p.restore = func():
		if _solved(p):
			_raise(p, true)
			for i in p.stones.size():
				_rune_color(p, i)
		if _st(p) == "open":
			p.chest.open(true)
	p.tick = func(dt: float, near: bool):
		if not near:
			return
		_rise(p, dt)
		# fading charge on the runes; all thirteen within 1.5 s → solved
		var need := false
		var t0 := INF
		for i in p.stones.size():
			var c: float = p.stones[i].charged
			t0 = minf(t0, c)
			if time - c < 3.2:
				_rune_color(p, i)
				need = true
		if need and not _solved(p) and time - t0 < 1.5:
			_solve(p)


func _k_wheel(p: Dictionary) -> void:
	p.pos = _at(p, "pos", "at")
	var yaw := _yaw_to(p.pos, p.lm)
	# a weathered post with a six-vaned wind wheel; the box at its foot is geared to the shaft
	var wood := Look.toon(Color("#6e5844"), {"surface": "wood"})
	var vane := Look.toon(Color("#d9cdb0"))
	var iron := Look.toon(Color("#4a4440"), {"surface": "metal"})
	var post := ArrayMesh.new()
	Props.add_prim(post, Props.cyl(0.12, 0.16, 3.4, 7), wood, Transform3D(Basis(), Vector3(0, 1.7, 0)))
	Props.add_prim(post, Props.cyl(0.08, 0.08, 0.5, 6), iron, Transform3D(Basis(Vector3.RIGHT, PI / 2.0), Vector3(0, 3.45, 0.18)))
	p.post = _add(p, Props.mesh_node(post), p.pos)
	p.post.rotation.y = yaw
	var rotor := Node3D.new()
	p.arms = []
	for k in 6:
		var arm := Node3D.new()
		arm.rotation.z = float(k) / 6.0 * TAU
		var am := ArrayMesh.new()
		var bx := BoxMesh.new()
		bx.size = Vector3(0.06, 1.1, 0.04)
		Props.add_prim(am, bx, wood, Transform3D(Basis(), Vector3(0, 0.6, 0)))
		var vb := BoxMesh.new()
		vb.size = Vector3(0.34, 0.7, 0.03)
		Props.add_prim(am, vb, vane, Transform3D(Basis(Vector3.UP, 0.5), Vector3(0.16, 0.8, 0)))
		arm.add_child(Props.mesh_node(am))
		rotor.add_child(arm)
		p.arms.append(arm)
	var hub := ArrayMesh.new()
	Props.add_prim(hub, Props.cyl(0.12, 0.12, 0.14, 8), iron, Transform3D(Basis(Vector3.RIGHT, PI / 2.0), Vector3.ZERO))
	rotor.add_child(Props.mesh_node(hub))
	var rpos := _v(p.site.get("rotor"))
	if rpos == Vector3.INF:
		rpos = Vector3(p.pos.x + sin(yaw) * 0.45, p.pos.y + 3.45, p.pos.z + cos(yaw) * 0.45)
	p.rotor = _add(p, rotor, rpos)
	rotor.rotation.y = float(p.site.get("rotorYaw", yaw))
	var cpos := _v(p.site.get("chest"))
	if cpos == Vector3.INF:
		cpos = p.pos + Vector3(sin(yaw + 1.6) * 1.1, 0, cos(yaw + 1.6) * 1.1)
		var Wd = G.sys("world")
		if Wd:
			cpos.y = Wd.height_at(cpos.x, cpos.z)
	p.chest = _make_chest(p, cpos, float(p.site.get("chestYaw", yaw)))
	p.spin = 0.0
	p.angle = 0.0
	p.col = Props.collider(p.root, p.pos, 0.25, p.pos.y - 1.0, p.pos.y + 3.6, "wheel")
	var hit := func(_r, el, power, _i):
		if el == "wind":
			p.spin = minf(5.0, p.spin + 1.15 * maxf(0.7, float(power)))
			if p.spin >= 2.8:
				_solve(p)
	p.reactor = _register({"owner": p, "kind": "prop", "material": "wood", "pos": p.pos, "center": false, "radius": 1.3,
		"height": 4.2, "flammable": 0.0, "on": {"hit": hit}})
	_chest_interact(p, func(): return cpos)
	p.on_solved = func(o):
		if not o.get("silent", false):
			W._burst("hit_wind", p.chest.group.global_position)
			W._sfx("gust", {"vol": 0.6})
	p.restore = func():
		if _st(p) == "open":
			p.chest.open(true)
	p.tick = func(dt: float, near: bool):
		if not near:
			return
		p.spin = maxf(0.0, p.spin - dt * 0.2)
		var wx = G.sys("weather")
		var breeze := 0.25 * (float(wx.state.wind) if wx else 1.0)
		p.angle += dt * (breeze + p.spin * 4.2 + (0.6 if _solved(p) else 0.0))
		for k in p.arms.size():
			p.arms[k].rotation.z = float(k) / 6.0 * TAU + p.angle


func _k_lantern(p: Dictionary) -> void:
	p.home = _at(p, "home", "at")
	p.pos = p.home
	# a paper sky lantern on a peg: tapered warm paper over a bamboo hoop, a dry wick inside
	p.paper = Props.glow(Color("#f6e4c2"), 0.9)
	p.wick_mat = Props.glow(Color("#ffb050"), 0.2)
	var m := ArrayMesh.new()
	Props.add_prim(m, Props.cyl(0.42, 0.3, 0.9, 12), p.paper, Transform3D(Basis(), Vector3(0, 0.75, 0)))
	Props.add_prim(m, Props.cyl(0.42, 0.42, 0.05, 12), Look.toon(Color("#8c7350")), Transform3D(Basis(), Vector3(0, 1.2, 0)))
	Props.add_prim(m, Props.cyl(0.425, 0.4, 0.12, 12), Look.toon(Color("#b5473d")), Transform3D(Basis(), Vector3(0, 1.1, 0)))
	Props.add_prim(m, Props.cyl(0.3, 0.3, 0.04, 12), Look.toon(Color("#8c7350")), Transform3D(Basis(), Vector3(0, 0.3, 0)))
	Props.add_sphere(m, 0.08, p.wick_mat, Vector3(0, 0.35, 0), 4, 6)
	p.lant = _add(p, Props.mesh_node(m, Vector3.ZERO, false), p.pos)
	var peg := ArrayMesh.new()
	Props.add_prim(peg, Props.cyl(0.03, 0.04, 0.5, 5), Look.toon(Color("#6e5844")))
	_add(p, Props.mesh_node(peg), p.home + Vector3(0.5, 0.22, 0))
	p.phase = "idle"
	p.t = 0.0
	p.vy = 0.0
	p.seed = 0.0
	p.col = Props.collider(p.root, p.home, 0.45, p.home.y - 0.3, p.home.y + 1.3, "lantern")
	var warm := func() -> bool:
		if p.phase != "idle" or _st(p) == "open":
			return false
		_launch(p)
		return true
	p.reactor = _register({"owner": p, "kind": "lantern", "material": "paper", "get_pos": func(): return p.pos, "radius": 0.8,
		"height": 1.3, "on": {"ignite": warm, "light": warm, "extinguish": func() -> bool: return false}})
	var I = G.sys("interact")
	if I:
		var look := func():
			W._toast(W.tt("hint.lantern"), {"icon": "eye", "dur": 4.5})
			p.seen = true
		p.interact = I.add({"get_pos": func(_o): return p.pos + Vector3(0, 0.6, 0), "radius": 2.4, "priority": 2,
			"enabled": func(): return p.phase == "idle" and _st(p) != "open",
			"prompt": func(): return W.tt("prompt.look"), "on_interact": look})
	p.restore = func():
		p.phase = "done" if _st(p) == "open" else "idle"
		p.lant.visible = p.phase != "done"
		p.pos = p.home
		p.lant.global_position = p.home
		p.lant.rotation = Vector3.ZERO
		Props.set_glow(p.wick_mat, 0.2)
		Props.set_glow(p.paper, 0.9)
		if p.phase == "done":
			_col_off(p)
		elif p.get("col") == null:
			p.col = Props.collider(p.root, p.home, 0.45, p.home.y - 0.3, p.home.y + 1.3, "lantern")
	p.tick = func(dt: float, _near: bool):
		if p.phase != "rise" and p.phase != "settle" and p.phase != "rest":
			return
		p.t += dt
		var Wd = G.sys("world")
		if p.phase == "rise":
			# hot air lifts it; the wind carries it, with a slow wander of its own
			var E = _E()
			var w: Vector3 = E.wind_at(p.pos) if E and E.has_method("wind_at") else Vector3.ZERO
			p.vy = minf(2.4, p.vy + dt * 0.9)
			p.pos += Vector3((w.x * 0.55 + sin(p.t * 0.31 + p.seed) * 0.9) * dt, p.vy * dt, (w.z * 0.55 + cos(p.t * 0.27 + p.seed) * 0.9) * dt)
			if p.t > 55.0 or (Wd and p.pos.y - Wd.height_at(p.pos.x, p.pos.z) > 95.0):
				p.phase = "settle"
				p.ground = W._surface(p.pos + Vector3(0, 0.5, 0), Wd.height_at(p.pos.x, p.pos.z) if Wd else 0.0)
		elif p.phase == "settle":
			# the flame gutters and it sinks gently to wherever it is, still glowing: never lost
			var g: float = p.ground
			p.pos.y = maxf(g, p.pos.y - dt * 1.6)
			if p.pos.y <= g + 0.01:
				p.phase = "rest"
		p.lant.global_position = p.pos
		p.lant.rotation = Vector3(sin(p.t * 1.1) * 0.08, p.t * 0.4, cos(p.t * 0.9) * 0.08)
		Props.set_glow(p.paper, 1.35 + 0.12 * sin(p.t * 9.0))
		var P = G.sys("player")
		if P and "pos" in P and G.mode == "play" and not P.dead:
			if (P.pos as Vector3).distance_to(p.pos) < 2.6 + (0.6 if P.on_broom else 0.0):
				_catch_lantern(p)


## The box of a cord beside the way, and the state of it. What has to be done for it is a place of its own with the same id
## (data/regions.json, systems/regions/chain.gd): that calls _solve(). Row: at, chest {x, z, y, yaw}, steps, loot.
func _k_chain(p: Dictionary) -> void:
	p.pos = _at(p, "pos", "at")
	p.said = "chains.%s.solved" % p.id.trim_prefix("chain_")
	var cpos := _at(p, "chest", "chest")
	p.chest_y = cpos.y
	p.chest = _make_chest(p, cpos, W.lm_yaw(p.lm) + float(p.def.chest.get("yaw", 0.0)), false)
	_bury(p)
	_chest_interact(p, func(): return p.chest.group.global_position)
	p.can_touch = func(): return _solved(p)
	p.on_solved = func(o): _raise(p, o.get("silent", false))
	p.on_opened = func():
		var K = G.sys("knots")
		if K and list.filter(func(q): return q.kind == "chain" and _st(q) == "open").size() <= KNOTTED:
			K.give(K.next())
	p.restore = func():
		if _solved(p):
			_raise(p, true)
		if _st(p) == "open":
			p.chest.open(true)
	p.tick = func(dt: float, near: bool):
		if near:
			_rise(p, dt)


# ---- kind helpers -------------------------------------------------------------------------------------------------

## A chest that is not there until its puzzle is solved: _bury() hides it, _raise() lets it come (at once, or in _rise()).
func _bury(p: Dictionary) -> void:
	p.rise = -1.0
	p.chest.group.visible = false
	p.chest.group.global_position.y = p.chest_y - DEEP


func _raise(p: Dictionary, at_once: bool) -> void:
	p.rise = 1.0 if at_once else 0.0
	p.chest.group.visible = true
	if at_once:
		p.chest.group.global_position.y = p.chest_y
	if p.get("chest_col") == null:
		var at: Vector3 = p.chest.group.global_position
		p.chest_col = Props.collider(p.root, Vector3(at.x, p.chest_y + 0.125, at.z), 0.5, p.chest_y - 0.5, p.chest_y + 0.75, "chest")


func _rise(p: Dictionary, dt: float) -> void:
	if p.rise < 0.0 or p.rise >= 1.0:
		return
	p.rise = minf(1.0, p.rise + dt * 0.6)
	p.chest.group.global_position.y = p.chest_y - DEEP * pow(1.0 - p.rise, 2.0)
	if randf() < 0.2:
		W._burst("dust", p.chest.group.global_position)


func _light(p: Dictionary, quiet := false) -> void:
	p.lit = true
	p.flame.visible = true
	if p.get("sweep"):
		p.sweep.visible = true
	var E = _E()
	if p.get("light_h") == null and E and E.has_method("add_light"):
		p.light_h = E.add_light({"pos": p.pos, "radius": 34.0 if p.lm == "cape_lighthouse" else 26.0, "intensity": 1.4,
			"show": true, "color": Color(1.0, 0.78, 0.5)})
	if not quiet:
		W._burst("lantern_ignite", p.pos)
		W._sfx("ignite", {"pos": p.pos})
		_solve(p)


func _clear_thicket(p: Dictionary, o := {}) -> void:
	_col_off(p)
	_unregister(p)
	if p.get("thicket") == null:
		return
	if o.get("silent", false):
		p.thicket.visible = false
		return
	W._burst("embers", p.pos)
	W._burst("dust", p.pos)
	p.shrink = 1.0


func _break_pile(p: Dictionary, o := {}) -> void:
	_col_off(p)
	_unregister(p)
	if p.get("pile") == null:
		return
	p.pile.visible = false
	if o.get("silent", false):
		return
	W._burst("dust", p.pos)
	W._burst("shatter_rock", p.pos + Vector3(0, 0.8, 0))
	W._burst("debris", p.pos + Vector3(0, 0.8, 0))
	W._sfx("shatter_rock", {"pos": p.pos})


func _cool_embers(p: Dictionary, o := {}) -> void:
	p.hot = false
	for f in p.flames:
		f.visible = false
	Props.set_glow(p.coal_mat, 0.06)
	if not o.get("silent", false):
		W._burst("steam", p.pos + Vector3(0, 0.6, 0))
		W._sfx("steam_sizzle", {"pos": p.pos})


func _set_frozen(p: Dictionary, on: bool) -> void:
	p.frozen = on
	p.ice.visible = on
	if _st(p) == "open":
		if not on:
			_col_off(p, "plat")
		return
	if on and p.get("plat") == null:
		p.plat = Props.collider(p.root, p.center, p.pool_r + 0.4, p.center.y + 0.06 - 0.4, p.center.y + 0.06, "ice")
	if not on:
		_col_off(p, "plat")
	if on:
		p.chest.group.global_position.y = p.center.y - 0.12
		p.chest.group.rotation = Vector3(0, p.ang * 1.5, 0)


func _launch(p: Dictionary) -> void:
	p.phase = "rise"
	p.t = 0.0
	p.vy = 0.2
	p.seed = randf() * 6.0
	_col_off(p)
	Props.set_glow(p.wick_mat, 2.4)
	W._burst("ignite", p.pos)
	W._sfx("ignite", {"pos": p.pos})
	W._toast(W.tt("toast.lanternUp"), {"icon": "fire", "dur": 3.5})


func _catch_lantern(p: Dictionary, o := {}) -> void:
	p.phase = "done"
	p.lant.visible = false
	_set_state(p, "open")
	if not o.get("silent", false):
		W._burst("levelup", p.pos)
		W._burst("moon_motes", p.pos)
		W._sfx("sparkle", {"pos": p.pos})
		W._sfx("ui_chime", {"vol": 0.6})
		W._toast(W.tt("toast.lanternCaught"), {"icon": "star", "dur": 3.5})
	W.grant(p.def.get("loot", {}), p.pos, o)
	G.emit("wilds:solved", {"id": p.id, "kind": "lantern", "lm": p.lm})
	G.emit("wilds:chest", {"id": p.id, "lm": p.lm})
	W.markers_dirty = true


func _rune_color(p: Dictionary, i: int) -> void:
	var s: Dictionary = p.stones[i]
	var k := maxf(0.0, 1.0 - (time - float(s.charged)) / 3.2)
	var base := 0.45 if _solved(p) else 0.0
	var v := maxf(k, base)
	p.runes.set_instance_color(i, Color(0.12 + 0.6 * v, 0.16 + 0.75 * v, 0.2 + 0.85 * v))


## the old primitive thicket and heap (sculpt missing)
func _old_thicket(rng: RandomNumberGenerator) -> Node3D:
	var m := ArrayMesh.new()
	var cane := Look.toon(Color("#5a4634"))
	var dry := Look.toon(Color("#7a6a48"))
	for k in 26:
		var a := rng.randf() * TAU
		var d0 := 0.6 + rng.randf() * 1.1
		var h := 1.2 + rng.randf() * 1.1
		var b := Basis.from_euler(Vector3((rng.randf() - 0.5) * 1.6, rng.randf() * 3.0, (rng.randf() - 0.5) * 1.6))
		Props.add_prim(m, Props.cyl(0.025, 0.05, h, 4), cane if k % 3 else dry, Transform3D(b, Vector3(sin(a) * d0, h * 0.42, cos(a) * d0)))
	var n := Node3D.new()
	n.add_child(Props.mesh_node(m))
	return n


func _old_pile(rng: RandomNumberGenerator) -> Node3D:
	var m := ArrayMesh.new()
	var m1 := Look.toon(Color("#8f8a80"), {"surface": "stone"})
	for k in 11:
		var a := float(k) / 11.0 * TAU + rng.randf() * 0.4
		var d0 := 0.95 + rng.randf() * 0.5 if k < 8 else 0.25 * rng.randf()
		var s := 0.55 + rng.randf() * 0.35 if k < 8 else 0.75 + rng.randf() * 0.2
		var sp := SphereMesh.new()
		sp.radius = s
		sp.height = s * 2.0 * (0.7 + rng.randf() * 0.3)
		sp.rings = 3
		sp.radial_segments = 6
		Props.add_prim(m, sp, m1, Transform3D(Basis(), Vector3(sin(a) * d0, s * 0.5 if k < 8 else 1.0, cos(a) * d0)))
	var n := Node3D.new()
	n.add_child(Props.mesh_node(m))
	return n


# ---- update -------------------------------------------------------------------------------------------------------

func update(dt: float, playing: bool, cam: Camera3D) -> void:
	time += dt
	var P = G.sys("player")
	var c := cam.global_position if cam else Vector3.INF
	for p in list:
		var ref: Vector3 = p.pos
		var near: bool = (cam != null and absf(c.x - ref.x) < 260.0 and absf(c.z - ref.z) < 260.0) or \
			(P != null and absf(P.pos.x - ref.x) < 260.0 and absf(P.pos.z - ref.z) < 260.0)
		if near and p.get("flame") and p.flame.visible:
			p.flame.tick(time)
		if near and p.get("flames"):
			for f in p.flames:
				if f.visible:
					f.tick(time)
		if p.get("sweep") and p.sweep.visible:
			p.sweep.rotation.y = time * 0.5
		if p.get("shrink") != null and p.thicket and p.thicket.visible:
			p.shrink -= dt * 0.8
			var k0: float = p.get("thicket_k", 1.0)
			p.thicket.scale = Vector3(k0, k0 * maxf(0.01, p.shrink), k0)
			if p.shrink <= 0.0:
				p.thicket.visible = false
		if p.has("tick"):
			p.tick.call(dt, near)
		var ch = p.get("chest")
		if ch:
			ch.tick(dt)
		if playing and P and not p.seen and absf(P.pos.x - ref.x) < 40.0 and absf(P.pos.z - ref.z) < 40.0:
			p.seen = true
			var w: Dictionary = W.wstate()
			if not w.seen.has(p.id):
				w.seen[p.id] = 1
				W.markers_dirty = true


func markers(out: Array) -> void:
	var w: Dictionary = W.wstate()
	for p in list:
		if not w.seen.has(p.id) or str(w.puzzles.get(p.id, "")) == "open":
			continue
		var ref: Vector3 = p.get("center", p.get("home", p.pos))
		out.append({"x": ref.x, "z": ref.z, "icon": "fire" if p.kind == "lantern" else "chest", "label": "", "kind": "collectible", "color": "#e0b25a"})


## Debug / tests: open (solve + loot) a puzzle without the mechanism.
func debug_open(id: String) -> bool:
	var p = by_id.get(id)
	if p == null:
		return false
	_solve(p, {"silent": true})
	if p.kind == "lantern":
		if _st(p) != "open":
			_catch_lantern(p, {"silent": true})
		return true
	return _open_chest(p, {"silent": true})


func open_chest(id: String, o := {}) -> bool:
	var p = by_id.get(id)
	return _open_chest(p, o) if p != null else false
