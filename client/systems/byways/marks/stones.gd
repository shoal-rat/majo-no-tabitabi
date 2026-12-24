extends "res://systems/byways/marks/piece.gd"
## stones — the slabs of the standing line that are not slabs: {quest, spots: [place, …] (where they stand by day), path:
## [place, …] (the way they take at night), over?: [[place, m], …] (a wall on it, and how high they climb), warm: place
## (the round stone at the far end), there?: [node, …] (steps of the quest in which they are down there by night)}. By
## day, and whenever somebody moves close to them, they are stone. `stir` (0-1, from the watching) wakes them; go() sends
## them down their way; `heat` is the round stone's. Afterwards, by the variant: "hearth" they sleep round the warm stone
## every night, "pegs" they walk to and fro between the white pegs, "myth" they stand somewhere else every morning.

const SHY := 8.5
const PACE := 1.15             # m/s of a stone in a hurry
const FILE := 1.5              # s between one and the next
var stir := 0.0
var heat := 0.0
var _w: Array = []              # {n, slab, feet, way, len, s (m along it), goal, wait, back, yaw, up}
var _over: Array = []
var _going := false
var _step := 0.0
var _glow: Node3D
var _lamp
var _star := 0.0                # the way the sleepers face: towards a star she has not found


func build() -> void:
	var v := str(rec.get("v", ""))
	var run = B.runs.get(str(d.quest))
	_going = v == "" and run != null and run.node in d.get("there", [])
	var down: bool = night() > 0.6 and (_going or v == "hearth")
	for o in d.get("over", []):
		_over.append([Places.at(o[0]), float(o[1])])
	for i in d.spots.size():
		var home := Places.at(d.spots[i])
		if v == "myth":
			# a different place every morning: the same few steps, another way round
			var day := floori(B.clock() / B.DAY)
			home += Vector3(sin(day * 2.4 + i * 1.7) * 3.2, 0, cos(day * 1.9 + i * 2.1) * 3.2)
		var way := PackedVector3Array([home])
		for p in d.path:
			way.append(Places.at(p))
		way.append(_seat(i))
		var long := 0.0
		for j in range(1, way.size()):
			long += Places.flat(way[j], way[j - 1])
		var n: Node3D = Props.make("walker")
		add(n, home, Places.yaw(d.spots[i], 0.35 * i - 0.2), 0.92 + 0.10 * (i % 3))
		var w := {"n": n, "feet": n.get_node("Feet"), "slab": n.get_node("Slab"), "way": way, "len": long, "s": 0.0, "goal": 0.0, "wait": 0.0, "back": false, "yaw": n.rotation.y, "up": 0.0}
		w.solid = _solid(w.slab)
		if down:
			w.s = long
			w.goal = long
		elif v == "pegs" and night() > 0.6:
			w.s = long * (0.85 - 0.2 * i)
		w.feet.visible = false
		_w.append(w)
		n.global_position = along(w)
	_star = star_yaw(Places.at(d.warm), 0.0)
	if v == "hearth" or v == "":
		_glow = Props.make("warm_stone")
		add(_glow, Places.at(d.warm), 0.4)
		_glow.basis = lie(_glow.position) * _glow.basis


## Stone holds her; one that is up and about does not push her.
func _solid(slab: Node3D) -> CollisionShape3D:
	var body := StaticBody3D.new()
	body.collision_mask = 0
	var solid := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(0.92, 1.9, 0.52)
	solid.shape = box
	solid.position.y = 0.55
	body.add_child(solid)
	slab.add_child(body)
	return solid


## Its place by the round stone.
func _seat(i: int) -> Vector3:
	var a: float = TAU * i / d.spots.size() + 0.6
	return Places.at(d.warm) + Vector3(sin(a), 0, cos(a)) * 1.95


## Down the way in single file, now and on every night after this one.
func go() -> void:
	_going = true


## Where w is, `s` metres along its way: on the ground, or on top of what stands across it.
func along(w: Dictionary) -> Vector3:
	var way: PackedVector3Array = w.way
	var left: float = w.s
	var at := way[-1]
	for i in range(1, way.size()):
		var leg := Places.flat(way[i], way[i - 1])
		if left <= leg:
			at = way[i - 1].lerp(way[i], left / maxf(leg, 0.01))
			break
		left -= leg
	at.y = G.sys("world").height_at(at.x, at.z)
	for o in _over:
		at.y += o[1] * (1.0 - smoothstep(0.35, 1.5, Places.flat(at, o[0])))
	return at


func tick(dt: float) -> void:
	var P = G.sys("player")
	if P == null or G.sys("world") == null:
		return
	var v := str(rec.get("v", ""))
	var dark := night()
	var down: bool = dark > 0.6 and (_going or v == "hearth")
	for i in _w.size():
		var w: Dictionary = _w[i]
		var n: Node3D = w.n
		var goal: float = w.len if down else 0.0
		if v == "pegs" and dark > 0.6:
			goal = 0.0 if w.back else w.len
		if goal != w.goal:
			w.goal = goal
			w.wait += FILE * i
		var seen: bool = n.global_position.distance_to(P.pos) < SHY and P.speed > 0.7
		var awake := 0.0
		if absf(w.s - goal) > 0.01:
			if not seen:
				awake = 1.0
				w.wait -= dt
				if w.wait <= 0.0:
					_walk(w, i, goal, dt)
			if is_equal_approx(w.s, goal) and v == "pegs":
				w.back = not w.back
				w.wait = 6.0
		elif v == "hearth" and dark > 0.6:
			awake = 0.55
			w.yaw = lerp_angle(w.yaw, _star, 1.0 - exp(-dt))
		elif not _going:
			awake = clampf((stir - 0.30 - 0.12 * i) * 4.0, 0.0, 1.0)
		w.up = lerpf(w.up, awake, 1.0 - exp(-dt * 5.0))
		w.feet.visible = w.up > 0.06
		w.feet.scale = Vector3.ONE * clampf(w.up * 1.1, 0.05, 1.0)
		w.slab.position.y = 0.26 * w.up
		w.solid.disabled = w.up > 0.06
		n.rotation = Vector3(0, w.yaw, 0.07 * w.up * sin(B.time * (5.0 if awake == 1.0 else 1.6) + i * 2.0))
	if _glow:
		_warm(v, dark)


func _walk(w: Dictionary, i: int, goal: float, dt: float) -> void:
	var from: Vector3 = w.n.global_position
	w.s = move_toward(w.s, goal, PACE * dt)
	var at := along(w)
	if Places.flat(at, from) > 0.001:
		w.yaw = lerp_angle(w.yaw, atan2(at.x - from.x, at.z - from.z), 1.0 - exp(-dt * 4.0))
	w.n.global_position = at
	_step -= dt
	if _step <= 0.0:
		_step = 0.5
		B.sfx("squeak" if i == 2 else "slime", {"pos": at, "vol": 0.22, "pitch": 0.7 + 0.1 * i})


func _warm(v: String, dark: float) -> void:
	var k := heat if v != "hearth" else 0.25 + 0.75 * dark
	var g := _glow.get_node("Glow") as MeshInstance3D
	g.visible = k > 0.02
	(g.material_override as ShaderMaterial).set_shader_parameter("k", 1.6 * k * (1.0 + 0.08 * sin(B.time * 3.0)))
	if v == "hearth" and dark > 0.4 and _lamp == null:
		_lamp = light(_glow.global_position + Vector3(0, 0.7, 0), Color("#ff9a4e"), 1.3, 6.0)
	elif (v != "hearth" or dark < 0.2) and _lamp:
		_lamp.remove()
		_held.erase(_lamp)
		_lamp = null
