extends "res://tools/trailer/shot.gd"
## b14 · bar 14 · the practice exam (quest `mages`, step `c_e2_mock`, over the practice field at c_e2_mockSky, morning):
## Saya and the three roof children ride round the field; she banks in behind a child and blows them off the broom with
## a wind cast: the child tumbles, calls the broom back before the grass and drops to sit out at the fence. The camera
## flies wide alongside her, banking with her.

const L := preload("res://tools/trailer/shots/b_lib.gd")
var lib = L.new()
const KID := "e2KidB"
const CAST_T := 1.1
var c := Vector3.ZERO
var _away := 99.0


func _init() -> void:
	seconds = 4.0
	handles = 0.5
	dialogue = false
	preroll = 1.0
	args = {"quality": "ultra", "hour": "9.5", "god": "1"}


func setup(R) -> void:
	await R.story("mages", "c_e2_mock")
	R.weather({"cover": 0.3, "rain": 0.0})
	c = lib.anchor(R, "c_e2_mockSky")
	await lib.start(R, func(): return not lib.talking(R) and R.P.on_broom)
	# up among them, a few lengths behind the child
	var k = lib.npc(KID)
	if k is Vector3:
		var to_c := Vector3(c.x - k.x, 0, c.z - k.z).normalized()
		var p: Vector3 = (k as Vector3) - to_c.rotated(Vector3.UP, PI / 2.0) * 14.0 + Vector3(0, 1.0, 0)
		R.P.teleport(p, false)
		R.P.yaw = atan2(k.x - p.x, k.z - p.z)
		R.P.broom.heading = R.P.yaw
		R.P.broom.course = R.P.yaw
		R.P.broom.speed = 8.0
		R.cam.set_behind(R.P.yaw)
	await R.frames(5)
	R.note("field %s, kid %s, she %s, riders %s %s %s" % [c, str(lib.npc(KID)), R.P.pos, str(lib.npc("saya")),
		str(lib.npc("e2KidA")), str(lib.npc("e2KidC"))])


func drive(R, t: float) -> void:
	lib.tick(R)
	if t < CAST_T + 0.3:
		lib.follow(R, KID, 0.25, 8.0)
	else:
		# past the knock: a level bank away over the field
		if _away > 50.0:
			_away = float(R.P.broom.course)
		R.steer(_away + (t - CAST_T - 0.3) * 0.35, -0.2)
		R.move(0.0, 1.0 if float(R.P.broom.speed) < 11.0 else 0.0)
		R.hold("jump", false)
		R.hold("descend", false)
	if absf(t - CAST_T) < 0.5 / 60.0:
		lib.cast(R, "wind", func(): return lib.npc(KID) if lib.npc(KID) is Vector3 else R.P.pos + Vector3(0, 0, 5))
	if absf(fmod(t + 10.0, 0.5)) < 0.5 / 60.0:
		R.note("kid %s she %s v %.1f" % [str(lib.npc(KID)), R.P.pos, float(R.P.broom.speed)])


func camera(R, t: float):
	var u := along(t, -handles - preroll, seconds + handles, "smoother")
	var bank: float = float(R.P.broom.bank) if R.P.broom else 0.0
	return R.chase({"back": lerpf(3.0, 6.0, u), "up": 1.6, "side": -7.5, "ahead": 10.0, "look_up": 0.0, "fov": 55.0,
		"roll": -bank * 0.35, "lag": 0.35})
