extends "res://systems/byways/marks/piece.gd"
## stags — tame deer in the place of a camp: {camp: id (its foes stay away for good), herd: [[x, z, r], …] (each grazes
## within r metres of its place), prompt = "stroke", gift: {…} (what a day's visit brings, once), dlg? (the first time)}.
## They graze, take a few steps, look up when she is near; one that is not rushed lets itself be touched.

const Beast := preload("res://systems/byways/beast.gd")

var _herd: Array = []          # [{b, home, r, t}]


func build() -> void:
	for q in d.herd:
		var b = Beast.make("stag")
		root.add_child(b)
		var at := Places.at([q[0], q[1]])
		b.put(at, randf() * TAU)
		var one := {"b": b, "home": at, "r": float(q[2]), "t": randf_range(0.5, 5.0)}
		_herd.append(one)
		hot(Vector3.ZERO, str(d.get("prompt", "stroke")), _stroke.bind(one), {"pos": null, "get_pos": func(_o): return b.global_position + Vector3(0, 1.2, 0), "radius": 2.6,
			"enabled": func(): return B.can_talk() and not b.moving and not _pl().on_broom and _today()})
	_calm()


static func _pl():
	return G.sys("player")


## Nothing wild is on their ground while they are.
func _calm() -> void:
	var C = G.sys("combat")
	var E = C.get("encounters") if C else null
	if E == null or not d.has("camp"):
		return
	E.state.cleared[str(d.camp)] = E.now()
	for c in E.camps:
		if str(c.id) == str(d.camp) and c.spawned and not c.engaged:
			E.despawn_group(c)


func _day() -> int:
	return floori(B.clock() / B.DAY)


func _today() -> bool:
	return int(B.bstate().seen.get("pet_" + id, -1)) != _day()


func _stroke(one: Dictionary) -> void:
	var b = one.b
	b.face(_pl().pos)
	b.play("low", 0.7)
	one.t = 5.0
	B.bstate().seen["pet_" + id] = _day()
	B.sfx("leaves", {"pos": b.global_position, "vol": 0.7})
	B.burst("sparkle_hang", b.global_position + Vector3(0, 1.5, 0), {"scale": 0.8})
	if d.has("gift"):
		G.sys("wilds").grant(d.gift, _pl().pos)
	if d.has("dlg") and not B.bstate().seen.has("said_" + id):
		B.bstate().seen["said_" + id] = 1
		B.say_soon(str(d.dlg))
	B.save_quiet()


func tick(dt: float) -> void:
	var P = _pl()
	for one in _herd:
		var b = one.b
		var gap: float = b.global_position.distance_to(P.pos) if P else INF
		one.t -= dt
		if gap < 6.0 and (P.on_broom or P.speed > 4.5) and not b.moving:
			var off: Vector3 = b.global_position + (b.global_position - P.pos).normalized() * 9.0
			b.go(_near(one, off), 6.0, "run")
			one.t = 4.0
		elif one.t <= 0.0 and not b.moving:
			var k := randf()
			one.t = randf_range(4.0, 11.0)
			if gap < 7.0:
				b.face(P.pos)
				b.halt("idle")
			elif k < 0.55:
				b.halt("eat")
			elif k < 0.7:
				b.halt("low")
			else:
				var a := randf() * TAU
				b.go(one.home + Vector3(sin(a), 0, cos(a)) * randf() * one.r, 1.1)
		b.tick(dt)
	if Engine.get_process_frames() % 300 == 0:
		_calm()


## The way they run ends within reach of their own ground.
static func _near(one: Dictionary, p: Vector3) -> Vector3:
	var v: Vector3 = p - one.home
	return one.home + v.limit_length(one.r + 8.0)


func free_all() -> void:
	_herd.clear()
	super()
