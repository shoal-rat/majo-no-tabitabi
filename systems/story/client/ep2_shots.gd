extends Node
## Off-screen stills of chapter two's client scenes (a look aid, not part of play):
##   tools/shot.sh ep2 99999 -- --ep2-shots[=m3|m4|m5|m6]
## Started by the ep2 stage when the param is there; an off-screen run starts a new journey with saving off. Each still
## jumps the story to a step, sets its hour, places her and the camera, waits, and saves .tmp/shots/ep2_<name>.png;
## then the game quits.

const X = preload("res://systems/story/client/ep2_lib.gd")
const CITY := Vector3(-2165.0, 70.0, -560.0)

var S
var _go := false


func _init(story) -> void:
	S = story
	name = "ep2_shots"


func _ready() -> void:
	_run.call_deferred()


func _f(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _run() -> void:
	if _go:
		return
	_go = true
	var Q = G.sys("quests")
	var sv = G.sys("save")
	# the journey the off-screen run started
	for i in 900:
		if Q and S.current() is Dictionary and G.mode == "play":
			break
		await get_tree().process_frame
	await _f(30)
	Q.debug_skip_to("mages", "lake")
	sv.set_flag("majo_trial_lake", true)
	var W = G.sys("world")
	if W and not W.flooded:
		W.set_flooded(true)
	await _f(10)
	var A := func(id: String) -> Vector3: return S.anchor(id)
	var fr: Vector3 = A.call("c_e2_fireRing")
	var wm: Vector3 = A.call("c_e2_waymark")
	var pool: Vector3 = A.call("c_e2_pool")
	var lk: Vector3 = A.call("c_e2_lookout")
	var kids: Vector3 = A.call("c_e2_kids")
	var bell: Vector3 = A.call("c_e2_bell")
	var crash: Vector3 = A.call("c_e2_crashSite")
	var crates: Vector3 = A.call("c_e2_crates")
	var nb: Vector3 = A.call("c_e2_noticeBoard")
	var shots: Array = [
		["camp", "c_e2_campSupper", "dusk", fr + Vector3(1.5, 0, 1.1), false, fr + Vector3(4.6, 2.0, 5.2), fr + Vector3(0, 0.5, 0)],
		["gorge", "c_e2_waymark", "afternoon", wm + Vector3(-3, 0, -1), false, wm + Vector3(9, 6, 4),
			wm + Vector3(-0.9389 * 60.0, 10.0, -0.3443 * 60.0)],
		["pool", "c_e2_pool", "afternoon", pool + Vector3(3, 0, 3), false, pool + Vector3(11, 7, 10), pool],
		["ridge", "c_e2_ridge", "afternoon", lk, false, lk + Vector3(3.0, 2.6, 5.0), CITY],
		["gate", "c_e2_applicant", "morning", Vector3(-2149.5, 30, -469.5), false, Vector3(-2147.0, 33.5, -462.0),
			Vector3(-2160.0, 36.0, -490.0)],
		["race", "c_e2_race", "afternoon", kids + Vector3(1.2, 0, 2.6), true, kids + Vector3(4.0, 2.0, 7.0), kids],
		["canyon", "c_e2_race", "afternoon", kids + Vector3(0, 0, 2.6), true, Vector3(-2150.0, 82.0, -470.0),
			Vector3(-2160.0, 72.0, -625.0)],
		["bell", "c_e2_deskBell", "dusk", bell + Vector3(0, -1.36, 1.6), false, bell + Vector3(2.4, 0.9, 2.6), bell],
		["crash", "c_e2_mossPatch", "night", crash + Vector3(-1.5, 0.2, -1.0), false, crash + Vector3(-7.0, 7.0, -7.0), crash],
		["yard", "c_e2_yard", "night", crates + Vector3(-2.5, 0, -1.5), false, crates + Vector3(-7.0, 3.0, -5.0),
			crates + Vector3(-1.0, 2.0, 1.0)],
		["dinner", "c_e2_dinner", "night", Vector3(-2116.5, 30, -506.6), false, Vector3(-2117.0, 32.4, -504.4),
			Vector3(-2123.0, 30.6, -511.0)],
		["notice", "c_e2_notice", "night", nb + Vector3(2.2, 0, -1.6), false, nb + Vector3(3.2, 1.7, 1.2), nb + Vector3(0, 1.4, 0)],
		# the web's own room, to compare the floor
		["webroom", "room", "night", Vector3(-2116.0, 30.0, -521.0), false, Vector3(-2113.5, 31.8, -518.5),
			Vector3(-2117.0, 30.6, -522.5)],
	]
	var only := str(G.params.get("ep2-shots", ""))
	var m4 := not (only in ["m3", "m5", "m6"])
	if only == "m4" or only == "m5" or only == "m6":
		shots.clear()
	# the trays' two far balconies (each faces its own street)
	var sc: Vector3 = A.call("c_e2_scribe")
	var lb: Vector3 = A.call("c_e2_laundry")
	var scribe_shot := ["scribe", "c_e2_tray1", "morning", sc + Vector3(-2.4, 0.4, 0.8), true, sc + Vector3(-9.0, 1.5, 7.0),
		sc + Vector3(0, -0.5, 0), "tray"]
	var laundry_shot := ["laundry", "c_e2_tray2", "morning", lb + Vector3(0.54, 0.4, -2.95), true,
		lb + Vector3(9.0, 2.0, -2.6), lb + Vector3(0, 0.6, -1.5), "tray"]
	if only == "m6":
		# round 4 M6: the hatch launch, the lesson's high lane, the far balconies, the keep's top from outside
		var ht: Vector3 = A.call("c_e2_hatch") + Vector3(0, 0.4, 0)
		var l1: Vector3 = A.call("c_e2_lane1")
		var bt: Vector3 = A.call("c_e2_belfry")
		var kt: Vector3 = A.call("c_e2_keepTop")
		shots.append_array([
			["hatchLaunch", "c_e2_race", "afternoon", ht + Vector3(-4.0, -2.5, 5.0), true, ht + Vector3(-7.0, 1.0, 9.5),
				ht + Vector3(-1.5, -0.5, 1.5), "hatchman"],
			["laneLap", "c_e2_lesson", "morning", l1, true, l1 + Vector3(7.0, 3.0, 6.0), l1 + Vector3(-14.0, -6.0, -3.0), "follow"],
			scribe_shot,
			laundry_shot,
			["raceTop", "c_e2_raceEnd", "afternoon", bt + Vector3(1.5, 0, 4.0), true, bt + Vector3(10.0, 5.0, 9.0), bt + Vector3(0, 1.0, -2.0)],
			["keepRing", "c_e2_lesson", "morning", kt, true, kt + Vector3(9.0, 2.0, 12.0), kt + Vector3(0, -5.0, -6.0), "air"],
			["hatchRoof", "c_e2_streetTile", "afternoon", A.call("c_e2_kids"), true, ht + Vector3(0.6, 11.0, 2.0), ht + Vector3(0, -0.3, 0), "air"],
		])
	if only == "m5":
		# round 4's additions: the race lane over the roofs, the keep's top, the yard's drainpipe, the canyon laps
		var rw: Vector3 = A.call("c_e2_roofW")
		var rsw: Vector3 = A.call("c_e2_roofSW")
		var bf: Vector3 = A.call("c_e2_belfry")
		var dr: Vector3 = A.call("c_e2_drain")
		var kt: Vector3 = A.call("c_e2_keepTop")
		var c3: Vector3 = A.call("c_e2_canyon3")
		var c4: Vector3 = A.call("c_e2_canyon4")
		shots.append_array([
			["raceW", "c_e2_raceRun", "afternoon", rw + Vector3(4.0, 0, 6.0), true, rw + Vector3(12.0, 7.0, 16.0), rsw],
			["raceTop", "c_e2_raceEnd", "afternoon", bf + Vector3(1.5, 0, 4.0), true, bf + Vector3(10.0, 5.0, 9.0), bf + Vector3(0, 1.0, -2.0)],
			["drain", "c_e2_drain", "night", dr + Vector3(-0.6, 0, -1.4), false, dr + Vector3(-3.6, 2.0, 2.4), dr + Vector3(1.2, 1.4, 0.4)],
			["chaseTop", "c_e2_kidsChase", "afternoon", kt + Vector3(0, 0, 4.0), true, A.call("c_e2_canyon2") + Vector3(0, 10.0, 8.0), kt],
			["canyonLap", "c_e2_lesson", "morning", c3 + Vector3(2.0, 0, 4.0), true, c3 + Vector3(6.0, 8.0, 22.0), c4],
		])
	if m4:
		var b1: Vector3 = A.call("c_e2_bend1")
		var aw: Vector3 = A.call("c_e2_awning1")
		var roof: Vector3 = A.call("innRoof")
		var laps: Vector3 = A.call("c_e2_laps")
		var kh: Vector3 = A.call("c_e2_kitchen")
		var tr: Vector3 = A.call("c_e2_terrace")
		var mn: Vector3 = A.call("c_e2_menderSpot")
		var sk: Vector3 = A.call("c_e2_mockSky")
		shots.append_array([
			["lesson", "c_e2_lesson", "morning", b1 + Vector3(0, 0, 9.0), true, b1 + Vector3(-2.5, 4.5, 22.0), b1, "ring"],
			["dawn", "c_e2_dawnRoof", "dawn", roof + Vector3(1.2, 0.3, 0.0), false, roof + Vector3(5.5, 2.4, 2.5), laps + Vector3(10.0, 0, 0), "laps"],
			["hatch", "c_e2_tray1", "morning", kh + Vector3(-2.6, 2.8, 0), true, kh + Vector3(-9.0, 4.0, 4.5), kh + Vector3(-2.6, 1.2, 0), "tray"],
			scribe_shot,
			laundry_shot,
			["terrace", "c_e2_tray3", "morning", tr + Vector3(0, 0.6, 3.0), true, tr + Vector3(6.0, 4.0, 8.0), tr, "tray"],
			["mender", "c_e2_mender", "afternoon", mn + Vector3(1.4, 0, 1.4), false, mn + Vector3(5.0, 3.0, 6.5), mn + Vector3(0, 1.0, 0)],
			["mock", "c_e2_mock", "dawn", sk + Vector3(4.0, 16.0, 6.0), true, sk + Vector3(14.0, 21.0, 26.0), sk + Vector3(0, 15.0, 0), "riders"],
		])
	var P = X.player()
	var cam = G.sys("camera")
	var extra: Array = []
	for sh in shots:
		if only != "" and only != "1" and not (only in ["m3", "m4", "m5", "m6"]) and not str(sh[0]).begins_with(only):
			continue
		Q.debug_skip_to("mages", str(sh[1]))
		await _f(5)
		if only == "m5" and S.dialogue.active:
			S.dialogue.reset()   # a still, not the scene: the step's opening box is let go
		S.beats.hour(str(sh[2]), false)
		if P:
			if sh[4] and not P.on_broom:
				P.mount_broom()
			elif not sh[4] and P.on_broom:
				P.dismount_broom("ground")
			# the M4 stills keep her in the air on her broom where the shot says so
			P.teleport(sh[3], not (sh.size() > 7 and sh[4]))
		await _f(40)   # the stage builds the area near her (polled twice a second)
		if sh.size() > 7:
			extra = _extra(str(sh[7]), P)
		if cam:
			cam.cinematic(_clear(sh[6], sh[5]), sh[6], 0.0)
		await _f(50)
		print("[ep2 shots] %s: she at %s, on broom %s" % [sh[0], P.pos if P else null, P.on_broom if P else null])
		if str(sh[0]) == "hatchLaunch" and X.stage():
			print("[ep2 shots]   hatch %s, he at %s" % [X.stage()._hatch, G.sys("cast").pos_of("e2Hatchman")])
		G.sys("debug").capture("ep2_" + str(sh[0]))
		if cam:
			cam.release()
		for n in extra:
			if is_instance_valid(n):
				n.queue_free()
		extra = []
	# a line with a new speaker's painted portrait
	if only == "m4" or only == "talk4":
		Q.debug_skip_to("mages", "c_e2_tray2")
		await _f(40)
		S.dialogue.play("c_e2_tray2_a", {"npc": "e2Laundry"})
		await _f(150)
		G.sys("debug").capture("ep2_talk4")
	if only == "" or only == "1" or only == "m3" or only == "talk":
		Q.debug_skip_to("mages", "c_e2_race")
		await _f(40)
		S.dialogue.play("c_e2_race_a", {"npc": "e2KidA"})
		await _f(150)
		G.sys("debug").capture("ep2_talk")
	await _f(5)
	get_tree().quit()


## What a scene would show at that moment (its own props are the scene's): the next ring, Saya on her laps, the tray
## under her broom, the riders over the field. Returns nodes to free after the still.
func _extra(kind: String, P) -> Array:
	var C = G.sys("cast")
	var stg = X.stage()
	if stg:
		for id in ["saya", "e2KidA", "e2KidB", "e2KidC"]:
			stg.hold[id] = true
	match kind:
		"ring":
			return [X.marker(S.anchor("c_e2_bend1"), S.anchor("c_e2_bend2") - S.anchor("c_e2_bend1"))]
		"laps":
			if C:
				var c: Vector3 = S.anchor("c_e2_laps")
				C.air_pose("saya", c + Vector3(10.0, 0.6, 0.0), 0.0, true)
		"tray":
			var T: Dictionary = load("res://systems/story/client/ep2_trays.gd")._tray()
			var tp: Vector3 = P.pos + Vector3(0, 0.9 - 2.1, 0)
			(T.root as Node3D).global_position = tp
			for k in T.cups.size():
				var a: float = TAU * k / float(T.cups.size()) + 0.5
				(T.cups[k] as Node3D).global_position = tp + Vector3(cos(a) * 0.15, 0.06, sin(a) * 0.15)
			var th: MeshInstance3D = T.thread
			th.global_position = tp + Vector3(0, 1.05, 0)
			th.scale = Vector3(1, 2.1, 1)
			return [T.root]
		"hatchman":
			# the roof window's beat mid-dash, held still (an off-screen frame can be long): the lid open, he is half
			# way from it to her
			if stg:
				var top: Vector3 = stg._hatch_top
				var to: Vector3 = (P.pos - top).normalized()
				stg._hatch = {"phase": "cross", "t": -100.0, "from": top.lerp(P.pos, 0.55) + Vector3(0, 1.0, 0), "dir": to,
					"spd": 0.0, "reach": 99.0}
				stg.hatch_result = "held"
				if is_instance_valid(stg._hatch_lid):
					stg._hatch_lid.rotation.x = -1.6
				stg._hatch_hide(G.sys("cast").get_npc("e2Hatchman") if G.sys("cast") else null, false)
		"follow":
			if C:
				var l1: Vector3 = S.anchor("c_e2_lane1")
				C.air_pose("saya", l1 + Vector3(4.5, 0.3, 0.8), -PI / 2.0 - 0.1, true)
		"riders":
			if C:
				var c: Vector3 = S.anchor("c_e2_mockSky")
				var ids := ["saya", "e2KidA", "e2KidB", "e2KidC"]
				for i in ids.size():
					var a: float = TAU * i / float(ids.size()) + 0.4
					C.air_pose(ids[i], c + Vector3(cos(a) * 9.0, 13.0 + i * 2.5, sin(a) * 9.0), a + PI, true)
	return []


## The camera spot pulled in front of any wall between it and what it looks at.
func _clear(look: Vector3, want: Vector3) -> Vector3:
	var w3 := get_viewport().get_world_3d()
	var from := look + (want - look).normalized() * 0.8   # off the surface the look point may sit on
	var hit := w3.direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from, want))
	if hit.has("position"):
		return (hit.position as Vector3) + (look - want).normalized() * 0.6
	return want
