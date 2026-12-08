extends RefCounted
## ep1-08 · 三个约定 (docs/story/scripts/ep1-08.md): breakfast at home, the argument with her father and the three
## promises (c_e1_home: ep1_argue, ep1_p1..3 written by the choices); one book and the purse at her window
## (c_e1_pack, a kit choose step: ep1_volume); her mother's robe and hat, a turn before the mirror and the spare hat
## (c_e1_mirror: the story's outfit from here, flag c_e1_robe); her father at the door (c_e1_door). On the road out three
## goodbyes, each a small spell: the baker's bread cooled with ice and the gardener's bed watered (talks, then kit cast_at
## steps; props in ep1_year.gd), the child's pinwheel blown once more (c_e1_roadPin: the ep1-01 wind band; ep1_pin
## "first" when the first gust was right). Then the trial's promise at the west road.

const Stage := preload("res://systems/story/client/ep1_stage.gd")


static func play(S, step: Dictionary, ok: Callable) -> void:
	var B = Stage.of(S)
	var Y = B.year
	match str(step.get("id", "")):
		"c_e1_home":
			await B.say("c_e1_home")
		"c_e1_mirror":
			await B.say("c_e1_mirror")
			if not ok.call():
				return
			await B.fade_cut(0.6)
			var sv = G.sys("save")
			if sv:
				sv.set_flag("c_e1_robe")
			if S.has_method("sync_outfit"):
				await S.sync_outfit()
			if not ok.call():
				return
			await B.say("c_e1_mirrorTurn")
			if not ok.call() or not await Y.mirror_task(ok):
				return
			Y.show_spare_hat(true)
			await B.say("c_e1_mirrorEnd")
			Y.show_spare_hat(false)
		"c_e1_door":
			await B.say("c_e1_door")
		"c_e1_roadPin":
			await _pin(B, ok)


## The pinwheel again, a year on: the same band as ep1-01 (too close tears the head off, too far barely turns it).
static func _pin(B, ok: Callable) -> void:
	await B.say("c_e1_roadPin")
	if not ok.call():
		return
	var P = B.props
	var first := {"clean": true}
	var on := func(kind: String, _misses: int) -> bool:
		match kind:
			"ok":
				P.pin_spin(22.0)
				await B.wait(0.8)
				return true
			"strong":
				first.clean = false
				P.pin_snap(B.last_dir())
				await B.wait(1.0)
				var got: bool = await B.wait_interact(func(): return P.at("pinhead"), "story.prompt.c_e1_pickHead", ok, 2.2)
				if got:
					P.pin_fix()
				B.toast(G.t("story.ep1.strong"))
				return false
			_:
				first.clean = false
				P.pin_spin(2.5)
				B.toast(G.t("story.ep1.weak"))
				return false
	var done: bool = await B.wind_task(ok, {"get": func(): return P.at("pinwheel"), "a": 2.5, "b": 7.0, "r": 1.2,
		"wide": [1.2, 12.0], "task": "story.ep1.task.roadPin", "hint": "c_e1_roadPinHint", "on": on})
	if done and ok.call():
		B.lset("ep1_pin", "first" if first.clean else "again")
		await B.say("c_e1_roadPinBest" if first.clean else "c_e1_roadPinEnd")
