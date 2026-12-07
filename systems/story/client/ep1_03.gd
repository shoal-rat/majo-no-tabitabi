extends RefCounted
## ep1-03 · 蝴蝶与晾衣绳 (docs/story/scripts/ep1-03.md): the butterflies lead her in through the wood to the washing line,
## where Fran lies in the grass; the first meeting and its choice (going home is asked as often as she likes; each time
## counts in ep1_goHome). The forest edge before it is a plain reach step; the trial's request follows.

const Stage := preload("res://systems/story/client/ep1_stage.gd")


static func play(S, step: Dictionary, ok: Callable) -> void:
	var B = Stage.of(S)
	if str(step.get("id", "")) == "c_e1_butterflies":
		await _butterflies(S, B, ok)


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
