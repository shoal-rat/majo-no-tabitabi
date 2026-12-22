extends "res://systems/byways/marks/piece.gd"
## stones — the slabs of the standing line that are not slabs: {quest, spots: [place, …] (where they stand by day), path:
## [place, …] (the way they take at night), home: place (the hollow under the bank)}. By day, and whenever she comes
## close, they are stone. `stir` (0-1, from the watching) wakes them; go() sends them down their path; `heat` is the warm
## stone's. Afterwards, by the variant: "hearth" they sleep round the warm stone at night, "pegs" they walk their path
## between the white pegs, "myth" they stand somewhere else every morning.

const SHY := 8.5
var stir := 0.0
var heat := 0.0
var _w: Array = []              # {n, slab, feet, at, yaw, up, s}
var _path := PackedVector3Array()
var _len := 0.0
var _going := false
var _step := 0.0
var _glow: Node3D
var _lamp


func build() -> void:
	for p in d.path:
		_path.append(Places.at(p))
	for i in range(1, _path.size()):
		_len += _path[i].distance_to(_path[i - 1])
	var v := str(rec.get("v", ""))
	var i := 0
	for p in d.spots:
		var at := Places.at(p)
		if v == "myth":
			# a different place every morning: the same few steps, another way round
			var day := floori(B.clock() / B.DAY)
			at += Vector3(sin(day * 2.4 + i * 1.7) * 3.2, 0, cos(day * 1.9 + i * 2.1) * 3.2)
			at.y = G.sys("world").height_at(at.x, at.z)
		var n: Node3D = Props.make("walker")
		add(n, at, Places.yaw(p, 0.35 * i - 0.2), 0.92 + 0.10 * (i % 3))
		var row := {"n": n, "feet": n.get_node("Feet"), "slab": n.get_node("Slab"), "at": at, "home": at, "yaw": n.rotation.y, "up": 0.0, "s": 0.0}
		row.feet.visible = false
		_w.append(row)
		i += 1
	if v == "hearth" or d.has("warm"):
		_glow = Props.make("warm_stone")
		add(_glow, Places.at(d.warm), 0.4)
		_glow.visible = v == "hearth" or v == ""


## Down the path in single file, as they do every night.
func go() -> void:
	_going = true
	for i in _w.size():
		_w[i].s = -1.6 * i


func along(s: float) -> Vector3:
	var left := clampf(s, 0.0, _len)
	for i in range(1, _path.size()):
		var leg := _path[i].distance_to(_path[i - 1])
		if left <= leg or i == _path.size() - 1:
			return _path[i - 1].lerp(_path[i], clampf(left / maxf(leg, 0.01), 0.0, 1.0))
		left -= leg
	return _path[0]


func tick(dt: float) -> void:
	var P = G.sys("player")
	var W = G.sys("world")
	if P == null or W == null:
		return
	var v := str(rec.get("v", ""))
	var dark := night()
	var walk := _going or (v == "pegs" and dark > 0.6)
	for i in _w.size():
		var w: Dictionary = _w[i]
		var n: Node3D = w.n
		var near: bool = n.global_position.distance_to(P.pos) < SHY and P.speed > 0.7
		var awake := 0.0
		if walk and not near:
			awake = 1.0
			w.s += dt * (1.15 if _going else 0.8)
			if v == "pegs" and w.s > _len + 6.0:
				w.s = -1.6 * i
			if w.s > 0.0:
				var at := along(w.s)
				at.y = W.height_at(at.x, at.z)
				var to := at - n.global_position
				if to.length() > 0.02:
					w.yaw = lerp_angle(w.yaw, atan2(to.x, to.z), 1.0 - exp(-dt * 4.0))
				n.global_position = n.global_position.lerp(at, 1.0 - exp(-dt * 3.0))
				_step -= dt
				if _step <= 0.0:
					_step = 0.5
					B.sfx("squeak" if i == 2 else "slime", {"pos": at, "vol": 0.22, "pitch": 0.7 + 0.1 * i})
		elif not walk and v != "hearth":
			awake = clampf((stir - 0.30 - 0.12 * i) * 4.0, 0.0, 1.0)
		elif v == "hearth" and dark > 0.6:
			awake = 0.55
			var c := Places.at(d.warm)
			var a := TAU * i / _w.size() + 0.6
			var rest := c + Vector3(sin(a) * 1.75, 0, cos(a) * 1.75)
			rest.y = W.height_at(rest.x, rest.z)
			if n.global_position.distance_to(P.pos) > SHY or n.global_position.distance_to(rest) < 1.0:
				n.global_position = n.global_position.lerp(rest, 1.0 - exp(-dt * 0.8))
				w.yaw = lerp_angle(w.yaw, a + PI, 1.0 - exp(-dt))
			else:
				awake = 0.0
		elif v == "hearth":
			n.global_position = n.global_position.lerp(w.home, 1.0 - exp(-dt * 0.4))
		w.up = lerpf(w.up, awake, 1.0 - exp(-dt * 5.0))
		w.feet.visible = w.up > 0.06
		w.feet.scale = Vector3.ONE * clampf(w.up * 1.1, 0.05, 1.0)
		w.slab.position.y = 0.26 * w.up
		n.rotation = Vector3(0, w.yaw, 0.07 * w.up * sin(B.time * (5.0 if walk else 1.6) + i * 2.0))
	if _going and _w.all(func(x): return x.s >= _len):
		_going = false
	if _glow:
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
