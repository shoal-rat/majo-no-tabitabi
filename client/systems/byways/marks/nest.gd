extends "res://systems/byways/marks/piece.gd"
## nest — the magpie's household on the slates: {at, face, cups = n (thimbles; < 0: walnut shells; 0: none), later? (cups
## there from the second day on)}. The owner is at home by day, looks at whoever comes and bows when they come near.

const Beasts := preload("res://systems/byways/props_beasts.gd")
const BOW := 7.0

var _nest: Node3D
var _bird: Node3D
var _cups := 99
var _t := 0.0


func build() -> void:
	_bird = add(Props.make("magpie"), Places.at(d.at) + Vector3(0.55, 0.12, -0.42))
	_lay()


func _lay() -> void:
	var n := int(d.get("later", d.get("cups", 0))) if B.clock() - float(rec.get("t", 0.0)) > B.DAY else int(d.get("cups", 0))
	if n == _cups:
		return
	_cups = n
	if _nest:
		_nest.queue_free()
	_nest = add(Props.make("nest", n), Places.at(d.at), float(d.get("face", 0.0)))


func tick(dt: float) -> void:
	_t -= dt
	if _t <= 0.0:
		_t = 4.0
		_bird.visible = night() < 0.4
		if not B.people._watched(Places.at(d.at)):
			_lay()
	if not _bird.visible:
		return
	var P = G.sys("player")
	var p := _bird.global_position
	var gap: float = p.distance_to(P.pos)
	if gap > 40.0:
		return
	Beasts.set_bird(_bird, 0.0, true)
	_bird.rotation.y = lerp_angle(_bird.rotation.y, atan2(P.pos.x - p.x, P.pos.z - p.z), 1.0 - exp(-dt * 3.0))
	_bird.rotation.x = lerpf(_bird.rotation.x, 0.6 * maxf(0.0, sin(B.time * 2.3)) if gap < BOW else 0.0, 1.0 - exp(-dt * 8.0))
