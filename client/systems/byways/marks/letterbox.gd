extends "res://systems/byways/marks/piece.gd"
## letterbox — the red box by the west road (mail.gd knows what is in it): the flag stands while a letter waits.

var _flag: Node3D
var _t := 0.0
var _n := 0


func build() -> void:
	var at := Places.at(d.at)
	var n := add(Props.make("letterbox"), at, Places.yaw(d.at, float(d.get("face", 0.0))))
	_flag = n.get_node("Flag")
	Props.WP.collider(root, at, 0.24, at.y - 0.3, at.y + 1.6, id)
	hot(at + Vector3(0, 1.1, 0), "letters", func(): B.mail.read(), {"enabled": func(): return B.can_talk() and _n > 0})


func tick(dt: float) -> void:
	_t -= dt
	if _t <= 0.0:
		_t = 1.0
		_n = B.mail.waiting().size()
	_flag.rotation.x = lerpf(_flag.rotation.x, 0.0 if _n > 0 else PI * 0.5, 1.0 - exp(-dt * 4.0))
