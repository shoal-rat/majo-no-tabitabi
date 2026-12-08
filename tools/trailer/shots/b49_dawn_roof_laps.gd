extends "res://tools/trailer/shot.gd"
## b49 · bar 49 · first light on the inn's roof (quest `mages`, step `c_e2_dawnRoof`, from c_e2_innLadder, dawn): up the
## ladder and out on the roof (the stage's own cut), a figure on a broom flies clean, fast laps of yesterday's lesson
## course over the street canyon (the four bends, 11.5 m/s). She stands at the roof's edge watching; the lens sits at
## that edge (found by ray: the roof under a step toward the course drops away) and pans down with the figure; the inn
## roof cannot see the course at all (street walls; rays to 16 points of the line), so the lens goes high over the
## course (best clear sightline of four spots, 18–20 m up) and pans with the figure at 34°.

const L := preload("res://tools/trailer/shots/b_lib.gd")
var lib = L.new()
var roof := Vector3.ZERO
var her := Vector3.ZERO
var mid := Vector3.ZERO
var _k := -999.0
var _look := Vector3.INF


func _init() -> void:
	seconds = 4.0
	handles = 0.5
	dialogue = false
	preroll = 1.0
	args = {"quality": "ultra", "hour": "5.9", "god": "1"}


func setup(R) -> void:
	await R.story("mages", "c_e2_dawnRoof")
	R.weather({"cover": 0.25, "rain": 0.0})
	var S = R.story_sys
	roof = S.anchor("innRoof")
	# the beat: her room, the ladder, the cut onto the roof; then the figure's laps start
	await lib.start(R, func(): return not lib.talking(R) and R.P.pos.distance_to(roof) < 6.0, Vector3(0.6, 0.0, 0.8))
	var bends: Array = []
	for id in ["c_e2_bend1", "c_e2_bend2", "c_e2_bend3", "c_e2_bend4"]:
		bends.append(S.anchor(id))
	mid = (bends[0] + bends[1] + bends[2] + bends[3]) / 4.0
	samples = []
	for i in 4:
		for k in 4:
			samples.append((bends[i] as Vector3).lerp(bends[(i + 1) % 4], k / 4.0) + Vector3(0, 0.6, 0))
	her = R.P.pos
	# the inn roof's edge toward the laps: step from her toward the course until the roof under the step drops away
	var to := Vector3(mid.x - her.x, 0.0, mid.z - her.z).normalized()
	var edge := her
	for i in 60:
		var q := her + to * (0.5 * i)
		var hit := _ray(R, Vector3(q.x, her.y + 12.0, q.z), Vector3(q.x, her.y - 30.0, q.z))
		if hit.is_empty() or float(hit["position"].y) < her.y - 2.5:
			break
		edge = Vector3(q.x, float(hit["position"].y), q.z)
	# lens candidates. From the inn roof itself the street walls hide the whole course (0 of 16 points, take 1–2), so:
	# the roof edge first (kept if it ever sees the course), then high over the course's outside corners and over the
	# block it rings, 18–20 m above the line (above the eaves: a lower lens over the east street had an eave across the
	# top of the frame). Score = points of the line seen + points 8 m above them seen (the upper frame clear), and a
	# lens with geometry within 2.5 m is out.
	var cands := [edge - to * 0.6 + Vector3(0, 1.6, 0),
		Vector3(bends[0].x + 9.0, mid.y + 19.0, bends[0].z + 8.0), Vector3(bends[3].x + 9.0, mid.y + 19.0, bends[3].z - 8.0),
		Vector3(bends[1].x - 9.0, mid.y + 19.0, bends[1].z + 8.0), mid + Vector3(0, 21.0, 0)]
	var best := 0
	var best_n := -1
	var seen: Array = []
	for ci in cands.size():
		var cp: Vector3 = cands[ci]
		var clear := true
		for d in [Vector3.RIGHT, Vector3.LEFT, Vector3.UP, Vector3.DOWN, Vector3.FORWARD, Vector3.BACK]:
			if not _ray(R, cp, cp + d * 2.5).is_empty():
				clear = false
		var n := 0
		for smp in samples:
			if _ray(R, cp, smp).is_empty():
				n += 1
			if _ray(R, cp, smp + Vector3(0, 8.0, 0)).is_empty():
				n += 1
		seen.append(n if clear else -n)
		if clear and n > best_n:
			best = ci
			best_n = n
	lens = cands[best]
	# she stands at the edge watching, just right of the lens
	var right := Vector3(-to.z, 0.0, to.x)
	if best == 0:
		R.P.teleport(edge - to * 0.3 - right * 1.4 + Vector3(0, 0.05, 0), false)
		R.P.yaw = atan2(to.x, to.z)
	# the figure into the bend-1 street (it starts each lap at the gate)
	lib.fast(R, true)
	await R.until(func():
		var f = lib.npc("saya")
		return f is Vector3 and (f as Vector3).distance_to(bends[0]) < 16.0, 12.0)
	lib.fast(R, false)
	R.note("roof %s, edge %s, lens %d %s (score %s of %d), she %s, figure %s" % [roof, edge, best, lens, str(seen),
		samples.size() * 2, R.P.pos, str(lib.npc("saya"))])


func _ray(R, a: Vector3, b: Vector3) -> Dictionary:
	var q := PhysicsRayQueryParameters3D.create(a, b)
	if R.P.body:
		q.exclude = [R.P.body.get_rid()]
	return R.P.body.get_world_3d().direct_space_state.intersect_ray(q)


func camera(R, _t: float):
	var f = lib.npc("saya")
	if _k != R.t:
		_k = R.t
		var want: Vector3 = (f as Vector3).lerp(mid, 0.15) if f is Vector3 else mid
		_look = want if _look == Vector3.INF else _look.lerp(want, 1.0 - exp(-(1.0 / 60.0) / 0.45))
	return view(lens, _look, 34.0 if lens.y > her.y else 44.0)


var samples: Array = []
var lens := Vector3.ZERO


func frame(R, t: float) -> void:
	if absf(fmod(t + 10.0, 1.0)) < 0.5 / 60.0:
		R.note("figure %s" % str(lib.npc("saya")))
