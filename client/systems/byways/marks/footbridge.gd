extends "res://systems/byways/marks/piece.gd"
## footbridge — timber somebody can walk on: {fn = "footbridge" (span: metres along local z) | "quay" (len, cloth), at (y =
## its deck), face, tilt?, lamps?}. The solid under it follows the boards. Lanterns on it burn from dusk to dawn.

var _lamps: Array = []
var _t := 0.0


func build() -> void:
	var at := Places.at(d.at)
	var long := str(d.get("fn", "footbridge")) == "footbridge"
	var span := float(d.get("span", 9.0))
	var n: Node3D = Props.make("footbridge", span) if long else Props.make("quay", {"len": float(d.get("len", 12.5)), "cloth": str(d.get("cloth", "#4f7f9b"))})
	add(n, at, Places.yaw(d.at, float(d.get("face", 0.0))))
	n.rotation.x = float(d.get("tilt", 0.0))
	var b := StaticBody3D.new()
	b.collision_layer = 1
	b.collision_mask = 0
	b.set_meta("surface", "wood")
	n.add_child(b)
	if long:
		for i in 6:
			var y0 := 0.34 * sin(i / 6.0 * PI)
			var y1 := 0.34 * sin((i + 1) / 6.0 * PI)
			_board(b, Vector3(1.75, 0.16, span / 6.0 + 0.03), Vector3(0, (y0 + y1) * 0.5 - 0.08, (i + 0.5) / 6.0 * span), -atan2(y1 - y0, span / 6.0))
	else:
		var l := float(d.get("len", 12.5))
		_board(b, Vector3(3.0, 0.20, l), Vector3(0, -0.10, -l * 0.5), 0.0)
	for c in n.get_children():
		if str(c.name).begins_with("Lantern"):
			_lamps.append(c)
			c.visible = d.get("lamps", true)
	_burn()


func _board(b: StaticBody3D, size: Vector3, at: Vector3, pitch: float) -> void:
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	cs.shape = box
	cs.position = at
	cs.rotation.x = pitch
	b.add_child(cs)


func _burn() -> void:
	var x := night() if d.get("lamps", true) else 0.0
	for i in _lamps.size():
		Props.set_flame(_lamps[i], x, B.time * 0.9 + i * 2.0)


func tick(dt: float) -> void:
	_t -= dt
	if night() > 0.01 or _t <= 0.0:
		_t = 1.0
		_burn()
