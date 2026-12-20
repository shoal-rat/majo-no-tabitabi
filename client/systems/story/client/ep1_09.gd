extends RefCounted
## ep1-09 · 守夜星 (docs/story/scripts/ep1-09.md): the night before the trial. On the porch she cannot sleep and Fran
## takes her flying with no lamp (c_e1_night, then the kit's follow_trail c_e1_nightFly over the forest); on the meadow
## they lie in the grass and she points out the watch star and the broom's head from Fran's words, names the nameless
## seven (ep1_stars) and finds the one light that is not a star (c_e1_nightSky); then morning, and the trial.

const Stage := preload("res://systems/story/client/ep1_stage.gd")


static func play(S, step: Dictionary, ok: Callable) -> void:
	var B = Stage.of(S)
	match str(step.get("id", "")):
		"c_e1_night":
			await B.say("c_e1_night")
			if ok.call():
				await B.year.fran_mount()
		"c_e1_nightSky":
			var frame = B.night.framing
			frame.begin(B)
			await B.say("c_e1_nightSky",frame.pair(B))
			if not ok.call() or not await B.night.sky_task(ok, ["watch", "head"]) or not ok.call():
				return
			await B.say("c_e1_skyName",frame.pair(B,true))
			if not ok.call() or not await B.night.sky_task(ok, ["lamp"]) or not ok.call():
				return
			await B.say("c_e1_nightEnd",frame.pair(B))
			if ok.call():
				await B.fade_cut(0.8, "morning", B.dawn)
