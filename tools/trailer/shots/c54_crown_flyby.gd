extends "res://tools/trailer/shot.gd"
## c54 · bar 54 · the hilltop country (quest `flowers`, step `c_e3_belfry`, afternoon): a fast fly-by. She comes in
## boosting low over the roofs from the south gate, up the line of the main street past the belfry's spire, and shoots
## by the lens; the camera, hung over the roofs between her line and the belfry, swings with her as she passes, then
## whip-pans on beat 4 (t 1.5 → 1.72) off her into the bright sky over the north wall (the edit adds the white).

const L := preload("res://tools/trailer/shots/c2_lib.gd")
var lib = L.new()
const C := Vector3(-1250.0, 50.0, 455.0)
const DIR := Vector3(-0.08, 0.0, -1.0)    # her line, south → north up the main street (normalised below)
const Y := 69.5
const PASS_T := 0.75                       # she passes the lens
var speed := 27.0
var cam := Vector3.ZERO
var pts: Array = []


func _init() -> void:
	seconds = 2.0
	handles = 0.5
	preroll = 1.0
	dialogue = false
	args = {"quality": "ultra", "god": "1"}


func _line(s: float) -> Vector3:
	return Vector3(-1250.2, Y, 452.0) + DIR.normalized() * s


func setup(R) -> void:
	await lib.jump(R, "c_e3_belfry")
	var d := DIR.normalized()
	# she is at s = 0 (the lens) at PASS_T; the take starts handles + preroll earlier
	var s0 := -(PASS_T + handles + preroll) * speed
	pts = [_line(s0 + 20.0), _line(0.0), _line(120.0)]
	await R.place(_line(s0), atan2(d.x, d.z))
	await R.mount(speed)
	R.P.teleport(_line(s0), false)
	cam = _line(0.0) + Vector3(-d.z, 0, d.x) * 3.4 + Vector3(0, 1.1, 0)
	R.settle(C)
	R.note("she starts %s, lens %s, hour %.2f" % [R.P.pos, cam, R.sky.hour()])
	lib.fast(R, false)


func drive(R, t: float) -> void:
	lib.pilot(R, pts, speed, 6.0)
	R.hold("sprint", true)
	if absf(fmod(t + 10.0, 0.5)) < 0.5 / 60.0:
		R.note("t %.2f she %s v %.1f" % [t, R.P.pos, float(R.P.broom.speed)])


func camera(R, t: float):
	var her: Vector3 = R.P.visual_pos + Vector3(0, 0.9, 0)
	var d := DIR.normalized()
	var follow: Vector3 = her
	# after the pass the look leads her a little, then the whip throws it 70° past her into the sky
	var w := along(t, 1.5, 1.72, "in")
	var away := cam + (Vector3(d.x, 0, d.z).rotated(Vector3.UP, 1.25) * 20.0) + Vector3(0, 7.0, 0)
	var look := follow.lerp(away, w)
	var drift := cam + d * along(t, -0.5, seconds + handles, "linear") * 3.0
	return view(drift, look, lerpf(52.0, 58.0, along(t, 0.4, 1.2, "smooth")), w * deg_to_rad(-14.0))
