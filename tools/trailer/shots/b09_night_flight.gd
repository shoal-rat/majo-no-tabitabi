extends "res://tools/trailer/shot.gd"
## b09 · bar 9 · the night flight (quest `apprentice`, step `c_e1_nightFly`, Fran leads, night): over the canopy north
## of the glade under the Moon and the moonlit clouds, Fran's broom a few lengths ahead with its glints. She rides a
## leash 8 m behind Fran before the take (untimed) until they are up over the trees (past c_e1_night3, 30 m), then flies
## the trail points with a gap stick; the camera tracks alongside both brooms on her left with a slow roll.

const L := preload("res://tools/trailer/shots/b_lib.gd")
var lib = L.new()


func _init() -> void:
	seconds = 4.0
	handles = 0.5
	dialogue = false
	preroll = 1.0
	args = {"quality": "ultra", "hour": "22.5", "god": "1"}


func _on(R, name: String, y: float) -> Vector3:
	var a: Vector3 = lib.anchor(R, name)
	return Vector3(a.x, R.ground(a.x, a.z) + y, a.z)


func setup(R) -> void:
	await R.story("apprentice", "c_e1_nightFly")
	R.weather({"cover": 0.45, "rain": 0.0})
	var f = lib.npc("fran")
	var a: Vector3 = lib.anchor(R, "c_e1_night1")
	var start: Vector3 = f if f is Vector3 else a
	var fdir := Vector3(a.x - start.x, 0.0, a.z - start.z)
	fdir = fdir.normalized() if fdir.length() > 0.5 else Vector3(0, 0, 1)
	await R.place(Vector3(start.x, 0.0, start.z), atan2(fdir.x, fdir.z))
	await R.mount(0.0)
	for q in [["c_e1_night4", 36.0], ["c_e1_night5", 40.0], ["c_e1_night6", 42.0]]:
		pts.append(_on(R, q[0], q[1]))
	# untimed (viewport off): she rides a leash 8 m behind Fran (teleported each tick, so no roof or tree can hold her
	# and Fran never waits) until both are high over the trees, a quarter of the way from c_e1_night3 to c_e1_night4
	var n3: Vector3 = lib.anchor(R, "c_e1_night3")
	var n4: Vector3 = lib.anchor(R, "c_e1_night4")
	var CO = R.story_sys.layer.kit.companions
	var P = R.P
	var last := Vector3.INF
	lib.fast(R, true)
	for k in 9000:
		f = lib.npc("fran")
		if f is Vector3:
			if last != Vector3.INF and Vector2(f.x - last.x, f.z - last.z).length() > 0.02:
				fdir = Vector3(f.x - last.x, 0.0, f.z - last.z).normalized()
			last = f
			var h := atan2(fdir.x, fdir.z)
			P.teleport((f as Vector3) - fdir * 8.0 + Vector3(0, 0.6, 0), false)
			P.yaw = h
			P.broom.heading = h
			P.broom.course = h
			P.broom.speed = 13.0
			P.broom.vy = 0.0
		R.move(0.0, 0.0)
		if lib.talking(R):
			R.ui.input.press("Space")
		await R.frames(1)
		f = lib.npc("fran")
		var seg := Vector2(n4.x - n3.x, n4.z - n3.z)
		if f is Vector3 and int(CO.state("fran").at) >= 3 and Vector2(f.x - n3.x, f.z - n3.z).dot(seg) > 0.25 * seg.length_squared():
			break
	lib.fast(R, false)
	R.cam.set_behind(atan2(fdir.x, fdir.z))
	lib.pilot_reset()
	R.note("fran %s (%s), she %s, speed %.1f" % [str(lib.npc("fran")), str(CO.state("fran")), P.pos, float(P.broom.speed)])


func drive(R, t: float) -> void:
	var P = R.P
	var f = lib.npc("fran")
	while lib.pilot_i < pts.size() - 1:
		var q: Vector3 = pts[lib.pilot_i]
		var dq := Vector2(q.x - P.pos.x, q.z - P.pos.z).length()
		if dq < 4.0 or (dq < 10.0 and (P.pos - q).dot(pts[lib.pilot_i + 1] - q) > 0.0):
			lib.pilot_i += 1
		else:
			break
	lib.pilot(R, pts, 26.0, 4.0)
	if f is Vector3:
		# the stick: ~7 m behind Fran
		var gap: float = Vector2(f.x - P.pos.x, f.z - P.pos.z).length()
		R.move(0.0, 1.0 if gap > 7.0 else (0.0 if gap > 5.0 else -1.0))
		R.hold("sprint", gap > 11.0)
	if absf(fmod(t + 10.0, 1.0)) < 0.5 / 60.0:
		R.note("fran %s she %s v %.1f i %d" % [str(f), P.pos, float(P.broom.speed), lib.pilot_i])


var pts: Array = []


func camera(R, t: float):
	var u := along(t, -handles - preroll, seconds + handles, "smoother")
	return R.chase({"back": lerpf(2.0, -0.5, u), "up": 0.9, "side": -4.6, "ahead": 14.0, "look_up": 1.6,
		"fov": 52.0, "roll": lerpf(-0.07, 0.06, u), "lag": 0.35})
