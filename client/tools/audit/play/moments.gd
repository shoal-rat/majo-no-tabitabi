extends "res://tools/audit/play/states.gd"
## Something happens to her in every state (states.gd): --what=fall,talk
##   fall   she loses her last strength: she must be up again, in play, with a clear picture, and walk from where she wakes
##   talk   somebody speaks to her: read to its end, the game must be as it was before, and she must walk

const PAUSED := ["shop", "learn", "paper", "card"]     # the world stands still: nothing can happen to her
const SPOKEN := ["talk", "fade", "dead", "ferry", "fire", "pot", "knots", "hours"]
const SEATED := ["boat"]                               # it takes her on, whatever happens


func sweep() -> void:
	await rich()
	C.camps_enabled = false
	var what: PackedStringArray = str(opts.get("what", "fall,talk")).split(",")
	for row in states():
		if not picked(row[0]) or row[0] in PAUSED:
			continue
		var n0 := findings.size()
		if "fall" in what and row[0] != "dead":
			await row[1].call()
			await _falls(row[0])
			_over(row)
		if "talk" in what and not row[0] in SPOKEN:
			await row[1].call()
			await _spoken_to(row[0])
			_over(row)
		for e in faults.take():
			found("%s: %s" % [row[0], e])
		print("[moments] %s: %d" % [row[0], findings.size() - n0])


func _over(row: Array) -> void:
	keys_up()
	if row.size() > 2:
		row[2].call()


func _where() -> String:
	return "mode %s, control %s, state %s, dead %s, hp %d, pages %d, scale %.2f, in combat %s, busy %s, talking %s, %s" % [g.mode, P.control, P.state, P.dead, P.hp,
		ui.modals.size(), Engine.time_scale, C.in_combat, S.busy, ui.talking, snapshot()]


func _falls(name: String) -> void:
	P.take_damage(9999.0, {"dot": true})
	await ticks(2)
	if not P.dead:
		found("%s: nothing brings her down (%s)" % [name, _where()])
		return
	keys_up()
	var st = ui.screens.stage
	var up: bool = await until(func(): return not P.dead, 12.0)
	if not up:
		found("%s: she does not get up again (%s)" % [name, _where()])
		P.revive(MEADOW)
	C.clear()                                      # whoever brought her down has gone home
	for i in 4:                                    # the page she had open by the fire is hers to shut
		if ui.is_open:
			await tap("Escape", 2, 20)
	var clear := func():
		return (g.mode == "play" and (P.control or name in SEATED) and not paused and Engine.time_scale == 1.0 and not ui.is_open and not ui.talking
			and not cam.cinematic_active and not st.lb_on and st.fade_alpha <= 0.0 and not C.in_combat)
	var well: bool = await until(clear, 16.0)
	if not well:
		found("%s: she fell, and 16 s later: %s, dark %.2f" % [name, _where(), st.fade_alpha])
		return
	await wait(1.2)
	if not name in SEATED:
		await _goes("%s, fallen" % name)


func _spoken_to(name: String) -> void:
	var a := snapshot()
	var done := [false]
	(func():
		await S.dialogue.play([{"who": "narrator", "text": "……"}, {"who": "elaina", "text": "……？"}], {"id": "audit_moments"})
		done[0] = true).call()
	if not await until(func(): return ui.talking, 4.0):
		found("%s: nobody can speak to her (%s)" % [name, _where()])
		return
	await wait(0.6)
	keys_up()
	var read := func():
		if ui.frame % 24 == 0:
			ui.input.press("Enter")
		return done[0]
	if not await until(read, 14.0):
		found("%s: the talk does not end (%s)" % [name, _where()])
		return
	await until(func(): return g.mode == "play" and not S.busy, 6.0)
	await wait(1.4)
	var d := differ(a, snapshot(), ["wheel", "scale"])
	var free: bool = P.control and not cam.cinematic_active and not name in SEATED      # what she was bent over may have let her go
	if d != "" and not free or Engine.time_scale != 1.0:
		found("%s, spoken to: %s (%s)" % [name, d, _where()])
	if not name in SEATED:
		await _goes("%s, spoken to" % name)


## She goes where the keys send her: in one of four directions the way is free.
func _goes(what: String) -> void:
	var far := 0.0
	for k in ["KeyW", "KeyD", "KeyS", "KeyA"]:
		var a: Vector3 = P.pos
		key(k, true)
		await ticks(50)
		key(k, false)
		await ticks(6)
		far = maxf(far, P.pos.distance_to(a))
		if far > 1.5:               # (swimming and climbing are slow)
			return
	found("%s: she does not go anywhere (%.1f m; %s)" % [what, far, _where()])
