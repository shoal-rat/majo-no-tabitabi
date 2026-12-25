extends RefCounted
## A year is a few weeks of ink, even on a narrow phone. Tap and keyboard share the same guard.
const Calendar := preload("res://ui/screens/calendar.gd")


func run(t) -> void:
	for of in [0, 1, 7, 28, 30, 31, 35, 36, 90, 365, 366, 3660]:
		var good := true
		for day in range(1, maxi(2, of + 1)):
			var span: Vector2i = Calendar.window(day, of)
			if of <= 35:
				good = good and span == Vector2i(1, of)
			else:
				good = good and span.x >= 1 and span.x <= day and span.y == 21 \
					and day < span.x + span.y and span.x + span.y - 1 <= of
		t.ok(good, "calendar: correct dates throughout %d days" % of)
	await t.boot()
	var g = t.root.get_node("G")
	var ui = g.sys("ui")
	var card := Calendar.new()
	ui.layers.host.add_child(card)
	card.setup(ui)
	g.mode = "play"
	card.size = Vector2(844, 390)
	ui.screens.stage.banner("A meadow", "where the day changes")
	await t.frames(60)
	t.ok(ui.screens.stage.ban_t > 0.0, "calendar: a place's name stands on the screen")
	card.show_card({"day": 364, "of": 365, "season": "spring", "text": "story.ep1.night.card"})
	t.ok(ui.screens.stage.ban_t >= ui.screens.stage.BANNER_T * 0.8, "calendar: and leaves when the page opens")
	var tap := InputEventScreenTouch.new()
	tap.pressed = true
	await t.frames(2)
	card._m.gui_input.emit(tap)
	t.ok(card.is_open and not card._done, "calendar: a touch that opened the page cannot dismiss it")
	for size in [Vector2(320, 340), Vector2(390, 844), Vector2(844, 390), Vector2(1280, 720)]:
		card.size = size
		await t.frames(2)
		var bounds := Rect2(card._sheet.position, card._sheet.size * card._sheet.scale)
		t.ok(Rect2(Vector2.ZERO, size).encloses(bounds.grow(8)), "calendar: today's date and footnote fit %s" % size)
		for c in card._sheet.get_children():
			t.ok(Rect2(Vector2.ZERO, card._sheet.size).encloses(c.get_rect()), "calendar: text fits %s at %s" % [c.name, size])
	card._age = 1.0
	card._m.gui_input.emit(tap)
	await t.frames(40)
	t.ok(not card.is_open and g.mode == "play", "calendar: tap closes the card and restores control")
	card.drop()
	card.queue_free()
