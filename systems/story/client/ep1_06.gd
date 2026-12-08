extends RefCounted
## ep1-06 · 四季 (docs/story/scripts/ep1-06.md): a year of real lessons. Spring, the bottle (c_e1_spring: make it rattle
## and stand; the first fall brings Fran's own, ep1_bottle; then Fran's bottle again, from the broom as she flies by); summer, the rain cloud over the sheets (c_e1_summer: push
## it off with wind or rain it out as hail, ep1_sheets); autumn, three drifts of leaves gusted into the stone ring, then
## the leaf fire in it (c_e1_autumn: the grass
## round it must not burn); winter, the porch lesson (c_e1_winter, then six kit cast_at answers c_e1_theory1..6), then
## the snow off the woodpile lean-to without dropping its three icicles (c_e1_eave: six K2 window props); the
## chase (c_e1_chase, then the kit's follow_trail with Fran leading on her broom).

const Stage := preload("res://systems/story/client/ep1_stage.gd")


static func play(S, step: Dictionary, ok: Callable) -> void:
	var B = Stage.of(S)
	var Y = B.year
	match str(step.get("id", "")):
		"c_e1_spring":
			await B.say("c_e1_spring")
			if not ok.call() or not await Y.bottle_task(ok) or not ok.call():
				return
			await B.say("c_e1_bottleEnd")
			if not ok.call():
				return
			await B.say("c_e1_bottlePass")
			if ok.call() and await Y.pass_task(ok) and ok.call():
				await B.say("c_e1_bottlePassEnd")
		"c_e1_summer":
			await B.say("c_e1_summer")
			if ok.call() and await Y.rain_task(ok) and ok.call():
				await B.say("c_e1_rainEnd")
		"c_e1_autumn":
			await B.say("c_e1_autumn")
			if not ok.call() or not await Y.rake_task(ok):
				return
			await B.say("c_e1_rakeDone")
			if ok.call() and await Y.leaves_task(ok) and ok.call():
				await B.say("c_e1_leavesEnd")
		"c_e1_winter":
			await B.say("c_e1_winter")
		"c_e1_eave":
			await B.say("c_e1_eave")
			if ok.call() and await Y.eave_task(ok) and ok.call():
				await B.say("c_e1_eaveEnd")
		"c_e1_chase":
			await B.say("c_e1_chase")
			if ok.call():
				await Y.fran_mount()
