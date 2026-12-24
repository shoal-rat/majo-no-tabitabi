extends "res://systems/byways/objective.gd"
## cross — over what she has built on her own two feet, something in both arms: {a, b (from edge to edge), prop (fn; arg?),
## past = 2.2 (m beyond b), air, wet (texts: she went round by the air · it fell in), tired = 5, var?}. It counts from the
## near edge to the far one without the broom. What falls into the river is gone, the next one waits where she started;
## after `tired` baths nobody asks for more. var = how many got wet.

const CHEST := "J_Bip_C_UpperChest"
const HELD_AT := Vector3(0.0, -0.10, 0.27)      # in front of her chest
const PALM := 0.15                              # m from its middle to each hand

var _node: Node3D
var _foot := false              # on her way over, by foot since the near edge
var _told := false              # she knows that flying does not count
var _bone := -1
var _hands := {"R": {"w": 0.0, "target": Vector3.ZERO}, "L": {"w": 0.0, "target": Vector3.ZERO}}


func enter(restore: bool) -> void:
	_foot = restore             # loaded half way over: her steps so far were on foot
	if not st.has("have"):
		st["have"] = true
	_node = Props.make(str(d.prop), d.get("arg"))
	holder().add_child(_node)
	_node.visible = false


func tick(_dt: float, near: bool) -> int:
	if not near:
		_carry(false)
		return 0
	var P = pl()
	var a := place("a")
	var b := place("b")
	var u := Vector3(b.x - a.x, 0.0, b.z - a.z)
	var gap := u.length()
	u /= gap
	var v: Vector3 = P.pos - a
	var k := v.dot(u)
	var on_deck: bool = absf(v.dot(u.cross(Vector3.UP))) < 2.3 and absf(P.pos.y - lerpf(a.y, b.y, clampf(k / gap, 0.0, 1.0))) < 1.4 and not P.on_broom
	var start := on_deck and k > -12.0 and k < 0.4
	if start:
		_foot = true
		_told = false
		if not st.have:
			store("have", true)
			B.sfx("cloth_rustle", {"vol": 0.8})
	elif st.have and (P.state == "swim" or P.pos.y < G.sys("world").water_level_at(P.pos.x, P.pos.z) - 0.2):
		return _lose(P.pos)
	elif P.on_broom:
		_foot = false
	_carry(st.have)
	if st.have and on_deck and k > gap + num("past", 2.2):
		if _foot:
			give(float(st.get("wet", 0)))
			return 1
		if not _told:
			_told = true
			B.note(str(d.air), run)
	return 0


## It goes under or it floats, either way it is the river's now.
func _lose(p: Vector3) -> int:
	store("have", false)
	store("wet", int(st.get("wet", 0)) + 1)
	_foot = false
	_carry(false)
	B.sfx("splash", {"pos": p, "vol": 0.7, "pitch": 1.3})
	if int(st.wet) >= int(num("tired", 5.0)):
		give(float(st.wet))
		return 1
	B.note(str(d.wet), run)
	miss()
	return 0


## In both arms, before her chest; the hands lie on its two sides. On the broom they have other things to hold.
func _carry(on: bool) -> void:
	var P = pl()
	var rig = P.actor if P else null
	var sk: Skeleton3D = rig.skeleton if on and rig and rig.is_inside_tree() and not P.on_broom else null
	if sk and _bone < 0:
		_bone = sk.find_bone(CHEST)
	_node.visible = sk != null and _bone >= 0
	if not _node.visible:
		_let_go(rig)
		return
	var chest := sk.global_transform * sk.get_bone_global_pose(_bone)
	var yaw := Basis(Vector3.UP, P.yaw)
	var at := chest.origin + yaw * HELD_AT
	_node.global_transform = Transform3D(yaw * Basis(Vector3.UP, PI * 0.5), at)
	if rig.reach.is_empty():
		_let_go(rig)
		return
	for side in _hands:
		var h: Dictionary = _hands[side]
		if rig.reach[side] == null:
			rig.reach[side] = h
		h.w = 1.0
		h.target = at + yaw * Vector3(PALM if side == "L" else -PALM, 0.02, -0.02)


func _let_go(rig) -> void:
	if rig == null or not is_instance_valid(rig):
		return
	for side in _hands:
		if rig.reach.get(side) != null and is_same(rig.reach[side], _hands[side]):
			rig.reach[side] = null


func exit(_how: String) -> void:
	var P = pl()
	_let_go(P.actor if P else null)


func targets() -> Array:
	return [place("b") if st.get("have", true) else place("a")]
