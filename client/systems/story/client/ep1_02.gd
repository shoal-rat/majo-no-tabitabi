extends RefCounted
## ep1-02 · 三扇门 (docs/story/scripts/ep1-02.md): the herb stall's blue jar, the clock house's weathervane and the talk at
## the fountain. Steps c_e1_herbs, c_e1_vane, c_e1_gossip (the examiner's refusal is the trial's own step, rewritten).
## Story var ep1_jars (jars broken; the herbalist and the gossip read it).

const Stage := preload("res://systems/story/client/ep1_stage.gd")


static func play(S, step: Dictionary, ok: Callable) -> void:
	var B = Stage.of(S)
	match str(step.get("id", "")):
		"c_e1_herbs":
			await _herbs(S, B, ok)
		"c_e1_vane":
			await _vane(S, B, ok)
		"c_e1_gossip":
			await _gossip(S, B, ok)


## The jar on the top shelf: strength is distance. Close, it leaps off and shatters; far, it rocks; between, it floats
## down onto the padded dish beside her.
static func _herbs(_S, B, ok: Callable) -> void:
	await B.say("c_e1_herbs", {"insert": B.props.close_up("mint"), "insert_line": 2})
	if not ok.call():
		return
	var P = B.props
	B.present_shelf()
	var said := {"weak": false}
	var on := func(kind: String, _misses: int) -> bool:
		match kind:
			"ok":
				B.coach({})
				P.jar_gust("ok", B.last_dir())
				return await B.hold(2.6, ok)
			"strong":
				P.jar_gust("strong", B.last_dir())
				B.ladd("ep1_jars")
				if not await B.hold(0.7, ok):
					return false
				await B.say("c_e1_jarSmash1" if int(B.lget("ep1_jars")) == 1 else "c_e1_jarSmash",
					{"insert": P.close_up("spilled")})
				while ok.call() and P.jar_busy():
					if not await B.hold(0.2, ok):
						return false
				return false
			_:
				P.jar_gust("weak", B.last_dir())
				if not said.weak:
					said.weak = true
					await B.say("c_e1_jarWeak", {"insert": P.close_up("mint")})
				else:
					B.toast(G.t("story.ep1.weak"))
				return false
	var done: bool = await B.wind_task(ok, {"get": func(): return null if P.jar_busy() else P.at("jar"), "a": 3.0,
		"b": 8.0, "r": 1.0, "wide": [2.0, 12.0], "task": "story.ep1.task.jar", "hint": "c_e1_jarHint", "on": on})
	if not done or not ok.call():
		return
	await B.say("c_e1_herbsEnd", {"insert": P.close_up("served")})
	if int(B.lget("ep1_jars")) >= 1 and ok.call():
		await B.say("c_e1_herbsJar")
	if ok.call():
		await B.say("c_e1_herbsLast")


## The clock-house witch: hold the rooster's beak toward the north hills (wind from the north: she blows from the north
## side) while she counts to five; the west breeze swings it back.
static func _vane(_S, B, ok: Callable) -> void:
	await B.say("c_e1_vane", {"insert": B.props.close_up("rooster"), "insert_line": 2})
	if not ok.call():
		return
	var done: bool = await B.vane_task(ok)
	if done and ok.call():
		var close := G.t("story.ep1.vaneThree" if B._vane.need == 3 else "story.ep1.vaneFive")
		await B.say("c_e1_vaneEnd", {"vars": {"lastCount": close}})
		if ok.call() and B.props.fountain:
			# From the clock house a straight line to the fountain goes
			# through the corner shop. Look along the open side of the lane.
			var pool: Vector3 = B.props.fountain.global_position
			var spot: Vector3 = B.place("c_e1_gossipSpot")
			var approach: Vector3 = B._listen.approach(B.P().pos, pool, spot) if B.P() else spot
			B.frame_exit(approach, -0.084)


## The fountain: their talk heard through once without interrupting them.
static func _gossip(_S, B, ok: Callable) -> void:
	var done: bool = await B.listen_task(ok)
	if done and ok.call():
		await B.say("c_e1_gossipEnd")
		if ok.call():
			# The edge itself is behind the corner house. Look through
			# the opening by the water. Keep the actual forest on the compass.
			var green: Vector3 = B.props.fountain.global_position + Vector3(-15.0, 0, -7.3)
			if B.P():
				var forest: Vector3 = B.place("c_e1_forestEdge")
				green = B._listen.departure(G.sys("camera"), B.P().pos, forest)
			B.frame_exit(green, -0.11)
