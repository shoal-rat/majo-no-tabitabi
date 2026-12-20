extends RefCounted
## The mission can succeed even when a stick is all that renders. Exercise
## the visible prop as well as both ways to recover the loose head.
const Pin := preload("res://systems/story/client/pinwheel.gd")
const Route := preload("res://tests/story/route.gd")
const Lesson := preload("res://tests/test_story_x_ep1.gd")
const Stage := preload("res://systems/story/client/ep1_stage.gd")
const ID := "c_e1_pinwheel"

var _pin
var _n := 0
var _socket := 0.0
var _knuckle := 0.0
var _tilt := 1.0


func _sample() -> void:
	# The child can stay in view after returning the toy to storage.
	if not _pin.stick.visible:
		return
	var sk: Skeleton3D = _pin._sk
	var h := sk.global_transform * sk.get_bone_global_pose(_pin._wrist)
	var grip := h * Pin.STICK
	var stem: Transform3D = _pin.stick.global_transform
	_socket = maxf(_socket, grip.distance_to(stem * (Vector3.DOWN * Pin.SPAN)))
	# Knuckle distance is measured to the short handle.
	var mid := sk.find_bone("J_Bip_R_Middle2")
	if mid >= 0:
		var b := sk.global_transform * sk.get_bone_global_pose(mid).origin
		_knuckle = maxf(_knuckle, (b - grip).slide(stem.basis.y).length())
	_tilt = minf(_tilt, stem.basis.y.y)
	_n += 1


class Alley:
	var drop := 0.0
	var wall := false
	var slope := false

	func ray(a: Vector3, b: Vector3, _from_inside: bool) -> Dictionary:
		if a.y > b.y:
			var normal := Vector3.RIGHT if slope else Vector3.UP
			if drop < b.y or drop > a.y:
				return {}
			return {"position": Vector3(b.x, drop, b.z), "normal": normal}
		return {"position": a} if wall and b.z > 1.7 else {}


func run(t) -> void:
	var alley := Alley.new()
	var aim := Vector3.BACK * 3.2
	t.eq(Pin.reachable(alley, Vector3.ZERO, aim), aim, "street on the other side of a gust")
	alley.wall = true
	t.ok(not Pin.reachable(alley, Vector3.ZERO, aim).is_finite(), "no paper thrown through a door")
	alley.wall = false
	alley.slope = true
	t.ok(not Pin.reachable(alley, Vector3.ZERO, aim).is_finite(), "avoid wall-shaped ground")
	alley.slope = false
	alley.drop = -4
	t.ok(not Pin.reachable(alley, Vector3.ZERO, aim).is_finite(), "avoid the edge of a drop")
	await t.boot()
	var r = Route.new(t)
	await r.sv.flow.start_journey("new")
	await r.f(10)
	r.Q.debug_skip_to("apprentice", ID)
	var B = Stage.of(r.S)
	var aim_at: Vector3 = r.S.target(r.S.current())
	await r.place(aim_at + Vector3.FORWARD * 1.65)
	await r.f(22)
	_pin = B.props._pin
	t.ok(_pin.head.visible and _pin.stick.visible, "whole pinwheel at the street corner")
	var sk: Skeleton3D = _pin._sk
	if not sk:
		t.fail("missing grip skeleton")
		return
	sk.skeleton_updated.connect(_sample)
	var live: bool = await Lesson._start(r, ID, Lesson._task_on(r, "wind"), Vector3.FORWARD * 1.65)
	if live:
		await _lesson(r, B)
	if is_instance_valid(sk) and sk.skeleton_updated.is_connected(_sample):
		sk.skeleton_updated.disconnect(_sample)
	print("[paper] frames ", _n, " grip error ", _socket, " knuckle ", _knuckle, " up ", _tilt)
	t.ok(_n >= 15 and _socket < 0.004 and _tilt > 0.95, "rod stays in the raised palm while talking")
	t.ok(_knuckle > 0.001 and _knuckle < 0.033, "fingers curled round the rod")
	r.inp.sim_release_all()
	await r.sv.flow.start_journey("new")
	await r.f(4)
	r.sv.started = false
	_pin = null


func _lesson(r, B) -> void:
	var wheel: Vector3 = B.props.at("pinwheel")
	var anchor: Vector3 = _pin._foot
	await Lesson._gust(r, Lesson._flat_from(wheel, r.P.pos, 1.42), wheel)
	var dropped: bool = await r.until(func(): return _pin.loose and _pin.fly < 0.0, 3.0)
	r.ok(dropped and _pin.sparkle.visible, "mark the fallen paper, not the stick")
	if not dropped:
		return
	r.ok(_pin.head.global_position.distance_to(_pin.landing) < 0.002, "the interact matches the visible landing")
	r.eq(r.Q.targets("apprentice"), [_pin.landing], "the quest pin moves away from the child")
	r.eq(r.Q.tracker().objective, r.g.t("story.ep1.task.pinLost"), "tell her that the paper came off")
	await r.place(anchor + Vector3.FORWARD * 1.25)
	await r.until(func(): return _pin.floor_time > Pin.RECALL + 0.2, Pin.RECALL + 1.0)
	r.eq(r.Q.tracker().objective, r.g.t("story.ep1.task.pinRecall"), "offer a rescue at the handle")
	var it = r.g.sys("interact").current
	r.ok(it != null and it.prompt.call() == r.g.t("story.prompt.c_e1_recall"), "the fallback is reachable at the child")
	if it == null:
		return
	r.inp.sim_tap("interact")
	await Lesson._settle(r, ID, "wind")
	r.ok(not _pin.loose and not _pin.sparkle.visible and _pin.head.global_position.distance_to(_pin._hub()) < 0.003, "paper restored to the axle")
	r.eq(r.Q.tracker().objective, r.g.t("story.ep1.task.pinRange"), "a second try has distance guidance")
	wheel = B.props.at("pinwheel")
	await Lesson._gust(r, Lesson._flat_from(wheel, r.P.pos, 4.5), wheel)
	var first: float = _pin.spin
	var initial: Basis = _pin.head.global_basis
	await r.f(6)
	r.ok(absf(angle_difference(first, _pin.spin)) > 0.21, "the hub keeps the integrated angle")
	r.ok(absf(initial.x.dot(_pin.head.global_basis.x) - 1.0) > 0.02, "actual coloured blade turns between frames")
	await r.read(func(): return r.step() != ID)
	r.eq(r.step(), "c_e1_dinner", "normal wind advances the scene")
	await r.f(4)
	r.ok(not _pin.stick.visible and _pin._sk == null, "release the child's fingers on leaving")
