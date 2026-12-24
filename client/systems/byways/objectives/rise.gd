extends "res://systems/byways/objective.gd"
## rise — a tune to be flown: {at: place, notes: [[dx, height, dz, pitch], …], r = 5, sfx = "koto", up? {r, height, strength}
## (a column of rising air over the place while it lasts)}. The next note stands bright in the air, the rest wait pale;
## each sounds as she goes through it. Nothing can go wrong: a note passed by is still there, and flying through the one
## after it counts for both.

var _notes: Array = []         # {p, node, pitch}
var _i := 0
var _wind = null
var _leaf := 0.0


func enter(_restore: bool) -> void:
	_i = int(st.get("i", 0))
	var at := place("at")
	var before := at
	for n in d.notes:
		var p := at + Vector3(float(n[0]), float(n[1]), float(n[2]))
		_notes.append({"p": p, "pitch": float(n[3]), "node": null, "k": 0.0, "dir": (p - before).normalized()})
		before = p
	for i in range(_i, _notes.size()):
		var node: Node3D = Props.make("note_ring")
		holder().add_child(node)
		node.global_position = _notes[i].p
		node.look_at(_notes[i].p + _notes[i].dir, Vector3.UP if absf(_notes[i].dir.y) < 0.95 else Vector3.RIGHT)
		node.scale = Vector3.ONE * (num("r", 5.0) / 5.0)
		_notes[i].node = node
		Props.set_note(node, 0.0)
	var el = G.sys("elements")
	if el and d.has("up"):
		_wind = el.add_wind({"kind": "updraft", "pos": at, "radius": float(d.up.get("r", 11.0)), "height": float(d.up.get("height", 48.0)),
			"strength": float(d.up.get("strength", 11.0)), "duration": INF, "swirl": 0.4})


## The next note opens wide and breathes, the one after it is half awake, the rest are thin.
func _light(dt: float) -> void:
	for i in range(_i, _notes.size()):
		var n: Dictionary = _notes[i]
		var want := 0.94 + 0.06 * sin(B.time * 4.0) if i == _i else (0.42 if i == _i + 1 else 0.10)
		if absf(n.k - want) > 0.004:
			n.k = lerpf(n.k, want, 1.0 - exp(-dt * 5.0))
			Props.set_note(n.node, n.k)


func tick(dt: float, near: bool) -> int:
	if _i >= _notes.size():
		return 1
	if not near:
		return 0
	var p: Vector3 = here() + Vector3(0, 0.9, 0)
	var r := num("r", 5.0) * slack()
	for i in range(_i, mini(_i + 2, _notes.size())):
		if p.distance_to(_notes[i].p) < r * 0.9:
			for j in range(_i, i + 1):
				_ring(_notes[j], j == i)
			_i = i + 1
			store("i", _i)
			break
	_light(dt)
	for i in range(_i, _notes.size()):
		_notes[i].node.rotate_object_local(Vector3.FORWARD, dt * (0.5 if i == _i else 0.15))
	if d.has("up"):
		_leaf -= dt
		if _leaf <= 0.0:
			_leaf = 1.1
			var a := randf() * TAU
			B.burst("leaves", place("at") + Vector3(sin(a) * 5.0, 2.0 + randf() * 14.0, cos(a) * 5.0), {"scale": 1.2})
	return 0


func _ring(n: Dictionary, loud: bool) -> void:
	if loud:
		B.sfx(str(d.get("sfx", "koto")), {"pos": n.p, "pitch": n.pitch, "vol": 1.0})
		B.burst("sparkle_hang", n.p, {"scale": 2.0, "color": Color("#ffe6a8")})
	if n.node:
		n.node.queue_free()
		n.node = null


func exit(how: String) -> void:
	if _wind:
		_wind["dead"] = true
		_wind["duration"] = 0.0
	_wind = null
	if how == "done":
		B.sfx("wind_chime", {"vol": 0.8})


func targets() -> Array:
	return [_notes[_i].p] if _i < _notes.size() else []


func progress() -> String:
	return count_text(_i, _notes.size())


func live() -> bool:
	return _i > 0
