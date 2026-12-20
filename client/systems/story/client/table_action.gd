extends RefCounted
## A short, interruptible reach over a table. One track per piece of
## crockery. World time, line length and the dialogue skip key never
## have to wait for an animation or for one another.
const UP := Vector3.UP
const TEA := Vector3(-0.0565, -0.0155, -0.012)
const RIM := Vector3(0.076, 0.047, 0)
const SLIDE := Vector3(0.04, 0, 0.166)
var piece: Node3D
var rest := Transform3D.IDENTITY
var time := -1.0
var _kind := ""
var _side := "R"
var _actor: Actor
var _sk: Skeleton3D
var _wrist := -1
var _offset := Vector3.ZERO
var _hold := {"w": 0.0, "grip": Vector3.ZERO, "palm": Basis.IDENTITY, "target": Vector3.ZERO, "curl": 0.0}
var _carrying := false


func place(node: Node3D, at: Vector3) -> void:
	piece = node
	rest = Transform3D(Basis.IDENTITY, at)
	piece.transform = rest


## The father's and mother's handles face their right hand. The
## daughter's saucer is to her left, on the outside of the bench.
func start(actor, kind: String, handle := 1.0) -> bool:
	if not is_instance_valid(piece) or not actor is Actor or not actor.pose or actor.current != "sit":
		return false
	var side := "L" if kind == "sip" else "R"
	if actor.reach[side] != null or not actor.skeleton:
		return false
	var wrist: int = actor.skeleton.find_bone("J_Bip_" + side + "_Hand")
	if wrist < 0:
		return false
	_actor = actor
	_sk = actor.skeleton
	_wrist = wrist
	_kind = kind
	_side = side
	_offset = Vector3(RIM.x * handle, RIM.y, 0)
	_hold.grip = Vector3(-TEA.x, TEA.y, TEA.z) if side == "L" else TEA
	if kind == "slide":
		_hold.grip = Vector3(-0.114, -0.014, 0)
	_actor.reach[side] = _hold
	_sk.skeleton_updated.connect(_follow)
	time = 0.0
	tick(0.0)
	return true


func clear(reset := true) -> void:
	if is_instance_valid(_sk) and _sk.skeleton_updated.is_connected(_follow):
		_sk.skeleton_updated.disconnect(_follow)
	if is_instance_valid(_actor) and _actor.pose and is_same(_actor.reach[_side], _hold):
		_actor.reach[_side] = null
	if reset and is_instance_valid(piece):
		piece.transform = rest
	_actor = null
	_sk = null
	_carrying = false
	time = -1.0


func tick(dt: float) -> void:
	if time < 0.0:
		return
	if not is_instance_valid(_actor) or not is_instance_valid(_sk) or not is_instance_valid(piece) \
			or not _actor.is_visible_in_tree() or _actor.current != "sit" or not is_same(_actor.reach[_side], _hold):
		clear()
		return
	time += dt
	if _kind == "slide":
		_slide()
	else:
		_tea()


func _slide() -> void:
	var t := time
	var glide := smoothstep(0.39, 0.93, t)
	piece.position = rest.origin + SLIDE + Vector3(-0.074, 0, -0.337) * glide
	piece.rotation.y = -0.13 * glide
	# Lift over the rail, stop where the plate leaves the fingertips.
	# Let the last few centimetres of the slide coast on the linen.
	var hand := smoothstep(0.0, 0.34, t) * (1.0 - smoothstep(0.86, 1.26, t))
	var release := smoothstep(0.63, 0.91, t)
	var touch := piece.position + Vector3(0.051, 0.846, 0.155)
	touch.z = maxf(0.199, touch.z)
	touch.y += 0.101 * (1.0 - smoothstep(0.18, 0.38, t) + release)
	touch.z += 0.202 * (1.0 - smoothstep(0.13, 0.36, t) + release)
	_hold.target = piece.get_parent_node_3d().to_global(touch)
	_hold.palm = Basis(Vector3(0.10, 0.23, -1).normalized(), Vector3.UP, Vector3.RIGHT).orthonormalized()
	_hold.curl = 0.03
	_hold.w = hand
	if time >= 1.27:
		clear(false)


func _tea() -> void:
	var t := time
	var sip := _kind == "sip"
	var parent := piece.get_parent_node_3d()
	var take := smoothstep(0.0, 0.34, t)
	var lift := smoothstep(0.42, 0.91, t) * (1.0 - smoothstep(1.51, 2.03, t))
	var retreat := smoothstep(2.07, 2.41, t)
	var lean := 1.0 - smoothstep(0.19, 0.38, t) + smoothstep(2.06, 2.31, t)
	var up := smoothstep(0.39, 0.68, t) * (1.0 - smoothstep(1.81, 2.05, t))
	var tip := smoothstep(0.89, 1.16, t) * (1.0 - smoothstep(1.30, 1.54, t)) if sip else 0.0
	var seat := signf(rest.origin.z)
	var at := rest.origin
	var head = _actor.bone_pos("head")
	if not head is Vector3:
		clear()
		return
	var face: Vector3 = parent.to_local(head)
	if sip:
		var mouth := face + Vector3(0, -0.119, -0.145)
		at = at.lerp(mouth, lift)
		at.y += 0.029 * tip
		at.z -= 0.021 * tip
	else:
		at.x = lerpf(at.x, face.x + signf(at.x) * (0.201 if seat > 0.0 else 0.264), lift)
		at.y = lerpf(at.y, face.y - (0.105 if seat > 0.0 else 0.153), lift)
		at.z += seat * 0.068 * lift
	at.y += 0.046 * up + 0.139 * lean
	at.z += 0.142 * seat * lean
	var tilt := Basis(Vector3.RIGHT, 0.35 * tip)
	var knuckle := -1.0 if _side == "R" else 1.0
	_hold.palm = Basis(Vector3.RIGHT, -0.35 * tip) * Basis(Vector3.BACK * knuckle, Vector3.RIGHT * knuckle, UP)
	_hold.target = parent.to_global(at + tilt * _offset)
	_hold.w = take * (1.0 - retreat)
	_hold.curl = smoothstep(0.26, 0.431, t) * (1.0 - smoothstep(2.01, 2.15, t))
	_carrying = t > 0.39 and t < 2.05
	piece.transform = Transform3D(tilt, at) if _carrying else rest
	if t >= 2.42:
		clear()


## The final skin may be a little short of a distant target. During a
## lift the grip on the actual model wins. Keep the tea level.
func _follow() -> void:
	if not _carrying or not is_instance_valid(piece):
		return
	var hand := _sk.global_transform * _sk.get_bone_global_pose(_wrist)
	var actual: Vector3 = hand * (_hold.grip as Vector3)
	piece.global_position = actual - piece.global_basis * _offset
