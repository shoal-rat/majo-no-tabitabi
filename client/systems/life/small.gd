extends RefCounted
## small — the small ambient life round her (life module `small`; web src/world/life.js manager + life/kinds.js +
## life/meshes.js, docs/systems/life-small.md): birds, insects, frogs, fish shadows, jellies (and leaping fish) in
## groups that spawn in a ring round her where the land suits them, scatter from her and from blasts (L.threats),
## drift with the wind, settle again, fade out (scale) when far and are recycled. Purely visual.
##
## Draws: at most five, one MultiMesh per body (bird, insect, frog — frogs + leapers, fish, jelly); all motion in the
## vertex shaders from per-instance data (small_meshes.gd, small_*.gdshader). bird / insect / frog lit by the look,
## fish / jelly unlit; no shadows. Caps on 'high': bird 150, insect 110, frog 10 (+ 6 leapers), fish 24, jelly 12,
## × max(0.5, tier); group counts × tier (life.tier: low .3, med .65, high 1, ultra 1.3).
##
## Module API (life.gd forwards spawn): setup(life), update(dt), clear(), stats(), spawn(id, x, z, force), shots().
##   spawn(id, x, z, force = false)  tests: a group of that type at / near (x, z), ignoring the land check
##                                   (force: exactly at (x, z), no spot finder); returns the group or null
##   stats() -> {groups, counts {bird, insect, frog, fish, jelly, leaper}, by {group id: agents}, draws, caps, ms}
##   caps_for(tier) -> {body: cap}   (static)

const Brains := preload("res://systems/life/small_brains.gd")
const Kinds := preload("res://systems/life/small_kinds.gd")
const Meshes := preload("res://systems/life/small_meshes.gd")
const SPAWN_EVERY := 0.35
const Refuges := preload("res://systems/life/small_sites.gd")
var refuges := Refuges.new()

var L
var tier := 1.0
var caps := {}
var brains: Brains
var kinds: Kinds
var groups: Array[Brains.Group] = []
var bodies: Array = []            # [Meshes.Body]: bird, insect, frog, fish, jelly
var b_bird: Meshes.Body
var b_insect: Meshes.Body
var b_frog: Meshes.Body
var b_fish: Meshes.Body
var b_jelly: Meshes.Body
var time := 0.0
var ms := 0.0
var _spawn_t := 0.0
var _fail: Dictionary = {}        # Def -> time until which the type rests
var _need := PackedFloat32Array()
var _cap_frog := 10
var _cap_leap := 6
var _n_frog := 0
var _n_leap := 0
var _resolved := false


static func caps_for(t: float) -> Dictionary:
	var out := {}
	for k in Kinds.CAPS:
		out[k] = maxi(4, roundi(Kinds.CAPS[k] * maxf(0.5, t)))
	return out


func setup(life) -> void:
	L = life
	tier = float(L.tier)
	caps = caps_for(tier)
	brains = Brains.new()
	brains.L = L
	brains.tier = tier
	brains.W = G.sys("world")
	brains.Wa = G.sys("water")
	refuges.setup(brains.W)
	kinds = Kinds.new(brains)
	_need.resize(kinds.defs.size())
	var lo := str(G.quality.get("name", "high")) == "low"
	_cap_frog = int(caps.frog)
	_cap_leap = int(caps.leaper)
	b_bird = Meshes.Body.new("bird", Meshes.bird_mesh(lo), caps.bird, Meshes.material("bird"))
	b_insect = Meshes.Body.new("insect", Meshes.insect_mesh(), caps.insect, Meshes.material("insect"))
	b_frog = Meshes.Body.new("frog", Meshes.frog_mesh(), _cap_frog + _cap_leap, Meshes.material("frog"))
	b_fish = Meshes.Body.new("fish", Meshes.fish_mesh(), caps.fish, Meshes.material("fish"))
	b_jelly = Meshes.Body.new("jelly", Meshes.jelly_mesh(), caps.jelly, Meshes.material("jelly"))
	bodies = [b_bird, b_insect, b_frog, b_fish, b_jelly]
	var root := Node3D.new()
	root.name = "small"
	L.root.add_child(root)
	for b in bodies:
		root.add_child(b.node)


## systems set up after life (elements, fx): looked up once the game has booted
func _resolve() -> void:
	if _resolved or not G.booted_ok:
		return
	_resolved = true
	var E = G.sys("elements")
	brains.El = E if E != null and E.has_method("wind_at") else null
	brains.Fx = G.sys("fx")
	if brains.Wa == null:
		brains.Wa = G.sys("water")


func update(dt: float) -> void:
	if dt <= 0.0:
		return
	var t0 := Time.get_ticks_usec()
	var pi: Dictionary = L.player_info
	if not pi.valid:
		return
	time += dt
	brains.dt = dt
	brains.time = time
	brains.px = pi.x
	brains.py = pi.y
	brains.pz = pi.z
	brains.pyaw = pi.yaw
	brains.pfast = pi.fast
	brains.pvalid = true
	_spawn_t -= dt
	if _spawn_t <= 0.0:
		_spawn_t = SPAWN_EVERY
		_resolve()
		_manage()
	for i in range(groups.size() - 1, -1, -1):
		var g: Brains.Group = groups[i]
		brains.update_group(g)
		# fade in on spawn, out when the group is recycled or an agent hides (scale, so no transparency is needed)
		var alive := 0
		for a in g.agents:
			var target := 0.0 if g.leaving else a.s_t
			a.s += signf(target - a.s) * minf(absf(target - a.s), dt * a.fade_k)
			if a.s > 0.001:
				alive += 1
		if g.leaving and alive == 0:
			g.dead = true
		if g.dead:
			groups.remove_at(i)
	_write()
	ms = lerpf(ms, float(Time.get_ticks_usec() - t0) / 1000.0, 0.05)


# ---- group management (web manage / trySpawn) --------------------------------------------------------------------------
## One resident group while in range. Use the existing bodies, group
## caps and threat response. Recycle the old shift when weather changes.
func _residents(site: Refuges.Site, hour: float, rain: float) -> void:
	var kind := site.species(hour,rain) if site else ""
	var found := false
	for g in groups:
		if g.leaving:
			continue
		if g.home_id.is_empty():
			if site and g.def.beh == Brains.B_INSECT and (rain > 0.32 or hour < 6.4 or hour >= 18.4):
				g.leaving = true
			continue
		if not site or g.home_id != site.id or g.def.id != kind:
			g.leaving = true
		else:
			found = true
	if kind.is_empty() or found:
		return
	var g := Brains.Group.new()
	g.def = kinds.by_id[kind]
	g.home_id = site.id
	g.spot_x = site.nest.x
	g.spot_y = site.nest.y
	g.spot_z = site.nest.z
	g.x = g.spot_x
	g.y = g.spot_y
	g.z = g.spot_z
	g.has_spot_y = true
	g.has_wa = kind == "frogs"
	g.wa = PI  # the tarn's south beach, facing into the water
	brains.init_group(g,kinds.species[g.def.sp])
	groups.push_front(g)


func _manage() -> void:
	var px := brains.px
	var pz := brains.pz
	var wt = G.sys("weather")
	var sheltered: bool = wt != null and "state" in wt and bool(wt.state.get("sheltered", false))   # web journeyWeather.state
	var site := refuges.lookup(Vector3(px,brains.py,pz),false)
	var sky = G.sys("sky")
	var rain := float(sky.weather.rain) if sky else 0.0
	var hour := float(sky.hour()) if sky else 12.0
	_residents(null if sheltered else site,hour,rain)
	# drop groups that are far behind; swallows leave when she is sheltered
	for g in groups:
		var dx: float = g.x - px
		var dz: float = g.z - pz
		if g.home_id.is_empty() and (dx * dx + dz * dz > g.def.keep * g.def.keep or (sheltered and g.def.id == "swallows")):
			g.leaving = true
	var w_here := Kinds.land_weights(kinds.veil_at(px, pz))
	# companions that follow her (swallows, bats, geese) leave when she walks into another land
	for g in groups:
		if g.def.follows and Kinds.land_match(g.def, w_here) < 0.2:
			g.leaving = true
	# need = (want - have) / want, want = max × max(tier, low floor) × land match at her spot
	for i in kinds.defs.size():
		var d: Kinds.Def = kinds.defs[i]
		_need[i] = 0.0
		if site and d.beh == Brains.B_INSECT and (rain > 0.32 or hour < 6.4 or hour >= 18.4):
			continue
		if sheltered and d.id == "swallows":
			continue
		if float(_fail.get(d, -1.0)) > time:
			continue
		var want := roundi(d.max_n * maxf(tier, d.low_floor) * Kinds.land_match(d, w_here))
		if want <= 0:
			continue
		var have := 0
		for g in groups:
			if g.def == d and not g.leaving:
				have += 1
		_need[i] = float(want - have) / want
	# the three neediest types try; a type whose spot finder fails rests 3–6 s so it cannot starve the others
	for k in 3:
		var bi := -1
		var bn := 0.0
		for i in _need.size():
			if _need[i] > bn:
				bn = _need[i]
				bi = i
		if bi < 0:
			break
		_need[bi] = 0.0
		var d: Kinds.Def = kinds.defs[bi]
		if _try_spawn(d, px, pz, false) != null:
			break
		_fail[d] = time + 3.0 + Brains.rng.randf() * 3.0


func _try_spawn(d: Kinds.Def, px: float, pz: float, forced: bool, exact := false) -> Brains.Group:
	var yaw := brains.pyaw
	var vp = L.get_viewport()
	var cam: Camera3D = vp.get_camera_3d() if vp else null
	if cam:
		var f := -cam.global_transform.basis.z
		yaw = atan2(f.x, f.z)
	for i in (24 if forced else 6):
		var a := 0.0 if forced and i == 0 else (yaw + Brains.rnd(-1.2, 1.2) if Brains.rng.randf() < 0.6 else Brains.rnd(0.0, TAU))
		var dd := 0.0 if forced and i == 0 else (Brains.rnd(1.0, 14.0) if forced else Brains.rnd(d.near, d.far))
		var x := px + sin(a) * dd
		var z := pz + cos(a) * dd
		var w := Kinds.land_weights(kinds.veil_at(x, z))
		if not forced and Kinds.land_match(d, w) < 0.5:
			continue
		if exact:
			kinds.has_y = false
			kinds.has_wa = false
			kinds.has_crown = false
			kinds.spot_x = x
			kinds.spot_z = z
		elif not kinds.find(d, x, z):
			continue
		var sx := kinds.spot_x
		var sz := kinds.spot_z
		# no two groups of the same type on top of each other
		if not forced:
			var close := false
			for g in groups:
				if g.def == d and Vector2(g.x - sx, g.z - sz).length() < d.spacing:
					close = true
					break
			if close:
				continue
		var g := Brains.Group.new()
		g.def = d
		g.x = sx
		g.z = sz
		g.spot_x = sx
		g.spot_z = sz
		g.has_spot_y = kinds.has_y
		g.spot_y = kinds.spot_y
		g.y = kinds.spot_y if kinds.has_y else brains.ground(sx, sz)
		g.has_wa = kinds.has_wa
		g.wa = kinds.wa
		g.crown = kinds.has_crown
		g.crown_r = kinds.crown_r
		g.crown_top = kinds.crown_top
		brains.init_group(g, kinds.species.get(d.sp))
		if d.interval > 0.0:
			_fail[d] = time + d.interval + Brains.rng.randf() * 18.0
		groups.append(g)
		return g
	return null


# ---- API --------------------------------------------------------------------------------------------------------------
## Spawn a group now (tests): type id from small_kinds.gd GROUPS, at (x, z) or the best spot near it.
func spawn(id: String, x: float, z: float, force := false) -> Brains.Group:
	var d = kinds.by_id.get(id) if kinds else null
	if d == null:
		return null
	var pi: Dictionary = L.player_info
	if pi.valid:   # the behaviours read her (skein heading, swoop centre) at init
		brains.px = pi.x
		brains.py = pi.y
		brains.pz = pi.z
		brains.pyaw = pi.yaw
		brains.pfast = pi.fast
		brains.pvalid = true
	return _try_spawn(d, x, z, true, force)


func clear() -> void:
	groups.clear()
	_fail.clear()
	for b in bodies:
		b.clear()


func stats() -> Dictionary:
	var by := {}
	for g in groups:
		by[g.def.id] = int(by.get(g.def.id, 0)) + g.agents.size()
	var draws := 0
	for b in bodies:
		if b.node.visible:
			draws += 1
	return {"groups": groups.size(), "counts": {"bird": b_bird.n if b_bird else 0, "insect": b_insect.n if b_insect else 0,
		"frog": _n_frog, "leaper": _n_leap, "fish": b_fish.n if b_fish else 0, "jelly": b_jelly.n if b_jelly else 0},
		"by": by, "draws": draws, "caps": caps, "ms": snappedf(ms, 0.001)}


# ---- write instance buffers --------------------------------------------------------------------------------------------
func _write() -> void:
	for b in bodies:
		b.begin()
	_n_frog = 0
	_n_leap = 0
	for g: Brains.Group in groups:
		for a: Brains.Agent in g.agents:
			if a.hide or a.s <= 0.001:
				continue
			var bs := Basis.from_euler(Vector3(a.pitch, a.yaw, a.bank), EULER_ORDER_YXZ) * (a.size * a.s)
			var p := Vector3(a.x, a.y, a.z)
			match a.body:
				Brains.BIRD:
					var ln := float(roundi(clampf(a.sh0, 0.0, 1.0) * 4095.0) + roundi(clampf(a.sh1, 0.0, 1.0) * 4095.0) * 4096)
					b_bird.put(bs, p, Vector4(a.pa, a.pb, a.sh2, ln), Vector4(a.phase, a.amp, a.fold, a.sh3))
				Brains.INSECT:
					b_insect.put(bs, p, Vector4(a.pa, a.pb, a.sh0, a.sh1), Vector4(a.phase, a.amp, a.glow, float(a.sp.kind) + a.sh2 * 0.98))
				Brains.FROG:
					if _n_frog < _cap_frog:
						_n_frog += 1
						b_frog.put(bs, p, Vector4(a.pa, a.pb, 0.0, a.glow), Vector4(a.phase, a.amp, a.fold, 0.0))
				Brains.LEAPER:
					if _n_leap < _cap_leap:
						_n_leap += 1
						b_frog.put(bs, p, Vector4(a.pa, a.pb, 1.0, 0.0), Vector4(a.phase, a.amp, 0.0, 0.0))
				Brains.FISH:
					b_fish.put(bs, p, Vector4(a.col.r, a.col.g, a.col.b, a.glow), Vector4(a.phase, a.amp, a.sh0, 0.0))
				Brains.JELLY:
					b_jelly.put(bs, p, Vector4(a.col.r, a.col.g, a.col.b, a.glow), Vector4(a.phase, a.col2.r, a.col2.g, a.col2.b))
	for b in bodies:
		b.commit()


# ---- captures (systems/life/shots.gd) ---------------------------------------------------------------------------------
func shots() -> Dictionary:
	return {"small_meadow": _shot_meadow, "small_coast": _shot_coast, "small_flock": _shot_flock}


## the crossing road through the wilds at mid-morning: sparrows pecking on the path, butterflies and bees over the flowers,
## swallows round her (she stands 9 m off, outside the sparrows' 6.5 m; the camera is not a threat)
func _shot_meadow(s) -> void:
	var spot := _search(kinds.by_id.songbirds, -335.0, -239.0, 120.0)   # the crossing road through the wilds
	if spot == Vector2.INF:
		spot = Vector2(-335.0, -239.0)
	await s.place(spot.x, spot.y + 9.0, PI, 10.0, 90)
	clear()
	var y := brains.ground(spot.x, spot.y)
	spawn("songbirds", spot.x, spot.y, true)
	spawn("butterflies", spot.x + 1.2, spot.y + 3.0, true)
	spawn("bees", spot.x - 1.0, spot.y + 3.5, true)
	spawn("swallows", spot.x, spot.y + 9.0, true)
	await s.wait(150)
	await s.view(Vector3(spot.x + 0.5, y + 0.8, spot.y + 4.2), Vector3(spot.x, y + 0.2, spot.y - 0.5))


## a south-east beach: gulls standing on the sand, gulls wheeling over the sea behind them
func _shot_coast(s) -> void:
	var spot := _search(kinds.by_id.gulls, 1692.0, 855.0, 60.0)   # one of the few flat beaches of the 2.1.0 coast
	if spot == Vector2.INF:
		spot = Vector2(1692.0, 855.0)
	var sea := kinds.near_water(spot.x, spot.y, 14.0)
	if is_nan(sea):
		sea = 0.0
	var dir := Vector2(sin(sea), cos(sea))
	var her := spot - dir * 14.0
	await s.place(her.x, her.y, sea, 15.0, 90)
	clear()
	var y := brains.ground(spot.x, spot.y)
	spawn("gulls", spot.x, spot.y, true)
	spawn("gullsky", spot.x + dir.x * 26.0, spot.y + dir.y * 26.0, true)
	await s.wait(200)
	var cam := spot - dir * 5.0 + Vector2(dir.y, -dir.x) * 2.0
	var cy := maxf(brains.ground(cam.x, cam.y), y) + 1.3
	await s.view(Vector3(cam.x, cy, cam.y), Vector3(spot.x + dir.x * 10.0, y + 2.0, spot.y + dir.y * 10.0))


## open country on the east moor: the starling murmuration, crows wheeling, geese, finches in a tree crown
func _shot_flock(s) -> void:
	await s.place(1340.0, -110.0, 0.0, 16.0, 90)
	clear()
	var P = G.sys("player")
	var b: Vector3 = P.pos if P else Vector3(1340.0, 0.0, -110.0)
	spawn("starlings", b.x, b.z + 45.0, true)
	spawn("crowsky", b.x - 20.0, b.z + 40.0, true)
	spawn("geese", b.x, b.z, true)
	spawn("treebirds", b.x, b.z + 20.0, false)
	await s.wait(200)
	# look up at the murmuration where it has drifted to, from 24 m off and 14 m below it
	var c := b + Vector3(0.0, 26.0, 45.0)
	for g in groups:
		if g.def.id == "starlings":
			c = Vector3(g.cx, maxf(brains.ground(g.cx, g.cz), g.base * 0.5) + g.H, g.cz)
	var to_her := Vector3(b.x - c.x, 0.0, b.z - c.z).normalized()
	var eye := c + to_her * 24.0
	eye.y = maxf(brains.ground(eye.x, eye.z) + 2.0, c.y - 14.0)
	await s.view(eye, c)


## the first spot of a type in rings round (x, z), clear_r m from any built place (shot staging only)
func _search(d, x: float, z: float, r: float, clear_r := 0.0) -> Vector2:
	var places: Array = []
	if clear_r > 0.0:
		var j = JSON.parse_string(FileAccess.get_file_as_string("res://assets/world/anchors.json"))
		if j is Dictionary:
			for p in j.get("places", {}).values():
				places.append(Vector2(float(p.centre[0]), float(p.centre[2])))
	var step := 8.0
	var k := 0.0
	while k <= r:
		var n := maxi(1, int(TAU * k / step))
		for i in n:
			var a := TAU * i / n
			if kinds.find(d, x + sin(a) * k, z + cos(a) * k):
				var q := Vector2(kinds.spot_x, kinds.spot_z)
				var near := false
				for p in places:
					if q.distance_to(p) < clear_r:
						near = true
				if not near:
					return q
		k += step
	return Vector2.INF
