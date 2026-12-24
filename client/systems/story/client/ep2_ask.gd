extends RefCounted
## ep2-14 · 打听 and ep2-15 · 一枚金币 — the search as a small investigation (docs/story/scripts/ep2-14.md, ep2-15.md).
##   c_e2_kidsChase  the roof children will not stop to talk: follow them (K4 leaders, a kit follow_trail step) round
##                   the bell keep's top and back to their roof (opening lines: ep2_stage.gd OPENS; a bark at the top)
##   c_e2_kidsTalk   on their roof: the crash looked deliberate, but "she can't fly" (decoy card e2_clumsy)
##   c_e2_sweeper    the old sweeper of the crash street: only tiles came down (card e2_tiles)
##   c_e2_mender     the tile mender on the mended roof: someone went back up there and lifted tiles (card e2_back)
##   c_e2_guardRule  the gate guard: nobody gets in who cannot fly, the inn's two sisters included (card e2_rule)
##   c_e2_think      night, her notes on the desk: the board e2_night, a K3 deduce step (its opening cut and lines:
##                   ep2_stage.gd OPENS)
##   c_e2_coin       before the web clue: the last gold coin, held tight or ready (ledger ep2_coin: held | ready)
##   c_e2_lastSlot   after it: the old witch's own worn brooch (ep2_stage.gd OPENS), then the board e2_brooch (deduce):
##                   her whisper (card e2_whisper) and two night cards answer who, how and when

const X = preload("res://systems/story/client/ep2_lib.gd")
const Hands = preload("res://systems/story/client/ep2_hands.gd")


static func play(S, step: Dictionary, ok: Callable) -> void:
	match str(step.get("id", "")):
		"c_e2_kidsTalk":
			await X.say("c_e2_kidsTalk_a", {"npc": "e2KidA"})
			if ok.call():
				X.card("e2_clumsy")
		"c_e2_sweeper":
			await X.say("c_e2_sweeper_a", {"npc": "e2Sweeper"})
			if ok.call():
				X.card("e2_tiles")
		"c_e2_mender":
			await X.say("c_e2_mender_a", {"npc": "e2Mender"})
			if ok.call():
				await Hands.tiles(S, ok)
			if ok.call():
				X.card("e2_back")
		"c_e2_guardRule":
			await X.say("c_e2_guard_a", {"npc": "gateGuard"})
			if ok.call():
				X.card("e2_rule")
		"c_e2_coin":
			var r := await X.say("c_e2_coin_a")
			if ok.call():
				X.lset("coin", "ready" if X.choice(r) == 1 else "held")
