extends "res://tools/trailer/shot.gd"
## b14b · bar 14 beat 3 · chapter three begins at the deep wood (quest `flowers`, step `woods`, morning): from the open
## sky north of the wood's lane she dives into the canopy and goes down through the leaves into the dark under it. The
## step itself is done at the wood's edge (c woodEdge, 34 m: a line, then a cut under the canopy at the lane's mouth),
## so the dive goes in 60 m east of it, over the lane's second point, where the roof of leaves is closed. The camera
## rides over her shoulder down into the dark.

const L := preload("res://tools/trailer/shots/b_lib.gd")
var lib = L.new()
const LANE2 := Vector3(-1612.0, 0.0, 182.0)   # the lane's second point (flowers_beats LANE)
var goal := Vector3.ZERO
var start := Vector3.ZERO


func _init() -> void:
	seconds = 3.5
	handles = 0.5
	dialogue = false
	preroll = 1.0
	args = {"quality": "ultra", "hour": "8.5", "god": "1"}


func setup(R) -> void:
	await R.story("flowers", "woods")
	R.weather({"cover": 0.3, "rain": 0.0})
	var g: float = R.ground(LANE2.x, LANE2.z)
	goal = Vector3(LANE2.x, g + 3.5, LANE2.z)
	# 52 m north (toward -z) and 36 m up: level for a moment, then the dive south (look down, descend, boost)
	start = Vector3(LANE2.x + 4.0, g + 36.0, LANE2.z - 52.0)
	await R.place(start, atan2(goal.x - start.x, goal.z - start.z))
	await R.mount(14.0)
	R.P.teleport(start, false)
	R.note("lane2 ground %.1f, she %s, edge %s" % [g, R.P.pos, str(lib.anchor(R, "woodEdge"))])


func drive(R, t: float) -> void:
	var P = R.P
	var d := Vector3(goal.x - P.pos.x, 0, goal.z - P.pos.z)
	var head: float = atan2(d.x, d.z) if d.length() > 6.0 else float(P.broom.course)
	# level first, then the dive (look down: the broom follows)
	var pitch := -0.2 if t < -0.2 else lerpf(-0.2, -0.95, clampf((t + 0.2) / 0.4, 0.0, 1.0))
	if P.pos.y - goal.y < 3.0:
		pitch = -0.2
	R.steer(head, pitch)
	R.move(0.0, 1.0)
	var diving: bool = t >= -0.2 and P.pos.y - goal.y > 4.0
	R.hold("descend", diving)
	R.hold("sprint", diving)
	if absf(fmod(t + 10.0, 0.5)) < 0.5 / 60.0:
		R.note("she %s v %.1f vy %.1f step %s" % [P.pos, float(P.broom.speed), float(P.broom.vy), R.story_sys.current_id()])


func camera(R, _t: float):
	return R.chase({"back": 3.2, "up": 1.5, "side": -0.9, "ahead": 7.0, "look_up": -1.6, "fov": 60.0, "lag": 0.18})
