class_name CombatEncounters
extends RefCounted
## Journey encounters (web src/combat/encounters.js): streams the camps, the named elites, a light sprinkle of roamers
## along the road and the lake shore, air ambushes on broom riders and the occasional pickpocket. Story-aware:
##   armed  only once she has left home as a witch (quest "apprentice" done; params foes=1 / C.force_armed for tests;
##          no quest system yet = armed, as the web without G.quests)
##   calm   any non-play mode, C.story_calm, a story scene / dialogue / Fran's spar, the eclipse crossing over the lake:
##          foes stop, forget her and drift home (C.calm), nothing new spawns and ambushers leave
##   never  inside NO_FOES (home, Fran's forest, the city), on warded ground or within 35 m of a story anchor
## Streaming is by distance to her, twice a second (camps 88 m, 120 m on the broom, gone past 150 m), and made ready from
## further off, so that nothing hitches and nothing comes out of the air before her eyes. Groups are Dictionaries: the
## camps.json row + {alive: [Foe], spawned, engaged, set (all is ready), held (its time came with her about)}; a foe's camp
## and encounter point at its group.
## Save (save_state / load_state, web G.state.combat): {cleared: {camp: play_time}, elites: {id: play_time},
## seen: {type: true}, goals: {camp: {t: play_time, n: times}}, trials: {best, clears}}.

const SPAWN_R := 88.0
const SPAWN_R_AIR := 120.0
const DESPAWN_R := 150.0
const READY_R := 176.0         # a band is made ready from here on, one thing a frame: its bodies and what its camp is about
const NEAR_R := 48.0           # one whose time comes with her about waits until she is this far off, or looks elsewhere
const ELBOW := 0.3             # m of air round a foe that is set down
const FIRE_CALM := 55.0        # m round a fire beside the road (systems/campfire) that no roadside foe keeps
const RANDOM_AFFIX := ["frenzy", "warded", "bulwark", "blink", "leech", "volatile"]
const INV_SYS := ["inventory", "gameplay"]
const FLAG_SYS := ["story", "save"]

var C
var active := false            # something of the journey population is out
var camps: Array = []          # groups (CAMPS rows)
var elites: Array = []         # groups (ELITES rows)
var sprinkles = null           # Array of roadside spots, built at the first update
var shore = null               # Array of lake-shore spots (open after the eclipse crossing)
var ambush = null              # {id, x, z, r, alive, t, far_t, retreating, rt} while an air ambush is out
var thief: Foe = null
var state := _fresh_state()
var flags: Dictionary = {}     # story flags when no story / save system answers (journey_eclipse_peak)
var inventory: Dictionary = {} # her pouch when no inventory system answers (stardust, dango): the pickpocket reads it

var _acc := 0.0
var _coming: Array = []        # bands that are being made ready
var _next_ambush_t := 60.0
var _ambush_roll_t := 0.0
var _next_thief_t := 150.0
var _thief_roll_t := 0.0
var _forced := false
var _no_foes: Array = []
var _anchors: Array = []       # Vector2 of every JOURNEY_ANCHORS row
var _road: Array = []
var _fires: Array = []         # Vector2 of every fire beside the road
var _zones: Array = []
var _shore_row: Dictionary = {}
var _city := Vector2(-2160, -520)


func _init(c) -> void:
	C = c
	var d: Dictionary = G.data("camps", {})
	for row in d.get("CAMPS", []):
		camps.append(make_group(row))
	for row in d.get("ELITES", []):
		elites.append(make_group(row))
	_no_foes = d.get("NO_FOES", [])
	_zones = d.get("SPRINKLE", [])
	_shore_row = d.get("SHORE", {})
	var jm: Dictionary = G.data("journey-map", {})
	_road = jm.get("ROAD_ACROSS", [])
	for a in jm.get("JOURNEY_ANCHORS", {}).values():
		_anchors.append(Vector2(float(a.x), float(a.z)))
	var lands: Dictionary = G.data("regions", {})
	for id in lands:
		if lands[id] is Dictionary and lands[id].get("script") == "fireside":
			_fires.append(Vector2(float(lands[id].site[0]), float(lands[id].site[1])))
	var city = jm.get("CITY")
	if city is Dictionary:
		_city = Vector2(float(city.x), float(city.z))
	G.on("enemy:aggro", _on_aggro)
	G.on("combat:ambush", _on_ambush_hint)
	G.on("enemy:killed", _on_enemy_killed)


static func _fresh_state() -> Dictionary:
	return {"cleared": {}, "elites": {}, "seen": {}, "goals": {}, "trials": {"best": 0.0, "clears": 0}}


## A runtime group from a camps.json row (camps, elites; tests add their own).
func make_group(row: Dictionary) -> Dictionary:
	var g := row.duplicate(true)
	g["alive"] = []
	g["spawned"] = false
	g["engaged"] = false
	return g


# ---- story gates -----------------------------------------------------------------------------------------------------

func armed() -> bool:
	if C.force_armed or str(G.params.get("foes", "")) == "1":
		return true
	var q = G.sys("quests")
	if q == null:
		q = G.sys("story")
	if q == null or not q.has_method("is_done"):
		return true
	return bool(q.is_done("apprentice"))


## web E.calm: story scenes, dialogue, the spar, the eclipse crossing (guild.gd asks it too).
func calm() -> bool:
	if G.mode != "play" or C.story_calm:
		return true
	var S = G.sys("story")
	if S != null:
		if S.get("busy") == true:
			return true
		var fin = S.get("finale")
		if fin != null and fin.get("active") == true:
			return true
	if C.spar != null and C.spar.active:
		return true
	var dl = S.get("dialogue") if S != null else null
	if dl != null and dl.get("active") == true:
		return true
	# the eclipse crossing: the lake step of episode two, anywhere near the lake
	if S != null and S.has_method("current"):
		var cur = S.current()
		if cur is Dictionary and cur.get("id") == "lake":
			var pp: Vector3 = C.player_pos()
			if Vector2(pp.x - 1725.0, pp.z + 48.0).length() < 420.0:
				return true
	var jw = G.sys("weather")   # systems/weather (round 3): state.eclipse 0..1
	if jw != null:
		var st = jw.get("state")
		if st is Dictionary and float(st.get("eclipse", 0.0)) > 0.05:
			return true
	return false


## Play time (web G.state.playTime) when a save system keeps it, else the combat clock.
func now() -> float:
	var sv = G.sys("save")
	if sv != null and sv.get("started") == true:   # play time ticks only while a journey runs
		var st = sv.get("state")
		if st is Dictionary and (st.get("playTime") is float or st.get("playTime") is int):
			return float(st.playTime)
		if sv.get("play_time") != null:
			return float(sv.play_time)
	return C.time


func _flag(name: String) -> bool:
	for s in FLAG_SYS:
		var sy = G.sys(s)
		if sy != null and sy.has_method("flag"):
			return bool(sy.flag(name))
	return bool(flags.get(name, false))


func _inv(item: String) -> float:
	for s in INV_SYS:
		var sy = G.sys(s)
		if sy != null and sy.has_method("count"):
			return float(sy.count(item))
	var sv = G.sys("save")   # the save keeps her pouch (web G.state.inventory)
	if sv != null and sv.has_method("item_count"):
		return float(sv.item_count(item))
	return float(inventory.get(item, 0))


func _small() -> bool:
	var q: Dictionary = G.quality
	return bool(q.get("mobile", false)) or str(q.get("name", "")) == "low" or OS.has_feature("mobile")


## web G.quality.density: low 0.5, med 0.75, high 1, phones 0.35 (data/quality.json flora_density per tier).
func _density() -> float:
	var q: Dictionary = G.quality
	if bool(q.get("mobile", false)) or OS.has_feature("mobile"):
		return 0.35
	return clampf(float(q.get("density", q.get("flora_density", 1.0))), 0.35, 1.0)


# ---- placement -------------------------------------------------------------------------------------------------------

func _in_district(x: float, z: float) -> bool:
	var w = G.sys("world")
	return w != null and w.districts.cleared(x, z)


func in_no_foes(x: float, z: float, pad := 0.0) -> bool:
	if _in_district(x, z):
		return true
	for n in _no_foes:
		if Vector2(x - float(n.x), z - float(n.z)).length() < float(n.r) + pad:
			return true
	return false


## May a foe stand at (x, z)? (web spotOk)
func spot_ok(x: float, z: float) -> bool:
	if in_no_foes(x, z, 10.0):
		return false
	if C.is_water(x, z) or slope_at(x, z) > 0.55 or protection_at(x, z) > 0.01:
		return false
	for a: Vector2 in _anchors:
		if Vector2(x - a.x, z - a.y).length() < 35.0:
			return false
	return true


## Slope in radians (web ground.slopeAt: normal from heights 0.7 m apart).
func slope_at(x: float, z: float) -> float:
	const E := 0.7
	var hx: float = C.land_at(x + E, z) - C.land_at(x - E, z)
	var hz: float = C.land_at(x, z + E) - C.land_at(x, z - E)
	return acos(clampf(Vector3(-hx, 2.0 * E, -hz).normalized().y, -1.0, 1.0))


## How warded the ground is (web ground.protectionAt): 1 on the city paving (its bounding box here; it lies in the
## city's NO_FOES ring where no spawner reaches) and inside the two houses, fading out 4..10 m around every anchor.
func protection_at(x: float, z: float) -> float:
	if _in_district(x, z):
		return 1.0
	var bx := x - _city.x
	var bz := z - _city.y
	if bx >= -254.0 and bx <= 260.0 and bz >= -270.0 and bz <= 84.0:
		return 1.0
	if (absf(x - 2220.0) < 13.0 and absf(z - 48.0) < 12.0) or (absf(x - 2055.0) < 13.0 and absf(z + 35.0) < 13.0):
		return 1.0
	var closest := INF
	for a: Vector2 in _anchors:
		closest = minf(closest, Vector2(x - a.x, z - a.y).length())
	var k := clampf((closest - 10.0) / (4.0 - 10.0), 0.0, 1.0)
	return k * k * (3.0 - 2.0 * k)


## Is there room for a body of this kind with its feet at `at`? Trunks, rocks and walls count, for a flyer up to where it
## hovers.
func room(def: Dictionary, at: Vector3) -> bool:
	var W = G.sys("world")
	if W == null or not W.has_method("fit"):
		return true
	var up := float(def.get("hover", 0.0)) if def.get("fly", false) else 0.0
	return W.fit(at, float(def.get("radius", 0.5)) + ELBOW, float(def.get("height", 1.2)) + up)


## May a foe of this type be set down at (x, z)? The land first, then its body.
func stands(type: String, x: float, z: float) -> bool:
	return spot_ok(x, z) and room(C.TYPES.get(type, {}), Vector3(x, C.land_at(x, z), z))


## The nearest place to (x, z) where one can stand: the spot itself, then rings of 1.5 m out to `r`.
func place(type: String, x: float, z: float, r := 8.0) -> Vector3:
	for ring in 1 + int(r / 1.5):
		for k in 1 if ring == 0 else 8:
			var a := TAU * k / 8.0 + ring * 0.4
			var px := x + cos(a) * ring * 1.5
			var pz := z + sin(a) * ring * 1.5
			if stands(type, px, pz):
				return Vector3(px, C.land_at(px, pz), pz)
	return Vector3(x, C.land_at(x, z), z)


## Number i of n round the middle of a camp of radius r.
func _ring(type: String, x: float, z: float, r: float, i: int, n: int) -> Vector3:
	for k in 8:
		var a := (float(i) / maxf(1.0, n)) * TAU + randf() * 0.7 + k * 0.9
		var d := r * (0.3 + 0.6 * randf())
		var px := x + cos(a) * d
		var pz := z + sin(a) * d
		if stands(type, px, pz):
			return Vector3(px, C.land_at(px, pz), pz)
	return place(type, x, z, r)


## The solids of a place are in: before that a body test would find room inside every trunk.
func _solid_in(x: float, z: float) -> bool:
	var W = G.sys("world")
	return W == null or not W.has_method("ground_ready") or W.ground_ready(x, z)


## Spawn kinds [[type, n], ...] around group g; null when there is no room for all of them (MAX_ACTIVE).
func spawn_group(g: Dictionary, kinds: Array):
	var total := 0
	for k in kinds:
		total += int(k[1])
	if CombatSpawner.MAX_ACTIVE - C.enemies.size() < total:
		return null
	var i := 0
	var made: Array = []
	var r := float(g.get("r", 0.0))
	if not (r > 0.0):
		r = 8.0
	for k in kinds:
		for j in int(k[1]):
			var p := _ring(str(k[0]), float(g.x), float(g.z), r, i, total)
			i += 1
			var e: Foe = C.spawn(str(k[0]), p, {"camp": g, "roadside": true})
			if e == null:
				continue
			e.encounter = g
			g.alive.append(e)
			made.append(e)
	return made


## `c` is born of `e` or came at its call: it counts wherever `e` counts (camp, elite's band, roadside spot, wave, trial),
## goes when that goes, and leaves nothing behind where `e` leaves nothing. Call it while `e` still stands.
func join(c: Foe, e: Foe) -> void:
	c.encounter = e.encounter
	c.wave = e.wave
	c.persistent = e.persistent
	c.no_drop = e.no_drop
	c.phantom = e.phantom
	for g in [e.encounter, e.camp]:
		if g is Dictionary and g.has("alive") and not g.alive.has(c):
			g.alive.append(c)
	if e.wave is Dictionary:
		e.wave.members.append(c)
	if C.trials.members.has(e):
		C.trials.members.append(c)


# ---- got ready from afar --------------------------------------------------------------------------------------------------

## Is it time for a band whose hour has come? From READY_R on it is made ready, so that it comes out in one light frame. Where
## she has only just turned up herself (a save, a door) it is there at once; where it comes due with her about it waits
## until she is some way off or looks elsewhere.
func _due(g: Dictionary, d: float, within: float) -> bool:
	if not g.get("set", false) and (d >= within or g.get("held", false)):
		_coming.append(g)
		return false
	return d < within and (not g.get("held", false) or d > NEAR_R or _unseen(g))


func _unseen(g: Dictionary) -> bool:
	var cam: Camera3D = C.get_viewport().get_camera_3d()
	return cam == null or not cam.is_position_in_frustum(Vector3(float(g.x), C.land_at(float(g.x), float(g.z)) + 1.0, float(g.z)))


## One thing a frame for the first band in line: a body, or a piece of what its camp is about.
func _make_ready() -> void:
	if _coming.is_empty():
		return
	var g: Dictionary = _coming[0]
	for k: Array in _roster(g):
		FoeBody.ask(FoeBody.file_of(C.TYPES[k[0]]))
	for k: Array in _roster(g):
		if not FoeBody.stock(k[0], C.TYPES[k[0]], int(k[1])):
			return
	if g.has("kinds") and not g.get("held", false) and not C.goals.prepare(g):
		return
	g["set"] = true
	_coming.pop_front()
	_acc = 0.0


## Who a band is made of: [[type, n], …].
func _roster(g: Dictionary) -> Array:
	if g.has("kinds"):
		C.goals.muster(g)
		return g.mobileKinds if _small() and g.has("mobileKinds") else g.kinds
	if g.has("day"):
		return [[_spot_kind(g), 2]]
	return [[str(g.type), 1]] + g.get("escorts", [])


func despawn_group(g: Dictionary) -> void:
	g["set"] = false
	var alive: Array = g.alive
	while not alive.is_empty():
		var e = alive.pop_back()
		if not e.dead:
			C.despawn(e)
	g.spawned = false


func spawn_camp(c: Dictionary) -> void:
	var made = spawn_group(c, _roster(c))
	if made == null:
		return
	c.spawned = true
	c["set"] = false
	c.engaged = false
	c["told"] = false
	if c.get("plain", false):
		c["guild_announced"] = false
	if made.is_empty():
		return
	if c.get("leader") is Dictionary:
		C.make_elite(made[0], c.leader.affixes)
	elif not c.get("plain", false):
		var roll := roll_elite(made.size())
		if not roll.is_empty():
			C.make_elite(made[roll.i], [roll.affix])
	# web data.leader (the howl and the call for help) is the core's data.pack_leader
	if made[0].type == "wolf" and made[0].elite:
		made[0].data["pack_leader"] = true
	C.goals.open(c)


## The camp elite roll (web: 18 %, a random member, one random affix): {i, affix} or {}.
func roll_elite(n: int) -> Dictionary:
	if not (randf() < 0.18):
		return {}
	var i := int(randf() * n)
	return {"i": i, "affix": RANDOM_AFFIX[int(randf() * RANDOM_AFFIX.size())]}


func spawn_elite(el: Dictionary) -> void:
	var so := {"camp": el, "hp_mul": float(CombatTricks.named.get(el.id, el).get("hp", 1.5))}
	if el.has("element"):
		so["element"] = el.element
	if el.has("wardEl"):
		so["ward_el"] = el.wardEl
	var e: Foe = C.spawn(str(el.type), place(str(el.type), float(el.x), float(el.z)), so)
	if e == null:
		return
	e.encounter = el
	e.named = el.id
	el.alive.append(e)
	C.make_elite(e, el.affixes)
	if e.type == "wolf":
		e.data["pack_leader"] = true
	if el.has("escorts"):
		var m = spawn_group(el, el.escorts)
		if m != null:
			for x in m:
				x.encounter = el
	el.spawned = true
	el["set"] = false


# ---- the sprinkle --------------------------------------------------------------------------------------------------------

## The roadside spots (seeded, web buildSprinkles): every `every` metres along ROAD_ACROSS inside a SPRINKLE zone,
## 22..56 m off the road on alternating sides, thinned by the quality density.
func build_sprinkles() -> Array:
	var out: Array = []
	var rng := Rng.new(2207)
	var dens := _density()
	var carry := 0.0
	var side := 1.0
	for i in _road.size() - 1:
		var ax := float(_road[i][0])
		var az := float(_road[i][1])
		var bx := float(_road[i + 1][0])
		var bz := float(_road[i + 1][1])
		var seg := Vector2(bx - ax, bz - az).length()
		if seg < 1.0:
			continue
		var ux := (bx - ax) / seg
		var uz := (bz - az) / seg
		var s := carry
		while s < seg:
			var x := ax + ux * s
			var z := az + uz * s
			var zone = null
			for q in _zones:
				if x <= float(q.from) and x > float(q.to):
					zone = q
					break
			var every: float = float(zone.every) if zone != null else 80.0
			if zone != null and rng.next() < dens:
				side = -side
				var off := 22.0 + rng.next() * 34.0
				var px := x - uz * off * side
				var pz := z + ux * off * side
				var kinds: Array = zone.kinds
				var night: Array = zone.night
				var k := int(rng.next() * kinds.size())
				var kn := int(rng.next() * night.size())
				if spot_ok(px, pz):
					out.append({"id": "spr%d" % out.size(), "x": px, "z": pz, "r": 6.0, "day": kinds[k], "night": night[kn],
						"alive": [], "spawned": false, "cleared_at": -1e9, "respawn": 150.0 + rng.next() * 60.0})
			s += every
			carry = s - seg
	return out


## The lake shore ring after the eclipse crossing (seeded, web buildShore).
func build_shore() -> Array:
	var out: Array = []
	var rng := Rng.new(41)
	var S := _shore_row
	var n := int(S.get("n", 0))
	var kinds: Array = S.get("kinds", [])
	for i in n:
		var a := (float(i) / n) * TAU + rng.next() * 0.4
		var r := float(S.r) * (0.95 + rng.next() * 0.15)
		var x := float(S.x) + cos(a) * r
		var z := float(S.z) + sin(a) * r
		if not spot_ok(x, z):
			continue
		var kind = kinds[int(rng.next() * kinds.size())]
		out.append({"id": "shore%d" % i, "x": x, "z": z, "r": 7.0, "day": kind, "night": "wisp", "alive": [], "spawned": false,
			"cleared_at": -1e9, "respawn": 200.0})
	return out


## Whoever sleeps at a fire beside the road does not wake up among wolves.
func _off_fires(s: Dictionary) -> bool:
	return not _fires.any(func(f: Vector2): return f.distance_to(Vector2(float(s.x), float(s.z))) < FIRE_CALM)


func _spot_kind(s: Dictionary) -> String:
	return s.night if C._env_light() < 0.35 else s.day


func _spawn_spot(s: Dictionary) -> void:
	var type := _spot_kind(s)
	var n := 2 if type == "wolf" else (2 if type == "paper" and randf() < 0.5 else 1)
	var made = spawn_group(s, [[type, n]])
	if made != null:
		s.spawned = true
		s["set"] = false


# ---- air ambush ----------------------------------------------------------------------------------------------------------

func _r() -> float:
	return 0.01 if _forced else randf()


func _try_ambush(P, force := "") -> void:
	if ambush != null or C.time < _next_ambush_t or not P.on_broom or C.skim:
		return
	var pp: Vector3 = P.pos
	if pp.x > 1000.0 or pp.x < -1600.0:
		return
	var alt: float = pp.y - C.ground_at(pp.x, pp.z, pp.y + 1.0)
	if alt > 34.0 or alt < 1.5 or float(P.speed) < 5.0 or float(P.hp) < 45.0:
		return
	_ambush_roll_t -= 1.0
	if _ambush_roll_t > 0.0:
		return
	_ambush_roll_t = 4.0
	if _r() > 0.09:
		return
	var raiders: bool = (force == "raiders") if force != "" else (pp.x < 500.0 and _r() < 0.4)
	var type := "raider" if raiders else "moth"
	var n := (2 if pp.x < -900.0 else 1) if raiders else 3 + int(_r() * 2.0)
	var a: float = float(P.yaw) + (_r() - 0.5) * 1.0
	var x := pp.x + sin(a) * 60.0
	var z := pp.z + cos(a) * 60.0
	if in_no_foes(x, z, 40.0):
		return
	if CombatSpawner.MAX_ACTIVE - C.enemies.size() < n or not C.TYPES.has(type):
		return
	var g := {"id": "ambush", "engaged": false, "raiders": raiders, "x": x, "z": z, "r": 6.0, "alive": [], "t": 0.0, "far_t": 0.0, "retreating": false, "rt": 0.0}
	for k in n:
		var v := _air(type, Vector3(x, pp.y + 3.0, z))
		var e: Foe = C.spawn(type, v, {"roadside": true, "snap": false, "yaw": a + PI})
		if e == null:
			continue
		e.encounter = g
		e.data["ambush"] = true
		e.mercy_floor = 25.0
		e.data["dy"] = maxf(0.0, v.y - C.ground_at(v.x, v.z, v.y + 0.6) - e.hover)
		g.alive.append(e)
		C.fx.burst("summon", e.center(), {"color": Color("#8a2a2a") if raiders else Color("#ff8a6a"), "scale": 0.7})
	if g.alive.is_empty():
		return
	ambush = g


## Free air within 4 m of `c`, up to 3 m higher: no ambusher starts inside a crown's trunk or a tower.
func _air(type: String, c: Vector3) -> Vector3:
	var def: Dictionary = C.TYPES.get(type, {})
	var W = G.sys("world")
	var v := c
	for k in 6:
		v = c + Vector3((_r() - 0.5) * 8.0, _r() * 3.0, (_r() - 0.5) * 8.0)
		if W == null or not W.has_method("fit") or W.fit(v, float(def.get("radius", 0.5)) + ELBOW, float(def.get("height", 1.2))):
			break
	return v


func _update_ambush(dt: float, P, calm_now: bool) -> void:
	var g = ambush
	if g == null:
		return
	var alive: Array = g.alive
	for i in range(alive.size() - 1, -1, -1):
		if alive[i].dead:
			alive.remove_at(i)
	g.t += dt
	if alive.is_empty():
		ambush = null
		_next_ambush_t = C.time + 110.0 + randf() * 60.0
		return
	var pp: Vector3 = P.pos
	var near := false
	for e in alive:
		if e.aggro and not g.engaged and not g.retreating:
			g.engaged = true
			C.toast(G.t("combat.ambush.raiders" if g.raiders else "combat.ambush.bats"), {"dur": 3})
			G.emit("combat:ambush", {"kind": "raiders" if g.raiders else "bats", "count": alive.size()})
		if (e.pos as Vector3).distance_to(pp) < 85.0:
			near = true
	g.far_t = 0.0 if near else g.far_t + dt
	var outran: bool = g.far_t > 4.0
	if not g.retreating and (calm_now or float(P.hp) <= 28.0 or g.t > 70.0 or outran or P.dead or in_no_foes(pp.x, pp.z)):
		g.retreating = true
		g.rt = 0.0
		if g.engaged and not calm_now and not P.dead:
			C.toast(G.t("combat.ambush.outran" if outran else "combat.ambush.retreat"), {"dur": 2.5})
		for e in alive:
			e.aggro = false
			e.stop_attack()
			e.data["leaving"] = true
	if g.retreating:
		g.rt += dt
		for e in alive:
			# up and away
			e.data["dy"] = float(e.data.get("dy", 0.0)) + dt * 6.0
			var v := Vector3(e.pos.x - pp.x, 0.0, e.pos.z - pp.z).normalized()
			e.move = Vector3(v.x * 12.0, 0.0, v.z * 12.0)
		if g.rt > 2.5 or outran:
			for e in alive:
				if g.engaged:
					C.fx.burst("summon", e.center(), {"color": Color("#d0c0ff"), "scale": 0.6})
				C.despawn(e)
			alive.clear()
			ambush = null
			_next_ambush_t = C.time + 110.0 + randf() * 60.0


# ---- the pickpocket ------------------------------------------------------------------------------------------------------

func _try_thief(P) -> void:
	if thief != null or C.time < _next_thief_t or P.on_broom or C.in_combat:
		return
	var pp: Vector3 = P.pos
	if pp.x > 600.0 or pp.x < -1100.0 or float(P.speed) < 0.8:
		return
	if _inv("stardust") < 15.0 and not (_inv("dango") > 0.0):
		return
	_thief_roll_t -= 1.0
	if _thief_roll_t > 0.0:
		return
	_thief_roll_t = 6.0
	if _r() > 0.15:
		return
	var back: float = float(P.yaw) + PI + (_r() - 0.5) * 0.8
	var x := pp.x + sin(back) * 26.0
	var z := pp.z + cos(back) * 26.0
	if not C.TYPES.has("thief") or not stands("thief", x, z):
		return
	var e: Foe = C.spawn("thief", Vector3(x, C.land_at(x, z), z), {"yaw": back + PI})
	if e == null:
		return
	thief = e
	_next_thief_t = C.time + 420.0 + _r() * 200.0
	C.toast(G.t("combat.thief.appear"), {"dur": 2.5})


## Tests: an ambush / a thief right now (every roll passes, as the web's forceAmbush / forceThief); the gates on her
## (broom, height, speed, hp, region; on foot, purse) still apply.
func force_ambush(kind := "bats"):
	_next_ambush_t = 0.0
	_ambush_roll_t = 0.0
	_forced = true
	if C.player != null:
		_try_ambush(C.player, kind)
	_forced = false
	return ambush


func force_thief() -> Foe:
	_next_thief_t = 0.0
	_thief_roll_t = 0.0
	_forced = true
	if C.player != null:
		_try_thief(C.player)
	_forced = false
	return thief


# ---- first meetings, named elites ------------------------------------------------------------------------------------------

func _on_aggro(ev) -> void:
	var e = ev.get("enemy") if ev is Dictionary else null
	if e == null or state.seen.get(e.type, false):
		return
	state.seen[e.type] = true
	if e.type == "wolf":
		C.toast(G.t("combat.hint.pack"), {"dur": 4.5})
	elif e.type == "golem":
		C.toast(G.t("combat.hint.armor"), {"dur": 4})
	elif e.ward != null:
		var co: Array = C.counter_of(str(e.ward.el))
		C.toast(G.t("combat.ward.hint", {"el": G.t("core.element." + str(e.ward.el)),
			"counter": G.t("core.element." + (str(co[0]) if co.size() > 0 else "fire"))}), {"dur": 4.5})
	G.emit("combat:firstMeet", {"type": e.type})


func _on_ambush_hint(_ev) -> void:
	if state.seen.get("ambushHint", false):
		return
	state.seen["ambushHint"] = true
	C.after(3.2, func():
		var inp = G.sys("input")
		var key: String = str(inp.key_label("lock")) if inp != null and inp.has_method("key_label") else ""
		C.toast(G.t("combat.hint.broom", {"key": key}), {"dur": 4.5}))


func _on_enemy_killed(ev) -> void:
	var e = ev.get("enemy") if ev is Dictionary else null
	if e == null:
		return
	if e.camp is Dictionary and C.mine(e.hit_by):
		e.camp["engaged"] = true      # beaten before it saw her: her win all the same
	if e.named != null and str(e.named) != "":
		var id := str(e.named)
		state.elites[id] = now()
		C.toast(G.t("combat.eliteDown", {"name": G.t("combat.elite." + id)}), {"dur": 3.5})
		C.spawn_pickup("dango", e.pos, 1)
		C.spawn_pickup("stardust", e.pos, 30)
		G.emit("combat:elite", {"id": id})
	if e == thief:
		thief = null


func on_killed(e) -> void:
	if e == thief:
		thief = null


# ---- update ------------------------------------------------------------------------------------------------------------

func _prune(g: Dictionary) -> void:
	var a: Array = g.alive
	for i in range(a.size() - 1, -1, -1):
		if a[i].dead:
			a.remove_at(i)


func update(dt: float) -> void:
	var P = C.player
	if P == null:
		return
	var calm_now := calm()
	C.calm = calm_now
	_update_ambush(dt, P, calm_now)
	if thief != null and (thief.dead or not C.enemies.has(thief)):
		thief = null
	_make_ready()
	_acc -= dt
	if _acc > 0.0:
		return
	_acc = 0.5
	_coming.clear()
	var live: bool = armed() and not calm_now and not P.dead
	var pp: Vector3 = P.pos
	var pr := SPAWN_R_AIR if P.on_broom else SPAWN_R
	var tnow := now()
	var out := 0
	# camps
	for c: Dictionary in camps:
		_prune(c)
		var d := Vector2(pp.x - float(c.x), pp.z - float(c.z)).length()
		if c.spawned and c.alive.is_empty() and not C.goals.owes(c.id):
			c.spawned = false
			state.cleared[c.id] = tnow
			if c.engaged and not c.get("told", false):
				G.emit("combat:campCleared", {"id": c.id})
		if c.spawned:
			for e in c.alive:
				if e.aggro:
					c.engaged = true
		var cl := float(state.cleared.get(c.id, 0.0))
		var ready: bool = (not (cl > 0.0) or tnow - cl > float(c.respawn) or cl > tnow) and not C.goals.resting(c.id)
		if not (live and ready and C.camps_enabled):
			c["held"] = d < pr
		if d >= READY_R:
			c["set"] = false
		if not c.spawned and live and d < READY_R and ready and C.camps_enabled and _solid_in(float(c.x), float(c.z)):
			if _due(c, d, pr):
				spawn_camp(c)
		elif c.spawned and d > DESPAWN_R:
			despawn_group(c)
		if c.spawned:
			out += 1
	# named elites
	for el: Dictionary in elites:
		_prune(el)
		if el.spawned and el.alive.is_empty():
			el.spawned = false
		var d := Vector2(pp.x - float(el.x), pp.z - float(el.z)).length()
		var beaten := float(state.elites.get(el.id, 0.0)) > 0.0
		if not el.spawned and not beaten and live and d < READY_R and C.camps_enabled and _solid_in(float(el.x), float(el.z)):
			if _due(el, d, pr + 20.0):
				spawn_elite(el)
		elif el.spawned and d > DESPAWN_R + 30.0:
			despawn_group(el)
		if el.spawned:
			out += 1
	# sprinkle + shore
	if sprinkles == null:
		sprinkles = build_sprinkles().filter(_off_fires)
		shore = build_shore()
	var small := 0
	for sp: Dictionary in sprinkles:
		small += sp.alive.size()
	var shore_open := _flag("journey_eclipse_peak")
	for li in 2:
		if li == 1 and not shore_open:
			continue
		var list: Array = sprinkles if li == 0 else shore
		for sp: Dictionary in list:
			_prune(sp)
			if sp.spawned and sp.alive.is_empty():
				sp.spawned = false
				sp.cleared_at = C.time
			var d := Vector2(pp.x - float(sp.x), pp.z - float(sp.z)).length()
			var again: bool = C.time - float(sp.cleared_at) > float(sp.respawn)
			if not again:
				sp["held"] = d < pr
			if not sp.spawned and live and d < READY_R and small < 8 and again and C.camps_enabled \
					and C.enemies.size() < CombatSpawner.MAX_ACTIVE - 6 and _solid_in(float(sp.x), float(sp.z)):
				if _due(sp, d, pr - 5.0):
					_spawn_spot(sp)
					small += sp.alive.size()
			elif sp.spawned and d > DESPAWN_R:
				despawn_group(sp)
			if sp.spawned:
				out += 1
	if live:
		_try_ambush(P)
		_try_thief(P)
	active = out > 0 or ambush != null or thief != null


func clear() -> void:
	for c in camps:
		despawn_group(c)
	for el in elites:
		despawn_group(el)
	for li in 2:
		var list = sprinkles if li == 0 else shore
		if list == null:
			continue
		for sp in list:
			despawn_group(sp)
			sp.cleared_at = -1e9
	if ambush != null:
		for e in ambush.alive:
			if not e.dead:
				C.despawn(e)
		ambush.alive.clear()
		ambush = null
	if thief != null:
		if not thief.dead:
			C.despawn(thief)
		thief = null
	active = false
	_coming.clear()


func stats() -> Dictionary:
	var cs: Array = []
	for c in camps:
		if c.spawned:
			cs.append(c.id)
	var es: Array = []
	for el in elites:
		if el.spawned:
			es.append(el.id)
	var sn := 0
	if sprinkles != null:
		for sp in sprinkles:
			if sp.spawned:
				sn += 1
	return {"camps": cs, "elites": es, "sprinkle": sn, "sprinkle_spots": sprinkles.size() if sprinkles != null else 0,
		"ambush": ambush.alive.size() if ambush != null else 0, "thief": thief != null, "armed": armed(), "calm": C.calm}


# ---- save ----------------------------------------------------------------------------------------------------------------

## Persistent fields (web G.state.combat): {cleared, elites, seen, trials: {best, clears}}; combat adds defeated / kills.
func save_state() -> Dictionary:
	return state.duplicate(true)


func load_state(d: Dictionary) -> void:
	state = _fresh_state()
	for k in ["cleared", "elites", "seen", "goals"]:
		var v = d.get(k)
		if v is Dictionary:
			state[k] = v.duplicate(true)
	for k in state.seen:                        # counts come back from JSON with a point
		if state.seen[k] is float:
			state.seen[k] = int(state.seen[k])
	for g in state.goals.values():
		if g is Dictionary:
			g["n"] = int(g.get("n", 0))
	var tr = d.get("trials")
	if tr is Dictionary:
		state.trials = {"best": float(tr.get("best", 0.0)), "clears": int(tr.get("clears", 0))}


## The clearing trial's record (trials.gd keeps it here, in the saved state).
func trial_record() -> Dictionary:
	if not (state.get("trials") is Dictionary):
		state["trials"] = {"best": 0.0, "clears": 0}
	return state.trials


# ---- the web's mulberry32 (core/util.js), unsigned 32-bit values in 64-bit ints ------------------------------------------

class Rng:
	var a := 0

	func _init(s: int) -> void:
		a = s & 0xFFFFFFFF

	static func imul(x: int, y: int) -> int:
		x &= 0xFFFFFFFF
		y &= 0xFFFFFFFF
		return ((x & 0xFFFF) * y + ((((x >> 16) * y) & 0xFFFF) << 16)) & 0xFFFFFFFF

	func next() -> float:
		a = (a + 0x6D2B79F5) & 0xFFFFFFFF
		var t := a
		t = imul(t ^ (t >> 15), t | 1)
		t = (t ^ ((t + imul(t ^ (t >> 7), t | 61)) & 0xFFFFFFFF)) & 0xFFFFFFFF
		return float((t ^ (t >> 14)) & 0xFFFFFFFF) / 4294967296.0
