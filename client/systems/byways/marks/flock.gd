extends "res://systems/byways/marks/piece.gd"
## flock — a flock with a fold of its own (drawn by systems/life/herds.gd): {quest, spots: [[x, z] in the frame, …], pen:
## {place, rx, rz, gate (heading in the frame), half}}. Before the quest they are all over the hill; `inside` says who is
## in the fold, and that is kept in the quest's record; afterwards they are all in it at night and round it by day.
##   sheep(i) → the agent · put_in(i) · count() · hidden (how many are missing: not drawn)

var g                          # the led group (null while the life system is off)
var inside: Array = []
var pen: Dictionary = {}       # {c, rot, rx, rz, gate, half}
var led := false               # an objective moves them
var busy := false              # … those in the fold too
var hidden := 0
var _H
var _rest: Array = []          # where each one stands in the fold
var _t := 0.0


func build() -> void:
	var L = G.sys("life")
	_H = L.modules.get("herds") if L and L.get("modules") is Dictionary else null
	var p: Dictionary = d.pen
	pen = {"c": Places.at(p), "rot": Places.yaw(p), "rx": float(p.rx), "rz": float(p.rz), "gate": float(p.get("gate", 0.0)), "half": float(p.get("half", 0.34))}
	var n: int = d.spots.size()
	for i in n:
		var a := TAU * i / n + 0.4
		_rest.append(pen_point(sin(a) * (0.62 if i % 3 else 0.3), cos(a) * (0.62 if i % 3 else 0.3)))
	inside.resize(n)
	var kept = B.rec(str(d.quest)).get("vars", {}).get("in", [])
	var home: bool = B.is_done(str(d.quest))
	var pts := PackedVector2Array()
	for i in n:
		inside[i] = home or (kept is Array and kept.any(func(x): return int(x) == i))
		var at: Vector3 = _rest[i] if inside[i] else spot(i)
		pts.append(Vector2(at.x, at.z))
	if _H:
		g = _H.lead("sheep", pts)
	_strays(false)


## The countryside keeps a few sheep of its own in this very fold (systems/combat/wildlife.gd). A flock that is counted
## has it to itself: theirs stay away while it is here.
func _strays(back: bool) -> void:
	var C = G.sys("combat")
	var w = C.get("wildlife") if C else null
	if w == null or not (w.get("spots") is Array):
		return
	for s in w.spots:
		if s.kind != "sheep" or Vector2(s.x - pen.c.x, s.z - pen.c.z).length() > 14.0:
			continue
		if back:
			s.n = s.get("kept", s.n)
			s.erase("kept")
		elif not s.has("kept"):
			s["kept"] = s.n
			s.n = 0
			if s.on and w.has_method("_despawn_spot"):
				w._despawn_spot(s)


func spot(i: int) -> Vector3:
	var ref := {"x": d.spots[i][0], "z": d.spots[i][1]}
	for k in ["way", "lm"]:
		if d.pen.has(k):
			ref[k] = d.pen[k]
	return Places.at(ref)


## A point of the fold: u, v from -1 to 1 along its two axes.
func pen_point(u: float, v: float) -> Vector3:
	var c := cos(float(pen.rot))
	var s := sin(float(pen.rot))
	var x: float = u * float(pen.rx)
	var z: float = v * float(pen.rz)
	var at: Vector3 = pen.c
	return Vector3(at.x + x * c + z * s, at.y, at.z - x * s + z * c)


## Where p lies in the fold's own measure: 1 = on the wall; and the angle from the gate.
func measure(x: float, z: float) -> Vector2:
	var c := cos(float(pen.rot))
	var s := sin(float(pen.rot))
	var dx: float = x - pen.c.x
	var dz: float = z - pen.c.z
	var lx := dx * c - dz * s
	var lz := dx * s + dz * c
	return Vector2(Vector2(lx / float(pen.rx), lz / float(pen.rz)).length(), wrapf(atan2(lx, lz) - float(pen.gate), -PI, PI))


func gate(out := 0.0) -> Vector3:
	var a := float(pen.gate)
	return pen_point(sin(a) * (1.0 + out / float(pen.rx)), cos(a) * (1.0 + out / float(pen.rz)))


func sheep(i: int):
	return g.agents[i] if g and i < g.agents.size() else null


func count() -> int:
	return inside.count(true)


func put_in(i: int) -> void:
	inside[i] = true


## Nobody drives them: they stand and graze, in the fold they shift about a little.
func tick(dt: float) -> void:
	if g == null or busy:
		return
	for i in g.agents.size():
		var a = g.agents[i]
		if inside[i]:
			var m := measure(a.x, a.z)
			if m.x > 0.82:
				a.gx = pen.c.x
				a.gz = pen.c.z
				a.want = 1.0
			elif led and Vector2(a.gx - a.x, a.gz - a.z).length() > 0.6 and a.want > 0.05:
				a.want = 0.8
			else:
				a.want = 0.0
		elif not led:
			a.want = 0.0


func free_all() -> void:
	if _H and g:
		_H.let_go(g)
	g = null
	_strays(true)
	super()
