extends Node
## life — the world's ambient life (web src/world/life.js, docs/api/life.md). Purely visual: no colliders, no physics
## bodies, no save state, no gameplay events, no player-visible text.
##
## Modules (each its own file in systems/life/, loaded when present, updated in this order):
##   small    small life: birds, insects, frogs, fish, jellies in groups round her (web life/meshes.js + kinds.js)
##   herds    deer, stags, foxes, rabbits, sheep at fixed countryside sites (web life/herds.js, rabbit.js)
##   city     City of Magic flyers on brooms, townsfolk, residents (web life/city-flyers*.js, city-crowds.js,
##            builders/mage-folk.js)
##   ambient  City of Magic chimney smoke, lanterns, pigeons, cats, glints, book carts, warm windows, the mist skirt
##            (web life/city-ambient.js, world/city-mist.js)
##   folk     hometown folk (client-only: the web has none; the city's town bodies in the hometown streets)
## A module is a RefCounted script with setup(life) (may await), update(dt), clear(), stats() -> Dictionary.
##
## API (G.sys("life")):
##   enabled, root (Node3D), tier (1 high / 0.65 med / 0.3 low / 1.3 ultra: quality row "life"), modules {name: obj}
##   set_enabled(on)                 show / hide everything (clears the groups when off)
##   scare(pos, r = 10, k = 1)       make everything near pos flee as from a blast
##   threats                         live threats [{x, y, z, r, k, t}] (0.5 s each), read by the modules
##   player_info                     {x, y, z, yaw, fast, speed, broom, valid}: her this frame (a threat that moves)
##   spawn(id, x, z, force)          tests: a small-life group (forwarded to the small module)
##   clear(), stats()                stats() = {ms, threats, <module>: module.stats()}
## Params: --nolife (no life at all), --nocity (no City of Magic life), --life-shots=a,b,… (systems/life/shots.gd).

const MODULES := ["small", "herds", "city", "ambient", "folk"]
const THREAT_LIFE := 0.5

var enabled := false
var root: Node3D
var tier := 1.0
var modules: Dictionary = {}
var threats: Array = []
var player_info := {"x": 0.0, "y": 0.0, "z": 0.0, "yaw": 0.0, "fast": false, "speed": 0.0, "broom": false, "valid": false}
var ms := 0.0

var _pool: Array = []      # spare threat dictionaries (no allocation per scare after warm-up)


func setup() -> void:
	tier = float(G.quality.get("life", {"low": 0.3, "med": 0.65, "high": 1.0, "ultra": 1.3}.get(G.quality.get("name", "high"), 1.0)))
	if G.params.has("nolife"):
		return
	root = Node3D.new()
	root.name = "life"
	(G.world_root if G.world_root else self).add_child(root)
	for m in MODULES:
		if m == "city" and G.params.has("nocity"):
			continue
		var path := "res://systems/life/%s.gd" % m
		if not ResourceLoader.exists(path):
			continue
		var mod = load(path).new()
		modules[m] = mod
		if mod.has_method("setup"):
			await mod.setup(self)
	G.on("element:applied", func(e): _blast(e, 6.0, 2.5, 1.0))
	G.on("element:reaction", func(e): _blast(e, 14.0, 0.0, 1.2))
	G.on("spell:cast", func(e): _blast(e, 7.0, 0.0, 0.7))
	G.on("physics:impact", func(e): _blast(e, 9.0, 0.0, 1.0, 4.0))
	G.on("spell:meteor", func(e): _blast(e, 40.0, 0.0, 1.5))
	G.on("enemy:killed", func(e): _blast(e, 10.0, 0.0, 1.0))
	G.on("prop:broken", func(e): _blast(e, 8.0, 0.0, 1.0))
	G.on("player:land", func(e): _on_land(e))
	enabled = true
	if G.params.has("life-shots"):
		var shots = load("res://systems/life/shots.gd").new()
		add_child(shots)
		shots.run(self)


## web life.js listeners: radius r0 + rk · e.radius, only when e.speed > min_speed (impacts).
func _blast(e, r0: float, rk: float, k: float, min_speed := -1.0) -> void:
	if not (e is Dictionary) or not (e.get("pos") is Vector3):
		return
	if min_speed >= 0.0 and float(e.get("speed", 0.0)) <= min_speed:
		return
	add_threat(e.pos, r0 + rk * float(e.get("radius", 2.0)), k)


func _on_land(e) -> void:
	if not (e is Dictionary) or float(e.get("speed", 0.0)) <= 8.0 or not player_info.valid:
		return
	add_threat(Vector3(player_info.x, player_info.y, player_info.z), 10.0, 1.0)


## A blast at pos: everything within r flees (k: strength). Lives 0.5 s.
func add_threat(pos: Vector3, r: float, k := 1.0) -> void:
	var t: Dictionary = _pool.pop_back() if _pool.size() > 0 else {}
	t["x"] = pos.x
	t["y"] = pos.y
	t["z"] = pos.z
	t["r"] = r
	t["k"] = k
	t["t"] = THREAT_LIFE
	threats.append(t)


func scare(pos: Vector3, r := 10.0, k := 1.0) -> void:
	add_threat(pos, r, k)


## The strongest threat reaching (x, y, z): {} when none. pad widens every radius (m).
func threat_at(x: float, y: float, z: float, pad := 0.0) -> Dictionary:
	var best: Dictionary = {}
	var bk := 0.0
	for t in threats:
		var dx: float = x - t.x
		var dy: float = y - t.y
		var dz: float = z - t.z
		var rr: float = t.r + pad
		if dx * dx + dy * dy + dz * dz < rr * rr and t.k > bk:
			bk = t.k
			best = t
	return best


func set_enabled(on: bool) -> void:
	enabled = on and root != null
	if root:
		root.visible = enabled
	if not on:
		clear()


## A nearby, reachable nature observation at the current altitude.
func field_site(pos: Vector3):
	var m = modules.get("small")
	return m.refuges.lookup(pos,true) if m and enabled else null


func spawn(id: String, x: float, z: float, force := false):
	var s = modules.get("small")
	return s.spawn(id, x, z, force) if s and s.has_method("spawn") else null


func clear() -> void:
	for m in modules.values():
		if m.has_method("clear"):
			m.clear()


func stats() -> Dictionary:
	var out := {"ms": snappedf(ms, 0.001), "threats": threats.size(), "tier": tier, "enabled": enabled}
	for k in modules:
		if modules[k].has_method("stats"):
			out[k] = modules[k].stats()
	return out


func _process(dt: float) -> void:
	if not enabled or dt <= 0.0 or G.mode == "menu":
		return
	var t0 := Time.get_ticks_usec()
	for i in range(threats.size() - 1, -1, -1):
		threats[i].t -= dt
		if threats[i].t <= 0.0:
			_pool.append(threats[i])
			threats.remove_at(i)
	_read_player()
	for m in modules.values():
		m.update(dt)
	ms = lerpf(ms, float(Time.get_ticks_usec() - t0) / 1000.0, 0.05)


func _read_player() -> void:
	var P = G.sys("player")
	if P != null and P.get("body") != null:
		var p: Vector3 = P.pos
		player_info.x = p.x
		player_info.y = p.y
		player_info.z = p.z
		player_info.yaw = float(P.yaw)
		player_info.speed = float(P.speed)
		player_info.broom = bool(P.on_broom)
		player_info.fast = P.on_broom or P.gliding or P.sprinting or float(P.speed) > 6.0
		player_info.valid = true
		return
	var cam := get_viewport().get_camera_3d() if get_viewport() else null
	player_info.valid = cam != null
	if cam:
		var c := cam.global_position
		player_info.x = c.x
		player_info.y = c.y
		player_info.z = c.z
		player_info.fast = false
		player_info.broom = false
		player_info.speed = 0.0
