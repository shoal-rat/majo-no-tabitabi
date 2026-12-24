extends RefCounted
## bunch — flowers wrapped in a cloth, carried in the crook of the left arm. The forearm lies under the paper; the other hand
## rests on it for as long as nothing else asks for it (a gesture, a wand, the broom, a run). Flowers and hands follow the ribs
## of the frame that is drawn (skeleton_updated), so nothing hangs in the air before her.

## In the upper chest's frame (+x the bearer's left, +y up, +z the front): stems at the belt, blossoms at the left shoulder,
## clear of the face.
const AT := Vector3(0.05, -0.10, 0.19)
const LEAN := Vector3(0.25, 0.0, -0.87)
## the cloth (flowers_beats._make_bouquet): a cone of this half height, from the knot's radius to the rim's
const HALF := 0.17
const KNOT := 0.06
const RIM := 0.15
const EASE := 5.0          # 1/s, an arm taking its place
const HASTE := 2.6         # m/s: from here the free arm swings
## gestures of the head alone: the hand stays on the paper
const HEAD_ONLY := ["listen", "nod", "shake_head"]

var node: Node3D
var actor = null
var _xf := Transform3D(Basis.from_euler(LEAN, EULER_ORDER_XYZ), AT)
var _sk: Skeleton3D
var _bone := -1
var _rows := {}            # "L" | "R" → the pose layer's reach row (joint, socket, hold: in the chest's frame)
var _late: Array = []      # [actor, side, row]: arms on their way back


func _init(flowers: Node3D) -> void:
	node = flowers


## Every frame: who carries it (an Actor), or null.
func tick(who, dt: float) -> void:
	if who != null and (not is_instance_valid(who) or who.skeleton == null or not who.is_inside_tree()):
		who = null
	if actor != null and not is_instance_valid(actor):
		actor = null
		_sk = null
		_rows.clear()
	if not is_same(who, actor):
		_leave()
		if who != null:
			_take(who)
	for i in range(_late.size() - 1, -1, -1):
		var l: Array = _late[i]
		l[2].w = move_toward(l[2].w, 0.0, dt * EASE)
		if l[2].w <= 0.0 or not is_instance_valid(l[0]):
			if is_instance_valid(l[0]) and l[0].pose and is_same(l[0].reach[l[1]], l[2]):
				l[0].reach[l[1]] = null
			_late.remove_at(i)
	if actor == null or _bone < 0:
		node.visible = false
		return
	node.visible = true
	for side: String in _rows:
		var row: Dictionary = _rows[side]
		var on := side == "L" or _idle_hand()
		row.w = move_toward(row.w, 1.0 if on else 0.0, dt * EASE)
		# the slot of the pose layer is only ours while the hand is at the paper: a spell or a cup finds it free
		if actor.reach[side] == null and row.w > 0.0:
			actor.reach[side] = row
		elif is_same(actor.reach[side], row) and row.w <= 0.0:
			actor.reach[side] = null


func _idle_hand() -> bool:
	var p = actor.pose
	if actor.upper_state != "" and actor.upper_state not in HEAD_ONLY:
		return false
	if actor.busy or p.greeting or p._holding(0) or actor._move_v > HASTE:
		return false
	return p.passenger == null and (p.motion == null or p.motion.ride.brace < 0.01)


func _take(who) -> void:
	_sk = who.skeleton
	_bone = _sk.find_bone("J_Bip_C_UpperChest")
	if _bone < 0:
		_bone = _sk.find_bone("J_Bip_C_Chest")
	actor = who
	if _bone < 0:
		return
	if who.pose:
		# left: under the stems, fingers round to the right · right: on the front of the paper, fingers up along it
		_rows = {"L": _row(1.0, -0.06, Vector3(0.2, -0.55, 0.8), Vector3(-0.95, -0.1, 0.1)),
			"R": _row(-1.0, 0.02, Vector3(-0.55, 0.35, 0.75), Vector3(0.75, 0.55, 0.1))}
	_sk.skeleton_updated.connect(_follow)
	_follow()


## A palm on the cloth, `y` along the stems from the middle, on the side `out` looks to, its fingers along `along`.
func _row(left: float, y: float, out: Vector3, along: Vector3) -> Dictionary:
	var stems := _xf.basis.y
	var d := out.slide(stems).normalized()
	var x := along.slide(d).normalized() * left
	var r := lerpf(KNOT, RIM, clampf((y + HALF) / (2.0 * HALF), 0.0, 1.0))
	return {"w": 0.0, "target": Vector3.ZERO, "palm": Basis.IDENTITY, "joint": _bone, "socket": _xf.origin + stems * y + d * r,
		"hold": Basis(x, d, x.cross(d)), "grip": Vector3(0.075 * left, -0.022, 0.0), "curl": 0.42}


func _leave() -> void:
	if is_instance_valid(_sk) and _sk.skeleton_updated.is_connected(_follow):
		_sk.skeleton_updated.disconnect(_follow)
	if actor != null and is_instance_valid(actor) and actor.pose:
		for side: String in _rows:
			if is_same(actor.reach[side], _rows[side]):
				_late.append([actor, side, _rows[side]])
	_rows = {}
	_sk = null
	actor = null


func _follow() -> void:
	if is_instance_valid(_sk) and is_instance_valid(node) and _bone >= 0:
		node.global_transform = _sk.global_transform * _sk.get_bone_global_pose(_bone).orthonormalized() * _xf
