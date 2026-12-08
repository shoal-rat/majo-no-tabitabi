extends "res://tools/trailer/shot.gd"
## d35 · bar 35, the grey lane (chapter three, quest `flowers` at step `c_e3_prints`, morning under the lead sky): day two
## in the quiet wood (closed bluebells, no light shafts, the low grey ceiling). She runs on foot down the lane past the
## fallen trunk toward the vines, steered like a player (pure pursuit along the lane's points); the camera rides low
## behind her. His boot prints (the kit's follow_trail marks: 13 × 26 cm quads 3 cm over the ground, systems/story/kit/
## trail.gd) are drawn but lie hidden under the lawn grass at this tier, and their own line runs into trunks, so the
## take follows the lane instead (the chapter's own path through the wood, which the prints join at c_e3_print6).

const PTS := [Vector2(-1506, 196), Vector2(-1458, 226), Vector2(-1414, 244)]
const START := 0.3           # how far along the first stretch she stands at the first preroll frame (0..1)


func _init() -> void:
	seconds = 3.0
	handles = 0.5
	preroll = 1.0
	args = {"quality": "ultra", "hour": "7.9", "god": "1"}


func setup(R) -> void:
	await R.story("flowers", "c_e3_prints")
	var X = R.story_sys.flowers.ext
	# her lines on the way in are spoken in the edit's silence: mark them told so no dialogue takes the controls
	X.once("prints")
	X.once("quiet")
	var a: Vector2 = PTS[0]
	var b: Vector2 = PTS[1]
	var p := a.lerp(b, START)
	await R.place(Vector3(p.x, 0.0, p.y), atan2(b.x - a.x, b.y - a.y))
	R.sky.set_time(R.sky.time)   # the step's lead sky at once (the jump is a cut)
	R.hold("sprint", true)
	await R.frames(3)
	var tr = R.story_sys.layer.kit.trail
	R.note("trail marks %d, cover %.2f" % [tr.count if tr else -1, float(R.weather_sys.state.cover)])


## The pursuit point: 6 m on along the lane from her nearest point.
func _aim(p: Vector3) -> Vector2:
	var q := Vector2(p.x, p.z)
	var best := INF
	var bi := 0
	var bk := 0.0
	for i in PTS.size() - 1:
		var a: Vector2 = PTS[i]
		var b: Vector2 = PTS[i + 1]
		var k := clampf((q - a).dot(b - a) / (b - a).length_squared(), 0.0, 1.0)
		var d := q.distance_to(a.lerp(b, k))
		if d < best:
			best = d
			bi = i
			bk = k
	var left := 6.0
	var i := bi
	var at: Vector2 = (PTS[bi] as Vector2).lerp(PTS[bi + 1], bk)
	while i < PTS.size() - 1:
		var nxt: Vector2 = PTS[i + 1]
		var seg := at.distance_to(nxt)
		if seg >= left:
			return at + (nxt - at).normalized() * left
		left -= seg
		at = nxt
		i += 1
	return at


func drive(R, _t: float) -> void:
	var p: Vector3 = R.P.pos
	var aim := _aim(p)
	R.steer(atan2(aim.x - p.x, aim.y - p.z))
	R.move(0.0, 1.0)


func camera(R, t: float):
	var u := along(t, -1.5, seconds + handles, "smooth")
	var v: Dictionary = R.chase({"back": lerpf(3.6, 3.0, u), "up": lerpf(1.25, 1.1, u), "side": lerpf(0.8, 0.5, u),
		"ahead": 8.0, "look_up": 0.35, "fov": 50.0, "lag": 0.3})
	var pos: Vector3 = v.pos
	pos.y = maxf(pos.y, R.ground(pos.x, pos.z) + 0.9)
	v.pos = pos
	return v
