extends RefCounted
## The logic of the journey's quest steps (web src/story/questdefs.js makeQuests(S)). The steps' data (id, npc, anchor,
## action, prompt, grant) comes from data/gen/quests.json; this file adds the functions the web wrote inline:
##   check(c) -> bool (polled 4×/s in play) · progress(c) -> [n, max] · target(c) -> [Vector3] · done(c) · after()
## and the quest's on_complete(c, skipped). c is quests.ctx_of(): {id, q, s, step, index, vars, restore}.
## The story system (G.sys("story")) is the web's S: anchors, the player, scenes, the spar and the finale.

static func S():
	return G.sys("story")


static func P():
	return G.sys("player")


static func _at(anchor: String, r: float) -> bool:
	var s = S()
	return s != null and s.near(s.anchor(anchor), r)


static func _on_broom() -> bool:
	var p = P()
	return p != null and p.on_broom


static func _flag(k: String) -> bool:
	var sv = G.sys("save")
	return sv != null and sv.flag(k)


static func _toast(key: String, icon: String, dur: float, args := {}) -> void:
	var ui = G.sys("ui")
	if ui:
		ui.toast(G.t(key, args), {"icon": icon, "dur": dur})


## Every step: its marker is where the story places it (S.target).
func attach(qid: String, st: Dictionary) -> void:
	st["target"] = func(c):
		var s = S()
		return [s.target(c.step)] if s else []
	match "%s.%s" % [qid, st.get("id", "")]:
		"apprentice.storm":
			st["progress"] = func(c): return [int(c.vars.get("evaded", 0)), 2]
			st["check"] = func(c): return int(c.vars.get("evaded", 0)) >= 2 or int(c.vars.get("stormHits", 0)) >= 3
		"apprentice.practice":
			st["progress"] = func(c): return [int(c.vars.get("stars", 0)), 3]
			st["check"] = func(c): return int(c.vars.get("stars", 0)) >= 3
		"apprentice.duel":
			st["check"] = func(c):
				var s = S()
				return str(c.vars.get("franResult", "")) != "" and _flag("majo_trial_lake") and s != null and not s.finale.active
		"apprentice.promise":
			st["done"] = func(_c):
				var ui = G.sys("ui")
				if ui:
					ui.banner(G.t("story.ui.next"), G.t("story.ui.road"))
		"mages.lake":
			st["check"] = func(c): return _lake(c)
		"mages.wilds":
			st["check"] = func(_c): return _on_broom() and _at("wilds", 115.0)
		"mages.gate":
			st["check"] = func(_c):
				var s = S()
				var p = P()
				if s == null or p == null or not p.on_broom:
					return false
				var a: Vector3 = s.anchor("gate")
				# the great gate's arch is 13 m wide and 22.5 m high (data city-life GATE)
				return absf(p.pos.x - a.x) < 6.0 and absf(p.pos.z - a.z) < 8.0 and p.pos.y < a.y + 21.0
		"mages.collision":
			st["check"] = func(c):
				var s = S()
				var p = P()
				if s and p and not s.busy and p.on_broom and _at("roof", 18.0) and absf(p.pos.y - s.anchor("roof").y - 4.0) < 11.5:
					s.crash(c)
				return false
		"mages.repair":
			st["after"] = func(): _toast("story.ui.lost", "item", 3.5)
		"mages.course":
			st["progress"] = func(c): return [int(c.vars.get("rings", 0)), 3]
			st["check"] = func(c): return int(c.vars.get("rings", 0)) >= 3


## The lake: once she is over it on the broom the eclipse begins; the step ends at its peak.
static func _lake(c: Dictionary) -> bool:
	var s = S()
	if not c.vars.get("overLake", false) and _on_broom() and _at("lakeCrossing", 86.0):
		c.vars["overLake"] = true
		if s:
			s.begin_eclipse()
		_toast("story.ui.observe", "sun", 5.0)
		if s:
			s.save()
	return bool(c.vars.get("overLake", false)) and _flag("journey_eclipse_peak")


func attach_quest(qid: String, q: Dictionary) -> void:
	if qid == "mages":
		q["on_complete"] = func(c, skipped): _mages_done(c, skipped)


## The parting at the gate closes the two episodes: a short epilogue, the credits roll, then free travel.
static func _mages_done(_c, skipped: bool) -> void:
	var s = S()
	if s:
		s.grant({"flags": ["majo_finished"]})
	var banner := func():
		var ui = G.sys("ui")
		if ui:
			var inp = G.sys("input")
			var key: String = inp.key_label("journal") if inp and inp.has_method("key_label") else "J"
			ui.banner(G.t("story.ui.end"), G.t("story.ui.paths", {"journal": key}))
	var ui = G.sys("ui")
	if skipped or ui == null or not ui.has_method("show_ending") or s == null:
		banner.call()
		return
	s.run_epilogue(banner)
