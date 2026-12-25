extends "res://systems/byways/marks/piece.gd"
## shade — the shadow of somebody who will not show himself: {at, face (away from the light), of: mark (its mirror: no light, no shadow),
## as: "child" (on a bed sheet with the light behind it: he waves, jumps, sways) | "puppets" (hands on a blind: a bird, a hare, a dog)}.

const Sun := preload("res://systems/byways/props_sun.gd")

var _n: Node3D
var _t := 0.0
var _k := 0.0


func build() -> void:
	var at := Places.at(d.at)
	_n = add(Props.make("child_shadow" if str(d.get("as", "child")) == "child" else "puppet_blind"), at, Places.yaw(d.at, float(d.get("face", 0.0))))
	_n.visible = false


func tick(dt: float) -> void:
	_t += dt
	var m = B.marks.piece(str(d.of), "mirror")
	_k = move_toward(_k, 1.0 if m and m.k > 0.6 else 0.0, dt * 0.7)
	_n.visible = _k > 0.02
	if _n.visible:
		if str(d.get("as", "child")) == "child":
			Sun.set_child(_n, _t, _k)
		else:
			Sun.set_puppets(_n, _t, _k)
