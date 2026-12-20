extends RefCounted
## ep1-05 · 草原上的考验 (docs/story/scripts/ep1-05.md): the rules and the clap before Fran's storm (c_e1_clap); after it,
## the breakdown (c_e1_breakdown: the ice butterfly, the crown of weeds to dodge or wear (ep1_crown), the fireball, the
## face, the hug and her first outburst); that evening the truth by the fire bowl (c_e1_hearth: the parents' request,
## then what Fran counted, read from ep1_endured and ep1_refused); the next morning she makes breakfast her own way while
## Fran dozes at the table (c_e1_cook: yesterday's bread or the bitter weeds, ep1_breakfast), fills the kettle and lights
## the fire bowl (two kit cast_at steps) and serves it (c_e1_weeds, a talk). The trial's honest is data and text only.

const Tricks := preload("res://systems/story/client/clearing_magic.gd")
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
	var clap := preload("res://systems/story/client/trial_clap.gd").new()
	await clap.play(B,ok)


static func _breakdown(B, ok: Callable) -> void:
	var P = G.sys("player")
	var C = G.sys("cast")
	var Y = B.year
	if P:
		var to = C.pos_of("fran") if C else null
		P.stage_seat(P.pos, B.face_to(P.pos, to) if to is Vector3 else P.yaw, true)
	await B.say("c_e1_breakdown", {"narration":func(): return Tricks.pupil(P)})
	if not ok.call():
		return
	# one try after another: the ice butterfly circles her; she may catch it
	var caught: bool = await Y.ice_task(ok)
	if not ok.call():
		return
	await B.say("c_e1_iceCaught" if caught else "c_e1_iceMelt")
	if not ok.call():
		return
	await B.say("c_e1_crown")
	if not ok.call():
		return
	if P:
		P.stage_seat()
	var how: String = await Y.crown_task(ok)
	if not ok.call():
		return
	# The pupil turns to Fran on this line. Frame the end of that turn
	# even when she was looking away during the toss.
	var crown_view := {}
	if how == "worn" and P:
		var toward = C.pos_of("fran") if C else null
		crown_view = Tricks.shot(P.actor,Vector3(0,1.288,0),Vector3(-0.67,0.35,1.65),32.0,
			toward if toward is Vector3 else Vector3.INF)
	await B.say("c_e1_crownWorn" if how == "worn" else "c_e1_crownDodged", Tricks.frame(crown_view))
	if how == "worn":
		Y.crown_off()
	if not ok.call():
		return
	var view: Dictionary = Y.fireball_show()
	await B.say("c_e1_fireball",Tricks.frame(view))
	Y.fire_stop()
	if not ok.call():
		return
	var teacher = C.actor("fran") if C else null
	var face := Tricks.shot(teacher,Vector3(0,1.287,0),Vector3(-0.46,-0.079,1.56),29.0)
	await B.say("c_e1_face",{"insert":face.merged({"object_only":true}) if face else {}})
	if not ok.call():
		return
	var options: Dictionary = Y.pair.begin(B,C,P)
	await B.say("c_e1_hug",options)
	Y.pair.clear()
	if P and ok.call():
		P.stage_seat()
