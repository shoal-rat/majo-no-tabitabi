extends "res://tools/trailer/shot.gd"
## d41 · bar 41, the walker (chapter three, quest `flowers` at step `c_e3_flyon`: day two on the plain under the downpour
## cue, the walker going on along his line with a bunch of flowers against his chest). The camera tracks beside him at
## arm's length, on the bunch; she comes up the plain behind him on the broom and overtakes him close by. The game's own focus pull (ep3_road.gd _focus:
## sharp at the bunch, near and far soft, eased in as she nears) blurs everything but the flowers as she passes.
##
## The bunch: flowers_beats.gd _follow() hangs it on him only while the step is the trial's `rain` (`_key == "rain"`),
## so in c_e3_flyon it is hidden although ep3_road.gd is written round it. This shot hangs the game's own bunch prop on
## him with the game's own _place_on each frame (as `rain` does); reported as a game issue.

const SPEED := 12.0          # m/s
const OFF := 3.4             # m: her line passes this far to his right
const HEIGHT := 2.2          # m over the ground
const T_PASS := 2.0          # s: she draws level with him

var FB
var C
var w0 := Vector3.ZERO       # the walker at t = 0 (his line: w0 + dir × 0.6 m/s × t)
var dir := Vector3.ZERO      # his walking direction
var side := Vector3.ZERO     # his right
var _w := Vector3.ZERO       # the walker now (smoothed for the camera)


func _init() -> void:
	seconds = 4.0
	handles = 0.5
	preroll = 1.0
	args = {"quality": "ultra", "hour": "8.5", "god": "1"}


func setup(R) -> void:
	await R.story("flowers", "c_e3_flyon")
	FB = R.story_sys.flowers
	var X = FB.ext
	X.road._flying_on = true     # her "fly on" line would end the step (and cut to half a year on) mid-take
	C = G.sys("cast")
	var yaw: float = X.face("walker")
	dir = Vector3(sin(yaw), 0, cos(yaw))
	side = Vector3(-dir.z, 0, dir.x)
	var n = C.get_npc("walker")
	var wn: Vector3 = n.pos if n != null and n.anchor != null else X.anchor("walker")
	# he walks 0.6 m/s; at t = 0 he will be (preroll + handles) × 0.6 m further on
	w0 = wn + dir * 0.6 * (preroll + handles)
	var p := _her_line(0.6 * T_PASS - SPEED * (T_PASS + preroll + handles))
	await R.place(Vector3(p.x, R.ground(p.x, p.z) + HEIGHT, p.z), atan2(dir.x, dir.z))
	await R.mount(SPEED)
	R.sky.set_time(R.sky.time)   # the step's weather at once (a jump is a cut)
	R.note("walker at %s, she at %s" % [str(wn), str(R.P.pos)])


## Her line: parallel to his, OFF m to his right; s = m ahead of where he is at t = 0.
func _her_line(s: float) -> Vector3:
	return w0 + side * OFF + dir * s


func drive(R, _t: float) -> void:
	R.move(0.0, 1.0)
	var p: Vector3 = R.P.pos
	var s: float = Vector3(p.x - w0.x, 0, p.z - w0.z).dot(dir)
	var aim := _her_line(s + 10.0)
	R.steer(atan2(aim.x - p.x, aim.z - p.z), R.broom_pitch(HEIGHT))
	if R.P.broom:
		R.P.broom.speed = SPEED


func frame(R, t: float) -> void:
	if FB and C and FB._key != "rain":
		FB._place_on(FB._bunch, C.actor("walker"), FB.BUNCH_XF)
	if int(round(t * 60.0)) % 30 == 0:
		var n = C.get_npc("walker") if C else null
		if n:
			R.note("she %.1f m from him" % Vector2(R.P.pos.x - n.pos.x, R.P.pos.z - n.pos.z).length())


func camera(R, t: float):
	var n = C.get_npc("walker") if C else null
	var w: Vector3 = n.pos if n != null and n.anchor != null else w0
	var arms := w + Vector3(0, 1.15, 0)
	var u := along(t, -1.5, seconds + handles, "smooth")
	var pos: Vector3 = w + dir * lerpf(1.8, 1.6, u) + side * lerpf(0.7, 0.45, u) + Vector3(0, lerpf(1.3, 1.22, u), 0)
	var look: Vector3 = arms - dir * 4.0 + side * lerpf(1.0, 0.6, u)
	return view(pos, look.lerp(arms, 0.4), 46.0)
