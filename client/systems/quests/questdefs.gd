extends RefCounted
## The logic of the journey's quest steps (web src/story/questdefs.js makeQuests(S), web 079f11a: episode one, episode
## two at the novel's depth, episode three). The steps' data (id, npc, anchor,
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


static func _count(m) -> int:
	return m.size() if m is Dictionary else 0


## A beat module's targets for steps with several places to go (mages_beats / flowers_beats targets(c)), else null.
static func _beat_targets(qid: String, c):
	var s = S()
	if s == null:
		return null
	var b = s.flowers if qid == "flowers" else s.beats
	if b == null or not b.has_method("targets"):
		return null
	var v = b.targets(c)
	return v if v is Array and not v.is_empty() else null


static func _dlg(id: String, npc := "") -> void:
	var s = S()
	if s and s.dialogue:
		s.dialogue.play(id, {"npc": npc} if npc != "" else {})


## Every step: its marker is where the story places it (S.target), or the beat module's list of places.
func attach(qid: String, st: Dictionary) -> void:
	st["target"] = func(c):
		var bt = _beat_targets(qid, c)
		if bt != null:
			return bt
		var s = S()
		return [s.target(c.step)] if s else []
	match "%s.%s" % [qid, st.get("id", "")]:
		"apprentice.storm":
			# Keep the location on approach. Once the attacks begin
			# the vertical quest beam would cover the descending feather.
			st["target"] = func(_c):
				var s = S()
				if not s or (_at("franTrial",16.0) and not _on_broom()):
					return []
				return [s.anchor("franTrial")]
			st["progress"] = func(c): return [int(c.vars.get("evaded", 0)), 2]
			st["check"] = func(c): return int(c.vars.get("evaded", 0)) >= 2 or int(c.vars.get("stormHits", 0)) >= 3
		"apprentice.practice":
			st["progress"] = func(c): return [int(c.vars.get("stars", 0)), 3]
			st["check"] = func(c): return int(c.vars.get("stars", 0)) >= 3
		"apprentice.duel":
			# The ring is a travel goal. Inside it, follow the opponent,
			# not a second arrow pointing back at the centre.
			st["target"] = func(_c):
				var s = S()
				if not s or s.spar.active or s.finale.active:
					return []
				return [s.anchor("franTrial")]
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
			st["check"] = func(_c): return _flag("wind_post_awake") and _on_broom() and _at("wilds", 115.0)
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
		# ---- episode two as the novel tells it (web questdefs.js, 30 steps)
		"mages.roofs":
			st["progress"] = func(c): return [_count(c.vars.get("signs")), 4]
			st["check"] = func(c): return _count(c.vars.get("signs")) >= 4
		"mages.search":
			st["progress"] = func(c): return [_count(c.vars.get("spots")), 4]
			st["check"] = func(c): return _count(c.vars.get("spots")) >= 4
		"mages.course":
			st["progress"] = func(c): return [int(c.vars.get("rings", 0)), 5]
			st["check"] = func(c): return int(c.vars.get("rings", 0)) >= 5
			st["done"] = func(_c): _dlg("lesson2", "saya")
		"mages.stopStart":
			st["progress"] = func(c): return [int(c.vars.get("stops", 0)), 2]
			st["check"] = func(c): return int(c.vars.get("stops", 0)) >= 2
			st["done"] = func(_c): _dlg("lesson3", "saya")
		"mages.letGo":
			st["progress"] = func(c): return [int(c.vars.get("drops", 0)), 2]
			st["check"] = func(c): return int(c.vars.get("drops", 0)) >= 2
		"mages.bottle":
			st["check"] = func(c):
				var s = S()
				return bool(c.vars.get("rattled", false)) and s != null and not s.busy
		"mages.residents":
			st["progress"] = func(c): return [_count(c.vars.get("asked")), 3]
			st["check"] = func(c):
				var s = S()
				return _count(c.vars.get("asked")) >= 3 and s != null and not s.busy
		# ---- episode three 「如花般的少女」 (web questdefs.js flowers, 15 steps)
		"flowers.woods":
			st["check"] = func(_c):
				var s = S()
				return s != null and not s.busy and _at("woodEdge", 34.0)
			st["done"] = func(_c):
				var s = S()
				if s and s.flowers:
					s.flowers.enter_wood()
		"flowers.canopy":
			st["progress"] = func(c): return [_count(c.vars.get("glints")), 4]
			st["check"] = func(c):
				var s = S()
				return _count(c.vars.get("glints")) >= 4 and s != null and not s.busy
			st["done"] = func(_c): _dlg("canopyDone")
		"flowers.snag":
			st["check"] = func(c): return _var_set(c, "freed")
		"flowers.meadow":
			st["check"] = func(c): return _var_set(c, "seen")
		"flowers.crown":
			# at the north gate, or over the wall straight into the town (the guards are met at the gate all the same)
			st["check"] = func(_c):
				var s = S()
				if s == null or s.busy:
					return false
				var cr: Dictionary = _crown()
				return _at("crownGate", 22.0) or s.near(Vector3(float(cr.x), 0.0, float(cr.z)), float(cr.r) + 4.0)
		"flowers.tour":
			st["progress"] = func(c): return [_count(c.vars.get("spots")), 3]
			st["check"] = func(c):
				var s = S()
				return _count(c.vars.get("spots")) >= 3 and s != null and not s.busy
		"flowers.grey":
			st["check"] = func(c): return _var_set(c, "arrived")
		"flowers.rain":
			st["check"] = func(c): return _var_set(c, "passed")


static func _var_set(c: Dictionary, k: String) -> bool:
	var s = S()
	return bool(c.vars.get(k, false)) and s != null and not s.busy


## 塔冠之国's hilltop ring (web data journey-map CROWN: x, z, r, y)
static func _crown() -> Dictionary:
	var m = G.data("journey-map", {})
	var c = m.get("CROWN") if m is Dictionary else null
	return c if c is Dictionary else {"x": -1250.0, "z": 455.0, "r": 40.0, "y": 50.0}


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
	elif qid == "flowers":
		q["on_complete"] = func(c, skipped): _flowers_done(c, skipped)


## The parting at the gate closes episode two (majo_finished: her wardrobe is hers again) with a title card; episode
## three starts at once (the quest's next). The credits wait for the end of episode three.
static func _mages_done(_c, skipped: bool) -> void:
	var s = S()
	if s:
		s.grant({"flags": ["majo_finished"]})
	var ui = G.sys("ui")
	if not skipped and ui:
		ui.banner(G.t("story.ui.ep2end"), G.t("story.ui.ep2next"))


## Half a year on, the paper read: the epilogue and the credits (once), then free travel (story.gd finish_journey()).
## When the client layer lists a later chapter (data/story/chapters.json) that chapter starts instead and the credits
## wait for the last one. The client shows no trial card and no download entry: the web's `download: true` is not passed.
static func _flowers_done(_c, skipped: bool) -> void:
	var s = S()
	if s == null:
		return
	s.grant({"flags": ["majo_paper"]})
	if s.layer and not s.layer.is_last("flowers"):
		var ui = G.sys("ui")
		if ui and not skipped:
			ui.banner(G.t("story.ui.end"), G.t("story.ui.road"))
		return
	s.finish_journey(skipped)
