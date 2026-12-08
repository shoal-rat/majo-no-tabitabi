extends "res://tools/trailer/shot.gd"
## b08 · bar 8 · the chase (quest `apprentice`, step `c_e1_chaseRun`, Fran leads from c_e1_chaseFran, morning): Fran's
## broom ahead between the trunks of the wood by the glade, its glints behind it; she ducks low under the branches
## (c_e1_chase3, 2.2 m) and stops dead at c_e1_chase4 for 1.5 s; Elaina on her line, brakes, and goes again. The camera
## rides low behind Elaina.
##
## Fran comes in to c_e1_chase1 from the north-east and turns hard north there; Elaina waits south of chase1 on the
## chase1 → chase2 line and is let go when Fran has turned, so she flies the trail points (1.3 m under Fran's line, under
## the crowns; not Fran's U-turn) with the stick holding her ~6.5 m behind. The camera rides her own line, low.

const L := preload("res://tools/trailer/shots/b_lib.gd")
var lib = L.new()
const PTS := [["c_e1_chase2", 3.0], ["c_e1_chase3", 2.2], ["c_e1_chase4", 3.0], ["c_e1_chase5", 3.5],
	["c_e1_chase6", 5.0], ["c_e1_chase7", 4.5]]
var pts: Array = []


func _init() -> void:
	seconds = 4.5
	handles = 0.5
	dialogue = false
	preroll = 0.5
	args = {"quality": "ultra", "hour": "9.0", "god": "1"}


func _on(R, name: String, y: float) -> Vector3:
	var a: Vector3 = lib.anchor(R, name)
	return Vector3(a.x, R.ground(a.x, a.z) + y, a.z)


func setup(R) -> void:
	await R.story("apprentice", "c_e1_chaseRun")
	R.weather({"cover": 0.3, "rain": 0.0})
	var c1: Vector3 = _on(R, "c_e1_chase1", 4.0)
	for p in PTS:
		pts.append(_on(R, p[0], maxf(1.8, float(p[1]) - 1.3)))
	var dir := Vector3(pts[0].x - c1.x, 0.0, pts[0].z - c1.z).normalized()
	var me := c1 - dir * 9.0
	var h := atan2(dir.x, dir.z)
	await R.place(Vector3(me.x, 0.0, me.z), h)
	await R.mount(0.0)
	var CO = R.story_sys.layer.kit.companions
	var P = R.P
	lib.fast(R, true)
	# Fran waits while Elaina is > 22 m off: shadow her in from wherever the kit staged her until she is 10 m short of
	# chase1, then put Elaina on the start point (19 m from Fran, inside the wait radius)
	for i in 4000:
		lib.shadow(R, "fran", 7.0)
		if lib.talking(R):
			R.ui.input.press("Space")
		await R.frames(1)
		var f0 = lib.npc("fran")
		if f0 is Vector3 and int(CO.state("fran").at) == 0 and Vector2(f0.x - c1.x, f0.z - c1.z).length() < 10.0:
			break
	for i in 4000:
		# hover on the start point, facing up the line, until Fran has turned at chase1 and is 2 m up it
		if P.on_broom and P.pos.distance_to(Vector3(me.x, c1.y, me.z)) > 1.5:
			P.teleport(Vector3(me.x, c1.y, me.z), false)
			P.yaw = h
			P.broom.heading = h
			P.broom.course = h
			P.broom.speed = 0.0
		R.move(0.0, 0.0)
		if lib.talking(R):
			R.ui.input.press("Space")
		await R.frames(1)
		var f = lib.npc("fran")
		if f is Vector3 and int(CO.state("fran").at) >= 1 and (f - c1).dot(dir) > 2.0:
			break
	lib.fast(R, false)
	P.broom.speed = 13.0
	R.cam.set_behind(h)
	lib.pilot_reset()
	_trail = [[Vector3(me.x, c1.y - 1.0, me.z) - dir * 4.0, 0.0], [P.pos, 4.0]]
	R.note("go: fran %s (%s), she %s" % [str(lib.npc("fran")), str(CO.state("fran")), P.pos])


func drive(R, t: float) -> void:
	var P = R.P
	var f = lib.npc("fran")
	# a point counts as passed when she is within reach, or beyond it along the next leg and close (no circling back)
	while lib.pilot_i < pts.size() - 1:
		var q: Vector3 = pts[lib.pilot_i]
		var dq := Vector2(q.x - P.pos.x, q.z - P.pos.z).length()
		if dq < 3.0 or (dq < 7.0 and (P.pos - q).dot(pts[lib.pilot_i + 1] - q) > 0.0):
			lib.pilot_i += 1
		else:
			break
	lib.pilot(R, pts, 26.0, 3.0)
	if f is Vector3:
		# the stick: ~6.5 m behind Fran; brakes early enough to stop dead behind her (brake ≈ 20 m/s²)
		var fv: float = 0.0 if _fran_last == Vector3.INF else Vector2(f.x - _fran_last.x, f.z - _fran_last.z).length() * 60.0
		_fran_last = f
		var gap: float = Vector2(f.x - P.pos.x, f.z - P.pos.z).length()
		var dv: float = maxf(0.0, float(P.broom.speed) - fv)
		var stop_at: float = 4.8 + dv * dv / 40.0 + dv * 0.15
		var fwd := -1.0 if gap < stop_at else (1.0 if gap > 6.5 else 0.0)
		R.move(0.0, fwd)
		R.hold("sprint", gap > 10.0 and fwd > 0.0)
	# her line for the camera (cumulative metres)
	var last: Array = _trail[-1]
	if P.pos.distance_to(last[0]) > 0.05:
		_trail.append([P.pos, float(last[1]) + P.pos.distance_to(last[0])])
	if absf(fmod(t + 10.0, 0.5)) < 0.5 / 60.0:
		R.note("fran %s she %s v %.1f i %d" % [str(f), P.pos, float(P.broom.speed), lib.pilot_i])


## Low behind her ON her own line (3.8 m of path back, so the lens never meets a trunk she missed), under her height
## (≥ 1 m over the grass): the crowns stay overhead; the look rides between her and Fran.
func camera(R, _t: float):
	var her: Vector3 = R.P.visual_pos
	var want: float = float(_trail[-1][1]) - 3.8
	var c: Vector3 = _trail[0][0]
	for i in range(_trail.size() - 1, -1, -1):
		if float(_trail[i][1]) <= want:
			var a: Array = _trail[i]
			var b: Array = _trail[mini(i + 1, _trail.size() - 1)]
			var span: float = maxf(0.001, float(b[1]) - float(a[1]))
			c = (a[0] as Vector3).lerp(b[0], clampf((want - float(a[1])) / span, 0.0, 1.0))
			break
	c.y = maxf(R.ground(c.x, c.z) + 1.0, her.y - 1.1)
	var f = lib.npc("fran")
	var tgt: Vector3 = her + Vector3(0, 0.5, 0)
	if f is Vector3:
		tgt = her.lerp(f, 0.55) + Vector3(0, 0.2, 0)
	if _look == Vector3.INF:
		_look = tgt
		_cam = c
	if _k != R.t:
		# once per frame: the look eases (0.18 s), the lens eases onto the trail point (the trail is per tick)
		_k = R.t
		_look = _look.lerp(tgt, 1.0 - exp(-(1.0 / 60.0) / 0.18))
		_cam = _cam.lerp(c, 0.5)
	return view(_cam, _look, 62.0)


var _trail: Array = []
var _fran_last := Vector3.INF
var _look := Vector3.INF
var _cam := Vector3.INF
var _k := -999.0
