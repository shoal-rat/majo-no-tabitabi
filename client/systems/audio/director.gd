extends RefCounted
## Automatic music + ambience director (port of the web src/audio/director.js).
## Music: every 0.25 s a mood is picked from context; a new mood has to stay wanted for a while (short for fights,
## longer for exploring) before it crossfades in, so flickers at borders never restart a track.
##   fights   Fran's spar → duel (the recollection bout → final); a named foe (elite, page guardian) close by → boss;
##            any other fight → battle. Intensity (0..1) fades in the track's hot layer.
##   places   client weather, water, terrain and settlement footprints (see score.gd).
## Ambience: base beds by land and time of day (meadow / dusk woods / night / mountain / town) + local layers (wind with
## altitude, broom rush with speed, river, lake & sea, rain, fire), each a loop whose level glides to its target.
##
## Inputs are read from other systems when they exist (all optional; docs/systems/audio.md lists them).

const Score := preload("res://systems/audio/score.gd")
const URGENT: Array[String] = ["battle", "boss", "duel", "final", "ending", "title", "eclipse"]
const Rooms := preload("res://systems/world/hearths.gd")
const FIGHT: Array[String] = ["battle", "boss", "duel", "final"]

var score := Score.new()
var A: Node   # the audio system
var final_re := RegEx.create_from_string("(?i)oboroyo|mumy|mumei|final|tsukuyomi")
var acc := 0.0
var want = null
var pending = null
var pending_since := 0.0
var last_switch := -99.0
var current = null
var has_current := false
var kicked := false
var last_threat := -99.0
var boss_id = null
var boss_phase := 0
var duel_id = null
var flight_on := false
var flight_t := 0.0
var hot_until := -99.0
var named := false
var page_near := false
var beds := {}      # bed name -> AudioLoop
var levels := {}    # bed name -> target level
var env := {}
var _ring8: Array = []
var hush := 0.0
var music_target := 1.0
var music_gain := 1.0
var brush_acc := 0.0
var brush_gap := 0.0
var previous := Vector3.INF


func _init(audio: Node) -> void:
	A = audio
	for i in 8:
		_ring8.append(Vector2(cos(i * PI / 4.0), sin(i * PI / 4.0)))
	G.on("boss:start", _on_boss_start)
	G.on("boss:defeated", _on_boss_defeated)
	G.on("boss:phase", _on_boss_phase)
	G.on("duel:start", _on_duel_start)
	G.on("duel:end", _on_duel_end)
	G.on("spar:end", _on_spar_end)
	G.on("player:damaged", _on_player_damaged)
	G.on("enemy:hit", _on_enemy_hit)
	G.on("enemy:spawned", _on_enemy_spawned)
	G.on("greatlantern:lit", _on_lantern)
	G.on("spell:learned", _on_learned)
	G.on("quest:completed", _on_quest)


# event handlers are methods, not lambdas: a lambda would hold this RefCounted alive from G's listener table
func _on_boss_phase(p) -> void:
	boss_phase = int(A._pget(p, "phase", 0))


func _on_enemy_hit(_p) -> void:
	_threat()


func _on_lantern(_p) -> void:
	A.sfx("stinger_lantern")


func _on_learned(_p) -> void:
	A.sfx("learn")


func _on_quest(_p) -> void:
	A.sfx("stinger_quest")


func _on_boss_start(p) -> void:
	boss_id = str(A._pget(p, "id", "boss"))
	_threat()
	kick()


func _on_boss_defeated(_p) -> void:
	boss_id = null
	boss_phase = 0
	last_threat = -99.0
	A.sfx("stinger_victory")
	kick()


func _on_duel_start(p) -> void:
	duel_id = str(A._pget(p, "id", "duel"))
	_threat()
	kick()


func _on_spar_end(_p) -> void:
	last_threat = -99.0
	hot_until = -99.0
	kick()


func _on_duel_end(p) -> void:
	duel_id = null
	last_threat = -99.0
	if A._pget(p, "won", false):
		A.sfx("stinger_quest")
	kick()


func _on_player_damaged(p) -> void:
	var from = A._pget(p, "from")
	if from is Object or from is Dictionary:
		_threat()


func _on_enemy_spawned(p) -> void:
	var foe = A._pget(p, "enemy")
	# Streaming a peaceful roadside camp into range must not start a fight.
	if not A._pget(foe, "aggro", false) or A._pget(foe, "dormant", false):
		return
	var e = A.vec(A._pget(foe, "pos"))
	var P = _player_pos()
	if e != null and P != null and Vector2(e.x - P.x, e.z - P.z).length() < 35.0:
		_threat()


func _now() -> float:
	return A._now()


func _threat() -> void:
	last_threat = _now()


func kick() -> void:
	acc = 1.0
	kicked = true


## A manual music() call is now the playing choice: no second set_music with the director's fade.
func adopt(mood) -> void:
	current = mood
	has_current = true
	pending = null
	kicked = false
	last_switch = _now()


func reset() -> void:
	last_threat = -99.0
	boss_id = null
	boss_phase = 0
	duel_id = null
	flight_on = false
	flight_t = 0.0
	hot_until = -99.0
	A.intensity = 0.0
	music_target = 1.0
	music_gain = 1.0
	previous = Vector3.INF
	kick()


func update(dt: float) -> void:
	acc += dt
	if acc >= 0.25:
		var elapsed := minf(acc, 0.4)
		acc = 0.0
		_sample_env()
		_update_music(elapsed)
		_update_ambience()
	music_gain = move_toward(music_gain, music_target, dt * 0.85)
	_brush(dt)


# The listener travels with the broom. Sweep between samples, so a fast pass can't
# skip a small crown. Place the sound relative to the camera for a close stereo pass.
func _brush(dt: float) -> void:
	brush_acc += dt
	brush_gap -= dt
	if brush_acc < 0.095:
		return
	brush_acc = 0.0
	if G.mode != "play" or not env.get("on_broom", false) or float(env.get("alt", 99.0)) > 35.0 or hush > 0.3:
		previous = Vector3.INF
		return
	var f := _focus() + Vector3.UP
	var start := previous
	previous = f
	if not start.is_finite() or brush_gap > 0.0:
		return
	var length := f.distance_to(start)
	var craft = G.sys("craft")
	if length < 0.55 or length > 10.0 or not craft or not craft.has_method("trees_near"):
		return
	var trees: Array = craft.trees_near(start.lerp(f, 0.5), 6.0 + length * 0.5)
	var offset := crown_pass(start, f, trees)
	if not offset.is_finite():
		return
	var cam: Camera3D = A._cam()
	var point := cam.global_position if cam else f
	var rush := smoothstep(0.55, 3.2, length)
	A.sfx("canopy", {"pos": point + offset, "pitch": 0.88 + rush * 0.37,
		"vol": (0.65 + rush * 0.65) * (1.0 - smoothstep(1.0, 6.0, offset.length()))})
	brush_gap = 0.34 - 0.14 * rush


static func crown_pass(start: Vector3, end: Vector3, trees: Array) -> Vector3:
	var best := Vector3.INF
	for tree in trees:
		var h := float(tree.height)
		var crown: Vector3 = tree.pos + Vector3.UP * h * 0.72
		var nearest := Geometry3D.get_closest_point_to_segment(crown, start, end)
		crown.y = clampf(nearest.y, tree.pos.y + h * 0.42, tree.pos.y + h)
		var offset := crown - nearest
		if absf(offset.y) <= 0.9 and offset.length() <= clampf(h * 0.36 + 0.95, 1.8, 5.3) \
				and offset.length_squared() < best.length_squared():
			best = offset
	return best


# ------------------------------------------------------------------ inputs (other systems, all optional)
func _player():
	return G.sys("player")


func _player_pos():
	var P = _player()
	return A.vec(A._pget(P, "pos", A._pget(P, "global_position")))


## Where the ears are: the heroine, else the camera, else the origin (the title has neither).
func _focus() -> Vector3:
	var p = _player_pos()
	if p != null:
		return p
	var cam: Camera3D = A._cam()
	return cam.global_position if cam != null else Vector3.ZERO


func _veil() -> float:
	var sky = G.sys("sky")
	var v = A._pget(sky, "night")
	if v == null:
		v = A._pget(A._pget(sky, "weather"), "night", A._pget(G.sys("world"), "veil", 0.0))
	return clampf(float(v), 0.0, 1.0)


func eclipse_age() -> float:
	var age = A._pget(A._pget(G.sys("weather"), "state"), "eclipse_age")
	if age != null:
		return float(age)
	var flags = A._pget(A._pget(G.sys("save"), "state"), "flags")
	if A._pget(flags, "journey_eclipse_running", false):
		return float(A._pget(flags, "journey_eclipse_age", 0.0))
	return -1.0


func _region(f: Vector3) -> String:
	var W = G.sys("world")
	var r = A._pget(W, "region")
	if r == null and W != null and W.has_method("region_at"):
		r = W.region_at(f.x, f.z)
	if r != null and str(r) != "":
		return str(r)
	return score.region(Vector2(f.x, f.z), A._pget(W, "districts"))


# ------------------------------------------------------------------ music
func _choose_mood():
	if A.override_set:
		return A.override_mood
	var m: String = G.mode
	if m == "ending":
		return "ending"
	if m == "title" or m == "boot":
		return "title"
	if eclipse_age() >= 0.0:
		return "eclipse"
	if m == "menu" and has_current and current != "eclipse":
		return current
	var spar = A._pget(G.sys("story"), "spar")
	if spar != null and A._pget(spar, "active", false):
		return "final" if A._pget(spar, "memory", false) else "duel"
	if boss_id != null:
		return "final" if final_re.search(boss_id) else "boss"
	if duel_id != null:
		return "final" if final_re.search(duel_id) else "duel"
	if _in_combat() or _now() - last_threat < 7.0:
		return "boss" if named else "battle"
	return Score.travel(env, current, flight_on, page_near)


func _in_combat() -> bool:
	var C = G.sys("combat")
	return bool(A._pget(C, "in_combat", A._pget(C, "inCombat", false)))


## Foes on her (within 45 m and awake): count, a named one among them, any rallied / in a second phase.
func _read_fight() -> Dictionary:
	var P = _player_pos()
	var list = A._pget(G.sys("combat"), "enemies")
	var n := 0
	var nm := false
	var hot := false
	if P != null and list is Array:
		for e in list:
			if e == null or A._pget(e, "dead", false) or A._pget(e, "dormant", false) or not A._pget(e, "aggro", false):
				continue
			var ep = A.vec(A._pget(e, "pos"))
			if ep == null or Vector2(ep.x - P.x, ep.z - P.z).length() > 45.0:
				continue
			n += 1
			if A._pget(e, "named", false) or A._pget(e, "elite", false) or A._pget(e, "boss", false):
				nm = true
			if A._pget(e, "rallied", false) or A._pget(e, "phase2", false):
				hot = true
	return {"n": n, "named": nm, "hot": hot}


## Beside a page trial that is not finished (its page not yet read): the quiet before its seal.
func _near_page() -> bool:
	var P = _player_pos()
	var pages = A._pget(G.sys("trials"), "pages")
	if pages == null:
		pages = A._pget(G.sys("wilds"), "pages")
	var sites = A._pget(pages, "sites")
	if P == null or not (sites is Array):
		return false
	var st = A._pget(A._pget(A._pget(G.sys("save"), "state"), "wilds"), "pages")
	for s in sites:
		var d = A._pget(s, "def")
		if d == null or (st != null and A._pget(st, str(A._pget(d, "id", ""))) == "read"):
			continue
		var dx: float = float(A._pget(d, "x", 0.0)) - P.x
		var dz: float = float(A._pget(d, "z", 0.0)) - P.z
		if Vector2(dx, dz).length() < float(A._pget(d, "arena", 30.0)) + 40.0:
			return true
	return false


func _update_intensity(mood) -> void:
	var raw := 0
	if mood == "duel" or mood == "final":
		var active = A._pget(A._pget(G.sys("combat"), "spar"), "stats")
		if active == null:
			active = A._pget(A._pget(G.sys("story"), "spar"), "stats")
		var ph := int(A._pget(active, "phase", 0))
		raw = 1 if ph >= (2 if mood == "final" else 1) else 0
	elif FIGHT.has(str(mood)):
		var f := _read_fight()
		var P = _player()
		var hp := float(A._pget(P, "hp", 1.0))
		var mx := float(A._pget(P, "max_hp", A._pget(P, "maxHp", 0.0)))
		var low := mx > 0.0 and hp / mx < 0.35
		raw = (1 if f["n"] >= 3 else 0) + (1 if f["hot"] else 0) + (1 if low else 0) + (1 if boss_phase >= 2 else 0)
	var t := _now()
	if raw >= 1:
		hot_until = t + 8.0   # once hot, stay hot a while
	A.intensity = 1.0 if FIGHT.has(str(mood)) and t < hot_until else 0.0


func _update_flight(dt: float) -> void:
	# Unmodified cruise is 15 m/s. Skimming at cruise counts, a hop on the spot doesn't.
	var fly: bool = env.on_broom and (env.alt > 14.0 or env.speed > 10.0)
	flight_t = maxf(0.0, flight_t) + dt if fly else minf(0.0, flight_t) - dt
	if flight_t >= 1.5:
		flight_on = true
	if flight_t < -3.0 or not env.on_broom:
		flight_on = false


func _update_music(dt: float) -> void:
	_update_flight(dt)
	var f = _read_fight() if _in_combat() or _now() - last_threat < 7.0 else null
	named = f != null and f["named"]
	page_near = f == null and _near_page()
	var w = _choose_mood()
	_update_intensity(current if has_current and FIGHT.has(str(current)) else w)
	want = w
	if has_current and w == current:
		pending = null
		kicked = false
		return
	var t := _now()
	if w != pending:
		pending = w
		pending_since = t
	var urgent: bool = URGENT.has(str(w)) or A.override_set or kicked or not has_current or current == null
	var hold := 0.3 if urgent else 1.5 if URGENT.has(str(current)) else 2.5
	if w == "eclipse" or current == "eclipse":
		hold = 0.0
	elif w == "flight":
		hold = 0.4
	if t - pending_since < hold:
		return
	# exploring ↔ exploring: keep a track at least 8 s so walking along a border does not ping-pong
	if not urgent and w != "flight" and current != "flight" and not URGENT.has(str(current)) and t - last_switch < 8.0:
		return
	kicked = false
	var fade := 1.2 if FIGHT.has(str(w)) else 2.5 if current == "title" else 3.0 if URGENT.has(str(current)) else 4.0
	if w == "eclipse" or current == "eclipse":
		fade = 1.3
	elif not FIGHT.has(str(w)) and (w == "flight" or current == "flight"):
		fade = 2.3
	current = w
	has_current = true
	last_switch = t
	pending = null
	A.set_music(w, fade)


# ------------------------------------------------------------------ ambience
func _bed(name: String, level: float) -> void:
	levels[name] = level
	var h = beds.get(name)
	if level > 0.01 and h == null:
		var def: Dictionary = A.amb_table.get(name, {})
		if def.is_empty():
			return
		var e := {"name": "amb:" + name, "ids": [def["id"]], "vol": float(def.get("vol", 1.0)), "bus": "amb"}
		if def.has("synth"):
			e["synth"] = def["synth"]
		var glide := 3.4 if name == "lake" or name == "river" else (2.1 if name == "broom" else 0.9)
		h = A.make_loop(e, {"vol": 0.0, "bus": "amb", "smooth": glide})
		h.is_bed = true
		h.idle_t = 0.0
		beds[name] = h
	if h == null:
		return
	h.set_vol(level)
	if level > 0.01:
		h.idle_t = 0.0


func _open_water(W, water, x: float, z: float) -> bool:
	if W.has_method("is_water"):
		return W.is_water(x, z)
	if water != null and water.has_method("level_at") and W.has_method("height_at"):
		return W.height_at(x, z) + 0.05 < water.level_at(x, z)
	return W.has_method("water_level_at") and is_finite(W.water_level_at(x, z))


func _sample_env() -> Dictionary:
	var W = G.sys("world")
	var E = G.sys("elements")
	var water = G.sys("water")
	var P = _player()
	var f := _focus()
	var x := f.x
	var z := f.z
	var sea := float(A._pget(W, "sea_level", A._pget(W, "SEA", 0.0)))
	if water and water.has_method("level_at"):
		sea = float(water.level_at(x, z))
	var weather = G.sys("weather")
	hush = weather.eclipse_hush(x, z) if weather and weather.has_method("eclipse_hush") else 0.0
	var ground := maxf(W.height_at(x, z), sea) if W != null and W.has_method("height_at") else 0.0
	var alt := maxf(0.0, f.y - ground)
	var v := _veil()
	var region := _region(f)
	var sky = G.sys("sky")
	var hour := float(sky.hour()) if sky and sky.has_method("hour") else -1.0
	var local = A._pget(G.sys("weather"), "state")
	var shower := float(A._pget(local, "rain_here", A._pget(A._pget(sky, "weather"), "rain", 0.0)))
	if A._pget(local, "sheltered", false):
		shower *= 0.18
	var seasons = A._pget(G.sys("look"), "seasons")
	var snow := float(seasons.snow_at(x, z)) if seasons and seasons.has_method("snow_at") else 0.0
	shower *= 1.0 - snow
	var wet := 0.0
	if W != null:
		for c: Vector2 in _ring8:
			if _open_water(W, water, x + c.x * 16.0, z + c.y * 16.0):
				wet += 1.4
			if _open_water(W, water, x + c.x * 38.0, z + c.y * 38.0):
				wet += 0.6
		if _open_water(W, water, x, z):
			wet += 2.0
		wet = clampf(wet / 12.0, 0.0, 1.0)
	var river := 0.0
	if W and W.has_method("river_dist"):
		river = 1.0 - smoothstep(6.0, 42.0, W.river_dist(x, z))
	elif water and water.has_method("flow_at"):
		river = clampf(water.flow_at(x, z).z, 0.0, 1.0)
	var mount := score.altitude(x, z, ground, region)
	if W and W.has_method("mountain_mask"):
		mount = maxf(mount, smoothstep(0.3, 0.6, W.mountain_mask(x, z)))
	var town := 0.0
	if Score.CITY.has(region) or region == "crown":
		town = 1.0 - 0.74 * v
	# Short-lived spell rain affects ambience only.
	var rain := shower
	if E != null and E.has_method("is_raining_at") and E.is_raining_at(x, z):
		rain = maxf(rain, 0.76 * (1.0 - snow))
	var fire := 0.0
	if E != null:
		if int(A._pget(E, "fire_count", 0)) > 0 and E.has_method("is_burning_at"):
			var c := 0
			for i in range(-2, 3):
				for j in range(-2, 3):
					if E.is_burning_at(x + i * 4.0, z + j * 4.0):
						c += 1
			fire += c / 6.0
		if E.has_method("nearest_burning") and E.nearest_burning(f, 14.0) != null:
			fire += 0.6
		fire = clampf(fire, 0.0, 1.0)
	var on_broom: bool = A._pget(P, "on_broom", A._pget(P, "onBroom", false))
	var vel = A._pget(P, "velocity", A._pget(P, "vel"))
	var pace := float(A._pget(P, "speed", 0.0))
	var speed := (vel as Vector3).length() if vel is Vector3 else pace
	var blooms = A._pget(G.sys("story"), "flowers")
	var bells = G.sys("windbells")
	var coast := 0
	if bells and bells.has_method("coast_at"):
		coast = bells.coast_at(f, 24.0 if current == "tide" else 0.0)
	var room := Rooms.room_at(f) if not on_broom and G.mode != "title" and G.mode != "boot" else -1
	env = {"x": roundi(x), "z": roundi(z), "alt": snappedf(alt, 0.1), "veil": snappedf(v, 0.01), "region": region,
		"coast": coast, "room": room,
		"water_gap": maxf(0.0, f.y - sea), "wet": snappedf(wet, 0.01), "river": snappedf(river, 0.01), "mount": snappedf(mount, 0.01),
		"town": snappedf(town, 0.01), "rain": rain, "fire": snappedf(fire, 0.01), "on_broom": on_broom,
		"speed": snappedf(maxf(speed, pace) if on_broom else speed, 0.1), "hour": hour,
		"pace": 0.0 if on_broom or G.mode != "play" else pace, "shower": shower, "snow": snow,
		"boost": bool(A._pget(P, "boosting", false)), "racing": bool(A._pget(G.sys("trials"), "rings_running", false)),
		"faded": float(A._pget(blooms, "fade", 0.0)) >= 0.5}
	return env


func _update_ambience() -> void:
	var e := env
	var low := 1.0 - smoothstep(12.0, 64.0, e["alt"])          # birds / crickets fade as she climbs
	var sun_w := 1.0 - smoothstep(0.08, 0.4, e["veil"])
	var night_w := smoothstep(0.55, 0.85, e["veil"])
	var dusk_w := maxf(0.0, 1.0 - sun_w - night_w)
	var keep: float = (1.0 - e["mount"] * 0.85) * (1.0 - e["town"] * 0.7) * low
	var quiet := 0.8 if G.mode == "title" or G.mode == "boot" else 1.0
	if e.on_broom:
		quiet *= 1.0 - float(e.wet) * 0.77
		# Nearby birds and insects belong to the ground. Keep the
		# individual canopy pass-bys audible as the broom gains speed.
		quiet *= 1.0 - 0.88 * smoothstep(2.0, 28.0, e.alt)
		quiet *= 1.0 - 0.32 * smoothstep(5.0, 18.0, e.speed)
	var fight := FIGHT.has(str(want))
	var space := 0.68 if fight else 1.0
	if e.get("room", -1) >= 0:
		quiet *= 0.19
		space *= 0.37
	if G.mode != "title" and G.mode != "boot":
		quiet *= 1.0 - 0.81 * smoothstep(0.13, 0.83, e.rain)
		quiet *= 0.29 if fight else 1.0
	var high := smoothstep(35.0, 105.0, e.alt) if e.on_broom else 0.0
	var other := (1.0 - high) * (1.0 - hush)
	var wash := 1.0 - smoothstep(1.4, 10.0, e.water_gap) if e.on_broom else low
	# A last sound of water carries over the lake at totality, even when hovering.
	wash = maxf(wash, 0.46 * hush * (1.0 - high))
	_bed("meadow", sun_w * keep * quiet * other)
	_bed("dusk", dusk_w * keep * quiet * other)
	_bed("night", night_w * keep * quiet * other)
	_bed("mountain", e.mount * (0.6 + 0.4 * low) * other * space)
	_bed("town", e.town * low * other * space)
	_bed("river", e.river * (1.0 - e.wet * 0.5) * wash)
	_bed("lake", sqrt(e.wet) * (1.0 - e.river * 0.75) * wash)
	_bed("rain", e.rain * other * space)
	var hearth := 0.22 if e.get("room", -1) in [0, 1] else 0.0
	_bed("fire", maxf(hearth, e.fire) * other)
	var breeze := smoothstep(8.0, 30.0, e.speed) * 0.35 if e.on_broom else 0.0
	_bed("wind", lerpf(maxf(breeze, hush * 0.17), 0.16, high))
	_bed("broom", (0.12 + smoothstep(4.0, 30.0, e.speed) * 0.88) * other if e.on_broom else 0.0)
	var protect: bool = A.override_set or (URGENT.has(str(want)) and want != "eclipse")
	music_target = 1.0 if protect else (1.0 - hush) * (1.0 - high)
	# drop silent beds after a while (frees the player)
	for k in beds.keys():
		var h = beds[k]
		if levels.get(k, 0.0) <= 0.01:
			h.idle_t += 0.25
			if h.idle_t > 12.0 and h.cur < 0.002:
				h.stop(0.2)
				beds.erase(k)


func state() -> Dictionary:
	var out: Array = []
	for k in levels:
		var h = beds.get(k)
		if levels[k] > 0.01 or (h != null and h.cur > 0.002):
			out.append({"name": k, "id": A.amb_table.get(k, {}).get("id", ""), "target": snappedf(levels[k], 0.001),
				"level": snappedf(h.cur, 0.001) if h != null else 0.0, "playing": h != null and h.playing})
	out.sort_custom(func(a, b): return a["target"] > b["target"])
	return {"want": want, "pending": pending, "current": current, "beds": out, "env": env, "flight": flight_on,
		"boss": boss_id, "duel": duel_id, "named": named, "page_near": page_near, "intensity": A.intensity}
