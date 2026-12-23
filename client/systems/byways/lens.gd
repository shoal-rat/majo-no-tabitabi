extends RefCounted
## lens — a close look at something: the camera glides to it while she steps aside and stands there. on() returns false when
## a talk or a shot already has the camera; asked() is true once she wants to go (a step, a jump, and the key unless it has
## something else to do there).

static var _open := false
static var _age := 0.0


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
	P.set_control(false)
	if cam:
		cam.cinematic(eye, look, dur)
	return true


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
