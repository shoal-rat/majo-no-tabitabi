extends RefCounted
## The moment after the name. The quest grants and saves the outfit
## normally. This optional reaction owns only a glance and one hand.
const FASTEN := 0.74
const SPAN := 1.32
const PIN := Vector3(0.084, 1.161, 0.1232)
var actor: Actor
var _framed := false
var _touch := {}
var _look := Vector3.INF
var _t := 0.0
var _joint := -1
var _socket := Vector3.ZERO
var _shown := false


## traveller_coat carries the open star in the switch joint's skin.
## Convert the bezel centre in bind space only once on changing coats.
func centre() -> Vector3:
	var sk: Skeleton3D = actor.skeleton
	return sk.global_transform * (sk.get_bone_global_pose(_joint) * _socket)


func begin(b) -> void:
	var p = b.P()
	var cam = G.sys("camera")
	var inp = G.sys("input")
	if actor:
		clear()
	if not p or not p.grounded or p.on_broom or p.speed > 0.32 or not p.actor or not p.actor.pose \
			or not cam or not cam.cam or cam.cinematic_active or G.mode != "play" or p.actor.reach.R != null:
		_announce()
		return
	if inp and (inp.held("forward") or inp.held("back") or inp.held("left") or inp.held("right")):
		_announce()
		return
	if not prepare(p.actor):
		_announce()
		return
	var pin := centre()
	var axes := actor.skeleton.global_basis.orthonormalized()
	var aim := pin + axes * Vector3(-0.037, 0.037, 0.004)
	var up := pin + axes * Vector3(-0.045, 0.128, -0.05)
	for angle in [0.32, 0.67, -0.53]:
		var eye := pin + axes * Vector3(sin(angle), 0.135, cos(angle)) * 1.27
		cam.glance({"aim": aim, "eye": eye, "fov": 30.0, "pair": true}, up, SPAN)
		if cam.showing_pair:
			break
	if not cam.showing_pair:
		clear()
		_announce()
		return
	# On the return cut keep the teacher just to the side of the hat.
	b.frame_exit(b.place("c_e1_walk1") + Vector3(-1.55, 0, 0), -0.202)
	_framed = true


## The gesture also works in isolation, independent of the camera,
## elapsed story time, sound and the quest grant.
func prepare(pupil: Actor) -> bool:
	if not pupil.skeleton or not pupil.pose:
		return false
	var sk := pupil.skeleton
	_joint = sk.find_bone("Journey_Brooch")
	if _joint < 0:
		return false
	_socket = sk.get_bone_global_rest(_joint).affine_inverse() * PIN
	actor = pupil
	_t = 0.0
	_shown = false
	var pin := centre()
	var axes := sk.global_basis.orthonormalized()
	_touch = {"joint": _joint, "socket": _socket, "offset": Vector3.ZERO, "target": pin, "centre": pin,
		"w": 0.0, "grip": Vector3(-0.090, -0.008, 0), "palm": Basis.IDENTITY, "curl": 0.098,
		"pole": Vector3(-0.64, -0.83, 0.61), "arc": Vector3(-0.063, 0.0, 0.095)}
	actor.pose.lapel = _touch
	_look = pin + axes * Vector3(-0.039, -0.042, 0.20)
	actor.pose.attend(_look, false)
	return true


func tick(b, dt: float) -> void:
	if _touch.is_empty():
		return
	var cam = G.sys("camera")
	var p = b.P()
	if not is_instance_valid(actor) or not p or p.actor != actor or not cam or not cam.showing_pair \
			or not is_same(actor.pose.lapel, _touch) or actor.reach.R != null or p.speed > 0.4 or p.on_broom or not p.grounded \
			or b.key != "c_e1_walkBack" or G.mode != "play":
		clear()
		if b.key == "c_e1_walkBack":
			_announce()
		return
	gesture(dt)
	if not _shown and _t >= FASTEN:
		_shine(_touch.centre)
		_shown = true
		actor.set_expression("fun", 0.48, 4.2)


func gesture(dt: float) -> void:
	_t += dt
	var bend := smoothstep(0.025, 0.48, _t) * (1.0 - smoothstep(1.09, 1.52, _t))
	actor.pose.partner_lean = Vector3(0.009, -0.022, 0.168) * bend
	var press := smoothstep(0.37, FASTEN, _t) * (1.0 - smoothstep(1.02, 1.34, _t))
	var sweep := smoothstep(0.08, 0.69, _t) * (1.0 - smoothstep(1.17, 1.81, _t))
	var arc := 4.0 * sweep * (1.0 - sweep)
	var x := Vector3(-0.94, -0.31, -0.135).normalized()
	var y := Vector3(0.22, 0.06, 1).slide(x).normalized()
	_touch.palm = Basis(x, y, x.cross(y))
	var offset := Vector3(-0.105, -0.130, 0.086).lerp(Vector3(-0.018, -0.051, 0.032), sweep)
	offset += Vector3(-0.026 * arc, 0.008 * press, 0.038 * arc - 0.012 * press)
	_touch.offset = offset
	_touch.w = sweep
	if _t > 1.30 and actor.pose.attention == _look:
		actor.pose.end_line()


func _shine(pin: Vector3) -> void:
	var sound = G.sys("audio")
	if sound:
		sound.sfx("star_clasp")
	var combat = G.sys("combat")
	if combat and combat.fx:
		var at: Vector3 = pin + actor.skeleton.global_basis * Vector3(0.012, 0.016, 0.006)
		combat.fx.starburst(at, {"radius": 0.072, "dur": 0.29, "color": Color("fff0b5")})


func _announce() -> void:
	var ui = G.sys("ui")
	if ui:
		ui.banner(G.t("story.ui.title"), G.t("story.ui.badge"))


func clear() -> void:
	if is_instance_valid(actor) and actor.pose:
		actor.pose.partner_lean = Vector3.ZERO
		if is_same(actor.pose.lapel, _touch):
			actor.pose.lapel = {}
		if actor.pose.attention == _look:
			actor.pose.end_line()
		if _shown:
			actor.set_expression("fun", 0.0, 4.5)
	var cam = G.sys("camera")
	if _framed and cam and cam.showing_pair:
		cam.end_glance()
	_framed = false
	actor = null
	_touch = {}
