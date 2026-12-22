extends "res://systems/byways/marks/piece.gd"
## footbridge — timber somebody can walk on: {fn = "footbridge" | "landing", at, face, span, tilt?, cloth?, lamps?}. The
## solid under it follows the boards. Its lanterns burn from dusk to dawn.

var _lamps: Array = []
var _t := 0.0


func build() -> void:
	var at := Places.at(d.at)
	var span := float(d.get("span", 2.4))
	var long := str(d.get("fn", "footbridge")) == "footbridge"
	var n: Node3D = Props.make("footbridge", span) if long else Props.make("landing", Color(str(d.get("cloth", "#4f7f9b"))))
	add(n, at, Places.yaw(d.at, float(d.get("face", 0.0))))
	n.rotation.x = float(d.get("tilt", 0.0))
	var b := StaticBody3D.new()
	b.collision_layer = 1
	b.collision_mask = 0
	b.set_meta("surface", "wood")
	n.add_child(b)
	var m := 6 if long else 1
	for i in m:
		var cs := CollisionShape3D.new()
		var box := BoxShape3D.new()
		var t0 := float(i) / m
		var t1 := float(i + 1) / m
		if long:
			var y0 := 0.34 * sin(t0 * PI)
			var y1 := 0.34 * sin(t1 * PI)
			box.size = Vector3(1.75, 0.16, span / m + 0.03)
			cs.position = Vector3(0, (y0 + y1) * 0.5 - 0.08, (t0 + t1) * 0.5 * span)
			cs.rotation.x = -atan2(y1 - y0, span / m)
		else:
			box.size = Vector3(2.5, 0.16, 2.6)
			cs.position = Vector3(0, -0.08, 0)
		cs.shape = box
		b.add_child(cs)
	for c in n.get_children():
		if str(c.name).begins_with("Lantern"):
			_lamps.append(c)
			c.visible = d.get("lamps", true)
	_burn()


func _burn() -> void:
	var x := night() if d.get("lamps", true) else 0.0
	for i in _lamps.size():
		Props.set_flame(_lamps[i], x, B.time * 0.9 + i * 2.0)


func tick(dt: float) -> void:
	_t -= dt
	if night() > 0.01 or _t <= 0.0:
		_t = 1.0
		_burn()
