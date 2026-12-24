extends Node
## wilds — the open country's discovery loop (web src/gameplay/wilds.js; data src/data/wilds.js → data/gen/wilds.json,
## words gameplay.wilds.*). docs/systems/wilds.md.
##   * 迷星 stray stars: 39 on landmarks + 9 on peaks, where the eye already goes. A far glint (one billboard each,
##     depth-tested) pulls from hundreds of metres; touch one on foot or from the broom to collect it (n/48 toast).
##     Every STAR_STEP (6) the stars "recognise each other": a reward (stardust, 4 free growth levels) and a line of
##     「漏星魔女的手记」.
##   * landmark discovery: the first visit → a toast (a banner for the large ones), a map pin, a journal line.
##   * lookouts: cairns (add a stone) and high perches mark the stars in reach on the map.
##   * the landmark puzzles (puzzles.gd) at the landmarks, answered by the element system's own rules.
## Positions: data/wilds_sites.json — the placement records resolved in the running web build (tools/wilds/).
## State: save.state.wilds {lm, stars, sighted, puzzles, rings, cairns, perches, seen, pages, steps}.
##
##   wstate() · stars() · star_count() · star_total() · collect_star(id, o) · discover(id, o) · is_found(id)
##   cairn_stone(id, o) · sight_from(pos, reach, o) · grant(loot, pos, o) · markers() · journal() · resolve_at(lm, rec)
##   puzzles (puzzles.gd): get(id) state(id) debug_open(id) open_chest(id, o) counts()
##   ring_journal / page_places: Callables other systems set (ring courses, page trials); add_marker_source(callable)
## Events: wilds:star {id, n, of} · wilds:found {id, region} · wilds:solved {id, kind, lm} · wilds:chest {id, lm}.

const Props = preload("res://systems/wilds/props.gd")
const Puzzles = preload("res://systems/wilds/puzzles.gd")
const STATE_KEYS := ["lm", "stars", "sighted", "puzzles", "rings", "cairns", "perches", "seen", "pages"]
const NEAR := 220.0                 # stars within this of the camera spin and bob

var D: Dictionary = {}              # data/gen/wilds.json
var SITES: Dictionary = {}          # data/wilds_sites.json
var LM: Dictionary = {}             # landmark id -> row (data/gen/landmarks.json)
var star_list: Array = []           # {id, lm, pos, region, slot, phase, got}
var lms: Array = []                 # {l, region, scale}
var puzzles                         # puzzles.gd
var ring_journal := Callable()      # -> Array (web RC.journal())
var page_places := Callable()       # (region) -> Array (web PG.places(region))
var markers_dirty := true
var ready_ok := false
var root: Node3D
var _stars_mm: MultiMeshInstance3D
var _glints_mm: MultiMeshInstance3D
var _marker_sources: Array = []
var _cairn_h: Array = []
var _scan_t := 0.0
var _perch_t := 0.0
var _next_chime := 0.0
var _watching := ""
var _linger := 0.0
var _time := 0.0
var _x := Transform3D()
var _local := {}                    # state when no save system exists (tests of a bare system)
var roads := preload("res://systems/wilds/wind_roads.gd").new()
var last_toasts: Array = []         # the last 16 toast texts this system sent (tests, debug)


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE and puzzles:
		# Break the final journey's callback cycles without calling other
		# systems during scene destruction. Temporary tree exits keep them.
		for puzzle in puzzles.list:
			puzzle.clear()


func setup() -> void:
	D = G.data("wilds", {})
	SITES = G.data("wilds_sites", {})
	var L: Dictionary = G.data("landmarks", {})
	for l in L.get("LANDMARKS", []):
		LM[str(l.id)] = l
		lms.append({"l": l, "region": region_of(float(l.x), float(l.z)), "scale": str(l.get("scale", "small"))})
	root = Node3D.new()
	root.name = "wilds"
	if G.world_root:
		G.world_root.add_child(root)
	else:
		add_child(root)
	_build_stars()
	roads.setup(root, LM, G.sys("world"), str(G.quality.get("name","high")))
	_add_cairns()
	puzzles = Puzzles.new(self)
	puzzles.init()
	ready_ok = true
	if G.params.has("wilds-shots"):   # off-screen captures beside the web stills (shots.gd)
		add_child(load("res://systems/wilds/shots.gd").new())


func start(_loaded := false) -> void:
	var w := wstate()
	roads.start(w)
	_reset_watch()
	_next_chime = 0.0
	for s in star_list:
		_show_star(s, not w.stars.has(s.id))
	if puzzles:
		puzzles.start()
	markers_dirty = true


# ---- state ------------------------------------------------------------------------------------------------------------

## save.state.wilds with every key filled (old saves, fresh states).
func wstate() -> Dictionary:
	var sv = G.sys("save")
	var st: Dictionary = sv.state if sv and sv.state is Dictionary else _local
	if not (st.get("wilds") is Dictionary):
		st["wilds"] = {}
	var w: Dictionary = st.wilds
	for k in STATE_KEYS:
		if not (w.get(k) is Dictionary):
			w[k] = {}
	if not (w.get("steps") is float or w.get("steps") is int):
		w["steps"] = 0
	return w


static func region_of(x: float, z: float) -> String:
	if x >= 1850.0:
		return "coast"
	if x >= 850.0:
		return "moor"
	if x >= -150.0:
		return "heart"
	if x >= -1450.0:
		return "crags" if z < -150.0 else "vale"
	return "west"


static func tt(k: String, a := {}) -> String:
	return G.t("gameplay.wilds." + k, a)


func lm_name(id: String) -> String:
	return tt("lm." + id) if G.has_text("gameplay.wilds.lm." + id) else id


## web landmarkDist: distance to a landmark's point, or to its segment when it has a length (aqueduct, bridge).
static func landmark_dist(l: Dictionary, x: float, z: float) -> float:
	var lx := float(l.x)
	var lz := float(l.z)
	if not l.has("len") or float(l.len) <= 0.0:
		return Vector2(x - lx, z - lz).length()
	var a := float(l.get("angle", 0.0))
	var dx := sin(a)
	var dz := cos(a)
	var h := float(l.len) * 0.5
	var t := clampf((x - lx) * dx + (z - lz) * dz, -h, h)
	return Vector2(x - lx - dx * t, z - lz - dz * t).length()


## The web's puzzles and the chains of this client (data/wilds_extra.json, by hand).
func puzzle_defs() -> Array:
	var more = G.data("wilds_extra")
	return D.get("PUZZLES", []) + (more.get("PUZZLES", []) if more is Dictionary else [])


## How the plan of a landmark is turned.
func lm_yaw(lm: String) -> float:
	return float(SITES.get("sites", {}).get(lm, LM.get(lm, {}).get("angle", 0.0)))


## web resolveAt for a placement record {x, z, y: [mode, dy]} local to landmark lm (site rotation from the export).
## 'top' / 'clear' use the physics ray (colliders stream near the camera); 'pool' / 'lip' fall back to the terrain.
func resolve_at(lm: String, rec: Dictionary) -> Vector3:
	var l: Dictionary = LM.get(lm, {})
	var W = G.sys("world")
	if l.is_empty() or W == null:
		return Vector3(0, -999, 0)
	var rot := lm_yaw(lm)
	var c := cos(rot)
	var s := sin(rot)
	var lx := float(rec.get("x", 0.0))
	var lz := float(rec.get("z", 0.0))
	var x := float(l.x) + lx * c + lz * s
	var z := float(l.z) - lx * s + lz * c
	var y_rec: Array = rec.get("y", ["h", 0.0])
	var mode := str(y_rec[0])
	var dy := float(y_rec[1]) if y_rec.size() > 1 else 0.0
	var y: float = W.height_at(x, z) + dy
	match mode:
		"h0":
			y = W.height_at(float(l.x), float(l.z)) + dy
		"abs":
			y = dy
		"top", "clear":
			y = _surface(Vector3(x, W.height_at(x, z) + 300.0, z), W.height_at(x, z)) + dy
	return Vector3(x, y, z)


func _surface(from: Vector3, fallback: float) -> float:
	if root == null or not root.is_inside_tree():
		return fallback
	var q := PhysicsRayQueryParameters3D.create(from, from - Vector3(0, 600, 0), 1)
	var hit := root.get_world_3d().direct_space_state.intersect_ray(q)
	return (hit.position as Vector3).y if not hit.is_empty() else fallback


# ---- build: stars and their far glints ---------------------------------------------------------------------------

func _build_stars() -> void:
	var by_id := {}
	for r in SITES.get("stars", []):
		by_id[str(r.id)] = r
	var defs: Array = []
	for s in D.get("STARS", []):
		defs.append({"id": str(s.id), "lm": str(s.lm), "rec": s})
	for s in D.get("PEAK_STARS", []):
		defs.append({"id": str(s.id), "lm": "", "rec": s})
	var W = G.sys("world")
	for d in defs:
		var pos := Vector3.INF
		var r = by_id.get(d.id)
		if r is Dictionary and r.get("p") is Array:
			pos = Vector3(float(r.p[0]), float(r.p[1]), float(r.p[2]))
			# The hilltops moved with the height patch: a star keeps its place on the map and its clearance, over the
			# water where its hill has gone into the sea.
			if d.lm == "" and W:
				pos.y = maxf(W.height_at(pos.x, pos.z), 0.0) + float(d.rec.get("dy", 1.6))
		elif d.lm != "":
			if not LM.has(d.lm):
				continue
			pos = resolve_at(d.lm, d.rec)
		elif W:
			var x := float(d.rec.x)
			var z := float(d.rec.z)
			pos = Vector3(x, W.height_at(x, z) + float(d.rec.get("dy", 1.6)), z)
		if pos == Vector3.INF:
			continue
		var reg := region_of(pos.x, pos.z)
		if d.lm != "":
			var l: Dictionary = LM[d.lm]
			reg = region_of(float(l.x), float(l.z))
		star_list.append({"id": d.id, "lm": d.lm, "pos": pos, "region": reg, "slot": star_list.size(),
			"phase": randf() * TAU, "got": false})
	# near look: a pale silver-blue gem star in a lilac halo (星屑 is gold, so the two never read alike)
	var mesh := Props.gem_star_mesh([
		[0.42, 0.18, 0.15, Look.toon(Color("#d8e6ff"), {"emission": Color("#30406a"), "surface": "none",
			"look": {"spec": 0.9, "specPower": 64.0, "rim": 1.0, "wrap": 0.6}})],
		[0.54, 0.26, 0.2, Props.glow(Color("#b8c8ff"), 1.4, {"back": true})],
		[0.2, 0.1, 0.17, Props.glow(Color("#f4f8ff"), 2.2)]])
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = star_list.size()
	_stars_mm = MultiMeshInstance3D.new()
	_stars_mm.name = "wilds_stars"
	_stars_mm.multimesh = mm
	_stars_mm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(_stars_mm)
	# far glints: one camera-facing quad per star, sized in pixels, faded in by distance (web glintMaterial)
	var gm := MultiMesh.new()
	gm.transform_format = MultiMesh.TRANSFORM_3D
	gm.use_custom_data = true
	var quad := QuadMesh.new()
	quad.size = Vector2(1, 1)
	var sm := ShaderMaterial.new()
	sm.shader = preload("res://systems/wilds/glint.gdshader")
	quad.material = sm
	gm.mesh = quad
	gm.instance_count = star_list.size()
	for s in star_list:
		gm.set_instance_transform(s.slot, Transform3D(Basis(), s.pos + Vector3(0, 0.3, 0)))
		gm.set_instance_custom_data(s.slot, Color(s.phase, 1.0, 0.0, 0.0))
		mm.set_instance_transform(s.slot, Transform3D(Basis(), s.pos))
	_glints_mm = MultiMeshInstance3D.new()
	_glints_mm.name = "wilds_glints"
	_glints_mm.multimesh = gm
	_glints_mm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_glints_mm.extra_cull_margin = 16384.0
	_glints_mm.sorting_offset = 4.0
	root.add_child(_glints_mm)


func _show_star(s: Dictionary, on: bool) -> void:
	s.got = not on
	_stars_mm.multimesh.set_instance_transform(s.slot, Transform3D(Basis(), s.pos) if on else Transform3D(Basis().scaled(Vector3.ZERO), s.pos))
	_glints_mm.multimesh.set_instance_custom_data(s.slot, Color(s.phase, 1.0 if on else 0.0, 0.0, 0.0))


# ---- stars ------------------------------------------------------------------------------------------------------------

func star_total() -> int:
	return star_list.size()


func star_count() -> int:
	var w := wstate()
	var n := 0
	for s in star_list:
		if w.stars.has(s.id):
			n += 1
	return n


## [{id, pos, got, region, lm}] (copies).
func stars() -> Array:
	var w := wstate()
	var out := []
	for s in star_list:
		out.append({"id": s.id, "pos": s.pos, "got": w.stars.has(s.id), "region": s.region, "lm": s.lm})
	return out


func _find_star(id: String):
	for s in star_list:
		if s.id == id:
			return s
	return null


func collect_star(id: String, o := {}) -> bool:
	var s = _find_star(id)
	return _collect_star(s, o) if s != null else false


func _collect_star(s: Dictionary, o := {}) -> bool:
	var w := wstate()
	if w.stars.has(s.id):
		return false
	w.stars[s.id] = 1
	_show_star(s, false)
	var n := star_count()
	var of := star_total()
	var quiet: bool = o.get("silent", false)
	if not quiet:
		_burst("pickup", s.pos)
		_burst("moon_motes", s.pos)
		_sfx("sparkle", {"pos": s.pos})
		_sfx("ui_chime", {"vol": 0.5})
		_toast(tt("toast.star", {"n": n, "of": of}), {"icon": "star", "dur": 2.4})
	var dust := int(D.get("STAR_DUST", 3))
	if dust > 0:
		_award("stardust", s.pos, dust, quiet)
	G.emit("wilds:star", {"id": s.id, "n": n, "of": of})
	# every STAR_STEP: the stars recognise each other
	var step := int(D.get("STAR_STEP", 6))
	var rewards: Array = D.get("STAR_REWARDS", [])
	while int(w.steps) < n / step and int(w.steps) < rewards.size():
		var k := int(w.steps)
		w.steps = k + 1
		var r: Dictionary = rewards[k]
		if not quiet:
			_later(0.9, func(): _toast(tt("toast.starStep", {"line": tt("note.%d" % (k + 1))}), {"icon": "journal", "dur": 6.0}))
		var P = G.sys("player")
		grant({"dust": r.get("dust", 0), "upgrade": r.get("upgrade", "")}, P.pos if P and "pos" in P else s.pos, o)
	markers_dirty = true
	return true


## Bank a loot record {dust, items: {id: n}, upgrade} at pos. A level is applied (its
## worth in stardust, 60, when it is already at the top).
func grant(loot: Dictionary, pos: Vector3, o := {}) -> void:
	if loot.is_empty():
		return
	var at := pos + Vector3(0, 0.6, 0)
	var quiet: bool = o.get("silent", false)
	if int(loot.get("dust", 0)) > 0:
		_award("stardust", at, int(loot.dust), quiet)
	var items = loot.get("items", {})
	if items is Dictionary:
		for id in items:
			_award(str(id), at, int(items[id]), quiet)
	var up := str(loot.get("upgrade", ""))
	if up != "" and up != "<null>":
		var C = G.sys("collect")
		var lv: int = C.apply_upgrade(up, 1) if C else 0
		if lv > 0:
			if not o.get("silent", false):
				var icon := "heart" if up == "hp" else ("spirit" if up == "mana" else up)
				_later(1.6, func(): _toast(tt("toast.upgrade." + up, {"lv": lv}), {"icon": icon, "dur": 4.5}))
		else:
			_award("stardust", at, 60, quiet)


# ---- landmarks ---------------------------------------------------------------------------------------------------

func discover(id: String, o := {}) -> bool:
	for e in lms:
		if e.l.id == id:
			return _discover(e, o)
	return false


func is_found(id: String) -> bool:
	return wstate().lm.has(id)


func _discover(e: Dictionary, o := {}) -> bool:
	var w := wstate()
	var id := str(e.l.id)
	if w.lm.has(id):
		return false
	w.lm[id] = 1
	if roads.NEXT.has(id):
		w.seen["wind_" + str(roads.NEXT[id])] = 1
	if not o.get("silent", false):
		var name := lm_name(id)
		var ui = G.sys("ui")
		var boss := false
		if ui:
			var hud = ui.get("screens").get("hud") if ui.get("screens") is Dictionary else null
			boss = hud != null and hud.get("boss_on") == true
		if e.scale == "large" and ui and not boss:
			ui.banner(name, tt("sub." + id) if G.has_text("gameplay.wilds.sub." + id) else tt("region." + str(e.region)))
		else:
			_toast(tt("toast.found", {"name": name}), {"icon": "pin", "dur": 3.0})
		_sfx("ui_page", {"vol": 0.5})
		var P = G.sys("player")
		var fd := int(D.get("FIND_DUST", 5))
		if fd > 0:
			var at: Vector3 = P.pos + Vector3(0, 0.47, 0) if P else Vector3.ZERO
			_award("stardust", at, fd)
	G.emit("wilds:found", {"id": id, "region": e.region})
	markers_dirty = true
	return true


# ---- lookouts ----------------------------------------------------------------------------------------------------

func sight_from(pos: Vector3, reach: float, o := {}) -> int:
	var w := wstate()
	var n := 0
	for s in star_list:
		if w.stars.has(s.id) or w.sighted.has(s.id):
			continue
		if Vector2(s.pos.x - pos.x, s.pos.z - pos.z).length() > reach:
			continue
		w.sighted[s.id] = 1
		n += 1
	if not o.get("silent", false):
		_tell_sighted(n)
	markers_dirty = true
	return n


func _tell_sighted(n: int) -> void:
	_toast(tt("toast.sighted", {"n": n}) if n > 0 else tt("toast.sightedNone"), {"icon": "eye", "dur": 3.6})


func _cairn_top(id: String) -> Vector3:
	for r in SITES.get("cairns", []):
		if str(r.id) == id:
			return Vector3(float(r.p[0]), float(r.p[1]), float(r.p[2]))
	return resolve_at(id, {"x": 0, "z": 0, "y": ["h0", 0]})


func _add_cairns() -> void:
	var I = G.sys("interact")
	if I == null:
		return
	for id in D.get("CAIRNS", []):
		var cid := str(id)
		if not LM.has(cid):
			continue
		var top := _cairn_top(cid)
		_cairn_h.append(I.add({"pos": top, "radius": 2.8, "priority": 1,
			"enabled": func(): return not wstate().cairns.has(cid),
			"prompt": func(): return tt("prompt.cairn"),
			"on_interact": func(): cairn_stone(cid)}))


func cairn_stone(id: String, o := {}) -> bool:
	var w := wstate()
	if w.cairns.has(id) or not LM.has(id):
		return false
	var l: Dictionary = LM[id]
	w.cairns[id] = 1
	var P = G.sys("player")
	if P and P.has_method("play_action"):
		P.play_action("interact", {"once": true})
	_sfx("rock_fall", {"vol": 0.35})
	var W = G.sys("world")
	var cd := int(D.get("CAIRN_DUST", 10))
	var quiet: bool = o.get("silent", false)
	if cd > 0 and W:
		_award("stardust", Vector3(float(l.x), W.height_at(float(l.x), float(l.z)) + 2.6, float(l.z)), cd, quiet)
	if not quiet:
		_toast(tt("toast.cairn"), {"icon": "eye", "dur": 2.6})
	# noted with the stone, for the cairn can be read only once: she may leave the game before the word comes
	var n := sight_from(Vector3(float(l.x), 0, float(l.z)), float(D.get("CAIRN_REACH", 700)), {"silent": true})
	if not quiet:
		_later(1.4, func(): _tell_sighted(n))
	return true


func _check_perches(P) -> void:
	var w := wstate()
	var W = G.sys("world")
	if W == null:
		return
	for pv in D.get("PERCHES", []):
		var id := str(pv.id)
		if w.perches.has(id):
			continue
		var l: Dictionary = LM.get(str(pv.lm), {})
		if l.is_empty():
			continue
		var p: Vector3 = P.pos
		if landmark_dist(l, p.x, p.z) > float(pv.get("r", 7)):
			continue
		var above := float(pv.above)
		if p.y - W.height_at(p.x, p.z) < above and p.y - W.height_at(float(l.x), float(l.z)) < above:
			continue
		w.perches[id] = 1
		sight_from(p, float(pv.reach))


# ---- providers ---------------------------------------------------------------------------------------------------

## Another system's markers for the map (web RC.markers(out) / PG.markers(out)): callable(out: Array).
func add_marker_source(fn: Callable) -> void:
	_marker_sources.append(fn)


func markers() -> Array:
	var w := wstate()
	var out := []
	for e in lms:
		if w.lm.has(e.l.id):
			out.append({"x": float(e.l.x), "z": float(e.l.z), "icon": "pin", "label": lm_name(e.l.id),
				"landmark": e.l.id, "symbol": e.l.kind, "scale": e.scale,
				"kind": "place", "color": "#9b8a6a"})
	for s in star_list:
		if w.sighted.has(s.id) and not w.stars.has(s.id):
			out.append({"x": s.pos.x, "z": s.pos.z, "icon": "star", "label": "", "kind": "collectible", "color": "#b9c8ff"})
	if puzzles:
		puzzles.markers(out)
	for fn in _marker_sources:
		if (fn as Callable).is_valid():
			fn.call(out)
	markers_dirty = false
	return out


## The 旅途见闻 journal page (ui/screens/menu/wilds.gd): stars + revealed note lines, one entry per region, rings.
func journal() -> Dictionary:
	var w := wstate()
	var regions := []
	var by_id := {}
	for id in D.get("WILD_REGIONS", ["coast", "moor", "heart", "crags", "vale", "west"]):
		var r := {"id": id, "name": tt("region." + id), "desc": tt("regionDesc." + id), "found": 0, "of": 0, "stars": 0,
			"starsOf": 0, "chests": 0, "chestsOf": 0, "places": []}
		regions.append(r)
		by_id[id] = r
	for e in lms:
		var r: Dictionary = by_id[e.region]
		r.of += 1
		if w.lm.has(e.l.id):
			r.found += 1
			r.places.append({"id": e.l.id, "name": lm_name(e.l.id), "scale": e.scale})
	if page_places.is_valid():
		for r in regions:
			var extra = page_places.call(r.id)
			if extra is Array:
				r.places.append_array(extra)
	for s in star_list:
		var r: Dictionary = by_id[s.region]
		r.starsOf += 1
		if w.stars.has(s.id):
			r.stars += 1
	for p in puzzle_defs():
		var l: Dictionary = LM.get(str(p.lm), {})
		if l.is_empty():
			continue
		var r: Dictionary = by_id[region_of(float(l.x), float(l.z))]
		r.chestsOf += 1
		if str(w.puzzles.get(p.id, "")) == "open":
			r.chests += 1
	var lines := []
	var rewards: Array = D.get("STAR_REWARDS", [])
	for i in range(1, mini(int(w.steps), rewards.size()) + 1):
		lines.append(tt("note.%d" % i))
	var step := int(D.get("STAR_STEP", 6))
	var rings = ring_journal.call() if ring_journal.is_valid() else []
	return {
		"stars": {"n": star_count(), "of": star_total(), "lines": lines, "step": step, "next": mini(rewards.size(), int(w.steps) + 1) * step},
		"regions": regions,
		"rings": rings if rings is Array else [],
		"found": w.lm.size(), "foundOf": lms.size(),
	}


# ---- update -------------------------------------------------------------------------------------------------------

func _process(dt: float) -> void:
	if not ready_ok:
		return
	_time += dt
	var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
	var cx: float = cam.global_position.x if cam else 0.0
	var cz: float = cam.global_position.z if cam else 0.0
	var mm := _stars_mm.multimesh
	for s in star_list:
		if s.got:
			continue
		var dx: float = s.pos.x - cx
		var dz: float = s.pos.z - cz
		if dx * dx + dz * dz > NEAR * NEAR:
			continue
		var k := 1.0 + 0.06 * sin(_time * 3.1 + s.phase)
		_x.basis = Basis(Vector3.UP, _time * 1.2 + s.phase).scaled(Vector3(k, k, k))
		_x.origin = s.pos + Vector3(0, sin(_time * 1.6 + s.phase) * 0.12, 0)
		mm.set_instance_transform(s.slot, _x)
	var P = G.sys("player")
	var sv = G.sys("save")
	var playing: bool = G.mode == "play" and P != null and "pos" in P and not P.dead and (sv == null or sv.started)
	if not playing:
		_reset_watch()
	if playing:
		var pp: Vector3 = P.pos
		var py := pp.y + 0.9
		for s in star_list:
			if s.got:
				continue
			var dx: float = s.pos.x - pp.x
			var dz: float = s.pos.z - pp.z
			if absf(dx) > 3.0 or absf(dz) > 3.0:
				continue
			var dy: float = s.pos.y - py
			if dx * dx + dz * dz + dy * dy < 2.6 * 2.6:
				_collect_star(s)
		_scan_t -= dt
		if _scan_t <= 0.0:
			_scan_t = 0.3
			var W = G.sys("world")
			var w := wstate()
			if roads.scan(pp, w):
				_reset_watch()
				markers_dirty = true
				if _time >= _next_chime:
					_next_chime = _time + 5.0
					_sfx("bell_small", {"vol":0.33, "pitch":1.16})
					_toast(G.t("chart.heard", {"name":G.t("chart.hint"+str(roads.last_family))}), {"icon":"journal", "dur":2.8})
			else:
				_observe(pp,w,absf(float(P.speed)),not P.grounded or P.on_broom or P.gliding)
			if W:
				var gy: float = W.height_at(pp.x, pp.z)
				for e in lms:
					if not w.lm.has(e.l.id) and landmark_dist(e.l, pp.x, pp.z) < float(e.l.get("r", 10)) + 18.0 and absf(pp.y - gy) < 140.0:
						_discover(e)
		_perch_t -= dt
		if _perch_t <= 0.0:
			_perch_t = 0.5
			_check_perches(P)
	if puzzles:
		puzzles.update(dt, playing, cam)


func _reset_watch() -> void:
	_watching = ""
	_linger = 0.0


## A quiet pause on foot reveals nearby, already existing stars. No
## pickup, new currency, route requirement or change to star counts.
func _observe(pos: Vector3, w: Dictionary, speed: float, flying: bool) -> void:
	if flying or speed > 1.15:
		_reset_watch()
		return
	var life = G.sys("life")
	var site = life.field_site(pos) if life and life.has_method("field_site") else null
	if not site or w.seen.has(site.key):
		_reset_watch()
		return
	if _watching != site.key:
		_watching = site.key
		_linger = 0.0
		return
	_linger += 0.3
	if _linger < 1.8 or _time < _next_chime:
		return
	w.seen[site.key] = 1
	_reset_watch()
	var n := sight_from(site.at,site.reach,{"silent":true})
	var line := G.t("client.field."+str(site.id))
	if n > 0:
		line += G.t("client.field.sighted",{"n":n})
	_next_chime = _time+5.0
	_sfx("bell_small",{"vol":0.27,"pitch":1.27})
	_toast(line,{"icon":"journal","dur":5.0})


# ---- helpers ------------------------------------------------------------------------------------------------------

func _award(kind: String, pos: Vector3, n: int, quiet := false) -> void:
	var C = G.sys("collect")
	if C and C.grant_reward(kind, pos, n, quiet):
		return
	# Non-inventory drops such as health keep their physical pickup rules.
	G.emit("combat:drop", {"kind": kind, "pos": pos, "n": n})


func _toast(text: String, o: Dictionary) -> void:
	last_toasts.append(text)
	if last_toasts.size() > 16:
		last_toasts.pop_front()
	var ui = G.sys("ui")
	if ui:
		ui.toast(text, o)


func _burst(name: String, at: Vector3, o := {}) -> void:
	var fx = G.sys("fx")
	if fx and fx.has_method("burst"):
		fx.burst(name, at, o)


func _sfx(id: String, o := {}) -> void:
	var a = G.sys("audio")
	if a and a.has_method("sfx"):
		a.sfx(id, o)


func _later(sec: float, fn: Callable) -> void:
	if is_inside_tree():
		get_tree().create_timer(sec, false).timeout.connect(fn)
