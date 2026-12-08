extends "res://tools/trailer/shot.gd"
## d44 · bar 44, she takes off again (chapter three, quest `flowers` at step `paper`: the bookstall street in Eastmoor,
## the hour forced to a rose dawn as the shot list asks). She turns from the stall, mounts the broom and climbs away over
## the meadow toward the sunrise (the stall stands on open ground outside Eastmoor: there are no roofs to clear); the
## camera cranes up after her from beside the stall, keeping her against the rose sky.

const T_MOUNT := -0.2        # s: she mounts the broom
const T_PULL := 0.25         # s: she noses up hard
const SPEED := 9.0           # m/s the broom has when she mounts

var A := Vector3.ZERO        # the bookstall anchor
var F := Vector3.ZERO        # the stall's facing (east, toward the sunrise)
var Rt := Vector3.ZERO
var HEAD := 0.0
var P0 := Vector3.ZERO       # where she stands
var _mounted := false


func _init() -> void:
	seconds = 4.0
	handles = 0.5
	preroll = 1.0
	args = {"quality": "ultra", "hour": "6.3", "god": "1"}


func setup(R) -> void:
	await R.story("flowers", "paper")
	await R.wait(1.8)
	var FB = R.story_sys.flowers
	A = R.story_sys.anchor("bookstall")
	var f: float = FB._face("bookstall")
	var sd = R.sky.get("sun_dir")
	HEAD = atan2(sd.x, sd.z) if sd is Vector3 else f      # toward the sunrise
	F = Vector3(sin(HEAD), 0, cos(HEAD))
	Rt = Vector3(F.z, 0, -F.x)
	P0 = A + Vector3(sin(f), 0, cos(f)) * 4.0
	await R.place(Vector3(P0.x, 0.0, P0.z), HEAD)
	P0 = R.P.pos
	R.sky.set_time(R.sky.time)
	R.note("she stands %s; sun %s" % [str(P0), str(R.sky.get("sun_dir"))])


func drive(R, t: float) -> void:
	if t >= T_MOUNT and not _mounted:
		_mounted = true
		R.P.mount_broom()
		if R.P.broom:
			R.P.broom.speed = SPEED
			R.P.broom.heading = HEAD
			R.P.broom.course = HEAD
		R.note("mount")
	if not _mounted:
		R.move(0.0, 0.0)
		R.steer(HEAD)
		return
	R.move(0.0, 1.0)
	R.hold("sprint", t >= T_PULL)
	var k := along(t, T_PULL, T_PULL + 0.8, "smooth")
	R.steer(HEAD, lerpf(0.1, 0.62, k))


func camera(R, t: float):
	# a crane that follows her up: low beside her at first, then trailing her climb, rising with her
	var u := along(t, -1.5, seconds + handles, "smooth")
	var her: Vector3 = R.P.visual_pos + Vector3(0, 0.9, 0)
	var start: Vector3 = P0 - F * 4.5 + Rt * 2.0 + Vector3(0, 1.4, 0)
	var k := along(t, T_MOUNT, seconds + handles, "inOut")
	var follow: Vector3 = her - F * lerpf(4.5, 9.0, k) + Rt * 2.5 + Vector3(0, lerpf(0.5, -1.5, k), 0)
	var pos: Vector3 = start.lerp(follow, along(t, T_MOUNT, T_MOUNT + 1.6, "smooth"))
	pos.y = maxf(pos.y, R.ground(pos.x, pos.z) + 1.2)
	var look: Vector3 = her + F * lerpf(1.5, 8.0, u) + Vector3(0, lerpf(0.0, 2.0, u), 0)
	return view(pos, look, lerpf(52.0, 58.0, u))
