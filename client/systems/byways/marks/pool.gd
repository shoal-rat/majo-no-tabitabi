extends "res://systems/byways/marks/piece.gd"
## pool — a hollow that has kept its water: {at (the deepest place), lift (m of water there), most (m, no wider than
## this)}. The water ends where the land comes up through it, whatever the land looks like there.

const RAYS := 32


func build() -> void:
	var W = G.sys("world")
	var at := Places.at(d.at) + Vector3(0, float(d.get("lift", 0.2)), 0)
	var most := float(d.get("most", 7.0))
	var shore: Array = []
	for i in RAYS:
		var a := TAU * i / RAYS
		var r := 1.0
		while W and r < most and W.height_at(at.x + sin(a) * r, at.z + cos(a) * r) < at.y:
			r += 0.25
		shore.append(r)
	add(Props.make("lotus_pool", shore), at)
