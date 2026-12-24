extends RefCounted
## lens — a close look at something: the camera glides to it while she steps aside and stands there. on() returns false when
## a talk or a shot already has the camera; along() moves it on; asked() is true once she wants to go (a step, a jump, and
## the key unless it has something else to do there). It closes by itself when she is no longer where she stood (byways._process).

const STRAY := 12.0            # m
static var _open := false
static var _age := 0.0
static var _at := Vector3.ZERO


static func on(eye: Vector3, look: Vector3, stand: Vector3, dur := 0.8) -> bool:
	var P = G.sys("player")
	var cam = G.sys("camera")
	if _open or P == null or G.mode != "play":
		return false
	_open = true
	_age = 0.0
	if stand != Vector3.INF:
		P.teleport(stand + Vector3(0, 0.05, 0), false)
		P.yaw = atan2(look.x - stand.x, look.z - stand.z)
	_at = P.pos
	P.set_control(false)
	if cam:
		cam.cinematic(eye, look, dur)
	return true


## The open lens goes along with something that moves.
static func along(eye: Vector3, look: Vector3) -> void:
	var cam = G.sys("camera")
	var c = cam.get("_cine") if cam and _open else null
	if c is Dictionary and c.has("to_pos"):
		c.to_pos = eye
		c.to_look = look


static func asked(dt: float, key := true) -> bool:
	_age += dt
	var I = G.sys("input")
	if not _open or I == null or _age < 0.45:
		return false
	return key and I.pressed("interact") or I.pressed("jump") or I.pressed("broom") or absf(I.move_x) + absf(I.move_y) > 0.5


static func off() -> void:
	if not _open:
		return
	_open = false
	var P = G.sys("player")
	var cam = G.sys("camera")
	if P:
		P.set_control(true)
	if cam:
		cam.release()


static func open() -> bool:
	return _open


static func strayed(p: Vector3) -> bool:
	return _open and p.distance_squared_to(_at) > STRAY * STRAY
