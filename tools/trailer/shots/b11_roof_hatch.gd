extends "res://tools/trailer/shot.gd"
## b11 · bar 11 · the roof hatch (quest `mages`, step `c_e2_race`: on her way to the children's roof the window hatch
## at c_e2_hatch rattles, flies open and a man shoots out on his broom at where she will be). She flies in over the roofs
## from the south-west toward the children; he comes up out of the hatch beside her and dashes across her line; she
## swerves up and right and he shoots past. The camera rides off her left shoulder and whips with the dodge onto him.

const L := preload("res://tools/trailer/shots/b_lib.gd")
var lib = L.new()
const X := preload("res://systems/story/client/ep2_lib.gd")
const SPEED := 10.0
var top := Vector3.ZERO
var head := 0.0
var dodge_t := -99.0


func _init() -> void:
	seconds = 3.5
	handles = 0.5
	dialogue = false
	preroll = 1.0
	args = {"quality": "ultra", "hour": "15.8", "god": "1"}


func setup(R) -> void:
	await R.story("mages", "c_e2_race")
	R.weather({"cover": 0.3, "rain": 0.0})
	# the hatch is built with the stage's gate area, only once she is near: stand by its anchor until it is there
	var ha: Vector3 = lib.anchor(R, "c_e2_hatch")
	await R.place(Vector3(ha.x - 20.0, 0.0, ha.z - 30.0), 0.0)
	var stg = X.stage()
	for i in 600:
		stg = X.stage()
		if stg and stg._hatch_top != Vector3.ZERO:
			break
		await R.frames(1)
	top = stg._hatch_top if stg and stg._hatch_top != Vector3.ZERO else ha
	# 40 m out (the hatch goes off at 22 m: ~0.3 s into the shot at 10 m/s), level with the roofs, heading past the
	# hatch's west side toward the children's roof
	var k: Vector3 = lib.anchor(R, "c_e2_kids")
	var aim := Vector3(top.x - 3.5, top.y + 5.0, top.z)
	var from := aim + Vector3(-0.55, 0.0, -0.83).normalized() * 39.0
	head = atan2(aim.x - from.x, aim.z - from.z)
	await R.place(from, head)
	await R.mount(SPEED)
	R.P.teleport(from, false)
	R.P.broom.heading = head
	R.P.broom.course = head
	R.note("hatch %s, kids %s, she %s, phase %s" % [top, k, R.P.pos, str(stg._hatch.get("phase", "?")) if stg else "?"])


func drive(R, t: float) -> void:
	var P = R.P
	var stg = X.stage()
	var ph := str(stg._hatch.get("phase", "")) if stg else ""
	if ph == "cross" and dodge_t < -50.0:
		dodge_t = t
		R.note("cross at t=%.2f, dir %s spd %.1f" % [t, str(stg._hatch.get("dir")), float(stg._hatch.get("spd", 0.0))])
	var dodging := dodge_t > -50.0 and t - dodge_t < 0.9
	R.steer(head - (0.35 if dodging else 0.0), -0.2)
	R.move(1.0 if dodging else 0.0, 1.0 if float(P.broom.speed) < SPEED else 0.0)
	R.hold("jump", dodging)
	if stg and absf(fmod(t + 10.0, 0.5)) < 0.5 / 60.0:
		R.note("phase %s, result %s, he %s, she %s" % [ph, stg.hatch_result, str(lib.npc("e2Hatchman")), P.pos])


func camera(R, t: float):
	var c: Dictionary = R.chase({"back": 4.2, "up": 1.0, "side": -2.4, "ahead": 9.0, "look_up": 0.5, "fov": 54.0,
		"lag": 0.2})
	var he = lib.npc("e2Hatchman")
	if he is Vector3 and dodge_t > -50.0:
		# whip onto him as he shoots past, and back to her
		var w := along(t, dodge_t + 0.15, dodge_t + 0.45, "inOut") * (1.0 - along(t, dodge_t + 1.2, dodge_t + 1.6, "inOut"))
		c.look = (c.look as Vector3).lerp((he as Vector3) + Vector3(0, 0.8, 0), w * 0.85)
	return c
