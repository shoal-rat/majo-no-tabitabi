extends RefCounted
## The knots as they hang from the tail of her broom: a cord of a hand's breadth on a string each, a mesh and a draw call a
## piece. They swing with the way she flies, and the one that works gives a jerk.

const Cords := preload("res://systems/knots/cords.gd")
const Kit := preload("res://systems/world/wonder_mesh.gd")
const HALF := 0.082
const PLACES := [Vector3(-0.105, -0.055, -0.93), Vector3(0.115, -0.05, -0.99), Vector3(0.0, -0.075, -1.06)]
const STRINGS := [0.13, 0.17, 0.10]

var K
var _hang: Array = []          # Node3D per loop
var _swing := Vector2.ZERO     # along and across the flight
var _rate := Vector2.ZERO
var _speed := 0.0
var _tug := [0.0, 0.0, 0.0]
var _worn: Array = []


func _init(k) -> void:
	K = k


func dress(on: Array) -> void:
	if on == _worn or K.P == null or DisplayServer.get_name() == "headless" and on.is_empty():
		return
	for n: Node3D in _hang:
		n.queue_free()
	_hang.clear()
	_worn = on.duplicate()
	var holder: Node3D = K.P.broom_node()
	var W = G.sys("world")
	if holder == null or W == null:
		return
	for i in on.size():
		var n := Node3D.new()
		n.name = "knot_" + str(on[i])
		n.position = PLACES[i]
		var string = Kit.new()
		string.cord(PackedVector3Array([Vector3.ZERO, Vector3(0, -STRINGS[i] * 0.5, 0.004), Vector3(0, -STRINGS[i], 0)]), 0.006, Color("e8d6ae"), 0, 4)
		var parts := [string.build(), Cords.mesh(on[i], K.tint(on[i]), HALF)]
		for j in 2:
			var m := MeshInstance3D.new()
			m.mesh = parts[j]
			m.material_override = W.details.material()
			m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			m.position.y = -(STRINGS[i] + HALF) if j else 0.0
			n.add_child(m)
		holder.add_child(n)
		_hang.append(n)
	K.P.tag_rider(holder)


func tug(id: String) -> void:
	var i := _worn.find(id)
	if i >= 0:
		_tug[i] = 1.0


## A pendulum: it lags behind when she speeds up, leans out of the turn, and comes to rest.
func update(dt: float, p) -> void:
	if _hang.is_empty() or not p.on_broom:
		return
	var b = p.broom
	var push := Vector2(clampf(b.acceleration * 0.05 + b.speed * 0.012, -0.7, 0.9), clampf(b.yaw_rate * 0.35, -0.7, 0.7))
	var h := minf(dt, 0.05)
	_rate += ((push - _swing) * 46.0 - _rate * 5.0) * h
	_swing += _rate * h
	for i in _hang.size():
		_tug[i] = maxf(0.0, _tug[i] - dt * 1.6)
		var j: float = _tug[i] * sin(_tug[i] * 26.0) * 0.5
		_hang[i].rotation = Vector3(_swing.x + j, sin(K.time * 1.3 + i * 2.0) * 0.3, _swing.y - b.bank + 0.05 * sin(K.time * 2.1 + i))
		_hang[i].scale = Vector3.ONE * (1.0 + 0.35 * _tug[i])
