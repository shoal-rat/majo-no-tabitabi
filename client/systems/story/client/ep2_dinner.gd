extends RefCounted
## ep2-09 · 餐厅里的传闻 — dinner in the inn's small canteen (docs/story/scripts/ep2-09.md).
##   c_e2_dinner  she sits and orders (ledger ep2_dinner: soup | feast), then goes table to table to hear what the
##                other guests talk about (the old mage on his eleventh try, two rival applicants, a mother and her
##                child): the exam's form, one pass per sitting, the clerk's sister. Her plate empties while her hand
##                keeps going to her collar.
##   c_e2_notice  the exam notice pinned on the wall. Then the web's room.
## K1's `listen` kind can take the tables over when the kit lands (same lines, overheard as subtitles).

const X = preload("res://systems/story/client/ep2_lib.gd")

const TABLES := [["c_e2_tableOld", "c_e2_table_oldMage", "e2OldMage"], ["c_e2_tableRivals", "c_e2_table_rivals", "e2RivalA"],
	["c_e2_tableParent", "c_e2_table_parent", "e2Parent"]]


static func play(S, step: Dictionary, ok: Callable) -> void:
	var stg = X.stage()
	if stg:
		stg.ensure("inn")
	match str(step.get("id", "")):
		"c_e2_dinner":
			await _dinner(S, ok)
		"c_e2_notice":
			await X.say("c_e2_notice_a")


static func _dinner(S, ok: Callable) -> void:
	await X.seated(ok, "c_e2_table", func(): await _order(ok))
	if not ok.call():
		return
	# her plate on her table
	var root := X.root()
	var mine: Vector3 = S.anchor("c_e2_myTable")
	var plate := X.cyl(0.13, 0.09, 0.05, 12, "plaster", mine + Vector3(-0.2, 0.81, 0), root)
	var heard := {}
	var hots: Array = []
	X.coach("count.tables", {"n": 0}, 4.0)
	for row in TABLES:
		var r: Array = row
		var at: Vector3 = S.anchor(r[0])
		var listen := func():
			if heard.has(r[1]) or S.dialogue.active:
				return
			heard[r[1]] = true
			await X.say(r[1], {"npc": r[2]})
			X.coach("count.tables", {"n": heard.size()}, 3.0)
		hots.append(X.hot(at, "c_e2_listen", listen, {"radius": 2.8, "enabled": func(): return not heard.has(r[1])}))
	await X.until(ok, func(): return heard.size() >= TABLES.size() and not S.dialogue.active)
	for h in hots:
		X.unhot(h)
	if not ok.call():
		plate.queue_free()
		return
	await X.seated(ok, "c_e2_table", func(): await X.say("c_e2_dinner_daze"))
	plate.queue_free()


static func _order(ok: Callable) -> void:
	var feast := X.choice(await X.say("c_e2_dinner_a", {"narration": func(): return X.TABLE_VIEW})) == 1
	if ok.call():
		X.lset("dinner", "feast" if feast else "soup")
		await X.say("c_e2_dinner_feast" if feast else "c_e2_dinner_soup")
