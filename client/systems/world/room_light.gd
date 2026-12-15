extends "res://systems/world/atelier_mesh.gd"
## Soft local light on receivers that baked shadow maps cannot reach:
## shutters, pool of light at the grate, foot of the table, chair legs.
## All positions in the exported shell's metre space, never glued to camera.
const SHADE := Color("22172e")
const AMBER := Color("ffaf55")
const MATERIAL := preload("res://render/room_light.gdshader")
const FLOOR := 0.079


func patch(p: Vector3, right: Vector3, back: Vector3, strength: float, col := SHADE, window := false) -> void:
	var i := _p.size()
	var c := Color(col, strength)
	var v := 4.0 if window else 0.0
	point(p - right - back, U, c, -1, v - 1.0)
	point(p - right + back, U, c, -1, v + 1.0)
	point(p + right + back, U, c, 1, v + 1.0)
	point(p + right - back, U, c, 1, v - 1.0)
	_tri.append_array(PackedInt32Array([i, i + 2, i + 1, i, i + 3, i + 2]))


func _drop(x: float, z: float, w: float, d: float, power: float, col := SHADE, y := FLOOR) -> void:
	patch(Vector3(x, y, z), R * w, F * d, power, col)


func _legs(x: float, z: float, yaw: float, w: float, d: float, r: float) -> void:
	var basis := Basis(U, yaw)
	var p := Vector3(x, FLOOR, z)
	patch(p, basis.x * (w + 0.63), basis.z * (d + 0.58), 0.48)
	for a: float in [-1, 1]:
		for b: float in [-1, 1]:
			var foot := p + basis.x * w * a + basis.z * b * d
			patch(foot, R * r, F * r, 0.51)
			patch(foot + F * 0.15, R * 0.18, F * 0.41, 0.19)


func paint(i: int) -> ArrayMesh:
	var width: float = [7.75, 7.7, 8.0, 8.0][i]
	var depth := 8.0 if i < 2 else 10.5
	for s: float in [-1, 1]:
		# Two panes on the east wall and a quiet light inside the door.
		patch(Vector3(width - 2.92, FLOOR, depth * 0.64 * s + 0.73), F * 0.92,
			Vector3(-1.89, 0, 0.52), 0.215, Color("ffe6ac"), true)
		_drop(s * (width - 0.48), 0, 0.81, depth - 0.69, 0.42)
		_drop(s * 5.2, depth - 0.4, 2.9, 0.68, 0.51)
	_drop(0, -depth + 0.56, width - 0.41, 0.97, 0.5)
	_drop(-0.2, depth - 0.75, 2.66, 0.74, 0.085, Color("ffde98"))
	if i < 2:
		_drop(0, -5.69, 2.88, 2.05, 0.18, AMBER)
		_drop(-6.02, 1.5, 1.39, 2.85, 0.67)
		_drop(-4.42, -7.0, 2.66, 0.88, 0.63)
		for s: float in [-1, 1]:
			_drop(s * 6.56, -5.9, 0.76, 0.75, 0.65)
		if i == 0:
			_legs(0.2, -3.4, 0.0, 1.09, 0.445, 0.28)
			_legs(-1.45, -2.65, 0.63, 0.28, 0.25, 0.23)
			_legs(2.6, -4.2, -0.63, 0.378, 0.3375, 0.27)
			_drop(-0.38, -3.39, 0.65, 0.545, 0.19, AMBER, 0.924)
			_drop(0.13, -3.29, 0.79, 0.51, 0.54, SHADE, 0.926)
			_drop(-0.65, -3.33, 0.38, 0.39, 0.51, SHADE, 0.926)
			_drop(0.88, -3.56, 0.25, 0.25, 0.6, SHADE, 0.926)
		else:
			_legs(0, 0.6, 0, 0.85, 0.485, 0.28)
			_drop(-3.5, -2.8, 1.45, 1.41, 0.66)
			_drop(3.3, -2.5, 1.45, 1.41, 0.66)
			_drop(0, 0.67, 0.79, 0.51, 0.56, SHADE, 0.778)
	else:
		_legs(-4.5, 2.7, 0, 0.90, 0.56, 0.28)
		_legs(-5.1, 3.9, 0.2, 0.28, 0.25, 0.23)
		_drop(4.5, 4.31, 0.79, 0.51, 0.56, SHADE, 1.365)
		_drop(4.58, 4.32, 3.12, 1.69, 0.68)
		_drop(-6.7, 7.3, 0.84, 0.72, 0.64)
		for s: float in [-1, 1]:
			_drop(s * 4.52, -7.21, 1.42, 2.79, 0.67)
			_drop(s * 4.96, -2.7, 2.8, 0.59, 0.51)
	return build()
