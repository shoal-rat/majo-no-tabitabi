extends "res://tools/trailer/shot.gd"
## b10 · bar 10 · the roof children's race (quest `mages`, step `c_e2_raceRun`, from c_e2_kids, afternoon): she lines
## up with the three children on their roof; after the count they all fly west over the rust-red roofs to c_e2_roofW
## and turn south along the ridgelines. The race runs untimed until the children are past c_e2_roofW; in the take she
## rides a few metres behind and beside the middle child, the low sun throwing the towers' shadows across the roofs.
## The camera rides low behind her.

const L := preload("res://tools/trailer/shots/b_lib.gd")
var lib = L.new()
const KIDS := ["e2KidA", "e2KidB", "e2KidC"]


func _init() -> void:
	seconds = 4.5
	handles = 0.5
	dialogue = false
	preroll = 1.0
	args = {"quality": "ultra", "hour": "16.3", "god": "1"}


func setup(R) -> void:
	# from the talk on the children's roof (c_e2_race): jumping straight to c_e2_raceRun leaves the children staged
	# ~3.9 km east of the town, so the race would run over the fields
	await R.story("mages", "c_e2_race")
	R.weather({"cover": 0.3, "rain": 0.0})
	await lib.start(R, func(): return not lib.talking(R) and lib.S(R).current_id() == "c_e2_raceRun")
	var k: Vector3 = lib.anchor(R, "c_e2_kids")
	var w: Vector3 = lib.anchor(R, "c_e2_roofW")
	for q in ["c_e2_roofSW", "c_e2_roofS", "c_e2_canyon2"]:
		pts.append(lib.anchor(R, q) + Vector3(0, 2.2, 0))
	# the count, then the race west: untimed (viewport off), she rides a leash 6 m behind and 2 m right of the middle
	# child (teleported each tick: her own first try hit the scaffold by the start roof and fell off the broom) until
	# the children are past c_e2_roofW and turning south
	var P = R.P
	var last := Vector3.INF
	var kdir := Vector3(w.x - k.x, 0.0, w.z - k.z).normalized()
	lib.fast(R, true)
	for i in 3000:
		if not P.on_broom:
			await R.mount(0.0)
		var b = lib.npc("e2KidB")
		if b is Vector3:
			if last != Vector3.INF and Vector2(b.x - last.x, b.z - last.z).length() > 0.02:
				kdir = Vector3(b.x - last.x, 0.0, b.z - last.z).normalized()
			last = b
			if Vector2(b.x - k.x, b.z - k.z).length() > 3.0:
				var h := atan2(kdir.x, kdir.z)
				var right := Vector3(-kdir.z, 0.0, kdir.x)
				P.teleport((b as Vector3) - kdir * 6.0 - right * 2.0 + Vector3(0, 0.3, 0), false)
				P.yaw = h
				P.broom.heading = h
				P.broom.course = h
				P.broom.speed = 13.0
				P.broom.vy = 0.0
		R.move(0.0, 0.0)
		if lib.talking(R):
			R.ui.input.press("Space")
		await R.frames(1)
		if b is Vector3 and Vector2(b.x - w.x, b.z - w.z).length() < 26.0 and (b as Vector3).z < w.z - 4.0:
			break
	lib.fast(R, false)
	R.cam.set_behind(atan2(kdir.x, kdir.z))
	lib.pilot_reset()
	R.note("kids %s %s %s, she %s v %.1f broom %s" % [str(lib.npc("e2KidA")), str(lib.npc("e2KidB")),
		str(lib.npc("e2KidC")), P.pos, float(P.broom.speed), P.on_broom])


func drive(R, t: float) -> void:
	var P = R.P
	var b = lib.npc("e2KidB")
	while lib.pilot_i < pts.size() - 1:
		var q: Vector3 = pts[lib.pilot_i]
		var dq := Vector2(q.x - P.pos.x, q.z - P.pos.z).length()
		if dq < 4.0 or (dq < 9.0 and (P.pos - q).dot(pts[lib.pilot_i + 1] - q) > 0.0):
			lib.pilot_i += 1
		else:
			break
	lib.pilot(R, pts, 26.0, 4.0)
	if b is Vector3:
		# the stick: ~6 m behind the child
		var gap: float = Vector2(b.x - P.pos.x, b.z - P.pos.z).length()
		R.move(0.0, 1.0 if gap > 6.0 else (0.0 if gap > 4.5 else -1.0))
		R.hold("sprint", gap > 10.0)
	if absf(fmod(t + 10.0, 1.0)) < 0.5 / 60.0:
		R.note("kidB %s she %s v %.1f i %d" % [str(b), P.pos, float(P.broom.speed), lib.pilot_i])


var pts: Array = []


func camera(R, t: float):
	var u := along(t, -handles - preroll, seconds + handles, "smoother")
	return R.chase({"back": lerpf(4.2, 3.4, u), "up": lerpf(0.4, 0.9, u), "side": 1.1, "ahead": 12.0, "look_up": 0.2,
		"fov": 60.0, "lag": 0.3})
