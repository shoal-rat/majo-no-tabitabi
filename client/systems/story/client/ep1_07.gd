extends RefCounted
## ep1-07 · 星辰胸针 (docs/story/scripts/ep1-07.md): after the naming Fran packs (c_e1_packing, a talk) and Elaina ties
## her trunk onto her broom (c_e1_trunk, the kit's tie); Fran tries the load in one tight turn (c_e1_turn); where they
## first met she rises on her broom, Elaina sends the butterflies up round her with a gentle wind (ep1_lift) and waves
## until she is gone (c_e1_glade).

const Stage := preload("res://systems/story/client/ep1_stage.gd")


static func play(S, step: Dictionary, ok: Callable) -> void:
	var B = Stage.of(S)
	var Y = B.year
	match str(step.get("id", "")):
		"c_e1_packing":
			await B.say("c_e1_packing", {"npc":"fran","inserts":Y.luggage.pack_shots()})
		"c_e1_turn":
			await Y.fran_turn()
			if ok.call():
				await B.say("c_e1_turn")
				if ok.call() and S.vars() is Dictionary:
					# The quest autosaves before its next draw. Keep this
					# first frame distinct from legacy saves at the clover.
					S.vars()[Y.luggage.PATH_KEY] = {"leg":1,"u":0.0}
		"c_e1_glade":
			await B.say("c_e1_glade")
			if not ok.call():
				return
			await Y.goodbye.rise(ok)
			if not ok.call() or not await Y.goodbye.lift(ok):
				return
			await B.say("c_e1_liftOk", Y.goodbye.butterflies())
			if not ok.call():
				return
			if await Y.goodbye.wave(ok) and ok.call():
				await Y.goodbye.home(ok)
