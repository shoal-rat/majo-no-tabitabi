extends "res://tools/audit/play/states.gd"
## Photographs of the running game with as much on the screen at once as there ever is, one window size a run. Needs a renderer:
##   tools/godot.sh --path . -s res://tools/audit/play/frames.gd --fixed-fps 60 --resolution 1x1 --position -30000,-30000 -- \
##     --offscreen --nosave --size=1024x768 --tag=win [--only=walk,talk,…] [--android-preview]
## Writes .tmp/shots/<tag>_<size>_<moment>.png. Somebody looks at them: nothing cut, nothing on top of something else.

const LONG := "桥那头的磨坊主说，昨天夜里有人看见一盏灯沿着河岸往上游走，走得很慢，像是在一家一家地数门牌。他追出去的时候，灯已经拐过了水车。"


func sweep() -> void:
	await rich()
	C.camps_enabled = false
	for id in ["mushroom", "berry", "fish", "apple", "glowshroom", "sunseed"]:
		sv.state.inventory[id] = 4.0
	for m in ["walk", "duel", "talk", "race", "trial", "fire", "pot", "knots", "hours", "shop", "learn", "paper", "card"]:
		if picked(m):
			await call("_m_" + m)
			await _shoot(m)
			await _over()
	await stand()
	for tab in ["map", "journal", "spells", "items", "wardrobe", "settings"]:
		if not picked(tab):
			continue
		ui.open_menu(tab)
		await wait(1.6)
		await _shoot(tab)
		if tab == "journal":
			var J = ui.screens.menu.panes.journal
			for m in J.MODES.slice(1):
				J.mode = m
				J.render()
				await wait(0.6)
				await _shoot("journal_" + m)
			# the longest sheet there is, every errand done and every keepsake in hand; and its end
			var E = g.sys("errands")
			for e in E.errands:
				E.estate().list[str(e.id)] = {"s": "done"}
				E.estate().keep[str(e.get("keep", ""))] = 1
			J.mode = "wilds"
			J.render()
			J.nav.set_i(J.data.find_custom(func(q): return q.get("type") == "errands"), true)
			await wait(0.6)
			await _shoot("journal_sheet")
			for i in 4:
				await tap("PageDown")
			await _shoot("journal_sheet_end")
			J.mode = J.MODES[0]
		await _shut()


func _shoot(m: String) -> void:
	await frames(4)
	g.sys("debug").capture("%s_%s_%s" % [opts.get("tag", "win"), opts.get("size", "1920x1080"), m])


func _shut() -> void:
	for i in 8:
		if not ui.is_open:
			break
		await tap("Escape", 2, 14)
	await until(func(): return not ui.is_open and ui._menu_depth == 0, 3.0)


func _over() -> void:
	keys_up()
	await _shut()
	_race_off()
	_trial_off()
	_byway_off()
	_fire_off()
	ui.cancel_dialogue()
	ui.boss_bar({})
	ui.coach({})
	ui.banner("")
	ui.screens.stage._clear_toasts()
	await until(func(): return g.mode == "play" and not S.busy, 12.0)
	await wait(0.6)


## On an errand: goal, compass pins, a prompt, two notes, a card, the name of the place.
func _m_walk() -> void:
	await _byway()
	var H = g.sys("interact").add({"pos": P.pos + Vector3.UP * 0.6, "radius": 4.0, "priority": 9, "prompt": "坐下来等到傍晚再说", "enabled": func(): return true, "on_interact": func(): pass})
	ui.toast("夜莓茶还有四分钟。", {"dur": 9.0})
	ui.toast("路边那间棚子里有人放了新的柴火，火绒在瓦罐下面。", {"dur": 9.0})
	ui.coach({"who": "fran", "line": LONG, "task": "跟着灯走到水车旁边", "n": 1, "of": 3})
	ui.banner(g.t("world.place.forest"), g.t("world.sub.forest"))
	await wait(1.6)
	H.remove()


func _m_duel() -> void:
	await _fight()
	for k in ["wolf", "page", "golem"].filter(func(n): return C.TYPES.has(n)):
		C.spawn(k, P.pos + Vector3(rng.randf_range(-6, 6), 0, 7), {"no_appear": true}).held = true
	ui.boss_bar({"name": "守着第三页的人", "sub": "雾里的抄写员", "hp": 620.0, "max": 1000.0, "kind": "boss"})
	ui.toast("魔力不够。", {"urgent": true, "dur": 4.0})
	await wait(1.0)
	P.hp = 34.0
	C.combo.count = 128
	C.combo.t = 0.0


func _m_talk() -> void:
	(func(): await ui.line({"name": "提灯的人", "text": LONG, "choices": ["顺着河岸去找那盏灯", "先问问磨坊主，他昨天夜里到底看见了什么", "把这件事记在手记里，明天再说", "算了"]})).call()
	await wait(0.5)
	await tap("Space", 2, 40)


func _m_race() -> void:
	await _race()
	await ticks(60)


func _m_trial() -> void:
	await _trial()


func _m_fire() -> void:
	await _fire()
	await wait(1.0)


func _m_pot() -> void:
	await _pot()
	await tap("KeyE", 2, 20)


func _m_knots() -> void:
	await _knots()
	await wait(0.5)


func _m_hours() -> void:
	await _rest()


func _m_shop() -> void:
	await _shop()
	await wait(1.0)


func _m_learn() -> void:
	await _learn()
	await wait(2.0)


func _m_paper() -> void:
	await _paper()
	await wait(1.0)


func _m_card() -> void:
	await _card()
	await wait(1.0)
