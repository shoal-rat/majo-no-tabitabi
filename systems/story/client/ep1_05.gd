extends RefCounted
## ep1-05 · 草原上的考验 (docs/story/scripts/ep1-05.md): the rules and the clap before Fran's storm (c_e1_clap); after it,
## the breakdown (c_e1_breakdown: the ice butterfly, the crown of weeds to dodge or wear (ep1_crown), the fireball, the
## face, the hug and her first outburst); that evening the truth by the fire bowl (c_e1_hearth: the parents' request,
## then what Fran counted, read from ep1_endured and ep1_refused); the next morning she makes breakfast her own way while
## Fran dozes at the table (c_e1_cook: yesterday's bread or the bitter weeds, ep1_breakfast), fills the kettle and lights
## the fire bowl (two kit cast_at steps) and serves it (c_e1_weeds, a talk). The trial's honest is data and text only.

const Stage := preload("res://systems/story/client/ep1_stage.gd")


static func play(S, step: Dictionary, ok: Callable) -> void:
	var B = Stage.of(S)
	match str(step.get("id", "")):
		"c_e1_clap":
			await _clap(B, ok)
		"c_e1_breakdown":
			await _breakdown(B, ok)
		"c_e1_hearth":
			await B.say("c_e1_hearth")
		"c_e1_cook":
			await B.say("c_e1_cook")
			if ok.call() and await B.year.cook_task(ok) and ok.call():
				await B.say("c_e1_cookBread" if str(B.lget("ep1_breakfast")) == "bread" else "c_e1_cookWeeds")


static func _clap(B, ok: Callable) -> void:
	await B.say("c_e1_clap")
	if not ok.call():
		return
	var C = G.sys("cast")
	var at = C.pos_of("fran") if C else null
	if C:
		C.gesture("fran", "cast_raise")
	B.sfx("hit_body")
	if at is Vector3:
		B.burst(at + Vector3(0, 1.4, 0.3), Color("fff3d6"), 0.3)
	await B.wait(0.5)


static func _breakdown(B, ok: Callable) -> void:
	var P = G.sys("player")
	var C = G.sys("cast")
	var Y = B.year
	if P:
		P.play_action("sit_ground", {"lock": 60.0})
	await B.say("c_e1_breakdown")
	if not ok.call():
		return
	# one try after another: the ice butterfly circles her; she may catch it
	var caught: bool = await Y.ice_task(ok)
	if not ok.call():
		return
	await B.say("c_e1_iceCaught" if caught else "c_e1_iceMelt")
	if P:
		P.play_action("sit_ground", {"lock": 60.0})
	if not ok.call():
		return
	await B.say("c_e1_crown")
	if not ok.call():
		return
	var how: String = await Y.crown_task(ok)
	if not ok.call():
		return
	await B.say("c_e1_crownWorn" if how == "worn" else "c_e1_crownDodged")
	if how == "worn":
		Y.crown_off()
	if not ok.call():
		return
	Y.fireball_show()
	await B.say("c_e1_fireball")
	if not ok.call():
		return
	await B.say("c_e1_face")
	if not ok.call():
		return
	# the hug: Fran kneels beside her
	if C and P:
		var at = C.pos_of("fran")
		var to: Vector3 = P.pos
		var side := (at as Vector3 - to) if at is Vector3 else Vector3(1, 0, 0)
		side.y = 0.0
		var spot: Vector3 = to + (side.normalized() if side.length() > 0.1 else Vector3.RIGHT) * 0.6
		C.walk_pose("fran", spot, B.face_to(spot, to))
		C.set_pose("fran", "kneel")
	await B.say("c_e1_hug")
	if C:
		C.set_pose("fran", "")
	if P:
		P.lock_t = 0.0
		P.play_action("idle")
