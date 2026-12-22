extends "res://systems/byways/objective.gd"
## restore — something broken, faded or fallen made whole by the rewind: {kind, at, h = 1.2, r = 0.8, prop?}. The thing is
## offered to her rewind like a broken wall; when she takes it back this is done (an event craft:restored of `kind`).

var _rec
var _node: Node3D


func enter(_restore: bool) -> void:
	var C = G.sys("craft")
	var p := place("at")
	if d.has("prop"):
		_node = Props.make(str(d.prop))
		holder().add_child(_node)
		_node.global_position = p + Vector3(0, num("lift", 0.0), 0)
		_node.rotation.y = Places.yaw(d.at, num("face", 0.0))
	if C and C.get("rewind"):
		_rec = C.rewind.offer("byway_" + str(d.kind), p, num("r", 0.8), num("h", 1.2))


func on_event(name: String, e: Dictionary) -> void:
	if name == "craft:restored" and _rec != null and is_same(e.get("rec"), _rec):
		run.settle(self)


func exit(_how: String) -> void:
	var C = G.sys("craft")
	if C and _rec != null and C.get("rewind"):
		C.rewind.withdraw(_rec)
	_rec = null


func targets() -> Array:
	return [place("at")]
