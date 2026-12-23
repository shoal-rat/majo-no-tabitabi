extends "res://systems/byways/marks/piece.gd"
## beacon — a lamp with a shutter that talks across a valley: {at, face, fn = "signal_lamp" | "" (only the light), eye: [x, y, z]
## (its glass, seen from its foot), says: [word, …] | {variant: […]} (flash.gd), hours = [20.5, 23.5], every = 40 (s), late = 0 (s
## it waits for the other to finish), col? [r, h]}. Its light carries as far as one can see. An objective that works the
## shutter itself sets `hold` (0 … 1, -1 = its own again).

const Flash := preload("res://systems/byways/flash.gd")
const Night := preload("res://systems/byways/props_night.gd")

var hold := -1.0
var open := 0.0
var glass := Vector3.ZERO
var _n: Node3D
var _far: MeshInstance3D
var _lamp
var _now := {}
var _said := false


func build() -> void:
	var at := Places.at(d.at)
	var yaw := Places.yaw(d.at, float(d.get("face", 0.0)))
	if str(d.get("fn", "signal_lamp")) != "":
		_n = add(Props.make(str(d.get("fn", "signal_lamp"))), at, yaw)
	var e: Array = d.get("eye", [0.0, 1.42, 0.30])
	glass = at + Basis(Vector3.UP, yaw) * Vector3(e[0], e[1], e[2])
	_far = Night.far_light()
	add(_far, glass)
	if d.has("col"):
		Props.WP.collider(root, at, float(d.col[0]), at.y - 0.3, at.y + float(d.col[1]), id)
	_show(0.0)


func _words() -> Array:
	var w = d.get("says", [])
	return w.get(str(rec.get("v", "")), []) if w is Dictionary else w


func tick(dt: float) -> void:
	var want := 0.0
	if hold >= 0.0:
		want = hold
	else:
		var h: Array = d.get("hours", [20.5, 23.5])
		var now: float = B.hour()
		if now >= float(h[0]) and now < float(h[1]) and not _words().is_empty():
			want = 1.0 if Flash.at(_words(), fposmod(B.time - float(d.get("late", 0.0)), float(d.get("every", 40.0))), _now).lit else 0.0
	var was := open
	open = move_toward(open, want, dt * 9.0)
	if open != was:
		_show(open)
		if want > 0.0 and not _said and _n:
			B.sfx("lock_open", {"pos": glass, "vol": 0.35, "pitch": 1.5})
		_said = want > 0.0


func _show(k: float) -> void:
	Night.set_far(_far, k)
	if _n:
		Night.set_lamp(_n, k)
	if k > 0.02 and _lamp == null and _n:
		_lamp = light(glass, Color("#ffcf8a"), 2.6, 9.0)
	if _lamp:
		_lamp.energy = 2.6 * k
