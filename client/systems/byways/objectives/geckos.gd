extends "res://systems/byways/objective.gd"
## geckos — the house lizards have to move before the oven is lit: {spots: [[place, heading into the wall, height], …], n (how many of the
## spots have one), first = 0 (the day's shift through the list), dark? (true: after dark they show only in her light), got? [text key, …]}.
## A gecko sits on a wall or on a stone. Whoever walks may pick it up; whoever runs, or casts at it, sees it slip to the next free spot.
## After dark it hides: a small light sent its way (moon, sun, a charm, a flame) brings it out, because where there is light there are moths.
## Fail forward: after five that got away they stay where they are.

const Gecko := preload("res://systems/story/client/day_gecko.gd")
const HURRY := 2.7             # m/s: faster than this, nearer than SHY, and it is gone
const SHY := 4.2
const LIT := 7.0               # s one light holds it out in the open

var _g: Array = []             # {node, i (spot), hot, lit, t, away}
var _hold := 0.0


func enter(_restore: bool) -> void:
	var got: Array = st.get_or_add("got", [])
	var spots: Array = d.spots
	var n := mini(int(d.n), spots.size())
	for j in n:
		if j in got.map(func(x): return int(x)):
			continue
		var g := {"j": j, "i": (int(d.get("first", 0)) + j * int(d.get("step", 2))) % spots.size(), "lit": 0.0, "t": 0.0, "away": 0.0, "from": Vector3.INF}
		while _g.any(func(o): return o.i == g.i):
			g.i = (g.i + 1) % spots.size()
		g["node"] = MeshInstance3D.new()
		g.node.mesh = Gecko.animal()
		g.node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		holder().add_child(g.node)
		_sit(g)
		g["hot"] = hot(func(_o): return g.node.global_position if _out(g) else null, "gecko", _catch.bind(g), {"radius": 1.9, "broom": false})
		_g.append(g)


## On the wall in that heading, or on the ground when there is none (looked for again once the houses there are in the world).
func _sit(g: Dictionary) -> void:
	var s: Array = d.spots[g.i]
	var p: Vector3 = Places.at(s[0], run)
	var from := p + Vector3(0, float(s[2]), 0)
	var dir := Vector3(sin(float(s[1])), 0.0, cos(float(s[1])))
	var hit: Dictionary = pl().ray(from, from + dir * 2.4)
	var up := Vector3.UP
	if hit.is_empty():
		if not Places.sure(p):
			Places.unsure = p
		g["at"] = p + Vector3(0, 0.02, 0)
	else:
		up = hit.normal
		g["at"] = hit.position + hit.normal * 0.012
	var fwd := (Vector3.UP if absf(up.y) < 0.8 else dir).rotated(up, 0.9 * sin(g.i * 2.3 + g.j))
	g["basis"] = Basis.looking_at(-fwd, up)
	g["up"] = up


func _out(g: Dictionary) -> bool:
	return not d.get("dark", false) or g.lit > 0.0


func tick(dt: float, near: bool) -> int:
	if _g.is_empty():
		return 1
	if not near:
		return 0
	var P = pl()
	for g in _g:
		var node: Node3D = g.node
		g.t += dt
		g.lit = maxf(0.0, g.lit - dt)
		if g.away > 0.0:                         # on its way to the next spot
			g.away -= dt
			var k := clampf(1.0 - g.away / 0.55, 0.0, 1.0)
			node.global_position = (g.from as Vector3).lerp(g.at, k) + Vector3(0, sin(k * PI) * 0.5, 0)
			node.global_basis = (g.basis as Basis).scaled(Vector3.ONE * (1.0 - 0.75 * sin(k * PI)))
			continue
		node.global_position = g.at
		node.global_basis = (g.basis as Basis).rotated(g.up, 0.10 * sin(g.t * 1.3) * float(fmod(g.t, 5.0) < 1.5))
		node.visible = _out(g)
		var gap: float = P.pos.distance_to(g.at)
		if gap < SHY and _out(g) and int(st.get("miss", 0)) < EASE_AT and (P.speed > HURRY * slack() or P.on_broom):
			_dart(g)
	return 0


func _dart(g: Dictionary) -> void:
	var n: int = d.spots.size()
	var to: int = g.i
	for k in n:
		to = (g.i + 1 + k) % n
		if not _g.any(func(o): return o.i == to):
			break
	g["from"] = g.at
	g.i = to
	_sit(g)
	g.away = 0.55
	g.lit = 0.0 if d.get("dark", false) else g.lit
	B.sfx("step_grass", {"pos": g.from, "vol": 0.7, "pitch": 1.6})
	miss()


func on_event(name: String, e: Dictionary) -> void:
	if name != "spell:cast":
		return
	for g in _g:
		if d.get("dark", false) and struck(e, ["fire", "sun", "moon", "charm"], g.at, 3.2 * slack(), 12.0):
			if g.lit <= 0.0:
				B.sfx("chime", {"pos": g.at, "vol": 0.5, "pitch": 1.7})
			g.lit = LIT * slack()
		elif _out(g) and g.away <= 0.0 and struck(e, ["wind", "water", "ice", "thunder"], g.at, 1.6, 9.0) and int(st.get("miss", 0)) < EASE_AT:
			_dart(g)


func _catch(g: Dictionary) -> void:
	unhot(g.hot)
	_g.erase(g)
	g.node.queue_free()
	var got: Array = st.got
	got.append(g.j)
	store("got", got)
	B.sfx("glass", {"vol": 0.6, "pitch": 1.5})
	B.burst("sparkle_hang", g.at, {"scale": 0.7, "color": Color("#aad84d")})
	var said: Array = d.get("got", [])
	if said.size() >= got.size():
		B.note(str(said[got.size() - 1]), run)


func area() -> Dictionary:
	var c := Vector3.ZERO
	for g in _g:
		c += g.at
	return {"p": c / _g.size(), "r": num("r", 24.0)} if _g.size() else {}


func progress() -> String:
	return count_text(int(d.n) - _g.size(), int(d.n))
