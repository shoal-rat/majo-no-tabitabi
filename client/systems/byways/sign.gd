extends RefCounted
## sign — how somebody with a word for her shows it: a folded slip of paper on a red thread hanging in the air beside
## their shoulder, turning with the wind. It is there only while the offer is open, and it is small: no arrow, no light.

const Props := preload("res://systems/byways/props.gd")
const REACH := 70.0

var B
var _root: Node3D
var _slips: Dictionary = {}     # person → Node3D
var _look := 0.0


func _init(byways, root: Node3D) -> void:
	B = byways
	_root = root


func _survey() -> void:
	for who in _slips.keys():
		if not _wanted(who):
			_slips[who].queue_free()
			_slips.erase(who)
	for id in B._open:
		var who := str(B.quests[id].giver)
		if B._open[id] == "open" and not _slips.has(who) and _wanted(who):
			var n: Node3D = Props.slip()
			_root.add_child(n)
			_slips[who] = n


func update(dt: float, t: float) -> void:
	_look -= dt
	if _look <= 0.0:
		_look = 0.25
		_survey()
	for who in _slips:
		var n = B.people.npcs.get_npc(who)
		var y: float = n.cur_yaw
		var at: Vector3 = n.pos + Vector3(cos(y) * 0.42, 1.62 + 0.03 * sin(t * 1.3), -sin(y) * 0.42)
		_slips[who].global_position = at
		_slips[who].rotation = Vector3(0.0, y + 0.5 * sin(t * 0.7), 0.10 * sin(t * 1.9))


func _wanted(who: String) -> bool:
	if not B.people.npcs.is_present(who) or B.talking:
		return false
	for id in B._open:
		if str(B.quests[id].giver) == who and B._open[id] == "open":
			var P = G.sys("player")
			return P != null and P.pos.distance_to(B.people.npcs.get_npc(who).pos) < REACH
	return false
