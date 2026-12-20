extends RefCounted
## ep1-03 · 蝴蝶与晾衣绳 (docs/story/scripts/ep1-03.md): the butterflies lead her in through the wood to the washing line,
## where Fran sits in the grass; the first meeting and its choice (going home is asked as often as she likes; each time
## counts in ep1_goHome). The trial's next two interactions stay here in the yard.

const Stage := preload("res://systems/story/client/ep1_stage.gd")


static func play(S, step: Dictionary, ok: Callable) -> void:
	var B = Stage.of(S)
	match str(step.get("id", "")):
		"c_e1_butterflies":
			await _butterflies(S, B, ok)
			if ok.call() and B.P().pos.distance_squared_to(B.place("c_e1_fallen")) > 2.25:
				B.frame_exit(B.place("c_e1_fallen"), -0.41)
		"request", "chores":
			await _linen(B, step, ok)


static func _linen(B, step: Dictionary, ok: Callable) -> void:
	var pick: bool = step.id == "request"
	var opts := {"npc": "fran" if pick else ""}
	var place: Vector3 = B.place(step.anchor)
	var bundle = B.props.linen
	if bundle:
		opts["insert"] = bundle.take() if pick else bundle.lower()
		B.sfx("pickup" if pick else "ui_confirm")
	var player = B.P()
	if player and player.grounded and not player.on_broom:
		player.play_action("interact", {"face": place})
	await B.say(step.id, opts)
	if ok.call():
		B.frame_exit(B.place("c_e1_dry" if pick else "c_e1_tableFran"), -0.21)


static func _butterflies(_S, B, ok: Callable) -> void:
	await B.say("c_e1_butterflies")
	if not ok.call():
		return
	var done: bool = await B.trail_task(ok)
	if not done or not ok.call():
		return
	# the cloud settles on Fran's fingers and hat brim
	var C = G.sys("cast")
	var at = C.pos_of("fran") if C else null
	if at is Vector3:
		B.props.cloud_on((at as Vector3) + Vector3(0, 1.1, 0))
		await B.look_at((at as Vector3) + Vector3(0, 0.8, 0), 1.8)
	if not ok.call():
		return
	await B.say("c_e1_meet")
	while ok.call():
		var r: Dictionary = await B.say("c_e1_meetChoice")
		if not ok.call():
			return
		if r.get("choice") != null and int(r.choice) == 1:
			B.ladd("ep1_goHome")
			await B.say("c_e1_goHome1" if int(B.lget("ep1_goHome")) == 1 else "c_e1_goHome2")
			continue
		await B.say("c_e1_stay")
		break
