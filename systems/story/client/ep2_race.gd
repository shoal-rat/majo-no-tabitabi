extends RefCounted
## ep2-04 · 屋顶上的城 — the roof children's race (docs/story/scripts/ep2-04.md).
##   c_e2_race     three children on brooms dare the newcomer: from their roof to the top of the bell keep in the north.
##   c_e2_raceRun  (kit follow_trail, race) they line up, count down and fly the long way: west over the roofs, back
##                 along the south ridge, down into the street canyon and up the keep's face. She flies however she
##                 likes; the kit writes ledger ep2_race: won | lost (stage: the countdown).
##   c_e2_raceEnd  on the keep's top, first or not, the children have their say and dive off between the eaves.

const X = preload("res://systems/story/client/ep2_lib.gd")

const KIDS := ["e2KidA", "e2KidB", "e2KidC"]


static func play(S, step: Dictionary, ok: Callable) -> void:
	var id := str(step.get("id", ""))
	if id == "c_e2_race":
		await X.say("c_e2_race_a", {"npc": "e2KidA"})
		return
	if id != "c_e2_raceEnd":
		return
	var won := str(X.lget("race", "lost")) == "won"
	await X.say("c_e2_race_win" if won else "c_e2_race_lose", {"npc": "e2KidA"})
	if not ok.call():
		return
	await X.say("c_e2_race_b", {"npc": "e2KidA"})
	if not ok.call():
		return
	# off over the church's front and down into the gaps between the eaves (a hop up first, clear of its gable)
	var stg = X.stage()
	var C = G.sys("cast")
	var top: Vector3 = S.anchor("c_e2_belfry")
	if stg:
		for k in KIDS:
			stg.hold[k] = true
	var t := 0.0
	while t < 2.2 and ok.call():
		t += G.get_process_delta_time()
		if C:
			for k in 3:
				C.air_pose(KIDS[k], top + Vector3(-3.0 + k * 3.0, 0.6 + 2.0 * t - 7.0 * t * t, 3.0 + t * 9.0), 0.0, true)
		await G.get_tree().process_frame
