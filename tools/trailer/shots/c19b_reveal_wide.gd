extends "res://tools/trailer/shot.gd"
## c19b · bar 19 (0:36) · the reveal, the hero shot: out of the deep wood's mouth over the flower sea (quest `flowers`,
## the sea in its `bloom` state: step c_e3_crown, the step the trial's `meadow` hands on to; the reveal beat's own
## camera is left out, its lines read in setup). She flies the last of the lane at cruise and out over the red, blue and
## yellow bands, low, petals rising in her wake; the camera starts low behind her under the last trees, then cranes up
## and back while she pulls away, until the whole sea opens below with the girl a speck at its middle.
## c19b: the same flight and crane, but the crane keeps the far shore and its ruin in frame (the horizon in the upper
## quarter, a band of sky over the trees) instead of tilting down onto her.
## Hour held at 12.5: day one's wood and flower sea carry no hour of their own (the gate queue after them is "afternoon").

const L := preload("res://tools/trailer/shots/c1_lib.gd")
var lib = L.new()
const SPEED := 12.5
const HEIGHT := 2.6
var edge := Vector3.ZERO      # the wood's mouth (c_e3_edge, on the lane)
var dir := Vector3.ZERO       # the lane's way out
var pts: Array = []
var _look := Vector3.INF
var keys: Array = []


func _init() -> void:
	seconds = 5.0
	handles = 0.5
	preroll = 1.0
	dialogue = false
	args = {"quality": "ultra", "hour": "12.5", "god": "1"}


func setup(R) -> void:
	lib.fast(R, true)
	edge = lib.anchor(R, "c_e3_edge")
	dir = Vector3(0.965616, 0.0, 0.259973)
	# stand in the lane first (a jump with her far away would end the wood's steps at once), then jump
	var s0 := edge - dir * 22.0
	await R.place(Vector3(s0.x, 0.0, s0.z), atan2(dir.x, dir.z))
	await R.story("flowers", "c_e3_crown")
	var S = R.story_sys
	await lib.read(R, func(): return not S.busy and not lib.talking(R), 80)
	var x = lib.X(R)
	# she has her three flowers already (no pick while she passes), and has seen what the sea does (no lines)
	x.vars()["e3_picks"] = {"0": true, "1": true, "2": true}
	lib.quiet(R, ["sea_wind", "sea_water", "sea_fire", "sea_ice", "sea_ice2", "seaTurn"])
	# the way: out of the mouth, then a long easy curve south of the girl
	var raw := [edge + dir * 6.0, Vector3(-1372, 0, 249), Vector3(-1345, 0, 243), Vector3(-1318, 0, 240), Vector3(-1290, 0, 242)]
	for p in raw:
		pts.append(Vector3(p.x, R.ground(p.x, p.z) + HEIGHT, p.z))
	var st := edge - dir * 21.0
	await R.place(Vector3(st.x, R.ground(st.x, st.z) + HEIGHT, st.z), atan2(dir.x, dir.z))
	await R.mount(SPEED)
	R.P.teleport(Vector3(st.x, R.ground(st.x, st.z) + HEIGHT, st.z), false)
	var side := Vector3(-dir.z, 0, dir.x)     # her left on the way out
	# out past the mouth along the lane's line before it rises (the crowns close over the mouth itself), then up
	for k in [[11.0, 2.6, 0.0], [17.0, 8.0, 0.8], [23.0, 18.0, 1.6], [28.0, 29.0, 2.2]]:
		var q: Vector3 = edge + dir * float(k[0]) + side * float(k[2])
		keys.append(Vector3(q.x, R.ground(q.x, q.z) + float(k[1]), q.z))
	R.settle(edge + dir * 40.0 + Vector3(0, 30, 0))
	R.note("step %s, she %s, girl %s, sun %s" % [S.current_id(), R.P.pos, lib.npc("flowerGirl"), R.sky.sun_dir])
	lib.fast(R, false)


func drive(R, t: float) -> void:
	lib.pilot(R, pts, SPEED, 5.0)
	if absf(fmod(t + 10.0, 1.0)) < 0.5 / 60.0:
		R.note("she %s v %.1f step %s wake %.0f" % [R.P.pos, float(R.P.broom.speed), R.story_sys.current_id(), float(R.story_sys.flowers.wake)])


const T_H := 1.4     # the chase hands over to the crane (she is ~15 m out of the wood, the camera ~11 m)
var _hand := Vector3.INF


func camera(R, t: float):
	# low behind her under the last trees and out of the mouth, then the crane from where the chase is at T_H
	var ch: Dictionary = R.chase({"back": 4.2, "up": 1.3, "side": -0.7, "ahead": 8.0, "look_up": 0.4, "fov": 64.0, "lag": 0.3})
	var her: Vector3 = R.P.visual_pos + Vector3(0, 0.6, 0)
	if _look == Vector3.INF:
		_look = her
	_look = _look.lerp(her, 1.0 - exp(-(1.0 / 60.0) / 0.2))
	if t < T_H:
		return ch
	if _hand == Vector3.INF:
		_hand = ch.pos
	# eased so it leaves at about her speed and slows as it climbs (0.7 linear + 0.3 ease-out)
	var lin := clampf((t - T_H) / (seconds + handles - T_H), 0.0, 1.0)
	var u := 0.7 * lin + 0.3 * ease01(lin, "out")
	var pos := spline([_hand] + keys.slice(1), u)
	var far := Vector3(-1265.0, R.ground(-1265.0, 245.0) + 8.0, 245.0)
	var mine := _look.lerp(_look.lerp(far, 0.5), along(t, T_H, 4.0, "smooth"))
	var look: Vector3 = (ch.look as Vector3).lerp(mine, along(t, T_H, T_H + 1.2, "smooth"))
	return view(pos, look, lerpf(64.0, 54.0, along(t, T_H, 5.0, "smooth")))
