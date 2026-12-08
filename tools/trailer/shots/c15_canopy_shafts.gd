extends "res://tools/trailer/shot.gd"
## c15 · bar 15 (0:28) · the wood with no sky (quest `flowers`, step `canopy`: the wood's light shafts she follows, the
## soft ceiling 11 m over the ground): an easy forward flight along the deep-wood lane at 8.5 m/s, 3 m up, under the
## closed roof of leaves (past the lane's open first 30 m), the shafts of light standing in the lane; she passes the
## second and nears the third, 3.5 m to their right (a camera through a shaft washes the frame beige). The
## shafts' vars are marked (three of four: the step stays) so passing one does not take it: the columns stay standing.
## The camera follows behind and a little above her, slowly gaining on her. The chapter's title stamp sits on this shot.

const L := preload("res://tools/trailer/shots/c1_lib.gd")
var lib = L.new()
const SPEED := 8.5
const HEIGHT := 3.0
const SIDE := 3.5            # m to the right of the lane (the shafts stand on it)
var pts: Array = []


func _init() -> void:
	seconds = 4.0
	handles = 0.5
	preroll = 1.0
	dialogue = false
	args = {"quality": "ultra", "hour": "12.5", "god": "1"}


func setup(R) -> void:
	lib.fast(R, true)
	await R.story("flowers", "canopy")
	var S = R.story_sys
	await lib.read(R, func(): return not S.busy and not lib.talking(R), 60)
	var v = S.vars()
	v["glints"] = {"0": true, "1": true, "2": true}
	# the closed-roof stretch past the second and third shafts (the lane's first 30 m are open to the sky), along the
	# lane's own line a few metres to the right of the shafts (her) and further right still (the camera): never through one
	var W = lib.X(R).wood
	var g1 := Vector3(-1612.0, 0.0, 182.0)
	var s1: float = W.lane_of(g1).x
	for k in [-12.0, 0.0, 12.0, 24.0, 36.0, 60.0]:
		pts.append(_on(W, s1 + k, R))
	var st := _on(W, s1 - 22.0, R)
	var a0: Array = W.at_s(s1 - 22.0)
	await R.place(Vector3(st.x, 0.0, st.z), atan2(a0[1].x, a0[1].z))
	await R.mount(SPEED)
	R.P.teleport(st, false)
	var gl := []
	for g in S.flowers.glints:
		gl.append([g.i, Vector2(g.x, g.z), g.node.visible if g.node else null])
	R.note("step %s she %s glints %s" % [S.current_id(), R.P.pos, gl])
	lib.fast(R, false)


func _on(W, s: float, R) -> Vector3:
	var a: Array = W.at_s(s)
	var d: Vector3 = a[1]
	var q: Vector3 = a[0] + Vector3(-d.z, 0, d.x) * SIDE
	return Vector3(q.x, R.ground(q.x, q.z) + HEIGHT, q.z)


func drive(R, t: float) -> void:
	lib.pilot(R, pts, SPEED, 5.0)
	if absf(fmod(t + 10.0, 1.0)) < 0.5 / 60.0:
		var v = R.story_sys.vars()
		R.note("she %s v %.1f glints taken %s" % [R.P.pos, float(R.P.broom.speed), v.get("glints") if v is Dictionary else "-"])


func camera(R, t: float):
	var u := along(t, -handles, seconds + handles, "smooth")
	return R.chase({"back": lerpf(5.0, 4.0, u), "up": lerpf(1.6, 1.2, u), "side": 1.0, "ahead": 10.0, "look_up": 0.6, "fov": 60.0, "lag": 0.45})
