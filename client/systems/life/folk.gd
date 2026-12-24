extends RefCounted
## life module `folk` — hometown folk (client-only: the web 2.1.0 has none). Elaina's home town (anchors.json poi
## `hometown`, place `peacefulCountry`: her house in the middle, eight cottages round it, the home walk and the forest
## road) gets a small cast in the style of the City of Magic residents (web builders/mage-folk.js): strollers walking a
## stretch of lane and looking about at its ends, two talking pairs, a child running up and down the green, two old
## folk watching the sky. They are the city's two town bodies (townswoman, townsman) recoloured to country clothes,
## drawn through their own small pool (<= 6 draws). They wave at her when she passes (now and then), turn to her when
## she stands close, and stand well clear of the story scenes (keep-outs round the home, its door, the book and the
## town witch: anchors.json). Spots were checked against the baked colliders (>= 2 m from any wall at street level).
##   phase (wait | loading | live | off) · folk (Array of Townsperson) · load_now() · draws() · in_story(x, z, pad)
## Counts by tier: low 5, med 8, high / ultra 12 (listed by importance).

const Bodies := preload("res://systems/life/city_bodies.gd")
## the module's own dice: the global randf() stream stays the game's (seeded tests, combat, spar)
static var rng := RandomNumberGenerator.new()
const Flyers := preload("res://systems/life/city_flyers.gd")
const City := preload("res://systems/life/city.gd")

const HOME := Vector2(2220, 50)     # poi hometown
const NEAR := 600.0                 # bake / draw within this of the town (m)
const FAR := 150.0                  # not drawn beyond (m)

## palette slots: [body, robe (dress / coat), hat (a woman's shawl), hair, trim]
const LOOKS := {
	"wifeA": [3, "#a8553f", "#3e5568", "#7a5232", "#e8dfcc"],
	"wifeB": [3, "#6f7f5a", "#c98f6b", "#b88a52", "#f0ebe0"],
	"wifeC": [3, "#5b6f8f", "#c2ab8c", "#2b2320", "#c9a24f"],
	"elderW": [3, "#8a5a6e", "#584a63", "#e8e4dc", "#d8b866"],
	"farmer": [4, "#6b5a43", "#6b5a43", "#4a3326", "#9e3b35"],
	"elderM": [4, "#3f4a3c", "#3f4a3c", "#cfcac2", "#c9a24f"],
	"carter": [4, "#2f3a52", "#2f3a52", "#55463c", "#e8dfcc"],
	"girl": [3, "#d6c7a6", "#a8553f", "#d9c08a", "#3d5f8c"],
	"boy": [4, "#7d6450", "#7d6450", "#8c3b2a", "#e8dfcc"],
}
## [x, z, heading, stretch (m, 0 = stands), look, role, partner index (-1 none), scale], by importance
const CAST := [
	[2209.0, 64.0, PI / 2, 4.0, "wifeA", "stroll", -1, 1.0],      # the lane south of the house, a basket on her arm
	[2233.0, 39.0, PI, 0.0, "farmer", "talk", 2, 1.03],          # a pair by the east cottages
	[2233.0, 40.25, 0.0, 0.0, "wifeB", "listen", 1, 0.98],
	[2205.0, 46.0, 0.6, 0.0, "elderM", "watch", -1, 0.99],       # an old man watching the sky west of the house
	[2234.0, 58.0, 0.0, 6.0, "girl", "run", -1, 0.72],           # a child running up and down the green
	[2197.5, 48.0, 0.0, 5.0, "carter", "stroll", -1, 1.02],      # along the home walk
	[2214.0, 31.0, 1.24, 0.0, "wifeC", "talk", 7, 0.97],         # a pair north of the house
	[2215.2, 31.4, -1.9, 0.0, "elderW", "listen", 6, 0.95],
	[2203.0, 55.0, PI, 0.0, "farmer", "talk", 9, 1.0],           # a farmer and a boy by the road
	[2203.0, 56.25, 0.0, 0.0, "boy", "listen", 8, 0.7],
	[2181.0, 38.6, 0.716, 3.5, "wifeB", "stroll", -1, 1.0],      # out along the forest road
	[2225.0, 66.0, -0.4, 0.0, "elderW", "watch", -1, 0.96],      # an old woman on the south green
]
## story keep-outs: anchor -> radius (m)
const STORY := {"home": 10.0, "homeDoor": 7.0, "book": 4.0, "townWitch": 8.0}
const IDLE_CLIPS := [Bodies.IDLE, Bodies.TALK, Bodies.IDLE]


class Townsperson:
	extends Bodies.Agent
	var i := 0
	var role := "idle"
	var look := ""
	var range := 0.0
	var heading := 0.0
	var hx := 0.0
	var hz := 0.0
	var cx := 0.0
	var cz := 0.0
	var u := 0.0
	var dir := 1.0
	var walking := false
	var t := 0.0
	var cd := 0.0
	var yaw_t := 0.0
	var speed := 0.82
	var partner := -1  # stable CAST index, no strong link between two speakers


var life
var root: Node3D
var phase := "wait"
var err := ""
var folk: Array = []
var neighbours = preload("res://systems/life/neighbours.gd").new()
var pool: Bodies.Pool
var world = null
var ms := 0.0
var shown := false
var _story: Array = []     # [id, Vector2, r]
var _cam := Vector3.ZERO
var _cam_node: Camera3D


static func count_for(tier: float) -> int:
	return 5 if tier < 0.5 else (8 if tier < 0.9 else CAST.size())


func setup(l) -> void:
	life = l
	root = Node3D.new()
	root.name = "folk"
	life.root.add_child(root)
	world = G.sys("world")
	for id in STORY:
		var p: Vector3 = world.anchor(id) if world and world.has_method("anchor") else Vector3.INF
		if p != Vector3.INF:
			_story.append([id, Vector2(p.x, p.z), float(STORY[id])])


## The story keep-out (anchor id) that (x, z) is in, or "".
func in_story(x: float, z: float, pad := 0.0) -> String:
	for k in _story:
		if Vector2(x, z).distance_to(k[1]) < float(k[2]) + pad:
			return k[0]
	return ""


func load_now() -> void:
	if phase == "loading":
		while phase == "loading":
			await root.get_tree().process_frame
		return
	if phase != "wait":
		return
	phase = "loading"
	var bodies: Array = [{}, {}, {}]
	for i in [3, 4]:
		bodies.append(await Bodies.bake(i, root))
		await root.get_tree().process_frame
	if bodies[3].is_empty() and bodies[4].is_empty():
		phase = "off"
		err = "no town bodies baked"
		return
	pool = Bodies.Pool.new(root, bodies, life.tier, 96, 0.5, "folk")
	_spawn(count_for(life.tier))
	neighbours.setup(pool, folk.size(), life.tier, true)
	phase = "live"
	shown = true


func _spawn(n: int) -> void:
	for i in mini(n, CAST.size()):
		var e: Array = CAST[i]
		var L: Array = LOOKS[e[4]]
		var a := Townsperson.new()
		a.id = i
		a.i = i
		a.role = e[5]
		a.look = e[4]
		a.range = e[3]
		a.heading = e[2]
		a.hx = sin(a.heading)
		a.hz = cos(a.heading)
		a.cx = e[0]
		a.cz = e[1]
		a.body = L[0] if pool.has_body(L[0]) else (3 if pool.has_body(3) else 4)
		pool.set_palette(a.id, Flyers.lin(L[1]), Flyers.lin(L[2]), Flyers.lin(L[3]), Flyers.lin(L[4]))
		a.flags = 1
		a.scale = e[7]
		a.x = a.cx
		a.z = a.cz
		a.y = _gy(a.x, a.z)
		a.yaw = a.heading
		a.yaw_t = a.heading
		a.u = fmod(i * 0.37, 1.0) * 2.0 - 1.0
		a.dir = 1.0 if i % 2 else -1.0
		a.walking = a.role == "stroll" or a.role == "run"
		a.speed = 2.1 if a.role == "run" else (0.62 if a.look.begins_with("elder") else 0.82)
		a.clip = Bodies.JOG if a.role == "run" else ({"talk": Bodies.TALK, "listen": Bodies.LISTEN, "watch": Bodies.LOOKUP}.get(a.role, Bodies.WALK if a.walking else Bodies.IDLE))
		a.clip_t = i * 1.7
		a.t = Flyers.rnd(4.0, 12.0)
		a.cd = Flyers.rnd(2.0, 8.0)
		a.s = 1.0
		folk.append(a)
	for a in folk:
		var e: Array = CAST[a.i]
		if int(e[6]) >= 0 and int(e[6]) < folk.size():
			a.partner = int(e[6])


func _gy(x: float, z: float) -> float:
	return world.height_at(x, z) if world else 19.0


func update(dt: float) -> void:
	if phase == "off" or phase == "loading":
		return
	var pi_: Dictionary = life.player_info
	if not pi_.valid:
		return
	var dh := Vector2(pi_.x - HOME.x, pi_.z - HOME.y).length()
	if phase == "wait":
		if dh < NEAR:
			load_now()
		return
	if dh > NEAR:
		if shown:
			clear()
		return
	var t0 := Time.get_ticks_usec()
	_cam_node = root.get_viewport().get_camera_3d() if root.is_inside_tree() else null
	_cam = _cam_node.global_position if _cam_node else Vector3(pi_.x, pi_.y + 2.0, pi_.z)
	var hx: float = pi_.x
	var hy: float = pi_.y
	var hz: float = pi_.z
	var play: bool = G.mode == "play"
	for f in folk:
		_step(f, dt, hx, hy, hz, play)
	_draw(dt)
	shown = true
	ms = lerpf(ms, float(Time.get_ticks_usec() - t0) / 1000.0, 0.05)


func _step(a: Townsperson, dt: float, hx: float, hy: float, hz: float, play: bool) -> void:
	var dh := Vector2(a.x - hx, a.z - hz).length()
	var near := dh < 16.0 and absf(a.y - hy) < 8.0 and play
	a.cd -= dt
	if a.clip == Bodies.WAVE and a.clip_t < 1.65:
		pass
	elif a.cd <= 0.0 and near and dh > 2.5:
		# wave at her going past (now and then)
		a.set_clip(Bodies.WAVE)
		a.cd = Flyers.rnd(18.0, 30.0)
	elif a.walking:
		if dh < 2.5:
			a.set_clip(Bodies.IDLE)      # let her by
		elif a.t > 0.0 and a.clip != Bodies.WALK and a.clip != Bodies.JOG and a.clip != Bodies.CARRY:
			# a pause at the end of the stretch: look about, then turn back
			a.t -= dt
			if a.t <= 0.0:
				a.dir = -a.dir
				a.t = 0.0
				a.set_clip(_gait(a))
		else:
			a.u += a.dir * a.speed * dt / maxf(0.5, a.range)
			if a.u > 1.0 or a.u < -1.0:
				a.u = clampf(a.u, -1.0, 1.0)
				a.t = 2.5 + fmod(a.i * 1.3 + a.clip_t, 3.5) if a.role == "stroll" else 0.6
				a.set_clip(Bodies.LOOKUP if a.i % 3 == 1 else Bodies.IDLE)
			else:
				a.set_clip(_gait(a))
		a.yaw_t = a.heading + (PI if a.dir < 0.0 else 0.0)
	else:
		a.t -= dt
		if a.t <= 0.0 or (a.clip == Bodies.WAVE and a.clip_t >= 1.65):
			a.t = Flyers.rnd(5.0, 14.0)
			match a.role:
				"talk", "listen":
					a.set_clip(Bodies.LISTEN if a.clip == Bodies.TALK else Bodies.TALK)
				"watch":
					a.set_clip(Bodies.LOOKUP if a.clip != Bodies.LOOKUP or rng.randf() < 0.6 else Bodies.IDLE)
				_:
					a.set_clip(Flyers.pick(IDLE_CLIPS))
		a.yaw_t = a.heading + 0.08 * sin(a.clip_t * 0.4 + a.i)
		if a.partner >= 0:
			var other: Townsperson = folk[a.partner]
			a.yaw_t = atan2(other.x - a.x, other.z - a.z)
	if dh < 6.0 and absf(a.y - hy) < 4.0 and (not a.walking or dh < 2.5):
		a.yaw_t = atan2(hx - a.x, hz - a.z)
	if a.walking:
		a.x = a.cx + a.hx * a.u * a.range
		a.z = a.cz + a.hz * a.u * a.range
		a.y += (_gy(a.x, a.z) - a.y) * minf(1.0, dt * 8.0)
	a.yaw += Flyers.ang_diff(a.yaw, a.yaw_t) * minf(1.0, dt * (4.0 if a.walking else 2.5))
	var rate := 1.0
	if a.clip == Bodies.WALK:
		rate = a.speed / 0.83
	elif a.clip == Bodies.CARRY:
		rate = a.speed / 0.8
	elif a.clip == Bodies.JOG:
		rate = a.speed / 3.2
	a.clip_t += dt * rate
	a.prev_t += dt
	if a.fade < 1.0:
		a.fade = minf(1.0, a.fade + dt * 3.0)
	if a.clip == Bodies.WAVE:
		a.clip_t = minf(a.clip_t, (pool.bodies[a.body].dur as PackedFloat32Array)[a.clip] - 0.01)
	a.s_t = 0.0 if in_story(a.x, a.z) != "" else 1.0
	a.s += signf(a.s_t - a.s) * minf(absf(a.s_t - a.s), dt * 1.6)


func _gait(a: Townsperson) -> int:
	if a.role == "run":
		return Bodies.JOG
	return Bodies.CARRY if a.look == "wifeA" else Bodies.WALK


func _draw(dt: float) -> void:
	pool.begin()
	for f in folk:
		var a: Townsperson = f
		if a.s <= 0.002:
			continue
		var d := Vector3(a.x, a.y, a.z).distance_to(_cam)
		a.dist = d
		if d > FAR:
			continue
		if d > 20.0 and _cam_node and not _cam_node.is_position_in_frustum(Vector3(a.x, a.y + 0.9, a.z)) \
				and not _cam_node.is_position_in_frustum(Vector3(a.x, a.y + 1.8, a.z)) and not _cam_node.is_position_in_frustum(Vector3(a.x, a.y, a.z)):
			continue
		pool.put(a, pool.lod_of(d))
	neighbours.draw(pool, _cam, life.player_info, dt)
	pool.end()


func clear() -> void:
	shown = false
	if pool:
		pool.hide()


func draws() -> int:
	return pool.draws if pool else 0


func stats() -> Dictionary:
	if phase != "live":
		return {"phase": phase, "err": err if err != "" else null}
	var vis := 0
	for f in folk:
		if (f as Townsperson).s > 0.01:
			vis += 1
	return {"phase": phase, "folk": folk.size(), "visible": vis, "draws": draws(), "tris": pool.tris, "ms": snappedf(ms, 0.001)}


func shots() -> Dictionary:
	return {"folk_hometown": _shot}


## The hometown at mid-morning: a camera at head height round the townspeople, turned to where most of them are.
func _shot(s) -> void:
	await s.place(2214.0, 70.0, PI * 0.85, 10.5, 30)
	await load_now()
	for i in 240:
		await s.wait(1)
	var pts := []
	var mid := Vector3.ZERO
	for f in folk:
		var a: Townsperson = f
		if a.s > 0.6:
			pts.append(Vector3(a.x, a.y + 1.0, a.z))
			mid += pts[-1]
	if pts.is_empty():
		return
	mid /= pts.size()
	var cands := []
	for rr: float in [8.0, 14.0, 22.0, 30.0]:
		for k in 24:
			var ang := TAU * k / 24.0
			var x := mid.x + sin(ang) * rr
			var z := mid.z + cos(ang) * rr
			if in_story(x, z, 2.0) != "":
				continue
			var gy := _gy(x, z)
			for h: float in [1.8, 3.4]:
				for t: float in [-0.45, 0.0, 0.45]:
					var yaw := ang + PI + t
					cands.append([Vector3(x, gy + h, z), Vector3(sin(yaw), 0.0, cos(yaw))])
	var v: Array = City.best_view(City._space_of(s), cands, pts, 50.0, 0.8, -0.3, 0.05, City._her_rids(s))
	if v.is_empty():
		v = [Vector3(2188.0, 23.5, 70.0), Vector3(2222.0, 20.0, 46.0), 0]
	print("[folk] shot folk_hometown: camera %s -> %s, %d townspeople in the cone" % v)
	await s.view(v[0], v[1], 30)
