extends Node
## ep3 road — day two after the grey sea (ep3-11 「雨前的路」): the walker with a bouquet on the plain under lead cloud.
## As she nears, the camera keeps only the bouquet sharp (a focus pull: near and far blur round the walker's arms,
## medium tier and up; not while somebody speaks); she may land beside the walker, who does not look up; the step ends
## only when she flies on.
## ep3-12 has no step of its own (its talks are locale overrides). Script docs/story/scripts/ep3-11.md. Part of the
## chapter stage (ep3_stage.gd).

const FLY_ON := 70.0           # m past the walker, on the broom
const FOCUS_R := 40.0          # the focus pull starts this close
const PASS := ["rain", "c_e3_flyon"]

var X       # the stage
var _attr: CameraAttributesPractical
var _attr_on := false
var _landed := false
var _flying_on := false
var _wt := -1.0                # the walker's own clock in c_e3_flyon (carried on from the trial's)


func _init(st) -> void:
	X = st
	name = "ep3_road"


func owns(_id: String) -> bool:
	return false


func play(_step: Dictionary, _ok: Callable) -> void:
	pass


func reset(k: String, _restore: bool) -> void:
	_landed = false
	_flying_on = false
	_wt = -1.0
	if not (k in PASS):
		_focus(false, 0.0, 0.0)


func tick(dt: float) -> void:
	var k: String = X.key
	if not (k in PASS):
		return
	var C = G.sys("cast")
	var n = C.get_npc("walker") if C else null
	var P = X.P()
	if n == null or n.anchor == null or P == null:
		_focus(false, 0.0, 0.0)
		return
	if k == "c_e3_flyon":
		_walk_on(C, n, dt)
	var arms: Vector3 = n.pos + Vector3(0, 1.15, 0)
	var d: float = X.flat(P.pos, n.pos)
	var cam = G.sys("camera")
	var c3: Camera3D = cam.get("cam") if cam else null
	# words have the lens to themselves: whoever speaks must not stand in the walker's blur
	if c3 and d < FOCUS_R and X.sea._q() >= 0.7 and G.mode != "talk":
		_focus(true, c3.global_position.distance_to(arms), 1.0 - d / FOCUS_R)
	else:
		_focus(false, 0.0, 0.0)
	if k != "c_e3_flyon" or G.mode != "play" or X.S.busy or X.done("e3_flyon"):
		return
	if not P.on_broom and d < 15.0 and not _landed:
		_landed = true
		_land_beside(P)
	elif P.on_broom and d > FLY_ON and not _flying_on:
		_flying_on = true
		_fly_on()


## The walker goes on along the trial's line (flowers_beats walks it only while the step is "rain"; its clock resets
## at the step change, so this carries on from where the walker stands).
func _walk_on(C, n, dt: float) -> void:
	var from: Vector3 = X.anchor("walker")
	var yaw: float = X.face("walker")
	var dir := Vector3(sin(yaw), 0.0, cos(yaw))
	if _wt < 0.0:
		_wt = maxf(0.0, (n.pos - from).dot(dir)) / 0.6
	_wt += dt
	var p: Vector3 = from + dir * minf(120.0, _wt * 0.6)
	p.y = X.height(p.x, p.z)
	C.walk_pose("walker", p, yaw)


func _fly_on() -> void:
	if await X.say("c_e3_flyon"):
		X.finish("e3_flyon")


func _land_beside(P) -> void:
	if await X.say("c_e3_walkerLand", {"still": true}) and X.key == "c_e3_flyon" and P and not P.on_broom:
		P.mount_broom()


## The focus pull: sharp at `at` m (the bouquet), soft nearer and further, eased in by k.
func _focus(on: bool, at: float, k: float) -> void:
	var cam = G.sys("camera")
	var c3: Camera3D = cam.get("cam") if cam else null
	if c3 == null:
		return
	if not on:
		if _attr_on:
			_attr_on = false
			if c3.attributes == _attr:
				c3.attributes = null
		return
	if _attr == null:
		_attr = CameraAttributesPractical.new()
		_attr.dof_blur_far_enabled = true
		_attr.dof_blur_near_enabled = true
	if not _attr_on:
		if c3.attributes != null and c3.attributes != _attr:
			return   # someone else's attributes: leave them be
		_attr_on = true
		c3.attributes = _attr
	_attr.dof_blur_far_distance = at + 1.2
	_attr.dof_blur_far_transition = 2.5
	_attr.dof_blur_near_distance = maxf(0.3, at - 1.2)
	_attr.dof_blur_near_transition = minf(1.5, at * 0.4)
	_attr.dof_blur_amount = 0.12 * clampf(k * 1.6, 0.0, 1.0)


func on_element(_el: String, _pos: Vector3, _r: float, _e) -> void:
	pass


func on_cast(_spell: String, _pos: Vector3, _dir: Vector3, _form: String) -> void:
	pass
