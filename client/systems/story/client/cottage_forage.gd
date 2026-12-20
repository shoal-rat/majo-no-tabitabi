extends RefCounted
## The imprint in quest vars only records things actually seen.
## Keep the chapter's original step, object interaction and choices.
const STEP := "c_e1_greens"
const PAGE := "pressedLeaves"
const ROWS := ["garlic", "sorrel", "chick"]
const OTHERS := ["lily", "arum", "pimp"]
const NS := "story.ep1.herbs."
var B
var props
var page := {}
var picked := ""
var _reading := false


func _init(stage) -> void:
	B = stage
	props = B.props


static func clean(v) -> Dictionary:
	var record := {"basket": {}, "seen": {}, "pin": ""}
	if not v is Dictionary:
		return record
	for id in ROWS:
		if v.get("basket") is Dictionary and is_same(v.basket.get(id), true):
			record.basket[id] = true
	for id in OTHERS:
		if v.get("seen") is Dictionary and is_same(v.seen.get(id), true):
			record.seen[id] = true
	if v.get("pin") is String and v.pin in ROWS and not record.basket.has(v.pin):
		record.pin = v.pin
	return record


func _write() -> void:
	B.S.save()
	var q = G.sys("quests")
	if q:
		q.refresh()


func _pick(id: String) -> void:
	if not _reading:
		picked = id


func _verb(id: String) -> String:
	return G.t(NS + "passed") if page.seen.has(id) else G.t("story.prompt.c_e1_plant")


func _patch(id: String):
	return props.plant_pos(id) if props.plant_there(id) else null


func _refresh() -> void:
	var text := NS + "ties"
	if page.pin != "":
		text = NS + page.pin + ".find"
	B.task_card(text, page.basket.size(), ROWS.size())


func _next() -> String:
	for id in ROWS:
		if not page.basket.has(id):
			return id
	return ""


func note() -> Dictionary:
	if page.is_empty() or _next() == "":
		return {}
	var label := G.t(NS + "unpin") if page.pin != "" else G.t(NS + "pin", {"name": G.t(NS + _next())})
	return {"label": label, "pressed": page.basket.keys(), "guided": page.pin, "count": page.basket.size()}


## A deliberate request in the journal, never a marker over the answer
## on first sight. The pin expires as soon as the specimen is in hand.
func ask() -> void:
	if page.is_empty() or _next() == "":
		return
	page.pin = _next() if page.pin == "" else ""
	_refresh()
	_write()


func targets() -> Array:
	if page.get("pin", "") != "":
		return [props.plant_pos(page.pin)]
	var at: Vector3 = props.folio.global_position
	return [at] if B.P() and B.P().pos.distance_to(at) > 5.3 else []


func _open() -> void:
	await B.say("c_e1_herbarium", {"insert": props.botanical_view()})


func play(ok: Callable) -> bool:
	var v: Dictionary = B.S.vars()
	var resume := v.get(PAGE) is Dictionary
	page = clean(v.get(PAGE))
	props.greens_reset(page.basket)
	if not resume:
		await _open()
		if not ok.call():
			return false
	v[PAGE] = page
	for id in props.plant_ids():
		B.hot(_patch.bind(id), _verb.bind(id), _pick.bind(id), 1.60)
	B.hot(func(): return props.folio.global_position, "story.prompt.c_e1_sketch", _pick.bind("book"), 0.88)
	_write()
	_refresh()
	while page.basket.size() < ROWS.size():
		var dt: float = await B.stepped
		if dt < 0.0 or not ok.call():
			return false
		if picked.is_empty() or G.mode != "play":
			continue
		var id := picked
		picked = ""
		_reading = true
		if id == "book":
			await _open()
		elif props.plant_there(id):
			var result: Dictionary = await B.say("c_e1_plant_" + id, {"insert": props.botanical_view(id)})
			if not ok.call():
				return false
			if result.get("choice") == 0:
				if props.plant_edible(id):
					props.plant_pick(id)
					page.basket[id] = true
					if page.pin == id:
						page.pin = ""
				else:
					page.seen[id] = true
				_write()
				await B.say("c_e1_pick_" + id)
		if not ok.call():
			return false
		_reading = false
		_refresh()
	return true
