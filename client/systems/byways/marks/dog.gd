extends "res://systems/byways/marks/piece.gd"
## dog — a dog that keeps her company on its own ground: {at (home), r = 130 (its ground), look: {variant: "prints" | "bell" | "seen"} |
## "prints", finds?: [{say, give}, …] (one a day, in turn, with the stick), away? · sits?: condition (it is
## not here · it stays where it lives)}. It trots beside her, sits down when she stands, runs for the stick
## and brings it back; when she goes too far it goes home. `plays`: an objective wants the stick thrown (`brought` counts).

const Ghost := preload("res://systems/byways/ghost.gd")
const Cond := preload("res://systems/byways/cond.gd")

var plays := false
var brought := 0
var _b: Node3D                 # the dog (beast.gd with its prints)
var _stick: Node3D
var _state := "home"           # home · heel · out · back
var _t := 0.0
var _fly := 0.0
var _from := Vector3.ZERO
var _aim := Vector3.ZERO
var _side := 1.0
var _look_t := 0.0
var _away := false
var _sits := false


func build() -> void:
	var look = d.get("look", "prints")
	_b = Ghost.make(str(look.get(str(rec.get("v", "")), look.values()[0]) if look is Dictionary else look))
	root.add_child(_b)
	_b.put(Places.at(d.at), float(d.get("face", 0.0)))
	_stick = Props.make("stick")
	root.add_child(_stick)
	_stick.visible = false
	hot(func(_o): return G.sys("player").pos if _near_home(0.0) else null, "stick" if d.has("finds") else "throw_stick", _throw, {"radius": 2.0, "priority": 1,
		"enabled": func(): return B.can_talk() and _state in ["heel", "home"] and not G.sys("player").on_broom and (plays or d.has("finds") and not _found())})


func hot(at, prompt: String, fn: Callable, o := {}):
	if at is Callable:
		o = o.duplicate()
		o["get_pos"] = at
		return super(Vector3.ZERO, prompt, fn, o)
	return super(at, prompt, fn, o)


func _found() -> bool:
	return int(B.bstate().seen.get("dog_" + id, -1)) == floori(B.clock() / B.DAY)


func _near_home(more: float) -> bool:
	return Places.flat(G.sys("player").pos, Places.at(d.at)) < float(d.get("r", 130.0)) + more


func _throw() -> void:
	var P = G.sys("player")
	var cam = G.sys("camera")
	var f := Vector3(-sin(cam.yaw), 0, -cos(cam.yaw)) if cam else Vector3(sin(P.yaw), 0, cos(P.yaw))
	_from = P.pos + Vector3(0, 1.4, 0)
	_aim = P.pos + f * 14.0
	var W = G.sys("world")
	_aim.y = W.height_at(_aim.x, _aim.z)
	if W.water_level_at(_aim.x, _aim.z) > _aim.y + 0.2 or absf(_aim.y - P.pos.y) > 7.0:
		_aim = P.pos - f * 7.0
		_aim.y = W.height_at(_aim.x, _aim.z)
	_fly = 0.0
	_state = "out"
	_stick.visible = true
	B.sfx("throw", {"vol": 0.7})


func tick(dt: float) -> void:
	var P = G.sys("player")
	if P == null:
		return
	_t += dt
	_look_t -= dt
	if _look_t <= 0.0:
		_look_t = 0.5
		_sits = d.has("sits") and Cond.test(d.sits)
		var gone: bool = d.has("away") and Cond.test(d.away)
		if gone != _away:
			_away = gone
			_state = "home"
			_stick.visible = false
			_b.put(Places.at(d.at), float(d.get("face", 0.0)))
	_b.visible = not _away
	if _away:
		return
	match _state:
		"home":
			if _sits:
				if not _b.moving:
					_b.play("sit")
					_b.face(P.pos)
			elif _near_home(-12.0) and Places.flat(P.pos, _b.global_position) < 34.0 and not P.on_broom:
				_state = "heel"
				_b.bark()
		"heel":
			_heel(P)
		"out":
			_fly += dt * 1.25
			var u := minf(1.0, _fly)
			_stick.global_position = _from.lerp(_aim + Vector3(0, 0.08, 0), u) + Vector3(0, 3.0 * sin(u * PI), 0)
			_stick.rotation = Vector3(_fly * 11.0 if u < 1.0 else 0.0, _fly * 3.0 if u < 1.0 else 1.1, 0)
			_b.go(_aim, 8.6 * _b.pace, "run")
			if u >= 1.0 and Places.flat(_b.global_position, _aim) < 0.7:
				_state = "back"
				B.sfx("grab", {"pos": _aim, "vol": 0.6, "pitch": 1.3})
		"back":
			var to: Vector3 = P.pos + (_b.global_position - P.pos).normalized() * Vector3(1.5, 0, 1.5)
			_b.go(to, 6.4 * _b.pace, "run")
			_stick.global_position = _b.mouth()
			_stick.rotation = Vector3(0, _b.yaw + PI * 0.5, 0.08 * sin(_t * 14.0))
			if Places.flat(_b.global_position, P.pos) < 2.1 or Places.flat(_b.global_position, P.pos) > 60.0:
				_drop(P)
	if _state == "heel" and (_sits or not _near_home(18.0)):
		_state = "home"
		_b.go(Places.at(d.at), 5.0, "run")
	_b.tick(dt)
	_b.trace(dt)


func _heel(P) -> void:
	var v := Vector2(P.vel.x, P.vel.z).length() if "vel" in P else 0.0
	var gap := Places.flat(_b.global_position, P.pos)
	if v > 0.8 or gap > 5.0:
		var side := Vector3(cos(P.yaw), 0, -sin(P.yaw)) * 1.7 * _side
		_b.go(P.pos + side + Vector3(sin(P.yaw), 0, cos(P.yaw)) * 0.7, clampf(maxf(v * 1.06, gap * 0.9), 1.4, 9.0) * _b.pace, "run" if v > 3.2 or gap > 7.0 else "walk")
		if _t > 14.0:
			_t = 0.0
			_side = -_side
	elif not _b.moving:
		_b.face(P.pos)
		_b.play("sit" if _t > 2.0 else "idle")
	if P.on_broom and gap > 26.0:
		_state = "home"
		_b.go(Places.at(d.at), 5.0, "run")


func _drop(P) -> void:
	_state = "heel"
	_t = 0.0
	brought += 1
	_stick.global_position = P.pos + (_b.global_position - P.pos).normalized() * 1.0
	_stick.global_position.y = G.sys("world").height_at(_stick.global_position.x, _stick.global_position.z) + 0.05
	B.sfx("bounce", {"pos": _stick.global_position, "vol": 0.6, "pitch": 1.6})
	_b.halt()
	_b.bark()
	if not plays and d.has("finds") and not _found():
		var day := floori(B.clock() / B.DAY)
		var f: Dictionary = d.finds[posmod(day, d.finds.size())]
		B.bstate().seen["dog_" + id] = day
		B.toast(str(f.say))
		G.sys("wilds").grant(f.give, P.pos)
		B.save_quiet()
