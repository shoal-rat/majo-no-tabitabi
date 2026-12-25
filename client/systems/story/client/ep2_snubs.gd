extends RefCounted
## ep2-06 · 三次冷遇 — three snubs she does not understand yet (docs/story/scripts/ep2-06.md).
##   c_e2_priceBoard  the canteen's chalk board: what she orders (ledger ep2_order: soup | chicken), then the web's inquire
##   c_e2_scale       the jeweller's brass scale: the stone weighs true; his eyes go to her collar (then the web's jeweller)
##   c_e2_innHatch    the grand inn's roof hatch is locked to her too; she writes the pattern down (journal note
##                    c_e2_clue_snubs, a clue card for the thinking board in ep2-14)

const X = preload("res://systems/story/client/ep2_lib.gd")
const Hands = preload("res://systems/story/client/ep2_hands.gd")


static func play(S, step: Dictionary, ok: Callable) -> void:
	var stg = X.stage()
	if stg:
		stg.ensure("gate")
	match str(step.get("id", "")):
		"c_e2_priceBoard":
			var ctx = await X.say("c_e2_priceBoard_a")
			if not ok.call():
				return
			var chicken := X.choice(ctx) == 1
			X.lset("order", "chicken" if chicken else "soup")
			await X.say("c_e2_priceBoard_chicken" if chicken else "c_e2_priceBoard_soup")
		"c_e2_scale":
			var sc: Vector3 = S.anchor("c_e2_scale")
			X.sfx("bell_small", sc + Vector3(0, 1.2, 0), 0.35, 1.9)
			await Hands.weigh(S, ok)
			if not ok.call():
				return
			await X.say("c_e2_scale_a", {"npc": "jeweller"})
		"c_e2_innHatch":
			var h: Vector3 = S.anchor("c_e2_grandHatch")
			# she tugs: the lid rattles in its frame and stays shut
			for k in 3:
				X.sfx("whoosh", h, 0.25, 2.4)
				if not await X.wait(ok, 0.22):
					return
			await Hands.pane(S, ok)
			if not ok.call():
				return
			await X.say("c_e2_innHatch_a")
			if not ok.call():
				return
			X.flag("c_e2_clue_snubs")
			X.coach("clue", {"title": G.t("story.notes.c_e2_clue_snubs.title")}, 4.5)
